import Foundation
import Testing
@testable import DrehKern

// Auftrag E07: der echte Dreh (Aufnahme-Dienst E03, Dreh-Seite E04) steuert die gekoppelten iPhones der Seite „Geräte“ (E05).
// Zwei gedachte Geräte in einem Netz (`TestLeitung`): die Regie (Aufnahme-Dienst, `GeraeteRegie`, Dreh über `DrehSeite`) und
// die Kamera B (`GeraeteKamera` mit eigener Ablage, wie das Kamera-iPhone seine Filme selbst speichert).
//
// Ablauf wie in der App: koppeln, Dreh beginnen (der Ablauf der Seite „Geräte“ ruht, die Kopplungs-Steuerung bekommt einen
// Zweig der Leitung), Start, Pause, Ausfall der Kamera mitten im Take, Wiederkehr, Neustart der Regie, Ende.
// Zeit: Die Uhren laufen nur, wenn der Test sie weiterstellt (`vor`). Erwartete Zahlen kommen aus dem Code (vorher/nachher,
// Dateinamen aus `DrehVorbereiten`), nicht aus dem Kopf.

/// Regie und Kamera B in einem Netz, mit Uhren von Hand und Dateien in frischen Ordnern.
final class MehrKameraSpiel: @unchecked Sendable {
    static let regieName = "iPhone 16 Pro"
    static let kameraName = "iPhone 18 Pro Max"

    let netz = TestFunknetz()
    let leitungsUhr = TestLeitungsUhr()
    let regieUhr = HandUhr(100_000)
    let kameraUhr = HandUhr(140_000)
    let regieBund = SpeicherBund()
    let kameraBund = SpeicherBund()
    let gedaechtnis = GedaechtnisSammler()
    let regieOrdner = AufnahmeHilfe.frischerOrdner()
    let kameraOrdner = AufnahmeHilfe.frischerOrdner()
    let speicher = SpeicherImArbeitsspeicher()
    let server = TestServer(uhr: AbgleichHilfe.uhr)
    /// Die Kennung des Aufnahme-Dienstes ist eine andere als die der Leitung (wie in der App: `cutr.geraet_kennung` und
    /// `kopplung_geraet_id`). Im Dreh mit Kameras zählt die der Leitung.
    let dienstKennung = Kennung()
    let plan = SteuerungBau.plan()
    /// Der Dreh, um den es gerade geht (Schritt 9 legt einen zweiten an).
    private(set) var dreh: Dreh
    let einstellungen = SteuerungsEinstellungen(countdownMs: 3000)
    let kameraAblage: AufnahmeAblage
    let testKamera: TestKamera

    private(set) var regieLeitung: TestLeitung?
    private(set) var regie: GeraeteRegie?
    private(set) var dienst: AufnahmeHilfe.Geraet?
    private(set) var drehZweig: LeitungsZweig?
    private(set) var kopplung: KopplungsSteuerung?
    private(set) var kameraLeitung: TestLeitung?
    private(set) var kamera: GeraeteKamera?

    init() throws {
        dreh = KleinerDreh.dreh(plan)
        kameraAblage = try AufnahmeAblage(ordner: kameraOrdner)
        testKamera = TestKamera(ordner: kameraAblage.filmOrdner, uhrMs: kameraUhr.uhr)
    }

    func aufraeumen() {
        try? FileManager.default.removeItem(at: regieOrdner)
        try? FileManager.default.removeItem(at: kameraOrdner)
    }

    // MARK: Apps

