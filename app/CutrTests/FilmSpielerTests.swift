import AVFoundation
import XCTest
import DrehKern
@testable import Cutr

/// Auftrag UE: Der Spieler spielt einen echten kleinen Film mit einer Blende: Stücke aus dem Testvideo der App, dieselbe Komposition
/// mit zwei Bildspuren wie im Schnitt. Geprüft wird, was der Nutzer sieht: Die Zeit läuft, am Ende steht der Film, und „läuft“ stimmt.
///
/// Der Mac im Bau-Dienst ist langsam. Darum gibt es großzügige Fristen, und keine Prüfung verlangt eine bestimmte Geschwindigkeit.
@MainActor
final class FilmSpielerTests: XCTestCase {
    /// Hier treffen das erste und das zweite Stück zusammen.
    private let nahtMs = 3_000
    private let filmMs = 6_000
    private let vorschau = SpielSpanne(vonMs: 1_550, bisMs: 4_450, danachMs: 3_000)

    /// Zwei Stücke aus dem Testvideo, von verschiedenen Stellen.
    private func quelle(mitBlende: Bool) throws -> FilmQuelle {
        let datei = try XCTUnwrap(SimulatorKamera.testvideo(), "testvideo.mp4 fehlt in der App")
        let name = datei.lastPathComponent
        let erstes = FilmStueck(teilId: Kennung(), abschnittId: Kennung(), kamera: .a, filmVonMs: 0, filmBisMs: nahtMs,
                                bild: DateiStelle(dateiname: name, vonMs: 2_000, bisMs: 5_000), ton: nil)
        let zweites = FilmStueck(teilId: Kennung(), abschnittId: Kennung(), kamera: .a, filmVonMs: nahtMs, filmBisMs: filmMs,
                                 bild: DateiStelle(dateiname: name, vonMs: 15_000, bisMs: 18_000), ton: nil)
        let blenden = mitBlende ? [FilmUebergang(beiMs: nahtMs, art: .blende)] : []
        return FilmQuelle(film: Film(dauerMs: filmMs, stuecke: [erstes, zweites], uebergaenge: blenden),
                          ordner: datei.deletingLastPathComponent())
    }

    /// Fragt immer wieder, bis es stimmt oder die Frist um ist.
    private func warte(_ sekunden: Double = 40, bis stimmt: () -> Bool) async -> Bool {
        let ende = Date().addingTimeInterval(sekunden)
        while Date() < ende {
            if stimmt() { return true }
            try? await Task.sleep(for: .milliseconds(25))
        }
        return stimmt()
    }

    private func spielerMs(_ spieler: FilmSpieler) -> Double {
        (spieler.player?.currentTime().seconds ?? -1) * 1000
    }

    /// Wartet, bis der Film steht, und gibt die Stellen zurück, an denen er unterwegs war.
    private func bisSteht(_ spieler: FilmSpieler) async -> [Int] {
        var stellen: [Int] = []
        let steht = await warte {
            if spieler.laeuft { stellen.append(spieler.positionMs) }
            return !spieler.laeuft
        }
        XCTAssertTrue(steht, "Der Film sagt nach 40 s noch „läuft“, Stelle \(spieler.positionMs) ms")
        return stellen
    }

    /// Genau die Folge aus dem Schnitt: Der Film steht an der Stelle, die Blende kommt dazu, der Film wird getauscht, und sofort läuft
    /// die Vorschau. So blieb sie im Rundgang (Build 22) am ersten Bild stehen.
    func testVorschauGleichNachDemTausch() async throws {
        let spieler = FilmSpieler()
        await spieler.laden(try quelle(mitBlende: false))
        XCTAssertTrue(spieler.hatBild)
        spieler.springen(zuMs: nahtMs)
        await spieler.tauschen(try quelle(mitBlende: true))
        spieler.abspielen(vorschau)
        XCTAssertTrue(spieler.laeuft)
        let stellen = await bisSteht(spieler)
        let kleinste = try XCTUnwrap(stellen.min())
        let groesste = try XCTUnwrap(stellen.max())
        XCTAssertLessThan(kleinste, nahtMs, "Die Vorschau begann nicht vor der Blende")
        XCTAssertGreaterThan(groesste, nahtMs, "Die Vorschau kam nicht über die Blende")
        XCTAssertEqual(spieler.positionMs, vorschau.danachMs)
        XCTAssertEqual(spieler.player?.rate, 0)
        let amZiel = await warte(10) { abs(self.spielerMs(spieler) - Double(self.vorschau.danachMs)) < 50 }
        XCTAssertTrue(amZiel, "Das Bild steht bei \(spielerMs(spieler)) ms statt an der Stelle")
    }

