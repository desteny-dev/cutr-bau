import Accessibility
import Foundation
import Observation
import DrehKern

// Auftrag SN: der Zustand der Schnitt-Fläche. Er hält nur, was die Seite zeigt (Auswahl, eine gezogene Kante, die Griffe von „Stelle
// raus“) und reicht jede Änderung weiter: Der Kern rechnet sie (`SchnittBearbeitung`, abseits des Haupt-Fadens), gespeichert wird über
// denselben Weg wie jede Änderung der App (`speichern`), und der Spieler tauscht den Film an derselben Stelle. Änderungen laufen
// nacheinander; der Spieler zeigt immer den neuesten Film, „Film sichern“ sichert genau ihn.
//
// „teil“ ist hier überall die Kennung des Stücks: Ein getrennter Teil hat mehrere Stücke.

/// Eine Kante, die gerade gezogen wird.
struct KantenZug: Equatable {
    var teil: Kennung
    var seite: RandSeite
    /// Die Verschiebung, wie sie wirkt (Kern `kantenZiel`, positiv = länger).
    var umMs: Int
    /// Der Rastpunkt, an dem sie gerade steht; nil = frei.
    var rast: Int?
    /// Die Rastpunkte dieser Kante (einmal beim Anfassen gerechnet).
    var punkte: [Int]
}

/// Die zwei Griffe von „Stelle raus“ (Film-Zeit).
struct RausGriffe: Equatable {
    var teil: Kennung
    var vonMs: Int
    var bisMs: Int
}

/// Der Film ist am Anfang eines Stücks länger oder kürzer geworden: So weit rückt alles dahinter. Die Timeline rückt mit, damit die
/// Kante dort bleibt, wo der Finger sie losgelassen hat.
struct FilmRuck: Equatable {
    var nummer = 0
    var ms = 0
}

/// Was unter dem Film für das gewählte Stück offen ist.
enum SchnittWerkzeug: Equatable {
    case keins
    /// Die zwei roten Griffe stehen auf dem Streifen; Abbrechen oder raus.
    case raus
    /// Lautstärke und Stumm.
    case ton
    /// Die Takes mit großen Bildern.
    case raster
}

@MainActor
@Observable
final class SchnittArbeit {
    /// Der Schnitt mit allem, was rückgängig geht; nil, solange er lädt.
    private(set) var bearbeitung: SchnittBearbeitung? {
        didSet { inhalt = bearbeitung.map { SchnittInhalt($0.ansicht) } }
    }
    /// Was auf dem Streifen steht, einmal je Stand geholt.
    private(set) var inhalt: SchnittInhalt?
    /// Was gerade gesprochen wird, Satz für Satz (Kern); gerechnet mit jedem neuen Stand.
    private(set) var rede = SchnittRede(saetze: [])
    /// Der Ton jedes Stücks als Balken.
    private(set) var kurven: [Kennung: TonKurve] = [:]
    var auswahl: SchnittAuswahl = .nichts {
        didSet {
            if auswahl != oldValue {
                werkzeug = .keins
                raus = nil
                griffMs = nil
                lautstaerkeZug = nil
            }
        }
    }
    /// Die Kante, die gerade gezogen wird; nil = keine. Nach dem Loslassen bleibt sie, bis der neue Film da ist.
    private(set) var zug: KantenZug?
    /// Ein Finger zieht eine Kante (ändert sich nur am Anfang und am Ende, nicht bei jeder Bewegung).
    private(set) var kanteAktiv = false
    /// Der Streifen zeigt noch die gezogene Kante statt des neuen Films.
    private(set) var kanteOffen = false
    private(set) var ruck = FilmRuck()
    var werkzeug: SchnittWerkzeug = .keins
    private(set) var raus: RausGriffe?
    /// Wo der Griff von „Stelle raus“ gerade gezogen wird (Film-Zeit); nil = keiner. Das große Bild zeigt diese Stelle.
    private(set) var griffMs: Int?
    /// Die Wörter des Stücks, dessen Kante oder Stelle gerade dran ist.
    private(set) var woerter: [SchnittWort] = []
    /// Der Regler der Lautstärke, solange ein Finger ihn hält (0…100).
    var lautstaerkeZug: Int?
    /// Der Regler für die Dauer des Übergangs, solange ein Finger ihn hält (ms).
    var dauerZug: Int?

