import Foundation

// Grundtypen, die alle Dinge des Datenmodells teilen.
// Regeln des Formats (siehe schema/gemeinsam.schema.json):
// - Kennungen sind UUIDs vom Gerät, im JSON klein geschrieben.
// - Zeitpunkte sind ISO 8601 in UTC mit Millisekunden: 2026-12-09T17:00:00.000Z
// - Dauern und Stellen sind ganze Millisekunden.

/// Kennung eines Dings: eine UUID, die das Gerät vergibt. Im JSON klein geschrieben.
public struct Kennung: Hashable, Sendable, Comparable, Codable, CustomStringConvertible {
    public let uuid: UUID

    public init(_ uuid: UUID = UUID()) {
        self.uuid = uuid
    }

    public init?(text: String) {
        guard let uuid = UUID(uuidString: text) else { return nil }
        self.uuid = uuid
    }

    /// Die Kennung als Text, klein geschrieben.
    public var text: String { uuid.uuidString.lowercased() }

    public var description: String { text }

    public static func < (links: Kennung, rechts: Kennung) -> Bool {
        links.text < rechts.text
    }

    public init(from decoder: any Decoder) throws {
        let behaelter = try decoder.singleValueContainer()
        let text = try behaelter.decode(String.self)
        guard let uuid = UUID(uuidString: text) else {
            throw DecodingError.dataCorruptedError(in: behaelter, debugDescription: "Keine UUID: \(text)")
        }
        self.uuid = uuid
    }

    public func encode(to encoder: any Encoder) throws {
        var behaelter = encoder.singleValueContainer()
        try behaelter.encode(text)
    }
}

/// Ein Zeitpunkt in UTC, genau auf die Millisekunde.
/// Im JSON als Text `JJJJ-MM-TTTHH:MM:SS.mmmZ`.
public struct Zeitpunkt: Hashable, Sendable, Comparable, Codable, CustomStringConvertible {
    /// Millisekunden seit 1.1.1970, 00:00 UTC.
    public var millisekunden: Int

    public init(millisekunden: Int) {
        self.millisekunden = millisekunden
    }

    public init(_ datum: Date) {
        self.millisekunden = Int((datum.timeIntervalSince1970 * 1000).rounded())
    }

    /// Liest `JJJJ-MM-TTTHH:MM:SSZ` oder mit Bruchteil `…SS.mmmZ` (1 bis 9 Stellen, es zählen die ersten 3).
    public init?(text: String) {
        let z = Array(text.utf8)
        guard z.count >= 20,
              z[z.count - 1] == UInt8(ascii: "Z"),
              z[4] == UInt8(ascii: "-"), z[7] == UInt8(ascii: "-"),
              z[10] == UInt8(ascii: "T"),
              z[13] == UInt8(ascii: ":"), z[16] == UInt8(ascii: ":")
        else { return nil }
        guard let jahr = Ziffern.zahl(z, 0, 4),
              let monat = Ziffern.zahl(z, 5, 7),
              let tag = Ziffern.zahl(z, 8, 10),
              let stunde = Ziffern.zahl(z, 11, 13),
              let minute = Ziffern.zahl(z, 14, 16),
              let sekunde = Ziffern.zahl(z, 17, 19)
        else { return nil }
        guard (1...12).contains(monat),
              (1...Kalenderrechnung.tageImMonat(jahr: jahr, monat: monat)).contains(tag),
              (0...23).contains(stunde), (0...59).contains(minute), (0...59).contains(sekunde)
        else { return nil }
        var milli = 0
        if z.count > 20 {
            let stellen = z.count - 21
            guard z[19] == UInt8(ascii: "."), (1...9).contains(stellen) else { return nil }
            guard Ziffern.zahl(z, 20, 20 + stellen) != nil else { return nil }
            let genutzt = min(stellen, 3)
            guard let wert = Ziffern.zahl(z, 20, 20 + genutzt) else { return nil }
            milli = wert * (genutzt == 1 ? 100 : (genutzt == 2 ? 10 : 1))
        }
        let tage = Kalenderrechnung.tageSeitEpoche(jahr: jahr, monat: monat, tag: tag)
        self.millisekunden = tage * 86_400_000 + ((stunde * 60 + minute) * 60 + sekunde) * 1000 + milli
    }

