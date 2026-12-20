import Foundation
import Testing
@testable import DrehKern

// Auftrag VK3: die Kopplungs-Steuerung im Kern (Regie: `KopplungsSteuerung`, Kamera: `KameraSteuerung`), zusammen über
// `TestLeitung` (Netz im Speicher), `TestKamera` und Uhren von Hand. Ein Dreh mit der Regie (D) und zwei Kameras (B, C).
//
// Zeit: Alle Uhren laufen nur, wenn der Test sie weiterstellt (`vor`); jeder Schritt ruft `tick()` bei der Regie und bei den
// Kameras und wartet dann, bis alle Meldungen verarbeitet sind (`ruhe`). Die Dreh-Zeit 0 ist das Ende des Countdowns der Regie.
// Erwartete Zahlen stehen fest im Test oder kommen aus dem Code selbst (Vergleich mit dem Wert, den der Kern liefert).

/// Sammelt die Clips, die die Regie an ihre Senke gibt (so, wie die App sie ablegt).
actor ClipSammler {
    private var liste: [Clip] = []

    func dazu(_ clip: Clip) { liste.append(clip) }
    func lesen() -> [Clip] { liste }
}

/// Eine Kamera im Spiel mit allem, was der Test von ihr braucht.
struct SpielKamera {
    let id: Kennung
    let leitung: TestLeitung
    let kamera: TestKamera
    let uhr: HandUhr
    let steuerung: KameraSteuerung
    let sammler: Sammler
    /// Die Aufträge „Bilder liefern, Stufe …“, die der Kern der App dieser Kamera gab (VK9).
    let auftraege: AuftragSammler
}

/// Eine Regie und zwei Kameras in einem Netz, mit Uhren von Hand.
final class KopplungsSpiel: @unchecked Sendable {
    static let ordner = URL(fileURLWithPath: "/tmp/cutr-kopplung-steuerung-test", isDirectory: true)
    static let uhrAnfang = 100_000
    static let uhrzeitAnfang = 1_765_000_000_000
    static let regieName = "iPhone 16 Pro"
    static let nameB = "iPhone 18 Pro Max"
    static let nameC = "iPhone 13 Pro Max"

    let netz: TestFunknetz
    let leitungsUhr: TestLeitungsUhr
    let regieUhr: HandUhr
    let regieBund: SpeicherBund
    let plan: Plan
    let dreh: Dreh
    let vorbereiten: DrehVorbereiten
    let einstellungen: SteuerungsEinstellungen
    let regieSammler: Sammler
    let clipSammler: ClipSammler
    /// Die Bilder, die die Regie zeigt (VK9).
    let bildSammler: BildSammler

    private(set) var regieLeitung: TestLeitung
    private(set) var regieKamera: TestKamera
    private(set) var regie: KopplungsSteuerung
    private(set) var kameras: [SpielKamera] = []
    /// Die Regie ist abgestürzt und noch nicht wieder da.
    private(set) var regieAus = false

    init(art: DrehArt, countdownMs: Int) {
        let netz = TestFunknetz()
        let leitungsUhr = TestLeitungsUhr()
        let regieUhr = HandUhr(KopplungsSpiel.uhrAnfang)
        let regieBund = SpeicherBund()
        let plan = SteuerungBau.plan()
        let dreh = KleinerDreh.dreh(plan, art: art)
        let einstellungen = SteuerungsEinstellungen(countdownMs: countdownMs)
        let vorbereiten = DrehVorbereiten(videoKuerzel: einstellungen.videoKuerzel, drehNummer: 1, drehId: dreh.id,
                                          videoArt: .langvideo)!
        let regieSammler = Sammler()
        let clipSammler = ClipSammler()
        let bildSammler = BildSammler()
        let leitung = TestLeitung(netz: netz, rolle: .regie, id: Kopplung.regie, name: KopplungsSpiel.regieName,
                                  krypto: TestKrypto(seed: 11), bund: regieBund, uhr: leitungsUhr)
        let kamera = TestKamera(ordner: KopplungsSpiel.ordner, uhrMs: regieUhr.uhr)
        let regie = KopplungsSteuerung.neu(
            dreh: dreh, plan: plan, vorbereiten: vorbereiten, name: KopplungsSpiel.regieName, leitung: leitung,
            kamera: kamera, zuhoerer: TestZuhoerer(woerter: []), einstellungen: einstellungen, uhrMs: regieUhr.uhr,
            senke: { neu in await regieSammler.dazu(neu) }, clipSenke: { clip in await clipSammler.dazu(clip) },
            bildSenke: { geraet, daten, breite, hoehe in await bildSammler.dazu(geraet, daten, breite, hoehe) })
        self.netz = netz
        self.leitungsUhr = leitungsUhr
        self.regieUhr = regieUhr
        self.regieBund = regieBund
        self.plan = plan
        self.dreh = dreh
        self.vorbereiten = vorbereiten
        self.einstellungen = einstellungen
        self.regieSammler = regieSammler
        self.clipSammler = clipSammler
        self.bildSammler = bildSammler
        self.regieLeitung = leitung
        self.regieKamera = kamera
        self.regie = regie
    }