    let spieler: FilmSpieler
    /// Liest Vorschaubilder; nil = keine Dateien.
    let bilder: FilmBilder?
    /// „Film sichern“; gehört dem Video (`AppZustand.filmSicherer`), damit es weiterläuft, wenn man die Seite verlässt.
    let sicherer: FilmSicherer
    /// Der Ordner mit den Filmen der Ablage; nil = nichts abzuspielen.
    private let filmOrdner: URL?
    private let speichern: @MainActor ([Schritt], [Ereignis]) async -> Void
    private let uhr: @MainActor () -> Zeitpunkt
    /// Die Änderungen nacheinander: jede wartet auf die vorige.
    private var kette: Task<Void, Never>?
    /// Dorthin springt der Zeiger, sobald der Spieler den neuen Film hat; bis dahin steht er schon hier.
    private var wunschMs: Int?
    /// Die gemessenen Töne je Datei.
    private var pegel: [String: Pegel]
    /// Diese Dateien sind gemessen oder lassen sich nicht messen.
    @ObservationIgnored private var pegelVersucht: Set<String> = []
    @ObservationIgnored private var pegelLauf: Task<Void, Never>?

    /// - Parameters:
    ///   - filmOrdner: der Ordner mit den Filmen; nil = ohne Spieler (Katalog).
    ///   - speichern: speichert Schritte und Ereignisse einer Änderung (`AppZustand.schnittSpeichern`).
    ///   - uhr: jetzt (der Kern liest nie die Uhr).
    ///   - sicherer: „Film sichern“ des Videos; nil = ein eigener (Katalog).
    ///   - bilder: fertige Bilder statt der Dateien (Katalog).
    ///   - pegel: fertige Töne je Datei (Katalog).
    init(bearbeitung: SchnittBearbeitung?, spieler: FilmSpieler, filmOrdner: URL?,
         speichern: @escaping @MainActor ([Schritt], [Ereignis]) async -> Void,
         uhr: @escaping @MainActor () -> Zeitpunkt, sicherer: FilmSicherer? = nil, bilder: FilmBilder? = nil,
         pegel: [String: Pegel] = [:]) {
        self.bearbeitung = bearbeitung
        self.spieler = spieler
        self.sicherer = sicherer ?? FilmSicherer()
        self.filmOrdner = filmOrdner
        self.bilder = bilder ?? filmOrdner.map { FilmBilder(ordner: $0) }
        self.speichern = speichern
        self.uhr = uhr
        self.pegel = pegel
        if let a = bearbeitung?.ansicht {
            inhalt = SchnittInhalt(a)
            rede = a.rede
            kurven = Self.kurven(a, pegel)
        }
    }

    var ansicht: SchnittAnsicht? { bearbeitung?.ansicht }

    /// Wo der Zeiger steht: beim Ziehen einer Kante an ihr, sonst beim Film.
    var zeigerMs: Int { kantenMs ?? griffMs ?? wunschMs ?? spieler.positionMs }

    /// Was „Film sichern“ sichert und der Spieler zeigt: derselbe Film.
    var quelle: FilmQuelle { FilmQuelle(film: ansicht?.film ?? .leer, ordner: filmOrdner) }

    // MARK: Laden

    /// Der Schnitt ist (neu) geladen. Beim ersten Mal lädt der Spieler; danach nur, wenn sich der Film von außen geändert hat
    /// (zum Beispiel auf „Takes“) und gerade keine eigene Änderung läuft. Dann beginnt auch Rückgängig von vorn.
    func geladen(_ neu: SchnittBearbeitung) async {
        guard let alt = bearbeitung else {
            bearbeitung = neu
            sicherer.setzen(quelle)
            await spieler.laden(quelle)
            await redeRechnen()
            tonLesen()
            return
        }
        guard kette == nil, neu.ansicht.film != alt.ansicht.film else { return }
        bearbeitung = neu
        auswahl = auswahl.angepasst(an: neu.ansicht)
        kurven = Self.kurven(neu.ansicht, pegel)
        sicherer.setzen(quelle)
        await spieler.tauschen(quelle)
        await redeRechnen()
        tonLesen()
    }

