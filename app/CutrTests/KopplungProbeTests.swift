import XCTest
import DrehKern
@testable import Cutr

/// Prüft die Kopplung der Probe (Auftrag VG2) ohne zweites Gerät: zwei `NetzLeitung` in einem Prozess, verbunden über die
/// Schleife des Geräts (127.0.0.1, ohne Bonjour). Echte Verschlüsselung (CryptoKit), Schlüsselbund im Speicher, die Uhr
/// stellt der Test (so läuft die Frist von 2 Minuten ohne Warten ab).
/// Dazu die reinen Rechnungen der Seite: Zähler, Ordner-Name, Piep-Zeiten, Aufbau der `messung.json`.
/// Erwartete Zahlen kommen aus den Eingaben oder aus dem, was der Code selbst liefert, nicht aus dem Kopf.

// MARK: Hilfen

/// Nimmt alle Meldungen einer Leitung ab und hebt sie auf; der Test wartet, bis etwas Bestimmtes dabei ist.
private final class MeldungsSammler: @unchecked Sendable {
    private let schloss = NSLock()
    private var liste: [LeitungsMeldung] = []
    private var aufgabe: Task<Void, Never>?

    init(_ strom: AsyncStream<LeitungsMeldung>) {
        aufgabe = Task { [weak self] in
            for await meldung in strom {
                self?.merken(meldung)
            }
        }
    }

    deinit {
        aufgabe?.cancel()
    }

    private func merken(_ meldung: LeitungsMeldung) {
        schloss.lock()
        liste.append(meldung)
        schloss.unlock()
    }

    func alle() -> [LeitungsMeldung] {
        schloss.lock()
        defer { schloss.unlock() }
        return liste
    }

    func anzahl(_ passt: (LeitungsMeldung) -> Bool) -> Int {
        alle().filter(passt).count
    }

    /// Wartet bis zu 10 s, bis `mindestens` Meldungen passen.
    func warten(mindestens: Int = 1, auf passt: (LeitungsMeldung) -> Bool) async -> Bool {
        for _ in 0..<200 {
            if anzahl(passt) >= mindestens { return true }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return anzahl(passt) >= mindestens
    }
}

private func istGekoppelt(_ m: LeitungsMeldung) -> Bool {
    if case .gekoppelt = m { return true }
    return false
}

private func istVerbunden(_ m: LeitungsMeldung, wiedergefunden gesucht: Bool) -> Bool {
    if case .verbunden(_, _, let wiedergefunden, _) = m { return wiedergefunden == gesucht }
    return false
}

private func istAbgelehnt(_ m: LeitungsMeldung, _ grund: KoppelAblehnung? = nil) -> Bool {
    if case .koppelnAbgelehnt(_, let g) = m { return grund == nil || g == grund }
    return false
}

private func istGesperrtMeldung(_ m: LeitungsMeldung) -> Bool {
    if case .regieGesperrt = m { return true }
    return false
}

private func istVergessen(_ m: LeitungsMeldung) -> Bool {
    if case .vergessen = m { return true }
    return false
}

private func istNachricht(_ m: LeitungsMeldung, nr: Int) -> Bool {
    if case .nachricht(_, _, let nachricht) = m { return nachricht.nr == nr }
    return false
}

/// Eine Regie und eine Kamera im selben Prozess.
private struct Paar {
    static let regieId = Kennung(text: "00000000-0000-4000-8000-000000000004")!
    static let kameraId = Kennung(text: "00000000-0000-4000-8000-000000000002")!

    let uhr: TestLeitungsUhr
    let regieBund: SpeicherBund
    let kameraBund: SpeicherBund
    let regieSicht = Gegenstelle(id: Paar.regieId, name: "Regie-Test")
    let kameraSicht = Gegenstelle(id: Paar.kameraId, name: "Kamera-Test")
    var regie: NetzLeitung
    var kamera: NetzLeitung
    var regieMeldungen: MeldungsSammler
    var kameraMeldungen: MeldungsSammler

    /// Startet beide Seiten; die Kamera kennt die Adresse der Regie (statt Bonjour).
    static func aufbauen() async throws -> Paar {
        let uhr = TestLeitungsUhr()
        let regieBund = SpeicherBund()
        let kameraBund = SpeicherBund()
        let regie = neueRegie(uhr: uhr, bund: regieBund)
        let kamera = neueKamera(uhr: uhr, bund: kameraBund)
        var paar = Paar(uhr: uhr, regieBund: regieBund, kameraBund: kameraBund, regie: regie, kamera: kamera)
        try await paar.starten()
        return paar
    }

