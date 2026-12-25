import Foundation

// Auftrag E03: der Aufnahme-Dienst für die ganze App. Er steht zwischen der Dreh-Steuerung und der Kamera samt Zuhörer des
// Geräts (echt, Simulator oder Test) und hält alles fest, sobald es entsteht:
// - jedes Ereignis sofort in der Ereignis-Datei des Drehs (über den Abgleich; von dort geht es zum Server),
// - jedes gehörte Wort sofort in der Wort-Datei des Clips (`AufnahmeAblage`),
// - jede fertige Aufnahme als Eintrag `Clip`, das Transkript, sobald der Clip zu Ende ist.
// Die Filme bleiben im Ordner der Ablage auf dem Gerät; sie gehen nie über den Server.
// Die Dreh-Steuerung bleibt, wie sie ist: Sie bekommt `kamera`, `zuhoerer`, `senke` und `transkriptSenke` des Dienstes.
//
// Auftrag E07 (Dreh mit den gekoppelten Kameras): Die Kopplungs-Steuerung bekommt dieselben Teile und dazu die `clipSenke`:
// Jeder Clip (der eigene mit `start_dreh_ms`, die der Kameras, wie sie bei der Regie ankommen) steht sofort in `clips.jsonl`
// des Drehs. Von den Kameras kommt nur der Eintrag; ihre Filme bleiben auf ihren iPhones.

