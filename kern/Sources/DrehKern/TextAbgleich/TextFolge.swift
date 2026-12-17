import Foundation

/// Der Text eines Teils für den Abgleich: Kennung, Nummer zum Anzeigen, Sätze.
public struct TeilText: Hashable, Sendable {
    public var teilId: Kennung
    /// Nummer des Teils, wie sie angezeigt wird („Teil 4“).
    public var nummer: Int
    /// Ein Eintrag je Satz; leer = Teil ohne Text (Handlung, nur Stichworte).
    public var saetze: [String]
    /// Feste Dauer (Handlung); teilt eine Lücke zwischen zwei erkannten Teilen auf.
    public var festeDauerMs: Int?

    public init(teilId: Kennung, nummer: Int, saetze: [String], festeDauerMs: Int? = nil) {
        self.teilId = teilId
        self.nummer = nummer
        self.saetze = saetze
        self.festeDauerMs = festeDauerMs
    }

    public var hatText: Bool { saetze.contains { !Normalisieren.marken($0).marken.isEmpty } }

    /// Die gewählten Teile eines Drehs in Plan-Reihenfolge, ohne B-Roll (wie im Dreh-Ablauf).
    /// Nummer = Stelle im ganzen Plan (ab 1). Sätze nur, wenn der Teil gesprochen und als Text gezeigt wird
    /// (`PlanRechnung.abgleichText`); `schalter` = Ablesen/Frei im Dreh, nil = nicht umgeschaltet.
    public static func ausPlan(_ plan: Plan, teilIds: [Kennung], schalter: DrehTextModus? = nil) -> [TeilText] {
        let gewaehlt = Set(teilIds)
        return plan.alleTeile.enumerated()
            .filter { gewaehlt.contains($0.element.id) && $0.element.art != .bRoll }
            .map { nr, teil in
                TeilText(teilId: teil.id, nummer: nr + 1,
                         saetze: PlanRechnung.abgleichText(teil, schalter: schalter),
                         festeDauerMs: teil.festeDauerMs)
            }
    }
}

/// Eine Stelle im Text: Teil, Satz und Wort (jeweils ab 0, Wort = an Leerzeichen getrennt).
public struct StelleImText: Hashable, Sendable {
    /// Stelle des Teils in der Liste der Teile.
    public var teil: Int
    public var teilId: Kennung
    public var satz: Int
    public var wort: Int

    public init(teil: Int, teilId: Kennung, satz: Int, wort: Int) {
        self.teil = teil
        self.teilId = teilId
        self.satz = satz
        self.wort = wort
    }
}

/// Ein Wort des Texts nach dem Normalisieren (eine Zahl kann mehrere Marken ergeben).
struct TextMarke: Sendable {
    let marke: Marke
    let teil: Int
    let satz: Int
    let wortImSatz: Int
    /// Erste Marke des Satzes.
    let satzAnfang: Int
    /// Erste Marke des Teils.
    let teilAnfang: Int
}

/// Alle Teile hintereinander als eine Folge von Marken.
struct TextFolge: Sendable {
    let teile: [TeilText]
    let marken: [TextMarke]
    /// Marken je Teil (leer bei Teilen ohne Text).
    let teilBereiche: [Range<Int>]
    /// Alle Wörter des Texts (für Zögerlaute: steht „um“ im Text, wird es nicht übergangen).
    let wortschatz: Set<String>
    let sprache: String

    init(teile: [TeilText], sprache: String) {
        self.teile = teile
        self.sprache = sprache
        var marken: [TextMarke] = []
        var bereiche: [Range<Int>] = []
        for (t, teil) in teile.enumerated() {
            let teilAnfang = marken.count
            for (s, satz) in teil.saetze.enumerated() {
                let satzAnfang = marken.count
                let zerlegt = Normalisieren.marken(satz, sprache: sprache)
                for (m, nummer) in zip(zerlegt.marken, zerlegt.wortNummern) {
                    marken.append(TextMarke(marke: m, teil: t, satz: s, wortImSatz: nummer,
                                            satzAnfang: satzAnfang, teilAnfang: teilAnfang))
                }
            }
            bereiche.append(teilAnfang..<marken.count)
        }
        self.marken = marken
        self.teilBereiche = bereiche
        self.wortschatz = Set(marken.map { $0.marke.wort })
    }

    var anzahl: Int { marken.count }

    /// Die Stelle zum Zustand `s` (= so viele Marken sind vorbei; die letzte gesagte ist `s − 1`).
    func stelle(zustand s: Int) -> StelleImText? {
        guard !marken.isEmpty else { return nil }
        let m = marken[max(0, min(s - 1, marken.count - 1))]
        return StelleImText(teil: m.teil, teilId: teile[m.teil].teilId, satz: m.satz, wort: m.wortImSatz)
    }

    /// Zustand am Anfang von Satz `satz` des Teils `teil` (nil, wenn es ihn nicht gibt).
    func zustand(teil: Int, satz: Int) -> Int? {
        marken.firstIndex { $0.teil == teil && $0.satz == satz }
    }

    /// Gehörtes Wort → Marken (Zögerlaute, die nicht im Text stehen, fallen weg). Die Zeit wird auf die Marken verteilt.
    func gehoert(_ wort: Wort) -> [GehoerteMarke] {
        let zerlegt = Normalisieren.marken(wort.wort, sprache: sprache).marken
            .filter { !Normalisieren.istZoegerlaut($0.wort, sprache: sprache) || wortschatz.contains($0.wort) }
        guard !zerlegt.isEmpty else { return [] }
        let dauer = max(0, wort.bisMs - wort.vonMs)
        return zerlegt.enumerated().map { i, m in
            GehoerteMarke(marke: m,
                          vonMs: wort.vonMs + dauer * i / zerlegt.count,
                          bisMs: wort.vonMs + dauer * (i + 1) / zerlegt.count)
        }
    }
}

/// Eine gehörte Marke mit Zeit (ms).
struct GehoerteMarke: Sendable {
    let marke: Marke
    let vonMs: Int
    let bisMs: Int
}
