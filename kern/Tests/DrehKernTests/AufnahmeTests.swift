import Foundation
import Testing
@testable import DrehKern

// Auftrag E03: der Aufnahme-Dienst. Geprüft mit Test-Kamera, Test-Zuhörer, nachgestelltem Server und echten Dateien in einem
// frischen Ordner. „Neustart“ heißt: alles neu anlegen (Ablage, Abgleich, Kamera, Dienst), nur Ordner und Speicher bleiben.
// Erwartete Zahlen kommen aus dem Code selbst (vorher/nachher), nicht aus dem Kopf.

enum AufnahmeHilfe {
    static func frischerOrdner() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("cutr-aufnahme-\(UUID().uuidString)", isDirectory: true)
    }

    static let woerter = [
        Wort(wort: "hello", vonMs: 200, bisMs: 500),
        Wort(wort: "there", vonMs: 600, bisMs: 900),
        Wort(wort: "friend", vonMs: 1000, bisMs: 1400),
    ]

    /// Ein Gerät mit Aufnahme-Dienst: Test-Kamera schreibt (nicht wirklich) in den Film-Ordner der Ablage.
    struct Geraet {
        let ablage: AufnahmeAblage
        let abgleich: AbgleichDienst
        let dienst: AufnahmeDienst
        let kamera: TestKamera
    }

    static func geraet(ordner: URL, speicher: SpeicherImArbeitsspeicher, server: TestServer, uhr: HandUhr,
                       geraetId: Kennung, woerter: [Wort] = AufnahmeHilfe.woerter) async throws -> Geraet {
        let ablage = try AufnahmeAblage(ordner: ordner)
        let netz = TestNetz(server: server)
        try await netz.schnellAnmelden(email: "nathan@beispiel.test")
        let abgleich = try AbgleichDienst(speicher: speicher, netz: netz, uhr: AbgleichHilfe.uhr)
        let kamera = TestKamera(ordner: ablage.filmOrdner, uhrMs: uhr.uhr)
        let dienst = AufnahmeDienst(ablage: ablage, kamera: kamera, zuhoerer: TestZuhoerer(woerter: woerter),
                                    abgleich: abgleich, geraetId: geraetId)
        return Geraet(ablage: ablage, abgleich: abgleich, dienst: dienst, kamera: kamera)
    }

    static func gleicherPfad(_ a: URL, _ b: URL) -> Bool {
        a.resolvingSymlinksInPath().standardizedFileURL.path == b.resolvingSymlinksInPath().standardizedFileURL.path
    }
}

@Suite("Aufnahme-Dienst (E03)", .serialized)
struct AufnahmeTests {
    typealias H = AufnahmeHilfe

