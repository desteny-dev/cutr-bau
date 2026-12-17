import Foundation
import Testing
@testable import DrehKern

@Suite("Abgleich auf dem Gerät")
struct AbgleichTests {
    typealias H = AbgleichHilfe

    @Test("Beispiel aus Auftrag 11: Flugmodus, Claude schreibt Version 5, Titel kommt durch, Teil 5 löschen nicht")
    func beispielDay13() async throws {
        let (server, g) = try await H.day13()
        #expect(await g.dienst.basis(H.planAdresse)?.version == 4)

        // Flugmodus: Titel von Teil 2 ändern, Teil 5 löschen. Sofort auf dem Gerät sichtbar.
        await g.netz.netzAus()
        try await g.dienst.ausfuehren(Schritt(.teilAendern(video: H.videoId, teil: H.teil2, feld: .titel("Stand nach Tag 12 – neu"))))
        try await g.dienst.ausfuehren(Schritt(.teilLoeschen(video: H.videoId, teil: H.teil5)))
        let lokal = await g.dienst.dokument(H.planAdresse)
        #expect(H.titel(H.teil2, in: lokal) == "Stand nach Tag 12 – neu")
        #expect(H.titel(H.teil5, in: lokal) == nil)
        #expect(await g.dienst.senden() == .keinNetz("Flugmodus"))
        #expect(await g.dienst.wartend.count == 2)

        // Inzwischen schreibt Claude den Plan neu (Version 5): Teil 2 gibt es, Teil 5 nicht.
        var claude = try H.plan()
        claude.abschnitte[1].teile.removeAll { $0.id == H.teil5 }
        claude.abschnitte[0].teile[0].titel = "Hook von Claude"
        #expect(await server.schreibenOhnePruefung(.plan(claude)) == 5)

        // Wieder Netz.
        await g.netz.netzAn()
        #expect(await g.dienst.senden() == .fertig(1))
        #expect(await g.netz.protokoll == ["PUT \(H.planAdresse.weg) basis=4", "PUT \(H.planAdresse.weg) basis=5"])

        let aufServer = try #require(await server.dokument(H.planAdresse))
        #expect(aufServer.version == 6)
        #expect(H.titel(H.teil2, in: aufServer.dokument) == "Stand nach Tag 12 – neu")
        #expect(H.titel(H.teil1, in: aufServer.dokument) == "Hook von Claude")
        #expect(H.titel(H.teil5, in: aufServer.dokument) == nil)
        #expect(aufServer.dokument.plan?.version == 6)

        // „Teil 5 löschen“ geht nicht mehr: in der Liste „nicht übernommen“, nicht still verschwunden.
        let liste = await g.dienst.nichtUebernommen
        #expect(liste.count == 1)
        #expect(liste.first?.schritt.aenderung == .teilLoeschen(video: H.videoId, teil: H.teil5))
        #expect(liste.first?.grund == .gehtNichtMehr(.teilFehlt(H.teil5)))
        #expect(await g.dienst.wartend.isEmpty)
        #expect(await g.dienst.basis(H.planAdresse)?.version == 6)
        #expect(await g.dienst.dokument(H.planAdresse) == aufServer.dokument)

        // Gelesen: Liste leer (auch nach dem Speichern).
        try await g.dienst.nichtUebernommenGelesen()
        #expect(try g.speicher.schlangeLesen()?.nichtUebernommen.isEmpty == true)
    }

