import Foundation
import Testing
@testable import DrehKern

// Auftrag DA14: die festen Texte der Take-Seiten (eine Stelle für Knöpfe, Dreier-Wahl, Kamera-Zeile, Rückgängig).

@Suite("DA14: Texte der Take-Seiten")
struct DA14TexteTests {
    let bsp = TakeBeispiel.bauen()
    var jetzt: Zeitpunkt { TakeBeispiel.jetzt }

    @Test("Dreier-Wahl: Empfehlung ◇ und deine Wahl ◆ stehen getrennt auf dem Platz")
    func dreierWahl() throws {
        let vorher = try #require(bsp.lage.takeBlick(bsp.takes[1]))
        let ohne = vorher.plaetze.map { $0.beschriftung }
        // Ohne deine Bewertung steht nur ◇ auf dem Platz der Empfehlung.
        let mitEmpfehlung = ohne.filter { $0.hasPrefix("\u{25C7}") }
        #expect(mitEmpfehlung.count == 1)
        #expect(ohne.filter { $0.contains("\u{25C6}") }.isEmpty)

        let tipp = try #require(bsp.lage.bewerten(takeId: bsp.takes[1], wert: .schlecht, jetzt: jetzt))
        let nachher = try #require(bsp.lage.nach([tipp]).takeBlick(bsp.takes[1]))
        let platz = try #require(nachher.plaetze.first { $0.wert == .schlecht })
        #expect(platz.beschriftung.contains("\u{25C6}"))
        // Die Empfehlung bleibt dort sichtbar, wo sie war.
        #expect(nachher.plaetze.filter { $0.beschriftung.contains("\u{25C7}") }.count == 1)
    }

    @Test("Kamera-Zeile: Beschriftung mit Plan, Text für „fehlt“")
    func kameraTexte() throws {
        let v = try #require(bsp.lage.vorschau(bsp.takes[1]))
        let b = try #require(v.kamera.eintrag(.b))
        #expect(b.beschriftung.hasPrefix("Kam. B"))
        #expect(b.fehltText == "Kam. B fehlt")
        let drei = try #require(bsp.lage.vorschau(bsp.takes[2]))
        let fehlt = try #require(drei.kamera.eintraege.first { $0.fehlt })
        #expect(fehlt.geraetId == nil)
    }

    @Test("Prüf-Knopf und Zahl am Knopf")
    func pruefTexte() throws {
        let liste = try #require(bsp.lage.pruefListe())
        let knopf = try #require(liste.zeilen.compactMap { $0.knoepfe.first }.first)
        #expect(knopf.beschriftung.hasPrefix("gehört zu "))
        #expect(TakeSeitenText.pruefen(3) == "Bitte prüfen (3)")
    }

    @Test("Rückgängig-Text je Art des Tipps; jede zurücknehmbare Art hat einen eigenen Satz")
    func rueckgaengigTexte() {
        let arten: [EreignisArt] = [.besterTake, .takeBewertet, .takeGrenzen, .takeVerworfen, .takeKamera, .pruefenGeloest]
        let saetze = Set(arten.map { TakeSeitenText.aenderung($0) })
        #expect(saetze.count == arten.count)
        #expect(!saetze.contains("Geändert"))
        for art in arten { #expect(TakeAbleitung.zuruecknehmbareArten.contains(art)) }
    }
}
