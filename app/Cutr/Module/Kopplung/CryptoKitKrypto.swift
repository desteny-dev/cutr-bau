import CryptoKit
import Foundation
import Security
import DrehKern

/// Die echte Krypto der Kopplung (Auftrag VG2), nur mit den Bausteinen des Systems (CryptoKit, Security):
/// P-256 für den Schlüssel-Austausch · HMAC-SHA256 für Beweise · HKDF-SHA256 für abgeleitete Schlüssel ·
/// ChaCha20-Poly1305 für die Pakete. Nichts davon ist selbst gebaut; der Kern (`LeitungsMotor`) setzt sie nur zusammen.
struct CryptoKitKrypto: KoppelKrypto {
    init() {}

    func zufall(_ anzahl: Int) -> Data {
        guard anzahl > 0 else { return Data() }
        var bytes = [UInt8](repeating: 0, count: anzahl)
        let status = SecRandomCopyBytes(kSecRandomDefault, anzahl, &bytes)
        if status != errSecSuccess {
            // Das System liefert immer Zufall; geschieht es doch nicht, lieber anhalten als mit leerem Zufall koppeln.
            fatalError("SecRandomCopyBytes fehlgeschlagen")
        }
        return Data(bytes)
    }

    func schluesselpaar() -> (privat: Data, oeffentlich: Data) {
        let privat = P256.KeyAgreement.PrivateKey()
        return (privat.rawRepresentation, privat.publicKey.rawRepresentation)
    }

    func gemeinsam(privat: Data, fremderOeffentlicher: Data) throws -> Data {
        do {
            let eigener = try P256.KeyAgreement.PrivateKey(rawRepresentation: privat)
            let fremder = try P256.KeyAgreement.PublicKey(rawRepresentation: fremderOeffentlicher)
            let geheim = try eigener.sharedSecretFromKeyAgreement(with: fremder)
            return geheim.withUnsafeBytes { Data($0) }
        } catch {
            throw KoppelKryptoFehler.schluesselUngueltig
        }
    }

    func hmac(schluessel: Data, daten: Data) -> Data {
        let code = HMAC<SHA256>.authenticationCode(for: daten, using: SymmetricKey(data: schluessel))
        return Data(code)
    }

    func ableiten(geheim: Data, salz: Data, info: Data, laenge: Int) -> Data {
        let schluessel = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: geheim), salt: salz, info: info, outputByteCount: laenge)
        return schluessel.withUnsafeBytes { Data($0) }
    }

    func versiegeln(schluessel: Data, zaehler: UInt64, zusatz: Data, klartext: Data) throws -> Data {
        do {
            let einmalig = try ChaChaPoly.Nonce(data: Self.einmaligeZahl(zaehler))
            let kiste = try ChaChaPoly.seal(klartext, using: SymmetricKey(data: schluessel), nonce: einmalig,
                                            authenticating: zusatz)
            var chiffre = Data(kiste.ciphertext)
            chiffre.append(Data(kiste.tag))
            return chiffre
        } catch {
            throw KoppelKryptoFehler.schluesselUngueltig
        }
    }

    func oeffnen(schluessel: Data, zaehler: UInt64, zusatz: Data, chiffre: Data) throws -> Data {
        let bytes = Data(chiffre)
        guard bytes.count >= 16 else { throw KoppelKryptoFehler.oeffnenFehlgeschlagen }
        let ende = bytes.count - 16
        let inhalt = Data(bytes.prefix(ende))
        let marke = Data(bytes.suffix(16))
        do {
            let einmalig = try ChaChaPoly.Nonce(data: Self.einmaligeZahl(zaehler))
            let kiste = try ChaChaPoly.SealedBox(nonce: einmalig, ciphertext: inhalt, tag: marke)
            return try ChaChaPoly.open(kiste, using: SymmetricKey(data: schluessel), authenticating: zusatz)
        } catch {
            throw KoppelKryptoFehler.oeffnenFehlgeschlagen
        }
    }

    /// Die 12-Byte-Zahl, die nur einmal je Schlüssel vorkommen darf: 4 Nullen und der Zähler (8 Byte).
    /// Je Richtung und Verbindung gibt es einen eigenen Schlüssel (Kern), der Zähler wiederholt sich darin nie.
    static func einmaligeZahl(_ zaehler: UInt64) -> Data {
        var bytes = [UInt8](repeating: 0, count: 12)
        for i in 0..<8 {
            bytes[11 - i] = UInt8((zaehler >> UInt64(i * 8)) & 0xFF)
        }
        return Data(bytes)
    }
}