    @Test("Drei Schritte ohne Netz werden später in der richtigen Reihenfolge gesendet")
    func dreiSchritteReihenfolge() async throws {
        let (server, g) = try await H.day13()
        await g.netz.netzAus()
        let neuerTeil = Teil(titel: "Neuer Teil", art: .sprechen)
        let s1 = Schritt(.videoAendern(video: H.videoId, feld: .titel("Day 13 – Der Riss")))
        let s2 = Schritt(.teilAendern(video: H.videoId, teil: H.teil1, feld: .text(["Erster Satz."])))
        let s3 = Schritt(.teilEinfuegen(video: H.videoId, abschnitt: try H.plan().abschnitte[0].id, teil: neuerTeil, nach: H.teil1))
        for s in [s1, s2, s3] { try await g.dienst.ausfuehren(s) }
        #expect(await g.dienst.senden() == .keinNetz("Flugmodus"))
        #expect(await g.netz.protokoll.isEmpty)
        #expect(await g.dienst.wartend.map(\.id) == [s1.id, s2.id, s3.id])

        await g.netz.netzAn()
        #expect(await g.dienst.senden() == .fertig(3))
        #expect(await g.netz.protokoll == [
            "PUT \(H.videoAdresse.weg) basis=1",
            "PUT \(H.planAdresse.weg) basis=4",
            "PUT \(H.planAdresse.weg) basis=5",
        ])
        let plan = try #require(await server.dokument(H.planAdresse)?.dokument.plan)
        #expect(plan.version == 6)
        #expect(plan.abschnitte[0].teile.map(\.id).prefix(2) == [H.teil1, neuerTeil.id])
        #expect(plan.abschnitte[0].teile[0].text == ["Erster Satz."])
        #expect(await server.dokument(H.videoAdresse)?.dokument.video?.titel == "Day 13 – Der Riss")
        #expect(await g.dienst.nichtUebernommen.isEmpty)
    }

    @Test("Neustart der App mit voller Schlange: nichts geht verloren, danach wird gesendet")
    func neustartMitVollerSchlange() async throws {
        let (server, g) = try await H.day13()
        await g.netz.netzAus()
        let s1 = Schritt(.teilAendern(video: H.videoId, teil: H.teil2, feld: .titel("Nach Neustart")))
        let s2 = Schritt(.postEintragen(video: H.videoId, post: Post(plattform: .youtube, zeit: H.jetzt)))
        let s3 = Schritt(.zumSchnittUebergeben(video: H.videoId, am: H.jetzt))
        for s in [s1, s2, s3] { try await g.dienst.ausfuehren(s) }
        let vorher = await g.dienst.dokumente

        // Die App wird beendet; ein neuer Dienst liest denselben Speicher.
        let netz2 = TestNetz(server: server)
        try await netz2.schnellAnmelden()
        let neu = try AbgleichDienst(speicher: g.speicher, netz: netz2, uhr: H.uhr)
        #expect(await neu.wartend.map(\.id) == [s1.id, s2.id, s3.id])
        #expect(await neu.dokumente == vorher)
        #expect(await neu.bis == g.dienst.bis)

        #expect(await neu.senden() == .fertig(3))
        #expect(H.titel(H.teil2, in: await server.dokument(H.planAdresse)?.dokument) == "Nach Neustart")
        let video = try #require(await server.dokument(H.videoAdresse))
        #expect(video.version == 3)
        #expect(video.dokument.video?.posts.count == 1)
        #expect(video.dokument.video?.zumSchnittUebergebenAm == H.jetzt)
        #expect(try g.speicher.schlangeLesen()?.schritte.isEmpty == true)
    }

    @Test("Derselbe Schritt wird nie zweimal angewendet (doppelte Kennung)")
    func gleicheKennungNurEinmal() async throws {
        let (server, g) = try await H.day13()
        let teil = Teil(titel: "Einmal", art: .sprechen)
        let s = Schritt(.teilEinfuegen(video: H.videoId, abschnitt: try H.plan().abschnitte[0].id, teil: teil, nach: nil))
        guard case .angewendet = try await g.dienst.ausfuehren(s) else { Issue.record("nicht angewendet"); return }
        #expect(try await g.dienst.ausfuehren(s) == .schonBekannt)
        #expect(await g.dienst.wartend.count == 1)
        #expect(await g.dienst.senden() == .fertig(1))
        // Nach dem Senden: dieselbe Kennung noch einmal (z. B. die Oberfläche schickt doppelt) → nichts.
        #expect(try await g.dienst.ausfuehren(s) == .schonBekannt)
        #expect(await g.dienst.senden() == .fertig(0))
        let plan = try #require(await server.dokument(H.planAdresse))
        #expect(plan.version == 5)
        #expect(plan.dokument.plan?.alleTeile.filter { $0.id == teil.id }.count == 1)
    }

    @Test("Antwort verloren: der Schritt wird nicht zweimal gespeichert")
    func antwortVerloren() async throws {
        let (server, g) = try await H.day13()
        let teil = Teil(titel: "Nur einmal", art: .sprechen)
        try await g.dienst.ausfuehren(Schritt(.teilEinfuegen(video: H.videoId, abschnitt: try H.plan().abschnitte[1].id, teil: teil, nach: H.teil5)))
        await g.netz.naechsteAntwortVerlieren()
        #expect(await g.dienst.senden() == .keinNetz("Antwort verloren"))
        #expect(await server.dokument(H.planAdresse)?.version == 5)   // der Server hat gespeichert
        #expect(await g.dienst.wartend.count == 1)                     // das Gerät weiß es nicht

        #expect(await g.dienst.senden() == .fertig(1))
        #expect(await g.netz.protokoll == ["PUT \(H.planAdresse.weg) basis=4", "PUT \(H.planAdresse.weg) basis=4"])
        let plan = try #require(await server.dokument(H.planAdresse))
        #expect(plan.version == 5)
        #expect(plan.dokument.plan?.alleTeile.filter { $0.id == teil.id }.count == 1)
        #expect(await g.dienst.basis(H.planAdresse)?.version == 5)
        #expect(await g.dienst.wartend.isEmpty)
        #expect(await g.dienst.nichtUebernommen.isEmpty)
    }

    @Test("401: abgemeldet, Daten und Schlange bleiben; nach neuer Anmeldung geht es weiter")
    func abgemeldet401() async throws {
        let (server, g) = try await H.day13()
        let s = Schritt(.teilAendern(video: H.videoId, teil: H.teil2, feld: .titel("Trotz 401")))
        try await g.dienst.ausfuehren(s)
        await server.sitzungenBeenden()

        #expect(await g.dienst.senden() == .abgemeldet)
        #expect(await g.dienst.abgemeldet)
        #expect(await g.netz.istAngemeldet() == false)          // Token vergessen
        #expect(await g.dienst.wartend.map(\.id) == [s.id])     // Schlange bleibt
        #expect(H.titel(H.teil2, in: await g.dienst.dokument(H.planAdresse)) == "Trotz 401")
        #expect(try g.speicher.basisAlle().count == 2)          // Daten bleiben
        #expect(await g.dienst.abgleichen() == .abgemeldet)

        try await g.netz.schnellAnmelden()
        #expect(await g.dienst.senden() == .fertig(1))
        #expect(await g.dienst.abgemeldet == false)
        #expect(H.titel(H.teil2, in: await server.dokument(H.planAdresse)?.dokument) == "Trotz 401")
    }

    @Test("Abmelden: Token weg, alle Daten auf dem Gerät bleiben")
    func abmeldenBehaeltDaten() async throws {
        let (_, g) = try await H.day13()
        try await g.dienst.ausfuehren(Schritt(.videoAendern(video: H.videoId, feld: .titel("Offen"))))
        try await g.dienst.abmelden()
        #expect(await g.dienst.istAngemeldet() == false)
        #expect(await g.dienst.wartend.count == 1)
        #expect(await g.dienst.dokument(H.videoAdresse)?.video?.titel == "Offen")
        #expect(await g.dienst.senden() == .abgemeldet)
    }

    @Test("200 Ereignisse gehen in Blöcken; ein Block geht zweimal, der Server zählt ihn als schon da")
    func ereignisseInBloecken() async throws {
        let (server, g) = try await H.day13()
        let dreh = Kennung()
        let alle = H.ereignisse(200, dreh: dreh)
        try await g.dienst.ereignisseAnhaengen(Array(alle[0..<120]), dreh: dreh)
        try await g.dienst.ereignisseAnhaengen(Array(alle[120...]), dreh: dreh)
        #expect(try g.speicher.ereignisseLesen(dreh: dreh) == alle)

        // Block 1 kommt an und wird bestätigt; Block 2 erreicht den Server, aber die Antwort geht verloren.
        await g.netz.naechsteAntwortVerlieren(nachAnfragen: 1)
        #expect(await g.dienst.ereignisseSenden(blockGroesse: 100) == .keinNetz("Antwort verloren"))
        #expect(await g.dienst.ereignisseGesendet(dreh: dreh) == 100)
        #expect(await server.ereignisse(dreh: dreh).count == 200)

        // Nächstes Senden: Block 2 geht ein zweites Mal; der Server hat ihn schon, nichts doppelt.
        #expect(await g.dienst.ereignisseSenden(blockGroesse: 100) == .fertig(100))
        #expect(await g.dienst.ereignisseGesendet(dreh: dreh) == 200)
        #expect(await g.netz.protokoll == Array(repeating: "POST /drehs/\(dreh.text)/ereignisse 100", count: 3))
        #expect(await server.ereignisse(dreh: dreh).map(\.id) == alle.map(\.id))
        #expect(await g.dienst.ereignisseSenden() == .fertig(0))
        #expect(try g.speicher.schlangeLesen()?.ereignisseGesendet[dreh.text] == 200)
    }

    @Test("Ereignisse ohne Netz bleiben in der Datei und gehen nach dem Neustart in einem Block")
    func ereignisseNachNeustart() async throws {
        let (server, g) = try await H.day13()
        let dreh = Kennung()
        let alle = H.ereignisse(30, dreh: dreh)
        await g.netz.netzAus()
        try await g.dienst.ereignisseAnhaengen(alle, dreh: dreh)
        #expect(await g.dienst.ereignisseSenden() == .keinNetz("Flugmodus"))

        let netz2 = TestNetz(server: server)
        try await netz2.schnellAnmelden()
        let neu = try AbgleichDienst(speicher: g.speicher, netz: netz2, uhr: H.uhr)
        #expect(await neu.abgleichen() == .fertig(0))
        #expect(await server.ereignisse(dreh: dreh).count == 30)
        #expect(await netz2.protokoll.filter { $0.hasPrefix("POST /drehs") } == ["POST /drehs/\(dreh.text)/ereignisse 30"])
    }

    @Test("Holen: neuerer Stand wird Basis, wartende Schritte werden darauf neu angewendet")
    func holenWendetNeuAn() async throws {
        let (server, g) = try await H.day13()
        await g.netz.netzAus()
        try await g.dienst.ausfuehren(Schritt(.teilAendern(video: H.videoId, teil: H.teil2, feld: .titel("Meins"))))
        try await g.dienst.ausfuehren(Schritt(.teilAendern(video: H.videoId, teil: H.teil5, feld: .titel("Riss neu"))))
        var claude = try H.plan()
        claude.abschnitte[1].teile.removeAll { $0.id == H.teil5 }
        await server.schreibenOhnePruefung(.plan(claude))
        await g.netz.netzAn()

        let geaendert = try await g.dienst.holen()
        #expect(geaendert == [H.planAdresse])
        #expect(await g.dienst.basis(H.planAdresse)?.version == 5)
        #expect(await g.dienst.wartend.count == 1)
        #expect(await g.dienst.nichtUebernommen.map(\.grund) == [.gehtNichtMehr(.teilFehlt(H.teil5))])
        #expect(H.titel(H.teil2, in: await g.dienst.dokument(H.planAdresse)) == "Meins")
        #expect(await g.netz.protokoll == ["GET /stand?seit=5"])
        // Nochmal holen: nichts Neues, seit= ist jetzt höher.
        #expect(try await g.dienst.holen().isEmpty)
        #expect(await g.netz.protokoll.last == "GET /stand?seit=6")
    }

    @Test("Zweites Gerät holt, was das erste gesendet hat")
    func zweitesGeraet() async throws {
        let (server, g) = try await H.day13()
        try await g.dienst.ausfuehren(Schritt(.teilAendern(video: H.videoId, teil: H.teil2, feld: .titel("Vom iPhone"))))
        #expect(await g.dienst.senden() == .fertig(1))

        let zwei = try await H.geraet(server)
        try await zwei.dienst.holen()
        #expect(H.titel(H.teil2, in: await zwei.dienst.dokument(H.planAdresse)) == "Vom iPhone")
        #expect(await zwei.dienst.basis(H.planAdresse)?.version == 5)
        #expect(await zwei.dienst.dokument(H.videoAdresse)?.video?.titel == (try H.video()).titel)
    }

    @Test("Server lehnt ab (404, Video fehlt): Schritt verworfen und gemeldet, der nächste geht weiter")
    func abgelehntWirdGemeldet() async throws {
        let (server, g) = try await H.day13()
        let fremd = Kennung()
        let plan = Plan(videoId: fremd, abschnitte: [])
        try await g.dienst.ausfuehren(Schritt(.planAnlegen(plan)))
        try await g.dienst.ausfuehren(Schritt(.videoAendern(video: H.videoId, feld: .titel("Geht trotzdem"))))
        #expect(await g.dienst.senden() == .fertig(1))
        let liste = await g.dienst.nichtUebernommen
        #expect(liste.count == 1)
        #expect(liste.first?.grund == .abgelehnt(status: 404, text: "Video nicht gefunden."))
        #expect(await server.dokument(H.videoAdresse)?.dokument.video?.titel == "Geht trotzdem")
        #expect(await g.dienst.wartend.isEmpty)
    }

    @Test("Kein Netz: Schlange bleibt gespeichert, nichts gemeldet")
    func keinNetzBehaeltSchlange() async throws {
        let (_, g) = try await H.day13()
        await g.netz.netzAus()
        try await g.dienst.ausfuehren(Schritt(.abschnittAendern(video: H.videoId, abschnitt: try H.plan().abschnitte[0].id, feld: .titel("Neu"))))
        for _ in 0..<3 { #expect(await g.dienst.senden() == .keinNetz("Flugmodus")) }
        #expect(await g.dienst.wartend.count == 1)
        #expect(await g.dienst.nichtUebernommen.isEmpty)
        #expect(try g.speicher.schlangeLesen()?.schritte.count == 1)
    }

    @Test("Vorschlag übernehmen: Plan über die Schlange, Entscheidung danach an den Server")
    func vorschlagUebernehmen() async throws {
        let (server, g) = try await H.day13()
        let a = try await g.dienst.auftragAnlegen(video: H.videoId, art: .kuerzen, angaben: "auf 8 Minuten")
        var vorschlag = try H.plan()
        vorschlag.abschnitte.removeLast()
        await server.claudeErledigt(a.auftrag.id, antwort: "Abschnitt 4 gestrichen.", vorschlag: vorschlag)
        try await g.dienst.holen()
        #expect(await g.dienst.auftraege.first?.auftrag.status == .erledigt)

        guard case .angewendet(let lokal) = try await g.dienst.vorschlagUebernehmen(a.auftrag.id) else {
            Issue.record("Vorschlag nicht angewendet"); return
        }
        #expect(lokal.plan?.abschnitte.count == 3)
        #expect(await g.dienst.senden() == .fertig(1))
        #expect(await server.dokument(H.planAdresse)?.dokument.plan?.abschnitte.count == 3)
        #expect(await server.auftrag(a.auftrag.id)?.auftrag.vorschlagEntscheidung == .uebernommen)
        #expect(await g.dienst.auftraege.first?.auftrag.vorschlagEntscheidung == .uebernommen)
    }

    @Test("Claude-Auftrag: anlegen, Status lesen, von Hand setzen")
    func claudeAuftrag() async throws {
        let (server, g) = try await H.day13()
        let a = try await g.dienst.auftragAnlegen(video: H.videoId, art: .planErstellen, angaben: "Day 13")
        #expect(a.version == 1)
        #expect(a.auftrag.status == .offen)
        #expect(await g.dienst.nachfragenAlleMs == 30_000)

        let geholt = try await g.dienst.auftraegeHolen()
        #expect(geholt.map(\.auftrag.id) == [a.auftrag.id])

        let vonHand = try await g.dienst.vonHandPlanen(a.auftrag.id)
        #expect(vonHand.auftrag.status == .vonHand)
        #expect(vonHand.version == 2)
        #expect(await server.auftrag(a.auftrag.id)?.auftrag.status == .vonHand)
        #expect(await g.dienst.nachfragenAlleMs == nil)
        #expect(try g.speicher.auftraegeLesen().first?.auftrag.status == .vonHand)
    }

    @Test("Von Hand, aber Claude war schneller: der Auftrag bleibt erledigt")
    func vonHandNachErledigt() async throws {
        let (server, g) = try await H.day13()
        let a = try await g.dienst.auftragAnlegen(video: H.videoId, art: .pruefen, angaben: "")
        await server.claudeErledigt(a.auftrag.id, antwort: "Passt.")
        let ergebnis = try await g.dienst.vonHandPlanen(a.auftrag.id)
        #expect(ergebnis.auftrag.status == .erledigt)
        #expect(ergebnis.version == 2)
    }

    @Test("Antwort auf das Speichern kommt erst nach einem Holen mit neuerer Version: die neuere Basis bleibt")
    func antwortNachHolen() throws {
        let plan = try H.plan()
        var stand = Abgleichstand(basis: [Basis(version: 4, dokument: .plan(plan).mitVersion(4))])
        let meins = Schritt(.teilAendern(video: H.videoId, teil: H.teil2, feld: .titel("Von mir")))
        let danach = Schritt(.teilAendern(video: H.videoId, teil: H.teil1, feld: .titel("Danach")))
        _ = stand.vormerken(meins)
        _ = stand.vormerken(danach)
        let naechste = stand.naechsteSendung(jetzt: H.jetzt)
        let sendung = try #require(naechste)
        // Während die Antwort unterwegs ist: Claude hat auf Version 5 (mit meiner Änderung) Version 6 geschrieben.
        var v6 = try #require(sendung.dokument.plan)
        v6.abschnitte.removeLast()
        stand.uebernehmen([Basis(version: 6, dokument: .plan(v6))], bis: 9, jetzt: H.jetzt)
        stand.gespeichert(sendung, version: 5, jetzt: H.jetzt)
        #expect(stand.basis[H.planAdresse]?.version == 6)
        #expect(stand.basis[H.planAdresse]?.dokument.plan?.abschnitte.count == plan.abschnitte.count - 1)
        #expect(stand.wartend.map(\.id) == [danach.id])
        #expect(H.titel(H.teil1, in: stand.ansicht(H.planAdresse)) == "Danach")
        #expect(H.titel(H.teil2, in: stand.ansicht(H.planAdresse)) == "Von mir")
    }

    @Test("Ein abgelehnter Ereignis-Block (413) geht einzeln nach, nicht endlos wiederholt (FKA, G6)")
    func ereignisBlockAbgelehnt() async throws {
        let (server, g) = try await H.day13()
        let dreh = Kennung()
        try await g.dienst.ereignisseAnhaengen(H.ereignisse(600, dreh: dreh), dreh: dreh)
        #expect(await g.dienst.ereignisseSenden(blockGroesse: 600) == .fertig(600))
        #expect(await g.dienst.ereignisseAbgelehnt(dreh: dreh) == 0)
        #expect(await g.dienst.ereignisseGesendet(dreh: dreh) == 600)
        #expect(await server.ereignisse(dreh: dreh).count == 600)
        #expect(await g.netz.protokoll.count == 601)   // 1 Block (413), dann 600 einzeln
        try await g.dienst.ereignisseAnhaengen(H.ereignisse(3, dreh: dreh), dreh: dreh)
        await g.netz.protokollLeeren()
        #expect(await g.dienst.ereignisseSenden(blockGroesse: 600) == .fertig(3))
        #expect(await g.netz.protokoll == ["POST /drehs/\(dreh.text)/ereignisse 3"])
    }

    @Test("Entscheidung über den Vorschlag: Antwort verloren → bleibt gespeichert und geht nach dem Neustart raus")
    func entscheidungNachNeustart() async throws {
        let (server, g) = try await H.day13()
        let a = try await g.dienst.auftragAnlegen(video: H.videoId, art: .kuerzen, angaben: "kürzer")
        var vorschlag = try H.plan()
        vorschlag.abschnitte.removeLast()
        await server.claudeErledigt(a.auftrag.id, antwort: "Gekürzt.", vorschlag: vorschlag)
        try await g.dienst.holen()
        try await g.dienst.vorschlagUebernehmen(a.auftrag.id)
        await g.netz.netzAus()
        #expect(await g.dienst.senden() == .keinNetz("Flugmodus"))
        await g.netz.netzAn()
        await g.netz.naechsteAntwortVerlieren(nachAnfragen: 1)   // der Plan geht durch, die Entscheidung nicht
        #expect(await g.dienst.senden() == .fertig(1))
        #expect(await g.dienst.offeneEntscheidungen == [a.auftrag.id])
        #expect(try g.speicher.schlangeLesen()?.offeneEntscheidungen[a.auftrag.id.text] == .uebernommen)

        let netz2 = TestNetz(server: server)
        try await netz2.schnellAnmelden()
        let neu = try AbgleichDienst(speicher: g.speicher, netz: netz2, uhr: H.uhr)
        #expect(await neu.offeneEntscheidungen == [a.auftrag.id])
        #expect(await neu.abgleichen() == .fertig(0))
        #expect(await neu.offeneEntscheidungen.isEmpty)
        #expect(await server.auftrag(a.auftrag.id)?.auftrag.vorschlagEntscheidung == .uebernommen)
    }
}

