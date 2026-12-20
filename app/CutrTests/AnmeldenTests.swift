import XCTest
import DrehKern
@testable import Cutr

/// Prüft Anmelden und Konto (Auftrag VA1) mit dem nachgestellten Server aus dem Kern (`TestServer`, `TestNetz`).
/// Nichts geht ins Netz, nichts in den Schlüsselbund; die Daten liegen in einem Ordner unter dem Temp-Verzeichnis.

/// Ein Netz, das den Code immer als abgelaufen meldet (so antwortet der Server nach Ablauf der Zeit); alles andere geht an `TestNetz`.
private struct AbgelaufenesNetz: Netz {
    let innen: TestNetz

    func codeAnfordern(email: String) async throws { try await innen.codeAnfordern(email: email) }
    func anmelden(email: String, code: String) async throws {
        throw NetzFehler.abgelehnt(status: 400, text: "OTP expired")
    }
    func abmelden() async throws { try await innen.abmelden() }
    func istAngemeldet() async -> Bool { await innen.istAngemeldet() }
    func dokumentSchreiben(_ adresse: DokumentAdresse, basis: Int, dokument: Dokument) async throws -> Schreibantwort {
        try await innen.dokumentSchreiben(adresse, basis: basis, dokument: dokument)
    }
    func standHolen(seit: Int) async throws -> ServerStand { try await innen.standHolen(seit: seit) }
    func ereignisseSenden(dreh: Kennung, _ ereignisse: [Ereignis]) async throws -> EreignisAntwort {
        try await innen.ereignisseSenden(dreh: dreh, ereignisse)
    }
    func auftragAnlegen(_ auftrag: ClaudeAuftrag) async throws -> AuftragStand { try await innen.auftragAnlegen(auftrag) }
    func auftraegeHolen(nurOffene: Bool) async throws -> [AuftragStand] { try await innen.auftraegeHolen(nurOffene: nurOffene) }
    func auftragAendern(_ id: Kennung, basis: Int, _ aenderung: AuftragAenderung) async throws -> AuftragAntwort {
        try await innen.auftragAendern(id, basis: basis, aenderung)
    }
}

/// Das „Gerät“ der Tests: Einstellungen (Adresse, E-Mail), Schlüsselbund und Datei-Ordner bleiben bei einem Neustart erhalten.
@MainActor
private final class Welt {
    let server = TestServer()
    let token = TokenImSpeicher()
    let ordner: URL
    let netz: TestNetz
    private let abgelaufen: Bool
    var adresse: URL?
    var email: String?
    var netzDa = true

    static let mail = "nathan@beispiel.test"

    init(abgelaufen: Bool = false) {
        ordner = FileManager.default.temporaryDirectory.appendingPathComponent("cutr-anmelden-" + UUID().uuidString)
        netz = TestNetz(server: server, sitzung: token)
        self.abgelaufen = abgelaufen
    }

    /// Auf dem Server liegen ein Kanal und ein Video (erfundene Namen).
    func datenEinspielen() async {
        let kanal = Kanal(name: "Nathan", spracheVideos: "en")
        let video = Video(kanalId: kanal.id, titel: "Erfundenes Testvideo", angelegtAm: Zeitpunkt(Date()))
        await server.einspielen([.kanal(kanal), .video(video)])
    }

    func umgebung() -> AnmeldeUmgebung {
        AnmeldeUmgebung(
            adresse: { self.adresse },
            adresseMerken: { self.adresse = $0 },
            email: { self.email },
            emailMerken: { self.email = $0 },
            dienstBauen: { _ in
                let netz: any Netz
                if self.abgelaufen {
                    netz = AbgelaufenesNetz(innen: self.netz)
                } else {
                    netz = self.netz
                }
                return try AbgleichDienst(speicher: try DateiSpeicher(ordner: self.ordner), netz: netz)
            },
            hatNetz: { self.netzDa }
        )
    }

    /// Eine neue App mit dem Anmelde-Zustand dieses Geräts (wie nach einem Neustart).
    func app() -> AppZustand {
        AppZustand.geraet(umgebung: umgebung())
    }

    func aufraeumen() {
        try? FileManager.default.removeItem(at: ordner)
    }
}

@MainActor
final class AnmeldenTests: XCTestCase {

    private func welt(abgelaufen: Bool = false) -> Welt {
        let welt = Welt(abgelaufen: abgelaufen)
        addTeardownBlock { await welt.aufraeumen() }
        return welt
    }

