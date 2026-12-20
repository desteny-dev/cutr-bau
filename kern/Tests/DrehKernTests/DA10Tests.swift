import Foundation
import Testing
@testable import DrehKern

// Auftrag DA10: die Dreh-Steuerung für den dynamischen Dreh (Start mit Bereich, Wörter → laufende Erkennung, Tipps → sichere Grenzen,
// Pause → End-Durchgang → `takes_erkannt`, Wiederaufnehmen nach einem Absturz), einmal mit und einmal ohne Erkennung.
// Erwartete Zahlen kommen aus dem Code selbst (die Erkennung danach, `Erkennung.erkennen`) oder aus dem Vergleich der beiden Läufe,
// nicht aus dem Kopf. Die Wörter sind der Text des Plans, in Reihenfolge laut gelesen.

/// Ein Dreh der Art `dynamisch` mit Test-Kamera, Hand-Uhr und Sammler; spricht Sätze Wort für Wort in die Steuerung.
final class DA10Lauf {
    let uhr: HandUhr
    let plan: Plan
    let dreh: Dreh
    let einstellungen: SteuerungsEinstellungen
    let sammler: Sammler
    var steuerung: DrehSteuerung
    /// Beginn jeder Aufnahme (Dreh-Zeit), Aufnahme 1 an Stelle 0.
    var clipStarts: [Int] = []
    /// Was in jeder Aufnahme gesprochen wurde (Zeit ab Anfang der Aufnahme), Aufnahme 1 an Stelle 0.
    var gesprochen: [[Wort]] = []
    /// Was schon vor einem Neustart geschrieben stand.
    var vorher: [Ereignis] = []

    init(erkennung: Bool, plan: Plan = SteuerungBau.plan()) {
        let uhr = HandUhr(Buehne.uhrAnfang)
        let dreh = KleinerDreh.dreh(plan, art: .dynamisch, teile: [])
        let einstellungen = SteuerungsEinstellungen(countdownMs: 3000, erkennung: erkennung)
        let sammler = Sammler()
        self.uhr = uhr
        self.plan = plan
        self.dreh = dreh
        self.einstellungen = einstellungen
        self.sammler = sammler
        self.steuerung = DrehSteuerung.neu(
            dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet,
            kamera: TestKamera(ordner: Buehne.ordner, uhrMs: uhr.uhr), zuhoerer: TestZuhoerer(woerter: []),
            einstellungen: einstellungen, uhrMs: uhr.uhr, senke: { neu in await sammler.dazu(neu) })
    }

    /// Nach einem Absturz: neue Steuerung aus den Ereignissen und den Transkripten (`wiederaufnehmen`).
    init(nachAbsturz alt: DA10Lauf) async {
        let uhr = alt.uhr
        uhr.weiter(1000) // die App war eine Sekunde aus; diese Zeit zählt im Dreh nicht
        let sammler = Sammler()
        let bisher = await alt.sammler.lesen()
        let transkripte = alt.gesprochen.map { Transkript(clipId: Kennung(), sprache: "en", woerter: $0) }
        let ergebnis = DrehSteuerung.wiederaufnehmen(
            dreh: alt.dreh, plan: alt.plan, geraetId: KleinerDreh.geraet, ereignisse: bisher,
            kamera: TestKamera(ordner: Buehne.ordner, uhrMs: uhr.uhr), zuhoerer: TestZuhoerer(woerter: []),
            einstellungen: alt.einstellungen, uhrMs: uhr.uhr, senke: { neu in await sammler.dazu(neu) },
            transkripte: transkripte)
        self.uhr = uhr
        self.plan = alt.plan
        self.dreh = alt.dreh
        self.einstellungen = alt.einstellungen
        self.sammler = sammler
        self.steuerung = ergebnis.steuerung
        self.clipStarts = alt.clipStarts
        self.gesprochen = alt.gesprochen
        self.vorher = bisher + ergebnis.neueEreignisse
        self.neueNachAbsturz = ergebnis.neueEreignisse
    }

    /// Die Ereignisse, die `wiederaufnehmen` selbst geschrieben hat (nur nach einem Absturz).
    var neueNachAbsturz: [Ereignis] = []

    /// Alle Ereignisse des Drehs bisher (vor einem Neustart und danach).
    func alle() async -> [Ereignis] {
        vorher + (await sammler.lesen())
    }

    func jetzt() async -> Int { await steuerung.ansicht().zeitMs }