@Suite("Schritte")
struct SchrittTests {
    typealias H = AbgleichHilfe

    private func plan() throws -> Dokument { .plan(try H.plan()) }

    @Test("Teil einfügen: nach nil = Anfang, nach unbekannt = Ende, zweimal = einmal")
    func teilEinfuegen() throws {
        let p = try H.plan()
        let a = p.abschnitte[0]
        let neu = Teil(titel: "X", art: .sprechen)
        let anfang = Schritt(.teilEinfuegen(video: p.videoId, abschnitt: a.id, teil: neu, nach: nil)).anwenden(auf: .plan(p)).dokument?.plan
        #expect(anfang?.abschnitte[0].teile.first?.id == neu.id)
        let ende = Schritt(.teilEinfuegen(video: p.videoId, abschnitt: a.id, teil: neu, nach: Kennung())).anwenden(auf: .plan(p)).dokument?.plan
        #expect(ende?.abschnitte[0].teile.last?.id == neu.id)
        let s = Schritt(.teilEinfuegen(video: p.videoId, abschnitt: a.id, teil: neu, nach: H.teil1))
        let einmal = try #require(s.anwenden(auf: .plan(p)).dokument)
        #expect(s.anwenden(auf: einmal).dokument == einmal)
        #expect(einmal.plan?.abschnitte[0].teile.map(\.id).prefix(2) == [H.teil1, neu.id])
        let ohneAbschnitt = Schritt(.teilEinfuegen(video: p.videoId, abschnitt: Kennung(), teil: Teil(titel: "Y", art: .sprechen), nach: nil))
        if case .gehtNichtMehr(.abschnittFehlt) = ohneAbschnitt.anwenden(auf: .plan(p)) {} else { Issue.record("sollte nicht gehen") }
    }