    @Test("Aufnehmen, Absturz mitten im zweiten Clip, Neustart: Ereignisse, Clips und Wörter sind wieder da")
    func speichernUndNeustart() async throws {
        let ordner = H.frischerOrdner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let speicher = SpeicherImArbeitsspeicher()
        let server = TestServer(uhr: AbgleichHilfe.uhr)
        let uhr = HandUhr(100_000)
        let geraetId = KleinerDreh.geraet
        let plan = SteuerungBau.plan()
        let dreh = KleinerDreh.dreh(plan)
        let einstellungen = SteuerungsEinstellungen(countdownMs: 3000)

        // 1. Erster Start der App: zwei Clips; der zweite läuft noch, als die App abstürzt.
        let a = try await H.geraet(ordner: ordner, speicher: speicher, server: server, uhr: uhr, geraetId: geraetId)
        let steuerung = await a.dienst.neuerDreh(dreh, plan: plan, einstellungen: einstellungen, uhrMs: uhr.uhr)
        try await steuerung.teilStarten()
        uhr.weiter(3000)
        _ = await steuerung.tick()
        let gehoert1 = await SteuerungHilfe.warten { await steuerung.gehoerteWoerter() == H.woerter.count }
        #expect(gehoert1)
        uhr.weiter(10_000)
        try await steuerung.pause()
        try await steuerung.teilStarten()
        uhr.weiter(3000)
        _ = await steuerung.tick()
        let zweimal = H.woerter.count * 2
        let gehoert2 = await SteuerungHilfe.warten { await steuerung.gehoerteWoerter() == zweimal }
        #expect(gehoert2)
        uhr.weiter(4000)
        // Absturz: kein Stopp, kein Transkript für den zweiten Clip.
        let ereignisseVorher = await steuerung.ereignisse()
        let clipsVorher = await steuerung.abgeschlosseneClips()
        #expect(clipsVorher.count == 1)
        let ersterFilm = try #require(clipsVorher.first)
        #expect(H.gleicherPfad(ersterFilm.datei.deletingLastPathComponent(), a.ablage.filmOrdner))

        // 2. Neustart: alles neu, nur Ordner und Speicher bleiben.
        let b = try await H.geraet(ordner: ordner, speicher: speicher, server: server, uhr: uhr, geraetId: geraetId)
        let ereignisseNachher = try await b.abgleich.ereignisse(dreh: dreh.id)
        #expect(ereignisseNachher == ereignisseVorher)
        let stand = try b.ablage.laden(dreh: dreh.id, sprache: einstellungen.sprache)
        #expect(stand.uebersprungen == 0)
        #expect(stand.clips.count == clipsVorher.count)
        let clip = try #require(stand.clips.first)
        #expect(clip.dateiname == ersterFilm.datei.lastPathComponent)
        #expect(clip.drehId == dreh.id)
        #expect(clip.geraetId == geraetId)
        #expect(clip.dauerMs == ersterFilm.dauerMs)
        #expect(clip.start == ersterFilm.start)
        // Auftrag AF: Der Clip weiß, zu welcher Aufnahme er gehört und wo in der Dreh-Zeit sein erstes Bild liegt.
        let ersterStart = try #require(ereignisseVorher.first(where: { $0.art == .aufnahmeStart }))
        #expect(clip.aufnahmeId == ersterStart.id)
        #expect(clip.startDrehMs == ersterStart.zeitMs)
        // Zwei Transkripte: das des fertigen Clips (mit seiner Kennung) und das des Clips, der beim Absturz lief.
        #expect(stand.transkripte.count == 2)
        #expect(stand.transkripte.first?.clipId == clip.id)
        #expect(stand.transkripte.first?.woerter == H.woerter)
        #expect(stand.transkripte.last?.woerter == H.woerter)
        #expect(stand.transkripte.last?.sprache == einstellungen.sprache)
        #expect(try b.ablage.drehs() == [dreh.id])

        // 3. Weiterdrehen nach dem Neustart: Die offene Aufnahme wird beendet, das Ende steht sofort in der Ereignis-Datei.
        let weiter = try await b.dienst.wiederaufnehmen(dreh, plan: plan, einstellungen: einstellungen, uhrMs: uhr.uhr)
        let alleDanach = await weiter.ereignisse()
        #expect(alleDanach.count > ereignisseVorher.count)
        #expect(Array(alleDanach.prefix(ereignisseVorher.count)) == ereignisseVorher)
        #expect(try await b.abgleich.ereignisse(dreh: dreh.id) == alleDanach)

        // 4. Die Ereignisse gehen über den bestehenden Weg an den Server; die Filme nicht.
        let gesendet = await b.abgleich.ereignisseSenden()
        #expect(gesendet == .fertig(alleDanach.count))
        #expect(await server.ereignisse(dreh: dreh.id) == alleDanach)
    }

