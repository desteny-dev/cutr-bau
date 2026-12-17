import Foundation
import Testing
@testable import DrehKern

@Suite("Uhren-Abgleich: Messung, Verlauf, Umrechnen, Genauigkeit")
struct UhrTests {
    /// Die Messung aus dem Beispiel des Auftrags (Kamera B, Regie-Zeit 10 000).
    static let beispielMessung = UhrMessung(t0: 10_000, t1: 512_304, t2: 512_305, t3: 10_009)

    /// Acht Messungen: die beste zuerst, danach sieben schlechtere (Laufzeit 30) im Abstand von 1 s.
    static func gruppe(_ beste: UhrMessung) -> [UhrMessung] {
        let versatz = beste.versatzMs
        return [beste] + (1...7).map { i in
            let t0 = beste.t0 + i * 1000
            return UhrMessung(t0: t0, t1: t0 + versatz + 20, t2: t0 + versatz + 21, t3: t0 + 31)
        }
    }

    /// Verlauf des Beispiels: Stützpunkt bei 10 005 (Versatz 502 300) und zehn Minuten später (Versatz 502 318).
    static func beispielVerlauf() -> UhrVerlauf {
        let spaeter = UhrMessung(t0: 610_000, t1: 1_112_322, t2: 1_112_323, t3: 610_009)
        return UhrVerlauf(gruppe(beispielMessung) + gruppe(spaeter))
    }

    // MARK: Messung

    @Test("Beispiel: Versatz 502 300, Laufzeit 8, Genauigkeit 4")
    func beispielMessungRechnen() {
        let m = Self.beispielMessung
        #expect(m.gueltig)
        #expect(m.versatzMs == 502_300)
        #expect(m.laufzeitMs == 8)
        #expect(m.genauigkeitMs == 4)
        #expect(m.zeitMs == 10_005) // Mitte 10 004,5 halb aufwärts
    }

    @Test("Negative Laufzeit ist ungültig und wird nie Stützpunkt")
    func negativeLaufzeit() {
        let falsch = UhrMessung(t0: 0, t1: 100, t2: 120, t3: 10) // Laufzeit 10 − 20 = −10
        #expect(falsch.laufzeitMs == -10)
        #expect(!falsch.gueltig)
        #expect(!UhrVerlauf([falsch]).istGemessen)
        let verlauf = UhrVerlauf([falsch, Self.beispielMessung])
        #expect(verlauf.stuetzpunkte == [UhrStuetzpunkt(Self.beispielMessung)])
    }

    @Test("Rundung: Versatz halb aufwärts (auch negativ), Genauigkeit aufgerundet")
    func rundung() {
        // (t1 − t0) + (t2 − t3) = −5 → −2,5 → −2
        let negativ = UhrMessung(t0: 0, t1: -2, t2: -1, t3: 2)
        #expect(negativ.versatzMs == -2)
        #expect(negativ.laufzeitMs == 1)
        #expect(negativ.genauigkeitMs == 1)
        // Summe 5 → 2,5 → 3; Laufzeit 7 → Genauigkeit 4
        let positiv = UhrMessung(t0: 0, t1: 6, t2: 6, t3: 7)
        #expect(positiv.versatzMs == 3)
        #expect(positiv.laufzeitMs == 7)
        #expect(positiv.genauigkeitMs == 4)
        let null = UhrMessung(t0: 5, t1: 9, t2: 9, t3: 5)
        #expect(null.laufzeitMs == 0)
        #expect(null.genauigkeitMs == 0)
        #expect(UhrRechnung.halbAuf(-2.5) == -2)
        #expect(UhrRechnung.halbAuf(2.5) == 3)
        #expect(UhrRechnung.halbAuf(-2.51) == -3)
    }

    // MARK: Verlauf

