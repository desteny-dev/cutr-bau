import XCTest
@testable import Cutr

/// D12: Das Gerüst dunkelt alles ab, solange mindestens ein Blatt offen ist (`OffeneBlaetter`).
@MainActor
final class OffeneBlaetterTests: XCTestCase {

    func testZweiBlaetterErstZuWennBeideZu() {
        let blaetter = OffeneBlaetter()
        let erstes = UUID()
        let zweites = UUID()
        XCTAssertFalse(blaetter.irgendeins)
        blaetter.setze(erstes, offen: true)
        blaetter.setze(zweites, offen: true)
        XCTAssertTrue(blaetter.irgendeins)
        blaetter.setze(erstes, offen: false)
        XCTAssertTrue(blaetter.irgendeins)
        blaetter.setze(zweites, offen: false)
        XCTAssertFalse(blaetter.irgendeins)
    }

    func testZweimalZuMeldenSchadetNicht() {
        let blaetter = OffeneBlaetter()
        let blatt = UUID()
        blaetter.setze(blatt, offen: false)
        blaetter.setze(blatt, offen: true)
        blaetter.setze(blatt, offen: true)
        blaetter.setze(blatt, offen: false)
        XCTAssertFalse(blaetter.irgendeins)
    }
}
