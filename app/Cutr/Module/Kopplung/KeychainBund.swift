import Foundation
import Security
import DrehKern

/// Der Schlüsselbund der Kopplung im Schlüsselbund des iPhones (Auftrag VG2).
/// Der 32-Byte-Schlüssel eines gekoppelten Geräts liegt nur dort: nur auf diesem Gerät (nicht in iCloud, nicht in
/// Sicherungen auf ein anderes Gerät), lesbar ab dem ersten Entsperren (die Kamera findet die Regie auch bei gesperrtem Bildschirm).
/// Weder Schlüssel noch Inhalt erscheinen je in einem Text oder Log; ein Fehler meldet nur die Nummer des Systems.
final class KeychainBund: SchluesselBund, @unchecked Sendable {
    private let dienst: String

    /// `dienst` trennt die Einträge (Tests nehmen einen eigenen).
    init(dienst: String = "app.cutr.kopplung") {
        self.dienst = dienst
    }

    /// Was im Schlüsselbund liegt: Name und Schlüssel (der Eintrag selbst heißt nach der Kennung).
    private struct Inhalt: Codable {
        var name: String
        var schluessel: Data
    }

    private func suche(_ id: Kennung?) -> [String: Any] {
        var anfrage: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: dienst,
            kSecAttrSynchronizable as String: false,
        ]
        if let id { anfrage[kSecAttrAccount as String] = id.text }
        return anfrage
    }

    func laden(fuer id: Kennung) -> GespeicherteKopplung? {
        var anfrage = suche(id)
        anfrage[kSecReturnData as String] = true
        anfrage[kSecMatchLimit as String] = kSecMatchLimitOne
        var ergebnis: CFTypeRef?
        guard SecItemCopyMatching(anfrage as CFDictionary, &ergebnis) == errSecSuccess,
              let daten = ergebnis as? Data,
              let inhalt = try? JSONDecoder().decode(Inhalt.self, from: daten)
        else { return nil }
        return GespeicherteKopplung(id: id, name: inhalt.name, schluessel: inhalt.schluessel)
    }

    func speichern(_ kopplung: GespeicherteKopplung) {
        loeschen(fuer: kopplung.id)
        guard let daten = try? JSONEncoder().encode(Inhalt(name: kopplung.name, schluessel: kopplung.schluessel)) else { return }
        var neu = suche(kopplung.id)
        neu[kSecValueData as String] = daten
        neu[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(neu as CFDictionary, nil)
        if status != errSecSuccess { NSLog("%@", "CUTR_KOPPLUNG Schlüsselbund schreiben: Status \(status)") }
    }

    func loeschen(fuer id: Kennung) {
        SecItemDelete(suche(id) as CFDictionary)
    }

    func alle() -> [GespeicherteKopplung] {
        var anfrage = suche(nil)
        anfrage[kSecReturnAttributes as String] = true
        anfrage[kSecReturnData as String] = true
        anfrage[kSecMatchLimit as String] = kSecMatchLimitAll
        var ergebnis: CFTypeRef?
        guard SecItemCopyMatching(anfrage as CFDictionary, &ergebnis) == errSecSuccess,
              let zeilen = ergebnis as? [[String: Any]]
        else { return [] }
        var liste: [GespeicherteKopplung] = []
        for zeile in zeilen {
            guard let konto = zeile[kSecAttrAccount as String] as? String,
                  let id = Kennung(text: konto),
                  let daten = zeile[kSecValueData as String] as? Data,
                  let inhalt = try? JSONDecoder().decode(Inhalt.self, from: daten)
            else { continue }
            liste.append(GespeicherteKopplung(id: id, name: inhalt.name, schluessel: inhalt.schluessel))
        }
        return liste.sorted { $0.id < $1.id }
    }
}