    @Test("Je 8 aufeinanderfolgende Messungen ergeben einen Stützpunkt (kleinste Laufzeit, gleich: die frühere)")
    func stuetzpunkteJe8() {
        // 20 Messungen alle 10 s; Laufzeit (i * 7) % 11 + 2, Versatz 1000 + i.
        let messungen = (0..<20).map { i -> UhrMessung in
            let t0 = i * 10_000
            let lauf = (i * 7) % 11 + 2
            return UhrMessung(t0: t0, t1: t0 + 1000 + i, t2: t0 + 1000 + i, t3: t0 + lauf)
        }
        let verlauf = UhrVerlauf(messungen)
        #expect(verlauf.stuetzpunkte.count == 3) // 8 + 8 + 4
        let erwartet = [0..<8, 8..<16, 16..<20].map { bereich in
            bereich.min { (($0 * 7) % 11, $0) < (($1 * 7) % 11, $1) }!
        }
        #expect(verlauf.stuetzpunkte.map(\.zeitMs) == erwartet.map { UhrRechnung.halbAuf(2 * $0 * 10_000 + ($0 * 7) % 11 + 2, geteiltDurch: 2) })
        // Gleiche Laufzeit: die frühere.
        let gleich = (0..<8).map { i in UhrMessung(t0: i * 1000, t1: i * 1000 + 50, t2: i * 1000 + 50, t3: i * 1000 + 4) }
        #expect(UhrVerlauf(gleich).stuetzpunkte.map(\.zeitMs) == [2])
    }

    @Test("Ausreißer: eine Messung mit 200 ms Laufzeit wird nicht Stützpunkt")
    func ausreisserNichtStuetzpunkt() {
        var messungen = Self.gruppe(UhrMessung(t0: 0, t1: 500, t2: 500, t3: 10))
        // Eine Messung mit 200 ms Laufzeit, Hinweg 190 ms: ihr Versatz läge 90 ms daneben.
        messungen[3] = UhrMessung(t0: 3000, t1: 3000 + 500 + 190, t2: 3000 + 500 + 190, t3: 3200)
        let verlauf = UhrVerlauf(messungen)
        #expect(verlauf.stuetzpunkte.count == 1)
        #expect(verlauf.stuetzpunkte[0].genauigkeitMs == 5)
        #expect(verlauf.stuetzpunkte[0].versatzMs == 495)
    }

    @Test("Reihenfolge der Messungen ist egal; ungültige zählen nicht zur Gruppe")
    func reihenfolgeEgal() {
        let uhr = SimUhr(versatz: 77_000.4, driftMillionstel: 20)
        let messungen = UhrSim.messungen(uhr, bisMs: 300_000)
        let gemischt = messungen.enumerated().sorted { ($0.offset * 37) % 101 < ($1.offset * 37) % 101 }.map(\.element)
        #expect(UhrVerlauf(gemischt).stuetzpunkte == UhrVerlauf(messungen).stuetzpunkte)
        let mitUngueltigen = messungen + [UhrMessung(t0: 5, t1: 0, t2: 0, t3: 1)]
        #expect(UhrVerlauf(mitUngueltigen).stuetzpunkte == UhrVerlauf(messungen).stuetzpunkte)
    }

    @Test("Ohne Messung: nicht gemessen")
    func ohneMessung() {
        let leer = UhrVerlauf()
        #expect(!leer.istGemessen)
        #expect(leer.versatz(regieMs: 0) == nil)
        #expect(leer.genauigkeit(regieMs: 0) == nil)
        #expect(leer.stand(regieJetztMs: 0) == nil)
        #expect(leer.regieZeit(geraetMs: 0) == nil)
        #expect(leer.geraeteZeit(regieMs: 0) == nil)
    }

    @Test("Ein Stützpunkt: fester Versatz, Genauigkeit +1 ms je angefangene 20 s")
    func einStuetzpunkt() {
        let verlauf = UhrVerlauf([Self.beispielMessung])
        #expect(verlauf.versatz(regieMs: -500_000) == 502_300)
        #expect(verlauf.versatz(regieMs: 900_000) == 502_300)
        let fall: [(Int, Int)] = [(10_005, 4), (10_006, 5), (30_005, 5), (30_006, 6), (5, 5), (-9_996, 6), (310_005, 19)]
        for (zeit, genauigkeit) in fall {
            #expect(verlauf.genauigkeit(regieMs: zeit) == genauigkeit, "bei \(zeit)")
        }
        #expect(verlauf.stand(regieJetztMs: 70_005) == UhrStand(versatzMs: 502_300, genauigkeitMs: 7))
    }

