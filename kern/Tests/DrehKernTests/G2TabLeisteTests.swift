import Foundation
import Testing

@testable import DrehKern

// Auftrag G2 (A10): die Regeln der Tab-Leiste.
@Suite("G2 – Tab-Leiste")
struct G2TabLeisteTests {
    @Test("Die Leiste steht überall, nur nicht im Vollbild-Dreh und bei offener Tastatur")
    func sichtbarkeit() {
        #expect(TabLeiste.sichtbar(drehVollbild: false, tastaturOffen: false))
        #expect(!TabLeiste.sichtbar(drehVollbild: true, tastaturOffen: false))
        #expect(!TabLeiste.sichtbar(drehVollbild: false, tastaturOffen: true))
        #expect(!TabLeiste.sichtbar(drehVollbild: true, tastaturOffen: true))
    }

    @Test("Ein Tipp auf den gewählten Tab führt zurück zur Grundansicht, auf einen anderen Tab wechselt er")
    func tipp() {
        #expect(TabLeiste.tipp(gewaehlt: false, tiefe: 0) == .wechseln)
        #expect(TabLeiste.tipp(gewaehlt: false, tiefe: 3) == .wechseln)
        #expect(TabLeiste.tipp(gewaehlt: true, tiefe: 2) == .zurGrundansicht)
        #expect(TabLeiste.tipp(gewaehlt: true, tiefe: 1) == .zurGrundansicht)
        #expect(TabLeiste.tipp(gewaehlt: true, tiefe: 0) == .nichts)
    }
}