    /// Die Regie ist sichtbar, B und C sind gekoppelt (B zuerst) und haben sich gemeldet; die Kameras sind „bereit“.
    static func gekoppelt(art: DrehArt = .teilFuerTeil, countdownMs: Int = 3000, versatzB: Int = 40_000,
                          vorschauQuelle: VorschauQuelle? = nil) async throws -> KopplungsSpiel {
        let s = KopplungsSpiel(art: art, countdownMs: countdownMs)
        try await s.regie.starten()
        s.kameraDazu(Kopplung.b, name: nameB, seed: 22, versatzMs: versatzB, vorschauQuelle: vorschauQuelle)
        s.kameraDazu(Kopplung.c, name: nameC, seed: 33, versatzMs: -7_000, vorschauQuelle: vorschauQuelle)
        for k in s.kameras {
            await k.steuerung.starten()
            try await k.leitung.suchen()
            let code = try await s.regieLeitung.neuerCode()
            try await k.steuerung.koppeln(code: code.ziffern)
            await s.ruhe()
        }
        await s.vor(2500)
        return s
    }

    func kameraDazu(_ id: Kennung, name: String, seed: UInt64, versatzMs: Int, vorschauQuelle: VorschauQuelle? = nil) {
        let uhr = HandUhr(KopplungsSpiel.uhrAnfang + versatzMs)
        let leitung = TestLeitung(netz: netz, rolle: .kamera, id: id, name: name, krypto: TestKrypto(seed: seed),
                                  bund: SpeicherBund(), uhr: leitungsUhr)
        let kamera = TestKamera(ordner: KopplungsSpiel.ordner, uhrMs: uhr.uhr)
        let sammler = Sammler()
        let auftraege = AuftragSammler()
        let steuerung = KameraSteuerung(
            leitung: leitung, kamera: kamera, regie: Gegenstelle(id: Kopplung.regie, name: KopplungsSpiel.regieName),
            hallo: Hallo(name: name, geraetArt: .iphone, appVersion: "0.2 (1)"), uhrMs: uhr.uhr,
            zeitpunkt: { Zeitpunkt(millisekunden: KopplungsSpiel.uhrzeitAnfang + uhr.lesen()) },
            senke: { neu in await sammler.dazu(neu) }, liveSenke: { auftrag in await auftraege.dazu(auftrag) },
            vorschauQuelle: vorschauQuelle)
        kameras.append(SpielKamera(id: id, leitung: leitung, kamera: kamera, uhr: uhr, steuerung: steuerung, sammler: sammler,
                                   auftraege: auftraege))
    }

    var b: SpielKamera { kameras[0] }
    var c: SpielKamera { kameras[1] }

    // MARK: Zeit

