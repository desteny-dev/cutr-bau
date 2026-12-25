import Foundation

/// Nachtrag DN: Wie viel rechnet die App je Schritt einer Geste? Bilder je Sekunde (`BildMessung`) sagen auf einem Rechner ohne
/// Grafikkarte wenig über das iPhone, die eigene Rechenzeit am Haupt-Faden schon. Die Zeiten gibt der Test herein; hier stehen nur die
/// Rechnung und die Grenzen.
public struct SchrittMessung: Hashable, Sendable {
    /// Bei 120 Bildern je Sekunde sind je Bild 8,3 ms Zeit. Im Mittel darf die Timeline die Hälfte davon brauchen, im schlechtesten
    /// Zehntel fast alles.
    public static let mittelHoechstensMs = 4.0
    public static let zehntelHoechstensMs = 8.0

    /// So oft länger als das iPhone braucht der Rechner für dieselbe Arbeit; alle Zeiten werden dadurch geteilt.
    public let langsamer: Double
    /// Die Rechenzeit jedes Schritts, wie gemessen.
    public private(set) var schritteMs: [Double] = []

    public init(langsamer: Double = 1) {
        self.langsamer = langsamer.isFinite && langsamer > 0 ? langsamer : 1
    }

    public mutating func schritt(ms: Double) {
        schritteMs.append(max(0, ms))
    }

    /// Wie oft länger ein Rechner braucht: die mittlere (nicht die durchschnittliche) von mehreren Proben derselben Aufgabe, geteilt
    /// durch die Zeit am iPhone. So verfälscht eine gestörte Probe nichts.
    public static func langsamer(proben: [Double], iPhoneMs: Double) -> Double {
        guard !proben.isEmpty, iPhoneMs > 0 else { return 1 }
        return proben.sorted()[proben.count / 2] / iPhoneMs
    }

    /// Umgerechnet auf das iPhone.
    public var mittelMs: Double { Self.schnitt(schritteMs) / langsamer }

    /// Der Durchschnitt des langsamsten Zehntels (mindestens ein Schritt), umgerechnet auf das iPhone.
    public var zehntelMs: Double {
        let anzahl = max(1, schritteMs.count / 10)
        return Self.schnitt(Array(schritteMs.sorted(by: >).prefix(anzahl))) / langsamer
    }

    /// Hält beide Grenzen ein. Ohne einen Schritt ist nichts bewiesen.
    public var haelt: Bool {
        !schritteMs.isEmpty && mittelMs <= Self.mittelHoechstensMs && zehntelMs <= Self.zehntelHoechstensMs
    }

    private static func schnitt(_ zeiten: [Double]) -> Double {
        zeiten.isEmpty ? 0 : zeiten.reduce(0, +) / Double(zeiten.count)
    }
}
