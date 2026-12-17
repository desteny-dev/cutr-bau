import Foundation
import Testing
@testable import DrehKern

// Auftrag VK4: Posten-Leitung im Kern. Blatt, Lauf und Datei kommen vom (nachgestellten) Server an, Freigeben und Posten
// gehen mit der Version des Blatts, Absagen folgt der Tabelle in `PostZustandSatz`, der Stand am Bild kommt aus echten Dokumenten.
// Erwartete Zahlen kommen aus dem Code (Version vom Gerät, Sätze aus `PostZustandSatz`), nicht aus dem Kopf.

/// Ein Server mit einem Video, seinem Blatt und einer Datei, und ein Gerät daran.
enum PostLeitungHilfen {
    typealias H = BestandHilfen

    struct Aufbau {
        let server: TestServer
        let geraet: AbgleichHilfe.Geraet
        let video: Video
        let datei: Datei

        var dienst: AbgleichDienst { geraet.dienst }
        var netz: TestNetz { geraet.netz }
        var blattAdresse: DokumentAdresse { .postblatt(video: video.id) }
    }

    /// - Parameters:
    ///   - mitDatei: das Blatt hat die Datei gewählt (die Datei liegt immer im Lager des Kanals, außer `dateiImLager` ist falsch).
    ///   - geholt: das Gerät hat `stand` und die Dateien schon geholt (das Protokoll ist danach leer).
    static func aufbau(
        plattformen: [Plattform] = [.youtube], mitBlatt: Bool = true, mitDatei: Bool = true,
        dateiImLager: Bool = true, geholt: Bool = true, anpassen: (inout PostBlatt) -> Void = { _ in }
    ) async throws -> Aufbau {
        let server = TestServer(uhr: AbgleichHilfe.uhr)
        let video = H.video("The crack", art: .short)
        let datei = Posten.datei(kanal: video.kanalId)
        await server.einspielen([.video(video)])
        if dateiImLager { await server.dateienEinspielen(kanal: video.kanalId, [datei]) }
        if mitBlatt {
            var blatt = Posten.blatt(plattformen, datei: mitDatei ? datei : nil)
            blatt.videoId = video.id
            anpassen(&blatt)
            await server.einspielen([.postblatt(blatt)])
        }
        let geraet = try await AbgleichHilfe.geraet(server)
        if geholt {
            try await geraet.dienst.holen()
            try await geraet.dienst.dateienHolen(kanal: video.kanalId)
            await geraet.netz.protokollLeeren()
        }
        return Aufbau(server: server, geraet: geraet, video: video, datei: datei)
    }

    static func lauf(
        _ a: Aufbau, _ zustand: PostZustand, plattform: Plattform = .youtube, fehler: PostFehlerArt? = nil,
        naechsterVersuchInMinuten: Int? = nil
    ) -> PostLauf {
        var lauf = PostLauf(videoId: a.video.id, plattform: plattform, zustand: zustand, geaendertAm: Day13.jetzt)
        if let fehler { lauf.fehler = PostFehler(art: fehler, satz: "Erfundener Fehler.") }
        if let minuten = naechsterVersuchInMinuten {
            lauf.naechsterVersuchAm = Zeitpunkt(millisekunden: Day13.jetzt.millisekunden + minuten * 60_000)
        }
        return lauf
    }

    static func nach(_ minuten: Int) -> Zeitpunkt {
        Zeitpunkt(millisekunden: Day13.jetzt.millisekunden + minuten * 60_000)
    }

    static func posten(_ a: Aufbau) async throws -> PostAusgang {
        try await a.dienst.freigebenUndPosten(
            video: a.video.id, art: .short, grenzen: try Posten.grenzen(), verbindungen: Posten.verbunden([.youtube, .instagram]))
    }

    /// Ein Plan mit einem Teil, noch nichts gedreht.
    static func plan(_ a: Aufbau) -> Plan { H.plan(a.video, [H.sprechen("Hook")]) }

    /// Der Bestand dieses Videos aus dem, was das Gerät hat (Blätter, Läufe und Dateien vom Server).
    static func bestand(_ a: Aufbau) async -> VideoBestand? {
        let blaetter = await a.dienst.postblaetter
        let laeufe = await a.dienst.postlaeufe
        let dateien = await a.dienst.dateien(kanal: a.video.kanalId)
        let alle = Bestand(
            videos: [a.video], plaene: [plan(a)], drehs: [], blaetter: blaetter, laeufe: laeufe, dateien: dateien,
            jetzt: Day13.jetzt, zeitzone: Day13.wien)
        return alle[a.video.id]
    }
}

@Suite("Posten-Leitung: Blatt, Lauf, Datei, Freigeben, Absagen, Bestand")
struct PostLeitungTests {
    typealias H = BestandHilfen
    typealias L = PostLeitungHilfen

    // MARK: Blatt, Lauf und Datei kommen an

