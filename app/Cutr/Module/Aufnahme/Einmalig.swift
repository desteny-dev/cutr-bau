import Foundation

/// Ein Wert, der genau einmal kommt, und alle, die auf ihn warten (egal, wer zuerst da ist).
/// Ein zweites `setzen` wird übergangen. Für die Rückmeldungen der Kamera (Start und Ende der Aufnahme).
final class Einmalig<Wert: Sendable>: @unchecked Sendable {
    private let sperre = NSLock()
    private var wert: Wert?
    private var wartende: [CheckedContinuation<Wert, Never>] = []

    func setzen(_ neu: Wert) {
        let zuWecken: [CheckedContinuation<Wert, Never>] = sperre.withLock {
            if wert != nil { return [] }
            wert = neu
            let w = wartende
            wartende = []
            return w
        }
        for w in zuWecken { w.resume(returning: neu) }
    }

    func warten() async -> Wert {
        await withCheckedContinuation { (fortsetzung: CheckedContinuation<Wert, Never>) in
            let schonDa: Wert? = sperre.withLock {
                if let da = wert { return da }
                wartende.append(fortsetzung)
                return nil
            }
            if let schonDa {
                fortsetzung.resume(returning: schonDa)
            }
        }
    }

    /// Wartet höchstens so lange; nil, wenn der Wert bis dahin nicht kam.
    func warten(hoechstensMs ms: Int) async -> Wert? {
        let ergebnis = Einmalig<Antwort<Wert>>()
        let warter = Task { ergebnis.setzen(.da(await self.warten())) }
        let frist = Task {
            try? await Task.sleep(for: .milliseconds(ms))
            ergebnis.setzen(.zeitUm)
        }
        let antwort = await ergebnis.warten()
        frist.cancel()
        _ = warter
        switch antwort {
        case .da(let wert): return wert
        case .zeitUm: return nil
        }
    }

    var schonGesetzt: Bool {
        sperre.withLock { wert != nil }
    }
}

/// Antwort eines Wartens mit Frist.
enum Antwort<Wert: Sendable>: Sendable {
    case da(Wert)
    case zeitUm
}

/// Führt eine Arbeit aus, wartet aber höchstens `ms` auf sie. false = nicht rechtzeitig fertig (sie wird dann abgebrochen).
///
/// Ursache dafür (24.12.): Start und Stopp warteten ohne Frist auf Kamera und Spracherkennung. Antwortete eine davon nicht oder
/// spät, blieben alle Knöpfe tot, obwohl das Live-Bild weiterlief. Regel: Nichts, worauf ein Knopf wartet, wartet ohne Frist.
@discardableResult
func mitFrist(_ ms: Int, _ arbeit: @escaping @Sendable () async -> Void) async -> Bool {
    let fertig = Einmalig<Bool>()
    let lauf = Task {
        await arbeit()
        fertig.setzen(true)
    }
    let frist = Task {
        try? await Task.sleep(for: .milliseconds(ms))
        fertig.setzen(false)
    }
    let rechtzeitig = await fertig.warten()
    frist.cancel()
    if !rechtzeitig { lauf.cancel() }
    return rechtzeitig
}
