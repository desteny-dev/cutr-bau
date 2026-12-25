import Testing
@testable import DrehKern

@Suite("DN: Rechenzeit je Schritt")
struct DNSchrittMessungTests {
    private func messung(_ zeiten: [Double], langsamer: Double = 1) -> SchrittMessung {
        var m = SchrittMessung(langsamer: langsamer)
        for z in zeiten { m.schritt(ms: z) }
        return m
    }

    @Test("Mittel und schlechtestes Zehntel: zwei Ausreißer unter zwanzig Schritten")
    func zehntel() {
        let m = messung(Array(repeating: 2.0, count: 18) + [10.0, 12.0])
        #expect(m.mittelMs == 2.9)
        #expect(m.zehntelMs == 11)
        #expect(!m.haelt)
    }

    @Test("Ein Rechner, der doppelt so lange braucht, zählt halb")
    func umgerechnet() {
        let zeiten = Array(repeating: 6.0, count: 20)
        #expect(!messung(zeiten).haelt)
        let halb = messung(zeiten, langsamer: 2)
        #expect(halb.mittelMs == 3)
        #expect(halb.haelt)
    }

    @Test("Das Tempo ist die mittlere Probe: Eine gestörte ändert nichts")
    func tempo() {
        #expect(SchrittMessung.langsamer(proben: [5, 4, 90, 5, 6], iPhoneMs: 2.5) == 2)
        #expect(SchrittMessung.langsamer(proben: [], iPhoneMs: 2.5) == 1)
    }

    @Test("Ohne Schritte ist nichts bewiesen, unsinniges Tempo zählt nicht")
    func leer() {
        #expect(!SchrittMessung().haelt)
        #expect(SchrittMessung(langsamer: 0).langsamer == 1)
        #expect(messung([3]).zehntelMs == 3)
    }
}
