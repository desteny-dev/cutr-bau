import Foundation
import Testing
@testable import DrehKern

// Auftrag AF: Gedrehtes ist immer im Schnitt zu sehen. Eine Kamera braucht zum Starten und Stoppen Zeit, und jedes Mal anders
// lange. Diese Tests drehen mit so einer Kamera, die über jede Datei Buch führt, und vergleichen den Schnitt mit dem Buch.

/// Eine langsame Kamera: Start und Stopp dauern (die Uhr läuft dabei weiter). Sie schreibt die Datei sofort und führt Buch, wann
/// das erste und das letzte Bild wirklich entstanden.
actor BuchKamera: Kamera {
    struct Eintrag: Sendable {
        var dateiname: String
        var startUhrMs: Int
        /// nil: die Aufnahme wurde nie beendet (App weg).
        var endeUhrMs: Int?
    }

    private let ordner: URL
    private let uhr: HandUhr
    private(set) var buch: [Eintrag] = []
    private var laeuft = false
    private var startMs = 0
    private var stoppMs = 0
    private var naechsterStartScheitert = false
    /// false: Die Kamera kennt den Zeitpunkt des ersten Bildes nicht (`KameraClip.erstesBildMs` = 0).
    private let kenntErstesBild: Bool

    init(ordner: URL, uhr: HandUhr, kenntErstesBild: Bool = true) {
        self.ordner = ordner
        self.uhr = uhr
        self.kenntErstesBild = kenntErstesBild
    }

    func zustandBuch() -> [Eintrag] { buch }

    func verzoegern(startMs: Int, stoppMs: Int) {
        self.startMs = startMs
        self.stoppMs = stoppMs
    }

    func naechstenStartScheiternLassen() { naechsterStartScheitert = true }

    func format() async -> KameraFormat { TestKamera.zielFormat }

    func starten(dateiname: String) async throws {
        uhr.weiter(startMs)
        if naechsterStartScheitert {
            naechsterStartScheitert = false
            throw KameraFehlerMeldung.sonstiges("Die Kamera geht nicht an.")
        }
        guard !laeuft else { throw KameraFehlerMeldung.laeuftSchon }
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        try Data(dateiname.utf8).write(to: ordner.appendingPathComponent(dateiname), options: .withoutOverwriting)
        laeuft = true
        buch.append(Eintrag(dateiname: dateiname, startUhrMs: uhr.lesen(), endeUhrMs: nil))
    }

    func stoppen() async throws -> KameraClip {
        guard laeuft, let letzter = buch.last else { throw KameraFehlerMeldung.laeuftNicht }
        uhr.weiter(stoppMs)
        laeuft = false
        let ende = uhr.lesen()
        buch[buch.count - 1].endeUhrMs = ende
        return KameraClip(datei: ordner.appendingPathComponent(letzter.dateiname), start: Zeitpunkt(millisekunden: 1_765_000_000_000),
                          dauerMs: ende - letzter.startUhrMs, bildrate: 25,
                          erstesBildMs: kenntErstesBild ? letzter.startUhrMs : 0)
    }

    func zustand() async -> KameraZustand { TestKamera.ruheZustand }
    func abbrueche() async -> AsyncStream<KameraAbbruch> { AsyncStream { _ in } }
}

