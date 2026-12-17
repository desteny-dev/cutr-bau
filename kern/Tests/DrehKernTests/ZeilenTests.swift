import Foundation
import Testing

@testable import DrehKern

/// D8F: Alles, was der Kern zeilenweise liest, vertraegt `\n` (LF) und `\r\n` (CRLF) gleich. Beispiel-Datei einmal mit LF und
/// einmal mit CRLF; dasselbe Ergebnis. Die Zeilenenden werden hier im Test gesetzt, nicht aus der Datei geholt (Git kann sie je
/// nach Einstellung am PC aendern).
@Suite("Zeilenenden: LF und CRLF geben dasselbe Ergebnis")
struct ZeilenTests {
    static let lf = "\n"
    static let crlf = "\r\n"

    /// Die Beispiel-Datei als Text mit genau diesem Zeilenende.
    static func text(_ name: String, ende: String) throws -> String {
        let roh = String(decoding: try DrehBeispiele.datei(name), as: UTF8.self)
        return Zeilen.teilen(roh).map { $0 + ende }.joined()
    }

    @Test("Ereignis-Datei: LF und CRLF lesen dieselben Ereignisse, ohne Absturz")
    func ereignisDatei() throws {
        for name in ["nachdrehen", "teil_fuer_teil", "in_einem_durch"] {
            let mitLF = try EreignisDatei.lesen(Data(try Self.text(name, ende: Self.lf).utf8))
            let mitCRLF = try EreignisDatei.lesen(Data(try Self.text(name, ende: Self.crlf).utf8))
            #expect(!mitLF.ereignisse.isEmpty)
            #expect(mitCRLF == mitLF)
            #expect(mitCRLF.kaputteZeilen == 0 && !mitCRLF.abgeschnitten)
        }
    }

    @Test("Ereignis-Datei mit kaputter Zeile mitten drin: LF und CRLF zaehlen sie gleich, die anderen bleiben")
    func kaputteZeileBeiBeidenEnden() throws {
        let ganz = try EreignisDatei.lesen(try DrehBeispiele.datei("nachdrehen"))
        for ende in [Self.lf, Self.crlf] {
            var zeilen = Zeilen.teilen(try Self.text("nachdrehen", ende: ende))
            zeilen[2] = "{kaputt"
            let gelesen = try EreignisDatei.lesen(Data((zeilen.joined(separator: ende) + ende).utf8))
            #expect(gelesen.kaputteZeilen == 1)
            #expect(!gelesen.abgeschnitten)
            var ohneDritte = ganz.ereignisse
            ohneDritte.remove(at: 2)
            #expect(gelesen.ereignisse == ohneDritte)
        }
    }

    @Test("Abgeschnittene letzte Zeile wird bei LF und CRLF gleich erkannt")
    func abgeschnitten() throws {
        for ende in [Self.lf, Self.crlf] {
            let text = try Self.text("nachdrehen", ende: ende) + "{\"zeit"
            let gelesen = try EreignisDatei.lesen(Data(text.utf8))
            #expect(gelesen.abgeschnitten)
            #expect(gelesen.kaputteZeilen == 0)
        }
    }

    @Test("Zeilen teilen: LF, CRLF und gemischt geben dieselben Zeilen; leere bleiben, die letzte leere nicht")
    func teilen() {
        let erwartet = ["a", "", "b c", "d"]
        #expect(Zeilen.teilen("a\n\nb c\nd\n") == erwartet)
        #expect(Zeilen.teilen("a\r\n\r\nb c\r\nd\r\n") == erwartet)
        #expect(Zeilen.teilen("a\r\n\nb c\nd") == erwartet)
        #expect(Zeilen.teilen("").isEmpty)
        #expect(Zeilen.vereinheitlicht("a\r\nb\r\n") == "a\nb\n")
        #expect(Zeilen.vereinheitlicht("a\nb") == "a\nb")
    }

    @Test("Absaetze: Leerzeilen trennen, bei LF und CRLF gleich")
    func absaetze() {
        let lf = "Eins. Zwei.\nnoch Zeile.\n\n\nDrei.\n"
        let crlf = lf.replacingOccurrences(of: "\n", with: "\r\n")
        #expect(Zeilen.absaetze(lf) == ["Eins. Zwei.\nnoch Zeile.", "Drei."])
        #expect(Zeilen.absaetze(crlf) == Zeilen.absaetze(lf))
    }

    @Test("Messung.durchgang: der Text mit LF und mit CRLF ergibt dieselben Teile")
    func messungText() {
        let lf = "Erster Satz. Zweiter Satz.\n\nDritter Satz.\n"
        let crlf = lf.replacingOccurrences(of: "\n", with: "\r\n")
        let transkript = Transkript(clipId: Kennung(), sprache: "de", woerter: [])
        let a = Messung.durchgang(name: "lf", text: lf, transkript: transkript, ereignisse: [])
        let b = Messung.durchgang(name: "crlf", text: crlf, transkript: transkript, ereignisse: [])
        #expect(a.teile.count == 2)
        #expect(b.teile.map(\.text) == a.teile.map(\.text))
    }
}
