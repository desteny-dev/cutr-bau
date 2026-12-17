import Foundation

// Auftrag D8, Punkt 6: die Mini-Timeline des Plans auf der Video-Seite (Geplant und im Dreh). Aufbau wie die Gliederung des Plans
// (`PlanGliederung`): Kapitel → Szenen → Abschnitte. Alles, was die Oberfläche zeigt, wird hier gerechnet: Namen, Zeiten, Anteile an
// der Länge, der Farbton des Kapitels, ob eine Szene gedreht ist und die Liedtext-Zeile der Szene. Die Oberfläche rechnet nichts.
// Die Zahl „Gedreht x von y“ kommt aus derselben Zählung (`SzenenZaehlung`) wie jede Szene der Timeline: Es gibt nur eine Quelle.
// Die Regel „welche Szene wird gedreht“ bleibt in `VideoVerlauf.zuDrehendeTeile` (alle außer B-Roll).

/// Ein Abschnitt (dritte Ebene) einer Szene in der Mini-Timeline.
public struct VideoSeiteAbschnitt: Hashable, Sendable {
    public var id: String
    /// Der Name (eingegeben oder „Abschnitt 1“).
    public var name: String
    /// Dauer als Uhr-Text („0:08“).
    public var dauerText: String
    /// Anteil an der Szene, 0 bis 1.
    public var anteil: Double
}

/// Eine Szene in der Mini-Timeline.
public struct VideoSeiteSzene: Hashable, Sendable {
    public var id: Kennung
    /// Der Name (eingegeben oder „Szene 2“).
    public var name: String
    /// Die Stelle im ganzen Plan ab 1.
    public var nummer: Int
    public var vonMs: Int
    public var bisMs: Int
    /// Dauer als Uhr-Text („0:12“).
    public var dauerText: String
    /// Anteil an der Länge des ganzen Videos, 0 bis 1 (die Anteile aller Szenen ergeben 1).
    public var anteil: Double
    /// Ton 1–5 des Kapitels, zu dem die Szene gehört.
    public var farbe: Int
    /// Die Szene wird vor der Kamera gedreht und zählt in „Gedreht x von y“ (alle außer B-Roll).
    public var zaehlt: Bool
    /// Die Szene hat einen brauchbaren Take; nur bei `zaehlt`.
    public var gedreht: Bool
    /// Eine Zeile Text der Szene („Liedtext“): ihre Sätze hintereinander, gekürzt; nil, wenn die Szene keinen Text hat.
    public var liedtext: String?
    /// Die Abschnitte der Szene; leer, wenn die dritte Ebene fehlt.
    public var abschnitte: [VideoSeiteAbschnitt]

    /// Die Namen der Abschnitte hintereinander („Einstieg · Frage“); nil ohne Abschnitte.
    public var abschnittText: String? {
        abschnitte.isEmpty ? nil : abschnitte.map(\.name).joined(separator: " · ")
    }
}

/// Ein Kapitel in der Mini-Timeline.
public struct VideoSeiteKapitel: Hashable, Sendable {
    public var id: String
    /// Der Name (eingegeben oder „Kapitel 1“).
    public var name: String
    public var nummer: Int
    /// Ton 1–5.
    public var farbe: Int
    public var vonMs: Int
    public var bisMs: Int
    /// „0:00–0:42“
    public var zeitText: String
    /// Anteil an der Länge des ganzen Videos, 0 bis 1.
    public var anteil: Double
    public var szenen: [VideoSeiteSzene]
    /// Szenen des Kapitels, die gedreht werden, und davon gedreht.
    public var zuDrehen: Int
    public var gedreht: Int
}

/// Die Mini-Timeline des Plans, mit der Zählung „Gedreht x von y“.
public struct VideoSeiteTimeline: Hashable, Sendable {
    public var kapitel: [VideoSeiteKapitel]
    public var gesamtMs: Int
    /// Länge als Uhr-Text („2:15“).
    public var laengeText: String
    /// Die einzige Zählung: Szenen, die gedreht werden, und davon gedreht.
    public var zaehlung: SzenenZaehlung

    /// So viele Zeichen der Sätze einer Szene stehen als Liedtext, danach „…“.
    public static let liedtextLaenge = 90

    /// Alle Szenen in der Reihenfolge des Plans.
    public var szenen: [VideoSeiteSzene] { kapitel.flatMap(\.szenen) }

    /// Mindestens eine Szene hat Abschnitte.
    public var hatAbschnitte: Bool { szenen.contains { !$0.abschnitte.isEmpty } }

