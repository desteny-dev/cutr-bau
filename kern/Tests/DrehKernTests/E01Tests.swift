import Foundation
import Testing
@testable import DrehKern

/// Auftrag E01: Video-Seite löst aus – Planen lassen (jeder Zustand der Seite „Plan erstellen“), Sprech-Art am Video,
/// „Direkt drehen“ und „Erst planen“, feste Server-Adresse, Konto → „Claude verbinden“.
/// Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert (keine im Kopf gerechneten Zahlen).
@Suite("E01: Planen lassen, Claude verbinden")
struct E01Tests {
    typealias H = AbgleichHilfe

    private static let jetzt = Zeitpunkt(millisekunden: 1_765_400_000_000)

    private static func auftrag(_ video: Kennung, status: ClaudeAuftragStatus = .offen, angelegt: Int = 0) -> ClaudeAuftrag {
        var a = PlanErstellen.auftrag(videoId: video, modus: .ablesen, jetzt: Zeitpunkt(millisekunden: angelegt))
        a.status = status
        return a
    }

    private static func stand(
        _ verbindung: KIVerbindung, _ auftrag: ClaudeAuftrag? = nil, plan: Bool = false, fehler: PlanFehler? = nil
    ) -> PlanErstellenStand {
        PlanErstellen.stand(verbindung: verbindung, auftrag: auftrag, planVorhanden: plan, fehler: fehler)
    }

    // MARK: Zustände der Seite „Plan erstellen“

    @Test("Kein Plan: verbunden oder unbekannt heißt „Planen lassen“, nur „keine“ zeigt den Weg zum Verbinden")
    func keinPlan() {
        #expect(Self.stand(.verbunden(.claude)) == .bereit(.claude))
        // Unbekannt (noch nicht gefragt, kein Netz): kein Hinweis „keine KI“, nichts wird gesperrt.
        #expect(Self.stand(.unbekannt) == .bereit(.claude))
        #expect(Self.stand(.keine) == .keineKI)

        let bereit = PlanErstellen.bauen(stand: .bereit(.claude), modus: .ablesen)
        #expect(bereit.hauptKnopf == "Planen lassen")
        #expect(bereit.trotzdemKnopf == nil)
        #expect(bereit.modusWaehlbar)

        // Ohne KI: der Weg dorthin als Hauptknopf, und „Trotzdem planen lassen“ sperrt nichts.
        let ohne = PlanErstellen.bauen(stand: .keineKI, modus: .ablesen)
        #expect(ohne.hauptKnopf == "Claude verbinden")
        #expect(ohne.trotzdemKnopf == "Trotzdem planen lassen")
        #expect(ohne.zeile.contains("Claude verbinden"))
        #expect(ohne.modusWaehlbar)
        #expect(!ohne.vonHandKnopf.isEmpty)
    }

    @Test("Wartet auf Claude: ein offener Auftrag zeigt „Wartet auf Claude“, auch ohne bekannte Verbindung")
    func claudePlant() {
        let video = Kennung()
        let offen = Self.auftrag(video)
        #expect(Self.stand(.verbunden(.claude), offen) == .plant(.claude))
        #expect(Self.stand(.unbekannt, offen) == .plant(.claude))
        #expect(Self.stand(.keine, offen) == .plant(.claude))
        // Ein Fehler vom früheren Senden verdeckt einen laufenden Auftrag nicht.
        #expect(Self.stand(.verbunden(.claude), offen, fehler: .keinNetz) == .plant(.claude))

        let seite = PlanErstellen.bauen(stand: .plant(.claude), modus: .frei)
        #expect(seite.titel == "Wartet auf Claude")
        #expect(seite.hauptKnopf == nil)
        #expect(!seite.modusWaehlbar)
    }