    @Test("Ein Clip zu Ende: Eintrag und Transkript tragen dieselbe Kennung; Dateiname nach der Regel der Clip-Namen")
    func clipUndTranskript() async throws {
        let ordner = H.frischerOrdner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let uhr = HandUhr(50_000)
        let a = try await H.geraet(ordner: ordner, speicher: SpeicherImArbeitsspeicher(),
                                   server: TestServer(uhr: AbgleichHilfe.uhr), uhr: uhr, geraetId: KleinerDreh.geraet)
        let plan = SteuerungBau.plan()
        let dreh = KleinerDreh.dreh(plan)
        let einstellungen = SteuerungsEinstellungen(countdownMs: 0, videoKuerzel: "D13")
        let steuerung = await a.dienst.neuerDreh(dreh, plan: plan, einstellungen: einstellungen, uhrMs: uhr.uhr)
        try await steuerung.teilStarten()
        _ = await steuerung.tick()
        let gehoert = await SteuerungHilfe.warten { await steuerung.gehoerteWoerter() == H.woerter.count }
        #expect(gehoert)
        uhr.weiter(8000)
        try await steuerung.fertig()

        let stand = try a.ablage.laden(dreh: dreh.id, sprache: "en")
        let fertige = await steuerung.abgeschlosseneClips()
        #expect(stand.clips.map { $0.dateiname } == fertige.map { $0.datei.lastPathComponent })
        let clip = try #require(stand.clips.first)
        let name = try #require(Clipname(text: clip.dateiname))
        #expect(name.videoKuerzel == einstellungen.videoKuerzel)
        #expect(name.geraet == einstellungen.geraet)
        #expect(stand.transkripte.count == stand.clips.count)
        #expect(stand.transkripte.first?.clipId == clip.id)
        #expect(stand.transkripte.first?.woerter == H.woerter)
        let fehler = await a.dienst.schreibFehler
        #expect(fehler == 0)
    }

    @Test("Halbe Zeile nach einem Absturz: wird übersprungen und gezählt, alles davor und danach bleibt")
    func halbeZeile() async throws {
        let ordner = H.frischerOrdner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let ablage = try AufnahmeAblage(ordner: ordner)
        let dreh = Kennung()
        let name = "D13_L01_D_001.mov"
        try ablage.aufnahmeBegonnen(dreh: dreh, clip: name)
        try ablage.woerterAnhaengen([H.woerter[0]], dreh: dreh, clip: name)
        // Die App bricht mitten in einer Zeile ab.
        let datei = ordner.appendingPathComponent("drehs/\(dreh.text)/woerter/D13_L01_D_001.jsonl")
        let griff = try FileHandle(forWritingTo: datei)
        _ = try griff.seekToEnd()
        try griff.write(contentsOf: Data("{\"wort\":\"hal".utf8))
        try griff.close()
        let mitRest = try ablage.laden(dreh: dreh, sprache: "en")
        #expect(mitRest.uebersprungen == 1)
        #expect(mitRest.transkripte.first?.woerter == [H.woerter[0]])

        // Nach dem Neustart geht es weiter: Das nächste Wort bleibt heil.
        let neu = try AufnahmeAblage(ordner: ordner)
        try neu.woerterAnhaengen([H.woerter[1]], dreh: dreh, clip: name)
        let danach = try neu.laden(dreh: dreh, sprache: "en")
        #expect(danach.uebersprungen == 1)
        #expect(danach.transkripte.first?.woerter == [H.woerter[0], H.woerter[1]])
    }

    @Test("Transkripte in der Reihenfolge der Clips, auch über 9 hinaus; Aufnahme ohne Wort behält ihren Platz")
    func reihenfolge() throws {
        let ordner = H.frischerOrdner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let ablage = try AufnahmeAblage(ordner: ordner)
        let dreh = Kennung()
        let namen = ["D13_L01_D_010.mov", "D13_L01_D_002.mov", "D13_L01_D_001.mov"]
        for name in namen { try ablage.aufnahmeBegonnen(dreh: dreh, clip: name) }
        try ablage.woerterAnhaengen([H.woerter[2]], dreh: dreh, clip: "D13_L01_D_010.mov")
        let stand = try ablage.laden(dreh: dreh, sprache: "en")
        #expect(stand.transkripte.count == namen.count)
        #expect(stand.transkripte.map { $0.woerter.count } == [0, 0, 1])
        #expect(AufnahmeAblage.inClipFolge(["D13_L01_D_010", "x", "D13_L01_D_002"]) == ["D13_L01_D_002", "D13_L01_D_010", "x"])
    }

