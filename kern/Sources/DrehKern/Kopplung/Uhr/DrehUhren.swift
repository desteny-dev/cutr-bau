import Foundation

/// Die Uhren aller Geräte eines Drehs und die gemeinsame Dreh-Zeit.
///
/// Dreh-Zeit = `zeit_ms` der Ereignisse: ms ab Start des Drehs auf der Uhr der Regie (`regieNullMs` = Regie-Uhr bei
/// Dreh-Zeit 0, nicht das erste Bild; die eigene Aufnahme der Regie beginnt meist später, z. B. nach dem Countdown).
/// Alle Uhren hier sind die gleichmäßig laufenden Uhren der Geräte (nie die Uhrzeit, `Clip.start` zählt nicht).
/// Die Regie rechnet ohne Umweg (Genauigkeit 0), Kamera-Geräte über ihren `UhrVerlauf`.
/// Geräte ohne Verlauf (z. B. die Sony) haben keine Uhr: Für sie gilt nur, was am Clip steht.
///
/// Keine Zustände: Kommen Messungen dazu, entsteht ein neues `DrehUhren` und dieselben Funktionen
/// liefern die verbesserten Werte (auch `start_dreh_ms` über `clipEintragen`).
public struct DrehUhren: Hashable, Sendable {
    /// Regie-Uhr bei Dreh-Zeit 0 (Start des Drehs).
    public var regieNullMs: Int
    /// Kennung der Regie.
    public var regieId: Kennung
    /// Uhren-Verlauf je Kamera-Gerät.
    public var verlaeufe: [Kennung: UhrVerlauf]

    public init(regieNullMs: Int, regieId: Kennung, verlaeufe: [Kennung: UhrVerlauf] = [:]) {
        self.regieNullMs = regieNullMs
        self.regieId = regieId
        self.verlaeufe = verlaeufe
    }

    private enum Bezug {
        case regie
        case kamera(UhrVerlauf)
        /// Keine Uhr bekannt: es gilt nur, was am Clip steht.
        case ohne
    }

    private func bezug(_ geraetId: Kennung) -> Bezug {
        if geraetId == regieId { return .regie }
        if let verlauf = verlaeufe[geraetId], verlauf.istGemessen { return .kamera(verlauf) }
        return .ohne
    }

    // MARK: Gerät jetzt

    /// Uhr eines Geräts jetzt (füllt `uhr_versatz_ms` und `uhr_genauigkeit_ms` am Gerät).
    /// Regie: Versatz 0, Genauigkeit 0. `nil` = nicht gemessen.
    public func stand(geraetId: Kennung, regieJetztMs: Int) -> UhrStand? {
        switch bezug(geraetId) {
        case .regie: return UhrStand(versatzMs: 0, genauigkeitMs: 0)
        case .kamera(let verlauf): return verlauf.stand(regieJetztMs: regieJetztMs)
        case .ohne: return nil
        }
    }

    // MARK: Dreh-Zeit

    /// Regie-Uhr → Dreh-Zeit.
    public func drehMs(regieMs: Int) -> Int { regieMs - regieNullMs }

    /// Zeit auf der Uhr eines Geräts → Dreh-Zeit mit Genauigkeit. `nil` = Gerät nicht gemessen.
    public func drehZeit(geraetId: Kennung, geraetMs: Int) -> ZeitMitGenauigkeit? {
        switch bezug(geraetId) {
        case .regie:
            return ZeitMitGenauigkeit(ms: geraetMs - regieNullMs, genauigkeitMs: 0)
        case .kamera(let verlauf):
            guard let regie = verlauf.regieZeit(geraetMs: geraetMs) else { return nil }
            return ZeitMitGenauigkeit(ms: regie - regieNullMs, genauigkeitMs: verlauf.genauigkeit(regieMs: regie))
        case .ohne:
            return nil
        }
    }

    /// Dreh-Zeit → Zeit auf der Uhr eines Geräts. `nil` = Gerät nicht gemessen.
    public func geraeteZeit(geraetId: Kennung, drehMs: Int) -> Int? {
        switch bezug(geraetId) {
        case .regie: return drehMs + regieNullMs
        case .kamera(let verlauf): return verlauf.geraeteZeit(regieMs: drehMs + regieNullMs)
        case .ohne: return nil
        }
    }

    // MARK: Clip

    /// Zeit des ersten Bildes eines Clips (Uhr des aufnehmenden Geräts) → `start_dreh_ms` und Genauigkeit.
    public func clipStart(geraetId: Kennung, erstesBildMs: Int) -> ZeitMitGenauigkeit? {
        drehZeit(geraetId: geraetId, geraetMs: erstesBildMs)
    }