/// Ein losgefilmtes Video auf einem Gerät: der ganze echte Weg (Aufnahme-Dienst, Ablage, Ereignis-Datei, Schnitt) mit der `BuchKamera`.
final class AFLauf {
    let ordner: URL
    let speicher = SpeicherImArbeitsspeicher()
    let server = TestServer(uhr: AbgleichHilfe.uhr)
    let uhr = HandUhr(100_000)
    let video = OPHilfe.video()
    let dreh: Dreh
    let kenntErstesBild: Bool
    var plan: Plan
    var teil: Kennung
    var ablage: AufnahmeAblage
    var abgleich: AbgleichDienst
    var dienst: AufnahmeDienst
    var kamera: BuchKamera
    var steuerung: DrehSteuerung
    /// Kennt die App nach einem Neustart die Länge der Dateien (auf dem iPhone misst AVFoundation sie)?
    let misst: Bool
    /// Je Aufnahme (wie `dateien`), wie weit ihre Stelle höchstens daneben liegen darf: 0, wenn die Zeit des ersten Bildes bekannt
    /// ist; sonst so lange, wie die Kamera zum Starten brauchte.
    var spielraum: [Int] = []
    /// Je Aufnahme: so lange brauchte die Kamera zum Starten.
    var startDauer: [Int] = []
    /// Je Aufnahme: so viel war gefilmt, als Stopp (oder das Ende) kam. Was die Kamera danach noch schreibt, hat niemand gewollt.
    var bisStopp: [Int] = []
    /// Je Aufnahme (Nummer im Dreh ab 1, an Stelle 0) die Datei aus dem Buch und die Dreh-Zeit ihres ersten Bildes.
    var dateien: [(eintrag: BuchKamera.Eintrag, startDrehMs: Int)] = []

    init(kenntErstesBild: Bool = true, misst: Bool = true) async throws {
        let ordner = AufnahmeHilfe.frischerOrdner()
        self.misst = misst
        let erstes = Losfilmen.neuesStueck(plan: nil, video: video)
        self.ordner = ordner
        self.kenntErstesBild = kenntErstesBild
        self.plan = erstes.plan
        self.teil = erstes.teil.id
        self.dreh = KleinerDreh.dreh(erstes.plan, art: .dynamisch, teile: [])
        let g = try await Self.geraet(ordner: ordner, speicher: speicher, server: server, uhr: uhr, kenntErstesBild: kenntErstesBild,
                                      buch: nil)
        self.ablage = g.ablage
        self.abgleich = g.abgleich
        self.dienst = g.dienst
        self.kamera = g.kamera
        self.steuerung = await g.dienst.neuerDreh(dreh, plan: erstes.plan, einstellungen: Self.einstellungen, uhrMs: uhr.uhr)
    }

    static let einstellungen = SteuerungsEinstellungen(countdownMs: 0, videoKuerzel: "", erkennung: false)

    typealias Teile = (ablage: AufnahmeAblage, abgleich: AbgleichDienst, dienst: AufnahmeDienst, kamera: BuchKamera)

    static func geraet(ordner: URL, speicher: SpeicherImArbeitsspeicher, server: TestServer, uhr: HandUhr,
                       kenntErstesBild: Bool, buch: (@Sendable (URL) async -> Int)?) async throws -> Teile {
        let ablage = try AufnahmeAblage(ordner: ordner)
        let netz = TestNetz(server: server)
        try await netz.schnellAnmelden(email: "nathan@beispiel.test")
        let abgleich = try AbgleichDienst(speicher: speicher, netz: netz, uhr: AbgleichHilfe.uhr)
        let kamera = BuchKamera(ordner: ablage.filmOrdner, uhr: uhr, kenntErstesBild: kenntErstesBild)
        let dienst = AufnahmeDienst(ablage: ablage, kamera: kamera, zuhoerer: TestZuhoerer(woerter: []), abgleich: abgleich,
                                    geraetId: KleinerDreh.geraet, dateiLaenge: buch)
        return (ablage, abgleich, dienst, kamera)
    }

    /// Die App ist weg (auch mitten in der Aufnahme) und startet neu: Alles kommt aus dem, was auf dem Gerät liegt.
    func neustart() async throws {
        await steuerung.schliessen()
        let laeuft = await kamera.zustandBuch().last?.endeUhrMs == nil && !dateien.isEmpty
        if laeuft, dateien[dateien.count - 1].eintrag.endeUhrMs == nil {
            // Die Kamera schrieb bis zum Ende der App. Wann das erste Bild kam, hat niemand mehr aufgeschrieben.
            dateien[dateien.count - 1].eintrag.endeUhrMs = uhr.lesen()
            spielraum[dateien.count - 1] = startDauer[dateien.count - 1]
            bisStopp[dateien.count - 1] = uhr.lesen() - dateien[dateien.count - 1].eintrag.startUhrMs
        }
        uhr.weiter(5000)
        let laengen = dateiMs()
        let g = try await Self.geraet(ordner: ordner, speicher: speicher, server: server, uhr: uhr, kenntErstesBild: kenntErstesBild,
                                      buch: misst ? { @Sendable url in laengen[url.lastPathComponent] ?? 0 } : nil)
        ablage = g.ablage
        abgleich = g.abgleich
        dienst = g.dienst
        kamera = g.kamera
        steuerung = try await g.dienst.wiederaufnehmen(dreh, plan: plan, einstellungen: Self.einstellungen, uhrMs: uhr.uhr)
    }