    /// Wartet höchstens 5 s, bis die Bedingung gilt (der erste Abgleich läuft im Hintergrund).
    private func warte(_ bedingung: @MainActor () -> Bool) async -> Bool {
        for _ in 0..<100 {
            if bedingung() { return true }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return bedingung()
    }

    /// Server und E-Mail eingeben, Code senden; der Zustand steht danach im Schritt Code. Gibt den richtigen Code zurück.
    private func bisZumCode(_ anmeldung: AnmeldeZustand, _ welt: Welt) async -> String {
        await anmeldung.starten()
        anmeldung.serverEingeben("cutr.test")
        anmeldung.serverWeiter()
        anmeldung.emailEingeben(Welt.mail)
        await anmeldung.codeSenden()
        return await welt.server.code(an: Welt.mail) ?? ""
    }

    // MARK: Die Fälle aus dem Auftrag

    func testRichtigerCodeMeldetAnUndZeigtDieDaten() async {
        let welt = welt()
        await welt.datenEinspielen()
        let app = welt.app()
        let anmeldung = app.anmeldung!
        let code = await bisZumCode(anmeldung, welt)
        XCTAssertEqual(anmeldung.schritt, .code)
        XCTAssertFalse(code.isEmpty)

        anmeldung.codeEingeben(code)
        await anmeldung.anmelden()
        XCTAssertEqual(anmeldung.phase, .app)
        XCTAssertNil(anmeldung.fehler)
        XCTAssertEqual(anmeldung.kontoEmail, Welt.mail)
        XCTAssertEqual(welt.email, Welt.mail, "Die E-Mail wird für die Konto-Seite gemerkt")
        XCTAssertEqual(welt.adresse?.absoluteString, "https://cutr.test", "Die App ergänzt https://")
        let da = await warte { !app.daten.videos.isEmpty }
        XCTAssertTrue(da, "Der erste Abgleich bringt die Daten ohne weiteres Zutun")
        XCTAssertEqual(app.daten.videos.map(\.titel), ["Erfundenes Testvideo"])
    }

    func testFalscherCodeGibtEinenSatzUndDieEingabeBleibt() async {
        let welt = welt()
        let anmeldung = welt.app().anmeldung!
        let richtig = await bisZumCode(anmeldung, welt)
        let falsch = richtig == "000000" ? "111111" : "000000"

        anmeldung.codeEingeben(falsch)
        await anmeldung.anmelden()
        XCTAssertEqual(anmeldung.fehler?.satz, AnmeldeSaetze.falscherCode)
        XCTAssertEqual(anmeldung.code, falsch, "Die Eingabe bleibt")
        XCTAssertEqual(anmeldung.schritt, .code)
        XCTAssertEqual(anmeldung.phase, .anmelden)
        XCTAssertNil(welt.token.lesen(), "Ohne gültigen Code keine Sitzung")

        // Tippt man weiter, verschwindet der Satz; mit dem richtigen Code klappt es.
        anmeldung.codeEingeben(richtig)
        XCTAssertNil(anmeldung.fehler)
        await anmeldung.anmelden()
        XCTAssertEqual(anmeldung.phase, .app)
    }

    func testAbgelaufenerCodeGibtEinenSatz() async {
        let welt = welt(abgelaufen: true)
        let anmeldung = welt.app().anmeldung!
        _ = await bisZumCode(anmeldung, welt)
        anmeldung.codeEingeben("123456")
        await anmeldung.anmelden()
        XCTAssertEqual(anmeldung.fehler?.satz, AnmeldeSaetze.abgelaufen)
        XCTAssertEqual(anmeldung.code, "123456")
        XCTAssertEqual(anmeldung.phase, .anmelden)
    }

    func testKeinNetzGibtEinenSatzUndDieEingabeBleibt() async {
        let welt = welt()
        let anmeldung = welt.app().anmeldung!
        await anmeldung.starten()
        anmeldung.serverEingeben("cutr.test")
        anmeldung.serverWeiter()
        anmeldung.emailEingeben(Welt.mail)
        await welt.netz.netzAus()
        welt.netzDa = false

        await anmeldung.codeSenden()
        XCTAssertEqual(anmeldung.fehler?.satz, AnmeldeSaetze.keinNetz)
        XCTAssertEqual(anmeldung.fehler?.serverAendern, false)
        XCTAssertEqual(anmeldung.email, Welt.mail, "Die Eingabe bleibt")
        XCTAssertEqual(anmeldung.schritt, .email)

        // Mit Netz, aber ohne Antwort des Servers: der Satz fragt nach der Adresse und bietet „Server ändern“.
        welt.netzDa = true
        await anmeldung.codeSenden()
        XCTAssertEqual(anmeldung.fehler, AnmeldeFehler(AnmeldeSaetze.serverStumm, serverAendern: true))
        XCTAssertEqual(AnmeldeSaetze.serverStumm, "Der Server antwortet nicht. Stimmt die Adresse?")

        // Netz zurück: es klappt.
        await welt.netz.netzAn()
        await anmeldung.codeSenden()
        XCTAssertEqual(anmeldung.schritt, .code)
        XCTAssertNil(anmeldung.fehler)
    }

    func testNeustartMitDemselbenSpeicherOhneNetzZeigtDieselbenDaten() async {
        let welt = welt()
        await welt.datenEinspielen()
        let erste = welt.app()
        let code = await bisZumCode(erste.anmeldung!, welt)
        erste.anmeldung!.codeEingeben(code)
        await erste.anmeldung!.anmelden()
        let da = await warte { !erste.daten.videos.isEmpty }
        XCTAssertTrue(da)
        erste.anmeldung!.hintergrund()
        let vorher = erste.daten.videos.map(\.titel)

        // Neustart im Flugmodus: gespeicherte Daten sofort, keine Anmeldung.
        await welt.netz.netzAus()
        welt.netzDa = false
        let zweite = welt.app()
        await zweite.anmeldung!.starten()
        XCTAssertEqual(zweite.anmeldung!.phase, .app)
        XCTAssertEqual(zweite.daten.videos.map(\.titel), vorher)
        XCTAssertEqual(zweite.anmeldung!.kontoEmail, Welt.mail)
        XCTAssertEqual(zweite.anmeldung!.serverAnzeige, "cutr.test")
        zweite.anmeldung!.hintergrund()
    }

    func testAbmeldenFuehrtZumSchrittEmailUndDieAdresseBleibt() async {
        let welt = welt()
        await welt.datenEinspielen()
        let app = welt.app()
        let anmeldung = app.anmeldung!
        let code = await bisZumCode(anmeldung, welt)
        anmeldung.codeEingeben(code)
        await anmeldung.anmelden()
        let da = await warte { !app.daten.videos.isEmpty }
        XCTAssertTrue(da)

        await anmeldung.abmeldenVorbereiten()
        XCTAssertTrue(anmeldung.abmeldenNachfrage, "Erst die Nachfrage")
        await anmeldung.abmelden()
        XCTAssertFalse(anmeldung.abmeldenNachfrage)
        XCTAssertEqual(anmeldung.phase, .anmelden)
        XCTAssertEqual(anmeldung.schritt, .email)
        XCTAssertEqual(welt.adresse?.absoluteString, "https://cutr.test", "Die Server-Adresse bleibt")
        XCTAssertEqual(anmeldung.serverAnzeige, "cutr.test")
        XCTAssertTrue(app.daten.videos.isEmpty, "Die Seiten zeigen keine Daten mehr")
        XCTAssertNil(welt.token.lesen(), "Die Sitzung ist vergessen")

        // Ein Neustart danach beginnt bei der E-Mail, nicht beim Server.
        let neu = welt.app().anmeldung!
        await neu.starten()
        XCTAssertEqual(neu.phase, .anmelden)
        XCTAssertEqual(neu.schritt, .email)
    }

    func testBeispielHatNieEineAnmeldung() {
        let app = AppZustand.beispiel()
        XCTAssertNil(app.anmeldung, "-beispiel zeigt die Beispiel-Daten und fragt nie nach einer Anmeldung")
    }

    // MARK: Ergänzend

    /// Auftrag E01: Ohne eigene Einstellung gilt die fest vorgegebene Adresse; die Anmeldung beginnt bei der E-Mail.
    func testOhneAdresseBeginntDieAnmeldungMitDerVorgabe() async {
        let welt = welt()
        let anmeldung = welt.app().anmeldung!
        await anmeldung.starten()
        XCTAssertEqual(anmeldung.phase, .anmelden)
        XCTAssertEqual(anmeldung.schritt, .email)
        XCTAssertEqual(anmeldung.serverAdresse, ServerAdresse.vorgabe)
        XCTAssertNil(welt.adresse, "Die Vorgabe wird nicht als eigene Einstellung gemerkt")
    }

    /// „Vorgabe verwenden“ im Schritt Server setzt die fest vorgegebene Adresse wieder ein.
    func testVorgabeEinsetzen() async {
        let anmeldung = welt().app().anmeldung!
        await anmeldung.starten()
        anmeldung.zurueck(zu: .server)
        anmeldung.serverEingeben("anderer.test")
        anmeldung.serverVorgabeEinsetzen()
        XCTAssertTrue(ServerVorgabe.istVorgabe(anmeldung.serverText))
    }

    func testUngueltigeServerAdresseGibtEinenSatz() async {
        let welt = welt()
        let anmeldung = welt.app().anmeldung!
        await anmeldung.starten()
        anmeldung.zurueck(zu: .server)
        anmeldung.serverEingeben("das ist keine Adresse")
        anmeldung.serverWeiter()
        XCTAssertEqual(anmeldung.fehler?.satz, AnmeldeSaetze.serverUngueltig)
        XCTAssertEqual(anmeldung.schritt, .server)
        XCTAssertNil(welt.adresse)
    }

    func testCodeNimmtNurSechsZiffern() async {
        let anmeldung = welt().app().anmeldung!
        anmeldung.codeEingeben("12a 34-5678")
        XCTAssertEqual(anmeldung.code, "123456")
    }

    func testServerAdresseText() {
        XCTAssertEqual(ServerAdresseText.normalisieren("cutr.desteny.at")?.absoluteString, "https://cutr.desteny.at")
        XCTAssertEqual(ServerAdresseText.normalisieren("  https://cutr.desteny.at/ ")?.absoluteString, "https://cutr.desteny.at")
        XCTAssertNil(ServerAdresseText.normalisieren(""))
        XCTAssertNil(ServerAdresseText.normalisieren("a b"))
        XCTAssertEqual(ServerAdresseText.anzeige(URL(string: "https://cutr.desteny.at")!), "cutr.desteny.at")
    }

    func testZuletztAbgeglichenText() {
        let jetzt = Date(timeIntervalSince1970: 1_800_000_000)
        func text(_ vor: TimeInterval?, ohneNetz: Bool = false) -> String {
            AnmeldeSaetze.zuletzt(letzter: vor.map { jetzt.addingTimeInterval(-$0) }, ohneNetz: ohneNetz, jetzt: jetzt)
        }
        XCTAssertEqual(text(120), "vor 2 min")
        XCTAssertEqual(text(10), "gerade eben")
        XCTAssertEqual(text(3 * 3600), "vor 3 Std.")
        XCTAssertEqual(text(86400), "vor 1 Tag")
        XCTAssertEqual(text(3 * 86400), "vor 3 Tagen")
        XCTAssertEqual(text(nil), "noch nicht")
        XCTAssertEqual(text(120, ohneNetz: true), "kein Netz")
    }

    func testAbmeldenSatzNenntWartendeAenderungen() {
        XCTAssertFalse(AnmeldeSaetze.abmeldenSatz(wartend: 0).contains("Änderung"))
        XCTAssertTrue(AnmeldeSaetze.abmeldenSatz(wartend: 1).hasPrefix("1 Änderung ist"))
        XCTAssertTrue(AnmeldeSaetze.abmeldenSatz(wartend: 4).hasPrefix("4 Änderungen sind"))
    }

    func testFehlerSaetzeAusDemKern() {
        let nichtZugelassen = AnmeldeSaetze.fehler(
            NetzFehler.keinNetz("Server antwortet 403: Die E-Mail ist nicht bestätigt."), schritt: .email, hatNetz: true)
        XCTAssertEqual(nichtZugelassen.satz, AnmeldeSaetze.nichtZugelassen)

        let zuViele = AnmeldeSaetze.fehler(
            NetzFehler.keinNetz("Server antwortet 429: Zu viele Versuche. Warte kurz."), schritt: .email, hatNetz: true)
        XCTAssertEqual(zuViele.satz, "Zu viele Versuche. Warte kurz.", "Deutsche Sätze des Servers werden durchgereicht")

        let falsch = AnmeldeSaetze.fehler(NetzFehler.abgelehnt(status: 400, text: "Invalid OTP"), schritt: .code, hatNetz: true)
        XCTAssertEqual(falsch.satz, AnmeldeSaetze.falscherCode)

        let abgelaufen = AnmeldeSaetze.fehler(NetzFehler.abgelehnt(status: 400, text: "OTP expired"), schritt: .code, hatNetz: true)
        XCTAssertEqual(abgelaufen.satz, AnmeldeSaetze.abgelaufen)

        let ohneNetz = AnmeldeSaetze.fehler(NetzFehler.keinNetz("Flugmodus"), schritt: .email, hatNetz: false)
        XCTAssertEqual(ohneNetz, AnmeldeFehler(AnmeldeSaetze.keinNetz))

        let stumm = AnmeldeSaetze.fehler(NetzFehler.keinNetz("Timeout"), schritt: .email, hatNetz: true)
        XCTAssertEqual(stumm, AnmeldeFehler(AnmeldeSaetze.serverStumm, serverAendern: true))
    }
}
