import XCTest
import SwiftUI
import UIKit
@testable import Cutr

/// Bilder-Test (Auftrag 01, in Blöcken seit D7): jede Seite aus `SeitenKatalog` in drei Größen als PNG.
/// Ziel-Ordner: Umgebung `BILDER_ORDNER` (beim Aufruf als `TEST_RUNNER_BILDER_ORDNER=…` an xcodebuild),
/// sonst ein Ordner im Temp-Verzeichnis. Datei: `<name>__<geraet>.png`.
/// Mit `BILDER_AUSWAHL` (Anfänge von Seiten-Namen, Komma) zeichnet er nur diese Seiten und `dashboard`. Wie gezeichnet wird: `BildHilfe.swift`.
@MainActor
final class BilderTests: XCTestCase {

    /// Die drei Größen, der Ziel-Ordner und das Zeichnen stehen in `BildHilfe.swift`.
    var ordner: URL { BildHilfe.ordner }

    /// Auswahl der Seiten (Auftrag VB1): Umgebung `BILDER_AUSWAHL` (beim Aufruf als
    /// `TEST_RUNNER_BILDER_AUSWAHL=…`), kommagetrennte Anfänge von Seiten-Namen. Leer oder fehlend = alle Seiten.
    static func auswahl(aus text: String?) -> [String] {
        (text ?? "").split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
    }

    /// Die Seiten, die gezeichnet werden: bei Auswahl alle, deren Name mit einem Anfang beginnt, dazu immer `dashboard`.
    static func gewaehlt(aus alle: [KatalogEintrag], anfaenge: [String]) -> [KatalogEintrag] {
        if anfaenge.isEmpty {
            return alle
        }
        return alle.filter { eintrag in
            eintrag.name == "dashboard" || anfaenge.contains(where: { eintrag.name.hasPrefix($0) })
        }
    }

    func testKatalogIstGueltig() {
        let eintraege = SeitenKatalog.eintraege
        XCTAssertEqual(eintraege.first?.name, "dashboard", "Erster Eintrag muss dashboard sein")
        XCTAssertLessThanOrEqual(eintraege.count, SeitenKatalog.hoechstens, "Katalog über der Obergrenze")
        let platz: Int = Self.blockGroesse * Self.blockAnzahl
        XCTAssertGreaterThanOrEqual(platz, eintraege.count, "Mehr Seiten als Block-Fälle: weitere testSeitenBlock_N anlegen und blockAnzahl erhöhen")
        let namen = eintraege.map(\.name)
        XCTAssertEqual(Set(namen).count, namen.count, "Namen im Katalog doppelt: \(namen)")
        for name in namen {
            XCTAssertNotNil(name.range(of: "^[a-z0-9_]+$", options: .regularExpression), "Name nicht erlaubt: \(name)")
        }
    }

    // MARK: - Seiten in Blöcken (Auftrag D7)

    /// So viele Seiten zeichnet ein Block (mal drei Größen). Codemagic-Lauf 26: Alle 140 Seiten × 3 Größen in einem Lauf
    /// füllten den Speicher von SwiftUI (`exhausted data space`). Darum zeichnet jeder Block nur 20 Seiten (60 Bilder), und
    /// `app/ci.sh bilder` startet jeden Block in einem eigenen xcodebuild-Aufruf, also in einem frischen Prozess:
    /// Der Speicher kann nie über die Grenze eines Blocks hinaus wachsen, egal wie viele Seiten es gibt.
    static let blockGroesse = 20
    /// So viele Block-Fälle gibt es (`testSeitenBlock_0` … `_9`). Reicht für `SeitenKatalog.hoechstens` Seiten.
    static let blockAnzahl = 10

    /// Die Seiten eines Blocks (die `nummer`-ten `blockGroesse` Einträge der gewählten Seiten).
    static func block(aus gewaehlt: [KatalogEintrag], nummer: Int) -> [KatalogEintrag] {
        Array(gewaehlt.dropFirst(nummer * blockGroesse).prefix(blockGroesse))
    }

    func testSeitenBlock_0() throws { try seitenZeichnen(block: 0) }
    func testSeitenBlock_1() throws { try seitenZeichnen(block: 1) }
    func testSeitenBlock_2() throws { try seitenZeichnen(block: 2) }
    func testSeitenBlock_3() throws { try seitenZeichnen(block: 3) }
    func testSeitenBlock_4() throws { try seitenZeichnen(block: 4) }
    func testSeitenBlock_5() throws { try seitenZeichnen(block: 5) }
    func testSeitenBlock_6() throws { try seitenZeichnen(block: 6) }
    func testSeitenBlock_7() throws { try seitenZeichnen(block: 7) }
    func testSeitenBlock_8() throws { try seitenZeichnen(block: 8) }
    func testSeitenBlock_9() throws { try seitenZeichnen(block: 9) }