    private func redeRechnen() async {
        guard let a = ansicht else { return }
        let neu = await Task.detached(priority: .userInitiated) { a.rede }.value
        guard ansicht?.film == a.film else { return }
        rede = neu
    }

    // MARK: Ton der Stücke

    private static func tonDatei(_ s: SchnittAnsichtStueck, _ a: SchnittAnsicht) -> String? {
        a.film.stuecke.first { $0.id == s.id && $0.ton != nil }?.ton?.dateiname
    }

    private nonisolated static func kurven(_ a: SchnittAnsicht, _ pegel: [String: Pegel]) -> [Kennung: TonKurve] {
        var dateien: [Kennung: String] = [:]
        for s in a.film.stuecke {
            if let ton = s.ton, dateien[s.id] == nil { dateien[s.id] = ton.dateiname }
        }
        var aus: [Kennung: TonKurve] = [:]
        for s in a.stuecke {
            if let datei = dateien[s.id], let p = pegel[datei] { aus[s.id] = TonKurve(pegel: p, stueck: s.roh) }
        }
        return aus
    }

    /// Holt die Töne, die noch fehlen, einen nach dem anderen: aus der Ablage; ältere Aufnahmen werden dabei einmal gemessen.
    private func tonLesen() {
        guard pegelLauf == nil, let filmOrdner, let a = ansicht else { return }
        var offen: [(datei: String, dreh: Kennung)] = []
        for s in a.stuecke {
            if let datei = Self.tonDatei(s, a), !pegelVersucht.contains(datei) {
                pegelVersucht.insert(datei)
                offen.append((datei: datei, dreh: s.drehId))
            }
        }
        guard !offen.isEmpty else { return }
        pegelLauf = Task { [weak self] in
            for (datei, dreh) in offen {
                let gelesen = await Task.detached(priority: .utility) { await Self.pegel(datei, dreh: dreh, filmOrdner: filmOrdner) }.value
                guard let self else { return }
                guard let gelesen else { continue }
                self.pegel[datei] = gelesen
                if let a = self.ansicht { self.kurven = Self.kurven(a, self.pegel) }
            }
            self?.pegelLauf = nil
            self?.tonLesen()
        }
    }

    private nonisolated static func pegel(_ datei: String, dreh: Kennung, filmOrdner: URL) async -> Pegel? {
        guard let ablage = try? AufnahmeAblage(ordner: filmOrdner.deletingLastPathComponent()) else { return nil }
        if let da = ablage.pegel(dreh: dreh, clip: datei) { return da }
        return try? await PegelAbgriff.messenUndAblegen(datei: filmOrdner.appendingPathComponent(datei), dreh: dreh, ablage: ablage)
    }

    // MARK: Ändern

    /// Eine Änderung aus der Ansicht (Kern). nil oder leer ändert nichts.
    /// - Parameters:
    ///   - danach: im selben Zug wie der neue Stand (oder wenn sich nichts geändert hat, dann ohne Wirkung).
    ///   - mitFilm: sobald der Spieler den neuen Film hat.
    func aendern(_ machen: @escaping @Sendable (SchnittAnsicht, Zeitpunkt) -> SchnittWirkung?,
                 danach: @escaping @MainActor (SchnittArbeit, SchnittWirkung?) -> Void = { _, _ in },
                 mitFilm: @escaping @MainActor (SchnittArbeit) -> Void = { _ in }) {
        let jetzt = uhr()
        einreihen({ b in
            var neu = b
            guard let w = machen(neu.ansicht, jetzt), !w.istLeer else { return nil }
            let schritte = neu.ausfuehren(w)
            return Ergebnis(bearbeitung: neu, schritte: schritte, wirkung: w)
        }, danach: danach, mitFilm: mitFilm)
    }

