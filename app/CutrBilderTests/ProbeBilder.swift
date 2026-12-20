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
        try await bildSchreiben(name: "probe_bereit", sprache: .englisch, art: .ablesen)
    }

    /// E02: Deutsch, „Ablesen“ (so sieht Jonathan die Probe) und „Frei“ ohne Text.
    func testProbeDeutschAblesen() async throws {
        try await bildSchreiben(name: "probe_de_ablesen", sprache: .deutsch, art: .ablesen)
    }

    func testProbeDeutschFrei() async throws {
        try await bildSchreiben(name: "probe_de_frei", sprache: .deutsch, art: .frei)
    }

    private func bildSchreiben(name: String, sprache: ProbeSprache, art: ProbeArt) async throws {
        try FileManager.default.createDirectory(at: BildHilfe.ordner, withIntermediateDirectories: true)
        let saetze = ProbeText.ausPaket(sprache)
        XCTAssertFalse(saetze.isEmpty, "probetext_\(sprache.code).txt fehlt im App-Paket")
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("cutr-probe-bild", isDirectory: true)
        let ausruestung = ProbeAusruestung(
            kamera: TestKamera(ordner: temp),
            neuerZuhoerer: { _, _ in TestZuhoerer(woerter: []) },
            ordnerSetzen: { _ in },
            bereitmachen: {},
            vorschau: .keine,
            dateiname: "clip.mp4",
            moeglichkeiten: { "3840×2160 bis 30 Bilder/s\n1920×1080 bis 60 Bilder/s" },
            piep: {},
            piepWartenMs: 0,
            uhrMs: GeraetWerte.uhrMs,
            basisOrdner: temp)
        let ablauf = ProbeAblauf(ausruestung: ausruestung, texte: { ProbeText.ausPaket($0) }, sprache: sprache, art: art)
        await ablauf.vorbereiten()
        XCTAssertEqual(ablauf.phase, .bereit)

        for geraet in BildHilfe.geraete {
            let ansicht = AnyView(ProbeSeite(ablauf: ablauf))
            let bild = try BildHilfe.bild(von: ansicht, modus: .dunkel, geraet: geraet, name: name)
            let datei = BildHilfe.ordner.appendingPathComponent("\(name)__\(geraet.name).png")
            try BildHilfe.pruefenUndSchreiben(bild, geraet: geraet, datei: datei)
        }
    }
}
