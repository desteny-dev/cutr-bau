import XCTest
import SwiftUI
import UIKit
@testable import Cutr

/// D12 (Rückmeldung 20.12.: „Blätter: alles dahinter abgedunkelt/unscharf – überall durchsetzen“): Der Bilder-Test misst,
/// dass hinter einem Blatt wirklich abgedunkelt und unscharf ist. Verglichen wird der obere Teil des Bildes (dort steht das
/// Gerüst, das Blatt liegt unten) ohne und mit Blatt: Mit Blatt ist er dunkler (Schleier) und hat weichere Kanten (Unschärfe).
/// Die Regel dazu prüft `werkzeug/vor_push.mjs` (Blätter nur über `.blatt(...)` und `BlattVorschau`).
@MainActor
final class BlattSchleierBilder: XCTestCase {

    /// So viel des Bildes (von oben) wird verglichen; das Blatt ist niedriger und liegt unten.
    private static let obererAnteil = 0.4
    private static let blattHoehe: CGFloat = 320

    func testBlattDunkeltAb() throws {
        let geraet = BildHilfe.geraete[2]
        let ohne = try bild(AnyView(Geruest(ort: .dreh)), geraet: geraet, name: "schleier_ohne")
        let mit = try bild(AnyView(
            BlattVorschau(titel: "Neues Video", hoehe: Self.blattHoehe) {
                Geruest(ort: .dreh)
            } inhalt: {
                NeuesVideoWahl()
            }
        ), geraet: geraet, name: "schleier_mit")

        let ohneWerte = try XCTUnwrap(Self.werte(ohne), "Bild ohne Blatt ohne Pixel")
        let mitWerte = try XCTUnwrap(Self.werte(mit), "Bild mit Blatt ohne Pixel")
        print("CUTR_SCHLEIER hell ohne=\(ohneWerte.helligkeit)/\(ohneWerte.kanten) mit=\(mitWerte.helligkeit)/\(mitWerte.kanten)")
        XCTAssertLessThan(mitWerte.helligkeit, ohneWerte.helligkeit, "Hinter dem Blatt ist nicht abgedunkelt")
        XCTAssertLessThan(mitWerte.kanten, ohneWerte.kanten, "Hinter dem Blatt ist nicht unscharf")

        let probenOrdner = BildHilfe.ordner.appendingPathComponent("_proben", isDirectory: true)
        try FileManager.default.createDirectory(at: probenOrdner, withIntermediateDirectories: true)
        try BildHilfe.pruefenUndSchreiben(mit, geraet: geraet, datei: probenOrdner.appendingPathComponent("blatt_schleier__\(geraet.name).png"))
    }

    /// R13: Auch eine Bestätigung („Abmelden?“) ist ein Blatt: Dahinter ist alles abgedunkelt und unscharf.
    func testBestaetigungDunkeltAb() throws {
        let geraet = BildHilfe.geraete[2]
        let ohne = try bild(AnyView(Geruest(ort: .dreh)), geraet: geraet, name: "bestaetigung_ohne")
        let mit = try bild(AnyView(
            BlattVorschau(titel: "Abmelden?", hoehe: Self.blattHoehe) {
                Geruest(ort: .dreh)
            } inhalt: {
                BestaetigungKoerper(
                    text: "Du wirst abgemeldet.", bestaetigenTitel: "Abmelden", kennung: Bedienkennung.kontoAbmeldenBestaetigen,
                    schliessen: {}, bestaetigen: {})
            }
        ), geraet: geraet, name: "bestaetigung_mit")
        let ohneWerte = try XCTUnwrap(Self.werte(ohne), "Bild ohne Bestätigung ohne Pixel")
        let mitWerte = try XCTUnwrap(Self.werte(mit), "Bild mit Bestätigung ohne Pixel")
        XCTAssertLessThan(mitWerte.helligkeit, ohneWerte.helligkeit, "Hinter der Bestätigung ist nicht abgedunkelt")
        XCTAssertLessThan(mitWerte.kanten, ohneWerte.kanten, "Hinter der Bestätigung ist nicht unscharf")
    }