    /// Startet die App der Regie: Aufnahme-Dienst und Seite „Geräte“ (mit dem, was sie sich gemerkt hat).
    func regieStarten() async throws {
        dienst = try await AufnahmeHilfe.geraet(ordner: regieOrdner, speicher: speicher, server: server, uhr: regieUhr,
                                                geraetId: dienstKennung, woerter: [])
        let leitung = TestLeitung(netz: netz, rolle: .regie, id: Kopplung.regie, name: MehrKameraSpiel.regieName,
                                  krypto: TestKrypto(seed: 11), bund: regieBund, uhr: leitungsUhr)
        let sammler = gedaechtnis
        let gemerkt = await sammler.lesen()
        let uhr = leitungsUhr
        let r = GeraeteRegie(leitung: leitung, name: MehrKameraSpiel.regieName, gedaechtnis: gemerkt, uhrMs: regieUhr.uhr,
                             leitungsUhrMs: { uhr.jetztMs }, eigenerZustand: { GeraeteSpiel.regieZustand },
                             merken: { neu in await sammler.setzen(neu) })
        regieLeitung = leitung
        regie = r
        try await r.starten()
        await ruhe()
    }

    /// Startet die App der Kamera: Ihre Clips kommen in ihre eigene Ablage (die Filme liegen in deren Film-Ordner).
    func kameraStarten() async {
        let leitung = TestLeitung(netz: netz, rolle: .kamera, id: Kopplung.b, name: MehrKameraSpiel.kameraName,
                                  krypto: TestKrypto(seed: 22), bund: kameraBund, uhr: leitungsUhr)
        let ablage = kameraAblage
        let uhr = kameraUhr
        let k = GeraeteKamera(
            leitung: leitung, kamera: testKamera,
            hallo: Hallo(name: MehrKameraSpiel.kameraName, geraetArt: .iphone, appVersion: "0.1 (1)"),
            uhrMs: kameraUhr.uhr, zeitpunkt: { Zeitpunkt(millisekunden: 1_765_000_000_000 + uhr.lesen()) },
            vorhandeneDateinamen: { (try? FileManager.default.contentsOfDirectory(atPath: ablage.filmOrdner.path)) ?? [] },
            clipSenke: { clip in try? ablage.clipEintragen(clip) })
        kameraLeitung = leitung
        kamera = k
        await k.starten()
        await ruhe()
    }

    /// Regie und Kamera laufen und sind gekoppelt (Code vom Bildschirm der Regie).
    static func gekoppelt() async throws -> MehrKameraSpiel {
        let s = try MehrKameraSpiel()
        try await s.regieStarten()
        await s.kameraStarten()
        await s.regie?.koppelnBeginnen()
        let code = try #require(await s.regie?.ansicht().codeText)
        await s.kamera?.koppeln(code: code)
        await s.ruhe()
        await s.vor(2500)
        return s
    }

    /// „Drehen“ auf der Regie: der Dreh mit den Kameras, wie die Dreh-Seite ihn anlegt. `neu`: ein weiterer Dreh desselben
    /// Videos (Nochmal oder Von vorn nach dem Durchlauf).
    func drehBeginnen(_ neu: Dreh? = nil) async throws {
        if let neu { dreh = neu }
        let r = try #require(regie)
        let d = try #require(dienst)
        let zweig = await r.drehBeginnen()
        let gemerkt = await r.gemerkteGeraete()
        drehZweig = zweig
        kopplung = try await DrehSeite.steuerungAnlegen(
            dienst: d.dienst, dreh: dreh, plan: plan, textModus: .ablesen, drehs: [], einstellungen: einstellungen,
            mitKameras: zweig, videoArt: .langvideo, name: MehrKameraSpiel.regieName, gedaechtnis: gemerkt,
            uhrMs: regieUhr.uhr)
        await ruhe()
    }

    /// Die App der Regie stürzt mitten im Dreh ab: nichts wird mehr gelesen oder gesendet, die Leitung ist zu.
    func regieAbsturz() async {
        await kopplung?.schliessen()
        await regie?.schliessen()
        kopplung = nil
        drehZweig = nil
        regie = nil
        dienst = nil
        regieLeitung = nil
        await ruhe()
    }

