import XCTest
import DrehKern
@testable import Cutr

/// Prüft Kanal, Format und Video anlegen (Auftrag VA2): jede Anlage ist ein Schritt des Kerns über den Abgleich, geht auch ohne
/// Netz und übersteht den Neustart; die Daten kommen aus den Dokumenten; abgelehnte Schritte gibt es als Satz; ein Kanalwechsel setzt
/// die Filter zurück; die Kennungen der Knöpfe stehen nur in `Bedienkennung`.
/// Nichts geht ins Netz, nichts in den Schlüsselbund; die Daten liegen in einem Ordner unter dem Temp-Verzeichnis.

/// Das „Gerät“ der Tests: Einstellungen, Schlüsselbund und Datei-Ordner bleiben bei einem Neustart erhalten.
@MainActor
private final class Geraet {
    static let mail = "nathan@beispiel.test"

    let server = TestServer()
    let token = TokenImSpeicher()
    let ordner: URL
    let netz: TestNetz
    var adresse: URL?
    var email: String?
    var netzDa = true

    init() {
        ordner = FileManager.default.temporaryDirectory.appendingPathComponent("cutr-anlegen-" + UUID().uuidString)
        netz = TestNetz(server: server, sitzung: token)
    }

    func umgebung() -> AnmeldeUmgebung {
        AnmeldeUmgebung(
            adresse: { self.adresse },
            adresseMerken: { self.adresse = $0 },
            email: { self.email },
            emailMerken: { self.email = $0 },
            dienstBauen: { _ in
                try AbgleichDienst(speicher: try DateiSpeicher(ordner: self.ordner), netz: self.netz)
            },
            hatNetz: { self.netzDa }
        )
    }

    /// Eine neue App mit dem Zustand dieses Geräts (wie nach einem Neustart).
    func app() -> AppZustand {
        AppZustand.geraet(umgebung: umgebung())
    }

    func aufraeumen() {
        try? FileManager.default.removeItem(at: ordner)
    }
}

@MainActor
final class AnlegenTests: XCTestCase {

    private func geraet() -> Geraet {
        let geraet = Geraet()
        addTeardownBlock { await geraet.aufraeumen() }
        return geraet
    }

    /// Meldet die App an (Server, E-Mail, Code) und wartet, bis sie in der App-Phase steht.
    private func angemeldet(_ geraet: Geraet) async -> AppZustand {
        let app = geraet.app()
        let anmeldung = app.anmeldung!
        await anmeldung.starten()
        anmeldung.serverEingeben("cutr.test")
        anmeldung.serverWeiter()
        anmeldung.emailEingeben(Geraet.mail)
        await anmeldung.codeSenden()
        let code = await geraet.server.code(an: Geraet.mail) ?? ""
        anmeldung.codeEingeben(code)
        await anmeldung.anmelden()
        return app
    }

    // MARK: Anlegen und Neustart