    /// Alle Meldungen sind verarbeitet und nichts ist mehr zu senden (über etwa fünf Prüfungen hintereinander).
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
        if !regieAus {
            let verarbeitet = await regie.verarbeiteteMeldungen()
            let angekommen = regieLeitung.meldungsProtokoll().count
            if verarbeitet != angekommen { return false }
            let frei = await regie.sendetNichts()
            if !frei { return false }
        }
        for k in kameras {
            let verarbeitet = await k.steuerung.verarbeiteteMeldungen()
            let angekommen = k.leitung.meldungsProtokoll().count
            if verarbeitet != angekommen { return false }
            let frei = await k.steuerung.sendetNichts()
            if !frei { return false }
        }
        return true
    }

    /// Die Zeit um `ms` weiter, in Schritten; nach jedem Schritt tickt alles und kommt zur Ruhe.
    func vor(_ ms: Int, schritt: Int = 250) async {
        var rest = ms
        while rest > 0 {
            let s = min(schritt, rest)
            rest -= s
            regieUhr.weiter(s)
            leitungsUhr.vor(s)
            for k in kameras { k.uhr.weiter(s) }
            if !regieAus { _ = await regie.tick() }
            for k in kameras { await k.steuerung.tick() }
            await ruhe()
        }
    }

    // MARK: Bedienen

    func teilStarten() async throws {
        try await regie.teilStarten()
        await ruhe()
    }

    func weiter() async throws {
        try await regie.weiter()
        await ruhe()
    }

    func pause() async throws {
        try await regie.pause()
        await ruhe()
    }

    func fertig() async throws {
        try await regie.fertig()
        await ruhe()
    }

    /// Die App der Regie stürzt ab: nichts wird mehr gelesen oder gesendet, die Verbindungen sind zu.
    func abstuerzen() async {
        await regie.schliessen()
        regieAus = true
    }

    /// Die App der Regie startet neu und stellt den Dreh aus den Ereignissen her (`wiederaufnehmen`).
    /// - Returns: die Ereignisse, die beim Herstellen entstanden (die App hängt sie an die Datei).
    @discardableResult
    func neustarten(ereignisse: [Ereignis], regieNullMs: Int?) async throws -> [Ereignis] {
        let leitung = TestLeitung(netz: netz, rolle: .regie, id: Kopplung.regie, name: KopplungsSpiel.regieName,
                                  krypto: TestKrypto(seed: 11), bund: regieBund, uhr: leitungsUhr)
        let kamera = TestKamera(ordner: KopplungsSpiel.ordner, uhrMs: regieUhr.uhr)
        let sammler = regieSammler
        let clips = clipSammler
        let bilder = bildSammler
        let ergebnis = await KopplungsSteuerung.wiederaufnehmen(
            dreh: dreh, plan: plan, vorbereiten: vorbereiten, name: KopplungsSpiel.regieName, leitung: leitung,
            ereignisse: ereignisse, kamera: kamera, zuhoerer: TestZuhoerer(woerter: []), einstellungen: einstellungen,
            uhrMs: regieUhr.uhr, regieNullMs: regieNullMs,
            senke: { neu in await sammler.dazu(neu) }, clipSenke: { clip in await clips.dazu(clip) },
            bildSenke: { geraet, daten, breite, hoehe in await bilder.dazu(geraet, daten, breite, hoehe) })
        regieLeitung = leitung
        regieKamera = kamera
        regie = ergebnis.steuerung
        regieAus = false
        try await regie.starten()
        return ergebnis.neueEreignisse
    }

    // MARK: Lesen

    func nimmtAuf(_ k: SpielKamera) async -> Bool {
        let z = await k.kamera.zustand()
        return z.nimmtAuf
    }

    func regieNimmtAuf() async -> Bool {
        let z = await regieKamera.zustand()
        return z.nimmtAuf
    }

    func ansicht() async -> KopplungsAnsicht { await regie.ansicht() }

    func zeile(_ id: Kennung) async -> KopplungsGeraet? {
        let a = await regie.ansicht()
        return a.geraete.first { $0.id == id }
    }

    /// Die Dauer des einzigen Clips einer Kamera.
    func dauer(_ k: SpielKamera) async -> Int? {
        let clips = await k.steuerung.abgeschlosseneClips()
        return clips.first?.dauerMs
    }

    /// Die Dauer des Clips der Regie (aus der Liste aller Clips).
    func regieDauer() async -> Int? {
        let clips = await regie.clips()
        return clips.first { $0.geraetId == Kopplung.regie }?.dauerMs
    }

    /// Dateinamen der Clips einer Kamera, in der Reihenfolge ihres Entstehens.
    func namen(_ k: SpielKamera) async -> [String] {
        let clips = await k.steuerung.abgeschlosseneClips()
        return clips.map { $0.datei.lastPathComponent }
    }
}

enum KopplungsZaehler {
    /// Wie viele Ereignisse dieser Art von diesem Gerät in der Liste stehen (`aufnahme_start` der Kamera B …).
    static func von(_ liste: [Ereignis], _ geraet: Kennung, _ art: EreignisArt) -> Int {
        liste.filter { $0.geraetId == geraet && $0.art == art }.count
    }

    /// Wie viele Kopplungs-Ereignisse (`geraet_da`, `geraet_weg`) der Regie ein Gerät betreffen.
    static func ueber(_ liste: [Ereignis], _ geraet: Kennung, _ art: EreignisArt) -> Int {
        liste.filter { $0.art == art && $0.betroffenesGeraet == geraet }.count
    }

    static func ohneDoppelte(_ liste: [Ereignis]) -> Bool {
        let ids = liste.map { $0.id }
        return Set(ids).count == ids.count
    }
}

@Suite("Kopplungs-Steuerung (VK3)")
struct KopplungsSteuerungTests {
    typealias Zaehler = KopplungsZaehler

    // MARK: Aufbau