    /// R13: Ist die Kanal-Pille aufgeklappt, dunkelt auch die Tab-Leiste unten ab (der untere Streifen des Bildes).
    func testLeisteDunkeltBeiKanalPilleAb() throws {
        let geraet = BildHilfe.geraete[2]
        let zu = try bild(AnyView(Geruest(ort: .dreh)), geraet: geraet, name: "leiste_zu")
        let offen = try bild(AnyView(Geruest(ort: .dreh, kanalOffen: true)), geraet: geraet, name: "leiste_offen")
        let zuWerte = try XCTUnwrap(Self.werte(zu, unten: true), "Bild ohne Pille ohne Pixel")
        let offenWerte = try XCTUnwrap(Self.werte(offen, unten: true), "Bild mit Pille ohne Pixel")
        XCTAssertLessThan(offenWerte.helligkeit, zuWerte.helligkeit, "Die Tab-Leiste ist bei offener Kanal-Pille nicht abgedunkelt")
        XCTAssertLessThan(offenWerte.kanten, zuWerte.kanten, "Die Tab-Leiste ist bei offener Kanal-Pille nicht unscharf")
    }

    private func bild(_ ansicht: AnyView, geraet: BildHilfe.Geraet, name: String) throws -> UIImage {
        let fertig = AnyView(ansicht.environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        return try BildHilfe.bild(von: fertig, modus: .hell, geraet: geraet, name: name)
    }

    struct Werte {
        /// Mittlere Helligkeit (0–255) im oberen Teil.
        let helligkeit: Double
        /// Mittlerer Unterschied zwischen waagrechten Nachbarn (0–255): je unschärfer, desto kleiner.
        let kanten: Double
    }

    /// So viel des Bildes (von unten) ist die Tab-Leiste (R13).
    private static let untererAnteil = 0.12

    /// Helligkeit und Kantenstärke des oberen Teils (mit `unten` des unteren Streifens mit der Tab-Leiste), auf ein Drittel verkleinert.
    static func werte(_ bild: UIImage, unten: Bool = false) -> Werte? {
        guard let cg = bild.cgImage else { return nil }
        let breite = max(2, cg.width / 3)
        let hoehe = max(2, cg.height / 3)
        var pixel = [UInt8](repeating: 0, count: breite * hoehe * 4)
        let gezeichnet: Bool = pixel.withUnsafeMutableBytes { speicher in
            guard let ctx = CGContext(data: speicher.baseAddress, width: breite, height: hoehe, bitsPerComponent: 8,
                                      bytesPerRow: breite * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: breite, height: hoehe))
            return true
        }
        guard gezeichnet else { return nil }
        // Zeile 0 im Speicher ist die oberste Zeile des Bildes.
        let zeilen = max(1, Int(Double(hoehe) * (unten ? untererAnteil : obererAnteil)))
        let erste = unten ? hoehe - zeilen : 0
        var summe = 0.0
        var kanten = 0.0
        var anzahl = 0
        var paare = 0
        for y in erste..<(erste + zeilen) {
            var vorher: Double?
            for x in 0..<breite {
                let i = (y * breite + x) * 4
                let rot = Double(pixel[i])
                let gruen = Double(pixel[i + 1])
                let blau = Double(pixel[i + 2])
                let wert = 0.2126 * rot + 0.7152 * gruen + 0.0722 * blau
                summe += wert
                anzahl += 1
                if let vorher {
                    kanten += abs(wert - vorher)
                    paare += 1
                }
                vorher = wert
            }
        }
        guard anzahl > 0, paare > 0 else { return nil }
        return Werte(helligkeit: summe / Double(anzahl), kanten: kanten / Double(paare))
    }
}
