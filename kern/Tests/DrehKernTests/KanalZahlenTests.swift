import Foundation
import Testing
@testable import DrehKern

/// Auftrag VK5: Zahlen je Kanal (`schema/kanal_zahlen.schema.json`), fehlende Werte als „–“, „Gesamt“ als Summe der Plattformen.
/// Alles erfunden. Feste Erwartungswerte: Nathan hat YouTube mit 7 Tagen Aufrufe (zusammen 13.640) und Instagram ohne Tageswerte.
enum KanalZahlenBau {
    static let heute = Kalendertag(jahr: 2026, monat: 12, tag: 10)
    static let nathanId = Kennung(text: "dc6c5a96-6953-49fa-af3e-eef09a3913ed")!
    static let zweiterId = Kennung(text: "7b1e0c1a-2d64-4c0e-9a55-3f5d8c1b9a10")!

    static var beispielDatei: URL {
        Beispiele.ordner
            .deletingLastPathComponent()
            .appendingPathComponent("kanal_zahlen")
            .appendingPathComponent("nathan.json")
    }

    /// Das Beispiel `beispiele/kanal_zahlen/nathan.json`.
    static func nathan() throws -> KanalZahlen {
        try Kodierung.lesen(KanalZahlen.self, aus: Data(contentsOf: beispielDatei))
    }

    /// Aufrufe je Tag bis heute, der älteste Tag zuerst (der letzte Wert ist heute).
    static func tage(_ werte: [Int]) -> [TagesAufrufe] {
        var liste: [TagesAufrufe] = []
        for (index, wert) in werte.enumerated() {
            liste.append(TagesAufrufe(tag: heute.plus(tage: index - (werte.count - 1)), aufrufe: wert))
        }
        return liste
    }

    static func stand(_ text: String = "2026-12-10T12:00:00.000Z") -> Zeitpunkt { Zeitpunkt(text: text)! }

    /// Ein anderer Kanal mit nur TikTok: 7 Tage zu je 100 Aufrufe (zusammen 700).
    static func zweiterKanal() -> KanalZahlen {
        KanalZahlen(
            kanalId: zweiterId, stand: stand(),
            plattformen: [
                PlattformZahlen(
                    plattform: .tiktok, follower: FollowerWert(anzahl: 500, zuwachs7Tage: 5),
                    aufrufeTage: tage([100, 100, 100, 100, 100, 100, 100]))
            ])
    }

    static func json(kanalId: String? = "dc6c5a96-6953-49fa-af3e-eef09a3913ed", plattformen: String) -> String {
        let kennung = kanalId.map { "\"kanal_id\": \"\($0)\"," } ?? ""
        return "{ \(kennung) \"stand\": \"2026-12-10T12:00:00.000Z\", \"plattformen\": [\(plattformen)] }"
    }
}

@Suite("VK5: Zahlen je Kanal, „–“ statt 0, Gesamt = Summe der Plattformen")
struct KanalZahlenTests {
    static let heute = KanalZahlenBau.heute

    // MARK: Das Format

    @Test("Das Beispiel liest sich: Nathan, YouTube mit 7 Tagen Aufrufe, Instagram ohne Tageswerte")
    func beispielLiest() throws {
        let zahlen = try KanalZahlenBau.nathan()
        #expect(zahlen.kanalId == KanalZahlenBau.nathanId)
        #expect(zahlen.stand == KanalZahlenBau.stand())
        #expect(zahlen.plattformen.map(\.plattform) == [.youtube, .instagram])

        let youtube = zahlen.plattformen[0]
        #expect(youtube.follower == FollowerWert(anzahl: 12_400, zuwachs7Tage: 120))
        #expect(youtube.aufrufeTage?.count == 7)
        #expect(youtube.aufrufeTage?.map(\.aufrufe) == [1500, 1700, 1900, 2100, 2000, 2200, 2240])
        #expect(youtube.aufrufeTage?.first?.tag == Kalendertag(jahr: 2026, monat: 12, tag: 4))
        #expect(youtube.aufrufeTage?.last?.tag == Self.heute)
        #expect(youtube.followerTage?.map(\.follower) == [12_280, 12_400])

        let instagram = zahlen.plattformen[1]
        #expect(instagram.follower == FollowerWert(anzahl: 8_900, zuwachs7Tage: 64))
        #expect(instagram.aufrufeTage == nil)
        #expect(instagram.followerTage == nil)
    }