    /// Der Zeitpunkt als Text, immer mit Millisekunden: `2026-12-09T17:00:00.000Z`.
    public var text: String {
        let tage = Kalenderrechnung.abgerundet(millisekunden, 86_400_000)
        let rest = millisekunden - tage * 86_400_000
        let datum = Kalenderrechnung.datum(ausTagen: tage)
        let stunde = rest / 3_600_000
        let minute = (rest / 60_000) % 60
        let sekunde = (rest / 1000) % 60
        let milli = rest % 1000
        return Ziffern.text(datum.jahr, 4) + "-" + Ziffern.text(datum.monat, 2) + "-" + Ziffern.text(datum.tag, 2)
            + "T" + Ziffern.text(stunde, 2) + ":" + Ziffern.text(minute, 2) + ":" + Ziffern.text(sekunde, 2)
            + "." + Ziffern.text(milli, 3) + "Z"
    }

    public var datum: Date {
        Date(timeIntervalSince1970: Double(millisekunden) / 1000)
    }

    public var description: String { text }

    public static func < (links: Zeitpunkt, rechts: Zeitpunkt) -> Bool {
        links.millisekunden < rechts.millisekunden
    }

    public init(from decoder: any Decoder) throws {
        let behaelter = try decoder.singleValueContainer()
        let text = try behaelter.decode(String.self)
        guard let wert = Zeitpunkt(text: text) else {
            throw DecodingError.dataCorruptedError(in: behaelter, debugDescription: "Kein Zeitpunkt (ISO 8601, UTC): \(text)")
        }
        self = wert
    }

    public func encode(to encoder: any Encoder) throws {
        var behaelter = encoder.singleValueContainer()
        try behaelter.encode(text)
    }
}

/// Ein Kalendertag ohne Uhrzeit (z. B. der Termin eines Videos). Im JSON als Text `JJJJ-MM-TT`.
public struct Kalendertag: Hashable, Sendable, Comparable, Codable, CustomStringConvertible {
    public var jahr: Int
    public var monat: Int
    public var tag: Int

    public init(jahr: Int, monat: Int, tag: Int) {
        self.jahr = jahr
        self.monat = monat
        self.tag = tag
    }

    public init?(text: String) {
        let z = Array(text.utf8)
        guard z.count == 10, z[4] == UInt8(ascii: "-"), z[7] == UInt8(ascii: "-"),
              let jahr = Ziffern.zahl(z, 0, 4),
              let monat = Ziffern.zahl(z, 5, 7),
              let tag = Ziffern.zahl(z, 8, 10),
              (1...12).contains(monat),
              (1...Kalenderrechnung.tageImMonat(jahr: jahr, monat: monat)).contains(tag)
        else { return nil }
        self.jahr = jahr
        self.monat = monat
        self.tag = tag
    }

    public var text: String {
        Ziffern.text(jahr, 4) + "-" + Ziffern.text(monat, 2) + "-" + Ziffern.text(tag, 2)
    }

    public var description: String { text }

    /// Beginn des Tags (00:00) in der angegebenen Zeitzone.
    public func beginn(in zeitzone: TimeZone) -> Zeitpunkt {
        let mitternachtUTC = Kalenderrechnung.tageSeitEpoche(jahr: jahr, monat: monat, tag: tag) * 86_400_000
        // Versatz der Zeitzone an diesem Tag; zweimal gerechnet, damit Umstellungstage stimmen.
        let ersterVersatz = zeitzone.versatzMs(bei: Zeitpunkt(millisekunden: mitternachtUTC))
        let versatz = zeitzone.versatzMs(bei: Zeitpunkt(millisekunden: mitternachtUTC - ersterVersatz))
        return Zeitpunkt(millisekunden: mitternachtUTC - versatz)
    }

