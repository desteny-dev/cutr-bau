import Foundation

/// Auftrag DN: Wann die Vorschaubilder der Takes (Timeline und Take-Liste) neu gelesen werden. Ein Bild braucht zwei Dinge: den Take
/// (er steht in den Ereignissen, sobald der Stopp getippt ist) und die fertige Datei (die Kamera meldet sie danach). Was zuletzt
/// kommt, löst das Lesen aus; die Reihenfolge ist egal, und ohne Neues wird nie gelesen.
public struct BildSuche: Hashable, Sendable {
    private var gelesen: [Kennung: Take]?
    private var neueDatei = false

    public init() {}

    /// Die Kamera hat eine Datei fertig, und ihr Eintrag steht in der Ablage.
    public mutating func dateiFertig() { neueDatei = true }

    /// Ist jetzt zu lesen? Ja, wenn sich seit dem letzten Lesen ein Take geändert hat oder eine Datei fertig wurde.
    public mutating func beginnt(_ takes: [Kennung: Take]) -> Bool {
        guard neueDatei || takes != gelesen else { return false }
        gelesen = takes
        neueDatei = false
        return true
    }
}