    private init(uhr: TestLeitungsUhr, regieBund: SpeicherBund, kameraBund: SpeicherBund, regie: NetzLeitung, kamera: NetzLeitung) {
        self.uhr = uhr
        self.regieBund = regieBund
        self.kameraBund = kameraBund
        self.regie = regie
        self.kamera = kamera
        self.regieMeldungen = MeldungsSammler(regie.meldungen)
        self.kameraMeldungen = MeldungsSammler(kamera.meldungen)
    }

    static func neueRegie(uhr: TestLeitungsUhr, bund: SpeicherBund) -> NetzLeitung {
        NetzLeitung(rolle: .regie, eigeneId: regieId, name: "Regie-Test", funkweg: .gleichesNetz,
                    krypto: CryptoKitKrypto(), bund: bund, jetztMs: { uhr.jetztMs }, mitBonjour: false)
    }

    static func neueKamera(uhr: TestLeitungsUhr, bund: SpeicherBund) -> NetzLeitung {
        NetzLeitung(rolle: .kamera, eigeneId: kameraId, name: "Kamera-Test", funkweg: .gleichesNetz,
                    krypto: CryptoKitKrypto(), bund: bund, jetztMs: { uhr.jetztMs }, mitBonjour: false)
    }

    /// Regie anzeigen, Kamera suchen und die Adresse der Regie bekannt machen.
    mutating func starten() async throws {
        try await regie.anzeigen(name: "Regie-Test")
        guard let port = regie.port else { throw LeitungsFehler.nichtBereit }
        try await kamera.suchen()
        kamera.adresseMerken(regieSicht, host: "127.0.0.1", port: port)
    }

    /// Beide Seiten abstellen und neu aufbauen, mit denselben Schlüsselbünden (wie nach einem Neustart der App).
    mutating func neuStarten() async throws {
        await kamera.stoppen()
        await regie.stoppen()
        regie = Paar.neueRegie(uhr: uhr, bund: regieBund)
        kamera = Paar.neueKamera(uhr: uhr, bund: kameraBund)
        regieMeldungen = MeldungsSammler(regie.meldungen)
        kameraMeldungen = MeldungsSammler(kamera.meldungen)
        try await starten()
    }

    func abstellen() async {
        await kamera.stoppen()
        await regie.stoppen()
    }

    /// Ein Code, der sicher nicht der richtige ist.
    func falscherCode(zu code: KoppelCode) -> String {
        code.ziffern == "123456" ? "654321" : "123456"
    }
}

// MARK: Tests der Leitung

final class KopplungProbeTests: XCTestCase {

    func testRichtigerCodeKoppeltUndTraegtNachrichten() async throws {
        let paar = try await Paar.aufbauen()
        let code = try await paar.regie.neuerCode()
        XCTAssertTrue(KoppelCode.istGueltig(code.ziffern))
        try await paar.kamera.koppeln(mit: paar.regieSicht, code: code.ziffern, strecke: .befehle)

        let regieGekoppelt = await paar.regieMeldungen.warten(auf: istGekoppelt)
        let kameraGekoppelt = await paar.kameraMeldungen.warten(auf: istGekoppelt)
        XCTAssertTrue(regieGekoppelt)
        XCTAssertTrue(kameraGekoppelt)
        let regieVerbunden = await paar.regieMeldungen.warten { istVerbunden($0, wiedergefunden: false) }
        let kameraVerbunden = await paar.kameraMeldungen.warten { istVerbunden($0, wiedergefunden: false) }
        XCTAssertTrue(regieVerbunden)
        XCTAssertTrue(kameraVerbunden)
        XCTAssertTrue(paar.regie.istVerbunden(mit: paar.kameraSicht))
        XCTAssertTrue(paar.kamera.istVerbunden(mit: paar.regieSicht))

        // Beide haben denselben langen Schlüssel von 32 Byte, jeder unter der Kennung des anderen, und nirgends sonst.
        let beiKamera = paar.kameraBund.laden(fuer: Paar.regieId)
        let beiRegie = paar.regieBund.laden(fuer: Paar.kameraId)
        XCTAssertEqual(beiKamera?.schluessel.count, 32)
        XCTAssertEqual(beiKamera?.schluessel, beiRegie?.schluessel)

        // Eine Nachricht kommt an, in beide Richtungen.
        let frage = Nachricht(von: Paar.kameraId, nr: 7, zeitMs: 1_000, inhalt: .uhrFrage)
        try await paar.kamera.senden(frage, an: paar.regieSicht, strecke: .befehle)
        let beiRegieAngekommen = await paar.regieMeldungen.warten { istNachricht($0, nr: 7) }
        XCTAssertTrue(beiRegieAngekommen)
        let antwort = Nachricht(von: Paar.regieId, nr: 8, zeitMs: 1_100, inhalt: .tschuess)
        try await paar.regie.senden(antwort, an: paar.kameraSicht, strecke: .befehle)
        let beiKameraAngekommen = await paar.kameraMeldungen.warten { istNachricht($0, nr: 8) }
        XCTAssertTrue(beiKameraAngekommen)
        await paar.abstellen()
    }

