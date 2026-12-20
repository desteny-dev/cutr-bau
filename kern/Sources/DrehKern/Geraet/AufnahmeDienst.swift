import Foundation

// Auftrag E03: der Aufnahme-Dienst für die ganze App. Er steht zwischen der Dreh-Steuerung und der Kamera samt Zuhörer des
// Geräts (echt, Simulator oder Test) und hält alles fest, sobald es entsteht:
// - jedes Ereignis sofort in der Ereignis-Datei des Drehs (über den Abgleich; von dort geht es zum Server),
// - jedes gehörte Wort sofort in der Wort-Datei des Clips (`AufnahmeAblage`),
// - jede fertige Aufnahme als Eintrag `Clip`, das Transkript, sobald der Clip zu Ende ist.
// Die Filme bleiben im Ordner der Ablage auf dem Gerät; sie gehen nie über den Server.
// Die Dreh-Steuerung bleibt, wie sie ist: Sie bekommt `kamera`, `zuhoerer`, `senke` und `transkriptSenke` des Dienstes.

public actor AufnahmeDienst {
    public nonisolated let ablage: AufnahmeAblage
    public nonisolated let geraetId: Kennung
    private nonisolated let innenKamera: any Kamera
    private nonisolated let innenZuhoerer: any Zuhoerer
    private let abgleich: AbgleichDienst

    private var drehId: Kennung?
    /// Die Aufnahme, die gerade läuft (Kennung des Clips, Dateiname).
    private var laufend: (id: Kennung, dateiname: String)?
    /// Die Aufnahme, die zuletzt endete; ihr gehört das nächste Transkript.
    private var beendet: (id: Kennung, dateiname: String)?
    private var fehlerZahl = 0

    /// - Parameters:
    ///   - kamera: Die Kamera des Geräts; sie schreibt ihre Filme in `ablage.filmOrdner`.
    ///   - abgleich: Der Abgleich des Kontos; die Ereignisse gehen über ihn in die Ereignis-Datei und zum Server.
    public init(ablage: AufnahmeAblage, kamera: any Kamera, zuhoerer: any Zuhoerer, abgleich: AbgleichDienst,
                geraetId: Kennung) {
        self.ablage = ablage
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

    /// Wie oft etwas nicht geschrieben werden konnte (Ereignis, Wort, Clip, Transkript); zum Melden.
    public var schreibFehler: Int { fehlerZahl }

    /// Ab jetzt gehören Aufnahmen und Wörter zu diesem Dreh.
    public func drehWaehlen(_ dreh: Kennung) {
        drehId = dreh
    }

    // MARK: Dreh-Steuerung

    /// Eine Dreh-Steuerung für einen neuen Dreh, die alles über diesen Dienst festhält.
    public func neuerDreh(_ dreh: Dreh, plan: Plan, textModus: DrehTextModus = .ablesen,
                          bisherigeTakes: [Kennung: Int] = [:],
                          einstellungen: SteuerungsEinstellungen = SteuerungsEinstellungen(),
                          uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr) -> DrehSteuerung {
        drehId = dreh.id
        return DrehSteuerung.neu(dreh: dreh, plan: plan, geraetId: geraetId, kamera: kamera, zuhoerer: zuhoerer,
                                 textModus: textModus, bisherigeTakes: bisherigeTakes, einstellungen: einstellungen,
                                 uhrMs: uhrMs, senke: senke, transkriptSenke: transkriptSenke)
    }

    /// Nach App-Ende oder Absturz: die Dreh-Steuerung aus dem, was gespeichert ist (Ereignisse aus der Ereignis-Datei,
    /// Transkripte aus der Ablage; `DrehSteuerung.wiederaufnehmen`). Die Ereignisse, die dabei neu entstehen (Ende einer
    /// offenen Aufnahme), kommen sofort in die Ereignis-Datei.
    public func wiederaufnehmen(_ dreh: Dreh, plan: Plan, textModus: DrehTextModus = .ablesen,
                                bisherigeTakes: [Kennung: Int] = [:],
                                einstellungen: SteuerungsEinstellungen = SteuerungsEinstellungen(),
                                uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr) async throws -> DrehSteuerung {
        drehId = dreh.id
        let ereignisse = try await abgleich.ereignisse(dreh: dreh.id)
        let stand = try ablage.laden(dreh: dreh.id, sprache: einstellungen.sprache)
        let ergebnis = DrehSteuerung.wiederaufnehmen(
            dreh: dreh, plan: plan, geraetId: geraetId, ereignisse: ereignisse, kamera: kamera, zuhoerer: zuhoerer,
            textModus: textModus, bisherigeTakes: bisherigeTakes, einstellungen: einstellungen, uhrMs: uhrMs,
            senke: senke, transkripte: stand.transkripte, transkriptSenke: transkriptSenke)
        await ereignisseFesthalten(ergebnis.neueEreignisse)
        return ergebnis.steuerung
    }

    // MARK: Innen

    fileprivate func kameraStarten(dateiname: String) async throws {
        try await innenKamera.starten(dateiname: dateiname)
        laufend = (Kennung(), dateiname)
        // Eine leere Wort-Datei: So hat nach einem Absturz auch eine Aufnahme ohne Wörter ihren Platz in der Reihenfolge.
        guard let drehId else { return }
        do { try ablage.aufnahmeBegonnen(dreh: drehId, clip: dateiname) } catch {
            fehlerZahl += 1
        }
    }

    fileprivate func kameraStoppen() async throws -> KameraClip {
        let lief = laufend
        laufend = nil
        beendet = lief
        let aufnahme = try await innenKamera.stoppen()
        let name = aufnahme.datei.lastPathComponent
        let id = lief?.id ?? Kennung()
        beendet = (id, name)
        if let drehId {
            do {
                try ablage.clipEintragen(Clip(id: id, drehId: drehId, geraetId: geraetId, aufnahme: aufnahme))
            } catch {
                fehlerZahl += 1
            }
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
}