    @Test("Koppeln: Regie D, die Kameras B und C mit Namen, Buchstabe und Zustand; ohne Hinweis")
    func aufbau() async throws {
        let s = try await KopplungsSpiel.gekoppelt()
        let a = await s.ansicht()
        #expect(a.geraete.count == 3)
        #expect(a.hinweis == nil)
        #expect(a.alleErreichbar)
        #expect(a.drehen.phase == .bereit)

        let regieZeile = await s.zeile(Kopplung.regie)
        #expect(regieZeile?.istRegie == true)
        #expect(regieZeile?.buchstabe == .d)
        #expect(regieZeile?.stand == .bereit)

        let b = await s.zeile(Kopplung.b)
        #expect(b?.buchstabe == .b)
        #expect(b?.geraetName == KopplungsSpiel.nameB)
        #expect(b?.stand == .bereit)
        #expect(b?.zustand != nil)
        let c = await s.zeile(Kopplung.c)
        #expect(c?.buchstabe == .c)
        #expect(c?.geraetName == KopplungsSpiel.nameC)
        #expect(c?.stand == .bereit)

        // Die Zeile kommt fertig aus dem Kern: Name der Geräte-Liste, ein Punkt, der Stand.
        let erwarteteZeile = (b?.name ?? "") + " · " + KopplungsSaetze.bereit
        #expect(b?.zeile == erwarteteZeile)

        let kb = await s.b.steuerung.ansicht()
        #expect(kb.buchstabe == .b)
        #expect(kb.platz != nil)
        #expect(kb.verbunden)
        #expect(kb.nimmtAuf == false)
        #expect(kb.abgewiesen == false)
        #expect(kb.beendet == false)
        #expect(kb.clipZahl == 0)
        #expect(kb.hinweis == nil)
        let kc = await s.c.steuerung.ansicht()
        #expect(kc.buchstabe == .c)
    }

    // MARK: Ein ganzer Plan mit zwei Kameras

    @Test("Ganzer Plan: Start, Nochmal, Weiter bis zum Ende; alle Kameras laufen und enden zusammen, je ein Clip")
    func ganzerPlan() async throws {
        let s = try await KopplungsSpiel.gekoppelt()
        try await s.teilStarten()

        // Die Kameras laufen sofort, die Regie erst nach dem Countdown.
        let bLaeuft = await s.nimmtAuf(s.b)
        let cLaeuft = await s.nimmtAuf(s.c)
        let regieSofort = await s.regieNimmtAuf()
        #expect(bLaeuft)
        #expect(cLaeuft)
        #expect(regieSofort == false)
        let imCountdown = await s.ansicht()
        #expect(imCountdown.drehen.phase == .countdown)

        await s.vor(3000)
        let regieLaeuft = await s.regieNimmtAuf()
        #expect(regieLaeuft)
        let laeuft = await s.ansicht()
        #expect(laeuft.drehen.phase == .aufnahme)
        #expect(laeuft.drehen.aufnahmeLaeuft)
        #expect(laeuft.geraete.allSatisfy { $0.stand == .nimmtAuf })
        #expect(laeuft.hinweis == nil)

        await s.vor(14_000)
        try await s.regie.nochmal()
        await s.ruhe()
        await s.vor(17_000)
        try await s.weiter()
        await s.vor(9000)
        try await s.weiter()
        await s.vor(20_000)
        try await s.weiter()

        // Nach dem letzten Weiter läuft der Nachlauf; die Kameras laufen mit.
        let imNachlauf = await s.ansicht()
        #expect(imNachlauf.drehen.phase == .nachlauf)
        #expect(imNachlauf.drehen.nachlaufRestMs == 5000)
        await s.vor(4750)
        let bNoch = await s.nimmtAuf(s.b)
        let cNoch = await s.nimmtAuf(s.c)
        #expect(bNoch)
        #expect(cNoch)

        await s.vor(250)
        let bAus = await s.nimmtAuf(s.b)
        let cAus = await s.nimmtAuf(s.c)
        let regieAus = await s.regieNimmtAuf()
        #expect(bAus == false)
        #expect(cAus == false)
        #expect(regieAus == false)
        await s.vor(3000)

        let ende = await s.ansicht()
        #expect(ende.drehen.phase == .fertig)
        #expect(ende.geraete.allSatisfy { $0.stand == .bereit })
        #expect(ende.hinweis == nil)

        // Je Gerät ein Clip, mit dem Namen, den der Kern bildet; die Regie hat alle drei.
        let kb = await s.b.steuerung.ansicht()
        let kc = await s.c.steuerung.ansicht()
        #expect(kb.beendet)
        #expect(kc.beendet)
        #expect(kb.clipZahl == 1)
        #expect(kc.clipZahl == 1)
        let nameB = s.vorbereiten.clipDateiname(geraet: .b, nummer: 1)
        let nameC = s.vorbereiten.clipDateiname(geraet: .c, nummer: 1)
        let namenB = await s.namen(s.b)
        let namenC = await s.namen(s.c)
        #expect(nameB != nil)
        #expect(namenB == [nameB ?? ""])
        #expect(namenC == [nameC ?? ""])

        let clips = await s.regie.clips()
        #expect(clips.count == 3)
        let ids = Set(clips.map { $0.geraetId })
        #expect(ids == [Kopplung.regie, Kopplung.b, Kopplung.c])
        let abgelegt = await s.clipSammler.lesen()
        #expect(abgelegt.count == 3)
        let eigener = clips.first { $0.geraetId == Kopplung.regie }
        #expect(eigener?.startDrehMs != nil)

        // Jedes Ereignis kam genau einmal an: eine Aufnahme je Gerät, nichts doppelt.
        let alle = await s.regie.alleEreignisse()
        for id in [Kopplung.regie, Kopplung.b, Kopplung.c] {
            #expect(Zaehler.von(alle, id, .aufnahmeStart) == 1)
            #expect(Zaehler.von(alle, id, .aufnahmeEnde) == 1)
        }
        let gesammelt = await s.regieSammler.lesen()
        #expect(Zaehler.ohneDoppelte(gesammelt))
        #expect(Set(gesammelt.map { $0.id }) == Set(alle.map { $0.id }))
        let ereignisseB = await s.b.sammler.lesen()
        #expect(Zaehler.von(ereignisseB, Kopplung.b, .aufnahmeStart) == 1)
        #expect(Zaehler.von(ereignisseB, Kopplung.b, .aufnahmeEnde) == 1)
    }