    @Test("Plan da: ein erledigter Auftrag und ein Plan im Video; ohne Plan steht Claudes Antwort da (G2)")
    func planDa() {
        let video = Kennung()
        let erledigt = Self.auftrag(video, status: .erledigt)
        #expect(Self.stand(.verbunden(.claude), erledigt, plan: true) == .planDa(.claude))
        #expect(Self.stand(.unbekannt, erledigt, plan: true) == .planDa(.claude))
        #expect(Self.stand(.verbunden(.claude), erledigt, plan: false) == .keinPlanGeschrieben(.claude))
        // Von Hand geplant: kein „Plan ist da“ von Claude.
        let vonHand = Self.auftrag(video, status: .vonHand)
        #expect(Self.stand(.verbunden(.claude), vonHand, plan: true) == .bereit(.claude))

        let seite = PlanErstellen.bauen(stand: .planDa(.claude), modus: .ablesen)
        #expect(seite.titel == "Plan ist da")
        #expect(seite.hauptKnopf == "Plan ansehen")
        #expect(!seite.modusWaehlbar)
    }

    @Test("Vorschlag: ein Vorschlag ohne Entscheidung geht vor „Plan da“, ein entschiedener nicht")
    func vorschlag() {
        let video = Kennung()
        var a = Self.auftrag(video, status: .erledigt)
        a.vorschlag = Plan(videoId: video, abschnitte: [])
        #expect(Self.stand(.verbunden(.claude), a, plan: true) == .vorschlag(.claude))
        a.vorschlagEntscheidung = .verworfen
        #expect(Self.stand(.verbunden(.claude), a, plan: true) == .planDa(.claude))
    }

    @Test("Fehler: das Senden ging nicht – Titel, Satz und „Noch einmal“; jeder Fehler hat einen Satz")
    func fehler() {
        let video = Kennung()
        #expect(Self.stand(.verbunden(.claude), nil, fehler: .keinNetz) == .fehler(.keinNetz))
        #expect(Self.stand(.keine, nil, fehler: .abgelehnt) == .fehler(.abgelehnt))
        // Ein erledigter Auftrag mit Plan: der Fehler vom späteren Senden zeigt sich zuerst.
        #expect(Self.stand(.verbunden(.claude), Self.auftrag(video, status: .erledigt), plan: true, fehler: .keinNetz) == .fehler(.keinNetz))

        #expect(PlanFehler(NetzFehler.keinNetz("x")) == .keinNetz)
        #expect(PlanFehler(NetzFehler.serverFehler(status: 503, text: "x")) == .keinNetz)
        #expect(PlanFehler(NetzFehler.abgemeldet) == .abgemeldet)
        #expect(PlanFehler(NetzFehler.abgelehnt(status: 400, text: "x")) == .abgelehnt)
        #expect(PlanFehler(NetzFehler.antwortUnlesbar("x")) == .abgelehnt)

        let netz = PlanErstellen.bauen(stand: .fehler(.keinNetz), modus: .ablesen)
        #expect(netz.titel == "Planen ging nicht")
        #expect(netz.zeile.contains("Netz"))
        #expect(netz.hauptKnopf == "Noch einmal")
        #expect(netz.modusWaehlbar)
        let ab = PlanErstellen.bauen(stand: .fehler(.abgemeldet), modus: .ablesen)
        #expect(ab.hauptKnopf == "Anmelden")
        for f in [PlanFehler.keinNetz, .abgelehnt, .abgemeldet] {
            let s = PlanErstellen.bauen(stand: .fehler(f), modus: .frei)
            #expect(!s.titel.isEmpty)
            #expect(!s.zeile.isEmpty)
            #expect(!s.vonHandKnopf.isEmpty)
        }
    }

    @Test("Der jüngste Auftrag „Plan erstellen“ dieses Videos; andere Videos und Arten zählen nicht")
    func juengsterAuftrag() {
        let video = Kennung()
        let alt = Self.auftrag(video, status: .erledigt, angelegt: 1_000)
        let neu = Self.auftrag(video, status: .offen, angelegt: 2_000)
        var fremd = Self.auftrag(Kennung(), angelegt: 3_000)
        fremd.art = .planErstellen
        var kuerzen = Self.auftrag(video, angelegt: 4_000)
        kuerzen.art = .kuerzen
        let liste = [alt, neu, fremd, kuerzen].map { AuftragStand(version: 1, auftrag: $0) }
        #expect(PlanErstellen.juengsterAuftrag(videoId: video, in: liste)?.id == neu.id)
        #expect(PlanErstellen.juengsterAuftrag(videoId: Kennung(), in: liste) == nil)
        #expect(PlanErstellen.hatPlan(nil) == false)
        #expect(PlanErstellen.hatPlan(Plan(videoId: video, abschnitte: [])) == false)
    }

