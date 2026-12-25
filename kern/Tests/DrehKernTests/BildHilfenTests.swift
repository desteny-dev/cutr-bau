import Foundation
import Testing
@testable import DrehKern

/// Ein erfundenes Kamerabild: Grund, darauf Rechtecke mit scharfer oder weicher Kante, etwas Rauschen.
private struct TestBild {
    let breite: Int
    let hoehe: Int
    let zeilenBytes: Int
    var bytes: [UInt8]

    init(breite: Int = 3840, hoehe: Int = 2160, grund: UInt8 = 60, rauschen: Int = 0) {
        self.breite = breite
        self.hoehe = hoehe
        zeilenBytes = breite + 64
        bytes = [UInt8](repeating: grund, count: zeilenBytes * hoehe)
        guard rauschen > 0 else { return }
        var saat: UInt64 = 7
        for i in bytes.indices {
            saat = saat &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let summe = (0..<4).reduce(0) { $0 + Int((saat >> (32 + $1 * 7)) & 127) % (2 * rauschen + 1) } / 2
            bytes[i] = UInt8(max(0, min(255, Int(grund) + summe - 2 * rauschen)))
        }
    }

    /// Helles Rechteck; die Kante verläuft über `weich` Bildpunkte (1 = hart).
    mutating func rechteck(x: Range<Int>, y: Range<Int>, wert: Int, weich: Int) {
        let rand = weich
        for py in max(0, y.lowerBound - rand)..<min(hoehe, y.upperBound + rand) {
            for px in max(0, x.lowerBound - rand)..<min(breite, x.upperBound + rand) {
                let dx = max(x.lowerBound - px, px - x.upperBound + 1, 0)
                let dy = max(y.lowerBound - py, py - y.upperBound + 1, 0)
                let anteil = 1 - Double(max(dx, dy)) / Double(weich)
                guard anteil > 0 else { continue }
                let i = py * zeilenBytes + px
                bytes[i] = UInt8(max(0, min(255, Double(bytes[i]) + (Double(wert) - Double(bytes[i])) * anteil)))
            }
        }
    }

    func auswerten(vergroesserung: Double = 1) -> BildHilfenErgebnis {
        bytes.withUnsafeBufferPointer {
            BildHilfenAnalyse.auswerten($0.baseAddress!, breite: breite, hoehe: hoehe, zeilenBytes: zeilenBytes,
                                        vergroesserung: vergroesserung)
        }
    }
}

/// Auftrag KB: Schärfe und Zu hell als reine Rechnung mit Testbildern.
@Suite("Bild-Hilfen (KB)")
struct BildHilfenTests {
    /// Der umschließende Rahmen der Zellen, die an sind, als Anteile der Breite und Höhe.
    private func rahmen(_ m: BildHilfenMaske) -> (x: ClosedRange<Double>, y: ClosedRange<Double>)? {
        var xs: [Int] = []
        var ys: [Int] = []
        for y in 0..<m.hoehe {
            for x in 0..<m.breite where m.an(x, y) {
                xs.append(x)
                ys.append(y)
            }
        }
        guard let x0 = xs.min(), let x1 = xs.max(), let y0 = ys.min(), let y1 = ys.max() else { return nil }
        let b = Double(m.breite)
        let h = Double(m.hoehe)
        return (Double(x0) / b...Double(x1 + 1) / b, Double(y0) / h...Double(y1 + 1) / h)
    }

    @Test(arguments: [(3840, 2160), (1920, 1080), (1280, 720)])
    func scharfeKanteLeuchtetUnscharfeNicht(breite: Int, hoehe: Int) throws {
        var bild = TestBild(breite: breite, hoehe: hoehe)
        let e = breite / 40
        // Links hart, rechts dieselbe Fläche mit gleichem Kontrast, aber weich.
        bild.rechteck(x: 5 * e..<12 * e, y: 6 * e..<14 * e, wert: 190, weich: 2)
        bild.rechteck(x: 25 * e..<32 * e, y: 6 * e..<14 * e, wert: 190, weich: breite / 120)
        let maske = bild.auswerten().schaerfe
        let r = try #require(rahmen(maske))
        let spiel = 0.006
        #expect(abs(r.x.lowerBound - 5.0 / 40) < spiel)
        #expect(abs(r.x.upperBound - 12.0 / 40) < spiel)
        #expect(abs(r.y.lowerBound - 6 * Double(e) / Double(hoehe)) < 0.01)
        #expect(abs(r.y.upperBound - 14 * Double(e) / Double(hoehe)) < 0.01)
        // Nur die Kante, nicht die Fläche.
        #expect(!maske.an(maske.breite * 17 / 80, maske.hoehe * 10 * e / hoehe))
    }

    @Test func dieKanteLeuchtetRundherumOhneLuecken() {
        var bild = TestBild()
        bild.rechteck(x: 960..<1920, y: 540..<1080, wert: 180, weich: 2)
        let m = bild.auswerten().schaerfe
        // Jede Zeile zwischen oben und unten trifft links und rechts.
        for y in (m.hoehe / 4 + 2)..<(m.hoehe / 2 - 2) {
            let links = (m.breite / 4 - 2...m.breite / 4 + 1).contains { m.an($0, y) }
            let rechts = (m.breite / 2 - 2...m.breite / 2 + 1).contains { m.an($0, y) }
            #expect(links && rechts, "Zeile \(y)")
        }
    }

