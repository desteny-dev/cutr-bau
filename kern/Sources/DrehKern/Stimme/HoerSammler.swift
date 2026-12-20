import Foundation

// Auftrag E02: Aus dem, was die Spracherkennung liefert, werden die Wörter des Kerns. Reine Rechnung ohne Speech-Framework,
// damit sie getestet werden kann. Die App (`EchterZuhoerer`) reicht jedes Ergebnis der Erkennung hierher.

/// Jedes Wort kommt genau einmal (Regel der Schnittstelle `Zuhoerer`): Die Erkennung schickt erst vorläufige Ergebnisse
/// (die sich ändern können), dann das endgültige. Aus einem vorläufigen Ergebnis geben wir alle Wörter bis auf das letzte
/// weiter (das letzte ist noch nicht sicher), aus einem endgültigen alle. Ein Wort, das vor dem Ende des zuletzt
/// weitergegebenen liegt, kam schon und wird übergangen.
public struct WortFilter: Sendable {
    /// So weit darf ein Wort vor dem letzten Ende beginnen und noch als neu gelten (ms).
    public static let toleranzMs = 30

    public private(set) var letztesBisMs = 0

    public init() {}

    public mutating func neu(_ woerter: [Wort], endgueltig: Bool) -> [Wort] {
        let kandidaten = endgueltig ? woerter : Array(woerter.dropLast())
        var aus: [Wort] = []
        for w in kandidaten where w.vonMs >= letztesBisMs - Self.toleranzMs {
            aus.append(w)
            letztesBisMs = max(letztesBisMs, w.bisMs)
        }
        return aus
    }
}

/// Sammelt, was die Erkennung liefert: die Wörter für die Anzeige gleich (`neu`, wie `WortFilter`) und die **endgültigen**
/// Wörter für das Transkript (`endgueltigeWoerter`). Vorläufige Wörter können sich ändern, das Transkript soll nur
/// endgültige enthalten (E02). Gleiche Zeit, gleiche Regel wie der Filter: jedes Wort einmal, in der Reihenfolge seiner Zeit.
public struct HoerSammler: Sendable {
    private var anzeige = WortFilter()
    private var fertig = WortFilter()
    /// Alle Wörter aus endgültigen Ergebnissen, in der Reihenfolge ihrer Zeit.
    public private(set) var endgueltigeWoerter: [Wort] = []

    public init() {}

    /// Ein Ergebnis der Erkennung. Gibt die Wörter zurück, die für die Anzeige neu sind.
    public mutating func neu(_ woerter: [Wort], endgueltig: Bool) -> [Wort] {
        let frisch = anzeige.neu(woerter, endgueltig: endgueltig)
        if endgueltig {
            endgueltigeWoerter += fertig.neu(woerter, endgueltig: true)
        }
        return frisch
    }
}
