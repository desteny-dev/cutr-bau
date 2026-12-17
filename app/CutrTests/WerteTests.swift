import XCTest
import UIKit
import DrehKern
@testable import Cutr

/// Prüft `Werte.swift` (Auftrag 14): Kontrast jedes Paars Text/Hintergrund mindestens 4,5 : 1 (hell und dunkel)
/// und keine Schrift unter 13 pt (Ausnahme: Plakette 11 pt, laut Vorgabe).
@MainActor
final class WerteTests: XCTestCase {

    func testKontrastJedesTextPaars() {
        var zeilen: [String] = []
        for (stil, wort) in [(UIUserInterfaceStyle.dark, "dunkel"), (.light, "hell")] {
            let merkmale = UITraitCollection(userInterfaceStyle: stil)
            for paar in Werte.textPaare {
                let grund = Self.rgba(paar.grund.resolvedColor(with: merkmale))
                let text = Self.mischen(Self.rgba(paar.text.resolvedColor(with: merkmale)), ueber: grund)
                let wert = Self.kontrast(text, grund)
                zeilen.append(String(format: "%@ · %@ · %.2f", paar.name, wort, wert))
                XCTAssertGreaterThanOrEqual(wert, 4.5, "Kontrast \(paar.name) (\(wort)): \(wert)")
            }
        }
        print("CUTR_KONTRAST\n" + zeilen.joined(separator: "\n"))
    }

    func testKeineSchriftUnter13() {
        let standard = UITraitCollection(preferredContentSizeCategory: .large)
        for schrift in Schrift.allCases {
            let system = UIFont.preferredFont(forTextStyle: schrift.stil, compatibleWith: standard).pointSize
            XCTAssertEqual(schrift.groesse, system, accuracy: 0.01, "\(schrift): Größe passt nicht zum System-Stil")
            if schrift.ausnahmeUnter13 {
                XCTAssertGreaterThanOrEqual(schrift.groesse, 11, "\(schrift): nichts unter 11 pt")
            } else {
                XCTAssertGreaterThanOrEqual(schrift.groesse, 13, "\(schrift): unter 13 pt")
            }
        }
        XCTAssertEqual(Schrift.allCases.filter(\.ausnahmeUnter13), [.plakette], "Nur die Plakette darf unter 13 pt liegen")
        XCTAssertGreaterThanOrEqual(Schrift.eingabe.groesse, 16, "Eingaben mindestens 16 pt")
    }

    func testFormatFarbenSindVerschieden() {
        for stil in [UIUserInterfaceStyle.dark, .light] {
            let merkmale = UITraitCollection(userInterfaceStyle: stil)
            let format = Set(Werte.formatFarbenUI.map { Self.hex($0.resolvedColor(with: merkmale)) })
            XCTAssertEqual(format.count, FormatFarbe.allCases.count, "Jede Format-Farbe ist eine eigene (\(stil.rawValue))")
        }
    }

    /// Auftrag D5, Punkt 1: Die ganze Farbreihe (Format und Stand) ist in jedem Modus paarweise verschieden,
    /// und jede Farbe der Reihe steht mit Grund in `Werte.textPaare` (dort wird der Kontrast geprüft).
    func testFarbReiheIstVerschiedenUndGeprueft() {
        XCTAssertEqual(Werte.farbReihe.count, FormatFarbe.allCases.count + StandFarbe.allCases.count)
        for stil in [UIUserInterfaceStyle.dark, .light] {
            let merkmale = UITraitCollection(userInterfaceStyle: stil)
            let tonListe = Werte.farbReihe.map { Self.hex($0.farbe.resolvedColor(with: merkmale)) }
            XCTAssertEqual(Set(tonListe).count, tonListe.count, "Keine zwei Farben der Reihe sind gleich (\(stil.rawValue))")
        }
        let namen = Set(Werte.textPaare.map(\.name))
        for farbe in StandFarbe.allCases {
            XCTAssertTrue(namen.contains("Stand \(farbe.rawValue) auf hintergrund"), "Stand \(farbe.rawValue) fehlt in der Prüfung")
            XCTAssertTrue(namen.contains("Stand \(farbe.rawValue) auf karte"), "Stand \(farbe.rawValue) fehlt in der Prüfung")
        }
        for farbe in FormatFarbe.allCases {
            XCTAssertTrue(namen.contains("Plakette \(farbe.rawValue) auf karte"), "Format \(farbe.rawValue) fehlt in der Prüfung")
        }
    }