    func testFuenfFalscheCodesSperrenDieRegie() async throws {
        let paar = try await Paar.aufbauen()
        let code = try await paar.regie.neuerCode()
        let falsch = paar.falscherCode(zu: code)
        let versucheMax = KoppelTor.versucheMax

        for runde in 1...versucheMax {
            try await paar.kamera.koppeln(mit: paar.regieSicht, code: falsch, strecke: .befehle)
            let abgelehnt = await paar.regieMeldungen.warten(mindestens: runde) { istAbgelehnt($0) }
            XCTAssertTrue(abgelehnt, "Versuch \(runde) wurde nicht beantwortet")
            // Die Kamera hat die Ablehnung auch gesehen, erst dann kommt der nächste Versuch.
            let kameraSah = await paar.kameraMeldungen.warten(mindestens: runde) { istAbgelehnt($0) }
            XCTAssertTrue(kameraSah, "Die Kamera erfuhr nichts von Versuch \(runde)")
        }
        let gesperrt = await paar.regieMeldungen.warten(auf: istGesperrtMeldung)
        XCTAssertTrue(gesperrt, "Regie gesperrt fehlt")
        XCTAssertEqual(paar.regie.koppelTor.stand(), .gesperrt)
        XCTAssertEqual(paar.regie.koppelTor.falscheVersuche, versucheMax)

        // Auch der richtige Code hilft jetzt nicht mehr: erst ein neuer Code hebt die Sperre auf.
        let vorher = paar.regieMeldungen.anzahl { istAbgelehnt($0, .gesperrt) }
        try await paar.kamera.koppeln(mit: paar.regieSicht, code: code.ziffern, strecke: .befehle)
        let nochmalAbgelehnt = await paar.regieMeldungen.warten(mindestens: vorher + 1) { istAbgelehnt($0, .gesperrt) }
        XCTAssertTrue(nochmalAbgelehnt)
        XCTAssertEqual(paar.regieMeldungen.anzahl(istGekoppelt), 0)
        XCTAssertNil(paar.kameraBund.laden(fuer: Paar.regieId), "Eine gesperrte Regie gibt keinen Schlüssel heraus")
        XCTAssertNil(paar.regieBund.laden(fuer: Paar.kameraId))

        // Ein neuer Code, jetzt richtig: es geht wieder.
        let neu = try await paar.regie.neuerCode()
        XCTAssertNotEqual(paar.regie.koppelTor.stand(), .gesperrt)
        try await paar.kamera.koppeln(mit: paar.regieSicht, code: neu.ziffern, strecke: .befehle)
        let gekoppelt = await paar.regieMeldungen.warten(auf: istGekoppelt)
        XCTAssertTrue(gekoppelt)
        await paar.abstellen()
    }

    func testCodeLaeuftNachZweiMinutenAb() async throws {
        let paar = try await Paar.aufbauen()
        let code = try await paar.regie.neuerCode()
        // Knapp vor Ablauf gilt er noch (Zustand), dann ist die Frist um.
        paar.uhr.vor(KoppelTor.gueltigMs - 1_000)
        switch paar.regie.koppelTor.stand() {
        case .gueltig: break
        default: XCTFail("Der Code sollte kurz vor Ablauf noch gelten")
        }
        paar.uhr.vor(1_000)
        XCTAssertEqual(paar.regie.koppelTor.stand(), .abgelaufen)

        try await paar.kamera.koppeln(mit: paar.regieSicht, code: code.ziffern, strecke: .befehle)
        let abgelehnt = await paar.regieMeldungen.warten { istAbgelehnt($0, .abgelaufen) }
        XCTAssertTrue(abgelehnt)
        XCTAssertEqual(paar.regieMeldungen.anzahl(istGekoppelt), 0)
        XCTAssertNil(paar.kameraBund.laden(fuer: Paar.regieId))
        await paar.abstellen()
    }