public actor AufnahmeDienst {
    public nonisolated let ablage: AufnahmeAblage
    public nonisolated let geraetId: Kennung
    private nonisolated let innenKamera: any Kamera
    private nonisolated let innenZuhoerer: any Zuhoerer
    private let abgleich: AbgleichDienst
    /// Auftrag AF: wie lang eine Datei ist (ms), gemessen auf dem Gerät; 0 = nicht lesbar.
    public typealias DateiLaenge = @Sendable (URL) async -> Int
    private let dateiLaenge: DateiLaenge?

    private var drehId: Kennung? { didSet { if drehId != oldValue { laufenderStart = nil } } }
    /// Die Aufnahme, die gerade läuft (Kennung des Clips, Dateiname).
    private var laufend: (id: Kennung, dateiname: String)?
    /// Auftrag AF: das Ereignis `aufnahme_start` der laufenden Aufnahme (`Clip.aufnahmeId`). Die Dreh-Steuerung schreibt es gleich nach
    /// dem Start der Kamera, die Kopplungs-Steuerung davor.
    private var laufenderStart: Kennung?
    /// Die Aufnahme, die zuletzt endete; ihr gehört das nächste Transkript.
    private var beendet: (id: Kennung, dateiname: String)?
    /// Die zuletzt eingetragene eigene Aufnahme (bleibt nach dem Transkript): Ihr Eintrag mit Dreh-Zeit behält die Kennung.
    private var letzterClip: Clip?
    private var fehlerZahl = 0
    /// Auftrag DN: hört, wenn ein Clip in der Ablage steht (`clipMelderSetzen`).
    public typealias ClipMelder = @Sendable (Clip) -> Void
    private var clipMelder: ClipMelder?
    /// Auftrag E07: Im Dreh mit Kameras heißt dieses Gerät wie in der Leitung (`leitung.eigeneId`); so stehen seine Clips und
    /// Ereignisse unter derselben Kennung, auch wenn die App für die Kopplung eine andere Kennung führt als `geraetId`.
    private var drehGeraet: Kennung?
    /// Die Kennung dieses Geräts im laufenden Dreh.
    private var eigeneKennung: Kennung { drehGeraet ?? geraetId }

    /// - Parameters:
    ///   - kamera: Die Kamera des Geräts; sie schreibt ihre Filme in `ablage.filmOrdner`.
    ///   - abgleich: Der Abgleich des Kontos; die Ereignisse gehen über ihn in die Ereignis-Datei und zum Server.
    ///   - dateiLaenge: misst eine Datei (für die Aufnahme, die beim App-Ende noch lief); nil = nicht messen.
    public init(ablage: AufnahmeAblage, kamera: any Kamera, zuhoerer: any Zuhoerer, abgleich: AbgleichDienst,
                geraetId: Kennung, dateiLaenge: DateiLaenge? = nil) {
        self.ablage = ablage
        self.dateiLaenge = dateiLaenge
        self.innenKamera = kamera
        self.innenZuhoerer = zuhoerer
        self.abgleich = abgleich
        self.geraetId = geraetId
    }

    /// Die Kamera für die Dreh-Steuerung.
    public nonisolated var kamera: any Kamera { DienstKamera(innen: innenKamera, dienst: self) }

    /// Der Zuhörer für die Dreh-Steuerung.
    public nonisolated var zuhoerer: any Zuhoerer { DienstZuhoerer(innen: innenZuhoerer, dienst: self) }

    /// Die Senke für die Ereignisse: sofort in die Ereignis-Datei ihres Drehs.
    public nonisolated var senke: DrehSteuerung.Senke {
        { [self] neu in await self.ereignisseFesthalten(neu) }
    }

    /// Die Senke für die Transkripte: Das Transkript bekommt die Kennung des Clips und kommt in die Ablage.
    public nonisolated var transkriptSenke: DrehSteuerung.TranskriptSenke {
        { [self] transkript in await self.transkriptFesthalten(transkript) }
    }

    /// Auftrag AF: Die Senke für die Dreh-Zeit des ersten Bildes: Der Eintrag des Clips wird mit ihr neu geschrieben.
    public nonisolated var clipZeitSenke: DrehSteuerung.ClipZeitSenke {
        { [self] aufnahme, start in await self.clipZeitFesthalten(aufnahme, startDrehMs: start) }
    }

    /// Die Senke für die Clips der Kopplungs-Steuerung (Auftrag E07): sofort in `clips.jsonl` des Drehs.
    public nonisolated var clipSenke: KopplungsSteuerung.ClipSenke {
        { [self] clip in await self.clipFesthalten(clip) }
    }

    /// Wie oft etwas nicht geschrieben werden konnte (Ereignis, Wort, Clip, Transkript); zum Melden.
    public var schreibFehler: Int { fehlerZahl }

    /// Ab jetzt gehören Aufnahmen und Wörter zu diesem Dreh.
    public func drehWaehlen(_ dreh: Kennung) {
        drehId = dreh
    }

    /// Auftrag DN: Gemeldet wird jeder Eintrag eines Clips, sobald er geschrieben ist: nach dem Stopp, wenn die Kamera ihre Datei fertig
    /// hat, und wenn seine Dreh-Zeit dazukommt. Wer Bilder der Aufnahme zeigt, liest dann, statt immer wieder nachzusehen.
    public func clipMelderSetzen(_ melder: ClipMelder?) {
        clipMelder = melder
    }

    // MARK: Dreh-Steuerung

    /// Eine Dreh-Steuerung für einen neuen Dreh, die alles über diesen Dienst festhält.
    public func neuerDreh(_ dreh: Dreh, plan: Plan, textModus: DrehTextModus = .ablesen,
                          bisherigeTakes: [Kennung: Int] = [:],
                          einstellungen: SteuerungsEinstellungen = SteuerungsEinstellungen(),
                          uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr) -> DrehSteuerung {
        drehId = dreh.id
        drehGeraet = nil
        return DrehSteuerung.neu(dreh: dreh, plan: plan, geraetId: geraetId, kamera: kamera, zuhoerer: zuhoerer,
                                 textModus: textModus, bisherigeTakes: bisherigeTakes, einstellungen: einstellungen,
                                 uhrMs: uhrMs, senke: senke, transkriptSenke: transkriptSenke, clipZeitSenke: clipZeitSenke)
    }

    /// Nach App-Ende oder Absturz: die Dreh-Steuerung aus dem, was gespeichert ist (Ereignisse aus der Ereignis-Datei,
    /// Transkripte aus der Ablage; `DrehSteuerung.wiederaufnehmen`). Die Ereignisse, die dabei neu entstehen (Ende einer
    /// offenen Aufnahme), kommen sofort in die Ereignis-Datei.
    public func wiederaufnehmen(_ dreh: Dreh, plan: Plan, textModus: DrehTextModus = .ablesen,
                                bisherigeTakes: [Kennung: Int] = [:],
                                einstellungen: SteuerungsEinstellungen = SteuerungsEinstellungen(),
                                uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr) async throws -> DrehSteuerung {
        drehId = dreh.id
        drehGeraet = nil
        let ereignisse = try await abgleich.ereignisse(dreh: dreh.id)
        let stand = try ablage.laden(dreh: dreh.id, sprache: einstellungen.sprache)
        var filmEndeMs = 0
        if let dateiLaenge, let offen = ablage.offeneDatei(DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse)) {
            let ms = await dateiLaenge(offen.datei)
            if ms > 0 { filmEndeMs = offen.startDrehMs + ms }
        }
        let ergebnis = DrehSteuerung.wiederaufnehmen(
            dreh: dreh, plan: plan, geraetId: geraetId, ereignisse: ereignisse, kamera: kamera, zuhoerer: zuhoerer,
            textModus: textModus, bisherigeTakes: bisherigeTakes, einstellungen: einstellungen, uhrMs: uhrMs,
            senke: senke, transkripte: stand.transkripte, transkriptSenke: transkriptSenke, clipZeitSenke: clipZeitSenke,
            filmEndeMs: filmEndeMs)
        await ereignisseFesthalten(ergebnis.neueEreignisse)
        unfertigeNachtragen(dreh, ereignisse: ereignisse + ergebnis.neueEreignisse)
        return ergebnis.steuerung
    }

    // MARK: Dreh mit Kameras (Auftrag E07)

    /// Eine Kopplungs-Steuerung für einen neuen Dreh mit den gekoppelten Kameras, die alles über diesen Dienst festhält.
    /// - Parameters:
    ///   - leitung: der Zweig der Leitung für den Dreh (`GeraeteRegie.drehBeginnen`).
    ///   - vorbereiten: was die Kameras für ihre Clip-Namen brauchen (`DrehSeite.vorbereiten`).
    ///   - gedaechtnis: die gemerkten Geräte (Buchstabe, Platz).
    public func neuerDreh(_ dreh: Dreh, plan: Plan, mitKameras leitung: any Leitung, vorbereiten: DrehVorbereiten,
                          name: String, gedaechtnis: [Geraet], textModus: DrehTextModus = .ablesen,
                          bisherigeTakes: [Kennung: Int] = [:],
                          einstellungen: SteuerungsEinstellungen = SteuerungsEinstellungen(),
                          uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                          kennungen: KennungQuelle = .zufall,
                          bildSenke: KopplungsSteuerung.BildSenke? = nil) -> KopplungsSteuerung {
        drehId = dreh.id
        drehGeraet = leitung.eigeneId
        return KopplungsSteuerung.neu(dreh: dreh, plan: plan, vorbereiten: vorbereiten, name: name, leitung: leitung,
                                      kamera: kamera, zuhoerer: zuhoerer, textModus: textModus, bisherigeTakes: bisherigeTakes,
                                      einstellungen: einstellungen, uhrMs: uhrMs, kennungen: kennungen,
                                      gedaechtnis: gedaechtnis, senke: senke, clipSenke: clipSenke, bildSenke: bildSenke,
                                      transkriptSenke: transkriptSenke)
    }

    /// Nach App-Ende oder Absturz der Regie mitten im Dreh mit Kameras: Ereignisse aus der Ereignis-Datei, Clips und Transkripte
    /// aus der Ablage (die eigenen und die der Kameras getrennt). Die Ereignisse, die dabei neu entstehen, kommen sofort in die
    /// Ereignis-Datei. Die Kameras melden sich neu und schicken, was die Regie noch nicht hatte.
    public func wiederaufnehmen(_ dreh: Dreh, plan: Plan, mitKameras leitung: any Leitung, vorbereiten: DrehVorbereiten,
                                name: String, gedaechtnis: [Geraet], textModus: DrehTextModus = .ablesen,
                                bisherigeTakes: [Kennung: Int] = [:],
                                einstellungen: SteuerungsEinstellungen = SteuerungsEinstellungen(),
                                uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                                kennungen: KennungQuelle = .zufall,
                                bildSenke: KopplungsSteuerung.BildSenke? = nil) async throws -> KopplungsSteuerung {
        drehId = dreh.id
        drehGeraet = leitung.eigeneId
        let ereignisse = try await abgleich.ereignisse(dreh: dreh.id)
        let stand = try ablage.laden(dreh: dreh.id, sprache: einstellungen.sprache)
        let eigene = stand.clips.filter { $0.geraetId == leitung.eigeneId }
        let fremde = stand.clips.filter { $0.geraetId != leitung.eigeneId }
        // Die Transkripte gehören der Reihe nach zu den eigenen Clips: die (leeren) der Kamera-Clips fallen weg.
        let fremdeIds = Set(fremde.map(\.id))
        let transkripte = stand.transkripte.filter { !fremdeIds.contains($0.clipId) }
        let ergebnis = await KopplungsSteuerung.wiederaufnehmen(
            dreh: dreh, plan: plan, vorbereiten: vorbereiten, name: name, leitung: leitung, ereignisse: ereignisse,
            kamera: kamera, zuhoerer: zuhoerer, textModus: textModus, bisherigeTakes: bisherigeTakes,
            einstellungen: einstellungen, uhrMs: uhrMs, kennungen: kennungen, gedaechtnis: gedaechtnis,
            eigeneClips: eigene, empfangeneClips: fremde, senke: senke, clipSenke: clipSenke, bildSenke: bildSenke,
            transkripte: transkripte, transkriptSenke: transkriptSenke)
        await ereignisseFesthalten(ergebnis.neueEreignisse)
        unfertigeNachtragen(dreh, ereignisse: ereignisse + ergebnis.neueEreignisse)
        return ergebnis.steuerung
    }

    // MARK: Innen

    /// Der einzige Weg eines Clips in die Ablage: schreiben, dann melden.
    private func eintragen(_ clip: Clip) {
        do {
            try ablage.clipEintragen(clip)
            clipMelder?(clip)
        } catch {
            fehlerZahl += 1
        }
    }

    /// Ein Clip aus der Kopplungs-Steuerung. Der eigene ist beim Stopp schon eingetragen (ohne Dreh-Zeit): Der neue Eintrag
    /// behält dessen Kennung (das Transkript zeigt auf sie) und ersetzt ihn beim Lesen (gleicher Dateiname, der letzte gilt).
    private func clipFesthalten(_ clip: Clip) {
        var eintrag = clip
        if clip.geraetId == eigeneKennung, let letzter = letzterClip, letzter.dateiname == clip.dateiname {
            eintrag.id = letzter.id
            if eintrag.aufnahmeId == nil { eintrag.aufnahmeId = letzter.aufnahmeId }
        }
        eintragen(eintrag)
    }

    private func clipZeitFesthalten(_ aufnahme: KameraClip, startDrehMs: Int) {
        guard var eintrag = letzterClip, eintrag.dateiname == aufnahme.datei.lastPathComponent else { return }
        eintrag.startDrehMs = startDrehMs
        eintrag.uhrGenauigkeitMs = 0
        letzterClip = eintrag
        eintragen(eintrag)
    }

    /// Auftrag AF: Nach App-Ende mitten in der Aufnahme liegt die Datei da, aber ohne Eintrag: Er wird hier nachgetragen.
    private func unfertigeNachtragen(_ dreh: Dreh, ereignisse: [Ereignis]) {
        for clip in ablage.unfertige(DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse)) {
            eintragen(clip)
        }
    }

    /// Kamera läuft und `aufnahme_start` ist geschrieben: Ab jetzt steht fest, zu welcher Aufnahme die Datei gehört.
    private func beginnFesthalten() {
        guard let drehId, let l = laufend, let start = laufenderStart else { return }
        let eintrag = Clip(id: l.id, drehId: drehId, geraetId: eigeneKennung, dateiname: l.dateiname, start: Zeitpunkt(Date()), dauerMs: 0,
                           aufnahmeId: start)
        do { try ablage.beginnEintragen(eintrag) } catch {
            fehlerZahl += 1
        }
    }

    fileprivate func kameraStarten(dateiname gewuenscht: String) async throws {
        // Auftrag AS: Eine Aufnahme startet immer und überschreibt nie etwas: Liegt unter dem Namen schon eine Datei (alter
        // Build, anderer Dreh), nimmt sie den nächsten freien Namen. Welcher es wurde, sagt `stoppen` (Name der Datei).
        let ordner = ablage.filmOrdner
        let dateiname = Clipname.naechsterFreier(gewuenscht) { name in
            FileManager.default.fileExists(atPath: ordner.appendingPathComponent(name).path)
        }
        try await innenKamera.starten(dateiname: dateiname)
        laufend = (Kennung(), dateiname)
        beginnFesthalten()
        // Eine leere Wort-Datei: So hat nach einem Absturz auch eine Aufnahme ohne Wörter ihren Platz in der Reihenfolge.
        guard let drehId else { return }
        do { try ablage.aufnahmeBegonnen(dreh: drehId, clip: dateiname) } catch {
            fehlerZahl += 1
        }
    }

    fileprivate func kameraStoppen() async throws -> KameraClip {
        let lief = laufend
        let start = laufenderStart
        laufend = nil
        laufenderStart = nil
        beendet = lief
        let aufnahme = try await innenKamera.stoppen()
        let name = aufnahme.datei.lastPathComponent
        let id = lief?.id ?? Kennung()
        beendet = (id, name)
        if let drehId {
            let eintrag = Clip(id: id, drehId: drehId, geraetId: eigeneKennung, aufnahme: aufnahme, aufnahmeId: start)
            letzterClip = eintrag
            eintragen(eintrag)
        }
        return aufnahme
    }

    fileprivate func zuhoerenStarten(sprache: String) async throws -> AsyncStream<Wort> {
        let strom = try await innenZuhoerer.starten(sprache: sprache)
        guard let drehId, let name = laufend?.dateiname else { return strom }
        let ablage = self.ablage
        let paar = AsyncStream.makeStream(of: Wort.self)
        let weiter = paar.continuation
        Task { [weak self] in
            for await wort in strom {
                do {
                    try ablage.woerterAnhaengen([wort], dreh: drehId, clip: name)
                } catch {
                    await self?.fehlerZaehlen()
                }
                weiter.yield(wort)
            }
            weiter.finish()
        }
        return paar.stream
    }

    private func fehlerZaehlen() {
        fehlerZahl += 1
    }

    private func ereignisseFesthalten(_ neu: [Ereignis]) async {
        for e in neu where e.drehId == drehId && e.geraetId == eigeneKennung {
            if e.art == .aufnahmeStart {
                laufenderStart = e.id
                beginnFesthalten()
            } else if e.art == .aufnahmeEnde, laufend == nil {
                laufenderStart = nil
            }
        }
        var reihenfolge: [Kennung] = []
        var jeDreh: [Kennung: [Ereignis]] = [:]
        for e in neu {
            if jeDreh[e.drehId] == nil { reihenfolge.append(e.drehId) }
            jeDreh[e.drehId, default: []].append(e)
        }
        for dreh in reihenfolge {
            do {
                try await abgleich.ereignisseAnhaengen(jeDreh[dreh] ?? [], dreh: dreh)
            } catch {
                fehlerZahl += 1
            }
        }
    }

    private func transkriptFesthalten(_ transkript: Transkript) {
        guard let drehId, let clip = beendet else { return }
        beendet = nil
        var mitClip = transkript
        mitClip.clipId = clip.id
        do {
            try ablage.transkriptSchreiben(mitClip, dreh: drehId, clip: clip.dateiname)
        } catch {
            fehlerZahl += 1
        }
    }
}