    /// Die App geht kurz weg (oder ein Anruf kommt): Die Kamera beendet die Aufnahme.
    func appWechsel() async throws {
        let tipp = uhr.lesen()
        await steuerung.kameraAbbruch(.hintergrund)
        await buchHolen(stoppUhrMs: tipp)
    }

    /// Die wirkliche Länge jeder Datei, wie die App sie misst.
    func dateiMs() -> [String: Int] {
        var aus: [String: Int] = [:]
        for d in dateien { if let ende = d.eintrag.endeUhrMs { aus[d.eintrag.dateiname] = ende - d.eintrag.startUhrMs } }
        return aus
    }

    func aufraeumen() { try? FileManager.default.removeItem(at: ordner) }

    /// Start: ein neues Stück, oder (Nochmal in der Pause) dasselbe Stück. Gibt zurück, ob die Aufnahme läuft.
    @discardableResult
    func start(neuesStueck: Bool, startMs: Int, stoppMs: Int) async throws -> Bool {
        if neuesStueck, !dateien.isEmpty {
            let neu = Losfilmen.neuesStueck(plan: plan, video: video)
            plan = neu.plan
            teil = neu.teil.id
        }
        #expect(await steuerung.planErsetzen(plan))
        await steuerung.spanneSetzen(SpannenStart(bereichId: teil))
        await kamera.verzoegern(startMs: startMs, stoppMs: stoppMs)
        let vorher = await kamera.buch.count
        try await steuerung.teilStarten()
        let buch = await kamera.buch
        guard buch.count > vorher, let letzter = buch.last else { return false }
        let null = uhr.lesen() - (await steuerung.ansicht().zeitMs)
        dateien.append((letzter, letzter.startUhrMs - null))
        spielraum.append(kenntErstesBild ? 0 : startMs)
        startDauer.append(startMs)
        bisStopp.append(0)
        return true
    }

    /// Stopp (Pause). Danach steht im Buch das Ende der Datei.
    func stopp() async throws {
        let tipp = uhr.lesen()
        try await steuerung.pause()
        await buchHolen(stoppUhrMs: tipp)
    }

    func buchHolen(stoppUhrMs: Int) async {
        if let letzter = await kamera.buch.last, !dateien.isEmpty, dateien[dateien.count - 1].eintrag.dateiname == letzter.dateiname {
            dateien[dateien.count - 1].eintrag = letzter
            bisStopp[dateien.count - 1] = stoppUhrMs - letzter.startUhrMs
        }
    }

    struct Bild {
        let takes: [Take]
        let clips: [Clip]
        let stellen: [DateiStelle?]
        let film: Film
        let rohschnitt: Rohschnitt
        let stand: SchnittStand
    }

