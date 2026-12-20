import Foundation

// Auftrag E06: Was die Seite „Schneiden“ zeigt (erste Fassung: den Rohschnitt als einen Film ansehen). Alle Wörter und Zahlen
// kommen von hier; die Seite zeichnet nur und hält den Spieler.

/// Wie weit der Film zu sehen ist.
public enum SchneidenZustand: Hashable, Sendable {
    /// Es gibt noch kein Stück (nichts gedreht oder kein Take, der gilt).
    case leer
    /// Es gibt Stücke, aber bei einigen liegt die Aufnahme nicht auf diesem iPhone.
    case luecken
    /// Alles ist zu sehen.
    case bereit
}

public struct SchneidenInhalt: Hashable, Sendable {
    public var zustand: SchneidenZustand
    /// Die Länge des Films, „0:38“.
    public var dauerText: String
    /// „3 Szenen“.
    public var szenenText: String
    /// Wenn Aufnahmen fehlen: „Bei 2 Szenen liegt die Aufnahme nicht auf diesem iPhone.“; sonst `nil`.
    public var hinweis: String?
    /// Der Film läuft nur, wenn mindestens ein Stück ein Bild hat.
    public var spielbar: Bool

    /// Das Wort in der Mitte, wenn es nichts zu sehen gibt.
    public static let leerWort = "Noch nichts zum Ansehen"
    /// Das Wort auf dem schwarzen Stück, dessen Aufnahme fehlt.
    public static let fehltWort = "Aufnahme fehlt"

    public static func von(film: Film) -> SchneidenInhalt {
        let anzahl = film.stuecke.count
        let fehlend = film.fehlende.count
        let zustand: SchneidenZustand = film.istLeer ? .leer : (fehlend > 0 ? .luecken : .bereit)
        return SchneidenInhalt(
            zustand: zustand,
            dauerText: DauerText.uhr(ms: film.dauerMs),
            szenenText: szenen(anzahl),
            hinweis: (zustand == .luecken) ? hinweisText(fehlend) : nil,
            spielbar: !film.istLeer && fehlend < anzahl)
    }

    static func szenen(_ n: Int) -> String {
        n == 1 ? "1 Szene" : String(n) + " Szenen"
    }

    static func hinweisText(_ fehlend: Int) -> String {
        (fehlend == 1 ? "Bei 1 Szene liegt" : "Bei " + String(fehlend) + " Szenen liegt")
            + " die Aufnahme nicht auf diesem iPhone."
    }
}
