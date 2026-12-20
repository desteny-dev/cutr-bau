import XCTest
import DrehKern
@testable import Cutr

/// Auftrag E01 (App-Seite): der Stand von „Plan erstellen“ folgt aus den Daten, „Planen lassen“ legt den Auftrag an, „Claude
/// verbinden“ zeigt die Liste. Die Regeln selbst stehen im Kern (`E01Tests` dort); hier wird nur geprüft, dass die App sie verdrahtet.
@MainActor
final class E01AppTests: XCTestCase {
    func testPlanenLassenLegtDenAuftragAnUndDerStandIstClaudePlant() async {
        let app = AppZustand(daten: .leer)
        let video = Kennung()
        XCTAssertEqual(app.planErstellenStand(videoId: video), .keineKI, "Im Beispiel-Modus ist keine KI verbunden")
        await app.planenLassen(videoId: video, modus: .frei)
        XCTAssertEqual(app.daten.auftraege.count, 1)
        XCTAssertEqual(app.planErstellenStand(videoId: video), .plant(.claude))
    }

    func testDieSprechArtBleibtBeiDerVorgabe() {
        let app = AppZustand(daten: .leer)
        XCTAssertEqual(app.planModus(videoId: Kennung()), .ablesen)
    }

    func testClaudeVerbindenSeiteHatDieFesteAdresse() {
        let seite = ClaudeVerbinden.bauen(server: ServerVorgabe.adresse, verbindungen: [], jetzt: Zeitpunkt(millisekunden: 1_796_900_400_000))
        XCTAssertEqual(seite.mcpAdresse, ServerVorgabe.adresse + "/mcp")
        XCTAssertEqual(seite.liste, .leer)
    }
}