    @Test("Schreiben und wieder lesen ergibt dasselbe; was fehlt, steht nicht in der Datei (nie null)")
    func rundlauf() throws {
        let zahlen = try KanalZahlenBau.nathan()
        let daten = try Kodierung.schreiben(zahlen)
        #expect(try Kodierung.lesen(KanalZahlen.self, aus: daten) == zahlen)
        let text = String(decoding: daten, as: UTF8.self)
        #expect(text.contains("\"kanal_id\""))
        #expect(text.contains("\"zuwachs_7_tage\""))
        #expect(text.contains("\"aufrufe_tage\""))
        #expect(!text.contains("null"))
        // Instagram hat keine Tageswerte: genau ein „aufrufe_tage“ in der Datei (das von YouTube).
        #expect(text.components(separatedBy: "\"aufrufe_tage\"").count == 2)
    }

    @Test("Eine Datei mit fehlendem Pflichtfeld wird abgelehnt")
    func fehlendeFelderAbgelehnt() {
        // ohne kanal_id
        let ohneKanal = KanalZahlenBau.json(kanalId: nil, plattformen: #"{ "plattform": "youtube" }"#)
        #expect(throws: DecodingError.self) { try Kodierung.lesen(KanalZahlen.self, aus: Data(ohneKanal.utf8)) }
        // Follower ohne Anzahl
        let ohneAnzahl = KanalZahlenBau.json(
            plattformen: #"{ "plattform": "youtube", "follower": { "zuwachs_7_tage": 120 } }"#)
        #expect(throws: DecodingError.self) { try Kodierung.lesen(KanalZahlen.self, aus: Data(ohneAnzahl.utf8)) }
        // ein Tag ohne Aufrufe
        let ohneAufrufe = KanalZahlenBau.json(
            plattformen: #"{ "plattform": "instagram", "aufrufe_tage": [ { "tag": "2026-12-10" } ] }"#)
        #expect(throws: DecodingError.self) { try Kodierung.lesen(KanalZahlen.self, aus: Data(ohneAufrufe.utf8)) }
        // unbekannte Plattform
        let unbekannt = KanalZahlenBau.json(plattformen: #"{ "plattform": "twitter", "follower": { "anzahl": 10 } }"#)
        #expect(throws: DecodingError.self) { try Kodierung.lesen(KanalZahlen.self, aus: Data(unbekannt.utf8)) }
        // ohne Plattformen-Liste
        let ohneListe = #"{ "kanal_id": "dc6c5a96-6953-49fa-af3e-eef09a3913ed", "stand": "2026-12-10T12:00:00.000Z" }"#
        #expect(throws: DecodingError.self) { try Kodierung.lesen(KanalZahlen.self, aus: Data(ohneListe.utf8)) }
    }

    @Test("Eine Plattform nur mit Namen ist gültig: sie steht in der Auswahl, zeigt aber „–“")
    func plattformOhneZahlen() throws {
        let text = KanalZahlenBau.json(plattformen: #"{ "plattform": "tiktok" }"#)
        let zahlen = try Kodierung.lesen(KanalZahlen.self, aus: Data(text.utf8))
        #expect(zahlen.plattformen == [PlattformZahlen(plattform: .tiktok)])
        let uebersicht = zahlen.uebersicht
        #expect(uebersicht.auswahlOptionen == [.gesamt, .plattform(.tiktok)])
        let sicht = Uebersicht.sicht(uebersicht, auswahl: .plattform(.tiktok), heute: Self.heute)
        #expect(sicht.followerText == "–")
        #expect(sicht.aufrufeKurzText == "–")
        #expect(sicht.durchschnittText == "Ø –")
        #expect(!sicht.hatAufrufe)
    }

    // MARK: Von KanalZahlen zu UebersichtZahlen

    @Test("UebersichtZahlen aus den Kanal-Zahlen: Plattformen in fester Reihenfolge, keine eigene Gesamt-Liste")
    func uebersichtAusKanalZahlen() throws {
        // Die Antwort darf die Plattformen in beliebiger Reihenfolge nennen.
        var zahlen = try KanalZahlenBau.nathan()
        zahlen.plattformen.reverse()
        let uebersicht = zahlen.uebersicht
        #expect(uebersicht.follower.map(\.plattform) == [.youtube, .instagram])
        #expect(uebersicht.follower.map(\.follower) == [12_400, 8_900])
        #expect(uebersicht.follower.map(\.zuwachs) == [120, 64])
        #expect(uebersicht.tage.isEmpty)
        #expect(uebersicht.plattformTage.map(\.plattform) == [.youtube, .instagram])
        #expect(uebersicht.plattformTage[0].tage.count == 7)
        #expect(uebersicht.plattformTage[1].tage.isEmpty)
        #expect(uebersicht.followerTage.map(\.plattform) == [.youtube])
        #expect(uebersicht.auswahlOptionen == [.gesamt, .plattform(.youtube), .plattform(.instagram)])
    }

    @Test("Nennt die Antwort eine Plattform zweimal, zählt der letzte Eintrag")
    func doppelteEintraege() {
        let zahlen = KanalZahlen(
            kanalId: KanalZahlenBau.nathanId, stand: KanalZahlenBau.stand(),
            plattformen: [
                PlattformZahlen(plattform: .youtube, follower: FollowerWert(anzahl: 1)),
                PlattformZahlen(plattform: .youtube, follower: FollowerWert(anzahl: 2)),
            ])
        #expect(zahlen.uebersicht.follower.map(\.follower) == [2])
    }

    // MARK: Fehlende Werte als „–“

    @Test("Instagram ohne Tageswerte: Aufrufe „–“ und „Ø –“, nicht „0“; die Follower sind da")
    func instagramOhneTageswerte() throws {
        let uebersicht = try KanalZahlenBau.nathan().uebersicht
        let sicht = Uebersicht.sicht(uebersicht, auswahl: .plattform(.instagram), heute: Self.heute)
        #expect(sicht.auswahl == .plattform(.instagram))
        #expect(!sicht.hatAufrufe)
        #expect(sicht.aufrufeKurzText == "–")
        #expect(sicht.durchschnittText == "Ø –")
        #expect(sicht.woche.summeText == "–")
        #expect(sicht.woche.summe == 0)
        #expect(sicht.woche.saeulen.count == 7)
        #expect(sicht.woche.saeulen.allSatisfy { $0.aufrufeText == "–" })
        #expect(sicht.woche.saeulen.allSatisfy { $0.anteilPromille == 0 })
        #expect(sicht.aufrufeZeile == "in 7 Tagen")
        #expect(sicht.followerText == ZahlenText.kurz(8_900))
        #expect(sicht.zuwachsText == "+64")
        #expect(sicht.followerZeile == "+64 in 7 Tagen")
        #expect(sicht.vergleich.isEmpty)
    }

    @Test("Echte Nullen bleiben „0“: Tageswerte, die 0 sind, sind keine fehlenden Werte")
    func echteNullen() {
        let zahlen = KanalZahlen(
            kanalId: KanalZahlenBau.nathanId, stand: KanalZahlenBau.stand(),
            plattformen: [PlattformZahlen(plattform: .tiktok, aufrufeTage: KanalZahlenBau.tage([0, 0, 0]))])
        let sicht = Uebersicht.sicht(zahlen.uebersicht, auswahl: .plattform(.tiktok), heute: Self.heute)
        #expect(sicht.hatAufrufe)
        #expect(sicht.aufrufeKurzText == "0")
        #expect(sicht.woche.summeText == "0")
        #expect(sicht.durchschnittText == "Ø 0 am Tag")
    }

    @Test("Eine leere Tage-Liste gilt wie keine Tageswerte")
    func leereListe() {
        let zahlen = KanalZahlen(
            kanalId: KanalZahlenBau.nathanId, stand: KanalZahlenBau.stand(),
            plattformen: [PlattformZahlen(plattform: .youtube, follower: FollowerWert(anzahl: 100), aufrufeTage: [])])
        let sicht = Uebersicht.sicht(zahlen.uebersicht, auswahl: .gesamt, heute: Self.heute)
        #expect(!sicht.hatAufrufe)
        #expect(sicht.aufrufeKurzText == "–")
        #expect(sicht.durchschnittText == "Ø –")
    }

    @Test("Ohne irgendwelche Zahlen zeigt „Gesamt“ überall „–“")
    func ganzOhneZahlen() {
        let sicht = Uebersicht.sicht(UebersichtZahlen(), auswahl: .gesamt, heute: Self.heute)
        #expect(!sicht.hatAufrufe)
        #expect(sicht.followerText == "–")
        #expect(sicht.aufrufeKurzText == "–")
        #expect(sicht.woche.summeText == "–")
        #expect(sicht.durchschnittText == "Ø –")
        #expect(sicht.vergleich.isEmpty)
    }

    @Test("Im Vergleich der Plattformen zeigt die Plattform ohne Tageswerte „–“ und steht ganz unten")
    func vergleichMitLuecke() throws {
        let sicht = Uebersicht.sicht(try KanalZahlenBau.nathan().uebersicht, auswahl: .gesamt, heute: Self.heute)
        #expect(sicht.vergleich.map(\.plattform) == [.youtube, .instagram])
        let youtube = sicht.vergleich[0]
        #expect(youtube.hatAufrufe)
        #expect(youtube.aufrufe == 13_640)
        #expect(youtube.aufrufeText == ZahlenText.kurz(13_640))
        #expect(youtube.anteilPromille == 1000)
        let instagram = sicht.vergleich[1]
        #expect(!instagram.hatAufrufe)
        #expect(instagram.aufrufeText == "–")
        #expect(instagram.anteilPromille == 0)
        #expect(instagram.hatFollower)
        #expect(instagram.followerText == ZahlenText.kurz(8_900))
    }

    @Test("Eine Plattform ohne Follower zeigt im Vergleich „–“")
    func vergleichOhneFollower() {
        let zahlen = KanalZahlen(
            kanalId: KanalZahlenBau.nathanId, stand: KanalZahlenBau.stand(),
            plattformen: [PlattformZahlen(plattform: .pinterest, aufrufeTage: KanalZahlenBau.tage([10, 20]))])
        let sicht = Uebersicht.sicht(zahlen.uebersicht, auswahl: .gesamt, heute: Self.heute)
        #expect(sicht.vergleich.count == 1)
        #expect(!sicht.vergleich[0].hatFollower)
        #expect(sicht.vergleich[0].followerText == "–")
        #expect(sicht.vergleich[0].aufrufeText == "30")
        #expect(sicht.followerText == "–")
    }

    @Test("Der Verlauf: ohne Tageswerte „–“ in Summe, Durchschnitt und Punkten; mit Tageswerten wie bisher")
    func verlaufMitLuecke() throws {
        let uebersicht = try KanalZahlenBau.nathan().uebersicht
        let instagram = Uebersicht.verlauf(uebersicht, auswahl: .plattform(.instagram), zeitraum: .tage7, heute: Self.heute)
        #expect(instagram.punkte.count == 7)
        #expect(!instagram.hatAufrufe)
        #expect(instagram.aufrufeSummeText == "–")
        #expect(instagram.aufrufeSchnittText == "Ø –")
        #expect(instagram.punkte.allSatisfy { $0.aufrufeText == "–" })
        #expect(!instagram.hatFollower)

        let gesamt = Uebersicht.verlauf(uebersicht, auswahl: .gesamt, zeitraum: .tage7, heute: Self.heute)
        #expect(gesamt.hatAufrufe)
        #expect(gesamt.aufrufeSummeText == "13.640")
        #expect(gesamt.punkte.map(\.aufrufe) == [1500, 1700, 1900, 2100, 2000, 2200, 2240])
        #expect(gesamt.hatFollower)
    }

    // MARK: Gesamt ist die Summe der Plattformen

    @Test("Nathan: „Gesamt“ zeigt 13.640 und ist genau YouTube, weil nur YouTube Tageswerte hat")
    func gesamtGleichEinzigerPlattform() throws {
        let uebersicht = try KanalZahlenBau.nathan().uebersicht
        let gesamt = Uebersicht.sicht(uebersicht, auswahl: .gesamt, heute: Self.heute)
        let youtube = Uebersicht.sicht(uebersicht, auswahl: .plattform(.youtube), heute: Self.heute)
        #expect(gesamt.hatAufrufe)
        #expect(gesamt.woche.summe == 13_640)
        #expect(gesamt.woche.summeText == "13.640")
        #expect(gesamt.aufrufeKurzText == ZahlenText.kurz(13_640))
        #expect(gesamt.durchschnittText == "Ø 1.949 am Tag")
        #expect(gesamt.woche == youtube.woche)
        #expect(gesamt.aufrufeKurzText == youtube.aufrufeKurzText)
        #expect(gesamt.durchschnittText == youtube.durchschnittText)
        #expect(gesamt.followerText == ZahlenText.kurz(12_400 + 8_900))
        #expect(gesamt.zuwachsText == "+184")
    }

    @Test("Mit zwei Plattformen ist „Gesamt“ die Summe, auch wenn eine alte Gesamt-Liste etwas anderes sagt")
    func gesamtIstSumme() {
        let youtube = KanalZahlenBau.tage([100, 200, 300, 400, 500, 600, 700])
        let instagram = KanalZahlenBau.tage([10, 20, 30, 40, 50, 60, 70])
        let zahlen = UebersichtZahlen(
            follower: [],
            tage: KanalZahlenBau.tage([999_999]),
            plattformTage: [
                PlattformAufrufe(plattform: .youtube, tage: youtube),
                PlattformAufrufe(plattform: .instagram, tage: instagram),
            ])
        let sicht = Uebersicht.sicht(zahlen, auswahl: .gesamt, heute: Self.heute)
        #expect(sicht.woche.summe == 3_080)
        #expect(sicht.woche.summeText == "3.080")
        #expect(sicht.woche.saeulen.map(\.aufrufe) == [110, 220, 330, 440, 550, 660, 770])
        #expect(sicht.durchschnittText == "Ø 440 am Tag")
        // dieselbe Summe im Verlauf
        let verlauf = Uebersicht.verlauf(zahlen, auswahl: .gesamt, zeitraum: .tage7, heute: Self.heute)
        #expect(verlauf.aufrufeSummeText == "3.080")
        #expect(verlauf.punkte.map(\.aufrufe) == [110, 220, 330, 440, 550, 660, 770])
        // und die Plattformen einzeln
        let nurYoutube = Uebersicht.sicht(zahlen, auswahl: .plattform(.youtube), heute: Self.heute)
        let nurInstagram = Uebersicht.sicht(zahlen, auswahl: .plattform(.instagram), heute: Self.heute)
        #expect(nurYoutube.woche.summe == 2_800)
        #expect(nurInstagram.woche.summe == 280)
        #expect(nurYoutube.woche.summe + nurInstagram.woche.summe == sicht.woche.summe)
    }

    @Test("Nur die alte Gesamt-Liste da (keine Zahlen je Plattform): „Gesamt“ nimmt sie, wie bisher")
    func alteGesamtListe() {
        let zahlen = UebersichtZahlen(tage: KanalZahlenBau.tage([5, 5]), plattformTage: [PlattformAufrufe(plattform: .youtube, tage: [])])
        let sicht = Uebersicht.sicht(zahlen, auswahl: .gesamt, heute: Self.heute)
        #expect(sicht.hatAufrufe)
        #expect(sicht.woche.summe == 10)
        #expect(Uebersicht.sicht(zahlen, auswahl: .plattform(.youtube), heute: Self.heute).hatAufrufe == false)
    }

    // MARK: Zwei Kanäle bleiben getrennt

    @Test("Der Abgleich holt die Zahlen je Kanal und legt sie je Kanal ab; ein zweiter Kanal erscheint nicht in der Sicht von Nathan")
    func zweiKanaeleGetrennt() async throws {
        let nathan = try KanalZahlenBau.nathan()
        let zweiter = KanalZahlenBau.zweiterKanal()
        let server = TestServer(uhr: AbgleichHilfe.uhr)
        await server.kanalZahlenEinspielen(nathan)
        await server.kanalZahlenEinspielen(zweiter)
        let geraet = try await AbgleichHilfe.geraet(server)

        // Vor dem Holen liegt nichts da; die Sicht zeigt „–“.
        #expect(try await geraet.dienst.kanalZahlen(kanal: KanalZahlenBau.nathanId) == nil)
        let leer = try await geraet.dienst.uebersicht(kanal: KanalZahlenBau.nathanId)
        #expect(leer == UebersichtZahlen())
        #expect(Uebersicht.sicht(leer, auswahl: .gesamt, heute: Self.heute).aufrufeKurzText == "–")

        // Nathan holen.
        let geholt = try await geraet.dienst.kanalZahlenHolen(kanal: KanalZahlenBau.nathanId)
        #expect(geholt == nathan)
        #expect(try await geraet.dienst.kanalZahlen(kanal: KanalZahlenBau.nathanId) == nathan)
        #expect(try await geraet.dienst.kanalZahlen(kanal: KanalZahlenBau.zweiterId) == nil)
        let nathansZahlen = try await geraet.dienst.uebersicht(kanal: KanalZahlenBau.nathanId)
        let nathansSicht = Uebersicht.sicht(nathansZahlen, auswahl: .gesamt, heute: Self.heute)
        #expect(nathansSicht.woche.summeText == "13.640")
        #expect(nathansZahlen.auswahlOptionen == [.gesamt, .plattform(.youtube), .plattform(.instagram)])

        // Den zweiten Kanal holen: seine Zahlen liegen daneben, nicht darin.
        _ = try await geraet.dienst.kanalZahlenHolen(kanal: KanalZahlenBau.zweiterId)
        let zweitesZahlen = try await geraet.dienst.uebersicht(kanal: KanalZahlenBau.zweiterId)
        let zweitesSicht = Uebersicht.sicht(zweitesZahlen, auswahl: .gesamt, heute: Self.heute)
        #expect(zweitesSicht.woche.summe == 700)
        #expect(zweitesZahlen.auswahlOptionen == [.gesamt, .plattform(.tiktok)])
        let nathanNochmal = try await geraet.dienst.uebersicht(kanal: KanalZahlenBau.nathanId)
        #expect(nathanNochmal == nathansZahlen)
        #expect(Uebersicht.sicht(nathanNochmal, auswahl: .gesamt, heute: Self.heute).woche.summe == 13_640)
        // Eine Plattform des anderen Kanals gibt es bei Nathan nicht: die Auswahl fällt auf „Gesamt“ zurück.
        #expect(Uebersicht.sicht(nathanNochmal, auswahl: .plattform(.tiktok), heute: Self.heute).auswahl == .gesamt)

        let protokoll = await geraet.netz.protokoll
        #expect(protokoll.contains("GET /kanaele/\(KanalZahlenBau.nathanId.text)/zahlen"))
        #expect(protokoll.contains("GET /kanaele/\(KanalZahlenBau.zweiterId.text)/zahlen"))
    }

    @Test("Die Zahlen überstehen einen Neustart der App (anderer Dienst, derselbe Speicher)")
    func neustart() async throws {
        let nathan = try KanalZahlenBau.nathan()
        let server = TestServer(uhr: AbgleichHilfe.uhr)
        await server.kanalZahlenEinspielen(nathan)
        let geraet = try await AbgleichHilfe.geraet(server)
        _ = try await geraet.dienst.kanalZahlenHolen(kanal: KanalZahlenBau.nathanId)
        let neuerDienst = try AbgleichDienst(speicher: geraet.speicher, netz: geraet.netz, uhr: AbgleichHilfe.uhr)
        #expect(try await neuerDienst.kanalZahlen(kanal: KanalZahlenBau.nathanId) == nathan)
        #expect(try await neuerDienst.uebersicht(kanal: KanalZahlenBau.nathanId) == nathan.uebersicht)
    }

    @Test("Kein Netz und unbekannter Kanal: der Fehler kommt an, was auf dem Gerät liegt, bleibt")
    func fehlerFaelle() async throws {
        let nathan = try KanalZahlenBau.nathan()
        let server = TestServer(uhr: AbgleichHilfe.uhr)
        await server.kanalZahlenEinspielen(nathan)
        let geraet = try await AbgleichHilfe.geraet(server)
        _ = try await geraet.dienst.kanalZahlenHolen(kanal: KanalZahlenBau.nathanId)

        // Den Kanal kennt der Server nicht: 404.
        do {
            _ = try await geraet.dienst.kanalZahlenHolen(kanal: KanalZahlenBau.zweiterId)
            Issue.record("Der Server kennt keine Zahlen des zweiten Kanals, das hätte scheitern müssen.")
        } catch let fehler as NetzFehler {
            #expect(fehler == .abgelehnt(status: 404, text: "Zahlen nicht gefunden."))
        }

        // Kein Netz.
        await geraet.netz.netzAus()
        do {
            _ = try await geraet.dienst.kanalZahlenHolen(kanal: KanalZahlenBau.nathanId)
            Issue.record("Ohne Netz hätte das scheitern müssen.")
        } catch let fehler as NetzFehler {
            #expect(fehler == .keinNetz("Flugmodus"))
        }
        #expect(try await geraet.dienst.kanalZahlen(kanal: KanalZahlenBau.nathanId) == nathan)
    }

    @Test("Zahlen eines anderen Kanals als gefragt werden abgelehnt und nicht abgelegt")
    func falscherKanal() async throws {
        // Der Server antwortet auf die Frage nach Nathan mit den Zahlen des zweiten Kanals.
        let fremd = try Kodierung.schreiben(KanalZahlenBau.zweiterKanal())
        let transport = FesterTransport([(200, String(decoding: fremd, as: UTF8.self))])
        let netz = ServerNetz(adresse: URL(string: "http://127.0.0.1:8787")!, sitzung: TokenImSpeicher("abc"), transport: transport)
        let speicher = SpeicherImArbeitsspeicher()
        let dienst = try AbgleichDienst(speicher: speicher, netz: netz, uhr: AbgleichHilfe.uhr)
        do {
            _ = try await dienst.kanalZahlenHolen(kanal: KanalZahlenBau.nathanId)
            Issue.record("Zahlen eines anderen Kanals hätten abgelehnt werden müssen.")
        } catch let fehler as NetzFehler {
            #expect(fehler == .antwortUnlesbar("Zahlen gehören zu einem anderen Kanal."))
        }
        #expect(try speicher.kanalZahlenLesen(kanal: KanalZahlenBau.nathanId) == nil)
        #expect(try speicher.kanalZahlenLesen(kanal: KanalZahlenBau.zweiterId) == nil)
    }

    // MARK: Der echte Weg

    @Test("ServerNetz fragt GET /api/v1/kanaele/<id>/zahlen mit dem Token und liest die Antwort")
    func serverNetzWeg() async throws {
        let beispiel = String(decoding: try Data(contentsOf: KanalZahlenBau.beispielDatei), as: UTF8.self)
        let transport = FesterTransport([(200, beispiel), (404, #"{"error":"Kanal nicht gefunden."}"#)])
        let netz = ServerNetz(adresse: URL(string: "http://127.0.0.1:8787")!, sitzung: TokenImSpeicher("abc"), transport: transport)
        let zahlen = try await netz.kanalZahlenHolen(kanal: KanalZahlenBau.nathanId)
        let erwartet = try KanalZahlenBau.nathan()
        #expect(zahlen == erwartet)
        let erste = try #require(transport.anfragen.first)
        #expect(erste.methode == "GET")
        #expect(erste.url.absoluteString == "http://127.0.0.1:8787/api/v1/kanaele/\(KanalZahlenBau.nathanId.text)/zahlen")
        #expect(erste.kopf["Authorization"] == "Bearer abc")
        #expect(erste.koerper == nil)

        // 404: der Server kennt den Kanal nicht.
        do {
            _ = try await netz.kanalZahlenHolen(kanal: KanalZahlenBau.zweiterId)
            Issue.record("404 hätte abgelehnt werden müssen.")
        } catch let fehler as NetzFehler {
            #expect(fehler == .abgelehnt(status: 404, text: "Kanal nicht gefunden."))
        }
    }

    @Test("Eine unlesbare Antwort ist „antwortUnlesbar“")
    func unlesbareAntwort() async {
        let transport = FesterTransport([(200, #"{"stand":"2026-12-10T12:00:00.000Z","plattformen":[]}"#)])
        let netz = ServerNetz(adresse: URL(string: "http://127.0.0.1:8787")!, sitzung: TokenImSpeicher("abc"), transport: transport)
        do {
            _ = try await netz.kanalZahlenHolen(kanal: KanalZahlenBau.nathanId)
            Issue.record("Ohne kanal_id hätte das scheitern müssen.")
        } catch let fehler as NetzFehler {
            if case .antwortUnlesbar = fehler {
                // wie erwartet
            } else {
                Issue.record("Falsche Fehlerart: \(fehler)")
            }
        } catch {
            Issue.record("Falscher Fehler: \(error)")
        }
    }

    // MARK: Format-Kachel

    @Test("Format-Kachel: ohne Zahlen „Noch keine Aufrufe“ und „–“; echte 0 Aufrufe bleiben „Ø 0 Aufrufe“")
    func kachelOhneZahlen() {
        let format = Kennung()
        let ohne = Formate.kachel(
            formatId: format, name: "60 Days",
            lagen: [DesignRunde3Tests.lage("A", format, .online, nil), DesignRunde3Tests.lage("B", format, .geplant, nil)])
        #expect(ohne.leistungText == "Noch keine Aufrufe")
        #expect(ohne.leistung.hatZahlen == false)
        #expect(ohne.leistung.summeText == "–")
        #expect(ohne.leistung.durchschnittText == "–")
        #expect(ohne.leistung.besteTitel == nil)

        let nullAufrufe = Formate.kachel(formatId: format, name: "60 Days", lagen: [DesignRunde3Tests.lage("A", format, .online, 0)])
        #expect(nullAufrufe.leistung.hatZahlen)
        #expect(nullAufrufe.leistungText == "Ø 0 Aufrufe")
        #expect(nullAufrufe.leistung.summeText == "0")
    }
}
