import Foundation
import Testing
@testable import DrehKern

// Auftrag FKA: Befunde H2, M4, M6, G6 aus berichte/PRUEFUNG_FP1.md (Abgleich und Ereignisse).

@Suite("Befunde FP1: Abgleich und Ereignisse")
struct BefundeFP1Tests {
    typealias H = AbgleichHilfe

    // MARK: H2

    @Test("H2: Ein Schritt bekommt immer wieder 500 – er wird gemeldet, der nächste Schritt kommt trotzdem an")
    func schrittMit500BlockiertNicht() async throws {
        let (server, g) = try await H.day13()
        await server.fehlerBeimSchreiben(H.videoAdresse)
        try await g.dienst.ausfuehren(Schritt(.videoAendern(video: H.videoId, feld: .titel("Geht nie durch"))))
        try await g.dienst.ausfuehren(Schritt(.teilAendern(video: H.videoId, teil: H.teil2, feld: .titel("Kommt an"))))

        // Die ersten Male: später noch einmal (es könnte der ganze Server sein).
        let spaeter = Sendeende.keinNetz("Server antwortet 500: Das hat nicht geklappt.")
        #expect(await g.dienst.senden() == spaeter)
        #expect(await g.dienst.senden() == spaeter)
        #expect(await g.dienst.wartend.count == 2)
        #expect(await g.dienst.nichtUebernommen.isEmpty)

        // Beim dritten Mal: der Server antwortet sonst (Holen geht) → Schritt melden, den Rest senden.
        #expect(await g.dienst.senden() == .fertig(1))
        #expect(await g.dienst.wartend.isEmpty)
        let liste = await g.dienst.nichtUebernommen
        #expect(liste.count == 1)
        #expect(liste.first?.grund == .serverFehler(status: 500, text: "Das hat nicht geklappt."))
        let planAmServer = await server.dokument(H.planAdresse)?.dokument
        #expect(H.titel(H.teil2, in: planAmServer) == "Kommt an")
        #expect(try g.speicher.schlangeLesen()?.serverFehler.isEmpty == true)
    }

    @Test("H2: Ist der ganze Server gestört (503), wird nichts verworfen – später geht alles")
    func ganzerServerGestoert() async throws {
        let (server, g) = try await H.day13()
        try await g.dienst.ausfuehren(Schritt(.teilAendern(video: H.videoId, teil: H.teil2, feld: .titel("Wartet"))))
        await server.stoerung(true)
        for _ in 0..<5 {
            #expect(await g.dienst.senden() == .keinNetz("Server antwortet 503: Gerade nicht."))
        }
        #expect(await g.dienst.nichtUebernommen.isEmpty)
        #expect(await g.dienst.wartend.count == 1)
        await server.stoerung(false)
        #expect(await g.dienst.senden() == .fertig(1))
        #expect(await g.dienst.nichtUebernommen.isEmpty)
        let planAmServer = await server.dokument(H.planAdresse)?.dokument
        #expect(H.titel(H.teil2, in: planAmServer) == "Wartet")
    }

    @Test("H2: Der Zähler je Schritt übersteht Speichern und Lesen der Schlange")
    func serverFehlerZaehlerGespeichert() async throws {
        let (server, g) = try await H.day13()
        await server.fehlerBeimSchreiben(H.videoAdresse)
        try await g.dienst.ausfuehren(Schritt(.videoAendern(video: H.videoId, feld: .titel("Zählt"))))
        _ = await g.dienst.senden()
        _ = await g.dienst.senden()
        #expect(try g.speicher.schlangeLesen()?.serverFehler.values.first == 2)
        // Neustart: der Zähler ist noch da, das dritte Mal meldet den Schritt.
        let neu = try AbgleichDienst(speicher: g.speicher, netz: g.netz, uhr: H.uhr)
        #expect(await neu.senden() == .fertig(0))
        #expect(await neu.nichtUebernommen.count == 1)
    }

    // MARK: M4

