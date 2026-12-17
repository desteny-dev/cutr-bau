import Foundation
import Observation
import DrehKern

/// Ein Durchgang der Probe (Auftrag VG1): aufnehmen und dabei mithören.
/// Er hält den Stand für die Probe-Seite und schreibt am Ende den Ergebnis-Ordner:
/// Aufnahme, `ereignisse.jsonl`, `transkript.json`, `messung.json`.
@MainActor
@Observable
final class ProbeAblauf {
    enum Phase: Equatable {
        /// Die Kamera wird vorbereitet (Erlaubnis, Format).
        case bereitet
        case bereit
        case laeuft
        case stoppt
        /// Der Durchgang ist zu Ende, die Dateien liegen im Ordner.
        case fertig
        case fehler(String)
    }

    /// Ein Ereignis, bevor es seine Zeit im Clip bekommt (die Zeit steht erst nach dem Stoppen fest).
    struct Vorfall: Hashable {
        var uhrMs: Int
        var art: EreignisArt
        var daten: [String: JSONWert]
    }

    // Für die Seite
    private(set) var phase: Phase = .bereitet
    var weg: ZuhoerWeg = .a
    /// Schriftgröße in drei Stufen: 0, 1, 2.
    var schriftStufe = 1
    let saetze: [String]
    private(set) var aktuellerSatz = 0
    private(set) var dauerS = 0
    private(set) var akkuProzent = 0
    private(set) var speicherFreiGB = 0.0
    private(set) var hitze: Hitze = .normal
    private(set) var format = KameraFormat(breite: 0, hoehe: 0, bildrate: 0, codec: "", istZiel: false)
    private(set) var moeglichkeiten = ""
    private(set) var gehoerteWoerter = 0
    private(set) var meldung = ""
    private(set) var ordnerName = ""

    let ausruestung: ProbeAusruestung

    // Für den Durchgang
    @ObservationIgnored private var mitlesen: Mitlesen
    @ObservationIgnored private var zuhoerer: (any Zuhoerer)?
    @ObservationIgnored private var woerterTask: Task<Void, Never>?
    @ObservationIgnored private var taktTask: Task<Void, Never>?
    @ObservationIgnored private var abbruchTask: Task<Void, Never>?
    @ObservationIgnored private var ordner: URL?
    @ObservationIgnored private var vorfaelle: [Vorfall] = []
    @ObservationIgnored private var woerter: [Wort] = []
    @ObservationIgnored private var hitzeVerlauf: [ProbeMessung.Hitzepunkt] = []
    @ObservationIgnored private var nullUhr = 0
    @ObservationIgnored private var zuhoererStartUhr = 0
    @ObservationIgnored private var akkuVorher = 0
    @ObservationIgnored private var naechsteHitzeMs = 0
    @ObservationIgnored private var dreh = Kennung()
    @ObservationIgnored private var geraet = Kennung()
    @ObservationIgnored private var laufWeg: ZuhoerWeg = .a

    init(ausruestung: ProbeAusruestung, saetze: [String]) {
        self.ausruestung = ausruestung
        self.saetze = saetze
        mitlesen = Mitlesen(teile: ProbeText.teile(saetze: saetze), sprache: ProbeText.sprache)
    }

    // MARK: Vorbereiten

    /// Fragt die Erlaubnisse und bereitet die Kamera vor. Danach steht die Seite auf „bereit“.
    func vorbereiten() async {
        // Nur beim ersten Mal (oder nach einem Fehler): die Seite ruft es bei jedem Erscheinen.
        switch phase {
        case .bereitet, .fehler: break
        case .bereit, .laeuft, .stoppt, .fertig: return
        }
        phase = .bereitet
        do {
            try await ausruestung.bereitmachen()
        } catch let fehler as KameraFehlerMeldung {
            phase = .fehler(Self.text(fehler))
            return
        } catch {
            phase = .fehler(error.localizedDescription)
            return
        }
        format = await ausruestung.kamera.format()
        moeglichkeiten = ausruestung.moeglichkeiten()
        werteAuffrischen()
        phase = .bereit
    }

    // MARK: Start und Stopp

