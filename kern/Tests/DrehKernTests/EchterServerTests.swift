import Foundation
import Testing
@testable import DrehKern

/// Auftrag 11: der Abgleich gegen den echten Server, lokal gestartet (frische DB, Test-Postfach).
/// Läuft nur, wenn `DREH_SERVER` gesetzt ist: `node kern/Tests/echter_server.mjs` setzt es (und `DREH_POSTFACH`).
@Suite("EchterServer", .serialized, .enabled(if: ProcessInfo.processInfo.environment["DREH_SERVER"] != nil))
struct EchterServerTests {
    typealias H = AbgleichHilfe
    let email = "nathan@beispiel.test"
    let server = URL(string: ProcessInfo.processInfo.environment["DREH_SERVER"] ?? "http://127.0.0.1:8787")!
    let postfach = ProcessInfo.processInfo.environment["DREH_POSTFACH"] ?? ""

    struct Geraet {
        let dienst: AbgleichDienst
        let netz: ServerNetz
        let sitzung: TokenImSpeicher
        let speicher: SpeicherImArbeitsspeicher
    }

    private func zeigen(_ text: String) { print("ECHTER SERVER: \(text)") }

    /// Der neueste Code aus dem Test-Postfach (über den Helfer aus `echter_server.mjs`).
    private func code() async throws -> String {
        let url = try #require(URL(string: "\(postfach)/code?an=\(email)"))
        let antwort = try await URLSessionTransport().senden(HTTPAnfrage(methode: "GET", url: url))
        try #require(antwort.status == 200, "Postfach: \(String(decoding: antwort.daten, as: UTF8.self))")
        return String(decoding: antwort.daten, as: UTF8.self)
    }

    /// Ein Gerät: Code anfordern, Code aus dem Test-Postfach, anmelden.
    private func anmelden() async throws -> Geraet {
        let sitzung = TokenImSpeicher()
        let netz = ServerNetz(adresse: server, sitzung: sitzung)
        try await netz.codeAnfordern(email: email)
        try await netz.anmelden(email: email, code: try await code())
        let speicher = SpeicherImArbeitsspeicher()
        return Geraet(dienst: try AbgleichDienst(speicher: speicher, netz: netz, uhr: { Zeitpunkt(Date()) }),
                      netz: netz, sitzung: sitzung, speicher: speicher)
    }

