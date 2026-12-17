import Foundation
import Testing
@testable import DrehKern

/// Die Leitung (VG2): Koppeln mit Code, Sperre, Ablauf, Wiederfinden, Vergessen, Strecken, Verschlüsselung der Pakete.
/// Alles über `TestLeitung` im Speicher mit `TestKrypto` (keine echte Krypto; die prüft die App mit CryptoKit).
/// KopplungSim (Regie-/Kamera-Ablauf nachgestellt) bleibt unberührt.

/// Eine Regie, eine Kamera, ein gemeinsames Test-Netz.
private struct Aufbau {
    let netz: TestFunknetz
    let uhr: TestLeitungsUhr
    let regieBund: SpeicherBund
    let kameraBund: SpeicherBund
    let regie: TestLeitung
    let kamera: TestLeitung
    /// So sieht die Kamera die Regie.
    let regieSicht: Gegenstelle
    /// So sieht die Regie die Kamera.
    let kameraSicht: Gegenstelle

    init() {
        let netz = TestFunknetz()
        let uhr = TestLeitungsUhr()
        let regieBund = SpeicherBund()
        let kameraBund = SpeicherBund()
        self.netz = netz
        self.uhr = uhr
        self.regieBund = regieBund
        self.kameraBund = kameraBund
        self.regie = TestLeitung(netz: netz, rolle: .regie, id: Kopplung.regie, name: "iPhone 16 Pro",
                                 krypto: TestKrypto(seed: 11), bund: regieBund, uhr: uhr)
        self.kamera = TestLeitung(netz: netz, rolle: .kamera, id: Kopplung.b, name: "iPhone 18 Pro Max",
                                  krypto: TestKrypto(seed: 22), bund: kameraBund, uhr: uhr)
        self.regieSicht = Gegenstelle(id: Kopplung.regie, name: "iPhone 16 Pro")
        self.kameraSicht = Gegenstelle(id: Kopplung.b, name: "iPhone 18 Pro Max")
    }

    /// Regie zeigen, Kamera suchen, einen Code holen und damit koppeln.
    @discardableResult
    func koppeln() async throws -> KoppelCode {
        try await regie.anzeigen(name: "iPhone 16 Pro")
        try await kamera.suchen()
        let code = try await regie.neuerCode()
        try await kamera.koppeln(mit: regieSicht, code: code.ziffern, strecke: .befehle)
        return code
    }

    /// Ein Code, der sicher nicht der richtige ist.
    func falscherCode(zu code: KoppelCode) -> String {
        code.ziffern == "123456" ? "654321" : "123456"
    }
}

private func gibt(_ liste: [LeitungsMeldung], _ passt: (LeitungsMeldung) -> Bool) -> Bool {
    liste.contains(where: passt)
}

private func zaehle(_ liste: [LeitungsMeldung], _ passt: (LeitungsMeldung) -> Bool) -> Int {
    liste.filter(passt).count
}

private func istVerbunden(_ m: LeitungsMeldung, wiedergefunden gesucht: Bool, strecke gesuchte: Strecke = .befehle) -> Bool {
    if case .verbunden(_, let strecke, let wiedergefunden, _) = m { return wiedergefunden == gesucht && strecke == gesuchte }
    return false
}

private func istAbgelehnt(_ m: LeitungsMeldung, _ grund: KoppelAblehnung) -> Bool {
    if case .koppelnAbgelehnt(_, let g) = m { return g == grund }
    return false
}

private func istAbriss(_ m: LeitungsMeldung) -> Bool {
    if case .abriss = m { return true }
    return false
}

private func istNachricht(_ m: LeitungsMeldung) -> Bool {
    if case .nachricht = m { return true }
    return false
}

private func istGekoppelt(_ m: LeitungsMeldung) -> Bool {
    if case .gekoppelt = m { return true }
    return false
}

private func enthaelt(_ daten: Data, _ muster: Data) -> Bool {
    daten.range(of: muster) != nil
}

@Suite("Leitung")
struct LeitungTests {
    // MARK: Koppeln