    /// Start: Zuhörer und Kamera starten, die Ton-Marke spielt.
    func starten() async {
        switch phase {
        case .bereit, .fertig, .fehler: break
        case .bereitet, .laeuft, .stoppt: return
        }
        meldung = ""
        let jetzt = Date()
        laufWeg = weg
        let name = ProbeOrdner.name(datum: jetzt, weg: laufWeg)
        let ziel = ausruestung.basisOrdner.appendingPathComponent(name, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        } catch {
            phase = .fehler("Der Ordner ließ sich nicht anlegen: \(error.localizedDescription)")
            return
        }
        ordner = ziel
        ordnerName = name
        await ausruestung.ordnerSetzen(ziel)

        // Zurücksetzen
        vorfaelle = []
        woerter = []
        hitzeVerlauf = []
        gehoerteWoerter = 0
        aktuellerSatz = 0
        dauerS = 0
        dreh = Kennung()
        geraet = Kennung()
        mitlesen = Mitlesen(teile: ProbeText.teile(saetze: saetze), sprache: ProbeText.sprache)
        format = await ausruestung.kamera.format()
        akkuVorher = GeraetWerte.akku().prozent
        werteAuffrischen()

        let abbrueche = await ausruestung.kamera.abbrueche()
        let hoerer = ausruestung.neuerZuhoerer(laufWeg)
        zuhoerer = hoerer
        let strom: AsyncStream<Wort>
        do {
            strom = try await hoerer.starten(sprache: ProbeText.sprache)
        } catch {
            zuhoerer = nil
            phase = .fehler("Der Zuhörer ließ sich nicht starten (Weg \(laufWeg.rawValue)): \(Self.text(error))")
            return
        }
        zuhoererStartUhr = ausruestung.uhrMs()
        do {
            try await ausruestung.kamera.starten(dateiname: ausruestung.dateiname)
        } catch {
            await hoerer.stoppen()
            zuhoerer = nil
            phase = .fehler("Die Aufnahme ließ sich nicht starten: \(Self.text(error))")
            return
        }
        nullUhr = ausruestung.uhrMs()
        phase = .laeuft

        vorfall(.tonMarke, ["stelle": .text("start")])
        ausruestung.piep()
        hitzeAnhaengen(zeitMs: 0)
        naechsteHitzeMs = Self.hitzeTaktMs

        woerterTask = Task { [weak self] in
            for await wort in strom {
                self?.gehoert(wort)
            }
        }
        taktTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                self?.takt()
            }
        }
        abbruchTask = Task { [weak self] in
            for await grund in abbrueche {
                await self?.stoppen(abbruch: grund)
            }
        }
    }

    /// Stopp: die Ton-Marke spielt, dann endet die Aufnahme, die Dateien werden geschrieben.
    func stoppen(abbruch: KameraAbbruch? = nil) async {
        guard phase == .laeuft else { return }
        phase = .stoppt
        taktTask?.cancel()
        abbruchTask?.cancel()
        if let abbruch {
            meldung = "Die Aufnahme endete von selbst: \(abbruch.rawValue)"
        } else {
            vorfall(.tonMarke, ["stelle": .text("stopp")])
            ausruestung.piep()
            if ausruestung.piepWartenMs > 0 {
                try? await Task.sleep(nanoseconds: UInt64(ausruestung.piepWartenMs) * 1_000_000)
            }
        }
        do {
            let clip = try await ausruestung.kamera.stoppen()
            await zuhoerer?.stoppen()
            await woerterTask?.value
            zuhoerer = nil
            let zustand = await ausruestung.kamera.zustand()
            try schreiben(clip: clip, verloreneBilder: zustand.verloreneBilder, abbruch: abbruch)
            werteAuffrischen()
            phase = .fertig
        } catch {
            await zuhoerer?.stoppen()
            zuhoerer = nil
            phase = .fehler("Das Stoppen schlug fehl: \(Self.text(error))")
        }
    }

    // MARK: Knöpfe im Durchgang

    /// „Weiter“: springt an den Anfang des nächsten Satzes.
    func weiter() {
        guard phase == .laeuft, !saetze.isEmpty else { return }
        let satz = min(aktuellerSatz + 1, saetze.count - 1)
        setzen(satz: satz, quelle: "knopf")
    }

    /// „Nochmal“: der Satz beginnt von vorn.
    func nochmal() {
        guard phase == .laeuft, !saetze.isEmpty else { return }
        mitlesen.satzAngetippt(teil: 0, satz: aktuellerSatz, zeitMs: laufZeitMs())
        vorfall(.neustartErkannt, ["quelle": .text("knopf"), "satz": .ganzzahl(aktuellerSatz)])
    }

    /// „Merken“: setzt einen Marker an diese Stelle.
    func merken() {
        guard phase == .laeuft else { return }
        vorfall(.merken, [:])
    }

    private func setzen(satz: Int, quelle: String) {
        mitlesen.satzAngetippt(teil: 0, satz: satz, zeitMs: laufZeitMs())
        aktuellerSatz = satz
        vorfall(.stelleImText, ["satz": .ganzzahl(satz), "quelle": .text(quelle)])
    }

    // MARK: Stimme

    /// Ein gehörtes Wort: die Stelle im Text rückt vor.
    func gehoert(_ wort: Wort) {
        guard phase == .laeuft || phase == .stoppt else { return }
        woerter.append(wort)
        gehoerteWoerter += 1
        let versatz = Self.versatzMs(weg: laufWeg, zuhoererStartUhr: zuhoererStartUhr, erstesBildUhr: nullUhr)
        let imClip = Wort(wort: wort.wort, vonMs: max(0, wort.vonMs + versatz), bisMs: max(0, wort.bisMs + versatz))
        let schritt = mitlesen.gehoert(imClip)
        if let neu = schritt.stelle.imText, neu.satz != aktuellerSatz {
            aktuellerSatz = neu.satz
            vorfall(.stelleImText, ["satz": .ganzzahl(neu.satz), "quelle": .text("stimme")])
        }
        if let neustart = schritt.neustart {
            vorfall(.neustartErkannt, ["quelle": .text("stimme"), "satz": .ganzzahl(neustart.satz)])
        }
    }

    // MARK: Takt

    static let hitzeTaktMs = 10_000

    private func takt() {
        guard phase == .laeuft else { return }
        let jetzt = laufZeitMs()
        dauerS = jetzt / 1000
        werteAuffrischen()
        if jetzt >= naechsteHitzeMs {
            hitzeAnhaengen(zeitMs: jetzt)
            naechsteHitzeMs += Self.hitzeTaktMs
        }
    }

    private func hitzeAnhaengen(zeitMs: Int) {
        hitzeVerlauf.append(ProbeMessung.Hitzepunkt(zeitMs: zeitMs, stufe: GeraetWerte.hitzeJetzt()))
    }

    private func werteAuffrischen() {
        akkuProzent = GeraetWerte.akku().prozent
        speicherFreiGB = Double(GeraetWerte.speicherFreiBytes()) / 1_000_000_000
        hitze = GeraetWerte.hitzeJetzt()
    }

    /// Zeit seit Start der Aufnahme in ms.
    private func laufZeitMs() -> Int {
        max(0, ausruestung.uhrMs() - nullUhr)
    }

    private func vorfall(_ art: EreignisArt, _ daten: [String: JSONWert]) {
        vorfaelle.append(Vorfall(uhrMs: ausruestung.uhrMs(), art: art, daten: daten))
    }

    // MARK: Rechnungen

    /// Wie viel später (+) oder früher (−) als der erste Bildpunkt der Ton des Zuhörers beginnt.
    /// Weg A: Der Ton der Aufnahme ist der Ton des Zuhörers, beide beginnen mit dem Clip (0).
    /// Weg B: Das eigene Mikrofon beginnt, wenn der Zuhörer startet (vor der Kamera).
    nonisolated static func versatzMs(weg: ZuhoerWeg, zuhoererStartUhr: Int, erstesBildUhr: Int) -> Int {
        switch weg {
        case .a: return 0
        case .b: return zuhoererStartUhr - erstesBildUhr
        }
    }

    /// Die Ereignisse mit ihrer Zeit im Clip: `aufnahme_start` bei 0, dazwischen die Vorfälle der Reihe nach, `aufnahme_ende` am Schluss.
    nonisolated static func ereignisse(
        vorfaelle: [Vorfall], nullUhr: Int, dauerMs: Int, dreh: Kennung, geraet: Kennung, abbruch: KameraAbbruch?
    ) -> [Ereignis] {
        var mitte: [Ereignis] = []
        for v in vorfaelle {
            mitte.append(Ereignis(drehId: dreh, geraetId: geraet, zeitMs: v.uhrMs - nullUhr, art: v.art, daten: v.daten))
        }
        // Stabil nach Zeit ordnen (gleiche Zeit: die Reihenfolge, in der sie geschahen).
        let geordnet = mitte.enumerated().sorted { links, rechts in
            links.element.zeitMs != rechts.element.zeitMs ? links.element.zeitMs < rechts.element.zeitMs : links.offset < rechts.offset
        }.map(\.element)
        var endeDaten: [String: JSONWert] = [:]
        if let abbruch { endeDaten["grund"] = .text(abbruch.rawValue) }
        let letzteZeit = geordnet.last?.zeitMs ?? 0
        let start = Ereignis(drehId: dreh, geraetId: geraet, zeitMs: 0, art: .aufnahmeStart)
        let ende = Ereignis(drehId: dreh, geraetId: geraet, zeitMs: max(dauerMs, letzteZeit), art: .aufnahmeEnde, daten: endeDaten)
        return [start] + geordnet + [ende]
    }

    // MARK: Schreiben

    private func schreiben(clip: KameraClip, verloreneBilder: Int, abbruch: KameraAbbruch?) throws {
        guard let ordner else { return }
        let null = clip.erstesBildMs != 0 ? clip.erstesBildMs : nullUhr

        let liste = Self.ereignisse(
            vorfaelle: vorfaelle, nullUhr: null, dauerMs: clip.dauerMs, dreh: dreh, geraet: geraet, abbruch: abbruch)
        try EreignisDatei.schreiben(liste).write(to: ordner.appendingPathComponent(ProbeOrdner.ereignisse), options: .atomic)

        let versatz = Self.versatzMs(weg: laufWeg, zuhoererStartUhr: zuhoererStartUhr, erstesBildUhr: null)
        let imClip = woerter.map { Wort(wort: $0.wort, vonMs: max(0, $0.vonMs + versatz), bisMs: max(0, $0.bisMs + versatz)) }
        let transkript = Transkript(clipId: Kennung(), sprache: ProbeText.sprache, woerter: imClip)
        try Kodierung.schreiben(transkript).write(to: ordner.appendingPathComponent(ProbeOrdner.transkript), options: .atomic)

        let groesse = (try? clip.datei.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        let messung = ProbeMessung(
            geraet: GeraetWerte.modell(), system: GeraetWerte.system(),
            breite: format.breite, hoehe: format.hoehe, bildrate: format.bildrate, codec: format.codec, istZiel: format.istZiel,
            weg: laufWeg.rawValue, sprache: ProbeText.sprache, dateiname: clip.datei.lastPathComponent,
            dauerMs: clip.dauerMs, dateigroesseBytes: groesse,
            akkuVorher: min(100, max(0, akkuVorher)), akkuNachher: min(100, max(0, GeraetWerte.akku().prozent)),
            hitze: hitzeVerlauf, verloreneBilder: verloreneBilder)
        try Kodierung.schreiben(messung).write(to: ordner.appendingPathComponent(ProbeOrdner.messung), options: .atomic)
    }

    // MARK: Texte

    static func text(_ fehler: any Error) -> String {
        switch fehler {
        case let k as KameraFehlerMeldung:
            switch k {
            case .laeuftSchon: return "Es läuft schon eine Aufnahme."
            case .laeuftNicht: return "Es läuft keine Aufnahme."
            case .dateinameUngueltig: return "Der Dateiname ist ungültig."
            case .keineKamera: return "Die Kamera fehlt oder ist nicht erlaubt."
            case .sonstiges(let satz): return satz
            }
        case let z as ZuhoererFehler:
            switch z {
            case .hoertSchon: return "Es hört schon jemand zu."
            case .spracheFehlt(let sprache): return "Die Sprache \(sprache) gibt es auf dem Gerät nicht."
            case .keineErlaubnis: return "Mikrofon oder Spracherkennung sind nicht erlaubt."
            case .sonstiges(let satz): return satz
            }
        default:
            return fehler.localizedDescription
        }
    }
}