    func testEinCodeGiltNurEinmal() async throws {
        let paar = try await Paar.aufbauen()
        let code = try await paar.regie.neuerCode()
        try await paar.kamera.koppeln(mit: paar.regieSicht, code: code.ziffern, strecke: .befehle)
        let gekoppelt = await paar.regieMeldungen.warten(auf: istGekoppelt)
        XCTAssertTrue(gekoppelt)
        // Derselbe Code noch einmal (eine andere Kamera, die ihn mitgehört hätte) wird nicht angenommen.
        let fremdeBund = SpeicherBund()
        let fremdeId = Kennung(text: "00000000-0000-4000-8000-000000000009")!
        let fremde = NetzLeitung(rolle: .kamera, eigeneId: fremdeId, name: "Fremd", funkweg: .gleichesNetz,
                                 krypto: CryptoKitKrypto(), bund: fremdeBund, jetztMs: { [uhr = paar.uhr] in uhr.jetztMs },
                                 mitBonjour: false)
        let fremdeMeldungen = MeldungsSammler(fremde.meldungen)
        guard let port = paar.regie.port else { return XCTFail("Regie ohne Port") }
        fremde.adresseMerken(paar.regieSicht, host: "127.0.0.1", port: port)
        try await fremde.koppeln(mit: paar.regieSicht, code: code.ziffern, strecke: .befehle)
        let abgelehnt = await paar.regieMeldungen.warten { istAbgelehnt($0) }
        XCTAssertTrue(abgelehnt)
        XCTAssertNil(fremdeBund.laden(fuer: Paar.regieId))
        XCTAssertEqual(fremdeMeldungen.anzahl(istGekoppelt), 0)
        await fremde.stoppen()
        await paar.abstellen()
    }

    func testWiederfindenOhneCode() async throws {
        var paar = try await Paar.aufbauen()
        let code = try await paar.regie.neuerCode()
        try await paar.kamera.koppeln(mit: paar.regieSicht, code: code.ziffern, strecke: .befehle)
        let gekoppelt = await paar.kameraMeldungen.warten(auf: istGekoppelt)
        XCTAssertTrue(gekoppelt)

        // Beide Apps werden beendet und neu gestartet; nur die Schlüsselbünde bleiben.
        try await paar.neuStarten()
        try await paar.kamera.verbinden(mit: paar.regieSicht, strecke: .befehle)
        let kameraWieder = await paar.kameraMeldungen.warten { istVerbunden($0, wiedergefunden: true) }
        let regieWieder = await paar.regieMeldungen.warten { istVerbunden($0, wiedergefunden: true) }
        XCTAssertTrue(kameraWieder)
        XCTAssertTrue(regieWieder)
        XCTAssertEqual(paar.kameraMeldungen.anzahl(istGekoppelt), 0, "Wiederfinden ist kein neues Koppeln")
        XCTAssertEqual(paar.regie.koppelTor.stand(), .keinCode, "Die Regie hat keinen Code ausgegeben")
        XCTAssertTrue(paar.kamera.istVerbunden(mit: paar.regieSicht))

        // Die Strecke trägt wieder Nachrichten.
        let frage = Nachricht(von: Paar.kameraId, nr: 21, zeitMs: 2_000, inhalt: .uhrFrage)
        try await paar.kamera.senden(frage, an: paar.regieSicht, strecke: .befehle)
        let angekommen = await paar.regieMeldungen.warten { istNachricht($0, nr: 21) }
        XCTAssertTrue(angekommen)
        await paar.abstellen()
    }