    /// Die Timeline eines Plans; nil ohne Plan oder ohne Szene.
    /// - Parameters:
    ///   - plan: der Plan dieses Videos (ein Plan eines anderen Videos zählt nicht: nil).
    ///   - bestand: Bestand des Videos; liefert, welche Szenen einen brauchbaren Take haben.
    ///   - tempo: Wörter je Minute des Kanals; nil = Standard.
    public static func bauen(plan: Plan?, bestand: VideoBestand, tempo: Int?) -> VideoSeiteTimeline? {
        guard let plan, plan.videoId == bestand.video.id, !plan.alleTeile.isEmpty else { return nil }
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: tempo)
        let zuDrehen = VideoVerlauf.zuDrehendeTeile(plan: plan, video: bestand.video)
        let zaehlung = SzenenZaehlung.rechnen(zuDrehen: zuDrehen, mitTake: bestand.teileMitBrauchbaremTake)
        let zuDrehenMenge = Set(zuDrehen)
        let teile = Dictionary(plan.alleTeile.map { ($0.id, $0) }, uniquingKeysWith: { erster, _ in erster })
        let gesamt = gliederung.gesamtMs
        let anzahlSzenen = gliederung.szenen.count

        func anteil(_ ms: Int, von ganz: Int, anzahl: Int) -> Double {
            if ganz > 0 { return Double(ms) / Double(ganz) }
            return anzahl > 0 ? 1.0 / Double(anzahl) : 0
        }

        var kapitelListe: [VideoSeiteKapitel] = []
        for eintrag in gliederung.kapitel {
            var szenenListe: [VideoSeiteSzene] = []
            var kapitelZuDrehen = 0
            var kapitelGedreht = 0
            for szenenEintrag in eintrag.szenen {
                let knoten = szenenEintrag.szene
                guard let id = knoten.szeneId else { continue }
                let zaehlt = zuDrehenMenge.contains(id)
                let gedreht = zaehlt && bestand.teileMitBrauchbaremTake.contains(id)
                if zaehlt { kapitelZuDrehen += 1 }
                if gedreht { kapitelGedreht += 1 }
                var abschnitte: [VideoSeiteAbschnitt] = []
                for unter in szenenEintrag.abschnitte {
                    abschnitte.append(
                        VideoSeiteAbschnitt(
                            id: unter.id, name: unter.name, dauerText: DauerText.uhr(ms: unter.dauerMs),
                            anteil: anteil(unter.dauerMs, von: knoten.dauerMs, anzahl: szenenEintrag.abschnitte.count)))
                }
                szenenListe.append(
                    VideoSeiteSzene(
                        id: id, name: knoten.name, nummer: knoten.nummer, vonMs: knoten.vonMs, bisMs: knoten.bisMs,
                        dauerText: DauerText.uhr(ms: knoten.dauerMs),
                        anteil: anteil(knoten.dauerMs, von: gesamt, anzahl: anzahlSzenen),
                        farbe: knoten.farbe, zaehlt: zaehlt, gedreht: gedreht,
                        liedtext: teile[id].flatMap { liedtext($0) }, abschnitte: abschnitte))
            }
            let kap = eintrag.kapitel
            kapitelListe.append(
                VideoSeiteKapitel(
                    id: kap.id, name: kap.name, nummer: kap.nummer, farbe: kap.farbe, vonMs: kap.vonMs, bisMs: kap.bisMs,
                    zeitText: DauerText.uhr(ms: kap.vonMs) + "–" + DauerText.uhr(ms: kap.bisMs),
                    anteil: anteil(kap.dauerMs, von: gesamt, anzahl: gliederung.kapitel.count),
                    szenen: szenenListe, zuDrehen: kapitelZuDrehen, gedreht: kapitelGedreht))
        }
        return VideoSeiteTimeline(
            kapitel: kapitelListe, gesamtMs: gesamt, laengeText: DauerText.uhr(ms: gesamt), zaehlung: zaehlung)
    }

    /// Die Zeile Text einer Szene: ihre Sätze (ohne leere) hintereinander, auf `liedtextLaenge` Zeichen gekürzt; nil ohne Text.
    /// Nur Szenen, die gesprochen werden, haben einen (`PlanRechnung.wirdGesprochen`).
    static func liedtext(_ szene: Teil) -> String? {
        guard PlanRechnung.wirdGesprochen(szene) else { return nil }
        let saetze = szene.text
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let ganz = saetze.joined(separator: " ")
        if ganz.isEmpty { return nil }
        if ganz.count <= liedtextLaenge { return ganz }
        return String(ganz.prefix(liedtextLaenge)) + "…"
    }
}
