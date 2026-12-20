import Foundation
import Testing
@testable import DrehKern

/// Auftrag DA16: Stille messen. Erzeugte Proben (Sinus = Sprechen, Rauschen = Ausatmen und Raum) mit bekannten
/// Stille-Stellen. Erwartete Zahlen kommen aus der Probe selbst (wahre Grenzen) oder als Vergleich vorher/nachher.
@Suite("DA16 Stille messen")
struct DA16Tests {
    // MARK: Proben

    /// Gleichverteiltes Rauschen −1 … 1, immer dasselbe.
    struct Zufall {
        var zustand: UInt64

        mutating func naechste() -> Float {
            zustand = zustand &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let oben = Int64(bitPattern: zustand) >> 11
            return Float(Double(oben) / 4_503_599_627_370_496.0)
        }

        mutating func zahl(_ bereich: ClosedRange<Int>) -> Int {
            let anteil = Double(naechste() + 1) / 2
            let breite = Double(bereich.upperBound - bereich.lowerBound)
            return bereich.lowerBound + min(Int(anteil * breite), bereich.upperBound - bereich.lowerBound)
        }
    }

    /// Ein Klang in der Probe: Sprechen (Sinus) oder Ausatmen (Rauschen), Effektivwert in dBFS.
    struct Klang {
        var vonMs: Int
        var bisMs: Int
        var db: Double
        var sprechen: Bool
    }

    /// Wie laut gesprochen wird, wie laut ausgeatmet wird und wie laut der Raum ist (dBFS).
    static let sprechDb = -20.0
    static let atemDb = -40.0
    static let raumDb = -60.0

    /// Samples einer Probe: Raum-Rauschen überall, dazu die Klänge.
    static func samples(dauerMs: Int, abtastrate: Double, klaenge: [Klang]) -> [Float] {
        let anzahl = Int(Double(dauerMs) * abtastrate / 1000)
        var zufall = Zufall(zustand: 42)
        let raum = Float(pow(10, raumDb / 20) * 3.0.squareRoot())
        var s = [Float](repeating: 0, count: anzahl)
        for i in 0..<anzahl { s[i] = raum * zufall.naechste() }
        for k in klaenge {
            let von = max(0, Int(Double(k.vonMs) * abtastrate / 1000))
            let bis = min(anzahl, Int(Double(k.bisMs) * abtastrate / 1000))
            guard bis > von else { continue }
            if k.sprechen {
                let hoehe = Float(pow(10, k.db / 20) * 2.0.squareRoot())
                let schritt = 2 * Double.pi * 180 / abtastrate
                for i in von..<bis { s[i] += hoehe * Float(sin(schritt * Double(i))) }
            } else {
                let hoehe = Float(pow(10, k.db / 20) * 3.0.squareRoot())
                for i in von..<bis { s[i] += hoehe * zufall.naechste() }
            }
        }
        return s
    }

    /// Wirklich gesprochen wird von `von` bis `bis`; ab `atemAb` ist es nur noch Ausatmen.
    static func sprechen(_ von: Int, _ bis: Int, atemAb: Int? = nil) -> [Klang] {
        guard let atem = atemAb, atem < bis else { return [Klang(vonMs: von, bisMs: bis, db: sprechDb, sprechen: true)] }
        return [Klang(vonMs: von, bisMs: atem, db: sprechDb, sprechen: true),
                Klang(vonMs: atem, bisMs: bis, db: atemDb, sprechen: false)]
    }

    static func pegel(dauerMs: Int, abtastrate: Double = 16_000, _ klaenge: [Klang]) -> Pegel {
        Pegel.messen(samples(dauerMs: dauerMs, abtastrate: abtastrate, klaenge: klaenge), abtastrate: abtastrate)
    }

