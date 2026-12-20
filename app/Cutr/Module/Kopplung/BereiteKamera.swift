import Foundation
import DrehKern

/// Auftrag E07: die Kamera des Kamera-iPhones im Dreh mit der Regie. Die echte Kamera nimmt erst auf, wenn sie bereitgemacht ist
/// (Erlaubnis, Format, Sitzung: `EchteKamera.bereitmachen`); ohne das wirft `starten` „keine Kamera“. Die Hülle macht sie beim
/// Start der Rolle bereit (`vorbereiten`) und, falls das noch nicht ging (Erlaubnis erst jetzt gegeben, Sitzung unterbrochen),
/// noch einmal vor dem ersten `starten`. Ein Fehler dabei geht als Fehler des Starts an die Regie („B nimmt nicht auf“).
actor BereiteKamera: Kamera {
    private let innen: any Kamera
    private let bereitmachen: @Sendable () async throws -> Void
    private var bereit = false

    init(innen: any Kamera, bereitmachen: @escaping @Sendable () async throws -> Void) {
        self.innen = innen
        self.bereitmachen = bereitmachen
    }

    /// Beim Start der Rolle: Erlaubnis fragen und die Sitzung starten. Geht es nicht, versucht es der erste Start noch einmal.
    func vorbereiten() async {
        guard !bereit else { return }
        do {
            try await bereitmachen()
            bereit = true
        } catch {
            bereit = false
        }
    }

    func format() async -> KameraFormat { await innen.format() }

    func starten(dateiname: String) async throws {
        if !bereit {
            try await bereitmachen()
            bereit = true
        }
        try await innen.starten(dateiname: dateiname)
    }

    func stoppen() async throws -> KameraClip { try await innen.stoppen() }

    func zustand() async -> KameraZustand { await innen.zustand() }

    func abbrueche() async -> AsyncStream<KameraAbbruch> { await innen.abbrueche() }
}