    /// Der Clip mit neu berechnetem `start_dreh_ms` und `uhr_genauigkeit_ms`.
    /// `erstesBildMs` = Zeit des ersten Bildes auf der Uhr des Geräts (Pflicht: `clip.start` ist die Uhrzeit,
    /// eine andere Uhr). Ist das Gerät nicht gemessen, bleibt der Clip, wie er ist.
    public func clipEintragen(_ clip: Clip, erstesBildMs: Int) -> Clip {
        guard let start = clipStart(geraetId: clip.geraetId, erstesBildMs: erstesBildMs) else { return clip }
        var neu = clip
        neu.startDrehMs = start.ms
        neu.uhrGenauigkeitMs = start.genauigkeitMs
        return neu
    }

    // MARK: Stelle im Clip

    /// Wo ein Bereich der Dreh-Zeit (z. B. ein Take) in den Clips jedes Geräts liegt.
    ///
    /// Je Gerät: `ganz` (ein Clip deckt den Bereich; bei mehreren der früheste), sonst `teilweise`
    /// (der Clip mit dem längsten gedeckten Stück; gleich lang: der frühere), sonst `nichtAufgenommen`.
    /// Clips ohne `start_dreh_ms` zählen nicht. Bei Kamera-Geräten wird das Auseinanderlaufen der Uhren
    /// zwischen Clip-Beginn und Bereich mitgerechnet. Ein leerer Bereich (bis < von) ist nirgends aufgenommen.
    public func stellen(vonMs: Int, bisMs: Int, clips: [Clip]) -> [Kennung: ClipStelle] {
        var geraete = Set(clips.map(\.geraetId))
        geraete.formUnion(verlaeufe.keys)
        geraete.insert(regieId)
        var ergebnis: [Kennung: ClipStelle] = [:]
        for geraet in geraete {
            ergebnis[geraet] = stelle(vonMs: vonMs, bisMs: bisMs, clips: clips.filter { $0.geraetId == geraet })
        }
        return ergebnis
    }

    /// Stelle für die Clips eines Geräts.
    public func stelle(vonMs: Int, bisMs: Int, clips: [Clip]) -> ClipStelle {
        guard bisMs >= vonMs else { return .nichtAufgenommen }
        let geordnet = clips
            .filter { $0.startDrehMs != nil }
            .sorted { ($0.startDrehMs!, $0.dateiname) < ($1.startDrehMs!, $1.dateiname) }
        var bestesTeilstueck: ClipStueck?
        for clip in geordnet {
            guard let lage = lage(vonMs: vonMs, bisMs: bisMs, clip: clip) else { continue }
            if lage.ganz { return .ganz(lage.stueck) }
            if bestesTeilstueck == nil || lage.stueck.dauerImClipMs > bestesTeilstueck!.dauerImClipMs {
                bestesTeilstueck = lage.stueck
            }
        }
        return bestesTeilstueck.map(ClipStelle.teilweise) ?? .nichtAufgenommen
    }

    /// Lage eines Bereichs in einem Clip: gedecktes Stück und ob es der ganze Bereich ist. `nil` = keine Überlappung.
    private func lage(vonMs: Int, bisMs: Int, clip: Clip) -> (ganz: Bool, stueck: ClipStueck)? {
        guard let startDreh = clip.startDrehMs else { return nil }
        let b = bezug(clip.geraetId)
        // Dreh-Zeit → Uhr des Geräts (ungerundet); ohne Uhr gilt die Dreh-Zeit selbst.
        func uhr(_ drehMs: Int) -> Double {
            if case .kamera(let verlauf) = b, let k = verlauf.geraeteZeitGenau(regieMs: Double(drehMs + regieNullMs)) {
                return k
            }
            return Double(drehMs)
        }
        func zurDrehZeit(_ uhrMs: Double) -> Int {
            if case .kamera(let verlauf) = b, let r = verlauf.regieZeitGenau(geraetMs: uhrMs) {
                return UhrRechnung.halbAuf(r) - regieNullMs
            }
            return UhrRechnung.halbAuf(uhrMs)
        }
        let uhrStart = uhr(startDreh)
        let vonIm = UhrRechnung.halbAuf(uhr(vonMs) - uhrStart)
        let bisIm = UhrRechnung.halbAuf(uhr(bisMs) - uhrStart)
        let gedecktVon = max(vonIm, 0)
        let gedecktBis = min(bisIm, clip.dauerMs)
        guard gedecktVon <= gedecktBis else { return nil }
        if gedecktVon == gedecktBis && bisMs > vonMs { return nil }
        let ganz = vonIm >= 0 && bisIm <= clip.dauerMs
        let vonDreh = vonIm >= 0 ? vonMs : startDreh
        let bisDreh = bisIm <= clip.dauerMs ? bisMs : zurDrehZeit(uhrStart + Double(clip.dauerMs))
        let genauigkeit: Int?
        switch b {
        case .regie:
            genauigkeit = 0
        case .kamera(let verlauf):
            let g1 = verlauf.genauigkeit(regieMs: vonDreh + regieNullMs) ?? 0
            let g2 = verlauf.genauigkeit(regieMs: bisDreh + regieNullMs) ?? 0
            genauigkeit = max(g1, g2)
        case .ohne:
            genauigkeit = clip.uhrGenauigkeitMs
        }
        return (ganz: ganz, stueck: ClipStueck(clipId: clip.id, vonDrehMs: vonDreh, bisDrehMs: bisDreh,
                                 vonImClipMs: gedecktVon, bisImClipMs: gedecktBis, genauigkeitMs: genauigkeit))
    }