    /// Die App der Regie startet neu und nimmt den offenen Dreh wieder auf (wie die Dreh-Seite nach einem Absturz).
    func regieWiederaufnehmen() async throws {
        try await regieStarten()
        let r = try #require(regie)
        let d = try #require(dienst)
        let zweig = await r.drehBeginnen()
        let gemerkt = await r.gemerkteGeraete()
        drehZweig = zweig
        kopplung = try await DrehSeite.steuerungWiederaufnehmen(
            dienst: d.dienst, dreh: dreh, plan: plan, drehs: [], einstellungen: einstellungen, mitKameras: zweig,
            videoArt: .langvideo, name: MehrKameraSpiel.regieName, gedaechtnis: gemerkt, uhrMs: regieUhr.uhr)
        await ruhe()
    }

    /// „Dreh beenden“: Die Kameras bekommen `ende`, danach gehört die Leitung wieder der Seite „Geräte“.
    func drehBeenden() async throws {
        let k = try #require(kopplung)
        let vorEnde = await k.alleBeendet()
        #expect(vorEnde == false)
        await DrehSeite.beenden(k)
        await ruhe()
        await vor(1000)
        let beendet = await k.alleBeendet()
        #expect(beendet)
        let gemerkt = await k.regieStand().gemerkteGeraete
        await k.abgeben()
        kopplung = nil
        drehZweig = nil
        await regie?.drehBeendet(gedaechtnis: gemerkt)
        await ruhe()
    }

    func befehl(_ b: DrehBefehl) async throws {
        let k = try #require(kopplung)
        try await DrehSeite.ausfuehren(b, an: k)
        await ruhe()
    }

    // MARK: Zeit

    func ruhe() async {
        var still = 0
        for _ in 0..<3000 {
            if await istRuhig() {
                still += 1
                if still >= 5 { return }
            } else {
                still = 0
            }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
    }

    private func istRuhig() async -> Bool {
        if let r = regie, let l = regieLeitung {
            if r.verteilteMeldungen() != l.meldungsProtokoll().count { return false }
            let fertig = await r.allesVerarbeitet()
            if !fertig { return false }
            let frei = await r.sendetNichts()
            if !frei { return false }
        }
        if let k = kopplung, let z = drehZweig {
            let fertig = await k.verarbeiteteMeldungen()
            if fertig != z.zugestellt() { return false }
            let frei = await k.sendetNichts()
            if !frei { return false }
        }
        if let k = kamera, let l = kameraLeitung {
            if k.verteilteMeldungen() != l.meldungsProtokoll().count { return false }
            let ruhig = await k.ruhig()
            if !ruhig { return false }
        }
        return true
    }

    func vor(_ ms: Int, schritt: Int = 250) async {
        var rest = ms
        while rest > 0 {
            let s = min(schritt, rest)
            rest -= s
            regieUhr.weiter(s)
            kameraUhr.weiter(s)
            leitungsUhr.vor(s)
            await regie?.tick()
            _ = await kopplung?.tick()
            await kamera?.tick()
            await ruhe()
        }
    }

    // MARK: Lesen

    func kameraNimmtAuf() async -> Bool {
        let z = await testKamera.zustand()
        return z.nimmtAuf
    }

    func zeileB() async -> KopplungsGeraet? {
        let a = await kopplung?.ansicht()
        return a?.geraete.first { $0.id == Kopplung.b }
    }

    /// Die Clips, die bei der Regie liegen (Ablage des Drehs), getrennt nach Gerät.
    func regieClips(_ geraet: Kennung) throws -> [Clip] {
        let stand = try AufnahmeAblage(ordner: regieOrdner).laden(dreh: dreh.id, sprache: einstellungen.sprache)
        return stand.clips.filter { $0.geraetId == geraet }
    }

    /// Die Clips, die die Kamera selbst abgelegt hat (ihre Filme bleiben auf ihr).
    func kameraClips() throws -> [Clip] {
        try kameraAblage.laden(dreh: dreh.id, sprache: einstellungen.sprache).clips
    }

    /// Die Ereignisse des Drehs in der Ereignis-Datei der Regie.
    func ereignisse() async throws -> [Ereignis] {
        let d = try #require(dienst)
        return try await d.abgleich.ereignisse(dreh: dreh.id)
    }

    /// Der Dateiname des n-ten Clips der Kamera B, wie der Kern ihn bildet.
    func nameB(_ nummer: Int) throws -> String {
        let v = DrehSeite.vorbereiten(dreh: dreh, einstellungen: einstellungen, videoArt: .langvideo)
        return try #require(v.clipDateiname(geraet: .b, nummer: nummer))
    }
}

@Suite("Dreh mit mehreren Kameras (E07)", .serialized)
struct E07MehrKameraTests {
    typealias Zaehler = KopplungsZaehler