    // MARK: Abriss und Wiederfinden

    @Test("Abriss: Die Kameras nehmen weiter auf, die Regie zeigt „nicht erreichbar“; danach kommt alles Verpasste, nichts doppelt")
    func abrissUndWiederfinden() async throws {
        let s = try await KopplungsSpiel.gekoppelt()
        try await s.teilStarten()
        await s.vor(13_000)

        s.netz.abreissen()
        await s.ruhe()
        await s.vor(6000)

        // Während des Abrisses: Die Aufnahmen laufen weiter; die Regie sagt es, die Kameras sagen es auch.
        let bLaeuft = await s.nimmtAuf(s.b)
        let cLaeuft = await s.nimmtAuf(s.c)
        #expect(bLaeuft)
        #expect(cLaeuft)
        let abgerissen = await s.ansicht()
        #expect(abgerissen.alleErreichbar == false)
        let zeileC = await s.zeile(Kopplung.c)
        #expect(zeileC?.stand == .nichtErreichbarNimmtAuf)
        #expect(zeileC?.zeile == "C nicht erreichbar · nimmt weiter auf")
        let zeileB = await s.zeile(Kopplung.b)
        #expect(zeileB?.zeile == "B nicht erreichbar · nimmt weiter auf")
        #expect(abgerissen.hinweis == zeileB?.zeile)
        let kb = await s.b.steuerung.ansicht()
        #expect(kb.verbunden == false)
        #expect(kb.nimmtAuf)
        #expect(kb.hinweis == KopplungsSaetze.keineVerbindungAufnahme)

        // Währenddessen: C wird am Gerät gestoppt, die Regie macht Pause. Keines von beiden kommt an.
        await s.c.steuerung.knopfStopp()
        await s.ruhe()
        let cAus = await s.nimmtAuf(s.c)
        #expect(cAus == false)
        let ausgangC = await s.c.steuerung.ablaufStand().ausgang
        #expect(ausgangC.isEmpty == false)
        try await s.pause()
        await s.vor(1000)
        let bNochAn = await s.nimmtAuf(s.b)
        let regieAus = await s.regieNimmtAuf()
        #expect(bNochAn)
        #expect(regieAus == false)
        let weg = await s.regie.alleEreignisse()
        #expect(Zaehler.ueber(weg, Kopplung.b, .geraetWeg) == 1)
        #expect(Zaehler.ueber(weg, Kopplung.c, .geraetWeg) == 1)

        // Das Netz ist wieder da: Die Kameras finden die Regie, die Pause und die Ereignisse kommen an.
        s.netz.wiederherstellen()
        await s.ruhe()
        await s.vor(6000)

        let da = await s.ansicht()
        #expect(da.alleErreichbar)
        #expect(da.hinweis == nil)
        #expect(da.drehen.phase == .pause)
        let bAus = await s.nimmtAuf(s.b)
        #expect(bAus == false)
        let kb2 = await s.b.steuerung.ansicht()
        #expect(kb2.verbunden)
        #expect(kb2.hinweis == nil)
        let ausgangB = await s.b.steuerung.ablaufStand().ausgang
        let ausgangC2 = await s.c.steuerung.ablaufStand().ausgang
        #expect(ausgangB.isEmpty)
        #expect(ausgangC2.isEmpty)

        let alle = await s.regie.alleEreignisse()
        for id in [Kopplung.regie, Kopplung.b, Kopplung.c] {
            #expect(Zaehler.von(alle, id, .aufnahmeStart) == 1)
            #expect(Zaehler.von(alle, id, .aufnahmeEnde) == 1)
        }
        // Weg einmal, wieder da einmal (dazu das erste Mal beim Koppeln).
        for id in [Kopplung.b, Kopplung.c] {
            #expect(Zaehler.ueber(alle, id, .geraetWeg) == 1)
            #expect(Zaehler.ueber(alle, id, .geraetDa) == 2)
        }
        let gesammelt = await s.regieSammler.lesen()
        #expect(Zaehler.ohneDoppelte(gesammelt))
        let clips = await s.regie.clips()
        #expect(clips.count == 3)
        #expect(Set(clips.map { $0.geraetId }) == [Kopplung.regie, Kopplung.b, Kopplung.c])
        let abgelegt = await s.clipSammler.lesen()
        #expect(abgelegt.count == 3)
    }

