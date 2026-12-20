import Foundation

// Auftrag G1 (A4, A5): Die Probe zeigt dieselbe Dreh-Seite wie der echte Dreh (eine Seite für Katalog, Probe und Dreh).
// Dafür wird aus dem Probe-Text ein Plan: je `saetzeJeTeil` Sätze ein Teil, damit die Timeline Bereiche zeigt.
// Die Probe zählt ihre Sätze durchgehend (0, 1, 2 …); hier steht, welcher Teil und welcher Satz darin das ist.

public enum ProbePlan {
    /// So viele Sätze hat ein Teil des Probe-Plans.
    public static let saetzeJeTeil = 3
    /// Geplante Dauer je Satz für die Länge der Bereiche in der Timeline (ms).
    public static let msJeSatz = 4000

    /// Der Plan aus den Sätzen des Probe-Texts (ein Abschnitt, Teile zu je `jeTeil` Sätzen, Titel „Teil 1“, „Teil 2“ …).
    public static func plan(saetze: [String], titel: String = "Probe", jeTeil: Int = saetzeJeTeil) -> Plan {
        let groesse = max(1, jeTeil)
        var teile: [Teil] = []
        var i = 0
        while i < saetze.count {
            let stueck = Array(saetze[i..<min(saetze.count, i + groesse)])
            teile.append(Teil(titel: "Teil \(teile.count + 1)", art: .sprechen, text: stueck))
            i += groesse
        }
        let abschnitt = Abschnitt(titel: titel, farbe: 0, zielDauerMs: saetze.count * msJeSatz, teile: teile)
        return Plan(videoId: Kennung(), abschnitte: [abschnitt])
    }

    /// Teil (Stelle in `plan.alleTeile`, ab 0) und Satz darin (ab 0) für den durchgehenden Satz `satzIndex`;
    /// nil, wenn es den Satz nicht gibt.
    public static func stelle(satzIndex: Int, plan: Plan) -> (teilIndex: Int, satz: Int)? {
        guard satzIndex >= 0 else { return nil }
        var rest = satzIndex
        for (i, teil) in plan.alleTeile.enumerated() {
            if rest < teil.text.count { return (i, rest) }
            rest -= teil.text.count
        }
        return nil
    }

    /// Der durchgehende Satz zu Teil und Satz darin (Umkehrung von `stelle`).
    public static func satzIndex(teilIndex: Int, satz: Int, plan: Plan) -> Int {
        let teile = plan.alleTeile
        var summe = 0
        for i in 0..<min(teilIndex, teile.count) { summe += teile[i].text.count }
        return summe + satz
    }

    /// Der Stand der Dreh-Seite für die Probe: der Teil mit dem Satz, der dran ist; vor dem Start der erste Teil ohne Satz.
    /// - Parameter satzIndex: der durchgehende Satz; nil = noch keiner (vor dem Start, nach dem Ende).
    public static func stand(phase: SteuerungsPhase, satzIndex: Int?, plan: Plan, textModus: DrehTextModus,
                             zeitText: String, bilanzText: String = "") -> DrehSeitenStand {
        let stelle = stelle(satzIndex: max(0, satzIndex ?? 0), plan: plan)
        let teile = plan.alleTeile
        var teilId: Kennung?
        var nummer: Int?
        if let stelle, teile.indices.contains(stelle.teilIndex) {
            teilId = teile[stelle.teilIndex].id
            nummer = stelle.teilIndex + 1
        }
        let satz = satzIndex == nil ? nil : stelle?.satz
        return DrehSeitenStand(phase: phase, teilId: teilId, teilNummer: nummer, satz: satz, zeitText: zeitText,
                               bilanzText: bilanzText, textModus: textModus)
    }

    /// Die Timeline der Probe: dieselbe Timeline wie im Dreh (`GrosseTimeline`), alle Teile mit ihrer geplanten Länge.
    /// Läuft die Probe (`teilIndex` gesetzt), wächst der Teil mit der Zeit darin (`msImTeil`) und der Zeiger steht dort.
    public static func timeline(plan: Plan, teilIndex: Int?, msImTeil: Int) -> DrehTimelineStand {
        let teile = plan.alleTeile
        guard let i = teilIndex, teile.indices.contains(i) else {
            return DrehTimelineStand(timeline: GrosseTimeline.bauen(plan: plan, tempo: nil, drehs: []), zeigerMs: nil, anzeige: .leer)
        }
        let mitlauf = MitlaufTake(bereichId: teile[i].id, dauerMs: max(0, msImTeil))
        let timeline = GrosseTimeline.bauen(plan: plan, tempo: nil, drehs: [], laufend: mitlauf)
        return DrehTimelineStand(timeline: timeline, zeigerMs: timeline.zeigerMs(laufend: mitlauf), anzeige: .leer)
    }
}