    @Test("Ganzer Weg: Auftrag anlegen → Claude plant → Claude erledigt → nach dem Abgleich ist der Plan da")
    func ganzerWeg() async throws {
        let (server, g) = try await H.day13()
        let video = H.videoId
        func jetztStand(_ verbindung: KIVerbindung, fehler: PlanFehler? = nil) async -> PlanErstellenStand {
            let liste = await g.dienst.auftraege
            let plan = await g.dienst.dokument(H.planAdresse)?.plan
            return PlanErstellen.stand(
                verbindung: verbindung, auftrag: PlanErstellen.juengsterAuftrag(videoId: video, in: liste),
                planVorhanden: PlanErstellen.hatPlan(plan), fehler: fehler)
        }
        // Noch kein Auftrag: bereit.
        #expect(await jetztStand(.verbunden(.claude)) == .bereit(.claude))
        let angelegt = try await g.dienst.auftragAnlegen(video: video, art: .planErstellen, angaben: "Sprech-Art: Ablesen")
        #expect(await jetztStand(.verbunden(.claude)) == .plant(.claude))
        await server.claudeErledigt(angelegt.auftrag.id, antwort: "fertig")
        // Vor dem Abgleich sieht das Gerät noch „plant“, danach ist der Plan da.
        #expect(await jetztStand(.verbunden(.claude)) == .plant(.claude))
        try await g.dienst.auftraegeHolen()
        #expect(await jetztStand(.verbunden(.claude)) == .planDa(.claude))
        // Der Takt endet mit dem erledigten Auftrag.
        let takt = await g.dienst.nachfragenAlleMs
        #expect(takt == nil)
    }

    @Test("Fehler und noch einmal: ohne Netz scheitert das Anlegen, mit Netz geht derselbe Auftrag durch")
    func fehlerDannNochEinmal() async throws {
        let (_, g) = try await H.day13()
        await g.netz.netzAus()
        var gefangen: PlanFehler?
        do {
            _ = try await g.dienst.auftragAnlegen(video: H.videoId, art: .planErstellen, angaben: "")
        } catch let fehler as NetzFehler {
            gefangen = PlanFehler(fehler)
        }
        #expect(gefangen == .keinNetz)
        let leer = await g.dienst.auftraege
        #expect(leer.isEmpty)
        #expect(Self.stand(.verbunden(.claude), nil, fehler: gefangen) == .fehler(.keinNetz))

        await g.netz.netzAn()
        let neu = try await g.dienst.auftragAnlegen(video: H.videoId, art: .planErstellen, angaben: "")
        #expect(neu.auftrag.status == .offen)
        let liste = await g.dienst.auftraege
        #expect(Self.stand(.verbunden(.claude), PlanErstellen.juengsterAuftrag(videoId: H.videoId, in: liste), fehler: nil) == .plant(.claude))
    }

    // MARK: Sprech-Art am Video

    @Test("Sprech-Art: Vorgabe des Nutzers, bis das Video eine eigene hat; der Schritt speichert sie am Video")
    func sprechArt() async throws {
        var video = BestandHilfen.video("Sprechen")
        #expect(PlanErstellen.anfangsModus(video: video, vorgabe: .ablesen) == .ablesen)
        #expect(PlanErstellen.anfangsModus(video: video, vorgabe: .frei) == .frei)
        #expect(PlanErstellen.anfangsModus(video: nil, vorgabe: .frei) == .frei)
        video.drehText = .frei
        #expect(PlanErstellen.anfangsModus(video: video, vorgabe: .ablesen) == .frei)
        // Schon so gespeichert: kein Schritt.
        #expect(PlanErstellen.modusSchritt(video: video, modus: .frei) == nil)
        let schritt = try #require(PlanErstellen.modusSchritt(video: video, modus: .ablesen))
        #expect(schritt.adresse == .video(video.id))

        // Ganz durch den Abgleich: der Schritt ändert nur dieses Feld, und er überlebt Kodieren und Dekodieren.
        let (server, g) = try await H.day13()
        let vorher = try #require(await g.dienst.dokument(H.videoAdresse)?.video)
        #expect(vorher.drehText == nil)
        let echt = try #require(PlanErstellen.modusSchritt(video: vorher, modus: .frei))
        let daten = try JSONEncoder().encode(echt)
        let zurueck = try JSONDecoder().decode(Schritt.self, from: daten)
        #expect(zurueck == echt)
        _ = try await g.dienst.ausfuehren(echt)
        let nachher = try #require(await g.dienst.dokument(H.videoAdresse)?.video)
        #expect(nachher.drehText == .frei)
        var erwartet = vorher
        erwartet.drehText = .frei
        #expect(nachher == erwartet)
        #expect(await g.dienst.senden() == .fertig(1))
        let amServer = try #require(await server.dokument(H.videoAdresse)?.dokument.video)
        #expect(amServer.drehText == .frei)
        // Zurück zur Vorgabe des Nutzers: das Feld fehlt wieder.
        let leeren = Schritt(.videoAendern(video: vorher.id, feld: .drehText(nil)))
        _ = try await g.dienst.ausfuehren(leeren)
        let geleert = try #require(await g.dienst.dokument(H.videoAdresse)?.video)
        #expect(geleert.drehText == nil)
    }