    @Test("Teil ändern, löschen, verschieben; fehlender Teil geht nicht mehr")
    func teilAendernLoeschenVerschieben() throws {
        let p = try H.plan()
        let geaendert = Schritt(.teilAendern(video: p.videoId, teil: H.teil5, feld: .festeDauerMs(4000))).anwenden(auf: .plan(p))
        #expect(geaendert.dokument?.plan?.alleTeile.first { $0.id == H.teil5 }?.festeDauerMs == 4000)
        let ohne = try #require(Schritt(.teilLoeschen(video: p.videoId, teil: H.teil5)).anwenden(auf: .plan(p)).dokument)
        #expect(H.titel(H.teil5, in: ohne) == nil)
        #expect(Schritt(.teilLoeschen(video: p.videoId, teil: H.teil5)).anwenden(auf: ohne) == .gehtNichtMehr(.teilFehlt(H.teil5)))
        #expect(Schritt(.teilAendern(video: p.videoId, teil: H.teil5, feld: .titel("x"))).anwenden(auf: ohne) == .gehtNichtMehr(.teilFehlt(H.teil5)))

        // Teil 5 ans Ende von Abschnitt 1.
        let ziel = p.abschnitte[0]
        let verschoben = try #require(Schritt(.teilVerschieben(video: p.videoId, teil: H.teil5, abschnitt: ziel.id, nach: ziel.teile.last!.id))
            .anwenden(auf: .plan(p)).dokument?.plan)
        #expect(verschoben.abschnitte[0].teile.last?.id == H.teil5)
        #expect(!verschoben.abschnitte[1].teile.contains { $0.id == H.teil5 })
        #expect(verschoben.alleTeile.count == p.alleTeile.count)
    }

    @Test("Abschnitt einfügen, ändern, löschen")
    func abschnitte() throws {
        let p = try H.plan()
        let neu = Abschnitt(titel: "Schluss", farbe: 2, zielDauerMs: 30_000)
        let mit = try #require(Schritt(.abschnittEinfuegen(video: p.videoId, abschnitt: neu, nach: p.abschnitte.last!.id)).anwenden(auf: .plan(p)).dokument?.plan)
        #expect(mit.abschnitte.last?.id == neu.id)
        let umbenannt = try #require(Schritt(.abschnittAendern(video: p.videoId, abschnitt: neu.id, feld: .zielDauerMs(45_000))).anwenden(auf: .plan(mit)).dokument?.plan)
        #expect(umbenannt.abschnitte.last?.zielDauerMs == 45_000)
        let ohne = try #require(Schritt(.abschnittLoeschen(video: p.videoId, abschnitt: neu.id)).anwenden(auf: .plan(umbenannt)).dokument?.plan)
        #expect(ohne.abschnitte.map(\.id) == p.abschnitte.map(\.id))
        #expect(Schritt(.abschnittLoeschen(video: p.videoId, abschnitt: neu.id)).anwenden(auf: .plan(ohne)) == .gehtNichtMehr(.abschnittFehlt(neu.id)))
    }

    @Test("Post eintragen ist einmalig, übergeben setzt den Zeitpunkt, Papierkorb behält den ersten Zeitpunkt")
    func videoSchritte() throws {
        let v = try H.video()
        let post = Post(plattform: .youtube, zeit: H.jetzt, link: "https://beispiel.test/v")
        let eins = try #require(Schritt(.postEintragen(video: v.id, post: post)).anwenden(auf: .video(v)).dokument)
        let zwei = try #require(Schritt(.postEintragen(video: v.id, post: post)).anwenden(auf: eins).dokument)
        #expect(zwei.video?.posts.filter { $0 == post }.count == 1)
        #expect(Schritt(.postEntfernen(video: v.id, post: post)).anwenden(auf: .video(v)) == .gehtNichtMehr(.postFehlt))

        let uebergeben = Schritt(.zumSchnittUebergeben(video: v.id, am: H.jetzt)).anwenden(auf: .video(v)).dokument
        #expect(uebergeben?.video?.zumSchnittUebergebenAm == H.jetzt)

        let spaeter = Zeitpunkt(millisekunden: H.jetzt.millisekunden + 60_000)
        let weg = try #require(Schritt(.inPapierkorb(.video(v.id), am: H.jetzt)).anwenden(auf: .video(v)).dokument)
        let nochmal = try #require(Schritt(.inPapierkorb(.video(v.id), am: spaeter)).anwenden(auf: weg).dokument)
        #expect(nochmal.video?.geloeschtAm == H.jetzt)
        #expect(nochmal.imPapierkorb)
        let zurueck = Schritt(.ausPapierkorb(.video(v.id))).anwenden(auf: nochmal).dokument
        #expect(zurueck?.imPapierkorb == false)
    }

    @Test("Anlegen: gibt es das Dokument schon, bleibt es; ein anderer Plan für dasselbe Video wird ergänzt (FKA, M4)")
    func anlegen() throws {
        var v = try H.video()
        let original = v
        v.titel = "Spät angelegt"
        #expect(Schritt(.videoAnlegen(v)).anwenden(auf: .video(original)).dokument == .video(original))
        #expect(Schritt(.videoAnlegen(v)).anwenden(auf: nil).dokument == .video(v))
        let anderer = Plan(videoId: original.id, abschnitte: [])
        let vorhanden = try plan()
        #expect(Schritt(.planAnlegen(anderer)).anwenden(auf: vorhanden) == .neu(vorhanden))
        #expect(Schritt(.teilLoeschen(video: original.id, teil: H.teil1)).anwenden(auf: nil) == .gehtNichtMehr(.dokumentFehlt))
    }

    @Test("Die Schlange übersteht Speichern und Lesen (alle Arten von Schritten)")
    func schlangeAlsJSON() throws {
        let p = try H.plan()
        let v = try H.video()
        let schritte: [Schritt] = [
            Schritt(.kanalAendern(kanal: v.kanalId, feld: .name("Nathan"))),
            Schritt(.videoAendern(video: v.id, feld: .termin(nil))),
            Schritt(.postEintragen(video: v.id, post: Post(plattform: .youtube, zeit: H.jetzt))),
            Schritt(.zumSchnittUebergeben(video: v.id, am: nil)),
            Schritt(.inPapierkorb(.plan(video: v.id), am: H.jetzt)),
            Schritt(.abschnittEinfuegen(video: v.id, abschnitt: Abschnitt(titel: "A", farbe: 1, zielDauerMs: 1000), nach: nil)),
            Schritt(.teilAendern(video: v.id, teil: H.teil2, feld: .marker([Marker(text: "hier", stelleMs: 1200)]))),
            Schritt(.teilVerschieben(video: v.id, teil: H.teil5, abschnitt: p.abschnitte[0].id, nach: nil)),
            Schritt(.vorschlagUebernehmen(video: v.id, auftrag: Kennung(), abschnitte: p.abschnitte)),
            Schritt(.planAnlegen(p)),
        ]
        let schlange = Schlange(schritte: schritte, erledigt: [Kennung()],
                                nichtUebernommen: [NichtUebernommen(schritt: schritte[0], grund: .gehtNichtMehr(.teilFehlt(H.teil5)), am: H.jetzt),
                                                   NichtUebernommen(schritt: schritte[1], grund: .abgelehnt(status: 400, text: "x"), am: H.jetzt)],
                                bis: 42, ereignisseGesendet: ["a": 3])
        let zurueck = try Kodierung.lesen(Schlange.self, aus: Kodierung.schreiben(schlange))
        #expect(zurueck == schlange)
        let basis = Basis(version: 7, dokument: .plan(p))
        #expect(try Kodierung.lesen(Basis.self, aus: Kodierung.schreiben(basis)) == basis)
    }
}

