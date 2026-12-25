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

    @Test("RG2: Hat das Video schon einen Plan, kommt „Claudes“ Plan als Vorschlag; Annehmen ersetzt die Kapitel")
    func claudeSchlaegtVor() async throws {
        let netz = RundgangNetz(sitzung: TokenImSpeicher(), uhr: H.uhr)
        try await netz.anmelden(email: RundgangNetz.email, code: RundgangNetz.code)
        let dienst = try AbgleichDienst(speicher: SpeicherImArbeitsspeicher(), netz: netz, uhr: H.uhr)
        let video = try H.video()
        try await dienst.ausfuehren(Schritt(.videoAnlegen(video)))
        let eigener = Teil(titel: "Von Hand", art: .sprechen, text: ["Meine eigene Zeile."])
        let kapitel = Abschnitt(titel: "Kapitel 1", farbe: 1, zielDauerMs: 0, teile: [eigener])
        try await dienst.ausfuehren(Schritt(.planAnlegen(Plan(videoId: video.id, abschnitte: [kapitel]))))
        // Der Auftrag kommt, bevor der Plan gesendet ist: Entschieden wird erst beim Stand.
        let angelegt = try await dienst.auftragAnlegen(video: video.id, art: .planErstellen, angaben: "Rundgang")
        _ = await dienst.abgleichen()
        _ = try await dienst.holen()

        let auftrag = await dienst.auftraege.first { $0.auftrag.id == angelegt.auftrag.id }?.auftrag
        #expect(auftrag?.status == .erledigt)
        #expect(auftrag?.vorschlag?.alleTeile.first?.text == RundgangNetz.planSaetze)
        let vorher = await dienst.dokument(.plan(video: video.id))?.plan
        #expect(vorher?.alleTeile.map { $0.titel } == ["Von Hand"])

        let vormerkung = try await dienst.vorschlagUebernehmen(angelegt.auftrag.id)
        // Vorher lehnte die App ihn ab: Kapitelfarbe 0 (gültig 1 bis 5).
        var angewendet = false
        if case .angewendet = vormerkung { angewendet = true }
        #expect(angewendet, "\(String(describing: vormerkung))")
        let nachher = await dienst.dokument(.plan(video: video.id))?.plan
        #expect(nachher?.alleTeile.first?.text == RundgangNetz.planSaetze)
        _ = await dienst.abgleichen()
        #expect(await dienst.nichtUebernommen.isEmpty)
    }

    @Test("RG2: Der vorbereitete Anfang kommt einmal mit dem ersten Stand; die App übernimmt Kanal, Format, Video und Plan")
    func vorbereiteterAnfang() async throws {
        let netz = RundgangNetz(sitzung: TokenImSpeicher(), vorbereiten: true, uhr: H.uhr)
        try await netz.anmelden(email: RundgangNetz.email, code: RundgangNetz.code)
        let dienst = try AbgleichDienst(speicher: SpeicherImArbeitsspeicher(), netz: netz, uhr: H.uhr)
        _ = try await dienst.holen()

        let kanal = await dienst.dokument(.kanal(RundgangNetz.anfangKanalId))?.kanal
        #expect(kanal?.name == RundgangNetz.anfangKanalName)
        let format = await dienst.dokument(.format(RundgangNetz.anfangFormatId))?.format
        #expect(format?.kanalId == RundgangNetz.anfangKanalId)
        let video = await dienst.dokument(.video(RundgangNetz.anfangVideoId))?.video
        #expect(video?.titel == RundgangNetz.anfangVideoTitel)
        #expect(video?.formatId == RundgangNetz.anfangFormatId)
        let plan = await dienst.dokument(.plan(video: RundgangNetz.anfangVideoId))?.plan
        let zeilen = plan?.alleTeile.map { $0.text } ?? []
        #expect(zeilen == RundgangNetz.anfangSaetze.map { [$0] })
        // Jedes Dokument muss die Prüfung der App bestehen (sonst lehnt sie es ab wie früher die Kapitelfarbe 0).
        for basis in RundgangNetz.anfang(H.uhr()) {
            #expect(basis.dokument.maengel.isEmpty, "\(basis.dokument.adresse): \(basis.dokument.maengel)")
        }

        // Nur einmal: Der nächste Stand ist leer; ein Server ohne `vorbereiten` bringt nichts.
        #expect(try await netz.standHolen(seit: await dienst.bis).dokumente.isEmpty)
        let ohne = RundgangNetz(sitzung: TokenImSpeicher(), uhr: H.uhr)
        try await ohne.anmelden(email: RundgangNetz.email, code: RundgangNetz.code)
        #expect(try await ohne.standHolen(seit: 0).dokumente.isEmpty)
        // Claude schlägt beim vorbereiteten Video nur vor (es hat schon einen Plan).
        let auftrag = ClaudeAuftrag(videoId: RundgangNetz.anfangVideoId, art: .planErstellen, angaben: "Rundgang", angelegtAm: H.uhr())
        _ = try await netz.auftragAnlegen(auftrag)
        let stand = try await netz.standHolen(seit: 0)
        #expect(stand.dokumente.isEmpty)
        #expect(stand.auftraege.first?.auftrag.vorschlag != nil)
    }

    @Test("AS: Nach einem Neustart (Server ohne vorbereiten) schlägt Claude beim vorbereiteten Video weiter nur vor")
    func vorschlagNachNeustart() async throws {
        // Wie Weg 6 nach dem Neustart in Weg 3a/7: neuer Server, kein Anfang, die App hat den vorbereiteten Plan noch.
        let netz = RundgangNetz(sitzung: TokenImSpeicher(), uhr: H.uhr)
        try await netz.anmelden(email: RundgangNetz.email, code: RundgangNetz.code)
        let auftrag = ClaudeAuftrag(videoId: RundgangNetz.anfangVideoId, art: .planErstellen, angaben: "Rundgang", angelegtAm: H.uhr())
        _ = try await netz.auftragAnlegen(auftrag)
        let stand = try await netz.standHolen(seit: 0)
        #expect(stand.dokumente.isEmpty)
        #expect(stand.auftraege.first?.auftrag.vorschlag != nil)
        #expect(stand.auftraege.first?.auftrag.status == .erledigt)
    }

    @Test("RG3: Das vorbereitete Video steht heute im Tab Dreh und hinter seiner Reihe im Rhythmus, mit Plan")
    func vorbereitetesVideoSichtbar() async throws {
        let netz = RundgangNetz(sitzung: TokenImSpeicher(), vorbereiten: true, uhr: H.uhr)
        try await netz.anmelden(email: RundgangNetz.email, code: RundgangNetz.code)
        let dienst = try AbgleichDienst(speicher: SpeicherImArbeitsspeicher(), netz: netz, uhr: H.uhr)
        _ = try await dienst.holen()

        // Wie die App: nur der gewählte Kanal (`AppZustand.videos`), „heute“ in der Zeitzone der App (`AppZustand.heute`).
        let dokumente = await dienst.dokumente
        let kanal = try #require(dokumente.compactMap { $0.kanal }.first { $0.id == RundgangNetz.anfangKanalId })
        let videos = dokumente.compactMap { $0.video }.filter { $0.kanalId == kanal.id && $0.geloeschtAm == nil }
        let formate = dokumente.compactMap { $0.format }.filter { $0.kanalId == kanal.id }
        let plaene = dokumente.compactMap { $0.plan }
        var staende: [Kennung: Stand] = [:]
        for video in videos {
            staende[video.id] = Stand.von(video: video, plan: plaene.first { $0.videoId == video.id })
        }
        let heute = Kalendertag(zeitpunkt: H.uhr(), zeitzone: Takt.standardZeitzone)
        let eintraege = DrehUebersicht.eintraege(videos: videos, staende: staende, formate: formate, heute: heute)

        // Tab Dreh: am heutigen Tag, geplant (es hat einen Plan), nicht im Verzug.
        let amTag = DrehUebersicht.eintraege(am: heute, in: eintraege)
        let eintrag = try #require(amTag.first { $0.video.id == RundgangNetz.anfangVideoId })
        #expect(eintrag.video.titel == RundgangNetz.anfangVideoTitel)
        #expect(eintrag.stand == .geplant)
        #expect(eintrag.verzugTage == 0)

        // Rhythmus: die Reihe des Formats zeigt es beim Aufklappen (`RhythmusAbschnitt` → `TaktZeile.videos`).
        let zeilen = Takt.zeilen(kanal: kanal, formate: formate, videos: videos, jetzt: H.uhr())
        let reihe = try #require(zeilen.first { $0.formatId == RundgangNetz.anfangFormatId })
        let hinterReihe = reihe.videos(in: eintraege).map { $0.video.id }
        #expect(hinterReihe.contains(RundgangNetz.anfangVideoId))
        // … und es steht im Zeitraum der Kalender-Ansicht, die der Kern für diese Ziele wählt.
        let ansicht = RhythmusAnsicht.passend(zeilen: zeilen)
        let imZeitraum = RhythmusAnsicht.eintraege(ansicht: ansicht, bezug: heute, liste: eintraege).map { $0.video.id }
        #expect(imZeitraum.contains(RundgangNetz.anfangVideoId))
    }

    @Test("RG2: Der Rundgang wählt den vorbereiteten Kanal über dieselbe Kennung, die der Server schickt")
    func anfangKennungImRundgang() throws {
        let datei = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("app/CutrRundgang/RundgangZiele.swift")
        let text = try String(contentsOf: datei, encoding: .utf8)
        #expect(text.contains("\"\(RundgangNetz.anfangKanalId.text)\""))
        #expect(text.contains("\"\(RundgangNetz.anfangKanalName)\""))
        #expect(text.contains("\"\(RundgangNetz.anfangVideoTitel)\""))
        // Die Zeilen des eigenen Plans (Weg 1) müssen die Sätze sein, die die Test-Stimme spricht.
        for satz in RundgangNetz.anfangSaetze {
            #expect(text.contains("\"\(satz)\""), "\(satz)")
        }
    }
}
#endif