    // MARK: Neues Video, Drehen

    @Test("Direkt drehen und Erst planen führen auf verschiedene Seiten; die Kennungen bleiben die der Knöpfe")
    func wegNachDemAnlegen() {
        #expect(NeuesVideoWeg.direktDrehen.nachAnlegen == .dreh)
        #expect(NeuesVideoWeg.erstPlanen.nachAnlegen == .planErstellen)
        #expect(NeuesVideoWeg.direktDrehen.nachAnlegen != NeuesVideoWeg.erstPlanen.nachAnlegen)
        #expect(NeuesVideoWeg.direktDrehen.knopf == "Direkt drehen")
        #expect(NeuesVideoWeg.erstPlanen.knopf == "Erst planen")
        #expect(NeuesVideoWeg.direktDrehen.kennungTeil == "direkt")
        #expect(NeuesVideoWeg.erstPlanen.kennungTeil == "erst_planen")
    }

    @Test("Drehen zeigt im Tab Dreh den Termin des Videos, sonst heute")
    func drehTag() {
        let heute = BestandHilfen.heute
        var video = BestandHilfen.video("Dreh")
        #expect(DrehEinstieg.tag(video: video, heute: heute) == heute)
        let spaeter = Kalendertag(text: "2026-12-24")!
        video.termin = spaeter
        #expect(DrehEinstieg.tag(video: video, heute: heute) == spaeter)
        #expect(DrehEinstieg.knopf == "Drehen")
    }

    // MARK: Server-Adresse

    @Test("Die Server-Adresse ist fest vorgegeben; die MCP-Adresse folgt der eingestellten Adresse")
    func serverAdresse() {
        #expect(ServerVorgabe.adresse == "https://cutr-server.at-nathan-dev.workers.dev")
        #expect(ServerVorgabe.mcpAdresse(server: ServerVorgabe.adresse) == "https://cutr-server.at-nathan-dev.workers.dev/mcp")
        #expect(ServerVorgabe.mcpAdresse(server: " https://cutr.desteny.at/ ") == "https://cutr.desteny.at/mcp")
        #expect(ServerVorgabe.istVorgabe("https://CUTR-server.at-nathan-dev.workers.dev/"))
        #expect(!ServerVorgabe.istVorgabe("https://cutr.desteny.at"))
        // So steht die Adresse im Feld und im Konto: ohne https://. Die MCP-Adresse bekommt es trotzdem (Claude braucht die ganze Adresse).
        let ohneSchema = "cutr-server.at-nathan-dev.workers.dev"
        #expect(ServerVorgabe.istVorgabe(ohneSchema))
        #expect(ServerVorgabe.istVorgabe(ohneSchema + "/"))
        #expect(ServerVorgabe.istVorgabe("  CUTR-Server.at-nathan-dev.workers.dev "))
        #expect(!ServerVorgabe.istVorgabe("cutr.desteny.at"))
        #expect(ServerVorgabe.mcpAdresse(server: ohneSchema) == "https://cutr-server.at-nathan-dev.workers.dev/mcp")
        let seite = ClaudeVerbinden.bauen(server: "https://cutr.desteny.at", verbindungen: [], jetzt: Self.jetzt)
        #expect(seite.mcpAdresse == "https://cutr.desteny.at/mcp")
    }