    /// Der Schnitt, so wie die App ihn rechnet (`AppZustand.schnittBearbeitung`: Länge der Dateien messen, laden, bauen).
    /// - Parameters:
    ///   - ordnen: bringt die Ereignisse in eine andere Reihenfolge (so, wie sie nach einem Abgleich kommen können).
    ///   - aendern: ändert die Clip-Einträge (so, wie ältere Builds sie schrieben).
    func schnitt(gemessen: Bool = true, ordnen: ([Ereignis]) -> [Ereignis] = { $0 }, aendern: (Clip) -> Clip = { $0 }) async throws -> Bild {
        let mit = DrehMitEreignissen(dreh: dreh, ereignisse: ordnen(try await abgleich.ereignisse(dreh: dreh.id)))
        var stand = SchnittLader.stand(plan: plan, video: video, drehs: [mit], dokument: nil, ordner: ordner,
                                       dateiMs: gemessen ? dateiMs() : [:])
        stand.clips = stand.clips.map(aendern)
        let ansicht = SchnittAnsicht(stand)
        let takes = TakeAbleitung.takes([mit])
        let stellen = takes.map {
            TakeWiedergabe.stelle(take: $0, dreh: mit, clips: stand.clips, vorhandeneDateien: stand.vorhandeneDateien)
        }
        return Bild(takes: takes, clips: stand.clips, stellen: stellen, film: ansicht.film, rohschnitt: ansicht.rohschnitt, stand: stand)
    }

    /// Alles, was am Schnitt nicht zum Buch passt (leer = jedes gedrehte Stück zeigt auf seine Datei, an die richtige Stelle).
    /// - Parameter weitere: Spielraum für jede Aufnahme zusätzlich (ältere Einträge ohne Zeit des ersten Bildes).
    func fehler(_ b: Bild, weitere: [Int]? = nil) -> [String] {
        var liste: [String] = []
        // Jede Datei mit Bild hat einen Take: Gedrehtes geht nie verloren. (Unter einer Sekunde ist es nach der Regel der Belegung keiner.)
        for (i, d) in dateien.enumerated() {
            guard bisStopp[i] >= max(Belegung.kuerzesteSpanneMs, spielraum[i] + 1) else { continue }
            if !b.takes.contains(where: { $0.clip == i + 1 && $0.bisMs > $0.vonMs }) {
                liste.append("Aufnahme \(i + 1) (\(d.eintrag.dateiname), \(bisStopp[i]) ms gefilmt): kein Take")
            }
        }
        for (take, stelle) in zip(b.takes, b.stellen) where take.bisMs > take.vonMs {
            guard dateien.indices.contains(take.clip - 1) else {
                liste.append("Take in Aufnahme \(take.clip): keine Datei im Buch")
                continue
            }
            let soll = dateien[take.clip - 1]
            let spielraumMs = max(spielraum[take.clip - 1], weitere?[take.clip - 1] ?? 0)
            let laenge = soll.eintrag.endeUhrMs.map { $0 - soll.eintrag.startUhrMs } ?? Int.max
            let von = max(0, take.vonMs - soll.startDrehMs)
            let bis = min(laenge, take.bisMs - soll.startDrehMs)
            guard bis > von + spielraumMs else { continue } // von diesem Take gibt es wirklich kein Bild
            guard let stelle else {
                liste.append("Take in Aufnahme \(take.clip): keine Stelle, Soll \(soll.eintrag.dateiname) \(von)–\(bis)")
                continue
            }
            if stelle.dateiname != soll.eintrag.dateiname { liste.append("Take in Aufnahme \(take.clip): falsche Datei \(stelle.dateiname)") }
            if abs(stelle.vonMs - von) > spielraumMs || abs(stelle.bisMs - bis) > spielraumMs {
                liste.append("Take in Aufnahme \(take.clip): \(stelle.vonMs)–\(stelle.bisMs) statt \(von)–\(bis)")
            }
        }
        for stueck in b.film.stuecke {
            // Der Take, den der Rohschnitt an dieser Stelle zeigt, und nur seine Datei.
            let roh = b.rohschnitt.stuecke.first { $0.teilId == stueck.teilId && $0.filmVonMs <= stueck.filmVonMs && stueck.filmVonMs < $0.filmBisMs }
            let gewaehlt = b.takes.filter { $0.teilId == stueck.teilId && $0.vonMs == roh?.take.vonMs && $0.bisMs == roh?.take.bisMs }
            let namen = Set(gewaehlt.compactMap { take in
                dateien.indices.contains(take.clip - 1) ? dateien[take.clip - 1].eintrag.dateiname : nil
            })
            guard let bild = stueck.bild else {
                liste.append("Film-Stück ab \(stueck.filmVonMs): Aufnahme fehlt")
                continue
            }
            if !namen.contains(bild.dateiname) { liste.append("Film-Stück ab \(stueck.filmVonMs): falsche Datei \(bild.dateiname)") }
            if let soll = dateien.first(where: { $0.eintrag.dateiname == bild.dateiname }), let ende = soll.eintrag.endeUhrMs,
               bild.vonMs < 0 || bild.bisMs > ende - soll.eintrag.startUhrMs {
                liste.append("Film-Stück ab \(stueck.filmVonMs): \(bild.vonMs)–\(bild.bisMs) liegt nicht in der Datei")
            }
        }
        let gedreht = Set(b.takes.filter { $0.bisMs > $0.vonMs }.map { $0.teilId })
        let gezeigt = Set(b.film.stuecke.map { $0.teilId })
        if !gedreht.isSubset(of: gezeigt) { liste.append("\(gedreht.subtracting(gezeigt).count) gedrehte Stücke nicht im Film") }
        // Der gesicherte Film ist so lang wie der angezeigte und hat überall Bild (keine leere Stelle).
        let plan = b.film.spurPlan(.bild, dateiMs: dateiMs())
        if b.film.fehlende.isEmpty, plan.contains(where: { !$0.istDatei }) { liste.append("Im gesicherten Film fehlt Bild: \(plan)") }
        return liste
    }
}

