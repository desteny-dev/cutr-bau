import Foundation

/// Auftrag UE: Die Wache über das Abspielen. Der Spieler meldet regelmäßig die Uhr und die Stelle im Film; bewegt sich die Stelle zu
/// lange nicht, hängt er. Dann hält die App an, statt weiter „läuft“ zu zeigen. Die Wache kennt keine Uhr, sie bekommt sie gesagt.
public struct SpielWacht: Hashable, Sendable {
    /// So lange darf die Stelle stehen (der Film braucht beim Start etwas Zeit: Ton, Datei öffnen, an die Stelle springen).
    public static let fristMs = 6_000
    /// Mehr zählt eine einzelne Meldung nie: War die App selbst angehalten (Hintergrund, Haupt-Faden steht), ist das kein Hängen
    /// des Spielers.
    public static let hoechstensJeMeldungMs = 500

    private var uhrMs: Int
    private var positionMs: Int
    private var stehtMs = 0

    public init(uhrMs: Int, positionMs: Int) {
        self.uhrMs = uhrMs
        self.positionMs = positionMs
    }

    /// Die nächste Meldung; true = der Film steht seit `fristMs` an derselben Stelle.
    public mutating func haengt(uhrMs jetzt: Int, positionMs neu: Int) -> Bool {
        let vergangen = min(max(0, jetzt - uhrMs), Self.hoechstensJeMeldungMs)
        uhrMs = jetzt
        if neu != positionMs {
            positionMs = neu
            stehtMs = 0
            return false
        }
        stehtMs += vergangen
        return stehtMs >= Self.fristMs
    }
}

/// Ein kurzes Stück des Films, das einmal läuft; danach steht der Zeiger bei `danachMs`.
public struct SpielSpanne: Hashable, Sendable {
    public var vonMs: Int
    public var bisMs: Int
    public var danachMs: Int

    public init(vonMs: Int, bisMs: Int, danachMs: Int) {
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.danachMs = danachMs
    }
}