    // MARK: Claude verbinden

    @Test("Claude verbinden: laden, leer, Liste, Fehler – jeder Zustand mit Kopf und Zeile")
    func claudeVerbindenZustaende() {
        let jetzt = Self.jetzt
        let laedt = ClaudeVerbinden.bauen(server: ServerVorgabe.adresse, verbindungen: nil, jetzt: jetzt)
        #expect(laedt.liste == .laedt)
        #expect(laedt.zeilen.isEmpty)
        #expect(laedt.listenZeile != nil)

        let leer = ClaudeVerbinden.bauen(server: ServerVorgabe.adresse, verbindungen: [], jetzt: jetzt)
        #expect(leer.liste == .leer)
        #expect(leer.listenKopf == "Noch nichts verbunden")
        #expect(leer.listenZeile?.contains("warten") == true)

        let fehler = ClaudeVerbinden.bauen(
            server: ServerVorgabe.adresse, verbindungen: nil, fehler: ClaudeVerbinden.fehlerSatz(.keinNetz("x")), jetzt: jetzt)
        if case .fehler(let satz) = fehler.liste {
            #expect(satz.contains("Netz"))
        } else {
            Issue.record("Fehler erwartet")
        }
        #expect(fehler.zeilen.isEmpty)

        let eins = ClaudeVerbindung(id: "a1", name: "Claude", angelegt: Zeitpunkt(millisekunden: jetzt.millisekunden - 3 * 86_400_000),
                                    zuletzt: Zeitpunkt(millisekunden: jetzt.millisekunden - 86_400_000))
        let mit = ClaudeVerbinden.bauen(server: ServerVorgabe.adresse, verbindungen: [eins], jetzt: jetzt)
        #expect(mit.liste == .liste)
        #expect(mit.listenKopf == "Verbunden")
        #expect(mit.listenZeile == nil)
        #expect(mit.zeilen.count == 1)
        #expect(mit.zeilen[0].zusatz == "verbunden vor 3 Tagen · zuletzt gestern")
        #expect(mit.zeilen[0].knopf == "Trennen")
        #expect(!mit.zeilen[0].vorgemerkt)
        #expect(mit.schritte.count == 3)
        #expect(mit.kopierKnopf == "Adresse kopieren")
    }

    @Test("Trennen ist vorgemerkt: „Rückgängig“ statt „Trennen“, die Zeile bleibt stehen; nie benutzt heißt ohne „zuletzt“")
    func claudeVerbindenVorgemerkt() {
        let jetzt = Self.jetzt
        let a = ClaudeVerbindung(id: "a1", name: "Claude", angelegt: jetzt)
        let b = ClaudeVerbindung(id: "b2", name: "", angelegt: jetzt)
        let seite = ClaudeVerbinden.bauen(server: ServerVorgabe.adresse, verbindungen: [a, b], vorgemerkt: ["b2"], jetzt: jetzt)
        #expect(seite.zeilen.count == 2)
        #expect(seite.zeilen[0].zusatz == "verbunden heute")
        #expect(seite.zeilen[1].vorgemerkt)
        #expect(seite.zeilen[1].knopf == "Rückgängig")
        #expect(seite.zeilen[1].zusatz == "wird getrennt")
        // Ein Client ohne Namen heißt Claude.
        #expect(seite.zeilen[1].name == "Claude")
        #expect(ClaudeVerbinden.rueckgaengigSekunden == 5)
    }

    @Test("KI verbunden: nil = unbekannt, leere Liste = keine, sonst Claude")
    func kiVerbindung() {
        #expect(KIVerbindung.aus(claudeVerbindungen: nil) == .unbekannt)
        #expect(KIVerbindung.aus(claudeVerbindungen: []) == .keine)
        let a = ClaudeVerbindung(id: "a1", name: "Claude", angelegt: Self.jetzt)
        #expect(KIVerbindung.aus(claudeVerbindungen: [a]) == .verbunden(.claude))
    }

