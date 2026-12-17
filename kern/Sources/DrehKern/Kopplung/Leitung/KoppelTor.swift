import Foundation

/// Die Regeln für den Kopplungs-Code auf der Regie, an genau einer Stelle:
/// 6 Ziffern · gilt 2 Minuten · nur einmal brauchbar · nach 5 falschen Versuchen gesperrt (bis ein neuer Code verlangt wird).
/// Alle Versuche laufen über `versuch`, atomar: Auch bei vielen gleichzeitigen Verbindungen werden höchstens
/// 5 falsche Codes geprüft.
public final class KoppelTor: @unchecked Sendable {
    /// Der Code gilt 2 Minuten.
    public static let gueltigMs = 120_000
    /// Nach so vielen falschen Versuchen ist die Regie gesperrt.
    public static let versucheMax = 5

    /// Antwort auf einen Versuch.
    public enum Ergebnis: Equatable, Sendable {
        case richtig
        case falsch
        /// Dieser Versuch war der fünfte falsche: ab jetzt gesperrt.
        case jetztGesperrt
        case gesperrt
        case abgelaufen
        case keinCode

        /// Die Ablehnung, die die Gegenseite sieht (nil bei `.richtig`).
        public var ablehnung: KoppelAblehnung? {
            switch self {
            case .richtig: return nil
            case .falsch, .jetztGesperrt: return .falsch
            case .gesperrt: return .gesperrt
            case .abgelaufen: return .abgelaufen
            case .keinCode: return .keinCode
            }
        }
    }

    /// Zustand fürs Anzeigen auf der Regie.
    public enum Stand: Equatable, Sendable {
        case keinCode
        case gueltig(restMs: Int)
        case abgelaufen
        case gesperrt
    }

    private let krypto: any KoppelKrypto
    private let jetztMs: @Sendable () -> Int
    private let schloss = NSLock()
    private var code: String?
    private var bisMs = 0
    private var falsche = 0
    private var gesperrt = false

    public init(krypto: any KoppelKrypto, jetztMs: @escaping @Sendable () -> Int) {
        self.krypto = krypto
        self.jetztMs = jetztMs
    }

    private func sperren<T>(_ arbeit: () -> T) -> T {
        schloss.lock()
        defer { schloss.unlock() }
        return arbeit()
    }

    /// Ein neuer Code. Ein alter Code gilt nicht mehr, ein gesperrtes Tor wird frei, die Zählung beginnt von vorn.
    public func neuerCode() -> KoppelCode {
        let ziffern = Self.ziffernAusZufall(krypto)
        return sperren {
            let bis = jetztMs() + Self.gueltigMs
            code = ziffern
            bisMs = bis
            falsche = 0
            gesperrt = false
            return KoppelCode(ziffern: ziffern, gueltigBisMs: bis)
        }
    }

    /// Wie das Tor jetzt dasteht.
    public func stand() -> Stand {
        sperren {
            if gesperrt { return .gesperrt }
            guard code != nil else { return bisMs > 0 ? .abgelaufen : .keinCode }
            let rest = bisMs - jetztMs()
            return rest > 0 ? .gueltig(restMs: rest) : .abgelaufen
        }
    }

    /// Wie viele falsche Versuche seit dem letzten neuen Code.
    public var falscheVersuche: Int { sperren { falsche } }

    /// Kann jetzt überhaupt jemand koppeln? (Nur Auskunft, zählt nicht als Versuch.)
    public func bereit() -> Ergebnis {
        sperren {
            if gesperrt { return .gesperrt }
            guard code != nil else { return bisMs > 0 ? .abgelaufen : .keinCode }
            return jetztMs() < bisMs ? .richtig : .abgelaufen
        }
    }

    /// Ein Versuch. `pruefer` bekommt den gültigen Code und sagt, ob der Beweis der Gegenseite dazu passt.
    /// Der Code geht nie hinaus; der Prüfer rechnet nur den erwarteten Beweis aus und vergleicht.
    /// Richtig: der Code ist verbraucht (gilt nur einmal). Falsch: zählt; beim 5. falschen ist das Tor zu.
    public func versuch(_ pruefer: (String) -> Bool) -> Ergebnis {
        sperren {
            if gesperrt { return .gesperrt }
            guard let aktuell = code else { return bisMs > 0 ? .abgelaufen : .keinCode }
            if jetztMs() >= bisMs {
                code = nil
                return .abgelaufen
            }
            if pruefer(aktuell) {
                code = nil
                return .richtig
            }
            falsche += 1
            if falsche >= Self.versucheMax {
                gesperrt = true
                code = nil
                return .jetztGesperrt
            }
            return .falsch
        }
    }

    /// 6 Ziffern, gleichmäßig verteilt (Werte oberhalb des größten vollen Vielfachen von 1 000 000 werden verworfen).
    static func ziffernAusZufall(_ krypto: any KoppelKrypto) -> String {
        let grenze: UInt64 = 4_294_000_000
        while true {
            let bytes = Array(krypto.zufall(4))
            guard bytes.count == 4 else { continue }
            var wert: UInt64 = 0
            for b in bytes { wert = wert << 8 | UInt64(b) }
            if wert >= grenze { continue }
            let text = String(wert % 1_000_000)
            return String(repeating: "0", count: 6 - text.count) + text
        }
    }
}