    // MARK: Neustart der Regie

    @Test("Neustart der Regie in der 4. Minute: Der Dreh steht in der Pause, die Kameras melden sich neu, danach gehen Befehle an alle")
    func neustartInDerVierten() async throws {
        let s = try await KopplungsSpiel.gekoppelt()
        try await s.teilStarten()
        await s.vor(3000)
        await s.vor(57_000, schritt: 500)
        try await s.weiter()
        await s.vor(180_000, schritt: 500)

        let teilVorher = await s.ansicht().drehen.teilNummer
        let nullVorher = await s.regie.regieStand().regieNullMs
        #expect(nullVorher != nil)
        let alt = await s.regie.alleEreignisse()
        let bClipsVorher = await s.b.steuerung.ansicht().clipZahl
        #expect(bClipsVorher == 0)

        await s.abstuerzen()
        await s.vor(1000)
        let neue = try await s.neustarten(ereignisse: alt, regieNullMs: nullVorher)
        // Beim Herstellen endet die offene Aufnahme der Regie: Das steht in der Datei, nicht in der Senke.
        #expect(neue.contains { $0.art == .aufnahmeEnde })
        #expect(neue.contains { $0.art == .pause })
        s.netz.wiederherstellen()
        await s.ruhe()
        await s.vor(6000)

        let nachher = await s.ansicht()
        #expect(nachher.drehen.phase == .pause)
        #expect(nachher.drehen.teilNummer == teilVorher)
        let nullNachher = await s.regie.regieStand().regieNullMs
        #expect(nullNachher == nullVorher)
        #expect(nachher.alleErreichbar)

        // Die Kameras bekamen `pause`: Sie haben aufgehört, je ein Clip ist bei der Regie.
        let bAus = await s.nimmtAuf(s.b)
        let cAus = await s.nimmtAuf(s.c)
        #expect(bAus == false)
        #expect(cAus == false)
        let clips = await s.regie.clips()
        #expect(Set(clips.map { $0.geraetId }) == [Kopplung.b, Kopplung.c])
        #expect(clips.count == 2)
        let datei = await s.regieSammler.lesen() + neue
        #expect(Zaehler.ohneDoppelte(datei))
        for id in [Kopplung.regie, Kopplung.b, Kopplung.c] {
            #expect(Zaehler.von(datei, id, .aufnahmeStart) == 1)
            #expect(Zaehler.von(datei, id, .aufnahmeEnde) == 1)
        }

        // Weiter: Alle Kameras bekommen wieder Befehle, jede nimmt einen zweiten Clip auf.
        try await s.teilStarten()
        let bNeu = await s.nimmtAuf(s.b)
        let cNeu = await s.nimmtAuf(s.c)
        #expect(bNeu)
        #expect(cNeu)
        await s.vor(3000)
        let regieNeu = await s.regieNimmtAuf()
        #expect(regieNeu)
        await s.vor(8000)
        try await s.fertig()
        await s.vor(3000)

        let ende = await s.ansicht()
        #expect(ende.drehen.phase == .fertig)
        let bAm = await s.nimmtAuf(s.b)
        let cAm = await s.nimmtAuf(s.c)
        #expect(bAm == false)
        #expect(cAm == false)
        let erwartetB = [1, 2].compactMap { s.vorbereiten.clipDateiname(geraet: .b, nummer: $0) }
        let erwartetC = [1, 2].compactMap { s.vorbereiten.clipDateiname(geraet: .c, nummer: $0) }
        #expect(erwartetB.count == 2)
        let namenB = await s.namen(s.b)
        let namenC = await s.namen(s.c)
        #expect(namenB == erwartetB)
        #expect(namenC == erwartetC)
        let kb = await s.b.steuerung.ansicht()
        #expect(kb.beendet)
        let clipsAm = await s.regie.clips()
        let beiB = clipsAm.filter { $0.geraetId == Kopplung.b }
        let beiC = clipsAm.filter { $0.geraetId == Kopplung.c }
        #expect(beiB.count == 2)
        #expect(beiC.count == 2)
    }