@Suite("Nachfragen und überfällige Claude-Aufträge")
struct NachfragenTests {
    typealias H = AbgleichHilfe

    private func auftrag(_ status: ClaudeAuftragStatus) -> ClaudeAuftrag {
        ClaudeAuftrag(videoId: H.videoId, art: .planErstellen, status: status, angelegtAm: H.jetzt)
    }

    @Test("Überfällig erst nach 30 Minuten und nur, solange offen")
    func ueberfaellig() {
        let a = auftrag(.offen)
        #expect(!a.istUeberfaellig(jetzt: Zeitpunkt(millisekunden: H.jetzt.millisekunden + 30 * 60_000 - 1)))
        #expect(a.istUeberfaellig(jetzt: Zeitpunkt(millisekunden: H.jetzt.millisekunden + 30 * 60_000)))
        #expect(!auftrag(.erledigt).istUeberfaellig(jetzt: Zeitpunkt(millisekunden: H.jetzt.millisekunden + 3_600_000)))
        #expect(!auftrag(.vonHand).istUeberfaellig(jetzt: Zeitpunkt(millisekunden: H.jetzt.millisekunden + 3_600_000)))
    }

    @Test("Nachfragen: bei Start und Vordergrund immer, alle 30 s nur mit offenem Auftrag")
    func takt() {
        let t0 = H.jetzt
        let t29 = Zeitpunkt(millisekunden: t0.millisekunden + 29_999)
        let t30 = Zeitpunkt(millisekunden: t0.millisekunden + 30_000)
        #expect(Nachfragen.jetzt(.start, auftraege: [], zuletzt: t0, jetzt: t0))
        #expect(Nachfragen.jetzt(.vordergrund, auftraege: [], zuletzt: t0, jetzt: t0))
        #expect(!Nachfragen.jetzt(.takt, auftraege: [], zuletzt: t0, jetzt: t30))
        #expect(!Nachfragen.jetzt(.takt, auftraege: [auftrag(.erledigt)], zuletzt: t0, jetzt: t30))
        #expect(!Nachfragen.jetzt(.takt, auftraege: [auftrag(.offen)], zuletzt: t0, jetzt: t29))
        #expect(Nachfragen.jetzt(.takt, auftraege: [auftrag(.offen)], zuletzt: t0, jetzt: t30))
        #expect(Nachfragen.taktMs(auftraege: [auftrag(.erledigt), auftrag(.offen)]) == 30_000)
    }
}