    @Test func richtigerCodeKoppeltBeideSeiten() async throws {
        let a = Aufbau()
        try await a.koppeln()
        let regieMeldungen = a.regie.meldungsProtokoll()
        let kameraMeldungen = a.kamera.meldungsProtokoll()
        #expect(gibt(regieMeldungen) { istGekoppelt($0) })
        #expect(gibt(kameraMeldungen) { istGekoppelt($0) })
        #expect(gibt(regieMeldungen) { istVerbunden($0, wiedergefunden: false) })
        #expect(gibt(kameraMeldungen) { istVerbunden($0, wiedergefunden: false) })
        #expect(a.regie.istVerbunden(mit: a.kameraSicht))
        #expect(a.kamera.istVerbunden(mit: a.regieSicht))
        // Beide haben denselben langen Schlüssel von 32 Byte, jeder unter der Kennung des anderen.
        let beiKamera = a.kameraBund.laden(fuer: Kopplung.regie)
        let beiRegie = a.regieBund.laden(fuer: Kopplung.b)
        #expect(beiKamera?.schluessel.count == 32)
        #expect(beiKamera?.schluessel == beiRegie?.schluessel)
    }

    @Test func gefundenWirdAlsMeldungUndImStromGeliefert() async throws {
        let a = Aufbau()
        try await a.regie.anzeigen(name: "iPhone 16 Pro")
        try await a.kamera.suchen()
        var strom = a.kamera.meldungen.makeAsyncIterator()
        let erste = await strom.next()
        #expect(erste == .gefunden(a.regieSicht))
        let gefundeneName = a.kamera.meldungsProtokoll().first
        #expect(gefundeneName == .gefunden(Gegenstelle(id: Kopplung.regie, name: "iPhone 16 Pro")))
    }

    @Test func codeHatSechsZiffernUndIstVerdeckt() async throws {
        let a = Aufbau()
        try await a.regie.anzeigen(name: "iPhone 16 Pro")
        for _ in 0..<40 {
            let code = try await a.regie.neuerCode()
            #expect(KoppelCode.istGueltig(code.ziffern))
            #expect(!String(describing: code).contains(code.ziffern))
            #expect(!String(reflecting: code).contains(code.ziffern))
        }
        #expect(KoppelCode.istGueltig("000000"))
        #expect(!KoppelCode.istGueltig("12345"))
        #expect(!KoppelCode.istGueltig("1234567"))
        #expect(!KoppelCode.istGueltig("12a456"))
        #expect(!KoppelCode.istGueltig(""))
    }