    func testLeerKanalFormatVideoAnlegenUndNachNeustartIstAllesDa() async {
        let geraet = geraet()
        let app = await angemeldet(geraet)
        XCTAssertEqual(app.anmeldung?.phase, .app)
        XCTAssertTrue(app.kanaele.isEmpty, "Das Konto ist leer")

        // Ohne Netz: Alles wartet in der Schlange und steht trotzdem sofort da.
        await geraet.netz.netzAus()
        geraet.netzDa = false

        let plattformen: Set<Plattform> = [.youtube, .instagram]
        let kanalErgebnis = await app.legeKanalAn(name: "  Nathan ", plattformen: plattformen)
        guard case .angelegt(let kanalId) = kanalErgebnis else {
            XCTFail("Der Kanal wird angelegt: \(kanalErgebnis)")
            return
        }
        XCTAssertEqual(app.gewaehlteKanalId, kanalId, "Der neue Kanal ist gewählt")
        XCTAssertEqual(app.kanalName, "Nathan", "Der Name steht ohne Leerzeichen am Rand")
        let erwartet = Plattform.allCases.filter { plattformen.contains($0) }
        XCTAssertEqual(app.gewaehlterKanal?.verbindungen.map(\.plattform), erwartet)

        let formatErgebnis = await app.legeFormatAn(name: "Wochenrückblick", kuerzel: "W")
        guard case .angelegt(let formatId) = formatErgebnis else {
            XCTFail("Das Format wird angelegt: \(formatErgebnis)")
            return
        }
        XCTAssertEqual(app.formate.map(\.id), [formatId])

        let videoErgebnis = await app.legeVideoAn(titel: "Erste Folge", formatId: formatId)
        guard case .angelegt(let videoId) = videoErgebnis else {
            XCTFail("Das Video wird angelegt: \(videoErgebnis)")
            return
        }
        XCTAssertEqual(app.angelegtesVideo, videoId, "Das Gerüst öffnet die Seite dieses Videos")
        XCTAssertEqual(app.videos.map(\.id), [videoId])
        XCTAssertEqual(app.videos.first?.formatId, formatId)
        XCTAssertEqual(app.videos.first?.titel, "Erste Folge")
        app.anmeldung?.hintergrund()

        // Neustart mit demselben Speicher, weiter ohne Netz: Alles ist da.
        let zweite = geraet.app()
        await zweite.anmeldung!.starten()
        XCTAssertEqual(zweite.anmeldung?.phase, .app)
        XCTAssertEqual(zweite.kanaele.map(\.id), [kanalId])
        XCTAssertEqual(zweite.kanalName, "Nathan")
        XCTAssertEqual(zweite.formate.map(\.id), [formatId])
        XCTAssertEqual(zweite.videos.map(\.id), [videoId])
        XCTAssertEqual(zweite.videos.first?.titel, "Erste Folge")
        zweite.anmeldung?.hintergrund()
    }

    // MARK: Daten und Stand

    func testDieDatenKommenAusDenDokumentenUndDerStandAusDemBestand() {
        let kanal = Kanal(name: "Nathan", spracheVideos: AnlegeStandard.sprache)
        let format = Format(
            kanalId: kanal.id, name: "Wochenrückblick", farbe: .violett, kuerzel: "W",
            taktZiel: AnlegeStandard.takt, vorlage: AnlegeStandard.vorlage)
        var video = NeuesVideo.anlegen(
            format: format, kanalId: kanal.id, videos: [], jetzt: BeispielDaten.jetzt)
        video.titel = "Erste Folge"
        let daten = AppDaten.aus(
            dokumente: [.kanal(kanal), .format(format), .video(video)], nutzer: nil)
        XCTAssertEqual(daten.kanaele.map(\.id), [kanal.id])
        XCTAssertEqual(daten.formate.map(\.id), [format.id])
        XCTAssertEqual(daten.videos.map(\.id), [video.id])

        let zustand = AppZustand(daten: daten, festesJetzt: BeispielDaten.jetzt)
        let bestand = Bestand(videos: daten.videos, plaene: daten.plaene, drehs: daten.drehs)
        let ausBestand = bestand[video.id]?.stand
        XCTAssertNotNil(ausBestand, "Der Kern führt jedes Video im Bestand")
        XCTAssertEqual(zustand.stand(von: video).sichtbar, ausBestand?.sichtbar, "Der Stand ist der des Kerns, nicht von Hand gesetzt")
        XCTAssertEqual(zustand.bestand[video.id]?.stand.sichtbar, ausBestand?.sichtbar)
    }

    func testEinNeuesVideoErscheintMitDemStandDesBestands() async {
        let zustand = AppZustand(daten: .leer, festesJetzt: BeispielDaten.jetzt)
        _ = await zustand.legeKanalAn(name: "Nathan", plattformen: [.youtube])
        let ergebnis = await zustand.legeVideoAn(titel: "Einzelstück", formatId: nil)
        guard case .angelegt(let id) = ergebnis, let video = zustand.videos.first(where: { $0.id == id }) else {
            XCTFail("Das Video wird angelegt: \(ergebnis)")
            return
        }
        XCTAssertNil(video.formatId, "Ohne Format ist es ein Einzel-Video")
        XCTAssertEqual(zustand.bestand[id]?.stand.sichtbar, zustand.stand(von: video).sichtbar)
    }

