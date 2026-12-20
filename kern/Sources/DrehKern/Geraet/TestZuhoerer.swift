import Foundation

/// Die Test-Fassung des Zuhörers (Auftrag VG1): liefert Wörter aus einer Liste, ohne Gerät und ohne Ton.
/// - `echtzeit: false` (Standard für Tests): alle Wörter kommen sofort, in der Reihenfolge der Liste.
/// - `echtzeit: true` (Simulator, Probe-Seite): ein Wort kommt, wenn seine Zeit (`bisMs`) seit `starten` um ist.
/// Der Strom endet erst bei `stoppen()`.
public actor TestZuhoerer: Zuhoerer {
    private let woerter: [Wort]
    private let echtzeit: Bool
    private var fortsetzung: AsyncStream<Wort>.Continuation?
    private var aufgabe: Task<Void, Never>?
    private var gestartet: String?
    private var geliefert: [Wort] = []

    /// Die Sprache, mit der zuletzt gestartet wurde (für Tests).
    public var letzteSprache: String? { gestartet }

    public init(woerter: [Wort], echtzeit: Bool = false) {
        self.woerter = woerter
        self.echtzeit = echtzeit
    }

    /// Liest die Wörter aus einem Transkript im Daten-Format (`beispiele/testkamera/transkript/`).
    public init(transkript daten: Data, echtzeit: Bool = false) throws {
        let transkript = try Kodierung.lesen(Transkript.self, aus: daten)
        self.init(woerter: transkript.woerter, echtzeit: echtzeit)
    }

    public func starten(sprache: String) throws -> AsyncStream<Wort> {
        if fortsetzung != nil { throw ZuhoererFehler.hoertSchon }
        gestartet = sprache
        geliefert = []
        let paar = AsyncStream.makeStream(of: Wort.self)
        fortsetzung = paar.continuation
        let liste = woerter
        let ausgabe = paar.continuation
        if echtzeit {
            aufgabe = Task {
                var vergangenMs = 0
                for wort in liste {
                    let warten = wort.bisMs - vergangenMs
                    if warten > 0 {
                        try? await Task.sleep(nanoseconds: UInt64(warten) * 1_000_000)
                    }
                    if Task.isCancelled { return }
                    vergangenMs = max(vergangenMs, wort.bisMs)
                    await self.merken(wort)
                    ausgabe.yield(wort)
                }
            }
        } else {
            for wort in liste {
                geliefert.append(wort)
                ausgabe.yield(wort)
            }
        }
        return paar.stream
    }

    private func merken(_ wort: Wort) {
        geliefert.append(wort)
    }

    /// Die Test-Fassung kennt nur endgültige Wörter: alles, was sie geliefert hat.
    public func endgueltigeWoerter() async -> [Wort]? { geliefert }

    public func stoppen() {
        aufgabe?.cancel()
        aufgabe = nil
        fortsetzung?.finish()
        fortsetzung = nil
    }
}