    @Test func falscheCodeFormateWerdenSchonAnDerKameraAbgewiesen() async throws {
        let a = Aufbau()
        try await a.regie.anzeigen(name: "iPhone 16 Pro")
        try await a.kamera.suchen()
        _ = try await a.regie.neuerCode()
        await #expect(throws: LeitungsFehler.codeUngueltig) {
            try await a.kamera.koppeln(mit: a.regieSicht, code: "12345", strecke: .befehle)
        }
        // Nichts ging über die Leitung.
        #expect(a.netz.mitgeschnitten.isEmpty)
    }

    @Test func fuenfMalFalschSperrtDieRegie() async throws {
        let a = Aufbau()
        try await a.regie.anzeigen(name: "iPhone 16 Pro")
        try await a.kamera.suchen()
        let code = try await a.regie.neuerCode()
        let falsch = a.falscherCode(zu: code)
        for _ in 0..<KoppelTor.versucheMax {
            try await a.kamera.koppeln(mit: a.regieSicht, code: falsch, strecke: .befehle)
        }
        let kamera = a.kamera.meldungsProtokoll()
        #expect(zaehle(kamera) { istAbgelehnt($0, .falsch) } == KoppelTor.versucheMax)
        #expect(gibt(a.regie.meldungsProtokoll()) { if case .regieGesperrt = $0 { return true } else { return false } })
        #expect(a.regie.koppelTor.stand() == .gesperrt)
        // Auch der richtige Code hilft jetzt nicht mehr.
        try await a.kamera.koppeln(mit: a.regieSicht, code: code.ziffern, strecke: .befehle)
        #expect(a.kamera.meldungsProtokoll().last == .koppelnAbgelehnt(a.regieSicht, .gesperrt))
        #expect(!gibt(a.kamera.meldungsProtokoll()) { istGekoppelt($0) })
        #expect(a.regieBund.alle().isEmpty)
        // Ein neuer Code (vom Menschen an der Regie verlangt) hebt die Sperre auf.
        let neu = try await a.regie.neuerCode()
        try await a.kamera.koppeln(mit: a.regieSicht, code: neu.ziffern, strecke: .befehle)
        #expect(gibt(a.kamera.meldungsProtokoll()) { istGekoppelt($0) })
    }

    @Test func vierFalscheSperrenNochNicht() async throws {
        let a = Aufbau()
        try await a.regie.anzeigen(name: "iPhone 16 Pro")
        try await a.kamera.suchen()
        let code = try await a.regie.neuerCode()
        for _ in 0..<(KoppelTor.versucheMax - 1) {
            try await a.kamera.koppeln(mit: a.regieSicht, code: a.falscherCode(zu: code), strecke: .befehle)
        }
        #expect(a.regie.koppelTor.stand() != .gesperrt)
        #expect(a.regie.koppelTor.falscheVersuche == KoppelTor.versucheMax - 1)
        try await a.kamera.koppeln(mit: a.regieSicht, code: code.ziffern, strecke: .befehle)
        #expect(gibt(a.kamera.meldungsProtokoll()) { istGekoppelt($0) })
    }

    @Test func codeLaeuftNachZweiMinutenAb() async throws {
        let a = Aufbau()
        try await a.regie.anzeigen(name: "iPhone 16 Pro")
        try await a.kamera.suchen()
        let code = try await a.regie.neuerCode()
        #expect(KoppelTor.gueltigMs == 120_000)
        #expect(code.gueltigBisMs == a.uhr.jetztMs + 120_000)
        a.uhr.vor(119_999)
        #expect(a.regie.koppelTor.stand() == .gueltig(restMs: 1))
        a.uhr.vor(1)
        #expect(a.regie.koppelTor.stand() == .abgelaufen)
        try await a.kamera.koppeln(mit: a.regieSicht, code: code.ziffern, strecke: .befehle)
        #expect(a.kamera.meldungsProtokoll().last == .koppelnAbgelehnt(a.regieSicht, .abgelaufen))
        #expect(a.regieBund.alle().isEmpty)
        #expect(a.kameraBund.alle().isEmpty)
    }

    @Test func codeGiltNurFuerEinKoppeln() async throws {
        let a = Aufbau()
        let code = try await a.koppeln()
        // Eine zweite Kamera mit demselben (schon verbrauchten) Code kommt nicht durch.
        let zweiteBund = SpeicherBund()
        let zweite = TestLeitung(netz: a.netz, rolle: .kamera, id: Kopplung.c, name: "iPhone 13 Pro Max",
                                 krypto: TestKrypto(seed: 33), bund: zweiteBund, uhr: a.uhr)
        try await zweite.suchen()
        try await zweite.koppeln(mit: a.regieSicht, code: code.ziffern, strecke: .befehle)
        #expect(zweite.meldungsProtokoll().last == .koppelnAbgelehnt(a.regieSicht, .abgelaufen))
        #expect(zweiteBund.alle().isEmpty)
    }

    @Test func ohneCodeOffenKommtKeinKoppeln() async throws {
        let a = Aufbau()
        try await a.regie.anzeigen(name: "iPhone 16 Pro")
        try await a.kamera.suchen()
        try await a.kamera.koppeln(mit: a.regieSicht, code: "482913", strecke: .befehle)
        #expect(a.kamera.meldungsProtokoll().last == .koppelnAbgelehnt(a.regieSicht, .keinCode))
    }

    @Test func lauscherSiehtWederCodeNochSchluessel() async throws {
        let a = Aufbau()
        let code = try await a.koppeln()
        let nachricht = Kopplung.beispiel(.hallo)
        try await a.kamera.senden(nachricht, an: a.regieSicht, strecke: .befehle)
        let gesamt = a.netz.mitgeschnittenGesamt
        #expect(gesamt.count > 0)
        #expect(!enthaelt(gesamt, Data(code.ziffern.utf8)))
        let schluessel = try #require(a.kameraBund.laden(fuer: Kopplung.regie)?.schluessel)
        #expect(!enthaelt(gesamt, schluessel))
        // Auch der Inhalt der Nachricht geht nicht im Klartext über die Leitung.
        #expect(!enthaelt(gesamt, Data("iPhone 18 Pro Max\"".utf8)))
        // Und keine Meldung nennt Code oder Schlüssel.
        let alleMeldungen = String(describing: a.kamera.meldungsProtokoll()) + String(describing: a.regie.meldungsProtokoll())
        #expect(!alleMeldungen.contains(code.ziffern))
        #expect(!String(describing: a.kameraBund.alle()).contains("Data"))
    }

    // MARK: Nachrichten

    @Test func jedeArtKommtUnveraendertAn() async throws {
        let a = Aufbau()
        try await a.koppeln()
        var gesendet: [Nachricht] = []
        for art in NachrichtArt.allCases {
            let n = Kopplung.beispiel(art)
            gesendet.append(n)
            try await a.kamera.senden(n, an: a.regieSicht, strecke: .befehle)
        }
        var angekommen: [Nachricht] = []
        for m in a.regie.meldungsProtokoll() {
            if case .nachricht(let von, let strecke, let n) = m {
                #expect(von == a.kameraSicht)
                #expect(strecke == .befehle)
                angekommen.append(n)
            }
        }
        #expect(angekommen == gesendet)
        // Und zurück.
        let antwort = Kopplung.beispiel(.zustand)
        try await a.regie.senden(antwort, an: a.kameraSicht, strecke: .befehle)
        #expect(gibt(a.kamera.meldungsProtokoll()) { $0 == .nachricht(a.regieSicht, .befehle, antwort) })
    }

    @Test func sendenOhneOffeneStreckeWirft() async throws {
        let a = Aufbau()
        try await a.koppeln()
        await #expect(throws: LeitungsFehler.nichtVerbunden) {
            try await a.kamera.senden(Kopplung.beispiel(.hallo), an: a.regieSicht, strecke: Strecke("gibt-es-nicht"))
        }
    }

    @Test func verfaelschtesPaketReisstDieLeitungAb() async throws {
        let a = Aufbau()
        try await a.koppeln()
        let vorher = zaehle(a.regie.meldungsProtokoll()) { istNachricht($0) }
        a.netz.verfaelscht = true
        try await a.kamera.senden(Kopplung.beispiel(.hallo), an: a.regieSicht, strecke: .befehle)
        a.netz.verfaelscht = false
        let regie = a.regie.meldungsProtokoll()
        #expect(zaehle(regie) { istNachricht($0) } == vorher)
        #expect(gibt(regie) { if case .fehler = $0 { return true } else { return false } })
        #expect(gibt(regie) { istAbriss($0) })
        #expect(!a.regie.istVerbunden(mit: a.kameraSicht))
    }

    @Test func wiederholtesPaketWirdNichtNochEinmalAngenommen() async throws {
        let a = Aufbau()
        try await a.koppeln()
        try await a.kamera.senden(Kopplung.beispiel(.hallo), an: a.regieSicht, strecke: .befehle)
        #expect(zaehle(a.regie.meldungsProtokoll()) { istNachricht($0) } == 1)
        a.netz.letztesWiederholen()
        #expect(zaehle(a.regie.meldungsProtokoll()) { istNachricht($0) } == 1)
        #expect(gibt(a.regie.meldungsProtokoll()) { istAbriss($0) })
    }

    // MARK: Abriss und Wiederfinden

    @Test func nachAbrissWirdOhneCodeWiedergefunden() async throws {
        let a = Aufbau()
        try await a.koppeln()
        a.uhr.vor(1_000)
        a.netz.abreissen()
        #expect(!a.kamera.istVerbunden(mit: a.regieSicht))
        let abrissZeit = a.uhr.jetztMs
        #expect(gibt(a.kamera.meldungsProtokoll()) { istAbriss($0) })
        #expect(gibt(a.regie.meldungsProtokoll()) { istAbriss($0) })
        a.uhr.vor(5_000)
        a.netz.wiederherstellen()
        #expect(a.kamera.istVerbunden(mit: a.regieSicht))
        #expect(a.regie.istVerbunden(mit: a.kameraSicht))
        let kamera = a.kamera.meldungsProtokoll()
        #expect(gibt(kamera) { istVerbunden($0, wiedergefunden: true) })
        // Dauer des Abrisses aus den Meldungen: 5 s.
        var abriss: Int?
        var wieder: Int?
        for m in kamera {
            if case .abriss(_, _, let z) = m { abriss = z }
            if case .verbunden(_, _, true, let z) = m { wieder = z }
        }
        #expect(abriss == abrissZeit)
        #expect((wieder ?? 0) - (abriss ?? 0) == 5_000)
        // Es braucht dafür keinen neuen Code, und die Regie hat keinen ausgegeben.
        #expect(a.regie.koppelTor.stand() == .abgelaufen)
        // Nachrichten gehen wieder.
        let n = Kopplung.beispiel(.zustand)
        try await a.kamera.senden(n, an: a.regieSicht, strecke: .befehle)
        #expect(gibt(a.regie.meldungsProtokoll()) { $0 == .nachricht(a.kameraSicht, .befehle, n) })
    }

    @Test func solangeDasNetzWegIstGibtEsKeinWiederfinden() async throws {
        let a = Aufbau()
        try await a.koppeln()
        a.netz.abreissen()
        await #expect(throws: LeitungsFehler.nichtGefunden) {
            try await a.kamera.verbinden(mit: a.regieSicht, strecke: .befehle)
        }
        #expect(!a.kamera.istVerbunden(mit: a.regieSicht))
        a.netz.wiederherstellen()
        #expect(a.kamera.istVerbunden(mit: a.regieSicht))
    }

    @Test func getrennteStreckeWirdNichtVonSelbstWiederaufgebaut() async throws {
        let a = Aufbau()
        try await a.koppeln()
        await a.kamera.trennen(a.regieSicht, strecke: .befehle)
        #expect(!a.kamera.istVerbunden(mit: a.regieSicht))
        a.netz.abreissen()
        a.netz.wiederherstellen()
        #expect(!a.kamera.istVerbunden(mit: a.regieSicht))
        // Von Hand geht es ohne Code.
        try await a.kamera.verbinden(mit: a.regieSicht, strecke: .befehle)
        #expect(a.kamera.istVerbunden(mit: a.regieSicht))
    }

    @Test func ungekoppeltesGeraetLaesstSichNichtWiederfinden() async throws {
        let a = Aufbau()
        try await a.regie.anzeigen(name: "iPhone 16 Pro")
        try await a.kamera.suchen()
        await #expect(throws: LeitungsFehler.keinSchluessel) {
            try await a.kamera.verbinden(mit: a.regieSicht, strecke: .befehle)
        }
    }

    @Test func hatDieRegieVergessenMeldetDieKameraUnbekannt() async throws {
        let a = Aufbau()
        try await a.koppeln()
        await a.regie.vergessen(a.kameraSicht)
        #expect(a.regieBund.alle().isEmpty)
        #expect(!a.regie.istVerbunden(mit: a.kameraSicht))
        try await a.kamera.verbinden(mit: a.regieSicht, strecke: .befehle)
        #expect(a.kamera.meldungsProtokoll().last == .koppelnAbgelehnt(a.regieSicht, .unbekannt))
        #expect(!a.kamera.istVerbunden(mit: a.regieSicht))
    }

    @Test func falscherSchluesselKommtNichtDurch() async throws {
        let a = Aufbau()
        try await a.regie.anzeigen(name: "iPhone 16 Pro")
        try await a.kamera.suchen()
        a.regieBund.speichern(GespeicherteKopplung(id: Kopplung.b, name: "iPhone 18 Pro Max",
                                                   schluessel: Data(repeating: 7, count: 32)))
        a.kameraBund.speichern(GespeicherteKopplung(id: Kopplung.regie, name: "iPhone 16 Pro",
                                                    schluessel: Data(repeating: 9, count: 32)))
        try await a.kamera.verbinden(mit: a.regieSicht, strecke: .befehle)
        #expect(!a.kamera.istVerbunden(mit: a.regieSicht))
        #expect(!a.regie.istVerbunden(mit: a.kameraSicht))
        #expect(!gibt(a.kamera.meldungsProtokoll()) { if case .verbunden = $0 { return true } else { return false } })
        #expect(!gibt(a.regie.meldungsProtokoll()) { if case .verbunden = $0 { return true } else { return false } })
    }

    // MARK: Vergessen

    @Test func vergessenLoeschtDenSchluessel() async throws {
        let a = Aufbau()
        try await a.koppeln()
        #expect(await a.kamera.gekoppelte() == [a.regieSicht])
        await a.kamera.vergessen(a.regieSicht)
        #expect(a.kameraBund.laden(fuer: Kopplung.regie) == nil)
        #expect(await a.kamera.gekoppelte().isEmpty)
        #expect(gibt(a.kamera.meldungsProtokoll()) { $0 == .vergessen(a.regieSicht) })
        #expect(!a.kamera.istVerbunden(mit: a.regieSicht))
        await #expect(throws: LeitungsFehler.keinSchluessel) {
            try await a.kamera.verbinden(mit: a.regieSicht, strecke: .befehle)
        }
        // Nach dem Vergessen hilft nur neues Koppeln mit neuem Code.
        let neu = try await a.regie.neuerCode()
        try await a.kamera.koppeln(mit: a.regieSicht, code: neu.ziffern, strecke: .befehle)
        #expect(a.kamera.istVerbunden(mit: a.regieSicht))
    }

    // MARK: Mehrere Strecken

    @Test func zweiteStreckeBrauchtKeinNeuesKoppeln() async throws {
        let a = Aufbau()
        try await a.koppeln()
        let zweite = Strecke("test-zweite")
        try await a.kamera.verbinden(mit: a.regieSicht, strecke: zweite)
        #expect(a.kamera.istVerbunden(mit: a.regieSicht, strecke: .befehle))
        #expect(a.kamera.istVerbunden(mit: a.regieSicht, strecke: zweite))
        #expect(a.regie.istVerbunden(mit: a.kameraSicht, strecke: zweite))
        #expect(gibt(a.regie.meldungsProtokoll()) { istVerbunden($0, wiedergefunden: true, strecke: zweite) })
        // Je Strecke ein eigener Weg: Nachrichten kommen mit ihrer Strecke an.
        let eins = Kopplung.beispiel(.zustand)
        let zwei = Kopplung.beispiel(.hallo)
        try await a.kamera.senden(eins, an: a.regieSicht, strecke: .befehle)
        try await a.kamera.senden(zwei, an: a.regieSicht, strecke: zweite)
        let regie = a.regie.meldungsProtokoll()
        #expect(gibt(regie) { $0 == .nachricht(a.kameraSicht, .befehle, eins) })
        #expect(gibt(regie) { $0 == .nachricht(a.kameraSicht, zweite, zwei) })
        // Reißt nur die zweite Strecke ab (hier: geschlossen), bleibt die erste offen.
        await a.kamera.trennen(a.regieSicht, strecke: zweite)
        #expect(a.kamera.istVerbunden(mit: a.regieSicht, strecke: .befehle))
        #expect(!a.kamera.istVerbunden(mit: a.regieSicht, strecke: zweite))
        #expect(a.regie.istVerbunden(mit: a.kameraSicht, strecke: .befehle))
        // Es wurde kein zweiter Schlüssel angelegt.
        #expect(a.kameraBund.alle().count == 1)
        #expect(a.regieBund.alle().count == 1)
    }

    @Test func beideStreckenKommenNachAbrissWieder() async throws {
        let a = Aufbau()
        try await a.koppeln()
        let zweite = Strecke("test-zweite")
        try await a.kamera.verbinden(mit: a.regieSicht, strecke: zweite)
        a.netz.abreissen()
        a.netz.wiederherstellen()
        #expect(a.kamera.istVerbunden(mit: a.regieSicht, strecke: .befehle))
        #expect(a.kamera.istVerbunden(mit: a.regieSicht, strecke: zweite))
    }

    // MARK: Rollen

    @Test func jedeRolleDarfNurIhrEigenes() async throws {
        let a = Aufbau()
        await #expect(throws: LeitungsFehler.falscheRolle) { try await a.regie.suchen() }
        await #expect(throws: LeitungsFehler.falscheRolle) { try await a.kamera.anzeigen(name: "x") }
        await #expect(throws: LeitungsFehler.falscheRolle) { _ = try await a.kamera.neuerCode() }
        await #expect(throws: LeitungsFehler.nichtGefunden) {
            try await a.kamera.koppeln(mit: a.regieSicht, code: "482913", strecke: .befehle)
        }
    }

    @Test func stoppenMachtDieRegieUnsichtbar() async throws {
        let a = Aufbau()
        try await a.koppeln()
        await a.regie.stoppen()
        #expect(!a.regie.istVerbunden(mit: a.kameraSicht))
        #expect(gibt(a.kamera.meldungsProtokoll()) { istAbriss($0) })
        await #expect(throws: LeitungsFehler.nichtGefunden) {
            try await a.kamera.verbinden(mit: a.regieSicht, strecke: .befehle)
        }
    }
}

