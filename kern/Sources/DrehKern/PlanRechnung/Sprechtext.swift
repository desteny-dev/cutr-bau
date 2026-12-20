import Foundation

/// Was von einem Teil gesprochen und was im Dreh gezeigt wird. Nur hier (Regel 34, Prüfung FP1 M8 und M9).
/// Plan-Dauer, Streifen und Text-Abgleich fragen alle diese beiden Regeln.
extension PlanRechnung {
    // MARK: M8 – wird gesprochen

    /// Wörter mehrerer Sätze, gezählt wie `woerter(in:)`.
    public static func woerter(saetze: [String]) -> Int {
        saetze.reduce(0) { $0 + woerter(in: $1) }
    }

    /// Dieser Teil wird gesprochen: Art Sprechen und mindestens ein Wort im Text.
    /// Sprechen ohne Wörter zählt wie ein Teil ohne Sprechtext (feste Dauer, im Streifen gestrichelt).
    /// Handlung, B-Roll und Bildschirm werden nie gesprochen, auch wenn sie Text haben.
    public static func wirdGesprochen(art: TeilArt, text: [String]) -> Bool {
        art == .sprechen && woerter(saetze: text) > 0
    }

    /// Wie `wirdGesprochen(art:text:)` für einen Teil des Plans.
    public static func wirdGesprochen(_ teil: Teil) -> Bool {
        wirdGesprochen(art: teil.art, text: teil.text)
    }

    /// Was in diesem Teil im Dreh gesprochen wird, wenn keine Erkennung zuhört (Auftrag DA18, Konzept 3.7, 3.8): sein Text, wenn er
    /// gesprochen wird (M8); bei Sprechen ohne Text die Stichworte (frei gesprochen); sonst nichts (Handlung, B-Roll, Bildschirm).
    /// Nicht leer = die Takes werden an den Wörtern geschnitten, leer = von Grenze zu Grenze. Die Plan-Dauer fragt weiter M8.
    public static func gesprochenImDreh(_ teil: Teil) -> [String] {
        if wirdGesprochen(teil) { return teil.text }
        return teil.art == .sprechen ? teil.stichworte : []
    }

    // MARK: M9 – so wird der Teil gerade gezeigt

    /// So wird ein Teil im Dreh gerade gezeigt (vorläufiger Beschluss M9, 10.12.):
    /// Hat der Schalter Ablesen/Frei im Dreh einen Wert, gewinnt er (Ablesen → Text, Frei → Stichworte).
    /// Ohne Wert (`nil`, nicht umgeschaltet) gilt die Angabe am Teil.
    public static func gezeigt(amTeil: DrehAnzeige, schalter: DrehTextModus?) -> DrehAnzeige {
        switch schalter {
        case .some(.ablesen): return .text
        case .some(.frei): return .stichworte
        case .none: return amTeil
        }
    }

    /// Wie `gezeigt(amTeil:schalter:)` für einen Teil des Plans.
    public static func gezeigt(_ teil: Teil, schalter: DrehTextModus?) -> DrehAnzeige {
        gezeigt(amTeil: teil.imDrehZeigen, schalter: schalter)
    }

    /// Der Text, gegen den der Abgleich hört: die Sätze, wenn der Teil gesprochen und als Text gezeigt wird; sonst keiner.
    public static func abgleichText(_ teil: Teil, schalter: DrehTextModus?) -> [String] {
        wirdGesprochen(teil) && gezeigt(teil, schalter: schalter) == .text ? teil.text : []
    }
}