    /// Die letzte Änderung zurücknehmen, jederzeit.
    func rueckgaengig() {
        let jetzt = uhr()
        einreihen({ b in
            var neu = b
            guard let r = neu.rueckgaengig(jetzt: jetzt) else { return nil }
            return Ergebnis(bearbeitung: neu, schritte: r.schritte, wirkung: r.wirkung)
        }, danach: { arbeit, _ in arbeit.rausAbbrechen() })
    }

    /// Die zuletzt zurückgenommene Änderung noch einmal.
    func wiederholen() {
        let jetzt = uhr()
        einreihen({ b in
            var neu = b
            guard let r = neu.wiederholen(jetzt: jetzt) else { return nil }
            return Ergebnis(bearbeitung: neu, schritte: r.schritte, wirkung: r.wirkung)
        }, danach: { arbeit, _ in arbeit.rausAbbrechen() })
    }

    private struct Ergebnis: Sendable {
        var bearbeitung: SchnittBearbeitung
        var schritte: [Schritt]
        var wirkung: SchnittWirkung
    }

    /// Rechnet abseits des Haupt-Fadens, übernimmt den neuen Stand, tauscht den Film im Spieler und speichert, alles nacheinander.
    private func einreihen(
        _ rechnen: @escaping @Sendable (SchnittBearbeitung) -> Ergebnis?,
        danach: @escaping @MainActor (SchnittArbeit, SchnittWirkung?) -> Void,
        mitFilm: @escaping @MainActor (SchnittArbeit) -> Void = { _ in }
    ) {
        let vorher = kette
        let lauf = Task { [weak self] in
            await vorher?.value
            guard let self else { return }
            guard let b = self.bearbeitung else { return danach(self, nil) }
            let pegel = self.pegel
            let gerechnet = await Task.detached(priority: .userInitiated) {
                rechnen(b).map { e in
                    let a = e.bearbeitung.ansicht
                    return (ergebnis: e, rede: a.rede, kurven: Self.kurven(a, pegel))
                }
            }.value
            guard let gerechnet else {
                danach(self, nil)
                mitFilm(self)
                return
            }
            let ergebnis = gerechnet.ergebnis
            self.bearbeitung = ergebnis.bearbeitung
            self.rede = gerechnet.rede
            self.kurven = gerechnet.kurven
            self.auswahl = self.auswahl.angepasst(an: ergebnis.bearbeitung.ansicht)
            danach(self, ergebnis.wirkung)
            AccessibilityNotification.Announcement(ergebnis.wirkung.text).post()
            let neueQuelle = self.quelle
            self.sicherer.setzen(neueQuelle)
            let spieler = self.spieler
            let ziel = self.wunschMs
            Task { [weak self] in
                await spieler.tauschen(neueQuelle)
                guard let self else { return }
                if let ziel, self.wunschMs == ziel {
                    spieler.springen(zuMs: ziel)
                    self.wunschMs = nil
                }
                mitFilm(self)
            }
            self.tonLesen()
            await self.speichern(ergebnis.schritte, ergebnis.wirkung.ereignisse)
        }
        kette = lauf
        Task { [weak self] in
            await lauf.value
            if let self, self.kette == lauf { self.kette = nil }
        }
    }

    // MARK: Zeiger und Wahl (keine Änderung am Film)

    /// `vomNutzer` = false: Die App rückt den Zeiger von selbst (Stelle beim Öffnen); Abspielen beginnt dann noch am Anfang.
    func springen(zuMs ms: Int, vomNutzer: Bool = true) {
        wunschMs = nil
        spieler.springen(zuMs: ms, vomNutzer: vomNutzer)
    }

    /// Ein Tipp (Kern `SchnittAuswahl.nachTipp`): wählt `ziel`, auch wenn es schon gewählt ist; nil = ins Leere, hebt die Wahl
    /// auf. Schieben und Zoomen ändern die Wahl nicht. Ein Übergang nimmt den Zeiger mit.
    func waehle(_ ziel: SchnittAuswahl?) {
        guard !kanteOffen else { return }
        // „In Fotos gesichert“ steht da, bis man etwas anderes antippt (während des Baus ändert sich nichts).
        if ziel != nil || auswahl == .nichts { sicherer.zuruecksetzen() }
        auswahl = auswahl.nachTipp(auf: ziel)
        if case .schnittstelle(let teil) = auswahl, let naht = ansicht?.naehte.first(where: { $0.teilId == teil }) {
            springen(zuMs: naht.filmMs)
        }
    }