    /// Die Uhr auf die Dreh-Zeit `ms` stellen (nie zurück).
    func zeit(_ ms: Int) async {
        let jetzt = await self.jetzt()
        if ms > jetzt { uhr.weiter(ms - jetzt) }
    }

    /// Eine Aufnahme beginnen: Countdown, dann Kamera an.
    func aufnahmeBeginnen() async throws {
        try await steuerung.teilStarten()
        uhr.weiter(einstellungen.countdownMs)
        await steuerung.tick()
        clipStarts.append(await jetzt())
        gesprochen.append([])
    }

    /// Spricht den Text: jedes Wort 300 ms, dazwischen 100 ms; beginnt 300 ms nach jetzt. Gibt das Ende des letzten Wortes zurück.
    @discardableResult
    func sagen(_ text: String) async -> Int {
        var ab = await jetzt() + 300
        let start = clipStarts[clipStarts.count - 1]
        for roh in text.split(separator: " ") {
            let wort = String(roh.filter { $0.isLetter })
            let bis = ab + 300
            await zeit(bis)
            let imClip = Wort(wort: wort, vonMs: ab - start, bisMs: bis - start)
            gesprochen[gesprochen.count - 1].append(imClip)
            await steuerung.woertGehoert(imClip)
            ab = bis + 100
        }
        await steuerung.tick()
        return ab - 100
    }

    /// Wartet 600 ms nach dem letzten Wort (mehr als die Doppeltipp-Sperre) und gibt dann die Zeit zurück (für einen Tipp).
    func pauseMachen() async -> Int {
        let t = await jetzt() + 600
        await zeit(t)
        return t
    }

    /// Alle Wörter des Drehs, Zeit ab Start des Drehs.
    func woerterImDreh() -> [Wort] {
        var alle: [Wort] = []
        for (i, liste) in gesprochen.enumerated() {
            for w in liste { alle.append(Wort(wort: w.wort, vonMs: w.vonMs + clipStarts[i], bisMs: w.bisMs + clipStarts[i])) }
        }
        return alle
    }
}

enum DA10Hilfe {
    /// Takes in einer Form zum Vergleichen (ohne Kennung; die ändert sich bei jeder Rechnung).
    static func form(_ takes: [ErkannterTake]) -> [String] {
        takes.map { "\($0.bereichId.text) \($0.vonMs) \($0.bisMs)" }
    }

    static func formPruefen(_ stuecke: [PruefStueck]) -> [String] {
        stuecke.map { "\($0.vonMs) \($0.bisMs) \($0.grund.rawValue)" }
    }

    /// Die `takes_erkannt` eines Drehs in der Reihenfolge der Ereignisse.
    static func ergebnisse(_ ereignisse: [Ereignis]) -> [TakesErkannt] {
        ereignisse.compactMap { e -> TakesErkannt? in
            if case .takesErkannt(let t)? = e.dynamisch { return t }
            return nil
        }
    }

    static func arten(_ ereignisse: [Ereignis]) -> [EreignisArt] {
        ereignisse.map { $0.art }
    }
}

@Suite("Dynamischer Dreh in der Steuerung (DA10)")
struct DA10Tests {
    let t1 = SteuerungBau.t1
    let t2 = SteuerungBau.t2
    let t3 = SteuerungBau.t3