    @Test("Anmelden, Day 13 hochladen, zweites Gerät holt, Konflikt wie im Beispiel, Ereignisse, Claude-Auftrag, 401")
    func ganzerWeg() async throws {
        // 1. Anmelden über das Test-Postfach.
        let a = try await anmelden()
        #expect(await a.netz.istAngemeldet())
        zeigen("Gerät A angemeldet (Code aus dem Test-Postfach)")

        // 2. Beispiel-Daten hochladen: Kanal, Formate, Video, Plan, Dreh – jeweils als Schritt „anlegen“.
        let day13 = try Day13.laden()
        let plan = try H.plan()
        let dreh = try Beispiele.lesen(Dreh.self, "dreh", "day13_l01")
        var schritte = [Schritt(.kanalAnlegen(day13.kanal))]
        schritte += day13.formate.map { Schritt(.formatAnlegen($0)) }
        schritte += [Schritt(.videoAnlegen(day13.video("day13"))), Schritt(.planAnlegen(plan)), Schritt(.drehSpeichern(dreh))]
        for s in schritte { try await a.dienst.ausfuehren(s) }
        let hoch = await a.dienst.senden()
        zeigen("Hochladen: \(hoch), nicht übernommen: \(await a.dienst.nichtUebernommen.count)")
        #expect(hoch == .fertig(schritte.count))
        #expect(await a.dienst.nichtUebernommen.isEmpty)
        #expect(await a.dienst.basis(H.planAdresse)?.version == 1)

        // 3. Zweites Gerät holt alles.
        let b = try await anmelden()
        let geholt = try await b.dienst.holen()
        zeigen("Gerät B holt \(geholt.count) Dokumente: \(geholt.map(\.art.rawValue).joined(separator: ", "))")
        #expect(geholt.count == schritte.count)
        #expect(await b.dienst.dokument(H.planAdresse)?.plan?.abschnitte == plan.abschnitte)
        #expect(await b.dienst.dokument(H.videoAdresse)?.video?.titel == day13.video("day13").titel)

        // 4. Konflikt wie im Beispiel: B („Claude“) schreibt den Plan neu (ohne Teil 5, Hook umbenannt) → Version 2.
        try await b.dienst.ausfuehren(Schritt(.teilLoeschen(video: H.videoId, teil: H.teil5)))
        try await b.dienst.ausfuehren(Schritt(.teilAendern(video: H.videoId, teil: H.teil1, feld: .titel("Hook von Claude"))))
        #expect(await b.dienst.senden() == .fertig(2))
        // A hat das nicht geholt: Titel von Teil 2 ändern, Teil 5 löschen, senden.
        try await a.dienst.ausfuehren(Schritt(.teilAendern(video: H.videoId, teil: H.teil2, feld: .titel("Stand nach Tag 12 – neu"))))
        try await a.dienst.ausfuehren(Schritt(.teilLoeschen(video: H.videoId, teil: H.teil5)))
        let konflikt = await a.dienst.senden()
        let liste = await a.dienst.nichtUebernommen
        zeigen("Konflikt: A sendet mit Basis 1, Server hat 3 → \(konflikt); Plan jetzt Version \(await a.dienst.basis(H.planAdresse)?.version ?? -1); nicht übernommen: \(liste.map { "\($0.schritt.aenderung) – \($0.grund)" })")
        #expect(konflikt == .fertig(1))
        #expect(liste.map(\.grund) == [.gehtNichtMehr(.teilFehlt(H.teil5))])
        #expect(await a.dienst.basis(H.planAdresse)?.version == 4)
        try await b.dienst.holen()
        let beiB = await b.dienst.dokument(H.planAdresse)
        #expect(H.titel(H.teil2, in: beiB) == "Stand nach Tag 12 – neu")
        #expect(H.titel(H.teil1, in: beiB) == "Hook von Claude")
        #expect(H.titel(H.teil5, in: beiB) == nil)
        #expect(await b.dienst.basis(H.planAdresse)?.version == 4)

        // 5. Ereignisse in Blöcken (5 je Anfrage), ein Block geht noch einmal.
        let ereignisse = try Beispiele.alle(Ereignis.self, "ereignis")
        try await a.dienst.ereignisseAnhaengen(ereignisse, dreh: dreh.id)
        let gesendet = await a.dienst.ereignisseSenden(blockGroesse: 5)
        let nochmal = try await a.netz.ereignisseSenden(dreh: dreh.id, Array(ereignisse[5..<10]))
        zeigen("Ereignisse: \(gesendet), derselbe Block noch einmal: neu \(nochmal.neu), schon da \(nochmal.schonDa)")
        #expect(gesendet == .fertig(ereignisse.count))
        #expect(nochmal == EreignisAntwort(neu: 0, schonDa: 5))

        // 6. Claude-Auftrag: anlegen, lesen, von Hand.
        let auftrag = try await a.dienst.auftragAnlegen(video: H.videoId, art: .planErstellen, angaben: "Day 13 planen")
        let offen = try await a.dienst.auftraegeHolen()
        let vonHand = try await a.dienst.vonHandPlanen(auftrag.auftrag.id)
        zeigen("Claude-Auftrag: angelegt (Version \(auftrag.version), \(auftrag.auftrag.status.rawValue)), von Hand → \(vonHand.auftrag.status.rawValue) (Version \(vonHand.version))")
        #expect(offen.contains { $0.auftrag.id == auftrag.auftrag.id })
        #expect(vonHand.auftrag.status == .vonHand)

        // 7. 401: B meldet sich ab; mit dem alten Token gilt man als abgemeldet, die Daten bleiben.
        let altesToken = try #require(b.sitzung.lesen())
        try await b.dienst.abmelden()
        let mitAltemToken = ServerNetz(adresse: server, sitzung: TokenImSpeicher(altesToken))
        await #expect(throws: NetzFehler.abgemeldet) { try await mitAltemToken.standHolen(seit: 0) }
        #expect(await mitAltemToken.istAngemeldet() == false)
        #expect(await b.dienst.dokument(H.planAdresse) != nil)
        zeigen("Abgemeldet: altes Token → 401, Token vergessen, Daten auf dem Gerät bleiben")
    }
}