    /// Wählt das Stück an einer Stelle; der Zeiger kommt nur mit, wenn er sonst außerhalb stünde.
    func waehle(stueck teil: Kennung, beiMs ms: Int) {
        guard !kanteOffen, let s = ansicht?.stueck(teil: teil) else { return }
        waehle(.stueck(teil))
        if zeigerMs <= s.filmVonMs || zeigerMs >= s.filmBisMs {
            springen(zuMs: min(max(ms, s.filmVonMs), max(s.filmVonMs, s.filmBisMs - 1)))
        }
    }

    // MARK: Trennen, Entfernen, Ton, Übergang, Pausen

    /// Steht der Zeiger so im gewählten Stück, dass man es dort trennen kann?
    var kannTrennen: Bool {
        guard let teil = auswahl.teil, let a = ansicht, a.stueck(beiMs: zeigerMs)?.id == teil else { return false }
        return a.kannTrennen(filmMs: zeigerMs)
    }

    func trennen() {
        guard kannTrennen else { return }
        let ms = zeigerMs
        aendern { a, jetzt in a.trennen(filmMs: ms, jetzt: jetzt) }
    }

    /// Das letzte Stück im Film bleibt.
    var kannEntfernen: Bool { (ansicht?.stuecke.count ?? 0) > 1 }

    func entfernen() {
        guard let teil = auswahl.teil, kannEntfernen else { return }
        aendern { a, jetzt in a.entfernen(teil: teil, jetzt: jetzt) }
    }

    func ton(lautstaerke: Int, stumm: Bool) {
        guard let teil = auswahl.teil else { return }
        aendern({ a, jetzt in a.ton(teil: teil, lautstaerke: lautstaerke, stumm: stumm, jetzt: jetzt) },
                danach: { arbeit, _ in arbeit.lautstaerkeZug = nil })
    }

    /// Nach der Wahl spielt die Stelle einmal, auch wenn es schon so war.
    func uebergang(naht: Kennung, art: UebergangArt, dauerMs: Int?) {
        aendern({ a, jetzt in a.uebergang(teil: naht, art, dauerMs: dauerMs, jetzt: jetzt) },
                danach: { arbeit, _ in arbeit.dauerZug = nil },
                mitFilm: { arbeit in arbeit.zeigeNaht(naht) })
    }

    /// So viel vor und nach dem Übergang ist zu sehen.
    private static let nahtLuftMs = 1_200

    private func zeigeNaht(_ teil: Kennung) {
        guard auswahl == .schnittstelle(teil), let n = ansicht?.naehte.first(where: { $0.teilId == teil }) else { return }
        let halb = (ansicht?.stueck(teil: teil)?.uebergangMs ?? 0) / 2
        spieler.abspielen(vonMs: max(0, n.filmMs - halb - Self.nahtLuftMs), bisMs: n.filmMs + halb + Self.nahtLuftMs, danachMs: n.filmMs)
    }

    /// Alle Pausen auf einmal raus oder wieder rein.
    func stille(raus: Bool) {
        aendern { a, _ in a.stille(raus: raus) }
    }

    func zurueckholen(_ stelle: SchnittStelle) {
        aendern({ a, jetzt in a.zurueckholen(stelle, jetzt: jetzt) }, danach: { arbeit, _ in arbeit.rausNeuLesen() })
    }

    // MARK: Kante ziehen

    func kanteBeginnt(teil: Kennung, seite: RandSeite) {
        guard !kanteOffen, let a = ansicht else { return }
        spieler.ziehenBeginnt()
        woerter = Self.kantenWoerter(a, teil, seite)
        zug = KantenZug(teil: teil, seite: seite, umMs: 0, rast: 0, punkte: a.rastpunkte(teil: teil, seite: seite))
        kanteOffen = true
        kanteAktiv = true
    }

