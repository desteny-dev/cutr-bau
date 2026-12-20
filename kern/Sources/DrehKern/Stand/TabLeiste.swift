import Foundation

// Auftrag G2 (A10): Regeln der Tab-Leiste. Jeder Tab hat seinen eigenen Navigations-Stapel; die Leiste steht auf allen Ebenen eines
// Tabs. Weg ist sie nur im Vollbild-Dreh (das deckt die ganze App zu) und solange die Tastatur offen ist (sie würde sonst auf der
// Tastatur schweben und den Hauptknopf der Seite verdecken). Ein Tipp auf den Tab, in dem man schon ist, führt zurück zu seiner
// Grundansicht. Die Seiten rechnen das nicht selbst.

public enum TabLeiste {
    /// Steht die Leiste unten? Auf jeder Ebene eines Tabs ja; nein im Vollbild-Dreh und bei offener Tastatur.
    public static func sichtbar(drehVollbild: Bool, tastaturOffen: Bool) -> Bool {
        !drehVollbild && !tastaturOffen
    }

    /// Was ein Tipp auf einen Tab der Leiste bewirkt.
    public enum Folge: Equatable, Sendable {
        /// Ein anderer Tab: dorthin wechseln (er behält seinen eigenen Weg).
        case wechseln
        /// Der gewählte Tab, tiefer als die Grundansicht: zurück zur Grundansicht des Tabs.
        case zurGrundansicht
        /// Der gewählte Tab, schon in der Grundansicht: nichts.
        case nichts
    }

    /// Ein Tipp auf einen Tab: `gewaehlt` = es ist der Tab, in dem man schon ist; `tiefe` = wie viele Seiten über der Grundansicht offen sind.
    public static func tipp(gewaehlt: Bool, tiefe: Int) -> Folge {
        guard gewaehlt else { return .wechseln }
        return tiefe > 0 ? .zurGrundansicht : .nichts
    }
}