@Suite("Auftrag AF: Gedrehtes ist immer im Schnitt zu sehen", .serialized)
struct AFTests {
    @Test("Wie im Rundgang bau_gh25: drei Aufnahmen, Start 3 ms, nur der erste Stopp langsam, einmal Nochmal: jedes Stück hat sein Bild")
    func wieImRundgang() async throws {
        let l = try await AFLauf()
        defer { l.aufraeumen() }
        try await l.start(neuesStueck: true, startMs: 3, stoppMs: 500)
        l.uhr.weiter(1500)
        try await l.stopp()
        l.uhr.weiter(2000)
        try await l.start(neuesStueck: true, startMs: 3, stoppMs: 0)
        l.uhr.weiter(1200)
        try await l.steuerung.nochmal()
        l.uhr.weiter(4000)
        try await l.stopp()
        l.uhr.weiter(2000)
        try await l.start(neuesStueck: true, startMs: 3, stoppMs: 0)
        l.uhr.weiter(1800)
        try await l.stopp()

        let b = try await l.schnitt()
        #expect(b.takes.count == 4)
        #expect(b.film.stuecke.count == 3)
        let fehler = l.fehler(b)
        #expect(fehler.isEmpty, "\(fehler)")
    }

    /// Ein zufälliger Dreh-Tag: Start, Nochmal, Weiter, Stopp, App-Wechsel, Neustart, Abgleich, gescheiterter Start, jedes Mal mit einer
    /// anders langsamen Kamera. Danach stimmt der Schnitt mit dem Buch der Kamera überein, auch mit gemischten Ereignissen.
    @Test("Viele zufällige Abläufe: Jedes gedrehte Stück zeigt auf seine Datei, an die richtige Stelle", arguments: 0..<8)
    func zufall(gruppe: Int) async throws {
        for lauf in 0..<25 {
            let saat = UInt64(gruppe * 1000 + lauf + 1)
            var z = BelegungZufall(saat &* 0x9E37_79B9)
            let l = try await AFLauf(kenntErstesBild: z.ja(75))
            defer { l.aufraeumen() }
            var weg: [String] = []
            var laeuft = false
            for _ in 0..<z.zahl(4...16) {
                if !laeuft {
                    switch z.zahl(1...10) {
                    case 1:
                        weg.append("Neustart")
                        try await l.neustart()
                    case 2:
                        weg.append("Abgleich")
                        _ = await l.abgleich.ereignisseSenden()
                        _ = await l.abgleich.abgleichen()
                    case 3:
                        weg.append("Start scheitert")
                        await l.kamera.naechstenStartScheiternLassen()
                        let ging = try await l.start(neuesStueck: z.ja(70), startMs: z.zahl(0...900), stoppMs: 0)
                        #expect(!ging)
                    default:
                        let neu = z.ja(65)
                        let start = z.ja(30) ? z.zahl(0...5) : z.zahl(0...1500)
                        let stopp = z.ja(30) ? 0 : z.zahl(0...900)
                        weg.append((neu ? "Start " : "Nochmal-Start ") + "\(start)/\(stopp)")
                        laeuft = try await l.start(neuesStueck: neu, startMs: start, stoppMs: stopp)
                        #expect(laeuft)
                    }
                    l.uhr.weiter(z.zahl(0...3000))
                    continue
                }
                let ms = z.ja(20) ? z.zahl(0...30) : z.zahl(30...6000)
                l.uhr.weiter(ms)
                switch z.zahl(1...10) {
                case 1...3:
                    weg.append("\(ms) Nochmal")
                    try await l.steuerung.nochmal()
                case 4:
                    weg.append("\(ms) Weiter")
                    let tipp = l.uhr.lesen()
                    try await l.steuerung.weiter()
                    // Am letzten Stück heißt Weiter „fertig“: Die Aufnahme hält an.
                    laeuft = await l.kamera.zustandBuch().last?.endeUhrMs == nil
                    if !laeuft { await l.buchHolen(stoppUhrMs: tipp) }
                case 5:
                    weg.append("\(ms) App-Wechsel")
                    try await l.appWechsel()
                    laeuft = false
                case 6:
                    weg.append("\(ms) App weg, Neustart")
                    try await l.neustart()
                    laeuft = false
                case 7:
                    weg.append("\(ms) Abgleich")
                    _ = await l.abgleich.ereignisseSenden()
                default:
                    weg.append("\(ms) Stopp")
                    try await l.stopp()
                    laeuft = false
                }
            }
            if laeuft {
                l.uhr.weiter(700)
                try await l.stopp()
            }
            let wie = "Saat \(saat): " + weg.joined(separator: " · ")
            let b = try await l.schnitt()
            let fehler = l.fehler(b)
            #expect(fehler.isEmpty, "\(wie) → \(fehler)")
            // Dieselben Ereignisse in anderer Reihenfolge und doppelt: derselbe Schnitt.
            var misch = z
            let m = try await l.schnitt(ordnen: { alle in alle.shuffled(using: &misch) })
            let gemischt = l.fehler(m)
            #expect(gemischt.isEmpty, "\(wie), gemischt → \(gemischt)")
            // Alte Drehs: Ihre Einträge nennen weder die Aufnahme noch die Zeit des ersten Bildes. Jede Aufnahme hatte dort ihren Eintrag.
            if !weg.contains("Start scheitert"), !weg.contains(where: { $0.hasSuffix("App weg, Neustart") }) {
                let alt = l.fehler(try await l.schnitt(aendern: { clip in
                    var c = clip
                    c.aufnahmeId = nil
                    c.startDrehMs = nil
                    return c
                }), weitere: l.startDauer)
                #expect(alt.isEmpty, "\(wie), alte Einträge → \(alt)")
            }
        }
    }

