import Foundation

/// Das Zeichen für das Bildformat (Auftrag D8, Punkt 4): die Form und das Wort dazu. Die Oberfläche zeichnet nur
/// (`BildformatZeichen`); welche Form zu hoch, quer und quadratisch gehört, steht hier.
public enum BildformatForm {
    /// Breite durch Höhe der Form: hoch 9:16 (schmal), quer 16:9 (breit), quadratisch 1.
    public static func verhaeltnis(_ bildformat: Bildformat) -> Double {
        switch bildformat {
        case .hoch: return 9.0 / 16.0
        case .quer: return 16.0 / 9.0
        case .quadratisch: return 1.0
        }
    }

    /// Das Wort zum Zeichen (für Vorlesen): „Hochformat“, „Querformat“, „Quadrat“.
    public static func wort(_ bildformat: Bildformat) -> String {
        switch bildformat {
        case .hoch: return "Hochformat"
        case .quer: return "Querformat"
        case .quadratisch: return "Quadrat"
        }
    }
}