    /// Die Wörter des Stücks und hinter der gezogenen Kante die, die dazukommen können; die andere Seite bewegt sich nicht.
    private static func kantenWoerter(_ a: SchnittAnsicht, _ teil: Kennung, _ seite: RandSeite) -> [SchnittWort] {
        guard let s = a.stueck(teil: teil) else { return [] }
        return a.woerter(teil: teil, mitUmgebung: true).filter {
            seite == .ende ? $0.mitteDrehMs >= s.roh.drehVonMs : $0.mitteDrehMs < s.roh.drehBisMs
        }
    }

    /// Die Kante folgt dem Finger (`bewegungMs`: so weit steht er im Film von der Stelle, an der er anfasste; nach rechts positiv).
    /// Gibt true zurück, wenn sie gerade an einem neuen Rastpunkt einrastet (dann gibt die Seite die Haptik).
    func kanteZieht(bewegungMs: Int, punkteJeSekunde: Double) -> Bool {
        guard kanteAktiv, var z = zug, let a = ansicht else { return false }
        let frei = SchnittAnsicht.kantenUm(seite: z.seite, bewegungMs: bewegungMs)
        let gerastet = SchnittAnsicht.einrasten(frei, an: z.punkte, fangMs: SchnittMassstab(punkteJeSekunde: punkteJeSekunde).fangMs)
        let wirkt = a.kantenZiel(teil: z.teil, seite: z.seite, umMs: gerastet.umMs)?.umMs ?? 0
        let rast = gerastet.rast == wirkt ? gerastet.rast : nil
        let neuEingerastet = rast != nil && rast != z.rast
        z.umMs = wirkt
        z.rast = rast
        if z != zug { zug = z }
        return neuEingerastet
    }

    /// Kann die Kante dem Finger so weit folgen? Am Bildschirmrand läuft die Timeline nur dann weiter (Kern `kanteFolgt`).
    func kanteFolgt(bewegungMs: Int) -> Bool {
        guard let z = zug, let a = ansicht else { return false }
        return a.kanteFolgt(teil: z.teil, seite: z.seite, umMs: SchnittAnsicht.kantenUm(seite: z.seite, bewegungMs: bewegungMs))
    }

    /// Loslassen: erst jetzt ändert sich der Film (eine Änderung, ein Schritt rückgängig). `gilt` = false: Die Geste wurde
    /// abgebrochen, alles bleibt, wie es war.
    func kanteEndet(gilt: Bool = true) {
        guard kanteAktiv, let z = zug else { return }
        kanteAktiv = false
        spieler.ziehenEndet()
        guard gilt, z.umMs != 0 else { return kanteFertig() }
        aendern({ a, jetzt in
            var w = a.kante(teil: z.teil, seite: z.seite, umMs: z.umMs, jetzt: jetzt)
            if w != nil { w?.text = SchnittTexte.kanteGezogen + " (" + SchnittTexte.sekunden(abs(z.umMs)) + ")" }
            return w
        }, danach: { arbeit, w in
            if w != nil, let s = arbeit.ansicht?.stueck(teil: z.teil) {
                // Der Zeiger bleibt an der Kante: am Anfang des Stücks oder auf seinem letzten Bild.
                arbeit.wunschMs = z.seite == .anfang ? s.filmVonMs : max(s.filmVonMs, s.filmBisMs - Self.bildMs)
                if z.seite == .anfang { arbeit.ruck = FilmRuck(nummer: arbeit.ruck.nummer + 1, ms: z.umMs) }
            }
            arbeit.kanteFertig()
        })
    }

    /// Ein Bild des Films (30 je Sekunde).
    private static let bildMs = 33

    private func kanteFertig() {
        zug = nil
        kanteOffen = false
        if raus == nil { woerter = [] }
    }

    /// Wo die gezogene Kante auf dem Streifen steht (Film-Zeit vor der Änderung).
    var kantenMs: Int? {
        guard let z = zug, let s = ansicht?.stueck(teil: z.teil) else { return nil }
        return z.seite == .anfang ? s.filmVonMs - z.umMs : s.filmBisMs + z.umMs
    }

