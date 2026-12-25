import Foundation
import Testing
@testable import DrehKern

// Auftrag VK2: die Dreh-Steuerung (Kamera, Zuhörer und Ablauf zusammen), geprüft mit Test-Kamera und Test-Zuhörer.
// Zeit: eine Uhr von Hand (`HandUhr`); die Dreh-Zeit 0 ist das Ende des ersten Countdowns. Erwartete Zahlen stehen fest
// im Test (Sekunden des Skripts) oder kommen aus dem Code selbst (Vergleich vorher/nachher), nicht aus dem Kopf.

/// Ein erfundener Plan mit gesprochenem Text.
enum SteuerungBau {
    static let t1 = Teil(titel: "Anfang", art: .sprechen, text: ["Hello there my friend.", "Welcome to the shop."])
    static let t2 = Teil(titel: "Mitte", art: .sprechen, text: ["Today we cast a ring."])
    static let t3 = Teil(titel: "Ende", art: .sprechen, text: ["That is all for now."])

    static func plan() -> Plan {
        PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [t1, t2, t3])])
    }
}

/// Sammelt, was die Steuerung an die Senke gibt (so, wie die App es an die Ereignis-Datei hängt).
actor Sammler {
    private var liste: [Ereignis] = []

    func dazu(_ neu: [Ereignis]) { liste += neu }
    func lesen() -> [Ereignis] { liste }
}

/// Ein Zuhörer, der nicht starten kann (keine Erlaubnis).
struct StummerZuhoerer: Zuhoerer {
    func starten(sprache: String) async throws -> AsyncStream<Wort> { throw ZuhoererFehler.keineErlaubnis }
    func stoppen() async {}
}

/// Alles, was ein Test braucht: Uhr, Kamera, Zuhörer, Steuerung.
struct Buehne {
    static let uhrAnfang = 100_000
    static let ordner = URL(fileURLWithPath: "/tmp/cutr-steuerung-test", isDirectory: true)

    let uhr: HandUhr
    let kamera: TestKamera
    let zuhoerer: any Zuhoerer
    let sammler: Sammler
    let plan: Plan
    let dreh: Dreh
    let einstellungen: SteuerungsEinstellungen
    let steuerung: DrehSteuerung

    static func neu(plan: Plan = SteuerungBau.plan(), teile: [Teil]? = nil, art: DrehArt = .teilFuerTeil,
                    countdownMs: Int = 3000, endWort: String? = nil, textModus: DrehTextModus = .ablesen,
                    zuhoerer: (any Zuhoerer)? = nil, uhr: HandUhr = HandUhr(Buehne.uhrAnfang)) -> Buehne {
        let dreh = KleinerDreh.dreh(plan, art: art, teile: teile?.map { $0.id })
        let kamera = TestKamera(ordner: ordner, uhrMs: uhr.uhr)
        let ohren: any Zuhoerer = zuhoerer ?? TestZuhoerer(woerter: [])
        let sammler = Sammler()
        let einstellungen = SteuerungsEinstellungen(countdownMs: countdownMs, endWort: endWort)
        let steuerung = DrehSteuerung.neu(
            dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet, kamera: kamera, zuhoerer: ohren,
            textModus: textModus, einstellungen: einstellungen, uhrMs: uhr.uhr,
            senke: { neu in await sammler.dazu(neu) })
        return Buehne(uhr: uhr, kamera: kamera, zuhoerer: ohren, sammler: sammler, plan: plan, dreh: dreh,
                      einstellungen: einstellungen, steuerung: steuerung)
    }

    /// Teil starten und den Countdown abwarten: danach läuft die Kamera, Dreh-Zeit 0.
    @discardableResult
    func starten() async throws -> [Ereignis] {
        let erste = try await steuerung.teilStarten()
        uhr.weiter(einstellungen.countdownMs)
        let zweite = await steuerung.tick()
        return erste + zweite
    }

    /// Die Uhr auf die Dreh-Zeit `ms` stellen (nie zurück).
    func zeit(_ ms: Int) async {
        let jetzt = await steuerung.ansicht().zeitMs
        uhr.weiter(ms - jetzt)
    }

    func ansicht() async -> SteuerungsAnsicht { await steuerung.ansicht() }

    /// Die App stürzt ab und startet neu: neue Kamera, neuer Zuhörer, Stand aus den Ereignissen (`wiederaufnehmen`).
    func abgestuerzt() async -> (buehne: Buehne, neue: [Ereignis]) {
        let alt = await steuerung.ereignisse()
        uhr.weiter(1000) // die App war eine Sekunde aus; diese Zeit zählt im Dreh nicht
        let kameraNeu = TestKamera(ordner: Buehne.ordner, uhrMs: uhr.uhr)
        let ohren: any Zuhoerer = TestZuhoerer(woerter: [])
        let sammlerNeu = Sammler()
        let ergebnis = DrehSteuerung.wiederaufnehmen(
            dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet, ereignisse: alt, kamera: kameraNeu,
            zuhoerer: ohren, einstellungen: einstellungen, uhrMs: uhr.uhr,
            senke: { neu in await sammlerNeu.dazu(neu) })
        let neu = Buehne(uhr: uhr, kamera: kameraNeu, zuhoerer: ohren, sammler: sammlerNeu, plan: plan, dreh: dreh,
                         einstellungen: einstellungen, steuerung: ergebnis.steuerung)
        return (neu, ergebnis.neueEreignisse)
    }
}

