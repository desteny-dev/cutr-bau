import XCTest
import DrehKern
@testable import Cutr

/// Prüft die Probe-Seite (Auftrag VG1) ohne Gerät: ein ganzer Durchgang mit der Simulator-Kamera und dem Test-Zuhörer,
/// dazu die reinen Rechnungen (Format-Wahl, Bilder-Zählung, Wort-Aufbereitung, Versatz, Ereignisse).
/// Erwartete Zahlen kommen aus den Eingaben oder aus dem, was der Code selbst liefert, nicht aus dem Kopf.
@MainActor
final class ProbeTests: XCTestCase {

    // MARK: Ein ganzer Durchgang

    private func tempOrdner() throws -> URL {
        let basis = FileManager.default.temporaryDirectory
            .appendingPathComponent("cutr-probe-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: basis, withIntermediateDirectories: true)
        return basis.resolvingSymlinksInPath()
    }

    /// Eine Ausrüstung wie im Simulator, aber mit stillem Piep, ohne Warten und mit einem Ordner im Temp-Verzeichnis.
    private func ausruestung(basis: URL, saetze: [String]) -> ProbeAusruestung {
        let kamera = SimulatorKamera(ordner: basis)
        let woerter = ProbeText.simulatorWoerter(saetze: saetze)
        return ProbeAusruestung(
            kamera: kamera,
            neuerZuhoerer: { _, _ in TestZuhoerer(woerter: woerter, echtzeit: true) },
            ordnerSetzen: { await kamera.ordnerSetzen($0) },
            bereitmachen: {},
            vorschau: .keine,
            dateiname: "clip.mp4",
            moeglichkeiten: { "Test" },
            piep: {},
            piepWartenMs: 0,
            uhrMs: GeraetWerte.uhrMs,
            basisOrdner: basis)
    }

    func testDurchgangSchreibtDieVierDateien() async throws {
        let text = ProbeText.laden()
        XCTAssertFalse(text.isEmpty, "probetext_en.txt fehlt im App-Paket")
        let saetze = ProbeText.saetze(text)
        XCTAssertGreaterThan(saetze.count, 2)
        let basis = try tempOrdner()
        defer { try? FileManager.default.removeItem(at: basis) }

        let ablauf = ProbeAblauf(ausruestung: ausruestung(basis: basis, saetze: saetze), saetze: saetze)
        await ablauf.vorbereiten()
        XCTAssertEqual(ablauf.phase, .bereit)
        ablauf.weg = .a
        await ablauf.starten()
        XCTAssertEqual(ablauf.phase, .laeuft)

        // Die Knöpfe: Weiter, Nochmal, Merken (jeder schreibt ein Ereignis).
        let satzVorher = ablauf.aktuellerSatz
        ablauf.weiter()
        XCTAssertEqual(ablauf.aktuellerSatz, min(satzVorher + 1, saetze.count - 1))
        ablauf.nochmal()
        ablauf.merken()
        // Dem Zuhörer kurz Zeit geben, ein paar Wörter zu liefern.
        try await Task.sleep(nanoseconds: 800_000_000)
        await ablauf.stoppen()
        XCTAssertEqual(ablauf.phase, .fertig, "Meldung: \(ablauf.meldung)")

        let ordner = basis.appendingPathComponent(ablauf.ordnerName, isDirectory: true)
        let verwaltung = FileManager.default
        for name in ["clip.mp4", ProbeOrdner.ereignisse, ProbeOrdner.transkript, ProbeOrdner.messung] {
            XCTAssertTrue(verwaltung.fileExists(atPath: ordner.appendingPathComponent(name).path), "fehlt: \(name)")
        }

        // ereignisse.jsonl: jede Zeile ein gültiges Ereignis mit allen Pflichtfeldern.
        let daten = try Data(contentsOf: ordner.appendingPathComponent(ProbeOrdner.ereignisse))
        let gelesen = try EreignisDatei.lesen(daten)
        XCTAssertEqual(gelesen.kaputteZeilen, 0)
        XCTAssertFalse(gelesen.abgeschnitten)
        XCTAssertGreaterThan(gelesen.ereignisse.count, 2)
        let zeilen = String(decoding: daten, as: UTF8.self).split(separator: "\n")
        XCTAssertEqual(zeilen.count, gelesen.ereignisse.count)
        for zeile in zeilen {
            let objekt = try JSONSerialization.jsonObject(with: Data(zeile.utf8)) as? [String: Any]
            let feld = try XCTUnwrap(objekt)
            for schluessel in ["id", "schema_version", "dreh_id", "geraet_id", "zeit_ms", "art"] {
                XCTAssertNotNil(feld[schluessel], "Feld fehlt: \(schluessel)")
            }
        }
        let arten = gelesen.ereignisse.map(\.art)
        XCTAssertEqual(arten.first, .aufnahmeStart)
        XCTAssertEqual(arten.last, .aufnahmeEnde)
        XCTAssertEqual(arten.filter { $0 == .tonMarke }.count, 2, "Ton-Marke bei Start und Stopp")
        XCTAssertTrue(arten.contains(.merken))
        XCTAssertTrue(arten.contains(.stelleImText))
        XCTAssertTrue(arten.contains(.neustartErkannt))
        let zeiten = gelesen.ereignisse.map(\.zeitMs)
        XCTAssertEqual(zeiten, zeiten.sorted(), "Zeiten nicht aufsteigend")

        // transkript.json: so viele Wörter, wie der Ablauf gehört hat.
        let transkript = try Kodierung.lesen(Transkript.self, aus: Data(contentsOf: ordner.appendingPathComponent(ProbeOrdner.transkript)))
        XCTAssertEqual(transkript.woerter.count, ablauf.gehoerteWoerter)
        XCTAssertEqual(transkript.sprache, ProbeSprache.englisch.code)

        // messung.json: Weg und Dateiname stimmen, die Zahlen sind nicht negativ.
        let messung = try Kodierung.lesen(ProbeMessung.self, aus: Data(contentsOf: ordner.appendingPathComponent(ProbeOrdner.messung)))
        XCTAssertEqual(messung.weg, ZuhoerWeg.a.rawValue)
        XCTAssertEqual(messung.dateiname, "clip.mp4")
        XCTAssertGreaterThanOrEqual(messung.verloreneBilder, 0)
        XCTAssertGreaterThan(messung.dateigroesseBytes, 0)
        XCTAssertFalse(messung.hitze.isEmpty)
    }

    /// E02: Deutsch und „Frei“: kein Text auf der Seite, das Transkript trägt „de“, die Messung die Art und die Pausen.
    func testFreiDeutschSchreibtSpracheArtUndPausen() async throws {
        let basis = try tempOrdner()
        defer { try? FileManager.default.removeItem(at: basis) }
        // Zwei Wörter mit einer Lücke von 600 ms dazwischen (erfundene Wörter).
        let woerter = [
            Wort(wort: "Heute", vonMs: 0, bisMs: 200),
            Wort(wort: "geht", vonMs: 800, bisMs: 1000),
        ]
        let kamera = SimulatorKamera(ordner: basis)
        let ausruestung = ProbeAusruestung(
            kamera: kamera,
            neuerZuhoerer: { _, _ in TestZuhoerer(woerter: woerter, echtzeit: false) },
            ordnerSetzen: { await kamera.ordnerSetzen($0) },
            bereitmachen: {},
            vorschau: .keine,
            dateiname: "clip.mp4",
            moeglichkeiten: { "Test" },
            piep: {},
            piepWartenMs: 0,
            uhrMs: GeraetWerte.uhrMs,
            basisOrdner: basis)
        let ablauf = ProbeAblauf(ausruestung: ausruestung, texte: { _ in ["Ein Satz."] })
        XCTAssertEqual(ablauf.sprache, ProbeSprache.kanal)
        XCTAssertEqual(ablauf.art, .ablesen)
        XCTAssertFalse(ablauf.saetze.isEmpty)
        ablauf.waehlen(art: .frei)
        XCTAssertTrue(ablauf.saetze.isEmpty, "beim freien Sprechen steht kein Text auf der Seite")
        await ablauf.vorbereiten()
        await ablauf.starten()
        XCTAssertEqual(ablauf.phase, .laeuft)
        // Während des Durchgangs ändert die Wahl nichts.
        ablauf.waehlen(art: .lang)
        XCTAssertEqual(ablauf.art, .frei)
        try await Task.sleep(nanoseconds: 300_000_000)
        await ablauf.stoppen()
        XCTAssertEqual(ablauf.phase, .fertig, "Meldung: \(ablauf.meldung)")
        XCTAssertTrue(ablauf.ordnerName.hasSuffix("_" + ProbeArt.frei.rawValue), ablauf.ordnerName)

        let ordner = basis.appendingPathComponent(ablauf.ordnerName, isDirectory: true)
        let transkript = try Kodierung.lesen(Transkript.self, aus: Data(contentsOf: ordner.appendingPathComponent(ProbeOrdner.transkript)))
        XCTAssertEqual(transkript.sprache, ProbeSprache.deutsch.code)
        XCTAssertEqual(transkript.woerter.count, ablauf.gehoerteWoerter)
        let messung = try Kodierung.lesen(ProbeMessung.self, aus: Data(contentsOf: ordner.appendingPathComponent(ProbeOrdner.messung)))
        XCTAssertEqual(messung.modus, ProbeArt.frei.rawValue)
        XCTAssertEqual(messung.pauseSchwelleMs, ProbeArt.frei.pauseSchwelleMs)
        let erwartetePausen = Sprechauswertung.auswerten(transkript.woerter).pausenMs
        XCTAssertEqual(messung.pausenMs, erwartetePausen)
    }

    func testStartNachFertigGehtNochmal() async throws {
        let saetze = ProbeText.saetze(ProbeText.laden())
        let basis = try tempOrdner()
        defer { try? FileManager.default.removeItem(at: basis) }
        let ablauf = ProbeAblauf(ausruestung: ausruestung(basis: basis, saetze: saetze), saetze: saetze)
        await ablauf.vorbereiten()
        await ablauf.starten()
        await ablauf.stoppen()
        XCTAssertEqual(ablauf.phase, .fertig)
        let ersterName = ablauf.ordnerName
        // Ein zweiter Durchgang in derselben Sekunde bekäme denselben Namen: eine Sekunde warten.
        try await Task.sleep(nanoseconds: 1_100_000_000)
        await ablauf.starten()
        XCTAssertEqual(ablauf.phase, .laeuft)
        await ablauf.stoppen()
        XCTAssertEqual(ablauf.phase, .fertig)
        XCTAssertNotEqual(ablauf.ordnerName, ersterName)
    }

    func testKnoepfeOhneLaufenTunNichts() async throws {
        let saetze = ProbeText.saetze(ProbeText.laden())
        let basis = try tempOrdner()
        defer { try? FileManager.default.removeItem(at: basis) }
        let ablauf = ProbeAblauf(ausruestung: ausruestung(basis: basis, saetze: saetze), saetze: saetze)
        await ablauf.vorbereiten()
        let vorher = ablauf.aktuellerSatz
        ablauf.weiter()
        ablauf.nochmal()
        ablauf.merken()
        XCTAssertEqual(ablauf.aktuellerSatz, vorher)
        XCTAssertEqual(ablauf.phase, .bereit)
    }

    // MARK: Format-Wahl und Bilder

    /// 24.12.: Neue Frontkamera (quadratischer Sensor) und Foto-Formate: gewählt wird ein Film-Format, nie „die meisten Punkte“.
    func testFormatWahlFilmStattFoto() {
        let foto = FormatKandidat(breite: 4032, hoehe: 3024, raten: [BildrateBereich(von: 1, bis: 30)])
        let quadrat = FormatKandidat(breite: 3840, hoehe: 3840, raten: [BildrateBereich(von: 1, bis: 30)])
        let film = FormatKandidat(breite: 3840, hoehe: 2160, raten: [BildrateBereich(von: 1, bis: 60)])
        let waehlbar = FormatKandidat(breite: 3840, hoehe: 3840, raten: [BildrateBereich(von: 1, bis: 30)], ausschnitt: true)
        XCTAssertEqual(FormatWahl.beste([foto, quadrat, film])?.index, 2)
        XCTAssertEqual(FormatWahl.beste([foto, film, waehlbar])?.index, 2)
        XCTAssertEqual(FormatWahl.beste([foto])?.index, 0)
    }

    func testFormatWahlNimmtGroessteMitZielRate() {
        let kandidaten = [
            FormatKandidat(breite: 1920, hoehe: 1080, raten: [BildrateBereich(von: 1, bis: 60)]),
            FormatKandidat(breite: 3840, hoehe: 2160, raten: [BildrateBereich(von: 1, bis: 30)]),
            FormatKandidat(breite: 4032, hoehe: 3024, raten: [BildrateBereich(von: 1, bis: 20)]),
        ]
        let wahl = FormatWahl.beste(kandidaten)
        XCTAssertEqual(wahl?.index, 1)
        XCTAssertEqual(wahl?.bildrate, KameraFormat.zielBildrate)
    }

    func testFormatWahlOhneZielRateNimmtGroessteUndNaechsteRate() {
        let kandidaten = [
            FormatKandidat(breite: 1920, hoehe: 1080, raten: [BildrateBereich(von: 1, bis: 60)]),
            FormatKandidat(breite: 3840, hoehe: 2160, raten: [BildrateBereich(von: 1, bis: 20)]),
        ]
        let wahl = FormatWahl.beste(kandidaten, zielRate: 30)
        XCTAssertEqual(wahl?.index, 0, "Mit Rate 30 kann nur das erste Format")
        let ohne = FormatWahl.beste(kandidaten, zielRate: 100)
        XCTAssertEqual(ohne?.index, 1, "Keins kann 100: das größte gewinnt")
        XCTAssertNotNil(ohne?.bildrate)
        XCTAssertNil(FormatWahl.beste([]))
    }

    func testFormatZielUndBeschreibung() {
        XCTAssertTrue(FormatWahl.istZiel(
            breite: KameraFormat.zielBreite, hoehe: KameraFormat.zielHoehe,
            bildrate: KameraFormat.zielBildrate, codec: KameraFormat.zielCodec))
        XCTAssertFalse(FormatWahl.istZiel(
            breite: KameraFormat.zielBreite, hoehe: KameraFormat.zielHoehe,
            bildrate: KameraFormat.zielBildrate + 5, codec: KameraFormat.zielCodec))
        let kandidaten = [
            FormatKandidat(breite: 1920, hoehe: 1080, raten: [BildrateBereich(von: 1, bis: 60)]),
            FormatKandidat(breite: 3840, hoehe: 2160, raten: [BildrateBereich(von: 1, bis: 30)]),
        ]
        let text = FormatWahl.beschreibung(kandidaten, anzahl: 1)
        XCTAssertTrue(text.hasPrefix("3840×2160"), text)
        XCTAssertEqual(text.split(separator: "\n").count, 1)
    }

    func testVerloreneBilder() {
        let bildrate = 25
        let dauerS = 10.0
        let erwartet = Int(dauerS) * bildrate
        XCTAssertEqual(BilderRechnung.verloren(gezaehlt: erwartet, dauerS: dauerS, bildrate: bildrate), 0)
        XCTAssertEqual(BilderRechnung.verloren(gezaehlt: erwartet - 7, dauerS: dauerS, bildrate: bildrate), 7)
        XCTAssertEqual(BilderRechnung.verloren(gezaehlt: erwartet + 3, dauerS: dauerS, bildrate: bildrate), 0, "nie unter 0")
    }

    // MARK: Wörter

    func testWortBildnerVerteiltDieZeit() {
        let woerter = WortBildner.woerter(text: "hello  big world", vonMs: 1000, bisMs: 2000)
        XCTAssertEqual(woerter.map(\.wort), ["hello", "big", "world"])
        XCTAssertEqual(woerter.first?.vonMs, 1000)
        XCTAssertEqual(woerter.last?.bisMs, 2000)
        for (links, rechts) in zip(woerter, woerter.dropFirst()) {
            XCTAssertEqual(links.bisMs, rechts.vonMs, "lückenlos")
        }
        XCTAssertTrue(WortBildner.woerter(text: "   ", vonMs: 0, bisMs: 10).isEmpty)
    }

    func testWortFilterLiefertJedesWortEinmal() {
        var filter = WortFilter()
        let eins = Wort(wort: "one", vonMs: 0, bisMs: 100)
        let zwei = Wort(wort: "two", vonMs: 100, bisMs: 200)
        let drei = Wort(wort: "three", vonMs: 200, bisMs: 300)
        // Vorläufig: das letzte Wort ist noch nicht sicher.
        let a = filter.neu([eins, zwei], endgueltig: false)
        XCTAssertEqual(a, [eins])
        // Dasselbe noch einmal: nichts Neues.
        let b = filter.neu([eins, zwei], endgueltig: false)
        XCTAssertTrue(b.isEmpty)
        // Endgültig: zwei und drei kommen, eins nicht noch einmal.
        let c = filter.neu([eins, zwei, drei], endgueltig: true)
        XCTAssertEqual(c, [zwei, drei])
    }

    func testProbeTextUndSimulatorWoerter() {
        let saetze = ["Hello there.", "This is the second sentence of the test."]
        let woerter = ProbeText.simulatorWoerter(saetze: saetze)
        let erwartet = saetze.flatMap { $0.split(whereSeparator: { $0.isWhitespace }) }.count
        XCTAssertEqual(woerter.count, erwartet)
        XCTAssertEqual(woerter.first?.vonMs, 0)
        for (links, rechts) in zip(woerter, woerter.dropFirst()) {
            XCTAssertEqual(links.bisMs, rechts.vonMs)
            XCTAssertEqual(rechts.bisMs - rechts.vonMs, ProbeText.simulatorMsJeWort)
        }
        XCTAssertEqual(ProbeText.teile(saetze: saetze).count, 1)
    }

    /// Nach 4 s Simulator-Sprechen steht der zweite Satz des echten Probe-Textes an (Erwartung aus dem Auftrag).
    func testZweiterSatzNachVierSekunden() {
        let saetze = ProbeText.saetze(ProbeText.laden())
        XCTAssertGreaterThan(saetze.count, 1)
        let woerter = ProbeText.simulatorWoerter(saetze: saetze)
        var mitlesen = Mitlesen(teile: ProbeText.teile(saetze: saetze), sprache: ProbeSprache.englisch.code)
        var satz = 0
        for wort in woerter where wort.bisMs <= 4000 {
            let schritt = mitlesen.gehoert(wort)
            if let stelle = schritt.stelle.imText { satz = stelle.satz }
        }
        XCTAssertEqual(satz, 1)
    }

    // MARK: Ereignisse und Versatz

    func testVersatzJeWeg() {
        XCTAssertEqual(ProbeAblauf.versatzMs(weg: .a, zuhoererStartUhr: 5000, erstesBildUhr: 5300), 0)
        let start = 5000
        let erstesBild = 5300
        XCTAssertEqual(ProbeAblauf.versatzMs(weg: .b, zuhoererStartUhr: start, erstesBildUhr: erstesBild), start - erstesBild)
    }

    func testEreignisseSindGeordnetMitStartUndEnde() {
        let vorfaelle = [
            ProbeAblauf.Vorfall(uhrMs: 1500, art: .merken, daten: [:]),
            ProbeAblauf.Vorfall(uhrMs: 1100, art: .tonMarke, daten: ["stelle": .text("start")]),
            ProbeAblauf.Vorfall(uhrMs: 1500, art: .stelleImText, daten: ["satz": .ganzzahl(1)]),
        ]
        let nullUhr = 1000
        let dauer = 2000
        let liste = ProbeAblauf.ereignisse(
            vorfaelle: vorfaelle, nullUhr: nullUhr, dauerMs: dauer, dreh: Kennung(), geraet: Kennung(), abbruch: nil)
        XCTAssertEqual(liste.count, vorfaelle.count + 2)
        XCTAssertEqual(liste.first?.art, .aufnahmeStart)
        XCTAssertEqual(liste.first?.zeitMs, 0)
        XCTAssertEqual(liste.last?.art, .aufnahmeEnde)
        XCTAssertEqual(liste.last?.zeitMs, dauer)
        let mitte = Array(liste.dropFirst().dropLast())
        XCTAssertEqual(mitte.map(\.zeitMs), mitte.map(\.zeitMs).sorted())
        // Gleiche Zeit: die Reihenfolge, in der es geschah (merken vor stelle_im_text).
        XCTAssertEqual(mitte.map(\.art), [.tonMarke, .merken, .stelleImText])
        // Mit Abbruch steht der Grund im Ende.
        let abgebrochen = ProbeAblauf.ereignisse(
            vorfaelle: vorfaelle, nullUhr: nullUhr, dauerMs: dauer, dreh: Kennung(), geraet: Kennung(), abbruch: .anruf)
        let grund: JSONWert? = abgebrochen.last?.daten["grund"]
        XCTAssertEqual(grund, JSONWert.text(KameraAbbruch.anruf.rawValue))
    }

    // MARK: Einstieg und Namen

    func testEinstiegUeberArgumentOderSchalter() {
        let leer = UserDefaults(suiteName: "cutr-probe-test-\(UUID().uuidString)")!
        XCTAssertFalse(ProbeEinstieg.zeigen(argumente: ["Cutr"], einstellungen: leer))
        XCTAssertTrue(ProbeEinstieg.zeigen(argumente: ["Cutr", ProbeEinstieg.argument], einstellungen: leer))
        leer.set(true, forKey: ProbeEinstieg.schluessel)
        XCTAssertTrue(ProbeEinstieg.zeigen(argumente: ["Cutr"], einstellungen: leer))
    }

    func testOrdnerName() {
        let name = ProbeOrdner.name(datum: Date(timeIntervalSince1970: 1_800_000_000), weg: .b)
        XCTAssertTrue(name.hasPrefix("Probe_"), name)
        XCTAssertTrue(name.hasSuffix("_B"), name)
        XCTAssertEqual(name, ProbeOrdner.name(datum: Date(timeIntervalSince1970: 1_800_000_000), weg: .b))
        XCTAssertNotEqual(name, ProbeOrdner.name(datum: Date(timeIntervalSince1970: 1_800_000_000), weg: .a))
        XCTAssertEqual(Ziffer.zwei(5), "05")
        XCTAssertEqual(Ziffer.vier(42), "0042")
    }

    func testAbbruchGruende() {
        XCTAssertEqual(EchteKamera.abbruch(grundRoh: nil), .anruf)
    }

    /// Die Messung heißt im Daten-Format genau so, wie das Schema es verlangt.
    func testMessungSchluessel() throws {
        let messung = ProbeMessung(
            geraet: "g", system: "s", breite: 3840, hoehe: 2160, bildrate: 25, codec: "hevc", istZiel: true, weg: "A",
            sprache: "en", dateiname: "clip.mov", dauerMs: 1000, dateigroesseBytes: 10, akkuVorher: 80, akkuNachher: 79,
            hitze: [ProbeMessung.Hitzepunkt(zeitMs: 0, stufe: .normal)], verloreneBilder: 0)
        let daten = try Kodierung.schreiben(messung)
        let objekt = try XCTUnwrap(JSONSerialization.jsonObject(with: daten) as? [String: Any])
        for schluessel in [
            "schema_version", "geraet", "system", "breite", "hoehe", "bildrate", "codec", "ist_ziel", "weg", "sprache",
            "dateiname", "dauer_ms", "dateigroesse_bytes", "akku_vorher", "akku_nachher", "hitze", "verlorene_bilder",
        ] {
            XCTAssertNotNil(objekt[schluessel], "Schlüssel fehlt: \(schluessel)")
        }
        let zurueck = try Kodierung.lesen(ProbeMessung.self, aus: daten)
        XCTAssertEqual(zurueck, messung)
    }
}