    /// Wie weit Auslassungs-Kanten von der idealen Stelle liegen (echte Sprech-Grenze ± Rand) und wie oft eine Kante ins
    /// Sprechen schneidet. Kanten am Rand des Stücks zählen nicht. `wahr`: wirklich gesprochen (geordnet).
    static func kanten(_ auslassungen: [DrehSpanne], wahr: [DrehSpanne], rand: Int, stueck: DrehSpanne)
        -> (fehler: [Int], schnitte: Int) {
        var fehler: [Int] = []
        var schnitte = 0
        for a in auslassungen {
            if a.vonMs > stueck.vonMs, let davor = wahr.last(where: { $0.vonMs < a.vonMs }) {
                fehler.append(abs(a.vonMs - (davor.bisMs + rand)))
                if a.vonMs < davor.bisMs { schnitte += 1 }
            }
            if a.bisMs < stueck.bisMs, let danach = wahr.first(where: { $0.bisMs > a.bisMs }) {
                fehler.append(abs(a.bisMs - (danach.vonMs - rand)))
                if a.bisMs > danach.vonMs { schnitte += 1 }
            }
        }
        return (fehler, schnitte)
    }

    static func mittel(_ werte: [Int]) -> Int { werte.isEmpty ? 0 : werte.reduce(0, +) / werte.count }

    // MARK: Messen

    @Test("Sinus misst seinen Effektivwert, digitale Stille den leisesten Wert; 48 und 44,1 kHz: 100 Werte je Sekunde")
    func messen() {
        for rate in [48_000.0, 44_100.0] {
            let anzahl = Int(rate)
            let ton = (0..<anzahl).map { Float(0.5 * sin(2 * Double.pi * 440 * Double($0) / rate)) }
            let p = Pegel.messen(ton, abtastrate: rate)
            #expect(p.werte.count == 100)
            #expect(p.dauerMs == 1_000)
            let erwartet = 20 * log10(0.5 / 2.0.squareRoot())
            #expect(p.werte.indices.allSatisfy { abs(p.db($0) - erwartet) <= 0.5 })
            let still = Pegel.messen([Float](repeating: 0, count: anzahl), abtastrate: rate)
            #expect(still.werte.allSatisfy { $0 == 0 })
        }
    }

    @Test("Stück für Stück gemessen (Puffer wie beim Aufnehmen) gibt dasselbe wie auf einmal")
    func stueckweise() {
        let rate = 48_000.0
        let s = Self.samples(dauerMs: 3_000, abtastrate: rate, klaenge: Self.sprechen(500, 2_000))
        let ganz = Pegel.messen(s, abtastrate: rate)
        var sammler = PegelSammler(abtastrate: rate)
        var ab = 0
        var groessen = [4_096, 1_000, 333, 1, 4_800]
        while ab < s.count {
            let g = groessen.removeFirst()
            groessen.append(g)
            let bis = min(s.count, ab + g)
            sammler.anhaengen(s[ab..<bis])
            ab = bis
        }
        #expect(sammler.fertig() == ganz)
        #expect(sammler.pegel.werte.count <= ganz.werte.count)
    }