@Suite("ServerNetz")
struct ServerNetzTests {
    typealias H = AbgleichHilfe
    let adresse = URL(string: "http://127.0.0.1:8787/")!

    @Test("Anmelden legt das Token ab; Anfragen haben Bearer und JSON, keinen Origin-Kopf")
    func anmeldenUndKoepfe() async throws {
        let transport = FesterTransport([(200, #"{"success":true}"#), (200, #"{"token":"abc","user":{"email":"nathan@beispiel.test"}}"#),
                                         (200, #"{"version":5}"#)])
        let sitzung = TokenImSpeicher()
        let netz = ServerNetz(adresse: adresse, sitzung: sitzung, transport: transport)
        try await netz.codeAnfordern(email: "nathan@beispiel.test")
        try await netz.anmelden(email: "nathan@beispiel.test", code: "123456")
        #expect(sitzung.lesen() == "abc")
        let plan = try H.plan()
        #expect(try await netz.dokumentSchreiben(H.planAdresse, basis: 4, dokument: .plan(plan)) == .gespeichert(version: 5))

        let a = transport.anfragen
        #expect(a.map(\.url.absoluteString) == [
            "http://127.0.0.1:8787/api/auth/email-otp/send-verification-otp",
            "http://127.0.0.1:8787/api/auth/sign-in/email-otp",
            "http://127.0.0.1:8787/api/v1/videos/\(H.videoId.text)/plan",
        ])
        #expect(a.map(\.methode) == ["POST", "POST", "PUT"])
        #expect(a[0].kopf["Authorization"] == nil)
        #expect(a[2].kopf["Authorization"] == "Bearer abc")
        #expect(a.allSatisfy { $0.kopf["Content-Type"] == "application/json" && $0.kopf["Origin"] == nil })
        let koerper = try Beispiele.woerterbuch(try #require(a[2].koerper))
        #expect(koerper["basis"] as? Int == 4)
        #expect((koerper["dokument"] as? [String: Any])?["id"] as? String == plan.id.text)
        #expect((koerper["dokument"] as? [String: Any])?["art"] == nil)
        let code = try Beispiele.woerterbuch(try #require(a[0].koerper))
        #expect(code["type"] as? String == "sign-in")
    }

    @Test("409 mit/ohne Dokument; 404 Video fehlt wird abgelehnt; 503 ist Server-Fehler; 403 und unbekannter Weg sind kein Netz; 401 vergisst das Token")
    func antworten() async throws {
        let plan = try H.plan()
        let planJSON = String(decoding: try Kodierung.schreiben(plan), as: UTF8.self)
        let transport = FesterTransport([
            (409, #"{"version":7,"dokument":\#(planJSON)}"#),
            (409, #"{"version":0}"#),
            (404, #"{"error":"Video nicht gefunden."}"#),
            (503, #"{"error":"Gerade nicht."}"#),
            (403, #"{"error":"Nicht erlaubt."}"#),
            (404, #"{"error":"not_found"}"#),
            (401, #"{"error":"Anmeldung erforderlich."}"#),
        ])
        let sitzung = TokenImSpeicher("abc")
        let netz = ServerNetz(adresse: adresse, sitzung: sitzung, transport: transport)
        #expect(try await netz.dokumentSchreiben(H.planAdresse, basis: 4, dokument: .plan(plan)) == .konflikt(version: 7, dokument: .plan(plan)))
        #expect(try await netz.dokumentSchreiben(H.planAdresse, basis: 4, dokument: .plan(plan)) == .konflikt(version: 0, dokument: nil))
        await #expect(throws: NetzFehler.abgelehnt(status: 404, text: "Video nicht gefunden.")) {
            try await netz.dokumentSchreiben(H.planAdresse, basis: 0, dokument: .plan(plan))
        }
        await #expect(throws: NetzFehler.serverFehler(status: 503, text: "Gerade nicht.")) {
            try await netz.standHolen(seit: 0)
        }
        await #expect(throws: NetzFehler.keinNetz("Server antwortet 403: Nicht erlaubt.")) {
            try await netz.dokumentSchreiben(H.planAdresse, basis: 4, dokument: .plan(plan))
        }
        await #expect(throws: NetzFehler.keinNetz("Weg nicht gefunden, Server-Adresse prüfen")) {
            try await netz.dokumentSchreiben(H.planAdresse, basis: 4, dokument: .plan(plan))
        }
        await #expect(throws: NetzFehler.abgemeldet) { try await netz.standHolen(seit: 0) }
        #expect(sitzung.lesen() == nil)
        // Ohne Token wird gar nicht erst gesendet.
        await #expect(throws: NetzFehler.abgemeldet) { try await netz.standHolen(seit: 0) }
        #expect(transport.anfragen.count == 7)
    }

    @Test("Stand lesen: Dokumente aller Arten und Claude-Aufträge")
    func standLesen() async throws {
        let plan = String(decoding: try Beispiele.daten("plan", "day13"), as: UTF8.self)
        let video = String(decoding: try Beispiele.daten("video", "day13"), as: UTF8.self)
        let dreh = String(decoding: try Beispiele.daten("dreh", "day13_l01"), as: UTF8.self)
        let auftrag = String(decoding: try Beispiele.daten("claude_auftrag", "day13_plan"), as: UTF8.self)
        let json = """
        {"seit":3,"bis":9,"dokumente":[
          {"art":"video","id":"\(H.videoId.text)","version":9,"dokument":\(video)},
          {"art":"plan","id":"x","version":7,"dokument":\(plan)},
          {"art":"dreh","id":"y","version":2,"dokument":\(dreh)}],
         "auftraege":[{"id":"z","version":3,"dokument":\(auftrag)}]}
        """
        let transport = FesterTransport([(200, json)])
        let netz = ServerNetz(adresse: adresse, sitzung: TokenImSpeicher("abc"), transport: transport)
        let stand = try await netz.standHolen(seit: 3)
        #expect(transport.anfragen.first?.url.absoluteString == "http://127.0.0.1:8787/api/v1/stand?seit=3")
        #expect(transport.anfragen.first?.methode == "GET")
        #expect(stand.bis == 9)
        #expect(stand.dokumente.map(\.adresse.art) == [.video, .plan, .dreh])
        #expect(stand.dokumente[1].adresse == H.planAdresse)
        #expect(stand.dokumente[1].version == 7)
        #expect(stand.auftraege.first?.version == 3)
        let beispiel = try Beispiele.lesen(ClaudeAuftrag.self, "claude_auftrag", "day13_plan")
        #expect(stand.auftraege.first?.auftrag == beispiel)
    }

    @Test("Claude-Auftrag: anlegen, von Hand (Körper), Konflikt")
    func auftraege() async throws {
        let auftragJSON = String(decoding: try Beispiele.daten("claude_auftrag", "day13_plan"), as: UTF8.self)
        let transport = FesterTransport([
            (201, #"{"version":1,"dokument":\#(auftragJSON)}"#),
            (409, #"{"version":2,"dokument":\#(auftragJSON)}"#),
            (200, #"{"auftraege":[{"version":2,"dokument":\#(auftragJSON)}]}"#),
        ])
        let netz = ServerNetz(adresse: adresse, sitzung: TokenImSpeicher("abc"), transport: transport)
        let a = try Beispiele.lesen(ClaudeAuftrag.self, "claude_auftrag", "day13_plan")
        #expect(try await netz.auftragAnlegen(a).version == 1)
        guard case .konflikt(let k) = try await netz.auftragAendern(a.id, basis: 1, .vonHand) else { Issue.record("kein Konflikt"); return }
        #expect(k.version == 2)
        #expect(try await netz.auftraegeHolen(nurOffene: true).count == 1)

        let r = transport.anfragen
        #expect(r[0].url.path == "/api/v1/videos/\(a.videoId.text)/auftraege")
        let anlegen = try Beispiele.woerterbuch(try #require(r[0].koerper))
        #expect(Set(anlegen.keys) == ["id", "art", "angaben"])
        let vonHand = try Beispiele.woerterbuch(try #require(r[1].koerper))
        #expect(vonHand["status"] as? String == "von_hand")
        #expect(vonHand["basis"] as? Int == 1)
        #expect(vonHand.count == 2)
        #expect(r[2].url.absoluteString.hasSuffix("/api/v1/auftraege?offen=1"))
    }

    @Test("Ereignisse senden: Körper und Antwort")
    func ereignisse() async throws {
        let transport = FesterTransport([(200, #"{"neu":98,"schon_da":2}"#)])
        let netz = ServerNetz(adresse: adresse, sitzung: TokenImSpeicher("abc"), transport: transport)
        let dreh = Kennung()
        let antwort = try await netz.ereignisseSenden(dreh: dreh, H.ereignisse(100, dreh: dreh))
        #expect(antwort == EreignisAntwort(neu: 98, schonDa: 2))
        let koerper = try Beispiele.woerterbuch(try #require(transport.anfragen.first?.koerper))
        #expect((koerper["ereignisse"] as? [Any])?.count == 100)
        #expect(transport.anfragen.first?.url.path == "/api/v1/drehs/\(dreh.text)/ereignisse")
    }
}