    public static func < (links: Kalendertag, rechts: Kalendertag) -> Bool {
        (links.jahr, links.monat, links.tag) < (rechts.jahr, rechts.monat, rechts.tag)
    }

    public init(from decoder: any Decoder) throws {
        let behaelter = try decoder.singleValueContainer()
        let text = try behaelter.decode(String.self)
        guard let wert = Kalendertag(text: text) else {
            throw DecodingError.dataCorruptedError(in: behaelter, debugDescription: "Kein Tag (JJJJ-MM-TT): \(text)")
        }
        self = wert
    }

    public func encode(to encoder: any Encoder) throws {
        var behaelter = encoder.singleValueContainer()
        try behaelter.encode(text)
    }
}

/// Zeitraum, auf den sich ein Takt-Ziel bezieht.
public enum Zeitraum: String, Codable, Hashable, Sendable, CaseIterable {
    case woche
    case monat
}

/// Takt-Ziel: so viele Videos je Woche oder je Monat.
public struct TaktZiel: Codable, Hashable, Sendable {
    public var anzahl: Int
    public var zeitraum: Zeitraum
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(anzahl: Int, zeitraum: Zeitraum) {
        self.anzahl = anzahl
        self.zeitraum = zeitraum
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case anzahl
        case zeitraum
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        anzahl = try c.lesen(CodingKeys.anzahl)
        zeitraum = try c.lesen(CodingKeys.zeitraum)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(anzahl, CodingKeys.anzahl)
        try c.schreiben(zeitraum, CodingKeys.zeitraum)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}

/// Plattform, auf der ein Kanal eine Verbindung hat und Videos online stehen.
public enum Plattform: String, Codable, Hashable, Sendable, CaseIterable {
    case youtube
    case instagram
    case tiktok
    case pinterest
}

/// Bildformat: quer (Langvideo), hoch (Short), quadratisch (Bild).
public enum Bildformat: String, Codable, Hashable, Sendable, CaseIterable {
    case quer
    case hoch
    case quadratisch
}

/// Kamera-Buchstabe A–D (A Sony, B iPhone nah, C iPhone oben, D Regie vorne).
public enum KameraBuchstabe: String, Codable, Hashable, Sendable, CaseIterable {
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"
}

/// Ein beliebiger JSON-Wert (für frei geformte Angaben, z. B. die Daten eines Ereignisses).
public enum JSONWert: Hashable, Sendable, Codable {
    case leer
    case wahrheit(Bool)
    case ganzzahl(Int)
    case zahl(Double)
    case text(String)
    case liste([JSONWert])
    case objekt([String: JSONWert])

    public init(from decoder: any Decoder) throws {
        let behaelter = try decoder.singleValueContainer()
        if behaelter.decodeNil() {
            self = .leer
        } else if let wert = try? behaelter.decode(Bool.self) {
            self = .wahrheit(wert)
        } else if let wert = try? behaelter.decode(Int.self) {
            self = .ganzzahl(wert)
        } else if let wert = try? behaelter.decode(Double.self) {
            self = .zahl(wert)
        } else if let wert = try? behaelter.decode(String.self) {
            self = .text(wert)
        } else if let wert = try? behaelter.decode([JSONWert].self) {
            self = .liste(wert)
        } else if let wert = try? behaelter.decode([String: JSONWert].self) {
            self = .objekt(wert)
        } else {
            throw DecodingError.dataCorruptedError(in: behaelter, debugDescription: "Unbekannter JSON-Wert")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var behaelter = encoder.singleValueContainer()
        switch self {
        case .leer: try behaelter.encodeNil()
        case .wahrheit(let wert): try behaelter.encode(wert)
        case .ganzzahl(let wert): try behaelter.encode(wert)
        case .zahl(let wert): try behaelter.encode(wert)
        case .text(let wert): try behaelter.encode(wert)
        case .liste(let wert): try behaelter.encode(wert)
        case .objekt(let wert): try behaelter.encode(wert)
        }
    }
}

/// Lesen und Schreiben aller Dokumente als JSON.
public enum Kodierung {
    /// Version des Daten-Formats, die dieser Kern schreibt.
    public static let schemaVersion = 1

