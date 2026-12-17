import XCTest
import SwiftUI
import UIKit
import DrehKern
@testable import Cutr

/// Bild der Probe-Seite (Auftrag VG1): `probe_bereit__<geraet>.png` in drei Größen, über `BildHilfe`, nicht über den Katalog
/// (die Probe-Seite ist keine Seite der App und darf den Katalog nicht berühren).
/// Ziel-Ordner: wie bei den anderen Bildern (`BILDER_ORDNER`).
@MainActor
final class ProbeBilder: XCTestCase {

    func testProbeBereit() async throws {
        try FileManager.default.createDirectory(at: BildHilfe.ordner, withIntermediateDirectories: true)
        let saetze = ProbeText.saetze(ProbeText.laden())
        XCTAssertFalse(saetze.isEmpty, "probetext_en.txt fehlt im App-Paket")
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("cutr-probe-bild", isDirectory: true)
        let ausruestung = ProbeAusruestung(
            kamera: TestKamera(ordner: temp),
            neuerZuhoerer: { _ in TestZuhoerer(woerter: []) },
            ordnerSetzen: { _ in },
            bereitmachen: {},
            vorschau: .keine,
            dateiname: "clip.mp4",
            moeglichkeiten: { "3840×2160 bis 30 Bilder/s\n1920×1080 bis 60 Bilder/s" },
            piep: {},
            piepWartenMs: 0,
            uhrMs: GeraetWerte.uhrMs,
            basisOrdner: temp)
        let ablauf = ProbeAblauf(ausruestung: ausruestung, saetze: saetze)
        await ablauf.vorbereiten()
        XCTAssertEqual(ablauf.phase, .bereit)

        for geraet in BildHilfe.geraete {
            let ansicht = AnyView(ProbeSeite(ablauf: ablauf))
            let bild = try BildHilfe.bild(von: ansicht, modus: .dunkel, geraet: geraet, name: "probe_bereit")
            let datei = BildHilfe.ordner.appendingPathComponent("probe_bereit__\(geraet.name).png")
            try BildHilfe.pruefenUndSchreiben(bild, geraet: geraet, datei: datei)
        }
    }
}