    @Test func rauschenIstKeineKante() {
        let bild = TestBild(grund: 70, rauschen: 6)
        let m = bild.auswerten().schaerfe
        #expect(Double(m.anzahl) < 0.001 * Double(m.zellen.count))
    }

    /// Bei Zoom 3 ist auch eine scharfe Kante dreimal so breit; mit dem Zoom gerechnet leuchtet sie trotzdem.
    @Test func imZoomLeuchtetDieScharfeKanteAuch() {
        var bild = TestBild()
        bild.rechteck(x: 960..<1920, y: 540..<1080, wert: 190, weich: 12)
        let ohne = bild.auswerten().schaerfe.anzahl
        let mit = bild.auswerten(vergroesserung: 3).schaerfe.anzahl
        // Ohne den Zoom bleiben höchstens ein paar Stellen in den Ecken.
        #expect(mit > 500)
        #expect(ohne * 20 < mit)
        var weich = TestBild()
        weich.rechteck(x: 960..<1920, y: 540..<1080, wert: 190, weich: 100)
        #expect(weich.auswerten(vergroesserung: 3).schaerfe.anzahl == 0)
    }

    @Test func zuHellGenauAufDerFlaeche() throws {
        var bild = TestBild()
        bild.rechteck(x: 2400..<3000, y: 300..<900, wert: 250, weich: 1)
        bild.rechteck(x: 600..<1200, y: 300..<900, wert: 215, weich: 1)
        let m = bild.auswerten().zebra
        let r = try #require(rahmen(m))
        #expect(abs(r.x.lowerBound - 2400.0 / 3840) < 0.002)
        #expect(abs(r.x.upperBound - 3000.0 / 3840) < 0.002)
        #expect(abs(r.y.lowerBound - 300.0 / 2160) < 0.003)
        #expect(abs(r.y.upperBound - 900.0 / 2160) < 0.003)
        let anteil = Double(m.anzahl) / Double(m.zellen.count)
        #expect(abs(anteil - 600.0 * 600 / (3840 * 2160)) < 0.001)
    }

    /// Ein scharfes, helles Rechteck oben links im Sensor-Bild liegt in jeder Lage der Vorschau dort, wo das Bild es zeigt.
    @Test(arguments: [0, 90, 180, 270], [false, true])
    func gedrehtUndGespiegeltAufDemBild(winkel: Int, spiegeln: Bool) throws {
        var bild = TestBild(breite: 1920, hoehe: 1080)
        bild.rechteck(x: 192..<480, y: 108..<216, wert: 250, weich: 1)
        let roh = bild.auswerten()
        let stand = BildHilfenStand.vorschau(format: nil, vorschauWinkel: winkel,
                                             spiegeln: spiegeln, zebraRoh: roh.zebra, schaerfeRoh: roh.schaerfe, hinweis: nil)
        // Die Mitte des Rechtecks: (0,175 | 0,15) im Sensor, im Uhrzeigersinn gedreht, dann gespiegelt.
        var x = 0.175
        var y = 0.15
        for _ in 0..<(winkel / 90) { (x, y) = (1 - y, x) }
        if spiegeln { x = 1 - x }
        for maske in [stand.zebra, stand.schaerfe] {
            #expect((maske.breite > maske.hoehe) == (winkel % 180 == 0))
            let r = try #require(rahmen(maske))
            #expect(abs((r.x.lowerBound + r.x.upperBound) / 2 - x) < 0.01)
            #expect(abs((r.y.lowerBound + r.y.upperBound) / 2 - y) < 0.01)
        }
    }

    @Test func bildFaerbtKanteUndStreifen() throws {
        var bild = TestBild(breite: 1920, hoehe: 1080)
        bild.rechteck(x: 600..<1200, y: 300..<600, wert: 255, weich: 1)
        let roh = bild.auswerten()
        let gruen = BildHilfenFarbe(rot: 0, gruen: 255, blau: 0)
        let schwarz = BildHilfenFarbe(rot: 0, gruen: 0, blau: 0, deckung: 0.5)
        func fertig(_ zebra: BildHilfenMaske, _ schaerfe: BildHilfenMaske) -> BildHilfenBild? {
            BildHilfenBild(BildHilfenStand(lage: .quer, zebra: zebra, schaerfe: schaerfe), kante: gruen, zuHell: schwarz)
        }
        let beide = try #require(fertig(roh.zebra, roh.schaerfe))
        #expect(beide.bytes.count == beide.breite * beide.hoehe)
        #expect(Set(beide.bytes) == [0, 0xFF00_FF00, 0x8000_0000])
        // Etwa die Hälfte der Fläche ist gestreift, die Lücken zeigen das Bild.
        let nurHell = try #require(fertig(roh.zebra, .leer))
        let gestreift = Double(nurHell.bytes.filter { $0 != 0 }.count) / Double(roh.zebra.anzahl)
        #expect(abs(gestreift - 0.5) < 0.05)
        #expect(fertig(.leer, .leer) == nil)
    }

    @Test func kaputteMasseGebenNichts() {
        let bytes = [UInt8](repeating: 0, count: 64)
        let e = bytes.withUnsafeBufferPointer {
            BildHilfenAnalyse.auswerten($0.baseAddress!, breite: 2, hoehe: 8, zeilenBytes: 8)
        }
        #expect(e.schaerfe == .leer)
        #expect(e.zebra == .leer)
    }
}