    @Test("Das Blatt kommt mit dem Holen an, ohne Blatt am Server bleibt es leer")
    func blattKommtAn() async throws {
        let a = try await L.aufbau(geholt: false)
        let vorher = await a.dienst.postblatt(video: a.video.id)
        #expect(vorher == nil)
        let geaendert = try await a.dienst.holen()
        #expect(geaendert.contains(a.blattAdresse))
        let blatt = await a.dienst.postblatt(video: a.video.id)
        #expect(blatt?.titel == "The crack")
        #expect(blatt?.dateiId == a.datei.id)
        #expect(blatt?.eingeschaltet == [.youtube])

        let ohne = try await L.aufbau(mitBlatt: false)
        let keins = try await ohne.dienst.postblattHolen(video: ohne.video.id)
        #expect(keins == nil)
        let protokoll = await ohne.netz.protokoll
        #expect(protokoll == ["GET /videos/\(ohne.video.id.text)/postblatt"])
    }

    @Test("Das Blatt lässt sich einzeln holen (der echte Server hat es nicht in stand)")
    func blattEinzelnHolen() async throws {
        let a = try await L.aufbau(geholt: false)
        let blatt = try await a.dienst.postblattHolen(video: a.video.id)
        #expect(blatt?.titel == "The crack")
        let basis = await a.dienst.basis(a.blattAdresse)
        #expect(basis?.version == 1)
        let protokoll = await a.netz.protokoll
        #expect(protokoll.contains("GET /videos/\(a.video.id.text)/postblatt"))
    }

    @Test("Läufe kommen mit stand an, Dateien mit dem Holen der Dateien, beides bleibt nach dem Neustart")
    func laufUndDateiKommenAn() async throws {
        let a = try await L.aufbau()
        var lauf = L.lauf(a, .laedt)
        lauf.fortschrittProzent = 40
        await a.server.postlaufEinspielen(lauf)
        try await a.dienst.holen()
        let laeufe = await a.dienst.laeufe(video: a.video.id)
        #expect(laeufe == [lauf])
        let dateien = await a.dienst.dateien(kanal: a.video.kanalId)
        #expect(dateien == [a.datei])

        let neu = try AbgleichDienst(speicher: a.geraet.speicher, netz: a.netz, uhr: AbgleichHilfe.uhr)
        let nachNeustartLaeufe = await neu.postlaeufe
        let nachNeustartDateien = await neu.dateien(kanal: a.video.kanalId)
        let nachNeustartBlatt = await neu.postblatt(video: a.video.id)
        #expect(nachNeustartLaeufe == [lauf])
        #expect(nachNeustartDateien == [a.datei])
        #expect(nachNeustartBlatt?.titel == "The crack")
    }

    @Test("Ein neuerer Stand des Laufs ersetzt den alten, ein älterer nicht")
    func laufWirdFortgeschrieben() async throws {
        let a = try await L.aufbau()
        let lauf = L.lauf(a, .laedt)
        await a.server.postlaufEinspielen(lauf)
        try await a.dienst.holen()
        await a.server.postlaufSetzen(lauf.id, zustand: .online, link: "https://youtube.test/watch?v=abc")
        try await a.dienst.holen()
        let derzeit = await a.dienst.laeufe(video: a.video.id)
        #expect(derzeit.count == 1)
        #expect(derzeit.first?.zustand == .online)
        #expect(derzeit.first?.link == "https://youtube.test/watch?v=abc")
    }

    // MARK: Freigeben und Posten

    @Test("Freigeben und Posten: der Server bekommt die Freigabe, dann POST mit der Version des Blatts")
    func freigebenUndPostenMitVersion() async throws {
        let a = try await L.aufbau()
        let ausgang = try await L.posten(a)
        guard case .gestartet(let laeufe) = ausgang else {
            Issue.record("erwartet: gestartet, bekommen: \(ausgang)")
            return
        }
        #expect(laeufe.count == 1)
        #expect(laeufe.first?.plattform == .youtube)
        #expect(laeufe.first?.zustand == .wartetAufPC)

        let basis = await a.dienst.basis(a.blattAdresse)
        let version = try #require(basis?.version)
        let amServer = await a.server.dokument(a.blattAdresse)
        #expect(amServer?.version == version)
        #expect(amServer?.dokument.postblatt?.freigegebenAm == Day13.jetzt)
        let protokoll = await a.netz.protokoll
        #expect(protokoll.contains("POST /videos/\(a.video.id.text)/posten version=\(version)"))
        let wartend = await a.dienst.wartend
        #expect(wartend.isEmpty)
        let imGeraet = await a.dienst.laeufe(video: a.video.id)
        #expect(imGeraet == laeufe)
    }

    @Test("Ein zweites Posten legt keinen zweiten Lauf an")
    func zweitesPostenGibtDieselben() async throws {
        let a = try await L.aufbau(plattformen: [.youtube, .instagram])
        let erste = try await L.posten(a)
        let zweite = try await L.posten(a)
        guard case .gestartet(let eins) = erste, case .gestartet(let zwei) = zweite else {
            Issue.record("erwartet: zweimal gestartet, bekommen: \(erste), \(zweite)")
            return
        }
        #expect(eins.count == 2)
        #expect(zwei.map(\.id) == eins.map(\.id))
        let amServer = await a.server.postlaeufe(video: a.video.id)
        #expect(amServer.count == eins.count)
    }