    @Test("Zwei Geräte: Start, Pause, Ausfall mitten im Take, Wiederkehr, Neustart der Regie – kein Take, kein Clip geht verloren")
    func zweiGeraete() async throws {
        let s = try await MehrKameraSpiel.gekoppelt()
        defer { s.aufraeumen() }
        let buchstabe = try #require(await s.regie?.ansicht().zeilen.first { $0.id == Kopplung.b }).buchstabe

        // 1. Dreh beginnen: Die Seite „Geräte“ ruht, die Kamera meldet sich beim Dreh und steht als bereit da.
        try await s.drehBeginnen()
        await s.vor(3000)
        let laeuft = await s.regie?.drehLaeuft()
        #expect(laeuft == true)
        let bereit = try #require(await s.zeileB())
        #expect(bereit.stand == .bereit)
        #expect(bereit.buchstabe == buchstabe)
        let ansichtBereit = try #require(await s.kopplung?.ansicht())
        #expect(ansichtBereit.geraete.count == 2)
        #expect(ansichtBereit.hinweis == nil)
        #expect(ansichtBereit.drehen.phase == .bereit)
        let vonSelbst = DrehSeite.nachAnlegen(alleErreichbar: ansichtBereit.alleErreichbar, gewartetMs: 0)
        #expect(vonSelbst == .starten)
        let menue = AufnahmeMenueTeil.imDreh(hatWarnung: false, kameraWechsel: false,
                                             kameraAnzahl: ansichtBereit.geraete.count)
        #expect(menue.contains(.kameras))

        // 2. Start: Die Kamera läuft sofort (Countdown), die Regie nach dem Countdown.
        try await s.befehl(.starten)
        let bSofort = await s.kameraNimmtAuf()
        #expect(bSofort)
        await s.vor(3000)
        let imTake = try #require(await s.kopplung?.ansicht())
        #expect(imTake.drehen.phase == .aufnahme)
        #expect(imTake.geraete.allSatisfy { g in g.stand == .nimmtAuf })
        await s.vor(5000)

        // 3. Pause: Beide hören auf; der Clip der Kamera liegt auf ihr und ist als Eintrag bei der Regie (mit Dreh-Zeit).
        try await s.befehl(.pause)
        await s.vor(1000)
        let bAus = await s.kameraNimmtAuf()
        #expect(bAus == false)
        let beiB1 = try s.kameraClips()
        let anRegie1 = try s.regieClips(Kopplung.b)
        let eigene1 = try s.regieClips(Kopplung.regie)
        let eins = [try s.nameB(1)]
        #expect(beiB1.map { c in c.dateiname } == eins)
        #expect(anRegie1.map { c in c.dateiname } == eins)
        #expect(eigene1.count == 1)
        let clipB = try #require(anRegie1.first)
        let clipD = try #require(eigene1.first)
        let startB = try #require(clipB.startDrehMs)
        let startD = try #require(clipD.startDrehMs)
        // Beide enden zusammen (± 0,2 s); die Kamera begann mit dem Countdown.
        let endeB = startB + clipB.dauerMs
        let endeD = startD + clipD.dauerMs
        #expect(abs(endeB - endeD) <= 200)
        #expect(startB < startD)
        let nachPause = try await s.ereignisse()
        #expect(Zaehler.von(nachPause, Kopplung.b, .aufnahmeStart) == 1)
        #expect(Zaehler.von(nachPause, Kopplung.b, .aufnahmeEnde) == 1)
        #expect(Zaehler.ohneDoppelte(nachPause))

        // 4. Ausfall mitten im Take: Die Kamera nimmt weiter auf, die Regie zeigt sie als nicht erreichbar.
        try await s.befehl(.starten)
        await s.vor(5000)
        s.netz.abreissen()
        await s.ruhe()
        await s.vor(6000)
        let weg = try #require(await s.zeileB())
        #expect(weg.stand == .nichtErreichbarNimmtAuf)
        let ansichtWeg = try #require(await s.kopplung?.ansicht())
        #expect(ansichtWeg.hinweis == weg.zeile)
        // Die Dreh-Seite zeigt den Satz der Kopplung (er geht dem der Regie vor).
        let seiteWeg = DrehSeitenStand(ansichtWeg)
        #expect(seiteWeg.hinweis == weg.zeile)
        let bWeiter = await s.kameraNimmtAuf()
        #expect(bWeiter)
        // Die Regie macht Pause, solange die Kamera weg ist: Das kommt erst mit der Wiederkehr an.
        try await s.befehl(.pause)
        await s.vor(1000)
        let bNochAn = await s.kameraNimmtAuf()
        #expect(bNochAn)

        // 5. Wiederkehr: Die Pause kommt an, der zweite Clip und alle Ereignisse der Kamera kommen nach, nichts doppelt.
        s.netz.wiederherstellen()
        await s.ruhe()
        await s.vor(6000)
        let da = try #require(await s.zeileB())
        #expect(da.stand == .bereit)
        let bAus2 = await s.kameraNimmtAuf()
        #expect(bAus2 == false)
        let zweiNamen = [try s.nameB(1), try s.nameB(2)]
        let aufBzweiNamen = try s.kameraClips().map { c in c.dateiname }
        let anRegiezweiNamen = try s.regieClips(Kopplung.b).map { c in c.dateiname }
        #expect(aufBzweiNamen == zweiNamen)
        #expect(anRegiezweiNamen == zweiNamen)
        let nachWiederkehr = try await s.ereignisse()
        #expect(Zaehler.von(nachWiederkehr, Kopplung.b, .aufnahmeStart) == 2)
        #expect(Zaehler.von(nachWiederkehr, Kopplung.b, .aufnahmeEnde) == 2)
        #expect(Zaehler.ohneDoppelte(nachWiederkehr))
        let takesD = Zaehler.von(nachWiederkehr, Kopplung.regie, .aufnahmeStart)
        let takesB = Zaehler.von(nachWiederkehr, Kopplung.b, .aufnahmeStart)
        #expect(takesB == takesD)

        // 6. Neustart der Regie mitten im dritten Take: Die Kamera nimmt weiter auf; nach dem Neustart steht der Dreh in der
        //    Pause, die Kamera meldet sich neu, bekommt die Pause, ihr Clip kommt an.
        try await s.befehl(.starten)
        await s.vor(5000)
        let vorAbsturz = try await s.ereignisse()
        let eigeneVorAbsturz = try s.regieClips(Kopplung.regie).count
        await s.regieAbsturz()
        await s.vor(2000)
        let bLaeuftOhneRegie = await s.kameraNimmtAuf()
        #expect(bLaeuftOhneRegie)
        try await s.regieWiederaufnehmen()
        await s.vor(6000)
        let nachNeustart = try #require(await s.kopplung?.ansicht())
        #expect(nachNeustart.drehen.phase == .pause)
        #expect(nachNeustart.hinweis == nil)
        let bNeu = try #require(await s.zeileB())
        #expect(bNeu.buchstabe == buchstabe)
        #expect(bNeu.stand == .bereit)
        let bAus3 = await s.kameraNimmtAuf()
        #expect(bAus3 == false)
        let dreiNamen = [try s.nameB(1), try s.nameB(2), try s.nameB(3)]
        let aufBdreiNamen = try s.kameraClips().map { c in c.dateiname }
        let anRegiedreiNamen = try s.regieClips(Kopplung.b).map { c in c.dateiname }
        #expect(aufBdreiNamen == dreiNamen)
        #expect(anRegiedreiNamen == dreiNamen)
        let nachNeustartDatei = try await s.ereignisse()
        #expect(Array(nachNeustartDatei.prefix(vorAbsturz.count)) == vorAbsturz)
        #expect(Zaehler.von(nachNeustartDatei, Kopplung.b, .aufnahmeStart) == 3)
        #expect(Zaehler.von(nachNeustartDatei, Kopplung.b, .aufnahmeEnde) == 3)
        #expect(Zaehler.ohneDoppelte(nachNeustartDatei))

        // 7. Nach dem Neustart gehen die Befehle wieder an beide: ein vierter Take, dann „Dreh beenden“.
        try await s.befehl(.starten)
        let bVier = await s.kameraNimmtAuf()
        #expect(bVier)
        await s.vor(8000)
        try await s.drehBeenden()
        let bEnde = await s.kameraNimmtAuf()
        #expect(bEnde == false)
        let beendet = await s.kamera?.kameraSteuerung()?.ansicht().beendet
        #expect(beendet == true)
        let vierNamen = try [1, 2, 3, 4].map { n in try s.nameB(n) }
        let aufBvierNamen = try s.kameraClips().map { c in c.dateiname }
        let anRegievierNamen = try s.regieClips(Kopplung.b).map { c in c.dateiname }
        #expect(aufBvierNamen == vierNamen)
        #expect(anRegievierNamen == vierNamen)
        let alle = try await s.ereignisse()
        let regieTakes = Zaehler.von(alle, Kopplung.regie, .aufnahmeStart)
        let kameraTakes = Zaehler.von(alle, Kopplung.b, .aufnahmeStart)
        #expect(kameraTakes == 4)
        #expect(regieTakes == kameraTakes)
        #expect(Zaehler.ohneDoppelte(alle))
        // Die eigenen Clips der Regie tragen die Dreh-Zeit (der Eintrag nach dem Stopp ersetzt den ersten). Der Film, der beim
        // Absturz offen war, fehlt (wie beim iPhone allein, E03); dazu kam der nach dem Neustart.
        let eigeneAmEnde = try s.regieClips(Kopplung.regie)
        let eigeneErwartet = eigeneVorAbsturz + 1
        #expect(eigeneAmEnde.count == eigeneErwartet)
        #expect(eigeneAmEnde.allSatisfy { c in c.startDrehMs != nil })
        let unterDienstKennung = try s.regieClips(s.dienstKennung)
        #expect(unterDienstKennung.isEmpty)

        // 8. Nach dem Dreh: Die Seite „Geräte“ läuft wieder, die Kamera steht mit ihrem Buchstaben verbunden da.
        await s.vor(GeraeteTakt.wiederDaZeigenMs + 3000, schritt: 500)
        let wieder = await s.regie?.drehLaeuft()
        #expect(wieder == false)
        let zeile = try #require(await s.regie?.ansicht().zeilen.first { $0.id == Kopplung.b })
        #expect(zeile.buchstabe == buchstabe)
        #expect(zeile.verbindung == .verbunden)

        // 9. Ein zweiter Dreh auf derselben Leitung (Nochmal oder Von vorn nach dem Durchlauf): B macht wieder mit.
        try await s.drehBeginnen(KleinerDreh.dreh(s.plan, nummer: 2))
        let zweiterDrehLaeuft = await s.regie?.drehLaeuft()
        #expect(zweiterDrehLaeuft == true)
        // Wie die Dreh-Seite: erst starten, wenn B sich beim neuen Dreh gemeldet hat (`DrehSeite.nachAnlegen`).
        await s.vor(3000)
        let ansichtZweiter = try #require(await s.kopplung?.ansicht())
        let vonSelbstZweiter = DrehSeite.nachAnlegen(alleErreichbar: ansichtZweiter.alleErreichbar, gewartetMs: 3000)
        #expect(vonSelbstZweiter == .starten)
        let clipsVorher = try s.kameraClips().count
        try await s.befehl(.starten)
        let bZweiter = await s.kameraNimmtAuf()
        #expect(bZweiter)
        await s.vor(6000)
        try await s.drehBeenden()
        let bZweiterEnde = await s.kameraNimmtAuf()
        #expect(bZweiterEnde == false)
        let clipsNachher = try s.kameraClips().count
        #expect(clipsNachher == clipsVorher + 1)
        let anRegieZweiter = try s.regieClips(Kopplung.b).count
        #expect(anRegieZweiter == clipsNachher)
        let zweiteEreignisse = try await s.ereignisse()
        #expect(Zaehler.von(zweiteEreignisse, Kopplung.b, .aufnahmeStart) == 1)
        #expect(Zaehler.ohneDoppelte(zweiteEreignisse))
    }

