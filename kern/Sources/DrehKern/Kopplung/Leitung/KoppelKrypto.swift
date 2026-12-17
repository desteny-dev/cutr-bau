import Foundation

// Bausteine des Koppelns, die der Kern nicht selbst rechnen kann (nur Foundation, kein CryptoKit):
// Zufall und Verschlüsselung kommen von außen. In der App: CryptoKit (`app/Cutr/Module/Kopplung/`).
// Im Kern-Test: `TestKrypto` (deterministisch, KEINE Sicherheit).

/// Zufall, Schlüssel-Austausch, Prüfsummen mit Schlüssel und verschlüsselte Pakete.
/// Die App-Fassung nimmt: P-256 (Schlüssel-Austausch), HMAC-SHA256, HKDF-SHA256, ChaCha20-Poly1305.
public protocol KoppelKrypto: Sendable {
    /// Zufällige Bytes aus der Zufallsquelle des Systems.
    func zufall(_ anzahl: Int) -> Data
    /// Ein frisches Schlüsselpaar für einen einzigen Koppel-Versuch (privat bleibt im Speicher).
    func schluesselpaar() -> (privat: Data, oeffentlich: Data)
    /// Gemeinsames Geheimnis aus dem eigenen privaten und dem fremden öffentlichen Schlüssel. Wirft bei ungültigem Schlüssel.
    func gemeinsam(privat: Data, fremderOeffentlicher: Data) throws -> Data
    /// Prüfsumme mit Schlüssel, 32 Bytes.
    func hmac(schluessel: Data, daten: Data) -> Data
    /// Schlüssel ableiten (HKDF) in der gewünschten Länge.
    func ableiten(geheim: Data, salz: Data, info: Data, laenge: Int) -> Data
    /// Verschlüsseln und beglaubigen. Der Zähler ergibt die einmalige Zahl des Pakets; Rückgabe = Chiffre samt Prüfwert.
    func versiegeln(schluessel: Data, zaehler: UInt64, zusatz: Data, klartext: Data) throws -> Data
    /// Gegenstück zu `versiegeln`. Wirft, wenn Schlüssel, Zähler, Zusatz oder Inhalt nicht stimmen.
    func oeffnen(schluessel: Data, zaehler: UInt64, zusatz: Data, chiffre: Data) throws -> Data
}

/// Fehler der Krypto-Bausteine (ohne Inhalte).
public enum KoppelKryptoFehler: Error, Hashable, Sendable {
    case schluesselUngueltig
    case oeffnenFehlgeschlagen
}

/// Vergleich ohne frühen Abbruch: Die Dauer verrät nicht, wo die Bytes zuerst abweichen.
enum KonstanteZeit {
    static func gleich(_ a: Data, _ b: Data) -> Bool {
        let x = Array(a)
        let y = Array(b)
        var unterschied = x.count ^ y.count
        let n = min(x.count, y.count)
        for i in 0..<n { unterschied |= Int(x[i] ^ y[i]) }
        return unterschied == 0
    }
}

/// Ein gespeicherter Schlüssel zu einem Gerät. Der Schlüssel erscheint nie in Texten (`description`).
public struct GespeicherteKopplung: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public let id: Kennung
    public var name: String
    /// 32 Byte, nur auf diesem Gerät.
    public let schluessel: Data

    public init(id: Kennung, name: String, schluessel: Data) {
        self.id = id
        self.name = name
        self.schluessel = schluessel
    }

    public var description: String { "Kopplung(\(name), Schlüssel verborgen)" }
    public var debugDescription: String { description }
}

/// Der Schlüsselbund: dort bleiben die Schlüssel. In der App der Schlüsselbund des Geräts (Keychain, nur dieses Gerät,
/// nicht in iCloud, nicht in Sicherungen); im Test `SpeicherBund`.
public protocol SchluesselBund: Sendable {
    func laden(fuer id: Kennung) -> GespeicherteKopplung?
    func speichern(_ kopplung: GespeicherteKopplung)
    func loeschen(fuer id: Kennung)
    func alle() -> [GespeicherteKopplung]
}

/// Ein Schlüsselbund im Speicher (Tests).
public final class SpeicherBund: SchluesselBund, @unchecked Sendable {
    private let schloss = NSLock()
    private var eintraege: [Kennung: GespeicherteKopplung] = [:]

    public init() {}

    private func sperren<T>(_ arbeit: () -> T) -> T {
        schloss.lock()
        defer { schloss.unlock() }
        return arbeit()
    }

    public func laden(fuer id: Kennung) -> GespeicherteKopplung? { sperren { eintraege[id] } }

    public func speichern(_ kopplung: GespeicherteKopplung) { sperren { eintraege[kopplung.id] = kopplung } }

    public func loeschen(fuer id: Kennung) { sperren { _ = eintraege.removeValue(forKey: id) } }

    public func alle() -> [GespeicherteKopplung] { sperren { eintraege.values.sorted { $0.id < $1.id } } }
}
