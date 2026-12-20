import Foundation

// Auftrag E05: eine Leitung, mehrere Zuhörer.
//
// `Leitung.meldungen` darf nur einmal abgenommen werden. Die Seite „Geräte“ (`GeraeteKamera`, `GeraeteRegie`) und die Steuerung,
// die sie benutzt (`KameraSteuerung`, später im Dreh `KopplungsSteuerung`), hören aber beide zu. Der Verteiler nimmt die Meldungen
// einmal ab und gibt jedem Zweig eine Abschrift, in derselben Reihenfolge.
//
// Regeln:
// - Ein Zweig bekommt die Meldungen ab seinem Anlegen; frühere sieht er nicht.
// - Alles, was ein Zweig aufruft, geht an die eine Leitung darunter, auch `stoppen` (das hält die ganze Leitung an) und `bildSenden`.
// - `abhaengen` beendet nur den Strom dieses Zweigs; die Leitung und die anderen Zweige laufen weiter.

/// Verteilt die Meldungen einer Leitung an mehrere Zweige. Siehe Kopf der Datei.
public final class LeitungsVerteiler: @unchecked Sendable {
    private let innen: any Leitung
    private let schloss = NSLock()
    private var zweige: [Int: AsyncStream<LeitungsMeldung>.Continuation] = [:]
    private var zugestelltJeZweig: [Int: Int] = [:]
    private var verteiltZahl = 0
    private var naechsteNr = 0
    private var beendet = false
    private var aufgabe: Task<Void, Never>?

    public init(_ leitung: any Leitung) {
        innen = leitung
        let strom = leitung.meldungen
        aufgabe = Task { [weak self] in
            for await meldung in strom {
                guard let verteiler = self else { return }
                verteiler.verteilen(meldung)
            }
            self?.beenden()
        }
    }

    deinit {
        aufgabe?.cancel()
    }

    /// Ein neuer Zuhörer: eine `Leitung`, deren Meldungen eine Abschrift sind und deren Aufrufe an die Leitung darunter gehen.
    public func zweig() -> LeitungsZweig {
        let paar = AsyncStream.makeStream(of: LeitungsMeldung.self)
        schloss.lock()
        let nr = naechsteNr
        naechsteNr += 1
        let schonZu = beendet
        if !schonZu {
            zweige[nr] = paar.continuation
            zugestelltJeZweig[nr] = 0
        }
        schloss.unlock()
        if schonZu {
            paar.continuation.finish()
        } else {
            paar.continuation.onTermination = { [weak self] _ in self?.austragen(nr) }
        }
        return LeitungsZweig(verteiler: self, innen: innen, nr: nr, strom: paar.stream)
    }

    /// Wie viele Meldungen der Leitung schon verteilt sind (für Tests, die auf Ruhe warten).
    public func verteilt() -> Int {
        schloss.lock()
        defer { schloss.unlock() }
        return verteiltZahl
    }

    // MARK: - Innen

    func zugestellt(_ nr: Int) -> Int {
        schloss.lock()
        defer { schloss.unlock() }
        return zugestelltJeZweig[nr] ?? 0
    }

    func abhaengen(_ nr: Int) {
        schloss.lock()
        let fortsetzung = zweige.removeValue(forKey: nr)
        schloss.unlock()
        fortsetzung?.finish()
    }

    private func austragen(_ nr: Int) {
        schloss.lock()
        zweige.removeValue(forKey: nr)
        schloss.unlock()
    }

    private func verteilen(_ meldung: LeitungsMeldung) {
        schloss.lock()
        defer { schloss.unlock() }
        for (nr, fortsetzung) in zweige {
            fortsetzung.yield(meldung)
            zugestelltJeZweig[nr, default: 0] += 1
        }
        verteiltZahl += 1
    }

    private func beenden() {
        schloss.lock()
        beendet = true
        let alle = Array(zweige.values)
        zweige = [:]
        schloss.unlock()
        for fortsetzung in alle { fortsetzung.finish() }
    }
}

/// Ein Zweig des `LeitungsVerteiler`: eine eigene Abschrift der Meldungen, alle Aufrufe gehen an die Leitung darunter.
public final class LeitungsZweig: Leitung {
    private let verteiler: LeitungsVerteiler
    private let innen: any Leitung
    private let nr: Int
    public let meldungen: AsyncStream<LeitungsMeldung>

    init(verteiler: LeitungsVerteiler, innen: any Leitung, nr: Int, strom: AsyncStream<LeitungsMeldung>) {
        self.verteiler = verteiler
        self.innen = innen
        self.nr = nr
        self.meldungen = strom
    }

    public var eigeneId: Kennung { innen.eigeneId }

    /// Wie viele Meldungen dieser Zweig bekommen hat (für Tests, die auf Ruhe warten).
    public func zugestellt() -> Int { verteiler.zugestellt(nr) }

    /// Beendet den Strom dieses Zweigs (wer zuhört, hört auf). Die Leitung läuft weiter.
    public func abhaengen() { verteiler.abhaengen(nr) }

    public func anzeigen(name: String) async throws { try await innen.anzeigen(name: name) }
    public func suchen() async throws { try await innen.suchen() }
    public func stoppen() async { await innen.stoppen() }
    public func neuerCode() async throws -> KoppelCode { try await innen.neuerCode() }

    public func koppeln(mit gegenstelle: Gegenstelle, code: String, strecke: Strecke) async throws {
        try await innen.koppeln(mit: gegenstelle, code: code, strecke: strecke)
    }

    public func verbinden(mit gegenstelle: Gegenstelle, strecke: Strecke) async throws {
        try await innen.verbinden(mit: gegenstelle, strecke: strecke)
    }

    public func senden(_ nachricht: Nachricht, an gegenstelle: Gegenstelle, strecke: Strecke) async throws {
        try await innen.senden(nachricht, an: gegenstelle, strecke: strecke)
    }

    /// Ausdrücklich weitergereicht: Die Vorgabe des Protokolls lehnt jedes Bild ab (ohne diese Zeile gäbe es kein Live-Bild).
    public func bildSenden(_ nachricht: Nachricht, an gegenstelle: Gegenstelle) async -> Bool {
        await innen.bildSenden(nachricht, an: gegenstelle)
    }

    public func trennen(_ gegenstelle: Gegenstelle, strecke: Strecke) async { await innen.trennen(gegenstelle, strecke: strecke) }
    public func gekoppelte() async -> [Gegenstelle] { await innen.gekoppelte() }
    public func vergessen(_ gegenstelle: Gegenstelle) async { await innen.vergessen(gegenstelle) }
}
