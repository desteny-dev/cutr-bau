import SwiftUI
import DrehKern

// Auftrag KE, KB: was die Kamera gerade tut, für alles, was sie bedient (Zoom-Kapsel und „Werte“ im Bild, Kamera-Blatt). Die Regeln
// stehen im Kern (`KameraRegel`, `KameraBlattAnsicht`); hier wird gefragt, gemerkt und weitergereicht.

/// Nur der Zoom. Eigene kleine Ablage: Beim Ziehen ändert sich viele Male je Sekunde nur sie, also zeichnet sich nur die Kapsel neu.
@MainActor
@Observable
final class KameraZoomStand {
    /// nil = noch keine Kamera.
    var ansicht: ZoomAnsicht?
}

/// Der Zustand des Blatts für eine Kamera: was es zeigt (vom Kern gerechnet, nie auf dem Haupt-Faden) und was gerade gilt.
/// Eine Wahl ist sofort sichtbar; zur Kamera geht immer nur eine Anfrage, die letzte Wahl wartet (beim Ziehen eines Reglers
/// kommt die Kamera so nie ins Stocken). Was die Kamera danach wirklich tut, gilt.
@MainActor
@Observable
final class KameraBlattStand {
    /// Was das Blatt zeigt; nil = die Kamera ist noch nicht so weit (dann fehlt auch das Kamera-Zeichen).
    private(set) var ansicht: KameraBlattAnsicht?
    /// Die Kamera kennt ihre Werte. Eigene Eigenschaft: Wer nur das wissen will (die ganze Dreh-Seite), wird beim Ziehen eines
    /// Reglers nicht neu gezeichnet.
    private(set) var bereit = false
    private(set) var aufnahmeLaeuft = false
    @ObservationIgnored let zoom = KameraZoomStand()

    @ObservationIgnored private var bedienung: KameraBedienung?
    @ObservationIgnored private var festeLesen: (@MainActor () async -> Int?)?
    @ObservationIgnored private var faehigkeiten: KameraFaehigkeiten?
    @ObservationIgnored private var anpassung: KameraAnpassung?
    @ObservationIgnored private var festeBildrate: Int?
    /// Zählt jede neue Kamera: Antworten einer alten werden nicht mehr übernommen.
    @ObservationIgnored private var runde = 0
    @ObservationIgnored private var unterwegs = false
    @ObservationIgnored private var wartend: (einstellung: KameraEinstellung, feld: KameraFeld?)?
    @ObservationIgnored private var rechnet = false
    @ObservationIgnored private var messung: Task<Void, Never>?

    init() {}

    /// Für den Katalog: schon gerechnet (ohne Warten).
    init(bedienung: KameraBedienung, aufnahmeLaeuft: Bool = false) {
        self.bedienung = bedienung
        self.aufnahmeLaeuft = aufnahmeLaeuft
        let f = bedienung.faehigkeiten()
        let a = bedienung.anpassung()
        faehigkeiten = f
        anpassung = a
        if let f, let a {
            ansicht = KameraBlattAnsicht.bauen(a, f, aufnahmeLaeuft: aufnahmeLaeuft, festeBildrate: nil)
            bereit = true
        }
        zoomNachfuehren()
        zoomHoeren(bedienung)
    }

    /// Eine neue Kamera (oder keine). Der Melder hört ab jetzt, was die Kamera selbst ändert (Tippen und Zoomen im Bild, Wechsel
    /// vorn/hinten oder der Linse).
    /// - Parameter festeBildrateLesen: welche Bildrate die Clips des Videos schon haben (nil = frei).
    func verbinden(_ neu: KameraBedienung?, festeBildrateLesen: (@MainActor () async -> Int?)?) {
        bedienung?.melderSetzen(nil)
        bedienung?.zoomHoererSetzen(nil)
        runde += 1
        bedienung = neu
        festeLesen = festeBildrateLesen
        faehigkeiten = nil
        anpassung = nil
        festeBildrate = nil
        unterwegs = false
        wartend = nil
        zeigen(nil)
        zoom.ansicht = nil
        guard let neu else { return }
        zoomHoeren(neu)
        neu.melderSetzen { [weak self] a in
            Task { @MainActor [weak self] in self?.angekommen(a) }
        }
        lesen()
    }

    /// Die Kamera ist bereit: alles neu lesen und die Bildrate festlegen, die das Video schon hat.
    func kameraBereit() {
        lesen()
        festeAuffrischen()
    }