    // MARK: Ungültig und abgelehnt

    func testUngueltigeEingabeGibtSaetzeDesKernsUndSpeichertNichts() async {
        let zustand = AppZustand(daten: .leer, festesJetzt: BeispielDaten.jetzt)
        let ohneName = await zustand.legeKanalAn(name: "   ", plattformen: [])
        guard case .saetze(let saetze) = ohneName else {
            XCTFail("Ein Kanal ohne Namen gilt nicht: \(ohneName)")
            return
        }
        XCTAssertFalse(saetze.isEmpty, "Der Kern sagt, was fehlt")
        XCTAssertTrue(zustand.kanaele.isEmpty, "Nichts wurde gespeichert")
        XCTAssertNil(zustand.anlegeBlatt)

        // Mit einem Kanal: ein Format ohne Namen und Kürzel gilt auch nicht.
        _ = await zustand.legeKanalAn(name: "Nathan", plattformen: [.youtube])
        let formatOhne = await zustand.legeFormatAn(name: "", kuerzel: "")
        guard case .saetze(let formatSaetze) = formatOhne else {
            XCTFail("Ein Format ohne Namen gilt nicht: \(formatOhne)")
            return
        }
        XCTAssertFalse(formatSaetze.isEmpty)
        XCTAssertTrue(zustand.formate.isEmpty)
    }

    func testOhneKanalOeffnetAnlegenImmerDasBlattKanal() {
        let zustand = AppZustand(daten: .leer, festesJetzt: BeispielDaten.jetzt)
        zustand.zeigeAnlegen(.video(formatId: nil))
        XCTAssertEqual(zustand.anlegeBlatt, .kanal, "Ohne Kanal gibt es nur das Blatt „Kanal hinzufügen“")
        let beispiel = AppZustand.beispiel()
        beispiel.zeigeAnlegen(.format)
        XCTAssertEqual(beispiel.anlegeBlatt, .format)
    }

    func testAbgelehnteSchritteKommenAlsSatzUndNurWennManIhnZeigenDarf() {
        let schritt = Schritt(.kanalAnlegen(Kanal(name: "Nathan", spracheVideos: "de")))
        let satz = "Dieses Kürzel gibt es schon."
        let abgelehnt = [
            NichtUebernommen(schritt: schritt, grund: .abgelehnt(status: 400, text: satz), am: BeispielDaten.jetzt),
            NichtUebernommen(schritt: schritt, grund: .abgelehnt(status: 400, text: "{\"fehler\":1}"), am: BeispielDaten.jetzt),
            NichtUebernommen(schritt: schritt, grund: .serverFehler(status: 500, text: "Es ist etwas schiefgegangen."), am: BeispielDaten.jetzt),
        ]
        let daten = AppDaten.aus(dokumente: [], nutzer: nil, abgelehnt: abgelehnt)
        XCTAssertEqual(daten.abgelehnt, [satz], "Nur ein abgelehnter Schritt mit einem Satz wird gezeigt, kein Programm-Text")
    }

    func testGelesenLeertDieListeDerAbgelehnten() async {
        let schritt = Schritt(.kanalAnlegen(Kanal(name: "Nathan", spracheVideos: "de")))
        let abgelehnt = [NichtUebernommen(schritt: schritt, grund: .abgelehnt(status: 400, text: "Das gibt es schon."), am: BeispielDaten.jetzt)]
        let zustand = AppZustand(
            daten: AppDaten.aus(dokumente: [], nutzer: nil, abgelehnt: abgelehnt), festesJetzt: BeispielDaten.jetzt)
        XCTAssertEqual(zustand.daten.abgelehnt.count, 1)
        await zustand.abgelehntGelesen()
        XCTAssertTrue(zustand.daten.abgelehnt.isEmpty)
    }

    // MARK: Kanalwechsel