    /// Zeichnet die Seiten eines Blocks in drei Größen. Scheitert eine Seite, nennt der Test ihren Namen und macht mit der
    /// nächsten weiter. Das Log trägt vor jeder Seite `CUTR_SEITE <name>`, bei einem Absturz steht die letzte dort.
    private func seitenZeichnen(block nummer: Int) throws {
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        let alle = SeitenKatalog.eintraege
        let anfaenge = Self.auswahl(aus: ProcessInfo.processInfo.environment["BILDER_AUSWAHL"])
        // Trifft ein Anfang keine Seite, endet der Test sofort (ein Tippfehler soll keinen Lauf kosten).
        let fehlende = anfaenge.filter { anfang in !alle.contains(where: { $0.name.hasPrefix(anfang) }) }
        for anfang in fehlende where nummer == 0 {
            XCTFail("Auswahl ‚\(anfang)‘ trifft keine Seite")
        }
        if !fehlende.isEmpty {
            return
        }
        let gewaehlt = Self.gewaehlt(aus: alle, anfaenge: anfaenge)
        let teil = Self.block(aus: gewaehlt, nummer: nummer)
        var gezeichnet = 0
        for eintrag in teil {
            print("CUTR_SEITE \(eintrag.name)")
            var ganz = true
            for geraet in BildHilfe.geraete {
                do {
                    // Pro Bild ein eigener Speicher-Bereich: Alles, was SwiftUI und UIKit dafür anlegen, wird danach freigegeben.
                    try autoreleasepool {
                        let bild = try BildHilfe.bild(von: eintrag.baue(), modus: eintrag.modus, geraet: geraet, name: eintrag.name)
                        try BildHilfe.pruefenUndSchreiben(bild, geraet: geraet, datei: ordner.appendingPathComponent("\(eintrag.name)__\(geraet.name).png"))
                    }
                } catch {
                    ganz = false
                    XCTFail("Seite ‚\(eintrag.name)‘ (\(geraet.name)) fehlgeschlagen: \(error)")
                }
            }
            if ganz {
                gezeichnet += 1
            }
        }
        let angabe = anfaenge.isEmpty ? "alle" : anfaenge.joined(separator: ",")
        // `ci.sh` liest `gewaehlt=` und rechnet daraus, wie viele Blöcke es braucht.
        print("CUTR_BILDER block=\(nummer) auswahl=\(angabe) gezeichnet=\(gezeichnet) von=\(teil.count) gewaehlt=\(gewaehlt.count) alle=\(alle.count)")
    }

    /// Probe, dass eine Liste in einer Navigation richtig abgebildet wird
    /// (nicht im Katalog, nur zur Kontrolle der Bild-Technik).
    func testProbeListe() throws {
        let probenOrdner = ordner.appendingPathComponent("_proben", isDirectory: true)
        try FileManager.default.createDirectory(at: probenOrdner, withIntermediateDirectories: true)
        let liste = AnyView(
            NavigationStack {
                List(1...40, id: \.self) { nummer in
                    Text("Zeile \(nummer)")
                }
                .navigationTitle("Probe Liste")
            }
        )
        let geraet = BildHilfe.geraete[2]
        let bild = try BildHilfe.bild(von: liste, modus: .dunkel, geraet: geraet, name: "probe_liste")
        try BildHilfe.pruefenUndSchreiben(bild, geraet: geraet, datei: probenOrdner.appendingPathComponent("liste__\(geraet.name).png"))
    }

    /// Zum Vergleich: Start mit dem alten Verfahren (Seite außerhalb des Bildschirms gezeichnet, bis Bau 5).
    func testProbeAltesVerfahren() throws {
        let probenOrdner = ordner.appendingPathComponent("_proben", isDirectory: true)
        try FileManager.default.createDirectory(at: probenOrdner, withIntermediateDirectories: true)
        let eintrag = try XCTUnwrap(SeitenKatalog.eintraege.first, "Der Katalog ist leer")
        for geraet in BildHilfe.geraete {
            let bild = try BildHilfe.bildAlt(von: eintrag.baue(), modus: eintrag.modus, geraet: geraet)
            let datei = probenOrdner.appendingPathComponent("alt_\(eintrag.name)__\(geraet.name).png")
            try BildHilfe.pruefenUndSchreiben(bild, geraet: geraet, datei: datei)
        }
    }

    /// Maße des Simulators, auf dem der Test läuft (zum Vergleich mit den festen Größen oben).
    func testGeraetMessen() throws {
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        let szene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let fenster = szene?.windows.first
        let bildschirm = szene?.screen
        let umgebung = ProcessInfo.processInfo.environment
        let zeilen = [
            "geraet: \(umgebung["SIMULATOR_DEVICE_NAME"] ?? UIDevice.current.model)",
            "ios: \(UIDevice.current.systemVersion)",
            "punkte: \(bildschirm.map { "\(Int($0.bounds.width)) x \(Int($0.bounds.height))" } ?? "unbekannt")",
            "skala: \(bildschirm.map { "\($0.scale)" } ?? "unbekannt")",
            "rand_oben: \(fenster.map { "\($0.safeAreaInsets.top)" } ?? "unbekannt")",
            "rand_unten: \(fenster.map { "\($0.safeAreaInsets.bottom)" } ?? "unbekannt")",
        ]
        let text = zeilen.joined(separator: "\n") + "\n"
        print("CUTR_GERAET\n" + text)
        try text.write(to: ordner.appendingPathComponent("_geraet.txt"), atomically: true, encoding: .utf8)
    }
}
