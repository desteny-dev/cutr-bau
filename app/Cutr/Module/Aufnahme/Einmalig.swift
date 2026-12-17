import Foundation

/// Ein Wert, der genau einmal kommt, und ein Wartender, der auf ihn wartet (egal, wer zuerst da ist).
/// Ein zweites `setzen` wird übergangen. Für die Rückmeldungen der Kamera (Start und Ende der Aufnahme).
final class Einmalig<Wert: Sendable>: @unchecked Sendable {
    private let sperre = NSLock()
    private var wert: Wert?
    private var wartender: CheckedContinuation<Wert, Never>?

    func setzen(_ neu: Wert) {
        let zuWecken: CheckedContinuation<Wert, Never>? = sperre.withLock {
            if wert != nil { return nil }
            wert = neu
            let w = wartender
            wartender = nil
            return w
        }
        zuWecken?.resume(returning: neu)
    }

    func warten() async -> Wert {
        await withCheckedContinuation { (fortsetzung: CheckedContinuation<Wert, Never>) in
            let schonDa: Wert? = sperre.withLock {
                if let da = wert { return da }
                wartender = fortsetzung
                return nil
            }
            if let schonDa {
                fortsetzung.resume(returning: schonDa)
            }
        }
    }

    var schonGesetzt: Bool {
        sperre.withLock { wert != nil }
    }
}