    /// Zweimal hintereinander gewählt (Blende, dann eine andere Dauer): Die zweite Vorschau gilt, danach steht der Film.
    func testZweiVorschauenHintereinander() async throws {
        let spieler = FilmSpieler()
        await spieler.laden(try quelle(mitBlende: false))
        await spieler.tauschen(try quelle(mitBlende: true))
        spieler.abspielen(vorschau)
        await spieler.tauschen(try quelle(mitBlende: true))
        spieler.abspielen(vorschau)
        let stellen = await bisSteht(spieler)
        XCTAssertGreaterThan(try XCTUnwrap(stellen.max()), nahtMs)
        XCTAssertEqual(spieler.positionMs, vorschau.danachMs)
        XCTAssertEqual(spieler.player?.rate, 0)
    }

    /// Normales Abspielen läuft über die Blende bis zum Ende und hält dort an.
    func testAbspielenUeberDieBlende() async throws {
        let spieler = FilmSpieler()
        await spieler.laden(try quelle(mitBlende: true))
        spieler.abspielen()
        let stellen = await bisSteht(spieler)
        XCTAssertLessThan(try XCTUnwrap(stellen.min()), nahtMs)
        XCTAssertGreaterThan(spieler.positionMs, filmMs - 300, "Der Film hielt vor seinem Ende an")
        XCTAssertEqual(spieler.player?.rate, 0)
    }

    /// Antwortet die Ton-Sitzung nie, läuft der Film nach der Frist trotzdem.
    func testTonSitzungAntwortetNie() async throws {
        let nie = Einmalig<Bool>()
        let spieler = FilmSpieler(tonVorbereiten: { _ = await nie.warten() })
        await spieler.laden(try quelle(mitBlende: true))
        spieler.abspielen(vorschau)
        let stellen = await bisSteht(spieler)
        XCTAssertGreaterThan(try XCTUnwrap(stellen.max()), nahtMs)
        XCTAssertEqual(spieler.positionMs, vorschau.danachMs)
        nie.setzen(true)
    }

    /// Kommt der Spieler nicht voran (hier: eine Datei, die es nicht gibt), bleibt nicht „läuft“ stehen, und das Protokoll nennt den Grund.
    func testHaengtUndSagtEs() async throws {
        let spieler = FilmSpieler()
        await spieler.laden(try quelle(mitBlende: true))
        let fehlt = FileManager.default.temporaryDirectory.appendingPathComponent("fehlt-" + UUID().uuidString + ".mp4")
        spieler.player?.replaceCurrentItem(with: AVPlayerItem(url: fehlt))
        let vorher = haengtZeilen()
        spieler.abspielen(vorschau)
        _ = await bisSteht(spieler)
        XCTAssertEqual(spieler.positionMs, vorschau.danachMs)
        let geschrieben = await warte(5) { self.haengtZeilen() > vorher }
        XCTAssertTrue(geschrieben, "Im Protokoll steht nicht, warum der Film hängt")
    }

    private func haengtZeilen() -> Int {
        let text = (try? String(contentsOf: Protokoll.geteilt.datei, encoding: .utf8)) ?? ""
        return text.components(separatedBy: "Abspielen hängt").count - 1
    }

    /// „Film sichern“ hält den Film des Schnitts an, bevor es baut. Danach wird gleich abgebrochen: Der Test fragt nie nach Fotos.
    func testSichernHaeltDenFilmAn() async throws {
        let film = try quelle(mitBlende: true)
        let spieler = FilmSpieler()
        let sicherer = FilmSicherer()
        let arbeit = SchnittArbeit(bearbeitung: nil, spieler: spieler, filmOrdner: nil, speichern: { _, _ in },
                                   uhr: { Zeitpunkt(millisekunden: 0) }, sicherer: sicherer)
        sicherer.setzen(film)
        await spieler.laden(film)
        spieler.abspielen()
        let laeuft = await warte { spieler.positionMs > 200 }
        XCTAssertTrue(laeuft)
        arbeit.sicherer.sichern()
        XCTAssertFalse(spieler.laeuft)
        XCTAssertEqual(spieler.player?.rate, 0)
        arbeit.sicherer.abbrechen()
        let bereit = await warte(10) { sicherer.stand == .bereit }
        XCTAssertTrue(bereit)
        let stelle = spieler.positionMs
        try? await Task.sleep(for: .milliseconds(600))
        XCTAssertFalse(spieler.laeuft)
        XCTAssertLessThan(abs(spieler.positionMs - stelle), 200)
    }
}