    @Test("Konto-Zeile unter „Claude verbinden“: je Zustand ein eigener Satz; der Seitentitel ist der der Seite")
    func kontoZeile() {
        let verbunden = ClaudeVerbinden.kontoZeile(.verbunden(.claude))
        let keine = ClaudeVerbinden.kontoZeile(.keine)
        let unbekannt = ClaudeVerbinden.kontoZeile(.unbekannt)
        #expect(verbunden != keine)
        #expect(keine != unbekannt)
        #expect(verbunden != unbekannt)
        let seite = ClaudeVerbinden.bauen(server: ServerVorgabe.adresse, verbindungen: nil, jetzt: Self.jetzt)
        #expect(seite.titel == ClaudeVerbinden.seitenTitel)
    }

    @Test("Claude verbinden am Server: holen, trennen; der Weg ist der des Servers")
    func claudeVerbindungenAmServer() async throws {
        let server = TestServer(uhr: H.uhr)
        let g = try await H.geraet(server)
        let a = ClaudeVerbindung(id: "aaaaaaaaaaaaaaaaaaaaaaaa", name: "Claude", angelegt: Self.jetzt)
        let b = ClaudeVerbindung(id: "bbbbbbbbbbbbbbbbbbbbbbbb", name: "Claude Code", angelegt: Self.jetzt, zuletzt: Self.jetzt)
        await server.claudeVerbindungenEinspielen([a, b])
        let liste = try await g.dienst.claudeVerbindungenHolen()
        #expect(liste == [a, b])
        try await g.dienst.claudeVerbindungTrennen(id: a.id)
        let danach = try await g.dienst.claudeVerbindungenHolen()
        #expect(danach == [b])
        #expect(await server.claudeVerbindungen() == [b])
        // Eine Kennung, die es nicht gibt: der Server lehnt ab.
        await #expect(throws: NetzFehler.self) {
            try await g.dienst.claudeVerbindungTrennen(id: "cccccccccccccccccccccccc")
        }
        // Abgemeldet: kein Zugriff.
        await server.sitzungenBeenden()
        await #expect(throws: NetzFehler.self) {
            _ = try await g.dienst.claudeVerbindungenHolen()
        }
    }

    @Test("ServerNetz: GET und DELETE auf claude_verbindungen, Zeitpunkte aus dem Server-Format, geschützte Kennung")
    func serverNetzClaudeVerbindungen() async throws {
        let antwort = #"{"verbindungen":[{"id":"0123456789abcdef01234567","name":"Claude","angelegt":"2026-12-09T12:00:00.000Z","zuletzt":"2026-12-10T08:30:00.000Z"},{"id":"89abcdef0123456789abcdef","name":"Claude Code","angelegt":"2026-12-01T00:00:00.000Z","zuletzt":null}]}"#
        let transport = FesterTransport([(200, antwort), (200, #"{"getrennt":"0123456789abcdef01234567"}"#)])
        let netz = ServerNetz(adresse: URL(string: "https://cutr-server.at-nathan-dev.workers.dev/")!, sitzung: TokenImSpeicher("abc"), transport: transport)
        let liste = try await netz.claudeVerbindungenHolen()
        #expect(liste.count == 2)
        #expect(liste[0].name == "Claude")
        #expect(liste[0].zuletzt != nil)
        #expect(liste[1].zuletzt == nil)
        try await netz.claudeVerbindungTrennen(id: liste[0].id)
        let a = transport.anfragen
        let adressen = a.map(\.url.absoluteString)
        #expect(adressen == [
            "https://cutr-server.at-nathan-dev.workers.dev/api/v1/claude_verbindungen",
            "https://cutr-server.at-nathan-dev.workers.dev/api/v1/claude_verbindungen/0123456789abcdef01234567",
        ])
        let methoden = a.map(\.methode)
        #expect(methoden == ["GET", "DELETE"])
        #expect(a.allSatisfy { $0.kopf["Authorization"] == "Bearer abc" })
        // Eine Kennung mit Schrägstrichen kommt nie in den Weg.
        await #expect(throws: NetzFehler.self) {
            try await netz.claudeVerbindungTrennen(id: "../sitzungen/x")
        }
        let nachher = transport.anfragen.count
        #expect(nachher == 2)
    }
}