    func testVergessenLoeschtDenSchluessel() async throws {
        var paar = try await Paar.aufbauen()
        let code = try await paar.regie.neuerCode()
        try await paar.kamera.koppeln(mit: paar.regieSicht, code: code.ziffern, strecke: .befehle)
        let gekoppelt = await paar.kameraMeldungen.warten(auf: istGekoppelt)
        XCTAssertTrue(gekoppelt)
        let bekannt = await paar.kamera.gekoppelte()
        XCTAssertEqual(bekannt.map(\.id), [Paar.regieId])
        XCTAssertNotNil(paar.kameraBund.laden(fuer: Paar.regieId))

        await paar.kamera.vergessen(paar.regieSicht)
        let vergessen = await paar.kameraMeldungen.warten(auf: istVergessen)
        XCTAssertTrue(vergessen)
        XCTAssertNil(paar.kameraBund.laden(fuer: Paar.regieId), "Der Schlüssel muss weg sein")
        let danach = await paar.kamera.gekoppelte()
        XCTAssertTrue(danach.isEmpty)
        XCTAssertFalse(paar.kamera.istVerbunden(mit: paar.regieSicht))

        // Wiederfinden geht nicht mehr: erst neu koppeln.
        try await paar.neuStarten()
        do {
            try await paar.kamera.verbinden(mit: paar.regieSicht, strecke: .befehle)
            XCTFail("Ohne Schlüssel darf Wiederfinden nicht gehen")
        } catch let fehler as LeitungsFehler {
            XCTAssertEqual(fehler, .keinSchluessel)
        }
        await paar.abstellen()
    }

    func testNachNeuemKoppelnGiltNurDerNeueSchluessel() async throws {
        var paar = try await Paar.aufbauen()
        let erster = try await paar.regie.neuerCode()
        try await paar.kamera.koppeln(mit: paar.regieSicht, code: erster.ziffern, strecke: .befehle)
        let gekoppelt = await paar.kameraMeldungen.warten(auf: istGekoppelt)
        XCTAssertTrue(gekoppelt)
        let schluesselVorher = paar.kameraBund.laden(fuer: Paar.regieId)?.schluessel

        await paar.kamera.vergessen(paar.regieSicht)
        try await paar.neuStarten()
        let zweiter = try await paar.regie.neuerCode()
        try await paar.kamera.koppeln(mit: paar.regieSicht, code: zweiter.ziffern, strecke: .befehle)
        let nochmal = await paar.kameraMeldungen.warten(auf: istGekoppelt)
        XCTAssertTrue(nochmal)
        let schluesselNachher = paar.kameraBund.laden(fuer: Paar.regieId)?.schluessel
        XCTAssertNotNil(schluesselNachher)
        XCTAssertNotEqual(schluesselVorher, schluesselNachher, "Jedes Koppeln bringt einen neuen Schlüssel")
        await paar.abstellen()
    }

    // MARK: Schlüsselbund des Geräts

    func testSchluesselbundSpeichertLiestUndLoescht() throws {
        let bund = KeychainBund(dienst: "app.cutr.kopplung.test.\(UUID().uuidString)")
        let id = Kennung(text: "00000000-0000-4000-8000-0000000000aa")!
        let schluessel = Data((0..<32).map { UInt8($0) })
        bund.speichern(GespeicherteKopplung(id: id, name: "Test", schluessel: schluessel))
        defer { bund.loeschen(fuer: id) }
        let geladen = bund.laden(fuer: id)
        if geladen == nil {
            throw XCTSkip("Der Schlüsselbund ist in diesem Test-Lauf nicht beschreibbar")
        }
        XCTAssertEqual(geladen?.schluessel, schluessel)
        XCTAssertEqual(geladen?.name, "Test")
        XCTAssertEqual(bund.alle().map(\.id), [id])
        bund.loeschen(fuer: id)
        XCTAssertNil(bund.laden(fuer: id))
    }

    // MARK: Code und Schlüssel erscheinen nirgends im Text

    func testCodeUndSchluesselStehenNieImText() async throws {
        let code = KoppelCode(ziffern: "482913", gueltigBisMs: 5)
        XCTAssertFalse("\(code)".contains("482913"))
        XCTAssertFalse(String(reflecting: code).contains("482913"))
        let schluessel = GespeicherteKopplung(id: Paar.kameraId, name: "Test", schluessel: Data(repeating: 0x5A, count: 32))
        XCTAssertFalse("\(schluessel)".contains("5a5a"))
        XCTAssertFalse(String(reflecting: schluessel).contains("5a5a"))
    }

    // MARK: Zähler

