// Nur im Debug-Bau (Auftrag RG): Im Release-Bau der App gibt es den nachgebauten Server nicht.
#if DEBUG
import Foundation
import Testing
@testable import DrehKern

/// Auftrag RG: der nachgebaute Server des Rundgangs. Er muss den Neustart der App überstehen (neue Instanz, Token und
/// Speicher bleiben) und „Claude“ so spielen, dass ein Plan ankommt.
@Suite("RG: nachgebauter Server des Rundgangs")
struct RGRundgangNetzTests {
    typealias H = AbgleichHilfe

    @Test("Anmelden nur mit dem festen Code; das Token gilt auch für den Server nach dem Neustart")
    func anmelden() async throws {
        let token = TokenImSpeicher()
        let netz = RundgangNetz(sitzung: token, uhr: H.uhr)
        try await netz.codeAnfordern(email: RundgangNetz.email)
        await #expect(throws: NetzFehler.self) { try await netz.anmelden(email: RundgangNetz.email, code: "123456") }
        #expect(await netz.istAngemeldet() == false)
        try await netz.anmelden(email: RundgangNetz.email, code: RundgangNetz.code)
        #expect(await netz.istAngemeldet())

        let nachNeustart = RundgangNetz(sitzung: token, uhr: H.uhr)
        #expect(await nachNeustart.istAngemeldet())
        #expect(try await nachNeustart.claudeVerbindungenHolen().count == 1)
        try await nachNeustart.abmelden()
        #expect(await nachNeustart.istAngemeldet() == false)
        await #expect(throws: NetzFehler.abgemeldet) { try await nachNeustart.standHolen(seit: 0) }
    }

    @Test("Speichern geht vor und nach dem Neustart ohne Konflikt durch")
    func neustart() async throws {
        let token = TokenImSpeicher()
        let speicher = SpeicherImArbeitsspeicher()
        let netz = RundgangNetz(sitzung: token, uhr: H.uhr)
        try await netz.anmelden(email: RundgangNetz.email, code: RundgangNetz.code)
        let dienst = try AbgleichDienst(speicher: speicher, netz: netz, uhr: H.uhr)
        var video = try H.video()
        try await dienst.ausfuehren(Schritt(.videoAnlegen(video)))
        #expect(await dienst.abgleichen() == .fertig(1))
        #expect(await dienst.basis(.video(video.id))?.version == 1)

        // Neustart: neuer Server, neuer Dienst, derselbe Speicher und dasselbe Token.
        let netz2 = RundgangNetz(sitzung: token, uhr: H.uhr)
        let dienst2 = try AbgleichDienst(speicher: speicher, netz: netz2, uhr: H.uhr)
        #expect(await dienst2.dokument(.video(video.id))?.video?.titel == video.titel)
        video.titel = "Rundgang nach dem Neustart"
        try await dienst2.ausfuehren(Schritt(.videoAendern(video: video.id, feld: .titel(video.titel))))
        #expect(await dienst2.abgleichen() == .fertig(1))
        #expect(await dienst2.basis(.video(video.id))?.version == 2)
        #expect(await dienst2.dokument(.video(video.id))?.video?.titel == "Rundgang nach dem Neustart")
        #expect(await dienst2.nichtUebernommen.isEmpty)
    }

    @Test("Der Plan von „Claude“ beginnt wie der deutsche Probe-Text, den die Test-Stimme im Simulator spricht")
    func planWieTestStimme() throws {
        let datei = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("app/Cutr/Probe/probetext_de.txt")
        let text = try String(contentsOf: datei, encoding: .utf8)
        let anfang = Array(Normalisieren.saetze(text).prefix(RundgangNetz.planSaetze.count))
        #expect(anfang == RundgangNetz.planSaetze)
    }

    @Test("Auftrag „Plan erstellen“: beim nächsten Stand kommen Plan und erledigter Auftrag")
    func claudePlant() async throws {
        let netz = RundgangNetz(sitzung: TokenImSpeicher(), uhr: H.uhr)
        try await netz.anmelden(email: RundgangNetz.email, code: RundgangNetz.code)
        let dienst = try AbgleichDienst(speicher: SpeicherImArbeitsspeicher(), netz: netz, uhr: H.uhr)
        let video = try H.video()
        try await dienst.ausfuehren(Schritt(.videoAnlegen(video)))
        _ = await dienst.abgleichen()

        let angelegt = try await dienst.auftragAnlegen(video: video.id, art: .planErstellen, angaben: "Rundgang")
        #expect(angelegt.auftrag.status == .offen)
        _ = try await dienst.holen()
        let plan = await dienst.dokument(.plan(video: video.id))?.plan
        #expect(plan?.alleTeile.first?.text == RundgangNetz.planSaetze)
        let auftrag = await dienst.auftraege.first { $0.auftrag.id == angelegt.auftrag.id }
        #expect(auftrag?.auftrag.status == .erledigt)

        // Danach bleibt der Stand leer, und der Plan lässt sich weiter ändern.
        #expect(try await netz.standHolen(seit: await dienst.bis).dokumente.isEmpty)
        let teil = try #require(plan?.alleTeile.first)
        try await dienst.ausfuehren(Schritt(.teilAendern(video: video.id, teil: teil.id, feld: .titel("Hallo"))))
        #expect(await dienst.abgleichen() == .fertig(1))
        #expect(await dienst.basis(.plan(video: video.id))?.version == 2)
    }
}
#endif