/// Die Kamera des Geräts, wie die Dreh-Steuerung sie sieht: Start und Stopp gehen über den Dienst.
private struct DienstKamera: Kamera {
    let innen: any Kamera
    let dienst: AufnahmeDienst

    func format() async -> KameraFormat { await innen.format() }
    func starten(dateiname: String) async throws { try await dienst.kameraStarten(dateiname: dateiname) }
    func stoppen() async throws -> KameraClip { try await dienst.kameraStoppen() }
    func zustand() async -> KameraZustand { await innen.zustand() }
    func abbrueche() async -> AsyncStream<KameraAbbruch> { await innen.abbrueche() }
}

/// Der Zuhörer des Geräts, wie die Dreh-Steuerung ihn sieht: Jedes Wort wird geschrieben, bevor es weitergeht.
private struct DienstZuhoerer: Zuhoerer {
    let innen: any Zuhoerer
    let dienst: AufnahmeDienst

    func starten(sprache: String) async throws -> AsyncStream<Wort> { try await dienst.zuhoerenStarten(sprache: sprache) }
    func stoppen() async { await innen.stoppen() }
    func endgueltigeWoerter() async -> [Wort]? { await innen.endgueltigeWoerter() }
    func vorbereiten(sprache: String) async { await innen.vorbereiten(sprache: sprache) }
}
