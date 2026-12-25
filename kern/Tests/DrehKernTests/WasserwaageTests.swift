import Foundation
import Testing
@testable import DrehKern

@Suite struct WasserwaageTests {
    /// Schwerkraft eines iPhones, das um `grad` im Uhrzeigersinn verdreht ist; `kippen` 0 = senkrecht, 90 = liegt.
    private func messen(_ w: inout Wasserwaage, _ grad: Double, kippen: Double = 0, _ zeit: Double) -> WaageAnzeige? {
        let g = grad * .pi / 180
        let laenge = cos(kippen * .pi / 180)
        return w.messen(x: sin(g) * laenge, y: -cos(g) * laenge, zeitS: zeit)
    }

    @Test func aufrechtIstGerade() {
        var w = Wasserwaage()
        #expect(messen(&w, 0, 0) == WaageAnzeige(abweichung: 0, quer: false, gerade: true))
    }

    @Test func linieLiegtGegenDasGeraet() throws {
        var rechts = Wasserwaage()
        let r = try #require(messen(&rechts, 5, 0))
        #expect(r.abweichung == 5)
        #expect(r.linieGrad == -5)
        #expect(!r.gerade)
        var links = Wasserwaage()
        let l = try #require(messen(&links, -5, 0))
        #expect(l.linieGrad == 5)
        #expect(l.wort == "5 Grad nach links gekippt")
    }

    @Test(arguments: [90.0, -90.0, 180.0, 179.8, -179.8])
    func jedeLageKannGeradeSein(grad: Double) throws {
        var w = Wasserwaage()
        let a = try #require(messen(&w, grad, 0))
        #expect(a.gerade)
        #expect(a.quer == (abs(grad) == 90))
    }

    @Test func querZeigtDieAbweichungVomQuer() throws {
        var w = Wasserwaage()
        let a = try #require(messen(&w, 93, 0))
        #expect(a.quer)
        #expect(a.abweichung == 3)
        #expect(a.linieGrad == 87)
    }

    @Test func geradeFlackertNicht() {
        var w = Wasserwaage()
        var zeit = 0.0
        func stand(_ grad: Double) -> Bool? {
            var letzte: WaageAnzeige?
            for _ in 0..<60 {
                zeit += 1.0 / 30
                letzte = messen(&w, grad, zeit)
            }
            return letzte?.gerade
        }
        #expect(stand(0.9) == false)
        #expect(stand(0.5) == true)
        #expect(stand(0.9) == true)
        #expect(stand(1.5) == false)
    }

    @Test func zitternWirdKleiner() throws {
        var w = Wasserwaage()
        var werte: [Double] = []
        for i in 0..<90 {
            let a = try #require(messen(&w, 5 + (i % 2 == 0 ? 1 : -1), Double(i) / 30))
            if i > 30 { werte.append(a.abweichung) }
        }
        let spanne = (werte.max() ?? 0) - (werte.min() ?? 0)
        #expect(spanne < 0.5)
    }

    @Test func hochUndQuerWechseltErstHinterDerDiagonalen() {
        var w = Wasserwaage()
        #expect(messen(&w, 0, 0)?.quer == false)
        #expect(messen(&w, 48, 10)?.quer == false)
        #expect(messen(&w, 52, 20)?.quer == true)
        #expect(messen(&w, 42, 30)?.quer == true)
        #expect(messen(&w, 38, 40)?.quer == false)
    }

    @Test func liegendZeigtNichts() {
        var w = Wasserwaage()
        #expect(messen(&w, 0, kippen: 85, 0) == nil)
        #expect(messen(&w, 0, kippen: 40, 10)?.gerade == true)
        #expect(messen(&w, 0, kippen: 70, 20) != nil)
        #expect(messen(&w, 0, kippen: 75, 30) == nil)
        #expect(messen(&w, 0, kippen: 70, 40) == nil)
    }
}