    func testZaehlerRechnetAbrisseUndDenLaengsten() {
        var zaehler = KopplungZaehler()
        zaehler.abriss(beginnMs: 10_000)
        zaehler.abriss(beginnMs: 11_000)
        zaehler.wiedergefunden(zeitMs: 12_500)
        zaehler.abriss(beginnMs: 20_000)
        zaehler.wiedergefunden(zeitMs: 20_400)
        zaehler.wiedergefunden(zeitMs: 30_000)
        XCTAssertEqual(zaehler.abrisse.count, 2)
        XCTAssertEqual(zaehler.abrisse.first?.beginnMs, 10_000)
        XCTAssertEqual(zaehler.abrisse.first?.dauerMs, 2_500)
        XCTAssertEqual(zaehler.laengsterAbrissMs, zaehler.abrisse.map(\.dauerMs).max())
        XCTAssertNil(zaehler.offenSeitMs)
    }

    func testOffenerAbrissZaehltBisZumEnde() {
        var zaehler = KopplungZaehler()
        zaehler.abriss(beginnMs: 5_000)
        XCTAssertEqual(zaehler.offenSeitMs, 5_000)
        zaehler.abschliessen(endeMs: 8_000)
        XCTAssertEqual(zaehler.abrisse.count, 1)
        XCTAssertEqual(zaehler.abrisse.first?.wiedergefunden, false)
        XCTAssertEqual(zaehler.abrisse.first?.dauerMs, 3_000)
        zaehler.abschliessen(endeMs: 9_000)
        XCTAssertEqual(zaehler.abrisse.count, 1)
    }

    func testSekundenText() {
        XCTAssertEqual(KopplungSeite.sekundenText(0), "0,0 s")
        XCTAssertEqual(KopplungSeite.sekundenText(2_500), "2,5 s")
        XCTAssertEqual(KopplungSeite.codeText("482913"), "482 913")
        XCTAssertEqual(KopplungSeite.codeText(""), "— — —  — — —")
    }

    // MARK: Läufe und Ordner

    func testPiepZeitenDerLaeufe() {
        let kurz = KopplungLauf.aufnahme.piepZeitenMs
        let lang = KopplungLauf.dauerlauf.piepZeitenMs
        XCTAssertEqual(kurz.count, 2)
        XCTAssertEqual(lang.count, 20)
        XCTAssertEqual(lang.first, kurz.first)
        for (vorn, hinten) in zip(lang, lang.dropFirst()) {
            XCTAssertEqual(hinten - vorn, 60_000)
        }
        XCTAssertTrue(kurz.allSatisfy { $0 < KopplungLauf.aufnahme.dauerMs })
        XCTAssertTrue(lang.allSatisfy { $0 < KopplungLauf.dauerlauf.dauerMs })
    }

    func testOrdnerNameTraegtDatumUndBuchstabe() {
        var teile = DateComponents()
        teile.year = 2026
        teile.month = 12
        teile.day = 12
        teile.hour = 14
        teile.minute = 30
        teile.second = 5
        let kalender = Calendar(identifier: .gregorian)
        guard let datum = kalender.date(from: teile) else { return XCTFail("Datum") }
        XCTAssertEqual(KopplungOrdner.name(datum: datum, buchstabe: .a), "Probe_2026-12-12_143005_A")
        XCTAssertEqual(KopplungOrdner.name(datum: datum, buchstabe: .b), "Probe_2026-12-12_143005_B")
    }

    // MARK: messung.json

    func testMessungSchreibtNullUndKeinGeheimnis() throws {
        let messung = KopplungMessung(
            geraet: "iPhone Test", system: "iOS 26", rolle: "kamera", buchstabe: "B", funkweg: "direkt",
            bisGekoppeltMs: nil, aufnahmeBeginnMs: nil, uhrMessungen: [], abrisse: [], wiederholteBefehle: 0,
            dauerlauf: nil, dateiname: "clip.mp4", dauerMs: 0, dateigroesseBytes: 0, breite: nil, hoehe: nil,
            bildrate: nil, codec: nil, akkuVorher: 80, akkuNachher: 79, hitze: [], verloreneBilder: 0)
        let daten = try Kodierung.schreiben(messung)
        let text = String(decoding: daten, as: UTF8.self)
        XCTAssertTrue(text.contains("\"bis_gekoppelt_ms\""))
        XCTAssertTrue(text.contains("\"aufnahme_beginn_ms\""))
        XCTAssertTrue(text.contains("\"funkweg\""))
        XCTAssertFalse(text.contains("code"))
        XCTAssertFalse(text.contains("schluessel"))
        let zurueck = try JSONDecoder().decode(KopplungMessung.self, from: daten)
        XCTAssertEqual(zurueck, messung)
    }
}