    @Test("Regeln der Dreh-Seite mit Kameras: wann der Dreh die Kameras mitnimmt, Clip-Namen ohne Kürzel, Menü")
    func regeln() throws {
        let kamera = Geraet(id: Kopplung.b, name: "iPhone 18 Pro Max", rolle: .kamera, buchstabe: .b)
        let regie = Geraet(id: Kopplung.regie, name: "iPhone 16 Pro", rolle: .regie, buchstabe: .d)
        #expect(DrehSeite.mitKameras(istRegie: true, gedaechtnis: [regie, kamera]))
        #expect(DrehSeite.mitKameras(istRegie: true, gedaechtnis: [regie]) == false)
        #expect(DrehSeite.mitKameras(istRegie: false, gedaechtnis: [regie, kamera]) == false)

        let plan = SteuerungBau.plan()
        let dreh = KleinerDreh.dreh(plan)
        let mit = DrehSeite.vorbereiten(dreh: dreh, einstellungen: SteuerungsEinstellungen(), videoArt: .langvideo)
        #expect(mit.freiTag == nil)
        let ohneKuerzel = SteuerungsEinstellungen(videoKuerzel: "")
        let ohne = DrehSeite.vorbereiten(dreh: dreh, einstellungen: ohneKuerzel, videoArt: .langvideo)
        #expect(ohne.freiTag != nil)
        let nameB = ohne.clipDateiname(geraet: .b, nummer: 1)
        let nameC = ohne.clipDateiname(geraet: .c, nummer: 1)
        #expect(nameB != nil)
        #expect(nameB != nameC)

        #expect(DrehSeite.nachAnlegen(alleErreichbar: false, gewartetMs: 0) == nil)
        #expect(DrehSeite.nachAnlegen(alleErreichbar: false, gewartetMs: DrehSeite.kamerasWartenMs) == .keiner)
        #expect(DrehSeite.nachAnlegen(alleErreichbar: true, gewartetMs: DrehSeite.kamerasWartenMs) == .starten)

        let allein = AufnahmeMenueTeil.imDreh(hatWarnung: false, kameraWechsel: true)
        #expect(allein.contains(.kameras) == false)
        #expect(allein.contains(.kameraDaten) == false)
        let zwei = AufnahmeMenueTeil.imDreh(hatWarnung: false, kameraWechsel: true, kameraAnzahl: 2)
        #expect(zwei.contains(.kameras))
        #expect(zwei.contains(.kameraDaten))
        #expect(zwei.last == .beenden)
    }
}