    @Test("M4: Jonathan plant offline, Claude legt inzwischen einen Plan an – Text aus beiden Plänen ist danach da")
    func planVonBeidenBleibt() async throws {
        let server = TestServer(uhr: H.uhr)
        let video = try H.video()
        await server.einspielen([.video(video)])
        let g = try await H.geraet(server)
        try await g.dienst.holen()

        let meinTeil = Teil(titel: "Mein Einstieg", art: .sprechen, text: ["Text von Jonathan."])
        let meinPlan = Plan(videoId: video.id, abschnitte: [
            Abschnitt(titel: "Von Jonathan", farbe: 1, zielDauerMs: 20_000, teile: [meinTeil]),
        ])
        try await g.dienst.ausfuehren(Schritt(.planAnlegen(meinPlan)))
        let meinZweiterTeil = Teil(titel: "Mein Schluss", art: .sprechen, text: ["Noch ein Satz von Jonathan."])
        try await g.dienst.ausfuehren(Schritt(.teilEinfuegen(video: video.id, abschnitt: meinPlan.abschnitte[0].id,
                                                              teil: meinZweiterTeil, nach: meinTeil.id)))

        let claudeTeil = Teil(titel: "Hook", art: .sprechen, text: ["Text von Claude."])
        let claudePlan = Plan(videoId: video.id, abschnitte: [
            Abschnitt(titel: "Von Claude", farbe: 2, zielDauerMs: 30_000, teile: [claudeTeil]),
        ])
        await server.schreibenOhnePruefung(.plan(claudePlan))

        #expect(await g.dienst.senden() == .fertig(2))
        let adresse = DokumentAdresse.plan(video: video.id)
        let amServer = try #require(await server.dokument(adresse)?.dokument.plan)
        #expect(amServer.id == claudePlan.id)
        let texte = amServer.alleTeile.flatMap(\.text)
        #expect(texte.contains("Text von Claude."))
        #expect(texte.contains("Text von Jonathan."))
        #expect(texte.contains("Noch ein Satz von Jonathan."))
        #expect(amServer.abschnitte.map(\.titel) == ["Von Claude", "Von Jonathan"])
        #expect(await g.dienst.nichtUebernommen.isEmpty)
        #expect(await g.dienst.dokument(adresse)?.plan?.alleTeile.map(\.id) == amServer.alleTeile.map(\.id))
    }

    @Test("M4: Zusammenführen ist beim zweiten Mal ohne Wirkung; gemeinsame Abschnitte bekommen nur fehlende Teile")
    func zusammenfuehrenEinmal() throws {
        let da = try H.plan()
        var meiner = Plan(videoId: da.videoId, abschnitte: [da.abschnitte[0]])
        let neuerTeil = Teil(titel: "Nur bei mir", art: .sprechen, text: ["Satz."])
        meiner.abschnitte[0].teile.append(neuerTeil)
        let einmal = Schritt.zusammenfuehren(da, dazu: meiner)
        #expect(einmal.id == da.id)
        #expect(einmal.abschnitte.count == da.abschnitte.count)
        #expect(einmal.abschnitte[0].teile.map(\.id) == da.abschnitte[0].teile.map(\.id) + [neuerTeil.id])
        #expect(Schritt.zusammenfuehren(einmal, dazu: meiner) == einmal)
        #expect(Schritt(.planAnlegen(meiner)).anwenden(auf: .plan(einmal)) == .neu(.plan(einmal)))
    }

    // MARK: M6