    @Test("Klein gespeichert: eine Minute unter 10 KB, übersteht Hin und Zurück, liegt neben der Aufnahme")
    func speichern() throws {
        let p = Pegel(werte: (0..<6_000).map { UInt8($0 % 193) })
        let daten = try Kodierung.schreiben(p)
        #expect(daten.count < 10_000)
        #expect(try Kodierung.lesen(Pegel.self, aus: daten) == p)
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("DA16-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: ordner) }
        let ablage = try AufnahmeAblage(ordner: ordner)
        let dreh = RohBau.dreh1
        #expect(ablage.pegel(dreh: dreh, clip: "D13_L01_D_001.mov") == nil)
        try ablage.pegelSchreiben(p, dreh: dreh, clip: "D13_L01_D_001.mov")
        #expect(ablage.pegel(dreh: dreh, clip: "D13_L01_D_001.mov") == p)
        // Die Transkripte des Drehs bleiben, wie sie waren (der Pegel ist kein Clip).
        let stand = try ablage.laden(dreh: dreh, sprache: "de")
        #expect(stand.transkripte.isEmpty)
        #expect(stand.clips.isEmpty)
    }

    @Test("Stille-Bereiche liegen an den bekannten Stellen; Ausatmen ist keine Stille, ein Verschluss im Wort auch nicht")
    func stilleBereiche() throws {
        // Sprechen 0,5–2,0 s mit einem Verschluss (60 ms) bei 1,2 s, Ausatmen bis 2,31 s; Sprechen 3,5–5,0 s; Ende 6 s.
        let klaenge = Self.sprechen(500, 1_200) + Self.sprechen(1_260, 2_310, atemAb: 2_000) + Self.sprechen(3_500, 5_000)
        let p = Self.pegel(dauerMs: 6_000, klaenge)
        let stille = p.stille()
        let wahr = [DrehSpanne(vonMs: 0, bisMs: 500), DrehSpanne(vonMs: 2_310, bisMs: 3_500), DrehSpanne(vonMs: 5_000, bisMs: 6_000)]
        try #require(stille.count == wahr.count)
        for (gemessen, w) in zip(stille, wahr) {
            #expect(abs(gemessen.vonMs - w.vonMs) <= 20)
            #expect(abs(gemessen.bisMs - w.bisMs) <= 20)
        }
        // Mit Versatz (Beginn der Aufnahme im Dreh).
        #expect(p.stille(abMs: 10_000).map { $0.vonMs - 10_000 } == stille.map { $0.vonMs })
    }

    @Test("Nur Raum oder digitale Stille: nichts zu unterscheiden, keine Stille (alles wie ohne Pegel)")
    func nichtsZuUnterscheiden() {
        #expect(Self.pegel(dauerMs: 3_000, []).stille().isEmpty)
        #expect(Pegel(werte: [UInt8](repeating: 0, count: 300)).stille().isEmpty)
        #expect(Pegel(werte: []).stille().isEmpty)
    }

    // MARK: Einrasten

    @Test("Beispiel des Auftrags: Wort endet 12,40 s, Ausatmen bis 12,71 s → Sprechen endet bei 12,71 s, Grenze mit Rand danach")
    func beispiel() throws {
        let p = Self.pegel(dauerMs: 15_000, Self.sprechen(10_000, 12_710, atemAb: 12_400))
        let stille = p.stille()
        let ende = Einrasten.sprechEnde(nachWort: 12_400, stille: stille)
        #expect(abs(ende - 12_710) <= 20)
        #expect(Einrasten.sprechEnde(nachWort: 12_400, stille: []) == 12_400)
        // In der Erkennung: ein Take an den Wörtern 10,0–12,4 s (Frei, ohne Tipp).
        let bereich = TeilText(teilId: RohBau.kennung(1), nummer: 1, saetze: ["Eins."])
        let woerter = [Wort(wort: "eins", vonMs: 10_000, bisMs: 11_000), Wort(wort: "zwei", vonMs: 11_100, bisMs: 12_400)]
        var e = ErkennungsEingang(bereiche: [bereich], woerter: woerter,
                                  aufnahme: BelegungAufnahme(nummer: 1, startMs: 0, endeMs: 15_000), art: .frei)
        let vorher = try #require(Erkennung.erkennen(e).takes.first)
        e.stille = stille
        let nachher = try #require(Erkennung.erkennen(e).takes.first)
        let ohneEinrasten = 12_400 + Erkennung.randMs
        let mitEinrasten = ende + Erkennung.randMs
        #expect(vorher.bisMs == ohneEinrasten)
        #expect(nachher.bisMs == mitEinrasten)
        #expect(nachher.vonMs == vorher.vonMs)
    }

    @Test("Nur nach außen: Wort schon in Stille, keine Stille im Fenster oder erst nach dem Nachbar-Wort → Wort-Zeit")
    func nurNachAussen() {
        let stille = [DrehSpanne(vonMs: 0, bisMs: 1_000), DrehSpanne(vonMs: 3_000, bisMs: 4_000), DrehSpanne(vonMs: 6_000, bisMs: 7_000)]
        // Wort endet in der Stille (die Erkennung ist zu spät): nicht nach innen.
        #expect(Einrasten.sprechEnde(nachWort: 3_200, stille: stille) == 3_200)
        #expect(Einrasten.sprechAnfang(vorWort: 800, stille: stille) == 800)
        // Klingt noch: bis zur nächsten Stille im Fenster.
        #expect(Einrasten.sprechEnde(nachWort: 2_600, stille: stille) == 3_000)
        #expect(Einrasten.sprechAnfang(vorWort: 4_400, stille: stille) == 4_000)
        // Stille weiter weg als das Fenster.
        let zuFrueh = 3_000 - Einrasten.fensterMs - 10
        let zuSpaet = 4_000 + Einrasten.fensterMs + 10
        #expect(Einrasten.sprechEnde(nachWort: zuFrueh, stille: stille) == zuFrueh)
        #expect(Einrasten.sprechAnfang(vorWort: zuSpaet, stille: stille) == zuSpaet)
        // Nie über das Nachbar-Wort hinweg.
        #expect(Einrasten.sprechEnde(nachWort: 2_600, stille: stille, spaetestens: 2_900) == 2_600)
        #expect(Einrasten.sprechAnfang(vorWort: 4_400, stille: stille, fruehestens: 4_100) == 4_400)
    }

    // MARK: Take-Grenzen

    /// Frei mit zwei Bereichen und „Weiter“ bei 9 s. Die Erkennung hört A 1,0–7,3 s und B 10,0–16,3 s (letztes Wort); wirklich gesprochen
    /// wird A ab 0,82 s, ausgeatmet bis 7,71 s, B ab 9,70 s, ausgeatmet bis 16,60 s.
    static func zweiTakes() -> (eingang: ErkennungsEingang, wahr: [DrehSpanne], pegel: Pegel) {
        let a = RohBau.kennung(1)
        let b = RohBau.kennung(2)
        let bereiche = [TeilText(teilId: a, nummer: 1, saetze: ["Eins."]), TeilText(teilId: b, nummer: 2, saetze: ["Zwei."])]
        var woerter: [Wort] = []
        for start in stride(from: 1_000, to: 7_400, by: 800) { woerter.append(Wort(wort: "a", vonMs: start, bisMs: min(start + 700, 7_400))) }
        for start in stride(from: 10_000, to: 16_400, by: 800) { woerter.append(Wort(wort: "b", vonMs: start, bisMs: min(start + 700, 16_400))) }
        let tipp = ErkennungsTipp(zeitMs: 9_000, grenze: Grenze(tipp: .weiter, bereichId: a, zielBereichId: b))
        let e = ErkennungsEingang(bereiche: bereiche, woerter: woerter, aufnahme: BelegungAufnahme(nummer: 1, startMs: 0, endeMs: 20_000),
                                  tipps: [tipp], startBereichId: a, art: .frei)
        let wahr = [DrehSpanne(vonMs: 820, bisMs: 7_710), DrehSpanne(vonMs: 9_700, bisMs: 16_600)]
        let p = pegel(dauerMs: 20_000, sprechen(820, 7_710, atemAb: 7_400) + sprechen(9_700, 16_600, atemAb: 16_400))
        return (e, wahr, p)
    }

    @Test("Take-Grenzen rasten ein: kein Wortanfang und kein Ausatmen mehr abgeschnitten; Fehler vorher/nachher")
    func takeGrenzen() throws {
        var (e, wahr, p) = Self.zweiTakes()
        let vorher = Erkennung.erkennen(e).takes
        e.stille = p.stille()
        let nachher = Erkennung.erkennen(e).takes
        try #require(vorher.count == 2 && nachher.count == 2)
        #expect(vorher.map { $0.bereichId } == nachher.map { $0.bereichId })
        func fehler(_ takes: [ErkannterTake]) -> (fehler: [Int], schnitte: Int) {
            var f: [Int] = []
            var schnitte = 0
            for (t, w) in zip(takes, wahr) {
                f.append(abs(t.vonMs - (w.vonMs - Erkennung.randMs)))
                f.append(abs(t.bisMs - (w.bisMs + Erkennung.randMs)))
                if t.vonMs > w.vonMs { schnitte += 1 }
                if t.bisMs < w.bisMs { schnitte += 1 }
            }
            return (f, schnitte)
        }
        let alt = fehler(vorher)
        let neu = fehler(nachher)
        print("DA16 Take-Grenzen vorher Fehler \(alt.fehler) ms (Mittel \(Self.mittel(alt.fehler))), \(alt.schnitte) Schnitte ins Sprechen")
        print("DA16 Take-Grenzen nachher Fehler \(neu.fehler) ms (Mittel \(Self.mittel(neu.fehler))), \(neu.schnitte) Schnitte ins Sprechen")
        #expect(alt.schnitte > 0)
        #expect(neu.schnitte == 0)
        #expect((neu.fehler.max() ?? 0) <= 20)
        #expect(Self.mittel(neu.fehler) < Self.mittel(alt.fehler))
    }

    @Test("Ohne Pegel oder ohne Stille in Reichweite: Takes genau wie vorher")
    func ohnePegelWieVorher() {
        var (e, _, _) = Self.zweiTakes()
        // Die Take-Kennung ist jedes Mal neu; verglichen wird alles andere.
        func ohneKennung(_ t: TakesErkannt) -> TakesErkannt {
            var k = t
            k.takes = t.takes.map { take in
                var ohne = take
                ohne.takeId = RohBau.kennung(0)
                return ohne
            }
            return k
        }
        let vorher = ohneKennung(Erkennung.erkennen(e))
        #expect(vorher.takes.count == 2)
        e.stille = [DrehSpanne(vonMs: 18_500, bisMs: 20_000)]
        #expect(ohneKennung(Erkennung.erkennen(e)) == vorher)
        e.stille = []
        #expect(ohneKennung(Erkennung.erkennen(e)) == vorher)
    }

    @Test("Liegen zwei Takes zu dicht, teilt die Mitte der gemessenen Stille, nicht die Mitte zwischen den Wörtern")
    func mitteDerStille() throws {
        let a = RohBau.kennung(1)
        let b = RohBau.kennung(2)
        let bereiche = [TeilText(teilId: a, nummer: 1, saetze: ["Eins."]), TeilText(teilId: b, nummer: 2, saetze: ["Zwei."])]
        // Wörter A bis 4,0 s, B ab 4,3 s; wirklich: A atmet bis 4,2 s aus, Stille 4,2–4,4 s, B ab 4,4 s.
        let woerter = [Wort(wort: "a", vonMs: 1_000, bisMs: 4_000), Wort(wort: "b", vonMs: 4_300, bisMs: 7_000)]
        let tipp = ErkennungsTipp(zeitMs: 4_150, grenze: Grenze(tipp: .weiter, bereichId: a, zielBereichId: b))
        var e = ErkennungsEingang(bereiche: bereiche, woerter: woerter, aufnahme: BelegungAufnahme(nummer: 1, startMs: 0, endeMs: 9_000),
                                  tipps: [tipp], startBereichId: a, art: .frei)
        e.stille = [DrehSpanne(vonMs: 0, bisMs: 1_000), DrehSpanne(vonMs: 4_200, bisMs: 4_400), DrehSpanne(vonMs: 7_000, bisMs: 9_000)]
        let takes = Erkennung.erkennen(e).takes
        try #require(takes.count == 2)
        #expect(takes[0].bisMs == takes[1].vonMs)
        let teilung = takes[0].bisMs
        #expect((4_200...4_300).contains(teilung))
    }

    // MARK: Stille-Auslassungen

    @Test("Auslassung rastet ein (Beispiel DA20 mit Ausatmen bis 6,5 s und Einatmen ab 8,7 s); Herkunft bleibt Stille")
    func auslassung() throws {
        let klaenge = Self.sprechen(200, 6_500, atemAb: 6_200) + Self.sprechen(8_700, 19_800)
        let p = Self.pegel(dauerMs: 20_000, klaenge)
        let vorher = DA20Tests.rechnen()
        var mit = DA20Tests.eingabe()
        mit.pegel = [DA20Tests.clipD.id: p]
        let nachher = Rohschnitt.rechnen(mit)
        let a = try #require(vorher.stuecke.first?.auslassungen.first)
        let n = try #require(nachher.stuecke.first?.auslassungen.first)
        let rand = DA20Tests.beispielEinstellung.randMs
        let altVon = 6_200 + rand
        let altBis = 8_900 - rand
        let wahrVon = 6_500 + rand
        let wahrBis = 8_700 - rand
        #expect(a.vonMs == altVon)
        #expect(a.bisMs == altBis)
        #expect(abs(n.vonMs - wahrVon) <= 20)
        #expect(abs(n.bisMs - wahrBis) <= 20)
        #expect(n.herkunft == [.stille])
        #expect(DA20Tests.summeStimmt(nachher))
        // Ohne Pegel dieses Clips: wie DA20.
        var fremd = DA20Tests.eingabe()
        fremd.pegel = [RohBau.kennung(4_242): p]
        #expect(Rohschnitt.rechnen(fremd) == vorher)
    }

    @Test("Probe mit 12 Sätzen: Kanten der Stille-Auslassungen vorher/nachher (Erkennung um bis zu 0,35 s zu spät, Ausatmen bis 0,45 s)")
    func probeZwoelfSaetze() throws {
        var zufall = Zufall(zustand: 7)
        var woerter: [Wort] = []
        var wahr: [DrehSpanne] = []
        var klaenge: [Klang] = []
        var ab = 1_500
        for _ in 0..<12 {
            let woerterImSatz = zufall.zahl(3...8)
            let satzBeginn = ab
            for _ in 0..<woerterImSatz {
                let lang = zufall.zahl(200...500)
                woerter.append(Wort(wort: "w", vonMs: ab, bisMs: ab + lang))
                ab += lang + 90
            }
            let satzEnde = ab - 90
            let frueher = zufall.zahl(0...350)
            let atem = zufall.zahl(0...450)
            wahr.append(DrehSpanne(vonMs: satzBeginn - frueher, bisMs: satzEnde + atem))
            klaenge += Self.sprechen(satzBeginn - frueher, satzEnde + atem, atemAb: satzEnde)
            ab = satzEnde + atem + zufall.zahl(1_600...3_000) + 350
        }
        let dauer = ab + 1_500
        let p = Self.pegel(dauerMs: dauer, abtastrate: 8_000, klaenge)
        let drehId = RohBau.dreh1
        let transkript = Transkript(id: RohBau.kennung(7_100), clipId: RohBau.kennung(7_101), sprache: "de", woerter: woerter)
        let sprechstellen = Auslassungen.sprechstellen(transkript, drehId: drehId, startDrehMs: 0)
        let einstellung = StilleEinstellung.vorgabe(.frei)
        let stueck = DrehSpanne(vonMs: 0, bisMs: dauer)
        let vorher = Auslassungen.stille(sprechstellen, vonMs: 0, bisMs: dauer, einstellung: einstellung)
        let nachher = Auslassungen.stille(sprechstellen, vonMs: 0, bisMs: dauer, einstellung: einstellung, gemessen: p.stille())
        #expect(vorher.count == nachher.count)
        let alt = Self.kanten(vorher, wahr: wahr, rand: einstellung.randMs, stueck: stueck)
        let neu = Self.kanten(nachher, wahr: wahr, rand: einstellung.randMs, stueck: stueck)
        print("DA16 Probe 12 Sätze: \(vorher.count) Auslassungen, \(alt.fehler.count) Kanten")
        print("DA16 Probe vorher Fehler Mittel \(Self.mittel(alt.fehler)) ms, größter \(alt.fehler.max() ?? 0) ms, \(alt.schnitte) Schnitte ins Sprechen")
        print("DA16 Probe nachher Fehler Mittel \(Self.mittel(neu.fehler)) ms, größter \(neu.fehler.max() ?? 0) ms, \(neu.schnitte) Schnitte ins Sprechen")
        #expect(alt.schnitte > 0)
        #expect(neu.schnitte == 0)
        #expect((neu.fehler.max() ?? 0) <= 20)
        #expect(Self.mittel(neu.fehler) < Self.mittel(alt.fehler))
    }

    // MARK: Day 13

    /// Day 13 (`beispiele/day13`, dort liegt kein Ton): Rohschnitt mit Stille und einem Pegel, der aus einer erzeugten Probe
    /// zu den Wörtern des Transkripts kommt (Sprechen 0,15 s vor dem ersten Wort, Ausatmen 0,31 s nach dem letzten).
    static func day13(pegel: Pegel?) throws -> Rohschnitt {
        let plan = try Beispiele.lesen(Plan.self, "plan", "day13")
        let dreh = try Beispiele.lesen(Dreh.self, "dreh", "day13_l01")
        let video = try Beispiele.lesen(Video.self, "video", "day13")
        let nutzer = try Beispiele.lesen(Nutzer.self, "nutzer", "konto")
        let clips = try Beispiele.alle(Clip.self, "clip")
        var e = RohschnittEingabe(
            plan: plan, drehs: [DrehMitEreignissen(dreh: dreh, ereignisse: try Beispiele.alle(Ereignis.self, "ereignis"))],
            clips: clips, geraete: try Beispiele.alle(Geraet.self, "geraet"),
            stille: StilleEinstellung.fuer(video: video, vorgabeModus: nutzer.drehText),
            transkripte: try Beispiele.alle(Transkript.self, "transkript"))
        if let pegel, let clip = clips.first { e.pegel = [clip.id: pegel] }
        return Rohschnitt.rechnen(e)
    }

    @Test("Day 13 mit erzeugtem Ton: die Stille nach dem letzten Wort beginnt nach dem Ausatmen; Fehler vorher/nachher")
    func day13() throws {
        let transkript = try Beispiele.lesen(Transkript.self, "transkript", "D13_L01_D_001")
        let clip = try #require(try Beispiele.alle(Clip.self, "clip").first)
        let erstes = try #require(transkript.woerter.first)
        let letztes = try #require(transkript.woerter.last)
        let wahr = [DrehSpanne(vonMs: erstes.vonMs - 150, bisMs: letztes.bisMs + 310)]
        let p = Self.pegel(dauerMs: clip.dauerMs, abtastrate: 8_000,
                           Self.sprechen(wahr[0].vonMs, wahr[0].bisMs, atemAb: letztes.bisMs))
        let vorher = try Self.day13(pegel: nil)
        let nachher = try Self.day13(pegel: p)
        #expect(vorher.stuecke.map { $0.take } == nachher.stuecke.map { $0.take })
        #expect(DA20Tests.summeStimmt(nachher))
        let video = try Beispiele.lesen(Video.self, "video", "day13")
        let nutzer = try Beispiele.lesen(Nutzer.self, "nutzer", "konto")
        let rand = StilleEinstellung.fuer(video: video, vorgabeModus: nutzer.drehText).randMs
        var alt: [Int] = []
        var neu: [Int] = []
        var schnitteAlt = 0
        var schnitteNeu = 0
        for (v, n) in zip(vorher.stuecke, nachher.stuecke) {
            let stueck = DrehSpanne(vonMs: v.drehVonMs, bisMs: v.drehBisMs)
            let a = Self.kanten(v.auslassungen.map { DrehSpanne(vonMs: $0.vonMs, bisMs: $0.bisMs) }, wahr: wahr, rand: rand, stueck: stueck)
            let b = Self.kanten(n.auslassungen.map { DrehSpanne(vonMs: $0.vonMs, bisMs: $0.bisMs) }, wahr: wahr, rand: rand, stueck: stueck)
            alt += a.fehler
            neu += b.fehler
            schnitteAlt += a.schnitte
            schnitteNeu += b.schnitte
        }
        print("DA16 day13 Film vorher \(vorher.dauerMs) ms, nachher \(nachher.dauerMs) ms; Kanten vorher \(alt) ms (\(schnitteAlt) ins Sprechen), nachher \(neu) ms (\(schnitteNeu) ins Sprechen)")
        try #require(!alt.isEmpty)
        #expect(alt.count == neu.count)
        #expect(schnitteAlt > 0)
        #expect(schnitteNeu == 0)
        #expect((neu.max() ?? 0) <= 20)
    }
}