    // MARK: Gegenprobe über die Ton-Marke

    /// Vergleicht je Gerät die berechnete Stelle der Ton-Marke im Clip mit der gemessenen Stelle des Pieps.
    /// `piepImClipMs`: gemessene Stelle des Pieps je Clip-Kennung. Geräte, deren Clip die Ton-Marke nicht
    /// enthält oder für die kein Piep gemessen wurde, fehlen im Ergebnis.
    public func gegenprobe(tonMarkeDrehMs: Int, piepImClipMs: [Kennung: Int], clips: [Clip]) -> [Kennung: TonMarkenProbe] {
        var ergebnis: [Kennung: TonMarkenProbe] = [:]
        let geordnet = clips
            .filter { $0.startDrehMs != nil && piepImClipMs[$0.id] != nil }
            .sorted { ($0.startDrehMs!, $0.dateiname) < ($1.startDrehMs!, $1.dateiname) }
        for clip in geordnet where ergebnis[clip.geraetId] == nil {
            guard let gemessen = piepImClipMs[clip.id],
                  let lage = lage(vonMs: tonMarkeDrehMs, bisMs: tonMarkeDrehMs, clip: clip), lage.ganz
            else { continue }
            ergebnis[clip.geraetId] = TonMarkenProbe(
                geraetId: clip.geraetId, clipId: clip.id, berechnetMs: lage.stueck.vonImClipMs,
                gemessenMs: gemessen, genauigkeitMs: lage.stueck.genauigkeitMs)
        }
        return ergebnis
    }
}

/// Ein Stück eines Clips, das einen Bereich der Dreh-Zeit zeigt.
public struct ClipStueck: Hashable, Sendable {
    public var clipId: Kennung
    /// Gedeckter Bereich in Dreh-Zeit.
    public var vonDrehMs: Int
    public var bisDrehMs: Int
    /// Stelle im Clip (ms ab erstem Bild, auf der Uhr des Geräts).
    public var vonImClipMs: Int
    public var bisImClipMs: Int
    /// `nil` = nicht gemessen.
    public var genauigkeitMs: Int?

    public var dauerImClipMs: Int { bisImClipMs - vonImClipMs }

    public init(clipId: Kennung, vonDrehMs: Int, bisDrehMs: Int, vonImClipMs: Int, bisImClipMs: Int, genauigkeitMs: Int?) {
        self.clipId = clipId
        self.vonDrehMs = vonDrehMs
        self.bisDrehMs = bisDrehMs
        self.vonImClipMs = vonImClipMs
        self.bisImClipMs = bisImClipMs
        self.genauigkeitMs = genauigkeitMs
    }
}

/// Wo ein Bereich der Dreh-Zeit in den Clips eines Geräts liegt.
public enum ClipStelle: Hashable, Sendable {
    case ganz(ClipStueck)
    /// Nur ein Stück des Bereichs ist aufgenommen (z. B. Pause oder Abbruch mitten im Take).
    case teilweise(ClipStueck)
    /// Kein Clip dieses Geräts deckt den Bereich.
    case nichtAufgenommen

    public var stueck: ClipStueck? {
        switch self {
        case .ganz(let s), .teilweise(let s): return s
        case .nichtAufgenommen: return nil
        }
    }
}

/// Ergebnis der Gegenprobe für ein Gerät.
public struct TonMarkenProbe: Hashable, Sendable {
    public var geraetId: Kennung
    public var clipId: Kennung
    /// Aus den Uhren berechnete Stelle der Ton-Marke im Clip.
    public var berechnetMs: Int
    /// Gemessene Stelle des Pieps im Clip.
    public var gemessenMs: Int
    /// Genauigkeit der berechneten Stelle; `nil` = nicht gemessen.
    public var genauigkeitMs: Int?

    /// Abweichung berechnet − gemessen (ms).
    public var abweichungMs: Int { berechnetMs - gemessenMs }

    public init(geraetId: Kennung, clipId: Kennung, berechnetMs: Int, gemessenMs: Int, genauigkeitMs: Int?) {
        self.geraetId = geraetId
        self.clipId = clipId
        self.berechnetMs = berechnetMs
        self.gemessenMs = gemessenMs
        self.genauigkeitMs = genauigkeitMs
    }
}

extension Geraet {
    /// Das Gerät mit eingetragener Uhr (`uhr_versatz_ms` und `uhr_genauigkeit_ms`).
    public func mitUhr(_ stand: UhrStand) -> Geraet {
        var neu = self
        neu.uhrVersatzMs = stand.versatzMs
        neu.uhrGenauigkeitMs = stand.genauigkeitMs
        return neu
    }
}
