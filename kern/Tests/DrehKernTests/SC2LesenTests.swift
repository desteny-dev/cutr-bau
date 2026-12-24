import Foundation
import Testing
@testable import DrehKern

/// Auftrag SC2: was die Seite über ein Stück liest (Aufnahme fehlt, Kamera-Folge, Zeile, Bewertung).
struct SC2LesenTests {
    @Test("Die Aufnahme fehlt nur im Stück, dessen Dateien nicht da sind")
    func fehlt() throws {
        let normal = SchnittAnsicht(SchnittBeispiel.bauen().stand)
        #expect(normal.stuecke.allSatisfy { !normal.fehlt(teil: $0.teilId) })
        let luecke = SchnittAnsicht(SchnittBeispiel.bauen(mitLuecke: true).stand)
        let fehlend = luecke.stuecke.filter { luecke.fehlt(teil: $0.teilId) }
        #expect(!fehlend.isEmpty)
        #expect(fehlend.count < luecke.stuecke.count)
        #expect(!normal.fehlt(teil: Kennung()))
    }

    @Test("Kamera-Folge und Zeile unter dem Stück")
    func zeile() throws {
        let b = SchnittBeispiel.bauen()
        let a = SchnittAnsicht(b.stand)
        let werkzeug = try #require(a.stueck(teil: b.teile[1]))
        #expect(werkzeug.kameraFolge.count > 1)
        let zeile = a.stueckZeile(teil: b.teile[1])
        #expect(zeile.hasPrefix("Take " + String(werkzeug.takeNummer)))
        #expect(zeile.contains("\u{2192}"))
        #expect(zeile.contains(werkzeug.uebergangText))
        let erstes = try #require(a.stueck(teil: b.teile[0]))
        #expect(erstes.kameraFolge.count == 1)
        #expect(!a.stueckZeile(teil: b.teile[0]).contains("\u{2192}"))
        #expect(a.stueckZeile(teil: Kennung()).isEmpty)
    }

    @Test("Bewertung des Takes im Stück")
    func bewertung() throws {
        let b = SchnittBeispiel.bauen()
        var arbeit = SchnittBearbeitung(b.stand)
        let teil = b.teile[1]
        let vorher = arbeit.ansicht.bewertungZeichen(teil: teil)
        let id = try #require(arbeit.ansicht.stueck(teil: teil)?.takeId)
        arbeit.ausfuehren(arbeit.ansicht.bewerte(takeId: id, wert: .gut, jetzt: SchnittBeispiel.jetzt(1)))
        let nachher = try #require(arbeit.ansicht.bewertung(teil: teil))
        #expect(nachher.vomNutzer)
        #expect(arbeit.ansicht.bewertungZeichen(teil: teil) == nachher.zeichen)
        _ = vorher
        #expect(arbeit.ansicht.bewertung(teil: Kennung()) == nil)
    }
}
