import Foundation

/// Bilanz am Ende eines Drehs („Durchlauf fertig“): aufgenommene Zeit, Takes, Teile, Zeichen je Teil.
public struct Bilanz: Hashable, Sendable {
    /// Summe aller Clips (Aufnahme-Start bis -Ende) der Drehs.
    public var aufgenommenMs: Int
    public var takeZahl: Int
    /// Teile, die mindestens einen Take haben.
    public var teilZahl: Int
    /// Je Teil der Drehs (Plan-Reihenfolge, ohne B-Roll) das Zeichen.
    public var teile: [TeilErgebnis]

    /// Zahl der Teile mit diesem Zeichen.
    public func anzahl(_ zeichen: TeilZeichen) -> Int {
        teile.filter { $0.zeichen == zeichen }.count
    }

    /// Nachdreh-Liste: alle Teile mit ✕ und ?, in Plan-Reihenfolge.
    public var nachdrehen: [Kennung] {
        teile.filter { $0.zeichen != .gut }.map { $0.teilId }
    }

    /// „1:30 aufgenommen · 4 Takes in 3 Teilen“
    public var text: String {
        let takes = takeZahl == 1 ? "1 Take" : "\(takeZahl) Takes"
        let teileText = teilZahl == 1 ? "1 Teil" : "\(teilZahl) Teilen"
        return "\(DauerText.uhr(ms: aufgenommenMs)) aufgenommen · \(takes) in \(teileText)"
    }

    /// Bilanz über die angegebenen Drehs eines Videos (z. B. erster Dreh und Nachdrehen).
    /// Die Teile sind die gewählten Teile der Drehs, in Plan-Reihenfolge, ohne B-Roll.
    public static func berechnen(plan: Plan, drehs: [DrehMitEreignissen]) -> Bilanz {
        let gewaehlt = Set(drehs.flatMap { $0.dreh.teilIds })
        let teilIds = plan.alleTeile.filter { gewaehlt.contains($0.id) && $0.art != .bRoll }.map { $0.id }
        let gesamt = TakeAbleitung.auswerten(drehs)
        return Bilanz(
            aufgenommenMs: gesamt.aufgenommenMs,
            takeZahl: gesamt.takes.count,
            teilZahl: Set(gesamt.takes.map { $0.teilId }).count,
            teile: teilIds.map { gesamt.ergebnis($0) })
    }

    /// Nachdreh-Liste der Drehs: Teile mit ✕ und ?. Ein Dreh der Art „nachdrehen“ nimmt genau diese Teile.
    public static func nachdrehListe(plan: Plan, drehs: [DrehMitEreignissen]) -> [Kennung] {
        berechnen(plan: plan, drehs: drehs).nachdrehen
    }
}
