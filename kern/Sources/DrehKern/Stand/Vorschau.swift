import Foundation

// Die Vorschau unter „Diese Woche“ auf dem Dashboard (Auftrag D3, Punkt 4): die nächsten und die letzten Videos.
// Welche Videos dazugehören und in welcher Reihenfolge sie stehen, steht nur hier.

/// Ein Video der Vorschau.
public struct VorschauEintrag: Hashable, Sendable {
    public var video: Video
    /// Wahr bei einem Video, das noch nicht online ist (kommt noch); falsch bei einem, das schon online ist.
    public var kommt: Bool
    /// Wann es online ging (erster Post, bei Filter nach Plattform auf dieser Plattform); nil bei einem, das noch kommt.
    public var zeit: Zeitpunkt?
    /// „Heute“, „Morgen“, „Mo 14.12.“: der Termin eines Videos, das noch kommt; nil ohne Termin und bei Online.
    public var terminText: String?
}

public enum Vorschau {
    /// So viele Videos zeigt die Vorschau je Seite (nächste und letzte), also höchstens doppelt so viele insgesamt.
    public static let jeSeite = 3

    /// Erst die nächsten Videos (das dringendste zuerst, `AlsNaechstes`), dann die zuletzt online gegangenen
    /// (das neueste zuerst, `Verlauf`). Ein Video steht nur einmal da.
    /// - Parameters:
    ///   - plattform: nur Videos mit einem Post auf dieser Plattform zählen als „zuletzt online“ (nil = alle).
    ///     Die nächsten Videos haben noch keinen Post und gelten für jede Plattform.
    public static func eintraege(
        videos: [Video], plaene: [Plan], heute: Kalendertag, plattform: Plattform? = nil
    ) -> [VorschauEintrag] {
        let kommende = AlsNaechstes.eintraege(videos: videos, plaene: plaene, heute: heute).prefix(jeSeite)
        let letzte = Verlauf.eintraege(videos: videos, plattform: plattform).prefix(jeSeite)
        var liste = kommende.map { VorschauEintrag(video: $0.video, kommt: true, zeit: nil, terminText: $0.terminText) }
        let schonDa = Set(liste.map(\.video.id))
        for eintrag in letzte where !schonDa.contains(eintrag.video.id) {
            liste.append(VorschauEintrag(video: eintrag.video, kommt: false, zeit: eintrag.zeit, terminText: nil))
        }
        return liste
    }
}