    @Test("App-Wechsel oder Neustart mitten in einer stummen Aufnahme: Das Stück bleibt, so lang wie gefilmt")
    func appWegMittenDrin() async throws {
        for neustart in [false, true] {
            let l = try await AFLauf()
            defer { l.aufraeumen() }
            try await l.start(neuesStueck: true, startMs: 300, stoppMs: 0)
            l.uhr.weiter(4000)
            if neustart { try await l.neustart() } else { try await l.appWechsel() }
            l.uhr.weiter(1000)
            try await l.start(neuesStueck: true, startMs: 20, stoppMs: 0)
            l.uhr.weiter(2000)
            try await l.stopp()
            let b = try await l.schnitt()
            let fehler = l.fehler(b)
            #expect(fehler.isEmpty, "Neustart \(neustart): \(fehler)")
            #expect(b.film.stuecke.count == 2)
            #expect(b.film.fehlende.isEmpty)
            let erstes = b.film.stuecke.first?.bild
            #expect((erstes?.bisMs ?? 0) - (erstes?.vonMs ?? 0) >= 3700, "Neustart \(neustart)")
        }
    }

    @Test("Ist die Datei kürzer als eingetragen, sind Schnitt und gesicherter Film so lang wie die Datei")
    func kuerzereDatei() async throws {
        let l = try await AFLauf()
        defer { l.aufraeumen() }
        for ms in [2000, 3000] {
            try await l.start(neuesStueck: true, startMs: 0, stoppMs: 0)
            l.uhr.weiter(ms)
            try await l.stopp()
            l.uhr.weiter(500)
        }
        let voll = try await l.schnitt(gemessen: false)
        // Wie im Rundgang bau_gh26: Die zweite Datei endet früher, als die Aufnahme dauerte.
        l.dateien[1].eintrag.endeUhrMs = l.dateien[1].eintrag.startUhrMs + 1900
        let kurz = try await l.schnitt()
        #expect(voll.film.dauerMs - kurz.film.dauerMs == 1100)
        #expect(kurz.film.fehlende.isEmpty)
        let spur = kurz.film.spurPlan(.bild, dateiMs: l.dateiMs())
        #expect(spur.allSatisfy { $0.istDatei })
        #expect(kurz.film.stuecke.last?.bild?.bisMs == 1900)
        // Eine Datei ohne Inhalt fehlt, und die andere bleibt da.
        l.dateien[1].eintrag.endeUhrMs = l.dateien[1].eintrag.startUhrMs
        let leer = try await l.schnitt()
        #expect(leer.film.stuecke.first?.bild != nil)
        let satz = SchnittLader.befund(leer.stand, film: leer.film, rohschnitt: leer.rohschnitt) ?? ""
        #expect(leer.film.fehlende.count == 1)
        #expect(satz.contains("Zeit außerhalb der Datei"), "\(satz)")
    }

