import Foundation
import Security
import DrehKern

/// Auftrag 11: das Sitzungs-Token im Schlüsselbund des iPhones (nie in einer Datei).
/// Nur auf diesem Gerät, lesbar ab dem ersten Entsperren (der Abgleich läuft auch kurz im Hintergrund).
final class Sitzung: TokenAblage, @unchecked Sendable {
    private let dienst: String
    private let konto = "sitzung"

    init(dienst: String = "app.cutr.sitzung") {
        self.dienst = dienst
    }

    private var suche: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: dienst,
            kSecAttrAccount as String: konto,
        ]
    }

    func lesen() -> String? {
        var anfrage = suche
        anfrage[kSecReturnData as String] = true
        anfrage[kSecMatchLimit as String] = kSecMatchLimitOne
        var ergebnis: CFTypeRef?
        guard SecItemCopyMatching(anfrage as CFDictionary, &ergebnis) == errSecSuccess,
              let daten = ergebnis as? Data
        else { return nil }
        return String(data: daten, encoding: .utf8)
    }

    /// `nil` = abmelden: der Eintrag verschwindet.
    func schreiben(_ token: String?) {
        SecItemDelete(suche as CFDictionary)
        guard let token, !token.isEmpty else { return }
        var neu = suche
        neu[kSecValueData as String] = Data(token.utf8)
        neu[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(neu as CFDictionary, nil)
        if status != errSecSuccess { NSLog("%@", "CUTR_SITZUNG Schlüsselbund \(status)") }
    }
}
