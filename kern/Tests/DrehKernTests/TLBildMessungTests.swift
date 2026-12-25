import Testing
@testable import DrehKern

@Suite("TL: Bild-Zähler")
struct TLBildMessungTests {
    private let takt = 1000.0 / 60

    @Test("Ohne Aussetzer: 60 Bilder je Sekunde, nichts ausgelassen")
    func glatt() {
        var messung = BildMessung()
        for i in 0...60 { messung.bild(beiMs: 5000 + Double(i) * takt, taktMs: takt) }
        #expect(messung.jeSekunde == 60)
        #expect(messung.ausgelassen == 0)
        #expect(messung.text == "60 B/s, 0 ausgelassen, längstes 17 ms")
    }

    @Test("Ein Aussetzer von drei Takten zählt als zwei ausgelassene Bilder und ist das längste")
    func aussetzer() {
        var messung = BildMessung()
        for i in 0...30 { messung.bild(beiMs: Double(i) * takt, taktMs: takt) }
        for i in 33...60 { messung.bild(beiMs: Double(i) * takt, taktMs: takt) }
        #expect(messung.ausgelassen == 2)
        #expect(messung.bilder == 58)
        #expect(messung.text == "58 B/s, 2 ausgelassen, längstes 50 ms")
    }

    @Test("Zu kurz: keine Zeile")
    func kurz() {
        var messung = BildMessung()
        #expect(messung.text == nil)
        messung.bild(beiMs: 10, taktMs: takt)
        messung.bild(beiMs: 10 + takt, taktMs: takt)
        #expect(messung.text == nil)
        #expect(BildMessung().jeSekunde == 0)
    }
}