/// Die Regeln des Tors allein (ohne Leitung), mit eigener Uhr.
@Suite("Koppel-Tor")
struct KoppelTorTests {
    private func tor(_ uhr: TestLeitungsUhr) -> KoppelTor {
        KoppelTor(krypto: TestKrypto(seed: 5), jetztMs: { uhr.jetztMs })
    }

    @Test func ohneCodeIstNichtsOffen() {
        let t = tor(TestLeitungsUhr())
        #expect(t.stand() == .keinCode)
        let r = t.versuch { _ in true }
        #expect(r == .keinCode)
    }

    @Test func fuenfterFalscherVersuchSperrtUndEinRichtigerHilftDanachNicht() {
        let t = tor(TestLeitungsUhr())
        _ = t.neuerCode()
        for _ in 0..<4 {
            let r = t.versuch { _ in false }
            #expect(r == .falsch)
        }
        let fuenfter = t.versuch { _ in false }
        #expect(fuenfter == .jetztGesperrt)
        var aufrufe = 0
        let danach = t.versuch { _ in
            aufrufe += 1
            return true
        }
        #expect(danach == .gesperrt)
        #expect(aufrufe == 0)
        #expect(t.stand() == .gesperrt)
        #expect(t.bereit() == .gesperrt)
    }

    @Test func richtigerVersuchVerbrauchtDenCode() {
        let t = tor(TestLeitungsUhr())
        let code = t.neuerCode()
        var gesehen = ""
        let erster = t.versuch { c in
            gesehen = c
            return true
        }
        #expect(erster == .richtig)
        #expect(gesehen == code.ziffern)
        let zweiter = t.versuch { _ in true }
        #expect(zweiter == .abgelaufen)
    }

