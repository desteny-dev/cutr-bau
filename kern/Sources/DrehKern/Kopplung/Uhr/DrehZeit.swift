import Foundation

/// Das Stück der Regie zu einem Take: Take mit Zugabe, nie über den Clip der Regie hinaus.
public struct RegieStueck: Hashable, Sendable {
    /// Der Clip der Regie, in dem der Take liegt.
    public var clip: Clip
    /// Dreh-Zeit des ersten Bildes des Clips.
    public var startDrehMs: Int
    /// Das Stück in Dreh-Zeit. `dauerMs <= 0`: es bleibt nichts übrig (Datei zu kurz).
    public var vonDrehMs: Int
    public var bisDrehMs: Int

    public var dauerMs: Int { bisDrehMs - vonDrehMs }
    /// Das Stück als Stelle im Clip (ms ab erstem Bild).
    public var vonImClipMs: Int { vonDrehMs - startDrehMs }
    public var bisImClipMs: Int { bisDrehMs - startDrehMs }
}

/// Dreh-Zeit und „Stelle im Clip“ eines Drehs (FK3A, Prüfung FP3 H1). Eine Stelle für Übergabe und Rohschnitt.
///
/// **Dreh-Zeit 0** ist die Regie-Uhr am Ende des Countdowns (`RegieAblauf.regieNullMs`, `BESCHLOSSEN.md`). Alle Zeiten
/// in Ereignissen (`zeit_ms`), Takes (`vonMs`, `bisMs`, `clipStartMs`) und Clips (`startDrehMs`) sind Dreh-Zeit.
/// Von ihnen wird nirgends etwas abgezogen. Wo ein Bereich der Dreh-Zeit in einem Clip liegt, sagt allein
/// `Clip.startDrehMs` (Dreh-Zeit des ersten Bildes) und die Uhr des Geräts (`DrehUhren`); für Regie und Kameras
/// rechnet dieselbe Funktion (`stelle`).
///
/// Clips der Regie ohne `startDrehMs` (alte Drehs, vor FK3A) bekommen es hier aus den Ereignissen: Beginn der
/// Aufnahme, zu der sie gehören (`TakeAbleitung`). Kamera-Clips ohne `startDrehMs` zählen nicht.
///
/// **Welche Datei zu welcher Aufnahme gehört** (Auftrag AF), steht am Clip: `Clip.aufnahmeId` ist die Kennung des Ereignisses
/// `aufnahme_start`. Nur Clips ohne diese Angabe (ältere Builds) werden wie bisher über die Nummer im Dateinamen zugeordnet.
public struct DrehZeit: Sendable {
    /// Kennung, die zu keinem Gerät gehört (wenn es keine Regie gibt).
    public static let niemand = Kennung(UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)))

    public let drehId: Kennung
    /// Uhrzeit des Drehs (`Dreh.start`); `nil` = unbekannt.
    public let start: Zeitpunkt?
    /// Das Gerät der Regie (`TakeAbleitung.regieGeraet`).
    public let regieId: Kennung
    /// Uhren des Drehs; ohne Messungen rechnen alle Geräte mit dem, was am Clip steht.
    public let uhren: DrehUhren
    /// Alle Video-Clips des Drehs, nach Dateinamen; Clips der Regie mit `startDrehMs`.
    public let clips: [Clip]
    /// Die Video-Clips der Regie.
    public let regieClips: [Clip]
    /// Der Clip der Regie je Nummer der Aufnahme (die Zuordnung von oben).
    private let regieJeNummer: [Int: Clip]

    /// - Parameters:
    ///   - ereignisse: Ereignisse des Drehs (wie in der Datei).
    ///   - clips: Clips aller Drehs; die dieses Drehs mit Ziel Video bleiben.
    ///   - uhren: Uhren des Drehs (`regieNullMs`, Verläufe der Kameras); `nil` = keine Messungen.
    ///   - regieId: Nur wenn die Regie nicht aus den Ereignissen folgt (kein Clip trägt ihre Kennung).
    public init(drehId: Kennung, ereignisse: [Ereignis], clips: [Clip], uhren: DrehUhren? = nil, regieId: Kennung? = nil,
                start: Zeitpunkt? = nil) {
        let regie = regieId ?? TakeAbleitung.regieGeraet(ereignisse) ?? uhren?.regieId ?? DrehZeit.niemand
        var anfang: [Int: Int] = [:]
        var nummerJeStart: [Kennung: Int] = [:]
        for bereich in TakeAbleitung.clips(TakeAbleitung.gueltig(ereignisse)) {
            anfang[bereich.nummer] = bereich.startMs
            if let id = bereich.startId { nummerJeStart[id] = bereich.nummer }
        }
        var eigene: [Clip] = []
        var fest: [Int: Clip] = [:]
        var nachName: [Int: Clip] = [:]
        for var clip in clips.sorted(by: { $0.dateiname < $1.dateiname }) where clip.drehId == drehId && clip.ziel == .video {
            if clip.geraetId == regie {
                let nummer: Int?
                if let id = clip.aufnahmeId { nummer = nummerJeStart[id] } else { nummer = Clipname.nummer(dateiname: clip.dateiname) }
                if clip.startDrehMs == nil, let nummer, let start = anfang[nummer] {
                    clip.startDrehMs = start
                    clip.uhrGenauigkeitMs = 0
                }
                if let nummer {
                    if clip.aufnahmeId != nil {
                        if fest[nummer] == nil { fest[nummer] = clip }
                    } else if nachName[nummer] == nil {
                        nachName[nummer] = clip
                    }
                }
            }
            eigene.append(clip)
        }
        self.regieJeNummer = fest.merging(nachName) { mitAngabe, _ in mitAngabe }
        self.drehId = drehId
        self.start = start
        self.regieId = regie
        self.uhren = DrehUhren(regieNullMs: uhren?.regieNullMs ?? 0, regieId: regie, verlaeufe: uhren?.verlaeufe ?? [:])
        self.clips = eigene
        self.regieClips = eigene.filter { $0.geraetId == regie }
    }

    public init(dreh: DrehMitEreignissen, clips: [Clip], uhren: DrehUhren? = nil, regieId: Kennung? = nil) {
        self.init(drehId: dreh.dreh.id, ereignisse: dreh.ereignisse, clips: clips, uhren: uhren, regieId: regieId,
                  start: dreh.dreh.start)
    }

    // MARK: Uhrzeit

    /// Eine Uhrzeit (z. B. wann eine Korrektur angelegt wurde) in Dreh-Zeit: ms ab `Dreh.start`. Das ist das eine Maß,
    /// in dem Zeiten von Takes und Uhrzeiten verglichen werden (nie die Uhr eines Geräts mit der Regie-Uhr).
    /// Ohne `start` zählt die Uhrzeit als ms seit 1970.
    public func drehMs(uhrzeit: Zeitpunkt) -> Int {
        uhrzeit.millisekunden - (start?.millisekunden ?? 0)
    }

    // MARK: Clips

    /// Die Video-Clips eines Geräts in diesem Dreh.
    public func clipsDesGeraets(_ geraetId: Kennung) -> [Clip] {
        clips.filter { $0.geraetId == geraetId }
    }

    public func clip(id: Kennung) -> Clip? {
        clips.first { $0.id == id }
    }

    /// Der Clip der Regie zur Aufnahme mit dieser Nummer im Dreh (`Take.clip`): der, der es selbst sagt (`Clip.aufnahmeId`), sonst
    /// der mit der Nummer im Dateinamen (ältere Builds; Auftrag AS: auch `Clip_001.mov`, `Clipname.nummer`).
    public func regieClip(nummer: Int) -> Clip? {
        regieJeNummer[nummer]
    }

    /// Auftrag AF: Wo der Take in seiner eigenen Datei liegt (so viel davon, wie die Datei hat); nil = die Regie hat keine Datei zu
    /// dieser Aufnahme, oder der Take liegt ganz außerhalb.
    public func regieTeil(take: Take) -> ClipStueck? {
        guard let clip = regieClip(nummer: take.clip) else { return nil }
        guard let stueck = stelle(clip: clip, vonMs: take.vonMs, bisMs: take.bisMs).stueck, stueck.dauerImClipMs > 0 else { return nil }
        return stueck
    }

    // MARK: Stelle im Clip

    /// Wo ein Bereich der Dreh-Zeit in den Clips eines Geräts liegt (Regie und Kameras gleich).
    public func stelle(geraetId: Kennung, vonMs: Int, bisMs: Int) -> ClipStelle {
        uhren.stelle(vonMs: vonMs, bisMs: bisMs, clips: clipsDesGeraets(geraetId))
    }

    /// Wo ein Bereich der Dreh-Zeit in einem Clip liegt.
    public func stelle(clip: Clip, vonMs: Int, bisMs: Int) -> ClipStelle {
        uhren.stelle(vonMs: vonMs, bisMs: bisMs, clips: [clip])
    }

    /// Das Stück der Regie zu einem Take: Take mit Zugabe, nie über den Clip der Regie hinaus (dessen letztes ganzes
    /// Bild, wenn `bildrate` gegeben ist). `nil` = die Regie hat keinen Clip mit der Nummer des Takes.
    public func regieStueck(take: Take, zugabeMs: Int, bildrate: Int? = nil) -> RegieStueck? {
        guard let clip = regieClip(nummer: take.clip) else { return nil }
        let start = clip.startDrehMs ?? take.clipStartMs
        var dauer = clip.dauerMs
        if let rate = bildrate {
            dauer = Bilder.ms(bild: Bilder.ganze(ms: clip.dauerMs, bildrate: rate), bildrate: rate)
        }
        return RegieStueck(clip: clip, startDrehMs: start, vonDrehMs: max(take.vonMs - zugabeMs, start),
                           bisDrehMs: min(take.bisMs + zugabeMs, start + dauer))
    }
}