    /// Aufnahme 1: alles der Reihe nach laut gelesen, ein Weiter nach jedem Teil, am Ende Pause.
    /// Aufnahme 2: wie 1, aber nach dem letzten Weiter wird noch der letzte Teil gesprochen; dann stürzt die App ab.
    /// Danach: Aufnahme 3 aus der Pause, der letzte Teil, dann Fertig.
    @Test("Drei Aufnahmen und ein Absturz, mit und ohne Erkennung", arguments: [true, false])
    func dreiAufnahmenUndAbsturz(erkennung: Bool) async throws {
        var lauf = DA10Lauf(erkennung: erkennung)
        #expect(await lauf.steuerung.ansicht().phase == .bereit)

        // Aufnahme 1
        try await lauf.aufnahmeBeginnen()
        await lauf.sagen("Hello there my friend. Welcome to the shop.")
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.weiter()
        await lauf.sagen("Today we cast a ring.")
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.weiter()
        await lauf.sagen("That is all for now.")
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.weiter()
        if erkennung {
            // Mit Erkennung heißt Weiter nur „das passt“: Die App hört, wohin es geht, und kennt kein „Fertig“.
            #expect(await lauf.steuerung.ansicht().phase == .aufnahme)
            await lauf.zeit(await lauf.pauseMachen())
            try await lauf.steuerung.pause()
        }
        #expect(await lauf.steuerung.ansicht().phase == .pause)
        let nachEins = await lauf.alle()
        #expect(DA10Hilfe.ergebnisse(nachEins).count == 1)

        // Aufnahme 2: Absturz mitten im letzten Teil, nach dem letzten Tipp. Ohne Erkennung steht der Zeiger nach „Fertig“ beim letzten
        // Teil; die Pille holt ihn zum ersten zurück (mit Erkennung bleibt er dort, die Pille ändert nichts).
        lauf.uhr.weiter(5000)
        try await lauf.aufnahmeBeginnen()
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.pille(t1.id)
        await lauf.zeit(await lauf.pauseMachen())
        await lauf.sagen("Hello there my friend. Welcome to the shop.")
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.weiter()
        await lauf.sagen("Today we cast a ring.")
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.weiter()
        let letztesWortEnde = await lauf.sagen("That is all for now.")
        let vorAbsturz = await lauf.alle()
        #expect(DA10Hilfe.ergebnisse(vorAbsturz).count == 1)

        // Absturz: die App startet neu
        lauf = await DA10Lauf(nachAbsturz: lauf)
        let nachholen = lauf.neueNachAbsturz
        #expect(await lauf.steuerung.ansicht().phase == .pause)
        let ende2 = nachholen.first { $0.art == .aufnahmeEnde }
        let zweiterStart = lauf.clipStarts[1]
        #expect(ende2?.zeitMs == zweiterStart + lauf.gesprochen[1].map { $0.bisMs }.max()! + Erkennung.randMs)
        #expect((ende2?.zeitMs ?? 0) > letztesWortEnde)
        #expect(DA10Hilfe.ergebnisse(nachholen).count == 1)

        // Aufnahme 3
        lauf.uhr.weiter(2000)
        try await lauf.aufnahmeBeginnen()
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.pille(t3.id)
        await lauf.sagen("That is all for now.")
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.fertig()
        #expect(await lauf.steuerung.ansicht().phase == .fertig)

        // Ergebnis: je Aufnahme genau ein `takes_erkannt`, und der Schalter steht in jedem Start
        let alle = await lauf.alle()
        let ergebnisse = DA10Hilfe.ergebnisse(alle)
        #expect(ergebnisse.map { $0.clip } == [1, 2, 3])
        let starts = alle.filter { $0.art == .aufnahmeStart }
        #expect(starts.count == 3)
        for s in starts { #expect(s.aufnahmeErkennung == erkennung) }
        #expect(alle.filter { $0.art == .takeStart }.isEmpty)

        // Jedes Ergebnis ist das der Erkennung danach aus denselben Ereignissen und Wörtern
        let woerter = lauf.woerterImDreh()
        for r in ergebnisse {
            let eingang = Erkennung.eingang(plan: lauf.plan, woerter: woerter, ereignisse: alle, clip: r.clip, sprache: "en")
            let danach = Erkennung.erkennen(try #require(eingang))
            #expect(DA10Hilfe.form(r.takes) == DA10Hilfe.form(danach.takes))
            #expect(DA10Hilfe.formPruefen(r.pruefen) == DA10Hilfe.formPruefen(danach.pruefen))
        }

        // Laut gelesen: Aufnahme 1 gibt drei Takes in der Reihenfolge des Plans, Aufnahme 2 ebenso (der letzte Teil nach dem letzten Tipp), Aufnahme 3 hat den letzten
        let ids = [t1.id, t2.id, t3.id]
        #expect(ergebnisse[0].takes.map { $0.bereichId } == ids)
        #expect(ergebnisse[1].takes.map { $0.bereichId } == ids)
        #expect(ergebnisse[2].takes.map { $0.bereichId } == [t3.id])
        // Auch der Teil nach dem letzten Tipp ist da: sein Take reicht bis zum Ende der abgestürzten Aufnahme (Ende des Wortes + Rand)
        let letzter = try #require(ergebnisse[1].takes.last)
        #expect(letzter.bisMs <= (ende2?.zeitMs ?? 0))
        #expect(letzter.bisMs > letztesWortEnde - 1000)
    }

    @Test("Mit und ohne Erkennung dieselbe Folge von Bereichen")
    func gleicheFolgeMitUndOhne() async throws {
        var folgen: [[String]] = []
        for erkennung in [true, false] {
            let lauf = DA10Lauf(erkennung: erkennung)
            try await lauf.aufnahmeBeginnen()
            await lauf.sagen("Hello there my friend. Welcome to the shop.")
            await lauf.zeit(await lauf.pauseMachen())
            try await lauf.steuerung.weiter()
            await lauf.sagen("Today we cast a ring.")
            await lauf.zeit(await lauf.pauseMachen())
            try await lauf.steuerung.pause()
            let ergebnisse = DA10Hilfe.ergebnisse(await lauf.alle())
            #expect(ergebnisse.count == 1)
            folgen.append(ergebnisse[0].takes.map { $0.bereichId.text })
        }
        #expect(folgen[0] == folgen[1])
        #expect(folgen[0].count == 2)
    }

    // MARK: Zeiger, Tipps, Pille

    @Test("Ohne Erkennung rückt Weiter den Zeiger; am Ende heißt es Fertig und macht Pause")
    func zeigerOhneErkennung() async throws {
        let lauf = DA10Lauf(erkennung: false)
        try await lauf.aufnahmeBeginnen()
        #expect(await lauf.steuerung.bereichZeiger() == t1.id)
        await lauf.sagen("Hello there my friend.")
        await lauf.zeit(await lauf.pauseMachen())
        let a = try await lauf.steuerung.weiter()
        #expect(DA10Hilfe.arten(a) == [.grenze])
        #expect(await lauf.steuerung.bereichZeiger() == t2.id)
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.weiter()
        #expect(await lauf.steuerung.bereichZeiger() == t3.id)
        await lauf.zeit(await lauf.pauseMachen())
        let ende = try await lauf.steuerung.weiter()
        // Weiter auf dem letzten Bereich: Tipp, Pause, Aufnahme-Ende und das Ergebnis, alles in einem Zug
        #expect(DA10Hilfe.arten(ende) == [.grenze, .pause, .aufnahmeEnde, .takesErkannt])
        #expect(await lauf.steuerung.ansicht().phase == .pause)
        #expect(await lauf.steuerung.bereichZeiger() == t3.id)
    }

    @Test("Mit Erkennung bleibt der Zeiger stehen; Nochmal lässt ihn immer stehen")
    func zeigerMitErkennung() async throws {
        let lauf = DA10Lauf(erkennung: true)
        try await lauf.aufnahmeBeginnen()
        let start = await lauf.steuerung.bereichZeiger()
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.weiter()
        #expect(await lauf.steuerung.bereichZeiger() == start)
        await lauf.zeit(await lauf.pauseMachen())
        let n = try await lauf.steuerung.nochmal()
        #expect(DA10Hilfe.arten(n) == [.grenze])
        #expect(await lauf.steuerung.bereichZeiger() == start)
        #expect(await lauf.steuerung.ansicht().phase == .aufnahme)
    }

    @Test("Ein zweites Weiter binnen 0,5 s wird verschluckt")
    func doppeltipp() async throws {
        let lauf = DA10Lauf(erkennung: false)
        try await lauf.aufnahmeBeginnen()
        await lauf.zeit(await lauf.pauseMachen())
        let erstes = try await lauf.steuerung.weiter()
        lauf.uhr.weiter(DrehAblauf.doppeltippMs)
        let zweites = try await lauf.steuerung.weiter()
        #expect(erstes.count == 1)
        #expect(zweites.isEmpty)
        lauf.uhr.weiter(1)
        let drittes = try await lauf.steuerung.weiter()
        #expect(drittes.count >= 1)
    }

    @Test("Pille: der Zeiger springt; ein unbekannter Bereich geht nicht; Nochmal ohne Zeiger geht")
    func pille() async throws {
        let lauf = DA10Lauf(erkennung: false)
        try await lauf.aufnahmeBeginnen()
        await lauf.zeit(await lauf.pauseMachen())
        let p = try await lauf.steuerung.pille(t3.id)
        #expect(DA10Hilfe.arten(p) == [.grenze])
        #expect(await lauf.steuerung.bereichZeiger() == t3.id)
        let fehler = await SteuerungHilfe.wurf { _ = try await lauf.steuerung.pille(Kennung()) }
        #expect(fehler as? SteuerungsFehler == .unbekannterBereich)
        // Der laufende Stand der Erkennung ist zu sehen, solange die Aufnahme läuft
        #expect(await lauf.steuerung.laufenderStand() != nil)
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.pause()
        #expect(await lauf.steuerung.laufenderStand() == nil)
    }

    @Test("Pille außerhalb der Auswahl: die Erkennung nimmt den Bereich dazu")
    func pilleAusserhalb() async throws {
        let lauf = DA10Lauf(erkennung: true)
        // Auswahl: nur Teil 1 (aufnahme_start mit Bereich); die Pille springt zu Teil 3
        try await lauf.steuerung.teilStarten()
        lauf.uhr.weiter(lauf.einstellungen.countdownMs)
        await lauf.steuerung.tick()
        lauf.clipStarts.append(await lauf.jetzt())
        lauf.gesprochen.append([])
        await lauf.sagen("Hello there my friend. Welcome to the shop.")
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.pille(t3.id)
        await lauf.sagen("That is all for now.")
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.pause()
        let ergebnisse = DA10Hilfe.ergebnisse(await lauf.alle())
        #expect(ergebnisse.count == 1)
        let bereiche = ergebnisse[0].takes.map { $0.bereichId }
        #expect(bereiche.contains(t3.id))
    }

    @Test("Eine andere Art kennt keine Pille")
    func pilleNurDynamisch() async throws {
        let b = Buehne.neu()
        let fehler = await SteuerungHilfe.wurf { _ = try await b.steuerung.pille(SteuerungBau.t1.id) }
        #expect(fehler as? SteuerungsFehler == .nurDynamisch)
    }

    // MARK: Weiterdrehen und Wiederaufnehmen

    @Test("Nach einer Pause beginnt die nächste Aufnahme beim Zeiger")
    func fortsetzenBeimZeiger() async throws {
        let lauf = DA10Lauf(erkennung: false)
        try await lauf.aufnahmeBeginnen()
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.weiter()
        let zeiger = await lauf.steuerung.bereichZeiger()
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.pause()
        lauf.uhr.weiter(1000)
        try await lauf.aufnahmeBeginnen()
        let starts = await lauf.alle().filter { $0.art == .aufnahmeStart }
        #expect(starts.count == 2)
        #expect(starts[0].aufnahmeBereichId == nil)
        #expect(starts[1].aufnahmeBereichId == zeiger)
        #expect(starts[1].aufnahmeAbHier)
    }

    @Test("Der Schalter Erkennung gilt ab der nächsten Aufnahme")
    func schalterGiltAbNaechsterAufnahme() async throws {
        let lauf = DA10Lauf(erkennung: true)
        try await lauf.aufnahmeBeginnen()
        await lauf.steuerung.erkennungSchalten(false)
        #expect(await lauf.steuerung.erkennungIstAn() == false)
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.pause()
        lauf.uhr.weiter(1000)
        try await lauf.aufnahmeBeginnen()
        let starts = await lauf.alle().filter { $0.art == .aufnahmeStart }
        #expect(starts.map { $0.aufnahmeErkennung } == [true, false])
    }

    @Test("Wiederaufnehmen trägt ein Ergebnis nur einmal nach")
    func nachtragenNurEinmal() async throws {
        let lauf = DA10Lauf(erkennung: true)
        try await lauf.aufnahmeBeginnen()
        await lauf.sagen("Hello there my friend. Welcome to the shop.")
        let erster = await DA10Lauf(nachAbsturz: lauf)
        #expect(DA10Hilfe.ergebnisse(erster.neueNachAbsturz).count == 1)
        // Die Ereignisse stehen jetzt in der Datei; ein zweiter Absturz direkt danach ergänzt nichts mehr
        let zweiter = await DA10Lauf(nachAbsturz: erster)
        #expect(zweiter.neueNachAbsturz.isEmpty)
    }

    @Test("Ohne Wörter der abgestürzten Aufnahme: leeres Ergebnis aus den Tipps, die Aufnahme bleibt nicht ohne Eintrag")
    func ohneWoerter() async throws {
        let lauf = DA10Lauf(erkennung: false)
        try await lauf.aufnahmeBeginnen()
        await lauf.zeit(await lauf.pauseMachen())
        try await lauf.steuerung.weiter()
        lauf.gesprochen[0] = []
        let neu = await DA10Lauf(nachAbsturz: lauf)
        #expect(DA10Hilfe.ergebnisse(neu.neueNachAbsturz).count == 1)
        #expect(await neu.steuerung.ansicht().phase == .pause)
    }

    @Test("Die anderen Arten schreiben kein takes_erkannt und keine Grenze")
    func andereArtenUnberuehrt() async throws {
        let b = Buehne.neu()
        try await b.starten()
        await b.zeit(2000)
        try await b.steuerung.weiter()
        await b.zeit(4000)
        try await b.steuerung.pause()
        let alle = await b.steuerung.ereignisse()
        #expect(alle.filter { $0.art == .grenze || $0.art == .takesErkannt }.isEmpty)
        #expect(alle.contains { $0.art == .takeStart })
    }
}
