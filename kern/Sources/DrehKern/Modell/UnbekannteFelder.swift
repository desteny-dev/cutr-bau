import Foundation

// Auftrag PF1 (Daten-Format 3): Felder, die dieser Kern nicht kennt (neuere App, Claude, der Server), gehen beim Laden und
// Speichern nicht verloren. Die Dokumente des Plans und ihre Nachbarn lesen und schreiben darum von Hand: Jedes Modell hält
// seine unbekannten Felder in `unbekannteFelder` und schreibt sie unverändert zurück. Bekannte Felder verhalten sich wie
// vorher (freiwillige Felder fehlen im JSON, wenn sie leer sind; ein `null` zählt als „fehlt“).

/// Ein Schlüssel mit beliebigem Namen: der Behälter, in dem bekannte und unbekannte Felder nebeneinander stehen.
struct FeldSchluessel: CodingKey, Hashable {
    let stringValue: String
    var intValue: Int? { nil }

    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
    init(_ name: String) { self.stringValue = name }
    init<S: CodingKey>(_ schluessel: S) { self.stringValue = schluessel.stringValue }
}

extension KeyedDecodingContainer where K == FeldSchluessel {
    /// Ein Pflichtfeld.
    func lesen<T: Decodable, S: CodingKey>(_ schluessel: S) throws -> T {
        try decode(T.self, forKey: FeldSchluessel(schluessel))
    }

    /// Ein freiwilliges Feld; fehlt es oder ist es `null`, kommt nil.
    func lesenOptional<T: Decodable, S: CodingKey>(_ schluessel: S) throws -> T? {
        try decodeIfPresent(T.self, forKey: FeldSchluessel(schluessel))
    }

    /// Alle Felder, deren Name nicht in `bekannt` steht, so wie sie im JSON standen.
    func unbekannte(ausser bekannt: Set<String>) throws -> [String: JSONWert] {
        var ergebnis: [String: JSONWert] = [:]
        for schluessel in allKeys where !bekannt.contains(schluessel.stringValue) {
            ergebnis[schluessel.stringValue] = try decode(JSONWert.self, forKey: schluessel)
        }
        return ergebnis
    }
}

extension KeyedEncodingContainer where K == FeldSchluessel {
    mutating func schreiben<T: Encodable, S: CodingKey>(_ wert: T, _ schluessel: S) throws {
        try encode(wert, forKey: FeldSchluessel(schluessel))
    }

    /// Ein freiwilliges Feld; bei nil steht es nicht im JSON.
    mutating func schreibenOptional<T: Encodable, S: CodingKey>(_ wert: T?, _ schluessel: S) throws {
        try encodeIfPresent(wert, forKey: FeldSchluessel(schluessel))
    }

    /// Die unbekannten Felder, unverändert. Ein Name, der inzwischen ein bekanntes Feld ist, wird nicht doppelt geschrieben.
    mutating func schreibenUnbekannte(_ felder: [String: JSONWert], ausser bekannt: Set<String>) throws {
        for name in felder.keys.sorted() where !bekannt.contains(name) {
            if let wert = felder[name] { try encode(wert, forKey: FeldSchluessel(name)) }
        }
    }
}

extension CaseIterable where Self: CodingKey {
    /// Die Namen aller bekannten Felder eines Modells (`CodingKeys.namen`).
    static var namen: Set<String> { Set(allCases.map { $0.stringValue }) }
}