    func testKanalwechselSetztFilterZurueck() {
        let zustand = AppZustand.beispiel()
        var daten = zustand.daten
        let zweiter = Kanal(name: "DESTENY", spracheVideos: AnlegeStandard.sprache)
        daten.kanaele.append(zweiter)
        zustand.uebernehmen(daten)
        let erster = zustand.gewaehlteKanalId

        zustand.waehle(zahlen: .plattform(.instagram))
        zustand.waehle(kanalPlattform: .instagram)
        XCTAssertEqual(zustand.zahlenAuswahl, .plattform(.instagram))

        zustand.waehleKanal(zweiter.id)
        XCTAssertEqual(zustand.gewaehlteKanalId, zweiter.id)
        XCTAssertEqual(zustand.zahlenAuswahl, .gesamt, "Der Filter steht wieder auf Gesamt")
        XCTAssertNotEqual(zustand.kanalPlattformWahl, .instagram, "Die Plattform des alten Kanals bleibt nicht gewählt")
        XCTAssertNotEqual(zustand.gewaehlteKanalId, erster)
    }

    // MARK: Kennungen

    /// Ordner `app/Cutr` (aus dem Pfad dieser Datei: `app/CutrTests/AnlegenTests.swift`).
    private func quellOrdner() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Cutr").resolvingSymlinksInPath()
    }

    private func swiftDateien(in ordner: URL) -> [URL] {
        guard let suche = FileManager.default.enumerator(at: ordner, includingPropertiesForKeys: nil) else { return [] }
        return suche.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    func testAlleFestenKennungenSindEindeutig() throws {
        let datei = quellOrdner().appendingPathComponent("Oberflaeche/Baukasten/Bedienkennung.swift")
        let text = try String(contentsOf: datei, encoding: .utf8)
        var werte: [String] = []
        for zeile in text.split(whereSeparator: \.isNewline) {
            let zeile = zeile.trimmingCharacters(in: .whitespaces)
            guard zeile.hasPrefix("static let "), let gleich = zeile.range(of: " = \"") else { continue }
            let rest = zeile[gleich.upperBound...]
            guard let ende = rest.firstIndex(of: "\"") else { continue }
            werte.append(String(rest[..<ende]))
        }
        XCTAssertFalse(werte.isEmpty, "Die festen Namen wurden gefunden")
        XCTAssertEqual(Set(werte).count, werte.count, "Keine Kennung kommt zweimal vor")
    }

    /// Die Regel steht nur in `werkzeug/kennung_regel.json` (dieselbe Datei liest `werkzeug/vor_push.mjs`).
    func testKennungenKommenNurAusBedienkennung() throws {
        let wurzel = quellOrdner().deletingLastPathComponent().deletingLastPathComponent()
        let regelDatei = wurzel.appendingPathComponent("werkzeug/kennung_regel.json")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: regelDatei))
        let regel = try XCTUnwrap(json as? [String: Any])
        let erlaubteAnfaenge = try XCTUnwrap(regel["erlaubteAnfaenge"] as? [String])
        let verbotenImText = try XCTUnwrap(regel["verbotenImText"] as? [String])
        var verstoesse: [String] = []
        for datei in swiftDateien(in: quellOrdner()) {
            let text = try String(contentsOf: datei, encoding: .utf8)
            for zeile in text.split(whereSeparator: \.isNewline) {
                for muster in verbotenImText where zeile.contains(muster) {
                    verstoesse.append("\(datei.lastPathComponent): \(zeile)")
                }
                guard let stelle = zeile.range(of: ".accessibilityIdentifier(") else { continue }
                let argument = zeile[stelle.upperBound...].trimmingCharacters(in: .whitespaces)
                let erlaubt = erlaubteAnfaenge.contains { argument.hasPrefix($0) }
                if !erlaubt { verstoesse.append("\(datei.lastPathComponent): \(zeile)") }
            }
        }
        XCTAssertTrue(verstoesse.isEmpty, "Kennungen nur aus Bedienkennung: \(verstoesse)")
    }
}