    @Test("Abriss während des Neustarts: Die Kameras nehmen weiter auf, die Regie zeigt sie als nicht erreichbar; danach geht die Pause an")
    func abrissWaehrendDesNeustarts() async throws {
        let s = try await KopplungsSpiel.gekoppelt()
        try await s.teilStarten()
        await s.vor(3000)
        await s.vor(30_000, schritt: 500)

        let nullVorher = await s.regie.regieStand().regieNullMs
        let alt = await s.regie.alleEreignisse()
        await s.abstuerzen()
        await s.vor(1000)
        let neue = try await s.neustarten(ereignisse: alt, regieNullMs: nullVorher)
        // Das Netz fällt aus, bevor eine Kamera die neue Regie erreicht hat.
        s.netz.abreissen()
        await s.ruhe()
        await s.vor(7000)

        let bLaeuft = await s.nimmtAuf(s.b)
        let cLaeuft = await s.nimmtAuf(s.c)
        #expect(bLaeuft)
        #expect(cLaeuft)
        let ohneNetz = await s.ansicht()
        #expect(ohneNetz.alleErreichbar == false)
        #expect(ohneNetz.drehen.phase == .pause)
        let zeileB = await s.zeile(Kopplung.b)
        let zeileC = await s.zeile(Kopplung.c)
        // Nach dem Neustart weiß die Regie noch nicht, ob sie aufnehmen: Sie sagt nur „nicht erreichbar“.
        #expect(zeileB?.stand == .nichtErreichbar)
        #expect(zeileC?.stand == .nichtErreichbar)
        #expect(zeileB?.zeile == "B nicht erreichbar")
        #expect(zeileC?.zeile == "C nicht erreichbar")
        #expect(ohneNetz.hinweis == "B nicht erreichbar")
        let kb = await s.b.steuerung.ansicht()
        #expect(kb.verbunden == false)
        #expect(kb.hinweis == KopplungsSaetze.keineVerbindungAufnahme)

        s.netz.wiederherstellen()
        await s.ruhe()
        await s.vor(8000)

        let danach = await s.ansicht()
        #expect(danach.alleErreichbar)
        #expect(danach.hinweis == nil)
        #expect(danach.drehen.phase == .pause)
        let bAus = await s.nimmtAuf(s.b)
        let cAus = await s.nimmtAuf(s.c)
        #expect(bAus == false)
        #expect(cAus == false)
        let datei = await s.regieSammler.lesen() + neue
        #expect(Zaehler.ohneDoppelte(datei))
        for id in [Kopplung.regie, Kopplung.b, Kopplung.c] {
            #expect(Zaehler.von(datei, id, .aufnahmeStart) == 1)
            #expect(Zaehler.von(datei, id, .aufnahmeEnde) == 1)
        }
        for id in [Kopplung.b, Kopplung.c] {
            #expect(Zaehler.ueber(datei, id, .geraetWeg) == 1)
        }
        let clips = await s.regie.clips()
        #expect(clips.count == 2)
        let ausgangB = await s.b.steuerung.ablaufStand().ausgang
        #expect(ausgangB.isEmpty)
    }

    // MARK: Nachlauf auf allen Kameras gleich

    @Test("Nachlauf: Alle Kameras enden mit der Regie im selben Schritt; „Fertig“ im Nachlauf beendet alle sofort")
    func nachlaufGleich() async throws {
        let s = try await KopplungsSpiel.gekoppelt()
        try await s.teilStarten()
        await s.vor(3000)
        await s.vor(10_000)
        try await s.weiter()
        await s.vor(5000)
        try await s.weiter()
        await s.vor(5000)
        try await s.weiter()
        await s.vor(5000)
        await s.vor(1500)

        // Der Nachlauf ist zu Ende, alle Aufnahmen sind zu Ende.
        let ende = await s.ansicht()
        #expect(ende.drehen.phase == .fertig)
        let dauerB = await s.dauer(s.b)
        let dauerC = await s.dauer(s.c)
        let dauerRegie = await s.regieDauer()
        #expect(dauerB != nil)
        #expect(dauerB == dauerC)
        // B und C starten mit dem Befehl, die Regie nach dem Countdown; alle enden im selben Schritt.
        let erwartet = (dauerRegie ?? 0) + s.einstellungen.countdownMs
        #expect(dauerB == erwartet)

        // „Fertig“ im Nachlauf: Das Ende kommt sofort, nicht erst nach 5 s.
        let t = try await KopplungsSpiel.gekoppelt()
        try await t.teilStarten()
        await t.vor(3000)
        await t.vor(10_000)
        try await t.weiter()
        await t.vor(5000)
        try await t.weiter()
        await t.vor(5000)
        try await t.weiter()
        await t.vor(2000)
        let imNachlauf = await t.ansicht()
        #expect(imNachlauf.drehen.phase == .nachlauf)
        let bNoch = await t.nimmtAuf(t.b)
        #expect(bNoch)
        try await t.fertig()
        let bAus = await t.nimmtAuf(t.b)
        let cAus = await t.nimmtAuf(t.c)
        let regieAus = await t.regieNimmtAuf()
        #expect(bAus == false)
        #expect(cAus == false)
        #expect(regieAus == false)
        await t.vor(1500)
        let tB = await t.dauer(t.b)
        let tC = await t.dauer(t.c)
        let tRegie = await t.regieDauer()
        #expect(tB == tC)
        let tErwartet = (tRegie ?? 0) + t.einstellungen.countdownMs
        #expect(tB == tErwartet)
        let ist = await t.ansicht()
        #expect(ist.drehen.phase == .fertig)
    }