    /// Die Aufnahme läuft (oder nicht mehr): Das Blatt zeigt dann nur, was sie nicht beendet. Danach hat das Video vielleicht
    /// seinen ersten Clip, also gilt dessen Bildrate.
    func aufnahmeSetzen(_ laeuft: Bool) {
        guard laeuft != aufnahmeLaeuft else { return }
        aufnahmeLaeuft = laeuft
        neuRechnen()
        aufnahmeMessen(laeuft)
        if !laeuft { festeAuffrischen() }
    }

    private static let messName = "Aufnahme"

    /// Misst zehn Sekunden der Aufnahme, sobald der Übergang der Seite steht: Kosten die Hilfen Bilder, steht es im Protokoll.
    private func aufnahmeMessen(_ laeuft: Bool) {
        messung?.cancel()
        messung = nil
        if BildZaehler.jetzt == Self.messName { BildZaehler.endet() }
        guard laeuft else { return }
        messung = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, BildZaehler.jetzt == nil else { return }
            BildZaehler.beginnt(Self.messName)
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, BildZaehler.jetzt == Self.messName else { return }
            BildZaehler.endet()
        }
    }

    /// Ein Tipp auf ein Angebot (z. B. „120“): sofort zeigen, dann setzen.
    func waehlen(_ angebot: KameraAngebot, feld: KameraFeld) {
        guard let f = faehigkeiten else { return }
        // Das Angebot ist vielleicht älter als der Zoom: Was das Bild zeigt, bleibt.
        let zeigt = anpassung.map { KameraRegel.anzeige($0.einstellung, f) }
        let neu = zeigt.map { KameraRegel.zoomen(angebot.ergebnis, auf: $0, f) } ?? angebot.ergebnis
        anpassung = neu
        ansicht?.nachfuehren(neu, f)
        senden(neu.einstellung, feld)
    }

    /// Ein Regler wird gezogen (`anteil` 0…1).
    func regeln(_ art: KameraReglerArt, anteil: Double) {
        guard let f = faehigkeiten, var a = anpassung else { return }
        a.einstellung = KameraRegel.regeln(art, anteil: anteil, a, f)
        a.angepasst = []
        anpassung = a
        ansicht?.nachfuehren(a, f)
        senden(a.einstellung, art.feld)
    }

    /// „Alles wieder automatisch“: Belichtung, Fokus und Weißabgleich regelt wieder die Kamera.
    func allesAutomatisch() {
        guard let f = faehigkeiten, var a = anpassung else { return }
        a.einstellung = KameraRegel.allesAutomatisch(a.einstellung)
        a.angepasst = []
        anpassung = a
        ansicht?.nachfuehren(a, f)
        senden(a.einstellung, nil)
    }

    // MARK: Zoom (Auftrag KB)

    /// Das Ziehen an der Kapsel beginnt: was das Bild jetzt zeigt.
    func zoomAnfangen() -> Double? { bedienung?.zoomAnfangen() }

    /// Ein Schritt beim Ziehen, `fertig` = Finger los. Die Kapsel folgt über den Hörer.
    @discardableResult
    func zoomen(_ anzeige: Double, fertig: Bool) -> Double {
        bedienung?.zoomen(anzeige, false, fertig) ?? anzeige
    }

    /// Ein Tipp auf eine Zahl: Das Bild gleitet dorthin. Nur ohne Verbund (oder von Hand) braucht es dafür eine andere Linse.
    func springen(_ anzeige: Double) {
        guard let b = bedienung, let f = faehigkeiten, let a = anpassung else { return }
        switch KameraRegel.springen(auf: anzeige, a, f, aufnahmeLaeuft: aufnahmeLaeuft) {
        case .gleiten(let ziel):
            _ = b.zoomen(ziel, !Bewegung.reduziert, true)
        case .linse(let e):
            zoom.ansicht = zoom.ansicht?.bei(anzeige)
            senden(e, .zoom)
        }
    }

    private func zoomHoeren(_ b: KameraBedienung) {
        b.zoomHoererSetzen { [weak self] anzeige in self?.gezoomt(anzeige) }
    }

    /// Der Zoom steht woanders (viele Male je Sekunde): nur die Kapsel und der eigene Stand, das Blatt bleibt stehen.
    private func gezoomt(_ anzeige: Double) {
        guard let f = faehigkeiten, let a = anpassung else { return }
        anpassung = KameraRegel.zoomen(a, auf: anzeige, f)
        zoom.ansicht = zoom.ansicht?.bei(anzeige)
    }

    private func zoomNachfuehren() {
        let neu: ZoomAnsicht?
        if let f = faehigkeiten, let a = anpassung {
            neu = KameraRegel.zoomAnsicht(a, f, aufnahmeLaeuft: aufnahmeLaeuft)
        } else {
            neu = nil
        }
        if zoom.ansicht != neu { zoom.ansicht = neu }
    }

    // MARK: Intern

    private func lesen() {
        guard let b = bedienung else { return }
        faehigkeiten = b.faehigkeiten()
        anpassung = b.anpassung()
        neuRechnen()
    }

    /// Die Kamera hat sich selbst geändert. Eigene Anfragen bringen ihre Antwort selbst mit.
    private func angekommen(_ a: KameraAnpassung) {
        guard let b = bedienung else { return }
        let f = b.faehigkeiten()
        if f != faehigkeiten {
            faehigkeiten = f
            anpassung = a
            neuRechnen()
            return
        }
        guard !unterwegs, wartend == nil, let alt = anpassung, a != alt else { return }
        anpassung = a
        // Nur gezoomt: Das Blatt zeigt dasselbe, also nicht alles neu durchrechnen.
        var ohneZoom = alt
        ohneZoom.einstellung.linse = a.einstellung.linse
        ohneZoom.einstellung.zoom = a.einstellung.zoom
        if ohneZoom == a { zoomNachfuehren() } else { neuRechnen() }
    }

    private func senden(_ e: KameraEinstellung, _ feld: KameraFeld?) {
        guard let b = bedienung else { return }
        if unterwegs {
            wartend = (e, feld)
            return
        }
        unterwegs = true
        let r = runde
        Task { [weak self] in
            let ergebnis = await b.einstellen(e, feld)
            guard let self, self.runde == r else { return }
            self.unterwegs = false
            if let naechste = self.wartend {
                self.wartend = nil
                self.senden(naechste.einstellung, naechste.feld)
                return
            }
            self.anpassung = b.anpassung() ?? ergebnis ?? self.anpassung
            self.neuRechnen()
        }
    }

    private func festeAuffrischen() {
        guard let b = bedienung, let leser = festeLesen else { return }
        let r = runde
        Task { [weak self] in
            let rate = await leser()
            guard let self, self.runde == r else { return }
            self.festeBildrate = rate
            let neu = await b.festeBildrate(rate)
            guard self.runde == r else { return }
            if let neu { self.anpassung = neu }
            self.neuRechnen()
        }
    }

    private func zeigen(_ neu: KameraBlattAnsicht?) {
        ansicht = neu
        if bereit != (neu != nil) { bereit = neu != nil }
    }

    /// Rechnet das Blatt abseits des Haupt-Fadens. Ändert sich währenddessen etwas, wird das Ergebnis nachgeführt und noch
    /// einmal gerechnet.
    private func neuRechnen() {
        zoomNachfuehren()
        guard let f = faehigkeiten, let a = anpassung else {
            zeigen(nil)
            return
        }
        if rechnet {
            ansicht?.nachfuehren(a, f)
            return
        }
        rechnet = true
        let laeuft = aufnahmeLaeuft
        let feste = festeBildrate
        let r = runde
        Task { [weak self] in
            let neu = await Task.detached {
                KameraBlattAnsicht.bauen(a, f, aufnahmeLaeuft: laeuft, festeBildrate: feste)
            }.value
            guard let self else { return }
            self.rechnet = false
            guard self.runde == r, self.faehigkeiten == f, let jetzt = self.anpassung else {
                self.neuRechnen()
                return
            }
            var gezeigt = neu
            if jetzt != a { gezeigt.nachfuehren(jetzt, f) }
            self.zeigen(gezeigt)
            if jetzt != a || laeuft != self.aufnahmeLaeuft || feste != self.festeBildrate {
                self.neuRechnen()
            }
        }
    }
}

/// Was die Aufnahme-Seite für das Blatt braucht.
struct KameraBlattDaten {
    let stand: KameraBlattStand
    /// Vorn oder hinten.
    var seite: KameraSeite
    /// Wechsel vorn/hinten; nil = geht gerade nicht (während der Aufnahme, in der Probe).
    var seiteWechseln: ((KameraSeite) -> Void)?
}