    public static func lesen<T: Decodable>(_ typ: T.Type, aus daten: Data) throws -> T {
        try JSONDecoder().decode(typ, from: daten)
    }

    public static func schreiben<T: Encodable>(_ wert: T) throws -> Data {
        let kodierer = JSONEncoder()
        kodierer.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try kodierer.encode(wert)
    }
}

// MARK: - Hilfen (intern)

enum Ziffern {
    /// Liest die Ziffern `von..<bis` als Zahl; nil, wenn ein Zeichen keine Ziffer ist.
    static func zahl(_ zeichen: [UInt8], _ von: Int, _ bis: Int) -> Int? {
        guard von < bis, bis <= zeichen.count else { return nil }
        var wert = 0
        for index in von..<bis {
            let c = zeichen[index]
            guard c >= 48, c <= 57 else { return nil }
            wert = wert * 10 + Int(c - 48)
        }
        return wert
    }

    /// Zahl mit führenden Nullen auf `stellen` Stellen.
    static func text(_ wert: Int, _ stellen: Int) -> String {
        let roh = String(wert)
        return String(repeating: "0", count: max(0, stellen - roh.count)) + roh
    }
}

enum Kalenderrechnung {
    /// Abrunden bei der Division (auch für negative Zahlen).
    static func abgerundet(_ wert: Int, _ teiler: Int) -> Int {
        wert >= 0 ? wert / teiler : -((-wert + teiler - 1) / teiler)
    }

    static func istSchaltjahr(_ jahr: Int) -> Bool {
        (jahr % 4 == 0 && jahr % 100 != 0) || jahr % 400 == 0
    }

    static func tageImMonat(jahr: Int, monat: Int) -> Int {
        switch monat {
        case 2: return istSchaltjahr(jahr) ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    /// Tage seit dem 1.1.1970 (gregorianischer Kalender, Verfahren nach H. Hinnant).
    static func tageSeitEpoche(jahr: Int, monat: Int, tag: Int) -> Int {
        let j = monat <= 2 ? jahr - 1 : jahr
        let aera = abgerundet(j, 400)
        let jahrInAera = j - aera * 400
        let monatAbMaerz = (monat + 9) % 12
        let tagImJahr = (153 * monatAbMaerz + 2) / 5 + tag - 1
        let tagInAera = jahrInAera * 365 + jahrInAera / 4 - jahrInAera / 100 + tagImJahr
        return aera * 146_097 + tagInAera - 719_468
    }

    /// Umkehrung von `tageSeitEpoche`.
    static func datum(ausTagen tage: Int) -> (jahr: Int, monat: Int, tag: Int) {
        let z = tage + 719_468
        let aera = abgerundet(z, 146_097)
        let tagInAera = z - aera * 146_097
        let jahrInAera = (tagInAera - tagInAera / 1460 + tagInAera / 36_524 - tagInAera / 146_096) / 365
        let tagImJahr = tagInAera - (365 * jahrInAera + jahrInAera / 4 - jahrInAera / 100)
        let monatAbMaerz = (5 * tagImJahr + 2) / 153
        let tag = tagImJahr - (153 * monatAbMaerz + 2) / 5 + 1
        let monat = monatAbMaerz < 10 ? monatAbMaerz + 3 : monatAbMaerz - 9
        let jahr = jahrInAera + aera * 400 + (monat <= 2 ? 1 : 0)
        return (jahr, monat, tag)
    }
}
