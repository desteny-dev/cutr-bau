import XCTest
import DrehKern
@testable import Cutr

/// Auftrag E03: der Aufnahme-Dienst in der App ohne Gerät (Simulator-Fassung), die Geräte-Kennung und die Drehs mit
/// Ereignissen in den Daten. Die Regeln selbst prüft der Kern (`AufnahmeTests`); hier nur die Verdrahtung.
@MainActor
final class AufnahmeAusruestungTests: XCTestCase {

    private func tempOrdner() throws -> URL {
        let basis = FileManager.default.temporaryDirectory
            .appendingPathComponent("cutr-aufnahme-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: basis, withIntermediateDirectories: true)
        return basis.resolvingSymlinksInPath()
    }

    func testGeraetKennungBleibtGleich() throws {
        let name = "cutr-test-\(UUID().uuidString)"
        let einstellungen = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { einstellungen.removePersistentDomain(forName: name) }
        let erste = AufnahmeAusruestung.geraetId(einstellungen)
        let zweite = AufnahmeAusruestung.geraetId(einstellungen)
        XCTAssertEqual(erste, zweite)
    }

    func testSimulatorNimmtInDieAblageAuf() async throws {
        let ordner = try tempOrdner()
        let abgleich = try AbgleichDienst(speicher: SpeicherImArbeitsspeicher(), netz: TestNetz(server: TestServer()))
        let ausruestung = try AufnahmeAusruestung.simulator(abgleich: abgleich, vorgabe: AufnahmeVorgabe(), ordner: ordner)
        let ablage = ausruestung.dienst.ablage
        let dreh = Kennung()
        await ausruestung.dienst.drehWaehlen(dreh)

        let kamera = ausruestung.dienst.kamera
        try await kamera.starten(dateiname: "D13_L01_D_001.mov")
        let aufnahme = try await kamera.stoppen()

        let name = aufnahme.datei.lastPathComponent
        let film = ablage.filmOrdner.appendingPathComponent(name)
        XCTAssertTrue(FileManager.default.fileExists(atPath: film.path), "Der Film liegt im Film-Ordner der Ablage")
        let stand = try ablage.laden(dreh: dreh, sprache: "de")
        XCTAssertEqual(stand.clips.map { $0.dateiname }, [name], "Die Aufnahme hat ihren Clip-Eintrag")
    }

    func testDrehsMitEreignissenKommenInDieDaten() {
        let beispiel = BeispielDaten.laden(bundle: .main)
        let daten = AppDaten.aus(dokumente: [], nutzer: nil, drehs: beispiel.drehs)
        XCTAssertEqual(daten.drehs.map { $0.dreh.id }, beispiel.drehs.map { $0.dreh.id })
    }
}