    /// Das Bild genau an der gezogenen Kante (Kern).
    var kantenBild: SchnittBild? {
        guard let z = zug else { return nil }
        return ansicht?.kantenBild(teil: z.teil, seite: z.seite, umMs: z.umMs)
    }

    /// Nur für den Katalog: eine Kante, die gerade gezogen wird.
    func zeigeZug(_ z: KantenZug) {
        woerter = ansicht.map { Self.kantenWoerter($0, z.teil, z.seite) } ?? []
        zug = z
        kanteOffen = true
        kanteAktiv = true
    }

    // MARK: Stelle raus

    func rausBeginnt() {
        guard !kanteOffen, let teil = auswahl.teil, let r = ansicht?.rausAnfang(teil: teil, zeigerMs: zeigerMs) else { return }
        spieler.anhalten()
        woerter = ansicht?.woerter(teil: teil) ?? []
        raus = RausGriffe(teil: teil, vonMs: r.vonMs, bisMs: r.bisMs)
        werkzeug = .raus
    }

    /// Eine Stelle kam zurück: Die Griffe bleiben im Stück, die Wörter stehen neu.
    private func rausNeuLesen() {
        guard var r = raus, let a = ansicht, let s = a.stueck(teil: r.teil) else { return }
        woerter = a.woerter(teil: r.teil)
        r.vonMs = min(max(r.vonMs, s.filmVonMs), max(s.filmVonMs, s.filmBisMs - SchnittAnsicht.kuerzesteStelleMs))
        r.bisMs = min(max(r.bisMs, r.vonMs + SchnittAnsicht.kuerzesteStelleMs), s.filmBisMs)
        raus = r
    }

    /// Einen Griff ziehen; er bleibt im Stück und die Stelle mindestens so lang, wie der Kern verlangt.
    func rausGriff(anfang: Bool, ms: Int) {
        guard var r = raus, let s = ansicht?.stueck(teil: r.teil) else { return }
        let kurz = SchnittAnsicht.kuerzesteStelleMs
        if anfang {
            r.vonMs = min(max(ms, s.filmVonMs), r.bisMs - kurz)
        } else {
            r.bisMs = max(min(ms, s.filmBisMs), r.vonMs + kurz)
        }
        if r != raus { raus = r }
        griffMs = anfang ? r.vonMs : r.bisMs
    }

    /// Den Griff loslassen: Der Zeiger springt an seine Stelle.
    func rausGriffEndet() {
        guard let ms = griffMs else { return }
        griffMs = nil
        springen(zuMs: ms)
    }

    /// Über Wörter gewischt: vom einen bis zum anderen (Stellen in `woerter`).
    func rausWoerter(von: Int, bis: Int) {
        guard var r = raus, woerter.indices.contains(von), woerter.indices.contains(bis),
              let s = ansicht?.stelle(von: woerter[von], bis: woerter[bis], in: woerter) else { return }
        r.vonMs = s.vonMs
        r.bisMs = s.bisMs
        if r != raus { raus = r }
    }

    /// Das Bild, das das große Bild gerade statt des Films zeigt: genau an der gezogenen Kante oder am gezogenen Griff.
    var vorschauBild: SchnittBild? {
        if let b = kantenBild { return b }
        guard let ms = griffMs else { return nil }
        return ansicht?.film.bild(beiMs: ms)
    }

    func rausBestaetigt() {
        guard let r = raus else { return }
        rausAbbrechen()
        aendern({ a, jetzt in a.raus(vonMs: r.vonMs, bisMs: r.bisMs, jetzt: jetzt) },
                danach: { arbeit, w in if w != nil { arbeit.wunschMs = r.vonMs } })
    }

    func rausAbbrechen() {
        raus = nil
        griffMs = nil
        if werkzeug == .raus { werkzeug = .keins }
        if zug == nil { woerter = [] }
    }

    /// Nur für den Katalog: genau diese Stelle.
    func zeigeRaus(vonMs: Int, bisMs: Int) {
        rausBeginnt()
        raus?.vonMs = vonMs
        raus?.bisMs = bisMs
    }
}
