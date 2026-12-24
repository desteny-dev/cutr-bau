import Foundation
import Testing
@testable import DrehKern

/// Auftrag SC2: das Beispiel „Der Tisch“ im Kern (Katalog, Bilder, Beispiel-Modus).
struct SC2BeispielTests {
    @Test("Beispiel: sechs Stücke, Take-Wahl, Kamera-Wechsel, Pausen, eine Stelle von Hand")
    func normal() throws {
        let b = SchnittBeispiel.bauen()
        let a = SchnittAnsicht(b.stand)
        #expect(a.stuecke.count == 6)
        #expect(a.stuecke.map { $0.teilId } == b.teile)
        #expect(a.zielMs == SchnittBeispiel.zielMs)
        #expect(a.stilleAn)
        #expect(a.film.stuecke.count >= 6)
        #expect(a.film.stuecke.allSatisfy { !$0.fehlt })
        #expect(a.takes(teil: b.teile[1]).count == 3)
        #expect(a.takes(teil: b.teile[4]).count == 2)
        #expect(a.stuecke[1].kameras.count > 1)
        #expect(a.stuecke[4].kameras.count > 1)
        #expect(a.pausen.count >= 2, "Pausen: \(a.pausen.count)")
        #expect(a.stellen.contains { $0.herkunft.contains(.hand) })
        #expect(a.dauerMs > 0)
        // Ein Tausch ändert den Film.
        var arbeit = SchnittBearbeitung(b.stand)
        let vorher = sc1Kurz(arbeit.ansicht)
        let tausch = arbeit.ansicht.tausche(teil: b.teile[1], drehId: try #require(b.stand.drehs.first).dreh.id, nummer: 1,
                                            jetzt: SchnittBeispiel.jetzt(1))
        arbeit.ausfuehren(tausch)
        #expect(sc1Kurz(arbeit.ansicht) != vorher)
    }

    @Test("Beispiel mit Lücke: die Aufnahme von Stück 3 liegt nicht auf dem iPhone")
    func luecke() {
        let a = SchnittAnsicht(SchnittBeispiel.bauen(mitLuecke: true).stand)
        #expect(a.stuecke.count == 6)
        let fehlend = a.film.stuecke.filter { $0.fehlt }.map { $0.teilId }
        #expect(fehlend == [a.stuecke[2].teilId])
    }

    @Test("Beispiel leer: geplant, nichts gedreht")
    func leer() {
        let a = SchnittAnsicht(SchnittBeispiel.bauen(leer: true).stand)
        #expect(a.dauerMs == 0)
        #expect(a.stuecke.isEmpty)
    }
}