    @Test("M6: Datei mit abgeschnittener Zeile + neuem Ereignis → alle heilen Ereignisse werden gesendet, 1 gezählt")
    func abgeschnitteneZeileUndNeuesEreignis() async throws {
        let (server, g) = try await H.day13()
        let dreh = Kennung()
        let alle = H.ereignisse(3, dreh: dreh)
        try await g.dienst.ereignisseAnhaengen(Array(alle[0..<2]), dreh: dreh)
        // Absturz beim Schreiben: eine halbe Zeile ohne Zeilenumbruch.
        let halb = try EreignisDatei.zeile(H.ereignisse(1, dreh: dreh)[0]).prefix(25)
        g.speicher.ereignisseRohAnhaengen(Data(halb), dreh: dreh)
        #expect(try g.speicher.ereignisDateiLesen(dreh: dreh).uebersprungen == 1)
        try await g.dienst.ereignisseAnhaengen([alle[2]], dreh: dreh)

        let gelesen = try g.speicher.ereignisDateiLesen(dreh: dreh)
        #expect(gelesen.ereignisse == alle)
        #expect(gelesen.kaputteZeilen == 1)
        #expect(gelesen.abgeschnitten == false)

        #expect(await g.dienst.ereignisseSenden() == .fertig(3))
        #expect(await server.ereignisse(dreh: dreh) == alle)
        #expect(await g.dienst.ereignisseKaputt(dreh: dreh) == 1)
        #expect(await g.dienst.ereignisseGesendet(dreh: dreh) == 3)
    }

    @Test("M6: Anhängen trennt nur einen abgeschnittenen Rest ab; eine heile Datei bekommt keinen extra Umbruch")
    func anhaengenTrennt() throws {
        let e = H.ereignisse(2, dreh: Kennung())
        let zeile = try EreignisDatei.zeile(e[1])
        #expect(try EreignisDatei.anhaengen([e[1]], letztesByte: nil) == zeile)
        #expect(try EreignisDatei.anhaengen([e[1]], letztesByte: 0x0A) == zeile)
        #expect(try EreignisDatei.anhaengen([e[1]], letztesByte: UInt8(ascii: "}")) == Data([0x0A]) + zeile)
        #expect(try EreignisDatei.anhaengen([], letztesByte: UInt8(ascii: "}")).isEmpty)
    }

    // MARK: G6

    @Test("G6: 1 kaputtes von 100 → 99 am Server, 1 abgelehnt gezählt")
    func einKaputtesVonHundert() async throws {
        let (server, g) = try await H.day13()
        let dreh = Kennung()
        var liste = H.ereignisse(100, dreh: dreh)
        liste[41].zeitMs = -1   // so baut der Kern es nicht (siehe unten), es kann aber aus einer alten Datei kommen
        #expect(!liste[41].maengel.isEmpty)
        try await g.dienst.ereignisseAnhaengen(liste, dreh: dreh)

        #expect(await g.dienst.ereignisseSenden() == .fertig(99))
        let amServer = await server.ereignisse(dreh: dreh)
        #expect(amServer.count == 99)
        #expect(!amServer.contains { $0.id == liste[41].id })
        #expect(await g.dienst.ereignisseAbgelehnt(dreh: dreh) == 1)
        #expect(await g.dienst.ereignisseGesendet(dreh: dreh) == 100)
        // Ein zweites Senden schickt nichts mehr.
        await g.netz.protokollLeeren()
        #expect(await g.dienst.ereignisseSenden() == .fertig(0))
        #expect(await g.netz.protokoll.isEmpty)
    }

    @Test("G6: Der Kern baut kein Ereignis, das das Daten-Format ablehnt (Zeit und Genauigkeit nie unter 0)")
    func kernBautNurGueltige() {
        let dreh = Kennung()
        let regie = Kennung()
        let frueh = Ereignis(drehId: dreh, geraetId: regie, zeitMs: -250, art: .merken)
        #expect(frueh.zeitMs == 0)
        #expect(frueh.maengel.isEmpty)
        let uhr = Ereignis.uhrGemessen(drehId: dreh, regieId: regie, zeitMs: 10,
                                       geraet: Kennung(), stand: UhrStand(versatzMs: -40, genauigkeitMs: -3))
        #expect(uhr.maengel.isEmpty)
        #expect(uhr.uhrStand?.versatzMs == -40)
        #expect(uhr.uhrStand?.genauigkeitMs == 0)
        let da = Ereignis.geraetDa(drehId: dreh, regieId: regie, zeitMs: 0,
                                   geraet: Geraet(name: "Zweites iPhone", rolle: .kamera, buchstabe: .b))
        #expect(da.maengel.isEmpty)
    }
}
