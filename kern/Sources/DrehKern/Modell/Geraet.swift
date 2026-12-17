import Foundation

/// Rolle eines Geräts im Dreh.
public enum GeraetRolle: String, Codable, Hashable, Sendable, CaseIterable {
    case regie
    case kamera
    /// Fremdes Gerät ohne Verbindung (z. B. Sony A7 IV, läuft von Hand mit).
    case fremd
}

/// Ein Gerät (V0.1: „Dieses iPhone“ als D vorne und „Sony A7 IV“ als A; ab Stufe 1 bis zu vier Geräte, Regeln in `Kopplung/GeraeteListe.swift`).
public struct Geraet: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var name: String
    public var rolle: GeraetRolle
    public var buchstabe: KameraBuchstabe
    /// Versatz der Uhr dieses Geräts gegen die Uhr der Regie, in ms.
    public var uhrVersatzMs: Int
    /// Ob das Gerät beim Dreh mitläuft (Sony: ein/aus). Aus = ausdrücklich weggelassen.
    public var ein: Bool
    /// Kurzes Wort für den Platz (höchstens 8 Zeichen), z. B. „nah“. Fehlt es, gilt die Vorgabe des Buchstabens
    /// (`GeraeteListe.vorgabePlatz`). Anzeige immer über `GeraeteListe.anzeigeName`.
    public var platz: String?
    /// Wie genau der Uhr-Versatz bekannt ist, in ms (füllt der Uhren-Abgleich, S02). Fehlt = nicht gemessen.
    public var uhrGenauigkeitMs: Int?

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        name: String,
        rolle: GeraetRolle,
        buchstabe: KameraBuchstabe,
        uhrVersatzMs: Int = 0,
        ein: Bool = true,
        platz: String? = nil,
        uhrGenauigkeitMs: Int? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.name = name
        self.rolle = rolle
        self.buchstabe = buchstabe
        self.uhrVersatzMs = uhrVersatzMs
        self.ein = ein
        self.platz = platz
        self.uhrGenauigkeitMs = uhrGenauigkeitMs
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case name
        case rolle
        case buchstabe
        case uhrVersatzMs = "uhr_versatz_ms"
        case ein
        case platz
        case uhrGenauigkeitMs = "uhr_genauigkeit_ms"
    }
}
