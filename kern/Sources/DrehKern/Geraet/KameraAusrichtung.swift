import Foundation

// Auftrag G1 (A2): Wie Vorschau und Aufnahme gedreht werden. Das iPhone meldet seine Lage als Winkel
// (`AVCaptureDevice.RotationCoordinator`: 0, 90, 180, 270 Grad, im Uhrzeigersinn). Die Aufnahme folgt dem Gerät, solange es
// zum Format des Videos passt; das Format entscheidet (hoch oder quer, `AufnahmeVorgabe.lage`). Passt die Haltung nicht,
// bleibt die Lage des Formats und ein Satz sagt, wie das iPhone zu halten ist. Die Vorschau zeigt immer, was aufgenommen
// wird: Passt die Haltung, steht sie waagrecht zum Horizont; sonst liegt sie wie die Datei. Die Regel steht nur hier.

public enum KameraAusrichtung {
    /// Der Winkel auf das nächste Vielfache von 90 Grad gerundet, im Bereich 0 … 270.
    public static func einrasten(_ grad: Double) -> Int {
        guard grad.isFinite else { return 0 }
        let viertel = Int((grad / 90).rounded())
        let rest = (viertel % 4 + 4) % 4
        return rest * 90
    }

    /// In welcher Lage ein Bild mit diesem Drehwinkel steht: 90 und 270 Grad hoch, 0 und 180 Grad quer.
    public static func lage(winkel: Double) -> KameraLage {
        let w = einrasten(winkel)
        return w == 90 || w == 270 ? .hoch : .quer
    }

    /// Passt die Haltung des Geräts (`geraetWinkel`) zur Lage des Formats?
    public static func passt(lage: KameraLage, geraetWinkel: Double) -> Bool {
        Self.lage(winkel: geraetWinkel) == lage
    }

    /// Der Winkel für die Aufnahme (`videoRotationAngle` der Film-Verbindung), gelesen kurz vor dem Start.
    /// - Ohne Winkel des Geräts: der feste Winkel der Lage (`AufnahmeVorgabe.drehungGrad`).
    /// - Passt die Haltung zur Lage: der Winkel des Geräts (auch 180 und 270 Grad: das Bild steht nie auf dem Kopf).
    /// - Sonst: der feste Winkel der Lage (das Format entscheidet).
    public static func aufnahmeWinkel(lage: KameraLage, geraetWinkel: Double?) -> Int {
        let fest = AufnahmeVorgabe(lage: lage).drehungGrad
        guard let geraetWinkel else { return fest }
        return passt(lage: lage, geraetWinkel: geraetWinkel) ? einrasten(geraetWinkel) : fest
    }

    /// Der Winkel für die Vorschau (`videoRotationAngle` der Verbindung zur Vorschau-Ebene). `geraetWinkel` ist der Winkel des
    /// Geräts für die Aufnahme, `vorschauGeraetWinkel` der für die Vorschau (beide vom RotationCoordinator).
    /// - Passt die Haltung zur Lage: der Winkel des Geräts für die Vorschau (das Bild steht waagrecht).
    /// - Sonst oder ohne Winkel: der feste Winkel der Lage, so wie die Datei wird.
    public static func vorschauWinkel(lage: KameraLage, geraetWinkel: Double?, vorschauGeraetWinkel: Double?) -> Int {
        let fest = AufnahmeVorgabe(lage: lage).drehungGrad
        guard let geraetWinkel, let vorschauGeraetWinkel, passt(lage: lage, geraetWinkel: geraetWinkel) else { return fest }
        return einrasten(vorschauGeraetWinkel)
    }

    /// Der Satz, wenn die Haltung nicht zum Format passt; nil, wenn sie passt oder der Winkel fehlt.
    public static func hinweis(lage: KameraLage, geraetWinkel: Double?) -> String? {
        guard let geraetWinkel, !passt(lage: lage, geraetWinkel: geraetWinkel) else { return nil }
        switch lage {
        case .quer: return AusrichtungSaetze.querHalten
        case .hoch: return AusrichtungSaetze.hochHalten
        }
    }
}

public enum AusrichtungSaetze {
    public static let querHalten = "Das Video ist quer: iPhone quer halten"
    public static let hochHalten = "Das Video ist hochkant: iPhone aufrecht halten"
}