    // MARK: In einem durch

    @Test("In einem durch mit Regie und zwei Kameras: je Kamera ein Clip über den ganzen Dreh, „Fertig“ beendet alle")
    func inEinemDurch() async throws {
        let s = try await KopplungsSpiel.gekoppelt(art: .inEinemDurch)
        try await s.teilStarten()
        await s.vor(3000)
        await s.vor(20_000)
        try await s.regie.merken()
        await s.ruhe()
        await s.vor(40_000, schritt: 500)
        try await s.regie.merken()
        await s.ruhe()
        await s.vor(30_000, schritt: 500)

        let mittendrin = await s.ansicht()
        #expect(mittendrin.drehen.phase == .aufnahme)
        #expect(mittendrin.geraete.allSatisfy { $0.stand == .nimmtAuf })

        try await s.fertig()
        let bAus = await s.nimmtAuf(s.b)
        let cAus = await s.nimmtAuf(s.c)
        let regieAus = await s.regieNimmtAuf()
        #expect(bAus == false)
        #expect(cAus == false)
        #expect(regieAus == false)
        await s.vor(3000)

        let ende = await s.ansicht()
        #expect(ende.drehen.phase == .alleBestaetigen)
        let stand = await s.regie.steuerung().ablaufStand()
        #expect(stand.zustand == .fertig)
        #expect(ende.geraete.allSatisfy { $0.stand == .bereit })

        // Je Kamera ein Clip über den ganzen Dreh.
        let kb = await s.b.steuerung.ansicht()
        let kc = await s.c.steuerung.ansicht()
        #expect(kb.clipZahl == 1)
        #expect(kc.clipZahl == 1)
        #expect(kb.beendet)
        #expect(kc.beendet)
        let dauerB = await s.dauer(s.b)
        let dauerC = await s.dauer(s.c)
        let dauerRegie = await s.regieDauer()
        #expect(dauerB != nil)
        #expect(dauerB == dauerC)
        let erwartet = (dauerRegie ?? 0) + s.einstellungen.countdownMs
        #expect(dauerB == erwartet)

        let clips = await s.regie.clips()
        #expect(clips.count == 3)
        #expect(Set(clips.map { $0.geraetId }) == [Kopplung.regie, Kopplung.b, Kopplung.c])
        let alle = await s.regie.alleEreignisse()
        for id in [Kopplung.regie, Kopplung.b, Kopplung.c] {
            #expect(Zaehler.von(alle, id, .aufnahmeStart) == 1)
            #expect(Zaehler.von(alle, id, .aufnahmeEnde) == 1)
        }
        let gesammelt = await s.regieSammler.lesen()
        #expect(Zaehler.ohneDoppelte(gesammelt))
    }

    // MARK: Werte der Kamera

    @Test("Werte der Kamera: Minuten aus dem freien Speicher, Fehler aus dem Abbruch")
    func werteDerKamera() {
        let z = KameraZustand(akkuProzent: 64, laedt: true, speicherFreiBytes: 15_000_000_000, hitze: .normal,
                              verloreneBilder: 0, nimmtAuf: true)
        let g = KameraWerte.geraetZustand(z)
        #expect(g.akkuProzent == 64)
        #expect(g.laedt)
        #expect(g.nimmtAuf)
        #expect(g.speicherFreiBytes == 15_000_000_000)
        let minuten = 15_000_000_000 / KameraWerte.bytesJeMinute
        #expect(g.reichtMinuten == minuten)
        #expect(KameraWerte.fehler(fuer: .speicherVoll) == .speicherVoll)
        #expect(KameraWerte.fehler(fuer: .hitze) == .hitze)
        #expect(KameraWerte.fehler(fuer: .anruf) == .kameraWeg)
        #expect(KameraWerte.fehler(fuer: .hintergrund) == .kameraWeg)
    }
}