    @Test func neuerCodeMachtDenAltenUngueltigUndZaehltNeu() {
        let t = tor(TestLeitungsUhr())
        _ = t.neuerCode()
        _ = t.versuch { _ in false }
        #expect(t.falscheVersuche == 1)
        let zweiter = t.neuerCode()
        #expect(t.falscheVersuche == 0)
        var gesehen = ""
        _ = t.versuch { c in
            gesehen = c
            return false
        }
        #expect(gesehen == zweiter.ziffern)
    }

    @Test func ablaufGenauNachZweiMinuten() {
        let uhr = TestLeitungsUhr()
        let t = tor(uhr)
        _ = t.neuerCode()
        uhr.vor(KoppelTor.gueltigMs - 1)
        #expect(t.bereit() == .richtig)
        uhr.vor(1)
        #expect(t.bereit() == .abgelaufen)
        let r = t.versuch { _ in true }
        #expect(r == .abgelaufen)
        // Abgelaufene Versuche zählen nicht als falsch.
        #expect(t.falscheVersuche == 0)
    }

    @Test func ziffernSindImmerSechsUndFastNieGleich() {
        let krypto = TestKrypto(seed: 77)
        var gesehen = Set<String>()
        for _ in 0..<200 {
            let z = KoppelTor.ziffernAusZufall(krypto)
            #expect(KoppelCode.istGueltig(z))
            gesehen.insert(z)
        }
        #expect(gesehen.count > 190)
    }
}