    @Test("Ohne Netz bleibt die Freigabe vorgemerkt und geht beim nächsten Mal mit")
    func freigebenOhneNetz() async throws {
        let a = try await L.aufbau()
        await a.netz.netzAus()
        let ohne = try await L.posten(a)
        guard case .keinNetz = ohne else {
            Issue.record("erwartet: keinNetz, bekommen: \(ohne)")
            return
        }
        let wartend = await a.dienst.wartend
        #expect(wartend.count == 1)
        let lokal = await a.dienst.postblatt(video: a.video.id)
        #expect(lokal?.freigegebenAm == Day13.jetzt)

        await a.netz.netzAn()
        let mit = try await L.posten(a)
        guard case .gestartet(let laeufe) = mit else {
            Issue.record("erwartet: gestartet, bekommen: \(mit)")
            return
        }
        #expect(laeufe.count == 1)
        let danach = await a.dienst.wartend
        #expect(danach.isEmpty)
    }

    @Test("Freigeben geht nicht ohne Datei, ohne Blatt oder mit einer Datei, die es nicht gibt, und sagt den Satz")
    func freigebenGehtNicht() async throws {
        let ohneDatei = try await L.aufbau(mitDatei: false)
        let a1 = try await L.posten(ohneDatei)
        #expect(a1 == .abgelehnt(BlattFehler.keineDatei.satz))
        let ohneLager = try await L.aufbau(dateiImLager: false)
        let a2 = try await L.posten(ohneLager)
        #expect(a2 == .abgelehnt(BlattFehler.keineDatei.satz))
        let ohneBlatt = try await L.aufbau(mitBlatt: false)
        let a3 = try await L.posten(ohneBlatt)
        guard case .abgelehnt(let satz) = a3 else {
            Issue.record("erwartet: abgelehnt, bekommen: \(a3)")
            return
        }
        #expect(satz.contains("noch kein Post-Blatt"))
        for a in [ohneDatei, ohneLager, ohneBlatt] {
            let protokoll = await a.netz.protokoll
            #expect(!protokoll.contains(where: { $0.hasPrefix("POST ") }))
            let wartend = await a.dienst.wartend
            #expect(wartend.isEmpty)
        }
    }

    @Test("Der Server weist ab, wenn die Version nicht stimmt: der Satz kommt zurück, kein Lauf entsteht")
    func versionStimmtNicht() async throws {
        let a = try await L.aufbau()
        guard case .gestartet = try await L.posten(a) else {
            Issue.record("erwartet: gestartet")
            return
        }
        let alt = try await a.netz.postenStarten(video: a.video.id, version: 99)
        guard case .abgewiesen(let satz, _) = alt else {
            Issue.record("erwartet: abgewiesen, bekommen: \(alt)")
            return
        }
        #expect(satz.contains("geändert"))
        let laeufe = await a.server.postlaeufe(video: a.video.id)
        #expect(laeufe.count == 1)
    }

    // MARK: Blatt ändern

    @Test("Blatt ändern: vorgemerkt, gesendet, am Server eine Version höher")
    func blattAendern() async throws {
        let a = try await L.aufbau()
        let vorher = await a.dienst.basis(a.blattAdresse)
        let ausgang = try await a.dienst.blattAendern(video: a.video.id, .titel("The crack, neu"))
        #expect(ausgang == .vorgemerkt)
        let lokal = await a.dienst.postblatt(video: a.video.id)
        #expect(lokal?.titel == "The crack, neu")
        let ende = await a.dienst.senden()
        #expect(ende == .fertig(1))
        let amServer = await a.server.dokument(a.blattAdresse)
        #expect(amServer?.dokument.postblatt?.titel == "The crack, neu")
        let erwartet = try #require(vorher?.version) + 1
        #expect(amServer?.version == erwartet)
    }

    @Test("Blatt ändern bei einem Konflikt: beide Änderungen bleiben (Titel vom Gerät, Beschreibung von Claude)")
    func blattKonflikt() async throws {
        let a = try await L.aufbau()
        _ = try await a.dienst.blattAendern(video: a.video.id, .titel("Mein Titel"))
        var vonClaude = try #require(await a.server.dokument(a.blattAdresse)?.dokument.postblatt)
        vonClaude.beschreibung = "Von Claude"
        await a.server.schreibenOhnePruefung(.postblatt(vonClaude))
        let ende = await a.dienst.senden()
        #expect(ende == .fertig(1))
        let amServer = await a.server.dokument(a.blattAdresse)?.dokument.postblatt
        #expect(amServer?.titel == "Mein Titel")
        #expect(amServer?.beschreibung == "Von Claude")
    }

    @Test("Ein Zeitpunkt, der zu früh ist, wird mit dem Satz abgelehnt, nichts wird vorgemerkt")
    func zeitZuFrueh() async throws {
        let a = try await L.aufbau()
        let zuFrueh = L.nach(1)
        let erwartet = try #require(PostZeit.satzZuFrueh(zuFrueh, jetzt: Day13.jetzt, zeitzone: Day13.wien))
        let ausgang = try await a.dienst.blattAendern(video: a.video.id, .zeitpunkt(zuFrueh), zeitzone: Day13.wien)
        #expect(ausgang == .abgelehnt(erwartet))
        let wartend = await a.dienst.wartend
        #expect(wartend.isEmpty)
        let gut = try await a.dienst.blattAendern(video: a.video.id, .zeitpunkt(L.nach(120)), zeitzone: Day13.wien)
        #expect(gut == .vorgemerkt)
    }