enum SteuerungHilfe {
    /// Wartet (höchstens etwa 5 s), bis die Bedingung gilt. Nur für Wege über einen Strom (Kamera, Zuhörer).
    static func warten(_ bedingung: () async -> Bool) async -> Bool {
        for _ in 0..<500 {
            if await bedingung() { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return await bedingung()
    }

    /// Der Fehler, den ein Befehl wirft (nil, wenn er geht).
    static func wurf(_ block: () async throws -> Void) async -> Error? {
        do {
            try await block()
            return nil
        } catch {
            return error
        }
    }

    static func arten(_ ereignisse: [Ereignis]) -> [String] {
        ereignisse.map { $0.art.rawValue }
    }
}

@Suite("Dreh-Steuerung (VK2)")
struct SteuerungTests {
    typealias Hilfe = SteuerungHilfe

    // MARK: Ein Teil mit Nochmal und Weiter

    @Test("Teil starten: Countdown, dann Kamera an; Nochmal und Weiter; Merken")
    func teilMitNochmalUndWeiter() async throws {
        let b = Buehne.neu()
        let a0 = await b.ansicht()
        #expect(a0.phase == .bereit)
        #expect(a0.teilZahl == 3)
        #expect(a0.teilId == nil)

        let sofort = try await b.steuerung.teilStarten()
        #expect(sofort.isEmpty)
        let imCountdown = await b.ansicht()
        #expect(imCountdown.phase == .countdown)
        #expect(imCountdown.countdownRestMs == 3000)
        #expect(imCountdown.zeitMs == 0)

        b.uhr.weiter(2999)
        let nochNicht = await b.steuerung.tick()
        #expect(nochNicht.isEmpty)
        let fastDa = await b.ansicht()
        #expect(fastDa.countdownRestMs == 1)
        let kameraVorher = await b.kamera.zustand()
        #expect(kameraVorher.nimmtAuf == false)

        b.uhr.weiter(1)
        let start = await b.steuerung.tick()
        #expect(KleinerDreh.zeitUndArt(start) == ["0 aufnahme_start", "0 take_start"])
        let kameraDa = await b.kamera.zustand()
        #expect(kameraDa.nimmtAuf == true)
        let a1 = await b.ansicht()
        #expect(a1.phase == .aufnahme)
        #expect(a1.teilId == SteuerungBau.t1.id)
        #expect(a1.teilNummer == 1)
        #expect(a1.takeNummer == 1)
        #expect(a1.satz == 0)
        #expect(a1.satzZahl == 2)
        #expect(a1.zeigt == .text)
        #expect(a1.countdownRestMs == nil)
        #expect(a1.aufnahmeLaeuft)
        #expect(a1.clipZahl == 1)
        #expect(a1.hinweis == nil)

        await b.zeit(14000)
        let nochmal = try await b.steuerung.nochmal()
        #expect(KleinerDreh.zeitUndArt(nochmal) == ["14000 take_ende", "14000 take_start"])
        let a2 = await b.ansicht()
        #expect(a2.teilId == SteuerungBau.t1.id)
        #expect(a2.takeNummer == 2)
        #expect(a2.zeitMs == 14000)
        #expect(a2.zeitText == DauerText.uhr(ms: 14000))

        await b.zeit(31000)
        let weiter = try await b.steuerung.weiter()
        #expect(KleinerDreh.zeitUndArt(weiter) == ["31000 take_ende", "31000 take_start"])
        let a3 = await b.ansicht()
        #expect(a3.teilId == SteuerungBau.t2.id)
        #expect(a3.teilNummer == 2)
        #expect(a3.takeNummer == 1)
        #expect(a3.satzZahl == 1)
        #expect(a3.rueckgaengigRestMs == 5000)
        #expect(a3.phase == .aufnahme)

        await b.zeit(33000)
        let a4 = await b.ansicht()
        #expect(a4.rueckgaengigRestMs == 3000)

        await b.zeit(40000)
        let merken = try await b.steuerung.merken()
        #expect(KleinerDreh.zeitUndArt(merken) == ["40000 merken"])
        let a5 = await b.ansicht()
        #expect(a5.rueckgaengigRestMs == nil)

        // Die Senke hat jedes Ereignis genau einmal bekommen, in derselben Reihenfolge.
        let gesammelt = await b.sammler.lesen()
        let alle = await b.steuerung.ereignisse()
        #expect(gesammelt == alle)
        // Die Bilanz kommt unverändert aus dem Kern; die Seite rechnet nichts.
        let ablauf = await b.steuerung.ablaufStand()
        let ausDemKern = Bilanz.berechnen(plan: b.plan, drehs: [ablauf.mitEreignissen])
        #expect(a5.bilanz == ausDemKern)
        #expect(a5.bilanzText == ausDemKern.text)
    }

    @Test("Nochmal und Weiter vor dem Start gehen nicht; Befehle im Countdown gehen nicht")
    func befehleZurUnzeit() async throws {
        let b = Buehne.neu()
        let vorStart = await Hilfe.wurf { try await b.steuerung.weiter() }
        #expect((vorStart as? DrehFehler) == DrehFehler.nichtMoeglich(.bereit))

        try await b.steuerung.teilStarten()
        let imCountdown = await Hilfe.wurf { try await b.steuerung.weiter() }
        #expect((imCountdown as? SteuerungsFehler) == SteuerungsFehler.countdownLaeuft)
        let nochEinmal = await Hilfe.wurf { try await b.steuerung.teilStarten() }
        #expect((nochEinmal as? SteuerungsFehler) == SteuerungsFehler.countdownLaeuft)

        await b.steuerung.countdownAbbrechen()
        let a = await b.ansicht()
        #expect(a.phase == .bereit)
        b.uhr.weiter(10_000)
        let nichts = await b.steuerung.tick()
        #expect(nichts.isEmpty)
        let kamera = await b.kamera.zustand()
        #expect(kamera.nimmtAuf == false)
    }

    // MARK: Ende eines Takes: Wort und Doppeltipp, Nachlauf von 5 s

    @Test("Ende per Wort: Die Kamera stoppt erst nach 5 s")
    func endePerWort() async throws {
        let b = Buehne.neu(teile: [SteuerungBau.t3], endWort: "next")
        try await b.starten()
        await b.zeit(40000)
        await b.steuerung.woertGehoert(Wort(wort: "Next", vonMs: 39600, bisMs: 40000))
        let nachWort = await b.steuerung.ereignisse().suffix(1)
        #expect(KleinerDreh.zeitUndArt(Array(nachWort)) == ["40000 take_ende"])

        let a = await b.ansicht()
        #expect(a.phase == .nachlauf)
        #expect(a.nachlaufRestMs == 5000)
        #expect(a.aufnahmeLaeuft)
        let l1 = await b.kamera.zustand()
        #expect(l1.nimmtAuf == true)

        await b.zeit(44999)
        let zuFrueh = await b.steuerung.tick()
        #expect(zuFrueh.isEmpty)
        let a2 = await b.ansicht()
        #expect(a2.nachlaufRestMs == 1)
        #expect(a2.phase == .nachlauf)
        let l2 = await b.kamera.zustand()
        #expect(l2.nimmtAuf == true)
        let clipsFrueh = await b.steuerung.abgeschlosseneClips()
        #expect(clipsFrueh.isEmpty)

        await b.zeit(45000)
        let ende = await b.steuerung.tick()
        #expect(KleinerDreh.zeitUndArt(ende) == ["45000 aufnahme_ende"])
        let l3 = await b.kamera.zustand()
        #expect(l3.nimmtAuf == false)
        let a3 = await b.ansicht()
        #expect(a3.phase == .fertig)
        #expect(a3.nachlaufRestMs == nil)
        #expect(a3.aufnahmeLaeuft == false)
        #expect(a3.hinweis == nil)
        let clips = await b.steuerung.abgeschlosseneClips()
        #expect(clips.count == 1)
        #expect(clips.first?.dauerMs == 45000)
        let marke = Clipname.marke(dreh: b.dreh.id)
        #expect(clips.first?.datei.lastPathComponent == "D13_L01_D_001_\(marke).mov")
        #expect(a3.bilanz.aufgenommenMs == 45000)
        let gesammelt = await b.sammler.lesen()
        let alle = await b.steuerung.ereignisse()
        #expect(gesammelt == alle)
    }

    @Test("Ende per Wort aus dem Strom des Zuhörers; ein Wort aus dem Text beendet nichts")
    func endePerWortAusDemStrom() async throws {
        // Das Wort kommt vom Zuhörer, sobald die Aufnahme läuft.
        let ohren = TestZuhoerer(woerter: [Wort(wort: "next", vonMs: 500, bisMs: 900)])
        let b = Buehne.neu(teile: [SteuerungBau.t3], countdownMs: 0, endWort: "next", zuhoerer: ohren)
        try await b.starten()
        let da = await Hilfe.warten { await b.steuerung.ereignisse().count == 3 }
        #expect(da)
        let alle = await b.steuerung.ereignisse()
        #expect(KleinerDreh.zeitUndArt(alle) == ["0 aufnahme_start", "0 take_start", "0 take_ende"])
        let a = await b.ansicht()
        #expect(a.phase == .nachlauf)
        let gehoert = await b.steuerung.gehoerteWoerter()
        #expect(gehoert == 1)
        let sprache = await ohren.letzteSprache
        #expect(sprache == "en")

        // Steht das Wort im Text des Teils, wird es dort gesprochen: kein Ende.
        let mitWort = Teil(titel: "Mit Wort", art: .sprechen, text: ["Next we pour the metal."])
        let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [mitWort])])
        let c = Buehne.neu(plan: plan, countdownMs: 0, endWort: "next")
        try await c.starten()
        await c.zeit(1000)
        await c.steuerung.woertGehoert(Wort(wort: "next", vonMs: 500, bisMs: 900))
        let vorher = await c.steuerung.ereignisse()
        #expect(vorher.map { $0.art } == [.aufnahmeStart, .takeStart])
        let ac = await c.ansicht()
        #expect(ac.phase == .aufnahme)
        #expect(ac.stelle?.imText?.satz == 0)
        #expect(ac.stelle?.imText?.wort == 0)
    }

    @Test("Ende per Doppeltipp: das zweite Weiter wird verschluckt, die Kamera läuft 5 s nach")
    func endePerDoppeltipp() async throws {
        let b = Buehne.neu(teile: [SteuerungBau.t3])
        try await b.starten()
        await b.zeit(40000)
        let erstes = try await b.steuerung.weiter()
        #expect(KleinerDreh.zeitUndArt(erstes) == ["40000 take_ende"])
        await b.zeit(40300)
        let zweites = try await b.steuerung.weiter()
        #expect(zweites.isEmpty)
        let nachDoppel = await b.steuerung.ereignisse()
        #expect(nachDoppel.count == 3)
        let l1 = await b.kamera.zustand()
        #expect(l1.nimmtAuf == true)

        await b.zeit(45000)
        let ende = await b.steuerung.tick()
        #expect(KleinerDreh.zeitUndArt(ende) == ["45000 aufnahme_ende"])
        let l2 = await b.kamera.zustand()
        #expect(l2.nimmtAuf == false)

        // Ein Weiter nach dem Ende ist kein Doppeltipp mehr, sondern geht nicht.
        await b.zeit(46000)
        let spaet = await Hilfe.wurf { try await b.steuerung.weiter() }
        #expect((spaet as? DrehFehler) == DrehFehler.nichtMoeglich(.fertig))
    }

    // MARK: Rückgängig, Pause, Fertig

    @Test("Rückgängig im Nachlauf: dieselbe Aufnahme läuft weiter, das Ende kommt erst nach dem nächsten Weiter")
    func rueckgaengigImNachlauf() async throws {
        let b = Buehne.neu(teile: [SteuerungBau.t2, SteuerungBau.t3])
        try await b.starten()
        await b.zeit(30000)
        try await b.steuerung.weiter()
        await b.zeit(40000)
        try await b.steuerung.weiter()
        let imNachlauf = await b.ansicht()
        #expect(imNachlauf.phase == .nachlauf)
        #expect(imNachlauf.rueckgaengigRestMs == 5000)

        await b.zeit(43000)
        let zurueck = try await b.steuerung.rueckgaengig()
        #expect(KleinerDreh.zeitUndArt(zurueck) == ["43000 rueckgaengig"])
        let a = await b.ansicht()
        #expect(a.phase == .aufnahme)
        #expect(a.teilId == SteuerungBau.t3.id)
        #expect(a.nachlaufRestMs == nil)
        #expect(a.aufnahmeLaeuft)
        let l1 = await b.kamera.zustand()
        #expect(l1.nimmtAuf == true)

        // Auch lange danach stoppt nichts von selbst.
        await b.zeit(60000)
        let nichts = await b.steuerung.tick()
        #expect(nichts.isEmpty)
        let l2 = await b.kamera.zustand()
        #expect(l2.nimmtAuf == true)

        try await b.steuerung.weiter()
        await b.zeit(65000)
        let ende = await b.steuerung.tick()
        #expect(KleinerDreh.zeitUndArt(ende) == ["65000 aufnahme_ende"])
        let clips = await b.steuerung.abgeschlosseneClips()
        #expect(clips.count == 1)
        #expect(clips.first?.dauerMs == 65000)
        let a2 = await b.ansicht()
        #expect(a2.phase == .fertig)
        #expect(a2.bilanz.anzahl(.gut) == 2)
    }

    @Test("Rückgängig nach 5 s geht nicht; nach dem Ende der Aufnahme auch nicht")
    func rueckgaengigZuSpaet() async throws {
        let b = Buehne.neu(teile: [SteuerungBau.t3])
        try await b.starten()
        await b.zeit(40000)
        try await b.steuerung.weiter()
        // Niemand hat `tick()` gerufen: Die Frist ist trotzdem vorbei.
        await b.zeit(46000)
        let zuSpaet = await Hilfe.wurf { try await b.steuerung.rueckgaengig() }
        #expect((zuSpaet as? DrehFehler) == DrehFehler.zuSpaet)
        let l1 = await b.kamera.zustand()
        #expect(l1.nimmtAuf == true)
        let a = await b.ansicht()
        #expect(a.rueckgaengigRestMs == nil)

        let ende = await b.steuerung.tick()
        #expect(KleinerDreh.zeitUndArt(ende) == ["46000 aufnahme_ende"])
        let nichts = await Hilfe.wurf { try await b.steuerung.rueckgaengig() }
        #expect((nichts as? DrehFehler) == DrehFehler.nichtsRueckgaengig)
    }

    @Test("Fertig im Nachlauf beendet die Aufnahme sofort; Fertig im Take bricht den Take ab")
    func fertig() async throws {
        let b = Buehne.neu(teile: [SteuerungBau.t3])
        try await b.starten()
        await b.zeit(40000)
        try await b.steuerung.weiter()
        await b.zeit(42000)
        let fertig = try await b.steuerung.fertig()
        #expect(KleinerDreh.zeitUndArt(fertig) == ["42000 aufnahme_ende"])
        let l = await b.kamera.zustand()
        #expect(l.nimmtAuf == false)
        let a = await b.ansicht()
        #expect(a.phase == .fertig)
        let danach = await Hilfe.wurf { try await b.steuerung.rueckgaengig() }
        #expect((danach as? DrehFehler) == DrehFehler.nichtsRueckgaengig)

        let c = Buehne.neu(countdownMs: 0)
        try await c.starten()
        await c.zeit(8000)
        let mitten = try await c.steuerung.fertig()
        #expect(KleinerDreh.zeitUndArt(mitten) == ["8000 take_ende", "8000 aufnahme_ende"])
        let ac = await c.ansicht()
        #expect(ac.phase == .fertig)
        let clips = await c.steuerung.abgeschlosseneClips()
        #expect(clips.count == 1)
        #expect(clips.first?.dauerMs == 8000)
    }

    @Test("Pause: Kamera aus, Teil starten geht mit einem neuen Clip beim selben Teil weiter")
    func pauseUndWeiter() async throws {
        let b = Buehne.neu()
        try await b.starten()
        await b.zeit(10000)
        let pause = try await b.steuerung.pause()
        #expect(KleinerDreh.zeitUndArt(pause) == ["10000 take_ende", "10000 pause", "10000 aufnahme_ende"])
        let a = await b.ansicht()
        #expect(a.phase == .pause)
        #expect(a.aufnahmeLaeuft == false)
        let l = await b.kamera.zustand()
        #expect(l.nimmtAuf == false)

        try await b.steuerung.teilStarten()
        let imCountdown = await b.ansicht()
        #expect(imCountdown.phase == .countdown)
        b.uhr.weiter(3000)
        let neu = await b.steuerung.tick()
        #expect(KleinerDreh.zeitUndArt(neu) == ["13000 aufnahme_start", "13000 take_start"])
        let a2 = await b.ansicht()
        #expect(a2.teilId == SteuerungBau.t1.id)
        #expect(a2.takeNummer == 2)
        #expect(a2.clipZahl == 2)

        await b.zeit(20000)
        try await b.steuerung.pause()
        let clips = await b.steuerung.abgeschlosseneClips()
        let namen = clips.map { $0.datei.lastPathComponent }
        let marke = Clipname.marke(dreh: b.dreh.id)
        #expect(namen == ["D13_L01_D_001_\(marke).mov", "D13_L01_D_002_\(marke).mov"])
        #expect(clips.map { $0.dauerMs } == [10000, 7000])
    }

    // MARK: Fehler als Zustand

    @Test("Abbruch der Kamera, jeder Grund: Clip bleibt, Aufnahme endet am letzten Ereignis, Dreh in Pause, ein Satz")
    func abbruchJederGrund() async throws {
        let saetze: [KameraAbbruch: String] = [
            .anruf: "Aufnahme gestoppt: Anruf",
            .speicherVoll: "Aufnahme gestoppt: Speicher voll",
            .hitze: "Aufnahme gestoppt: Gerät zu heiß",
            .hintergrund: "Aufnahme gestoppt: App im Hintergrund",
        ]
        #expect(saetze.count == KameraAbbruch.allCases.count)
        for grund in KameraAbbruch.allCases {
            let b = Buehne.neu(teile: [SteuerungBau.t2, SteuerungBau.t3])
            try await b.starten()
            await b.zeit(10000)
            try await b.steuerung.weiter()
            await b.zeit(20000)
            await b.kamera.abbruchAusloesen(grund)
            // Der Abbruch kommt über den Strom der Kamera.
            let pause = await Hilfe.warten { await b.ansicht().phase == .pause }
            #expect(pause, "Grund \(grund.rawValue)")

            let alle = await b.steuerung.ereignisse()
            #expect(KleinerDreh.zeitUndArt(alle) == [
                "0 aufnahme_start", "0 take_start", "10000 take_ende", "10000 take_start",
                "10000 take_ende", "10000 pause", "10000 aufnahme_ende",
            ], "Grund \(grund.rawValue)")
            let a = await b.ansicht()
            #expect(a.hinweis == saetze[grund], "Grund \(grund.rawValue)")
            #expect(a.aufnahmeLaeuft == false)
            #expect(a.teilId == SteuerungBau.t3.id)
            let clips = await b.steuerung.abgeschlosseneClips()
            #expect(clips.count == 1, "Grund \(grund.rawValue)")
            #expect(clips.first?.dauerMs == 20000, "Grund \(grund.rawValue)")
            let gesammelt = await b.sammler.lesen()
            #expect(gesammelt == alle, "Grund \(grund.rawValue)")

            // Weitermachen: Der Hinweis verschwindet, ein neuer Clip beginnt beim selben Teil.
            try await b.steuerung.teilStarten()
            let imCountdown = await b.ansicht()
            #expect(imCountdown.hinweis == nil)
            b.uhr.weiter(3000)
            let neu = await b.steuerung.tick()
            #expect(KleinerDreh.zeitUndArt(neu) == ["23000 aufnahme_start", "23000 take_start"])
        }
    }

    @Test("Abbruch im Nachlauf: Der Dreh bleibt fertig; ohne Aufnahme oder doppelt passiert nichts")
    func abbruchImNachlaufUndSonst() async throws {
        let b = Buehne.neu(teile: [SteuerungBau.t3])
        let ohneAufnahme = await b.steuerung.kameraAbbruch(.anruf)
        #expect(ohneAufnahme.isEmpty)
        let a0 = await b.ansicht()
        #expect(a0.hinweis == nil)

        try await b.starten()
        await b.zeit(40000)
        try await b.steuerung.weiter()
        await b.zeit(42000)
        let ende = await b.steuerung.kameraAbbruch(.speicherVoll)
        #expect(KleinerDreh.zeitUndArt(ende) == ["40000 aufnahme_ende"])
        let a = await b.ansicht()
        #expect(a.phase == .fertig)
        #expect(a.hinweis == "Aufnahme gestoppt: Speicher voll")
        let clips = await b.steuerung.abgeschlosseneClips()
        #expect(clips.count == 1)
        #expect(clips.first?.dauerMs == 42000)

        let nochmal = await b.steuerung.kameraAbbruch(.speicherVoll)
        #expect(nochmal.isEmpty)
        let alle = await b.steuerung.ereignisse()
        #expect(alle.count == 4)
    }

    @Test("Speicher: unter 2 GB eine Warnung, unter 500 MB endet der Clip")
    func speicherGrenzen() async throws {
        let b = Buehne.neu(teile: [SteuerungBau.t3], countdownMs: 0)
        try await b.starten()
        // (freie Bytes, erwarteter Hinweis); die letzte Zeile beendet die Aufnahme.
        let stufen: [(frei: Int, hinweis: String?)] = [
            (40_000_000_000, nil),
            (2_000_000_000, nil),
            (1_999_999_999, "Wenig Speicher: noch 1,9 GB frei"),
            (1_500_000_000, "Wenig Speicher: noch 1,5 GB frei"),
            (40_000_000_000, nil),
            (500_000_000, "Wenig Speicher: noch 0,5 GB frei"),
        ]
        for stufe in stufen {
            var zustand = TestKamera.ruheZustand
            zustand.speicherFreiBytes = stufe.frei
            await b.kamera.zustandSetzen(zustand)
            let neu = await b.steuerung.tick()
            #expect(neu.isEmpty, "frei \(stufe.frei)")
            let a = await b.ansicht()
            #expect(a.hinweis == stufe.hinweis, "frei \(stufe.frei)")
            #expect(a.phase == .aufnahme, "frei \(stufe.frei)")
            #expect(a.aufnahmeLaeuft, "frei \(stufe.frei)")
        }

        var voll = TestKamera.ruheZustand
        voll.speicherFreiBytes = 499_999_999
        await b.kamera.zustandSetzen(voll)
        let ende = await b.steuerung.tick()
        #expect(KleinerDreh.zeitUndArt(ende) == ["0 take_ende", "0 pause", "0 aufnahme_ende"])
        let a = await b.ansicht()
        #expect(a.phase == .pause)
        #expect(a.hinweis == "Aufnahme gestoppt: Speicher voll")
        let clips = await b.steuerung.abgeschlosseneClips()
        #expect(clips.count == 1)
        let l = await b.kamera.zustand()
        #expect(l.nimmtAuf == false)
    }

    @Test("Die Sätze der Steuerung")
    func saetze() {
        #expect(SteuerungsSaetze.abbruch(.anruf) == "Aufnahme gestoppt: Anruf")
        #expect(SteuerungsSaetze.wenigSpeicher(freiBytes: 0) == "Wenig Speicher: noch 0,0 GB frei")
        #expect(SteuerungsSaetze.wenigSpeicher(freiBytes: 1_234_567_890) == "Wenig Speicher: noch 1,2 GB frei")
        #expect(SteuerungsSaetze.kameraStartetNicht(KameraFehlerMeldung.keineKamera)
            == "Aufnahme nicht gestartet: Keine Kamera oder keine Erlaubnis")
        #expect(SteuerungsSaetze.mitlesenAus(ZuhoererFehler.spracheFehlt("en"))
            == "Mitlesen aus: Sprache en fehlt auf dem Gerät")
    }

    @Test("Die Kamera geht nicht an: nichts im Dreh ändert sich, ein Satz sagt warum; danach geht es")
    func kameraStartetNicht() async throws {
        let b = Buehne.neu(countdownMs: 0)
        try await b.kamera.starten(dateiname: "fremd.mov")
        let leer = try await b.steuerung.teilStarten()
        #expect(leer.isEmpty)
        let a = await b.ansicht()
        #expect(a.phase == .bereit)
        #expect(a.hinweis == "Aufnahme nicht gestartet: Die Kamera läuft schon")
        let keine = await b.steuerung.ereignisse()
        #expect(keine.isEmpty)

        _ = try await b.kamera.stoppen()
        b.uhr.weiter(5000)
        let start = try await b.steuerung.teilStarten()
        #expect(KleinerDreh.zeitUndArt(start) == ["0 aufnahme_start", "0 take_start"])
        let a2 = await b.ansicht()
        #expect(a2.phase == .aufnahme)
        #expect(a2.hinweis == nil)
    }

    @Test("Der Zuhörer startet nicht: Der Dreh läuft ohne Mitlesen, ein Satz sagt es")
    func zuhoererStartetNicht() async throws {
        let b = Buehne.neu(countdownMs: 0, zuhoerer: StummerZuhoerer())
        let start = try await b.steuerung.teilStarten()
        #expect(KleinerDreh.zeitUndArt(start) == ["0 aufnahme_start", "0 take_start"])
        let a = await b.ansicht()
        #expect(a.phase == .aufnahme)
        #expect(a.hinweis == "Mitlesen aus: Keine Erlaubnis für Mikrofon und Spracherkennung")
        await b.zeit(5000)
        let weiter = try await b.steuerung.weiter()
        #expect(weiter.count == 2)
    }

    // MARK: Wiederaufnehmen

    @Test("„In einem durch“, Fertig, App beendet vor „Alles bestätigen“: dieselbe Ansicht")
    func wiederaufnehmenNachFertig() async throws {
        let b = Buehne.neu(art: .inEinemDurch, countdownMs: 0)
        try await b.starten()
        await b.zeit(20000)
        try await b.steuerung.merken()
        await b.zeit(120_000)
        let fertig = try await b.steuerung.fertig()
        #expect(KleinerDreh.zeitUndArt(fertig) == ["120000 take_ende", "120000 aufnahme_ende"])
        let vorher = await b.ansicht()
        #expect(vorher.phase == .alleBestaetigen)
        let clipsVorher = await b.steuerung.abgeschlosseneClips()
        #expect(clipsVorher.count == 1)

        let neu = await b.abgestuerzt()
        #expect(neu.neue.isEmpty)
        let nachher = await neu.buehne.ansicht()
        #expect(nachher.phase == .alleBestaetigen)
        #expect(nachher.hinweis == nil)
        #expect(nachher.aufnahmeLaeuft == false)
        #expect(nachher.bilanz == vorher.bilanz)
        #expect(nachher.zeitMs == 120_000)
        let alt = await b.steuerung.ereignisse()
        let wieder = await neu.buehne.steuerung.ereignisse()
        #expect(wieder == alt)
        let stand = await neu.buehne.steuerung.ablaufStand()
        #expect(stand.zustand == .fertig)
    }

    @Test("App beendet mitten in der Aufnahme: Ende am letzten Knopf, Dreh in Pause, ein Satz")
    func wiederaufnehmenMittenInDerAufnahme() async throws {
        let b = Buehne.neu(art: .inEinemDurch, countdownMs: 0)
        try await b.starten()
        await b.zeit(20000)
        try await b.steuerung.merken()
        await b.zeit(90000)

        let neu = await b.abgestuerzt()
        #expect(KleinerDreh.zeitUndArt(neu.neue) == ["20000 take_ende", "20000 pause", "20000 aufnahme_ende"])
        let a = await neu.buehne.ansicht()
        #expect(a.phase == .pause)
        #expect(a.hinweis == "App neu gestartet: Die Aufnahme endet am letzten Knopf")
        #expect(a.aufnahmeLaeuft == false)
        #expect(a.zeitMs == 20000)
        // Die Dreh-Zeit läuft vom letzten Knopf weiter, die Zeit ohne App zählt nicht.
        neu.buehne.uhr.weiter(4000)
        let a2 = await neu.buehne.ansicht()
        #expect(a2.zeitMs == 24000)
    }

    @Test("App beendet im Nachlauf: Aufnahme-Ende am letzten Weiter, der Dreh bleibt fertig")
    func wiederaufnehmenImNachlauf() async throws {
        let b = Buehne.neu(teile: [SteuerungBau.t3])
        try await b.starten()
        await b.zeit(40000)
        try await b.steuerung.weiter()
        await b.zeit(41000)

        let neu = await b.abgestuerzt()
        #expect(KleinerDreh.zeitUndArt(neu.neue) == ["40000 aufnahme_ende"])
        let a = await neu.buehne.ansicht()
        #expect(a.phase == .fertig)
        #expect(a.aufnahmeLaeuft == false)
        let nichts = await neu.buehne.steuerung.tick()
        #expect(nichts.isEmpty)
    }

    /// Ein Schritt des Skripts: Dreh-Zeit in ms und der Befehl.
    enum Befehl { case nochmal, weiter, merken }

    static let skript: [(ms: Int, befehl: Befehl)] = [
        (14000, .nochmal), (31000, .weiter), (36000, .merken), (56000, .weiter), (86000, .weiter),
    ]

    /// Das, was am Ende zählt (Take-Zahlen und Zeiten dürfen sich unterscheiden: ein Neustart beendet den Take).
    struct Ergebnis: Hashable {
        var phase: SteuerungsPhase
        var zustand: DrehZustand
        var zeichen: [TeilZeichen]
        var teilZahl: Int
        var merkenZahl: Int
        var aufnahmeLaeuft: Bool
        var kameraLaeuft: Bool
    }

    /// Spielt das Skript. Bei `abbruchVor == k` stürzt die App vor Schritt k ab (k = 0: gleich nach dem Start; k = Zahl
    /// der Schritte: nach dem letzten) und wird mit `wiederaufnehmen` fortgesetzt.
    func spielen(abbruchVor: Int?) async throws -> Ergebnis {
        var b = Buehne.neu(countdownMs: 0)
        try await b.starten()
        for (i, schritt) in Self.skript.enumerated() {
            if abbruchVor == i { b = try await Self.neuStarten(b) }
            await b.zeit(schritt.ms)
            switch schritt.befehl {
            case .nochmal: try await b.steuerung.nochmal()
            case .weiter: try await b.steuerung.weiter()
            case .merken: try await b.steuerung.merken()
            }
        }
        if abbruchVor == Self.skript.count { b = try await Self.neuStarten(b) }
        let letzte = Self.skript.last?.ms ?? 0
        await b.zeit(letzte + 5000)
        await b.steuerung.tick()
        let a = await b.ansicht()
        let stand = await b.steuerung.ablaufStand()
        let alle = await b.steuerung.ereignisse()
        let kamera = await b.kamera.zustand()
        return Ergebnis(phase: a.phase, zustand: stand.zustand, zeichen: a.bilanz.teile.map { $0.zeichen },
                        teilZahl: a.bilanz.teilZahl, merkenZahl: alle.filter { $0.art == .merken }.count,
                        aufnahmeLaeuft: a.aufnahmeLaeuft, kameraLaeuft: kamera.nimmtAuf)
    }

    /// App abstürzen lassen, neu starten und, wenn der Dreh in Pause liegt, „Teil starten“ drücken.
    static func neuStarten(_ alt: Buehne) async throws -> Buehne {
        let neu = await alt.abgestuerzt()
        let phase = await neu.buehne.ansicht().phase
        if phase == .pause {
            try await neu.buehne.steuerung.teilStarten()
        }
        return neu.buehne
    }

    @Test("Nach jedem Schritt abstürzen, wiederaufnehmen, weiterspielen: dasselbe Ergebnis wie ohne Abbruch")
    func abbruchUeberallGibtDasselbe() async throws {
        let ohne = try await spielen(abbruchVor: nil)
        #expect(ohne == Ergebnis(phase: .fertig, zustand: .fertig, zeichen: [.gut, .gut, .gut], teilZahl: 3,
                                 merkenZahl: 1, aufnahmeLaeuft: false, kameraLaeuft: false))
        for k in 0...Self.skript.count {
            let mit = try await spielen(abbruchVor: k)
            #expect(mit == ohne, "Absturz vor Schritt \(k)")
        }
    }

    // MARK: Mitlesen

    @Test("Mitlesen: Die Stelle folgt den Wörtern, ein Tipp auf einen Satz setzt sie")
    func mitlesenStelle() async throws {
        let b = Buehne.neu(teile: [SteuerungBau.t1], countdownMs: 0)
        try await b.starten()
        let a0 = await b.ansicht()
        #expect(a0.satz == 0)
        #expect(a0.satzZahl == 2)
        // Mit dem Take-Start steht die Stelle am Anfang des Teils.
        #expect(a0.stelle?.imText?.satz == 0)
        #expect(a0.stelle?.imText?.wort == 0)

        let woerter = Sprechen.woerter("hello there my friend welcome", ab: 1000)
        var stellen: [StelleImText] = []
        for w in woerter {
            await b.zeit(w.bisMs)
            await b.steuerung.woertGehoert(w)
            if let s = await b.ansicht().stelle?.imText { stellen.append(s) }
        }
        #expect(stellen.count == 5)
        #expect(stellen.map { $0.satz } == [0, 0, 0, 0, 1])
        #expect(stellen.map { $0.wort } == [0, 1, 2, 3, 0])
        let a1 = await b.ansicht()
        #expect(a1.satz == 1)
        let gehoert = await b.steuerung.gehoerteWoerter()
        #expect(gehoert == 5)

        let vorTipp = await b.steuerung.ereignisse()
        let stelle = try await b.steuerung.satzAntippen(teil: SteuerungBau.t1.id, satz: 0)
        #expect(stelle?.imText?.satz == 0)
        #expect(stelle?.imText?.wort == 0)
        let a2 = await b.ansicht()
        #expect(a2.satz == 0)
        // Ein Tipp auf einen Satz ist kein Ereignis des Drehs.
        let nachTipp = await b.steuerung.ereignisse()
        #expect(nachTipp == vorTipp)

        let fremd = await Hilfe.wurf { try await b.steuerung.satzAntippen(teil: SteuerungBau.t3.id, satz: 0) }
        #expect((fremd as? DrehFehler) == DrehFehler.unbekannterTeil)
    }

    @Test("Mitlesen: Ein Neustart des ganzen Teils wird gemeldet und beginnt einen neuen Take")
    func mitlesenNeustart() async throws {
        let teil = Teil(titel: "Der Guss", art: .sprechen, text: Sprechen.beispielTeil.saetze)
        let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [
            PlanBau.handlung("H1", sekunden: 10), PlanBau.handlung("H2", sekunden: 10),
            PlanBau.handlung("H3", sekunden: 10), teil,
        ])])
        let b = Buehne.neu(plan: plan, teile: [teil], countdownMs: 0)
        try await b.starten()
        let vorher = await b.ansicht()
        #expect(vorher.teilNummer == 4)
        #expect(vorher.takeNummer == 1)

        for w in Sprechen.beispiel {
            await b.zeit(w.bisMs)
            await b.steuerung.woertGehoert(w)
        }
        let a = await b.ansicht()
        #expect(a.hinweis == "Neustart erkannt: Teil 4, Take 2 beginnt")
        #expect(a.takeNummer == 2)
        let alle = await b.steuerung.ereignisse()
        #expect(Hilfe.arten(alle) == ["aufnahme_start", "take_start", "neustart_erkannt"])
        let gesammelt = await b.sammler.lesen()
        #expect(gesammelt == alle)
    }

    // MARK: FP1 M9 – so wird ein Teil gezeigt

    @Test("M9: Schalter im Dreh (Ablesen/Frei) mal Angabe am Teil (Text/Stichworte), alle vier Kombinationen")
    func schalterVierKombinationen() async throws {
        let zeilen: [(teil: DrehAnzeige, schalter: DrehTextModus, zeigt: DrehAnzeige, saetze: Int)] = [
            (.text, .ablesen, .text, 2),
            (.stichworte, .ablesen, .text, 2),
            (.text, .frei, .stichworte, 0),
            (.stichworte, .frei, .stichworte, 0),
        ]
        for z in zeilen {
            let name = "Teil \(z.teil.rawValue), Schalter \(z.schalter.rawValue)"
            let teil = Teil(titel: "M9", art: .sprechen, text: ["One two three.", "Four five six."],
                            stichworte: ["eins", "zwei"], imDrehZeigen: z.teil)
            let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [teil])])
            // Das Konto hat den anderen Wert, damit der Schalter im Dreh wirklich umgestellt wird.
            let konto: DrehTextModus = z.schalter == .ablesen ? .frei : .ablesen
            let b = Buehne.neu(plan: plan, countdownMs: 0, textModus: konto)
            try await b.starten()
            let umgestellt = try await b.steuerung.textModusWechseln(z.schalter)
            #expect(umgestellt.count == 1, "\(name)")
            let a = await b.ansicht()
            #expect(a.zeigt == z.zeigt, "\(name)")
            #expect(a.textModus == z.schalter, "\(name)")
            #expect(a.satzZahl == z.saetze, "\(name)")
            let funktion = await b.steuerung.gezeigt(teil: teil.id)
            #expect(funktion == z.zeigt, "\(name)")
            let schalter = await b.steuerung.schalterImDreh()
            #expect(schalter == z.schalter, "\(name)")

            // Der Text, gegen den gehört wird, folgt dem Schalter.
            await b.zeit(1000)
            await b.steuerung.woertGehoert(Wort(wort: "One", vonMs: 500, bisMs: 800))
            await b.zeit(1400)
            await b.steuerung.woertGehoert(Wort(wort: "two", vonMs: 900, bisMs: 1200))
            let nachWort = await b.ansicht()
            if z.saetze > 0 {
                #expect(nachWort.stelle?.imText?.satz == 0, "\(name)")
                #expect(nachWort.stelle?.imText?.wort == 1, "\(name)")
            } else {
                #expect(nachWort.stelle == nil, "\(name)")
            }
        }
    }

    @Test("M9: Ohne Umschalten im Dreh gilt die Angabe am Teil, was das Konto auch sagt")
    func ohneUmschalten() async throws {
        for konto in DrehTextModus.allCases {
            for angabe in DrehAnzeige.allCases {
                let teil = Teil(titel: "M9", art: .sprechen, text: ["One two three."], stichworte: ["eins"],
                                imDrehZeigen: angabe)
                let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [teil])])
                let b = Buehne.neu(plan: plan, countdownMs: 0, textModus: konto)
                try await b.starten()
                let a = await b.ansicht()
                #expect(a.zeigt == angabe, "Konto \(konto.rawValue), Teil \(angabe.rawValue)")
                #expect(a.satzZahl == (angabe == .text ? 1 : 0), "Konto \(konto.rawValue), Teil \(angabe.rawValue)")
                let schalter = await b.steuerung.schalterImDreh()
                #expect(schalter == nil)
                let funktion = await b.steuerung.gezeigt(teil: teil.id)
                #expect(funktion == angabe)
            }
        }
    }

    @Test("M9: Zurückschalten gilt wieder als Wert im Dreh; derselbe Wert wie im Konto schreibt nichts")
    func schalterHinUndZurueck() async throws {
        let teil = Teil(titel: "M9", art: .sprechen, text: ["One two three."], stichworte: ["eins"],
                        imDrehZeigen: .stichworte)
        let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [teil])])
        let b = Buehne.neu(plan: plan, countdownMs: 0, textModus: .ablesen)
        try await b.starten()

        let gleich = try await b.steuerung.textModusWechseln(.ablesen)
        #expect(gleich.isEmpty)
        let a0 = await b.ansicht()
        #expect(a0.zeigt == .stichworte)

        try await b.steuerung.textModusWechseln(.frei)
        let a1 = await b.ansicht()
        #expect(a1.zeigt == .stichworte)
        try await b.steuerung.textModusWechseln(.ablesen)
        let a2 = await b.ansicht()
        #expect(a2.zeigt == .text)
        #expect(a2.satzZahl == 1)
        let schalter = await b.steuerung.schalterImDreh()
        #expect(schalter == .ablesen)
    }

    @Test("M9: Nach einem Absturz gilt derselbe Schalter wie vorher")
    func schalterNachAbsturz() async throws {
        let teil = Teil(titel: "M9", art: .sprechen, text: ["One two three."], stichworte: ["eins"],
                        imDrehZeigen: .text)
        let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [teil])])
        let b = Buehne.neu(plan: plan, countdownMs: 0, textModus: .ablesen)
        try await b.starten()
        await b.zeit(5000)
        try await b.steuerung.textModusWechseln(.frei)
        let vorher = await b.ansicht()
        #expect(vorher.zeigt == .stichworte)

        let neu = await b.abgestuerzt()
        let nachher = await neu.buehne.ansicht()
        #expect(nachher.zeigt == .stichworte)
        #expect(nachher.textModus == .frei)
        let schalter = await neu.buehne.steuerung.schalterImDreh()
        #expect(schalter == .frei)
    }
}
