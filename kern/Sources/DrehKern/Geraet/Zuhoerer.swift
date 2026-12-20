import Foundation

// Auftrag VG1: die Schnittstelle zur Spracherkennung des Geräts. Die echte Fassung (`EchterZuhoerer`, Spracherkennung
// auf dem Gerät) steht in der App, die Test-Fassung (`TestZuhoerer`) hier im Kern.
// Das gehörte Wort ist `Wort` (Modell/Transkript.swift): Text und Zeit ms ab Clip-Start.

/// Fehler beim Starten des Zuhörens.
public enum ZuhoererFehler: Error, Hashable, Sendable {
    /// Es hört schon jemand zu.
    case hoertSchon
    /// Die Sprache gibt es auf dem Gerät nicht (oder ihr Sprachpaket fehlt).
    case spracheFehlt(String)
    /// Keine Erlaubnis (Mikrofon oder Spracherkennung).
    case keineErlaubnis
    /// Sonstiges, mit einem Satz.
    case sonstiges(String)
}

/// Hört der Stimme zu und liefert die Wörter.
/// - `starten(sprache:)`: beginnt das Zuhören (Sprache wie `en`) und gibt den Strom der Wörter zurück. Zeit 0 ist der Anfang
///   des Tons, den der Zuhörer bekommt (bei der Aufnahme: der Anfang des Clips). Ein Wort kommt, sobald es sicher erkannt ist,
///   in der Reihenfolge seiner Zeit; jedes Wort kommt genau einmal.
/// - `stoppen()`: beendet das Zuhören. Der Strom endet, nachdem das Letzte, was schon gehört wurde, geliefert ist.
/// - `endgueltigeWoerter()` (E02): alle Wörter des letzten Zuhörens, die die Erkennung endgültig gemeldet hat, in der Reihenfolge
///   ihrer Zeit; nach `stoppen()` aufrufen. nil = diese Fassung unterscheidet nicht (dann gilt, was der Strom lieferte).
/// - `vorbereiten(sprache:)` (G1): alles Langsame (Erlaubnis, Sprachpaket, Erkenner) schon beim Öffnen der Seite, damit
///   `starten` sofort geht (`ErkennungsSchritt.wann`). Ohne Aufruf bereitet `starten` selbst vor. Fehler hier sind nicht
///   schlimm: `starten` meldet sie dann.
public protocol Zuhoerer: Sendable {
    func starten(sprache: String) async throws -> AsyncStream<Wort>
    func stoppen() async
    func endgueltigeWoerter() async -> [Wort]?
    func vorbereiten(sprache: String) async
}

extension Zuhoerer {
    public func endgueltigeWoerter() async -> [Wort]? { nil }
    public func vorbereiten(sprache: String) async {}
}