    @Test("Ein festes Blatt lehnt Änderungen ab, nach dem Absagen geht es wieder (und ist ein Entwurf)")
    func festesBlatt() async throws {
        let a = try await L.aufbau()
        guard case .gestartet = try await L.posten(a) else {
            Issue.record("erwartet: gestartet")
            return
        }
        let fest = try await a.dienst.blattAendern(video: a.video.id, .titel("Neu"))
        #expect(fest == .abgelehnt(BlattFehler.fest.satz))
        let zurueck = try await a.dienst.blattZuruecknehmen(video: a.video.id)
        #expect(zurueck == .abgelehnt(BlattFehler.fest.satz))

        let abgesagt = try await a.dienst.absagen(video: a.video.id, plattform: .youtube)
        #expect(abgesagt == .abgesagt(satz: nil))
        let frei = try await a.dienst.blattAendern(video: a.video.id, .titel("Neu"))
        #expect(frei == .vorgemerkt)
        let blatt = await a.dienst.postblatt(video: a.video.id)
        #expect(blatt?.titel == "Neu")
        #expect(blatt?.freigegebenAm == nil)
    }

    @Test("Der Server lehnt eine Änderung am festen Blatt mit 409 ab: sie landet in „nicht übernommen“ mit dem Satz")
    func festAmServer() async throws {
        let a = try await L.aufbau { $0.freigegebenAm = Day13.jetzt }
        _ = try await a.dienst.blattAendern(video: a.video.id, .titel("Zu spät"))
        var lauf = L.lauf(a, .wartetAufPC)
        lauf.postblattVersion = await a.server.dokument(a.blattAdresse)?.version
        await a.server.postlaufEinspielen(lauf)
        let ende = await a.dienst.senden()
        #expect(ende == .fertig(0))
        let nicht = await a.dienst.nichtUebernommen
        #expect(nicht.count == 1)
        #expect(nicht.first?.grund == .abgelehnt(status: 409, text: BlattFehler.fest.satz))
        let amServer = await a.server.dokument(a.blattAdresse)?.dokument.postblatt
        #expect(amServer?.titel == "The crack")
    }

    @Test("Vorschlag von Claude übernehmen: Titel und Beschreibung ins Blatt, der Vorschlag weg; verwerfen: nur der Vorschlag weg")
    func vorschlag() async throws {
        let vorschlag = PostVorschlag(titel: "Der Riss", beschreibung: "Was im Boden steckt.", vorgeschlagenAm: Day13.jetzt)
        let a = try await L.aufbau { $0.vorschlag = vorschlag }
        let ausgang = try await a.dienst.postVorschlag(video: a.video.id, uebernehmen: true)
        #expect(ausgang == .vorgemerkt)
        let blatt = await a.dienst.postblatt(video: a.video.id)
        #expect(blatt?.titel == "Der Riss")
        #expect(blatt?.beschreibung == "Was im Boden steckt.")
        #expect(blatt?.vorschlag == nil)
        let ende = await a.dienst.senden()
        #expect(ende == .fertig(1))
        let nochmal = try await a.dienst.postVorschlag(video: a.video.id, uebernehmen: true)
        #expect(nochmal == .abgelehnt("Es gibt keinen Vorschlag von Claude."))

        let b = try await L.aufbau { $0.vorschlag = vorschlag }
        let verwerfen = try await b.dienst.postVorschlag(video: b.video.id, uebernehmen: false)
        #expect(verwerfen == .vorgemerkt)
        let beiB = await b.dienst.postblatt(video: b.video.id)
        #expect(beiB?.titel == "The crack")
        #expect(beiB?.vorschlag == nil)
    }

    // MARK: Absagen

    @Test("Absagen in jedem Zustand nach der Tabelle: erlaubt oder der Satz warum nicht")
    func absagenTabelle() {
        let jetzt = Day13.jetzt
        func lauf(_ zustand: PostZustand, fehler: PostFehlerArt? = nil, versuchInMinuten: Int? = nil) -> PostLauf {
            var l = PostLauf(videoId: Kennung(), plattform: .youtube, zustand: zustand, geaendertAm: jetzt)
            if let fehler { l.fehler = PostFehler(art: fehler, satz: "Erfundener Fehler.") }
            if let minuten = versuchInMinuten { l.naechsterVersuchAm = L.nach(minuten) }
            return l
        }
        let erlaubt: [PostZustand] = [.freigegeben, .wartetAufPC, .laedt, .bereit, .inTiktokFertigstellen, .abgesagt]
        for zustand in erlaubt {
            #expect(PostZustandSatz.absagenErlaubt(lauf(zustand), jetzt: jetzt), "\(zustand) darf abgesagt werden")
            #expect(PostZustandSatz.absagenGrund(lauf(zustand), jetzt: jetzt) == nil)
        }
        #expect(!PostZustandSatz.absagenErlaubt(lauf(.online), jetzt: jetzt))
        #expect(PostZustandSatz.absagenGrund(lauf(.online), jetzt: jetzt) == "Dieser Post ist schon online. Cutr löscht nichts bei YouTube.")
        #expect(!PostZustandSatz.absagenErlaubt(lauf(.wirdVeroeffentlicht), jetzt: jetzt))
        #expect(PostZustandSatz.absagenGrund(lauf(.wirdVeroeffentlicht), jetzt: jetzt)
                == "Dieser Post wird gerade veröffentlicht. Absagen geht jetzt nicht mehr. Cutr löscht nichts bei YouTube.")