    /// Grün gehört allein dem Stand „erledigt“: Beim Anlegen eines Formats wird kein Grün (und kein Grau) angeboten.
    func testGruenNurFuerErledigt() {
        XCTAssertFalse(AnlegeStandard.farben.contains(.gruen))
        XCTAssertFalse(AnlegeStandard.farben.contains(.grau))
        XCTAssertEqual(StandFarbe.erledigt.name, "Grün")
        XCTAssertNotEqual(FormatFarbe.gruen.name, "Grün")
    }

    func testTippflaechenUndMasse() {
        XCTAssertGreaterThanOrEqual(Mass.tippMin, 44)
        XCTAssertGreaterThanOrEqual(Mass.knopfHoehe, Mass.tippMin)
        XCTAssertGreaterThanOrEqual(Mass.leisteKapsel, Mass.tippMin)
        XCTAssertLessThanOrEqual(Mass.plusKnopf, Mass.tippMin, "Der ＋-Kreis sitzt in einer Tippfläche von 44 pt")
        XCTAssertGreaterThanOrEqual(Mass.zeileMin, 52)
    }

    func testMasseDerVersion4() {
        XCTAssertGreaterThanOrEqual(Mass.hervorhebungRand, 2, "Der Rahmen der Treffer ist deutlich zu sehen")
        XCTAssertLessThan(Mass.rasterHoch, 1, "Hochformat ist höher als breit")
        XCTAssertGreaterThan(Mass.rasterQuer, 1, "Querformat ist breiter als hoch")
        XCTAssertGreaterThanOrEqual(Mass.stempel, Mass.tippMin / 2, "Das Zeichen auf dem Bild ist deutlich zu sehen")
        XCTAssertEqual(Werte.formatFarbenUI.count, FormatFarbe.allCases.count, "Jede Format-Farbe steht in der Liste der Werte")
    }

    // MARK: - Rechnung (WCAG 2)

    struct RGBA {
        var r: Double, g: Double, b: Double, a: Double
    }

    static func rgba(_ farbe: UIColor) -> RGBA {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        farbe.getRed(&r, green: &g, blue: &b, alpha: &a)
        func klemmen(_ x: CGFloat) -> Double { min(max(Double(x), 0), 1) }
        return RGBA(r: klemmen(r), g: klemmen(g), b: klemmen(b), a: klemmen(a))
    }

    /// Halbdurchsichtigen Text auf den Hintergrund rechnen.
    static func mischen(_ oben: RGBA, ueber unten: RGBA) -> RGBA {
        RGBA(r: oben.r * oben.a + unten.r * (1 - oben.a),
             g: oben.g * oben.a + unten.g * (1 - oben.a),
             b: oben.b * oben.a + unten.b * (1 - oben.a),
             a: 1)
    }

    static func helligkeit(_ f: RGBA) -> Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(f.r) + 0.7152 * linear(f.g) + 0.0722 * linear(f.b)
    }

    static func kontrast(_ a: RGBA, _ b: RGBA) -> Double {
        let ha = helligkeit(a), hb = helligkeit(b)
        return (max(ha, hb) + 0.05) / (min(ha, hb) + 0.05)
    }

    static func hex(_ farbe: UIColor) -> String {
        let f = rgba(farbe)
        return String(format: "%02X%02X%02X", Int((f.r * 255).rounded()), Int((f.g * 255).rounded()), Int((f.b * 255).rounded()))
    }
}