    @Test("Beispiel: in der Mitte zwischen den Stützpunkten wird mit Versatz 502 309 gerechnet")
    func beispielZwischenStuetzpunkten() {
        let verlauf = Self.beispielVerlauf()
        #expect(verlauf.stuetzpunkte == [
            UhrStuetzpunkt(zeitMs: 10_005, versatzMs: 502_300, genauigkeitMs: 4),
            UhrStuetzpunkt(zeitMs: 610_005, versatzMs: 502_318, genauigkeitMs: 4),
        ])
        #expect(verlauf.versatz(regieMs: 300_000) == 502_309)
        #expect(verlauf.versatz(regieMs: 310_000) == 502_309)
        #expect(verlauf.versatz(regieMs: 320_000) == 502_309)
        #expect(verlauf.geraeteZeit(regieMs: 300_000) == 802_309)
        #expect(verlauf.regieZeit(geraetMs: 802_309) == 300_000)
    }

    @Test("Vor dem ersten und nach dem letzten Stützpunkt: ohne Steigung")
    func aussenOhneSteigung() {
        let verlauf = Self.beispielVerlauf()
        #expect(verlauf.versatz(regieMs: -1200) == 502_300)
        #expect(verlauf.versatz(regieMs: -600_000) == 502_300)
        #expect(verlauf.versatz(regieMs: 900_000) == 502_318)
        #expect(verlauf.regieZeit(geraetMs: 501_100) == -1200)
        #expect(verlauf.regieZeit(geraetMs: 2_000_000) == 2_000_000 - 502_318)
    }

    @Test("Genauigkeit zwischen zwei Stützpunkten: nach Abstand gewichtet, dazu Abstand zum nächsten")
    func genauigkeitGewichtet() {
        // Stützpunkt 1 bei 0 mit Genauigkeit 2, Stützpunkt 2 bei 100 000 mit Genauigkeit 12.
        let a = UhrMessung(t0: -2, t1: 998, t2: 998, t3: 2)       // Mitte 0, Laufzeit 4
        let b = UhrMessung(t0: 99_988, t1: 100_988, t2: 100_988, t3: 100_012) // Mitte 100 000, Laufzeit 24
        let verlauf = UhrVerlauf(Self.gruppe(a) + Self.gruppe(b))
        #expect(verlauf.stuetzpunkte.map(\.genauigkeitMs) == [2, 12])
        #expect(verlauf.genauigkeit(regieMs: 0) == 2)
        #expect(verlauf.genauigkeit(regieMs: 100_000) == 12)
        // 10 000: 2·0,9 + 12·0,1 = 3 → 3 + 1 (angefangene 20 s zum nächsten)
        #expect(verlauf.genauigkeit(regieMs: 10_000) == 4)
        // 50 000: (2 + 12) ÷ 2 = 7 → 7 + 3
        #expect(verlauf.genauigkeit(regieMs: 50_000) == 10)
        // 90 001: 2·0,09999 + 12·0,90001 = 11,0001 → 12, + 1
        #expect(verlauf.genauigkeit(regieMs: 90_001) == 13)
    }

    @Test("Hin und zurück umrechnen: höchstens 1 ms Unterschied")
    func hinUndZurueck() {
        let uhr = SimUhr(versatz: -3_456_789.3, driftMillionstel: 40)
        let verlauf = UhrVerlauf(UhrSim.messungen(uhr, bisMs: 900_000))
        for r in stride(from: -400_000, through: 1_300_000, by: 7_777) {
            let k = verlauf.geraeteZeit(regieMs: r)!
            #expect(abs(verlauf.regieZeit(geraetMs: k)! - r) <= 1, "bei \(r)")
        }
    }

    // MARK: Nachgestellte Uhren

    @Test("Uhren laufen auseinander (0, 20, 40, −40 Millionstel), Leitung ungleich: Fehler bleibt in der Genauigkeit",
          arguments: [0.0, 20.0, 40.0, -40.0])
    func auseinanderlaufen(drift: Double) {
        for start in UInt64(1)...UInt64(12) {
            let uhr = SimUhr(versatz: 502_300.37 + Double(start) * 1000, driftMillionstel: drift)
            let verlauf = UhrVerlauf(UhrSim.messungen(uhr, SimLeitung(hinMs: 3, zurueckMs: 9, schwankungMs: 20), start: start))
            let ueber = UhrSim.groessteUeberschreitung(verlauf, uhr, von: -300_000, bis: 2_100_000)
            #expect(ueber <= 0, "Drift \(drift), Start \(start): \(ueber) ms über der Genauigkeit")
        }
    }

    @Test("Sehr ungleiche Leitung (hin 1 ms, zurück 30 ms): Fehler bleibt in der Genauigkeit")
    func sehrUngleicheLeitung() {
        for drift in [0.0, 20.0, 40.0] {
            let uhr = SimUhr(versatz: 12_345.6, driftMillionstel: drift)
            let verlauf = UhrVerlauf(UhrSim.messungen(uhr, SimLeitung(hinMs: 1, zurueckMs: 30, schwankungMs: 2), start: 7))
            // Der Versatz liegt rund 14 ms daneben, gemeldet sind rund 16 ms.
            #expect(verlauf.stuetzpunkte.allSatisfy { $0.genauigkeitMs >= 15 })
            #expect(UhrSim.groessteUeberschreitung(verlauf, uhr, von: -300_000, bis: 2_100_000) <= 0, "Drift \(drift)")
        }
    }

    @Test("Verlauf mit Ausreißern (5 % mit 200 ms): keiner wird Stützpunkt, Fehler bleibt in der Genauigkeit")
    func verlaufMitAusreissern() {
        for start in UInt64(1)...UInt64(8) {
            let uhr = SimUhr(versatz: 4_000.2, driftMillionstel: 40)
            let messungen = UhrSim.messungen(uhr, SimLeitung(ausreisser: 0.05), start: start)
            #expect(messungen.contains { $0.laufzeitMs >= 200 }, "Start \(start): kein Ausreißer erzeugt")
            let verlauf = UhrVerlauf(messungen)
            // Die letzte Gruppe kann klein sein; alle vollen Gruppen haben eine gute Messung.
            #expect(verlauf.stuetzpunkte.dropLast().allSatisfy { $0.genauigkeitMs < 100 }, "Start \(start)")
            #expect(UhrSim.groessteUeberschreitung(verlauf, uhr, von: -300_000, bis: 2_100_000) <= 0, "Start \(start)")
        }
    }

    @Test("Uhren mit echten Zeiten (ms seit 1970) rechnen genauso")
    func echteZeiten() {
        let regieStart = 1_796_835_600_000
        let uhr = SimUhr(versatz: -1_234_567.8, driftMillionstel: 30)
        let verlauf = UhrVerlauf(UhrSim.messungen(uhr, start: 3, vonMs: regieStart - 60_000, bisMs: regieStart + 1_200_000))
        #expect(UhrSim.groessteUeberschreitung(verlauf, uhr, von: regieStart - 200_000, bis: regieStart + 1_400_000) <= 0)
    }

    @Test("Gerät 5 min ohne Messung: Genauigkeit wächst, nach dem Nachtragen wieder klein")
    func fuenfMinutenOhneMessung() {
        let uhr = SimUhr(versatz: 88_000.5, driftMillionstel: 40)
        let leitung = SimLeitung(schwankungMs: 4)
        // −60 s … 590 s: 60 + 60 = 120 Messungen = 15 volle Gruppen. Danach 5 min nichts.
        let bisher = UhrVerlauf(UhrSim.messungen(uhr, leitung, start: 5, bisMs: 590_000))
        let jetzt = 900_000
        let letzter = bisher.stuetzpunkte.last!
        let vorher = bisher.stand(regieJetztMs: jetzt)!
        #expect(vorher.genauigkeitMs >= letzter.genauigkeitMs + 15) // 5 min = 15 angefangene 20 s
        #expect(abs(Double(vorher.versatzMs) - (uhr.geraet(Double(jetzt)) - Double(jetzt))) <= Double(vorher.genauigkeitMs))

        // Das Gerät ist wieder da: Messungen ab 900 000 werden nachgetragen.
        let nachgetragen = bisher.mit(UhrSim.messungen(uhr, leitung, start: 6, vonMs: 900_000, bisMs: 1_200_000))
        let nachher = nachgetragen.stand(regieJetztMs: jetzt)!
        #expect(nachher.genauigkeitMs < vorher.genauigkeitMs)
        // Der erste neue Stützpunkt liegt höchstens ~70 s nach 900 000: höchstens 4 ms Zuschlag.
        #expect(nachher.genauigkeitMs <= nachgetragen.stuetzpunkte.map(\.genauigkeitMs).max()! + 4)
        #expect(abs(Double(nachher.versatzMs) - (uhr.geraet(Double(jetzt)) - Double(jetzt))) <= Double(nachher.genauigkeitMs))
        #expect(UhrSim.groessteUeberschreitung(nachgetragen, uhr, von: -60_000, bis: 1_500_000) <= 0)
    }
}