    @Test("Fehlt ein Bild, nennt das Protokoll je Stück den Grund: keine Zuordnung, Zeit außerhalb der Datei, Datei nicht da")
    func gruende() async throws {
        let l = try await AFLauf()
        defer { l.aufraeumen() }
        for _ in 0..<4 {
            try await l.start(neuesStueck: true, startMs: 0, stoppMs: 0)
            l.uhr.weiter(2000)
            try await l.stopp()
            l.uhr.weiter(500)
        }
        let gut = try await l.schnitt()
        #expect(SchnittLader.befund(gut.stand, film: gut.film, rohschnitt: gut.rohschnitt) == nil)

        // Datei 2 ist weg; Eintrag 3 gehört zu einer Aufnahme, die es nicht gibt; Eintrag 4 beginnt lange nach seinem Take.
        try FileManager.default.removeItem(at: l.ablage.filmOrdner.appendingPathComponent(l.dateien[1].eintrag.dateiname))
        let dritte = l.dateien[2].eintrag.dateiname
        let vierte = l.dateien[3].eintrag.dateiname
        var stand = try await l.schnitt(aendern: { clip in
            var c = clip
            if c.dateiname == dritte { c.aufnahmeId = Kennung() }
            if c.dateiname == vierte { c.startDrehMs = 900_000 }
            return c
        }).stand
        stand.dokument = nil
        let ansicht = SchnittAnsicht(stand)
        let satz = SchnittLader.befund(stand, film: ansicht.film, rohschnitt: ansicht.rohschnitt) ?? ""
        #expect(satz.contains("3 von 4 Stücken ohne Bild"), "\(satz)")
        #expect(satz.contains("Stück 2: Take 1 in Aufnahme 2: Datei nicht da"), "\(satz)")
        #expect(satz.contains("Stück 3: Take 1 in Aufnahme 3: keine Zuordnung"), "\(satz)")
        #expect(satz.contains("Stück 4: Take 1 in Aufnahme 4: Zeit außerhalb der Datei"), "\(satz)")
        #expect(satz.contains("\(vierte) 900000–902000 ms"), "\(satz)")
    }
}
