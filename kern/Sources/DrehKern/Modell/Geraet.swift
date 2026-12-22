import Foundation

/// Rolle eines Geräts im Dreh.
public enum GeraetRolle: String, Codable, Hashable, Sendable, CaseIterable {
    case regie
    case kamera
    /// Fremdes Gerät ohne Verbindung (z. B. Sony A7 IV, läuft von Hand mit).
    case fremd
}

/// Was für ein Gerät es ist (Format 3, PF1): ein iPhone der Kopplung oder eine andere Kamera (z. B. Sony).
/// Nicht zu verwechseln mit `GeraetArt` in der Kopplung (iPhone oder iPad, wie es sich meldet).
public enum GeraetTyp: String, Codable, Hashable, Sendable, CaseIterable {
    case iphone
    case kamera
}

/// Wie das Gerät gesteuert wird (Format 3, PF1): von Hand oder über Bluetooth.
public enum GeraetSteuerung: String, Codable, Hashable, Sendable, CaseIterable {
    case hand
    case bluetooth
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
    /// Format 3 (PF1): iPhone oder Kamera; fehlt = wie bisher aus der Rolle (`GeraetRolle`).
    public var art: GeraetTyp?
    /// Format 3 (PF1): das Modell, z. B. „Sony A7 IV“; nur zur Anzeige.
    public var modell: String?
    /// Format 3 (PF1): von Hand oder über Bluetooth gesteuert; fehlt = wie bisher.
    public var steuerung: GeraetSteuerung?
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        name: String,
        rolle: GeraetRolle,
        buchstabe: KameraBuchstabe,
        uhrVersatzMs: Int = 0,
        ein: Bool = true,
        platz: String? = nil,
        uhrGenauigkeitMs: Int? = nil,
        art: GeraetTyp? = nil,
        modell: String? = nil,
        steuerung: GeraetSteuerung? = nil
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
        self.art = art
        self.modell = modell
        self.steuerung = steuerung
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case schemaVersion = "schema_version"
        case name
        case rolle
        case buchstabe
        case uhrVersatzMs = "uhr_versatz_ms"
        case ein
        case platz
        case uhrGenauigkeitMs = "uhr_genauigkeit_ms"
        case art
        case modell
        case steuerung
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        id = try c.lesen(CodingKeys.id)
        schemaVersion = try c.lesen(CodingKeys.schemaVersion)
        name = try c.lesen(CodingKeys.name)
        rolle = try c.lesen(CodingKeys.rolle)
        buchstabe = try c.lesen(CodingKeys.buchstabe)
        uhrVersatzMs = try c.lesen(CodingKeys.uhrVersatzMs)
        ein = try c.lesen(CodingKeys.ein)
        platz = try c.lesenOptional(CodingKeys.platz)
        uhrGenauigkeitMs = try c.lesenOptional(CodingKeys.uhrGenauigkeitMs)
        art = try c.lesenOptional(CodingKeys.art)
        modell = try c.lesenOptional(CodingKeys.modell)
        steuerung = try c.lesenOptional(CodingKeys.steuerung)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(id, CodingKeys.id)
        try c.schreiben(schemaVersion, CodingKeys.schemaVersion)
        try c.schreiben(name, CodingKeys.name)
        try c.schreiben(rolle, CodingKeys.rolle)
        try c.schreiben(buchstabe, CodingKeys.buchstabe)
        try c.schreiben(uhrVersatzMs, CodingKeys.uhrVersatzMs)
        try c.schreiben(ein, CodingKeys.ein)
        try c.schreibenOptional(platz, CodingKeys.platz)
        try c.schreibenOptional(uhrGenauigkeitMs, CodingKeys.uhrGenauigkeitMs)
        try c.schreibenOptional(art, CodingKeys.art)
        try c.schreibenOptional(modell, CodingKeys.modell)
        try c.schreibenOptional(steuerung, CodingKeys.steuerung)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}
