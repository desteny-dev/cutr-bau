import Foundation

// Auftrag G2 (A13): Die Probe-Seite sagt, wozu sie da ist, und jeder Schalter hat einen Namen, den man versteht.
// Seit G1M ist die Probe dieselbe Dreh-Seite wie der Dreh (G1): Die Erklärung steht vor dem Start über den Knöpfen
// (`vorDemStart`), Sprache und Weg stehen mit ihren Fragen im Menü „Optionen“, Teil „Probe“; Art und Schrift wählt man
// dort im Teil „Text“ wie im Dreh (`artFrage` und `schriftFrage` zeigt die Dreh-Seite darum nicht).
// Sie ist hinter dem Schalter „Probe-Seite zeigen“ in den iOS-Einstellungen (`ProbeEinstieg`), nicht in der App selbst.
// Die Seite zeichnet nur; alle Wörter stehen hier.

public enum ProbeSeitenText {
    /// Der Titel der Seite.
    public static let titel = "Stimme messen"

    /// Wozu die Seite da ist (zwei Sätze, vor den Schaltern).
    public static let erklaerung =
        "Hier misst du, wie gut Cutr deine Stimme versteht, damit es Takes später von selbst erkennt. "
        + "Du sprichst ein paar Minuten, Cutr hört mit und schreibt die Messung in eine Datei auf diesem iPhone."

    /// Die Fragen über den Schaltern.
    public static let artFrage = "Was sprichst du?"
    public static let spracheFrage = "In welcher Sprache?"
    public static let wegFrage = "Woher kommt der Ton für die Erkennung?"
    public static let schriftFrage = "Schriftgröße des Texts"

    /// Name der beiden Wege zum Ton (`A`, `B`): A hört dem Ton der Kamera-Aufnahme zu, B nimmt mit einem eigenen Mikrofon auf.
    public static func wegName(_ roh: String) -> String {
        switch roh {
        case "A": return "Kamera"
        case "B": return "Mikrofon"
        default: return roh
        }
    }

    /// Ein Satz unter dem Weg: was der Unterschied ist.
    public static let wegZeile = "Die Messung zeigt, welcher Weg die Wörter genauer trifft."

    /// G1M: Der Satz über den Knöpfen vor dem Start der Probe: eine Meldung des Ablaufs, sonst die Erklärung.
    public static func vorDemStart(meldung: String) -> String {
        meldung.isEmpty ? erklaerung : meldung
    }
}