        // Fehler: endgültig (kein neuer Versuch) und „neu verbinden“ ja, solange ein neuer Versuch wartet nein.
        #expect(PostZustandSatz.absagenErlaubt(lauf(.fehler, fehler: .voruebergehend), jetzt: jetzt))
        #expect(PostZustandSatz.absagenErlaubt(lauf(.fehler, fehler: .abgelehnt), jetzt: jetzt))
        #expect(PostZustandSatz.absagenErlaubt(lauf(.fehler, fehler: .dateiPasstNicht), jetzt: jetzt))
        #expect(PostZustandSatz.absagenErlaubt(lauf(.fehler, fehler: .neuVerbinden), jetzt: jetzt))
        #expect(PostZustandSatz.absagenErlaubt(lauf(.fehler, fehler: .neuVerbinden, versuchInMinuten: 5), jetzt: jetzt))
        #expect(!PostZustandSatz.absagenErlaubt(lauf(.fehler, fehler: .voruebergehend, versuchInMinuten: 5), jetzt: jetzt))
        #expect(!PostZustandSatz.absagenErlaubt(lauf(.fehler, fehler: .voruebergehend, versuchInMinuten: -1), jetzt: jetzt))
        #expect(!PostZustandSatz.absagenErlaubt(lauf(.fehler, fehler: .abgelehnt, versuchInMinuten: 5), jetzt: jetzt))
        let wartet = lauf(.fehler, fehler: .voruebergehend, versuchInMinuten: 5)
        let uhrzeit = PostZeit.ortszeit(L.nach(5), zeitzone: Day13.wien).uhrzeit
        #expect(PostZustandSatz.absagenGrund(wartet, jetzt: jetzt, zeitzone: Day13.wien)
                == "Cutr versucht es um \(uhrzeit) noch einmal. Absagen geht danach.")
    }

    @Test("Absagen über den Dienst: Server-Antwort, Lauf im Gerät, kein Weg zum Server, wenn die Regel nein sagt")
    func absagenImDienst() async throws {
        let a = try await L.aufbau()
        let laedt = L.lauf(a, .laedt)
        await a.server.postlaufEinspielen(laedt)
        try await a.dienst.holen()
        await a.netz.protokollLeeren()
        let ausgang = try await a.dienst.absagen(video: a.video.id, plattform: .youtube)
        #expect(ausgang == .abgesagt(satz: nil))
        let protokoll = await a.netz.protokoll
        #expect(protokoll == ["POST /videos/\(a.video.id.text)/posten/youtube/absagen"])
        let imGeraet = await a.dienst.laeufe(video: a.video.id)
        #expect(imGeraet.first?.zustand == .abgesagt)
        let nochmal = try await a.dienst.absagen(video: a.video.id, plattform: .youtube)
        #expect(nochmal == .abgesagt(satz: nil))

        // Online: Cutr löscht nichts bei der Plattform; der Satz kommt ohne Weg zum Server.
        let b = try await L.aufbau()
        await b.server.postlaufEinspielen(L.lauf(b, .online))
        try await b.dienst.holen()
        await b.netz.protokollLeeren()
        let online = try await b.dienst.absagen(video: b.video.id, plattform: .youtube)
        #expect(online == .abgelehnt("Dieser Post ist schon online. Cutr löscht nichts bei YouTube."))
        let keinWeg = await b.netz.protokoll
        #expect(keinWeg.isEmpty)

        // TikTok und Pinterest gibt es hier nicht.
        let tiktok = try await b.dienst.absagen(video: b.video.id, plattform: .tiktok)
        #expect(tiktok == .abgelehnt("TikTok gibt es hier noch nicht."))

        // Ohne Lauf am Server: 404 als Satz.
        let c = try await L.aufbau()
        let keiner = try await c.dienst.absagen(video: c.video.id, plattform: .instagram)
        #expect(keiner == .abgelehnt("Es gibt keinen Post-Lauf."))
    }

    @Test("Ein Lauf im endgültigen Fehler bei „Link suchen“: Absagen geht, der Satz sagt, dass Cutr nicht sicher weiß")
    func absagenImEndfehler() async throws {
        let a = try await L.aufbau()
        let fehler = L.lauf(a, .fehler, fehler: .voruebergehend)
        await a.server.postlaufEinspielen(fehler, nachsehen: true)
        try await a.dienst.holen()
        let ausgang = try await a.dienst.absagen(video: a.video.id, plattform: .youtube)
        let satz = PostZustandSatz.absagenUnsicherSatz(.youtube)
        #expect(ausgang == .abgesagt(satz: satz))
        #expect(satz.contains("nicht sicher"))
        #expect(satz.contains("YouTube"))
        let imGeraet = await a.dienst.laeufe(video: a.video.id)
        #expect(imGeraet.first?.zustand == .abgesagt)

        // Ein Fehler vor dem Veröffentlichen (Datei passt nicht): abgesagt, ohne den Satz.
        let b = try await L.aufbau()
        await b.server.postlaufEinspielen(L.lauf(b, .fehler, fehler: .dateiPasstNicht))
        try await b.dienst.holen()
        let ohneSatz = try await b.dienst.absagen(video: b.video.id, plattform: .youtube)
        #expect(ohneSatz == .abgesagt(satz: nil))
    }

    @Test("Absagen, solange ein neuer Versuch wartet: der Satz mit der Uhrzeit, ohne Weg zum Server")
    func absagenWennNeuerVersuchWartet() async throws {
        let a = try await L.aufbau()
        await a.server.postlaufEinspielen(L.lauf(a, .fehler, fehler: .voruebergehend, naechsterVersuchInMinuten: 5))
        try await a.dienst.holen()
        await a.netz.protokollLeeren()
        let ausgang = try await a.dienst.absagen(video: a.video.id, plattform: .youtube, zeitzone: Day13.wien)
        let uhrzeit = PostZeit.ortszeit(L.nach(5), zeitzone: Day13.wien).uhrzeit
        #expect(ausgang == .abgelehnt("Cutr versucht es um \(uhrzeit) noch einmal. Absagen geht danach."))
        let protokoll = await a.netz.protokoll
        #expect(protokoll.isEmpty)
    }

    // MARK: Sätze

    @Test("Sätze zum Lauf: kurz fürs Video, ausführlich in der Zeile, der Hinweis des Servers als Zusatz")
    func saetze() {
        let jetzt = Day13.jetzt
        func lauf(_ zustand: PostZustand) -> PostLauf {
            PostLauf(videoId: Kennung(), plattform: .youtube, zustand: zustand, geaendertAm: jetzt)
        }
        #expect(PostZustandSatz.kurzSatz(lauf(.laedt), jetzt: jetzt) == "Wird gerade hochgeladen")
        #expect(PostZustandSatz.kurzSatz(lauf(.wirdVeroeffentlicht), jetzt: jetzt) == "Wird gerade veröffentlicht")
        #expect(PostZustandSatz.kurzSatz(lauf(.wartetAufPC), jetzt: jetzt) == "Wartet auf den PC")

        var hinweis = lauf(.laedt)
        hinweis.fortschrittProzent = 40
        hinweis.hinweis = "YouTube braucht heute länger als sonst."
        let anzeige = PostZustandSatz.anzeige(hinweis, jetzt: jetzt)
        #expect(anzeige.satz == "Lädt 40 %")
        #expect(anzeige.zusatz == "YouTube braucht heute länger als sonst.")
        #expect(anzeige.schritt == .absagen)

        // Beim Fehler gilt der Satz der Plattform, nicht der Hinweis.
        var fehler = lauf(.fehler)
        fehler.fehler = PostFehler(art: .abgelehnt, satz: "YouTube hat das Video abgelehnt.")
        fehler.hinweis = "nicht zeigen"
        let fehlerAnzeige = PostZustandSatz.anzeige(fehler, jetzt: jetzt)
        #expect(fehlerAnzeige.satz == "Fehler · abgelehnt")
        #expect(fehlerAnzeige.zusatz == "YouTube hat das Video abgelehnt.")

        // Endgültig nicht erreichbar: erneut versuchen, daneben Absagen. Wartet ein neuer Versuch: nur der Satz mit der Zeit.
        var nichtErreichbar = lauf(.fehler)
        nichtErreichbar.fehler = PostFehler(art: .voruebergehend, satz: "YouTube antwortet nicht.")
        let endgueltig = PostZustandSatz.anzeige(nichtErreichbar, jetzt: jetzt)
        #expect(endgueltig.satz == "Fehler · nicht erreichbar")
        #expect(endgueltig.schritt == .erneutVersuchen)
        #expect(endgueltig.weitererSchritt == .absagen)
        nichtErreichbar.naechsterVersuchAm = L.nach(5)
        let wartet = PostZustandSatz.anzeige(nichtErreichbar, jetzt: jetzt, zeitzone: Day13.wien)
        #expect(wartet.satz.hasPrefix("Fehler · neuer Versuch um "))
        #expect(wartet.schritt == nil)
        #expect(wartet.weitererSchritt == nil)
    }

    @Test("Fehler vom Netz werden zu einem Satz im Ausgang")
    func fehlerAlsSatz() async throws {
        let a = try await L.aufbau()
        await a.netz.netzAus()
        let ohneNetz = try await a.dienst.absagen(video: a.video.id, plattform: .youtube)
        guard case .keinNetz(let satz) = ohneNetz else {
            Issue.record("erwartet: keinNetz, bekommen: \(ohneNetz)")
            return
        }
        #expect(!satz.isEmpty)
        await a.netz.netzAn()
        await a.server.sitzungenBeenden()
        let abgemeldet = try await a.dienst.absagen(video: a.video.id, plattform: .youtube)
        #expect(abgemeldet == .abgemeldet)
    }

    // MARK: Takt

    @Test("Takt: alle 5 s, solange ein Lauf läuft, sonst wie bisher")
    func takt() async throws {
        let t0 = Day13.jetzt
        let vor5 = Zeitpunkt(millisekunden: t0.millisekunden + Nachfragen.postTaktMs - 1)
        let nach5 = Zeitpunkt(millisekunden: t0.millisekunden + Nachfragen.postTaktMs)
        func lauf(_ zustand: PostZustand) -> PostLauf {
            PostLauf(videoId: Kennung(), plattform: .youtube, zustand: zustand, geaendertAm: t0)
        }
        #expect(Nachfragen.postTaktMs == 5_000)
        for zustand in PostZustand.allCases {
            let erwartet: Int? = zustand.istAktiv ? Nachfragen.postTaktMs : nil
            #expect(Nachfragen.taktMs(auftraege: [], laeufe: [lauf(zustand)]) == erwartet, "\(zustand)")
        }
        #expect(Nachfragen.taktMs(auftraege: [], laeufe: []) == nil)
        let laeuft = [lauf(.online), lauf(.laedt)]
        #expect(!Nachfragen.jetzt(.takt, auftraege: [], laeufe: laeuft, zuletzt: t0, jetzt: vor5))
        #expect(Nachfragen.jetzt(.takt, auftraege: [], laeufe: laeuft, zuletzt: t0, jetzt: nach5))
        #expect(Nachfragen.jetzt(.takt, auftraege: [], laeufe: laeuft, zuletzt: nil, jetzt: t0))
        // Ohne laufenden Lauf bleibt es beim alten Takt: nichts ohne offenen Auftrag, 30 s mit.
        let fertig = [lauf(.online), lauf(.abgesagt)]
        #expect(!Nachfragen.jetzt(.takt, auftraege: [], laeufe: fertig, zuletzt: t0, jetzt: nach5))
        let offen = ClaudeAuftrag(videoId: Kennung(), art: .planErstellen, status: .offen, angelegtAm: t0)
        #expect(Nachfragen.taktMs(auftraege: [offen], laeufe: fertig) == Nachfragen.taktOffenMs)
        #expect(Nachfragen.taktMs(auftraege: [offen], laeufe: [lauf(.laedt)]) == Nachfragen.postTaktMs)
        // Start und Vordergrund fragen immer.
        #expect(Nachfragen.jetzt(.start, auftraege: [], laeufe: [], zuletzt: t0, jetzt: t0))
    }

    @Test("Der Dienst sagt den Takt aus seinen Läufen: 5 s solange einer läuft, danach keiner")
    func taktImDienst() async throws {
        let a = try await L.aufbau()
        let ohne = await a.dienst.nachfragenAlleMs
        #expect(ohne == nil)
        let lauf = L.lauf(a, .laedt)
        await a.server.postlaufEinspielen(lauf)
        try await a.dienst.holen()
        let laeuft = await a.dienst.nachfragenAlleMs
        #expect(laeuft == Nachfragen.postTaktMs)
        await a.server.postlaufSetzen(lauf.id, zustand: .online, link: "https://youtube.test/watch?v=abc")
        try await a.dienst.holen()
        let fertig = await a.dienst.nachfragenAlleMs
        #expect(fertig == nil)
    }

    // MARK: Bestand aus echten Dokumenten

    @Test("Vom Fertig über das Wartet zum Online: Blatt, Lauf und Datei vom Server bestimmen den Stand am Bild")
    func bestandVomFertigZumOnline() async throws {
        let a = try await L.aufbau()

        let fertig = try #require(await L.bestand(a))
        #expect(fertig.bildStand == .fertig)
        #expect(fertig.postSatz == nil)
        #expect(fertig.postZeit == nil)

        let ausgang = try await L.posten(a)
        guard case .gestartet(let laeufe) = ausgang, let lauf = laeufe.first else {
            Issue.record("erwartet: gestartet, bekommen: \(ausgang)")
            return
        }
        let wartetAufPC = try #require(await L.bestand(a))
        #expect(wartetAufPC.bildStand == .wartet)
        #expect(wartetAufPC.postSatz == "Wartet auf den PC")

        await a.server.postlaufSetzen(lauf.id, zustand: .laedt)
        try await a.dienst.holen()
        let laedt = try #require(await L.bestand(a))
        #expect(laedt.bildStand == .wartet)
        #expect(laedt.postSatz == "Wird gerade hochgeladen")
        let taktLaeuft = await a.dienst.nachfragenAlleMs
        #expect(taktLaeuft == Nachfragen.postTaktMs)

        await a.server.postlaufSetzen(lauf.id, zustand: .online, link: "https://youtube.test/watch?v=abc")
        try await a.dienst.holen()
        let online = try #require(await L.bestand(a))
        #expect(online.bildStand == .online)
        #expect(online.postSatz == nil)
        let taktFertig = await a.dienst.nachfragenAlleMs
        #expect(taktFertig == nil)
    }

    @Test("Eine gewählte Datei zählt nur, wenn es sie im Lager des Kanals gibt")
    func bestandDateiMussDaSein() async throws {
        let ohneLager = try await L.aufbau(dateiImLager: false)
        let ohneBlatt = try await L.aufbau(mitBlatt: false)
        let vergleich = try #require(await L.bestand(ohneBlatt))
        let ohne = try #require(await L.bestand(ohneLager))
        #expect(ohne.bildStand == vergleich.bildStand)
        #expect(ohne.bildStand != .fertig)

        let mit = try await L.aufbau()
        let fertig = try #require(await L.bestand(mit))
        #expect(fertig.bildStand == .fertig)
    }

    @Test("Satz und Zeit zum Post: der erste haltende Lauf gibt den Satz, der früheste geplante Zeitpunkt die Zeit")
    func bestandSatzUndZeit() {
        let video = H.video("Plan", art: .short)
        let blatt = H.blatt(video, mitDatei: true)
        let spaet = L.nach(180)
        let frueh = L.nach(60)
        let youtube = PostLauf(videoId: video.id, plattform: .youtube, zustand: .bereit, geplantFuer: spaet, geaendertAm: Day13.jetzt)
        let instagram = PostLauf(videoId: video.id, plattform: .instagram, zustand: .bereit, geplantFuer: frueh, geaendertAm: Day13.jetzt)
        let bestand = Bestand(
            videos: [video], plaene: [], drehs: [], blaetter: [blatt], laeufe: [youtube, instagram],
            jetzt: Day13.jetzt, zeitzone: Day13.wien)
        let eintrag = bestand[video.id]
        #expect(eintrag?.bildStand == .wartet)
        #expect(eintrag?.postZeit == frueh)
        let erwartet = PostZustandSatz.kurzSatz(youtube, jetzt: Day13.jetzt, zeitzone: Day13.wien)
        #expect(eintrag?.postSatz == erwartet)
        #expect(erwartet.hasPrefix("Geplant"))

        // Ist die Zeit schon da, steht dort „Wird veröffentlicht“ statt einer Zeit.
        let jetztDran = PostLauf(videoId: video.id, plattform: .youtube, zustand: .bereit, geplantFuer: L.nach(-1), geaendertAm: Day13.jetzt)
        let danach = Bestand(
            videos: [video], plaene: [], drehs: [], blaetter: [blatt], laeufe: [jetztDran],
            jetzt: Day13.jetzt, zeitzone: Day13.wien)
        #expect(danach[video.id]?.postSatz == "Wird veröffentlicht")
    }

    @Test("Je Plattform zählt der neueste Lauf: ein abgesagter Lauf nach einem Fehler lässt den Satz verschwinden")
    func bestandNeuesterLauf() async throws {
        let a = try await L.aufbau()
        let fehler = L.lauf(a, .fehler, fehler: .voruebergehend)
        await a.server.postlaufEinspielen(fehler, nachsehen: true)
        try await a.dienst.holen()
        let imFehler = try #require(await L.bestand(a))
        #expect(imFehler.bildStand == .fertig)
        #expect(imFehler.postSatz == "Fehler · nicht erreichbar")

        let ausgang = try await a.dienst.absagen(video: a.video.id, plattform: .youtube)
        #expect(ausgang == .abgesagt(satz: PostZustandSatz.absagenUnsicherSatz(.youtube)))
        let abgesagt = try #require(await L.bestand(a))
        #expect(abgesagt.bildStand == .fertig)
        #expect(abgesagt.postSatz == nil)
    }

    // MARK: Link, TikTok

    @Test("Link eintragen und TikTok „gepostet“ stehen danach im Video und gehen mit der Schlange zum Server")
    func linkUndTiktok() async throws {
        let a = try await L.aufbau()
        let link = try await a.dienst.linkEintragen(
            video: a.video.id, plattform: .youtube, link: "https://youtube.test/watch?v=abc", am: Day13.jetzt)
        #expect(link == .vorgemerkt)
        let tiktok = try await a.dienst.tiktokGepostet(video: a.video.id, am: Day13.jetzt)
        #expect(tiktok == .vorgemerkt)
        let lokal = await a.dienst.dokument(.video(a.video.id))?.video
        #expect(Set(lokal?.posts.map(\.plattform) ?? []) == [.youtube, .tiktok])
        let beiYoutube = lokal?.posts.first { $0.plattform == .youtube }
        let beiTiktok = lokal?.posts.first { $0.plattform == .tiktok }
        #expect(beiYoutube?.link == "https://youtube.test/watch?v=abc")
        #expect(beiTiktok != nil)
        #expect(beiTiktok?.link == nil)
        let wartend = await a.dienst.wartend
        let ende = await a.dienst.senden()
        #expect(ende == .fertig(wartend.count))
        let amServer = await a.server.dokument(.video(a.video.id))?.dokument.video
        #expect(Set(amServer?.posts.map(\.plattform) ?? []) == [.youtube, .tiktok])
        // Mit Posts im Video ist es online.
        let stand = Stand.von(video: try #require(amServer), plan: L.plan(a))
        #expect(stand == .online)
    }

    // MARK: Verbindungen

    @Test("Verbindungen: holen, starten (Einmal-Adresse), trennen; ohne Netz ein Fehler")
    func verbindungen() async throws {
        let a = try await L.aufbau()
        let kanal = a.video.kanalId
        let verbunden = Verbindung(plattform: .youtube, status: .verbunden, name: "DESTENY")
        await a.server.verbindungenEinspielen(kanal: kanal, [verbunden])
        let liste = try await a.dienst.verbindungenHolen(kanal: kanal)
        #expect(liste == [verbunden])

        let start = try await a.dienst.verbindungStarten(kanal: kanal, plattform: .instagram)
        #expect(start.adresse.hasPrefix("https://cutr.test/verbindung/"))
        #expect(start.giltBis > Day13.jetzt)

        let dienst = a.dienst
        await #expect(throws: NetzFehler.self) {
            _ = try await dienst.verbindungStarten(kanal: kanal, plattform: .tiktok)
        }

        let getrennt = try await a.dienst.verbindungTrennen(kanal: kanal, plattform: .youtube)
        #expect(getrennt == VerbindungGetrennt(plattform: .youtube, widerruf: .ok))
        let danach = try await a.dienst.verbindungenHolen(kanal: kanal)
        #expect(danach.first?.status == .getrennt)

        await a.netz.netzAus()
        await #expect(throws: NetzFehler.self) {
            _ = try await dienst.verbindungenHolen(kanal: kanal)
        }
    }
}