    @Test("Zeilen-Datei: anlegen, anhängen, lesen; Ereignis-Datei bleibt dieselbe Regel")
    func zeilenDatei() throws {
        let ordner = H.frischerOrdner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let datei = ordner.appendingPathComponent("unter/liste.jsonl")
        try ZeilenDatei.anhaengen(Array(H.woerter.prefix(2)), an: datei)
        try ZeilenDatei.anhaengen(Array(H.woerter.suffix(1)), an: datei)
        let gelesen = try ZeilenDatei.lesen(Wort.self, datei: datei)
        #expect(gelesen.werte == H.woerter)
        #expect(gelesen.uebersprungen == 0)
        let fehlt = try ZeilenDatei.lesen(Wort.self, datei: ordner.appendingPathComponent("gibt_es_nicht.jsonl"))
        #expect(fehlt.werte.isEmpty)

        let ereignisse = AbgleichHilfe.ereignisse(3, dreh: Kennung())
        let alsEreignisDatei = try EreignisDatei.schreiben(ereignisse)
        let alsZeilenDatei = try ZeilenDatei.schreiben(ereignisse)
        #expect(alsEreignisDatei == alsZeilenDatei)
        #expect(try EreignisDatei.lesen(alsZeilenDatei).ereignisse == ereignisse)
    }

    @Test("Vorgabe der Kamera: vorn als Standard; Lage aus dem Bildformat des Formats")
    func vorgabe() {
        #expect(AufnahmeVorgabe().seite == .vorn)
        #expect(AufnahmeVorgabe.lage(.quer) == .quer)
        #expect(AufnahmeVorgabe.lage(.hoch) == .hoch)
        #expect(AufnahmeVorgabe.lage(.quadratisch) == .hoch)
        #expect(AufnahmeVorgabe.lage(nil) == .hoch)
        let quer = D8ArchivTests.format("Erfunden quer", "Q", .quer)
        let vorgabe = AufnahmeVorgabe.aus(format: quer, seite: .hinten)
        #expect(vorgabe.seite == .hinten)
        #expect(vorgabe.lage == .quer)
        #expect(vorgabe.drehungGrad == 0)
        #expect(AufnahmeVorgabe(lage: .hoch).drehungGrad == 90)
        let ziel = TestKamera.zielFormat
        let hoch = AufnahmeVorgabe(lage: .hoch).bildgroesse(ziel)
        #expect(hoch.breite < hoch.hoehe)
        let breit = AufnahmeVorgabe(lage: .quer).bildgroesse(ziel)
        #expect(breit.breite > breit.hoehe)
        #expect(breit.breite == hoch.hoehe)
    }

    @Test("Drehs mit ihren Ereignissen: aus Dokument und Ereignis-Datei, auch nach einem Neustart")
    func drehsMitEreignissen() async throws {
        let (_, g) = try await AbgleichHilfe.day13()
        let plan = try AbgleichHilfe.plan()
        let dreh = Dreh(videoId: plan.videoId, nummer: 1, art: .teilFuerTeil, teilIds: plan.alleTeile.map { $0.id },
                        start: AbgleichHilfe.jetzt)
        try await g.dienst.ausfuehren(Schritt(.drehSpeichern(dreh)))
        let ereignisse = AbgleichHilfe.ereignisse(5, dreh: dreh.id)
        try await g.dienst.ereignisseAnhaengen(ereignisse, dreh: dreh.id)
        let geladen = await g.dienst.drehsMitEreignissen()
        #expect(geladen.map { $0.dreh.id } == [dreh.id])
        #expect(geladen.first?.ereignisse == ereignisse)

        let neu = try AbgleichDienst(speicher: g.speicher, netz: g.netz, uhr: AbgleichHilfe.uhr)
        let nachNeustart = await neu.drehsMitEreignissen()
        #expect(nachNeustart == geladen)
    }
}
