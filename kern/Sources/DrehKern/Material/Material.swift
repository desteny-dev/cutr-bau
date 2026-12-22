import Foundation

// Das Material eines Kanals: vier feste Bereiche, darin Ordner (eine Ebene) und Einträge.
// Daten-Format: schema/material.schema.json, schema/material_ordner.schema.json; Beispiel: beispiele/material/.

/// Einer der vier festen Bereiche je Kanal.
public enum MaterialBereich: String, Codable, Hashable, Sendable, CaseIterable {
    case clips
    case bRoll = "b_roll"
    case sounds
    case bilder

    /// Name in der Oberfläche (Mehrzahl, für Reiter und Zähl-Zeile).
    public var anzeige: String {
        switch self {
        case .clips: return "Clips"
        case .bRoll: return "B-Roll"
        case .sounds: return "Sounds"
        case .bilder: return "Bilder"
        }
    }

    /// Einzahl für die Zähl-Zeile („1 Sound“).
    public var einzahl: String {
        switch self {
        case .clips: return "Clip"
        case .bRoll: return "B-Roll"
        case .sounds: return "Sound"
        case .bilder: return "Bild"
        }
    }

    /// Bereiche mit Bild (Maße Pflicht): alle außer Sounds.
    public var hatBild: Bool { self != .sounds }

    /// Bereiche mit Dauer (Pflicht): alle außer Bilder.
    public var hatDauer: Bool { self != .bilder }
}

/// Art eines Sounds.
public enum SoundArt: String, Codable, Hashable, Sendable, CaseIterable {
    case effekt
    case musik

    public var anzeige: String {
        switch self {
        case .effekt: return "Effekt"
        case .musik: return "Musik"
        }
    }
}

/// Woher ein Eintrag kommt.
public enum MaterialHerkunft: String, Codable, Hashable, Sendable, CaseIterable {
    case importiert = "import"
    case freiGedreht = "frei_gedreht"
    case pc
    case dreh
}

/// Wo die Datei eines Eintrags liegt: auf einem Gerät oder am PC. Im JSON die Kennung des Geräts oder `pc`.
public enum MaterialOrt: Hashable, Sendable, Codable {
    case pc
    case geraet(Kennung)

    public static let pcText = "pc"

    public init?(text: String) {
        if text == MaterialOrt.pcText {
            self = .pc
        } else if let kennung = Kennung(text: text) {
            self = .geraet(kennung)
        } else {
            return nil
        }
    }

    public var text: String {
        switch self {
        case .pc: return MaterialOrt.pcText
        case .geraet(let kennung): return kennung.text
        }
    }

    public init(from decoder: any Decoder) throws {
        let behaelter = try decoder.singleValueContainer()
        let text = try behaelter.decode(String.self)
        guard let ort = MaterialOrt(text: text) else {
            throw DecodingError.dataCorruptedError(in: behaelter, debugDescription: "Weder Kennung noch „pc“: \(text)")
        }
        self = ort
    }

    public func encode(to encoder: any Encoder) throws {
        var behaelter = encoder.singleValueContainer()
        try behaelter.encode(text)
    }
}

/// Ein Ordner in einem Bereich (eine Ebene tief).
public struct MaterialOrdner: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var version: Int
    /// Gesetzt = im Papierkorb.
    public var geloeschtAm: Zeitpunkt?
    public var kanalId: Kennung
    public var bereich: MaterialBereich
    /// 1–40 Zeichen, je Bereich eindeutig ohne Unterschied bei Groß/Klein.
    public var name: String

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        version: Int = 1,
        geloeschtAm: Zeitpunkt? = nil,
        kanalId: Kennung,
        bereich: MaterialBereich,
        name: String
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.version = version
        self.geloeschtAm = geloeschtAm
        self.kanalId = kanalId
        self.bereich = bereich
        self.name = name
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case version
        case geloeschtAm = "geloescht_am"
        case kanalId = "kanal_id"
        case bereich
        case name
    }
}

/// Ein Eintrag im Material: Sound, B-Roll, Bild oder Clip. Die Datei selbst steht nicht hier, nur wo sie liegt.
public struct Material: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var version: Int
    /// Gesetzt = im Papierkorb.
    public var geloeschtAm: Zeitpunkt?
    public var kanalId: Kennung
    public var bereich: MaterialBereich
    /// Ordner im selben Bereich; nil = ohne Ordner.
    public var ordnerId: Kennung?
    public var name: String
    public var dateiname: String
    /// Nur bei Sounds.
    public var soundArt: SoundArt?
    /// Pflicht bei Sounds, Clips und B-Roll; nie bei Bildern.
    public var dauerMs: Int?
    /// Pixel; Pflicht bei Bildern, Clips und B-Roll; nie bei Sounds.
    public var breite: Int?
    public var hoehe: Int?
    public var groesseBytes: Int
    /// Von Jonathan bestätigt.
    public var tags: [String]
    /// Vorschlag (Dateiname, Erkennung am Gerät, Claude); wird durch Bestätigen zu `tags`.
    public var tagsKi: [String]
    public var herkunft: MaterialHerkunft
    /// Der Clip, aus dem der Eintrag stammt (Pflicht bei `freiGedreht`).
    public var clipId: Kennung?
    public var liegtAuf: [MaterialOrt]
    /// Kleines JPEG als Base64-Text, höchstens 20 480 Bytes.
    public var vorschauBild: String?
    /// Nur bei Sounds: genau 60 Werte 0–100.
    public var wellenform: [Int]?
    public var angelegtAm: Zeitpunkt
    /// Format 3 (PF1): der Ort, an dem es aufgenommen wurde; nil = ohne Ort.
    public var ortId: Kennung?
    /// Felder, die dieser Kern nicht kennt (PF1): bleiben beim Speichern unverändert erhalten.
    public var unbekannteFelder: [String: JSONWert] = [:]

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        version: Int = 1,
        geloeschtAm: Zeitpunkt? = nil,
        kanalId: Kennung,
        bereich: MaterialBereich,
        ordnerId: Kennung? = nil,
        name: String,
        dateiname: String,
        soundArt: SoundArt? = nil,
        dauerMs: Int? = nil,
        breite: Int? = nil,
        hoehe: Int? = nil,
        groesseBytes: Int,
        tags: [String] = [],
        tagsKi: [String] = [],
        herkunft: MaterialHerkunft = .importiert,
        clipId: Kennung? = nil,
        liegtAuf: [MaterialOrt] = [],
        vorschauBild: String? = nil,
        wellenform: [Int]? = nil,
        angelegtAm: Zeitpunkt,
        ortId: Kennung? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.version = version
        self.geloeschtAm = geloeschtAm
        self.kanalId = kanalId
        self.bereich = bereich
        self.ordnerId = ordnerId
        self.name = name
        self.dateiname = dateiname
        self.soundArt = soundArt
        self.dauerMs = dauerMs
        self.breite = breite
        self.hoehe = hoehe
        self.groesseBytes = groesseBytes
        self.tags = tags
        self.tagsKi = tagsKi
        self.herkunft = herkunft
        self.clipId = clipId
        self.liegtAuf = liegtAuf
        self.vorschauBild = vorschauBild
        self.wellenform = wellenform
        self.angelegtAm = angelegtAm
        self.ortId = ortId
    }

    /// Hochkant: höher als breit. Quadratisch ist weder hochkant noch quer.
    public var istHochkant: Bool {
        guard let breite, let hoehe else { return false }
        return hoehe > breite
    }

    /// Quer: breiter als hoch.
    public var istQuer: Bool {
        guard let breite, let hoehe else { return false }
        return breite > hoehe
    }

    /// Beide Tag-Listen ohne Dopplung, bestätigte zuerst.
    public var alleTags: [String] {
        var gesehen = Set<String>()
        return (tags + tagsKi).filter { gesehen.insert($0).inserted }
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case schemaVersion = "schema_version"
        case version
        case geloeschtAm = "geloescht_am"
        case kanalId = "kanal_id"
        case bereich
        case ordnerId = "ordner_id"
        case name
        case dateiname
        case soundArt = "sound_art"
        case dauerMs = "dauer_ms"
        case breite
        case hoehe
        case groesseBytes = "groesse_bytes"
        case tags
        case tagsKi = "tags_ki"
        case herkunft
        case clipId = "clip_id"
        case liegtAuf = "liegt_auf"
        case vorschauBild = "vorschau_bild"
        case wellenform
        case angelegtAm = "angelegt_am"
        case ortId = "ort_id"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: FeldSchluessel.self)
        id = try c.lesen(CodingKeys.id)
        schemaVersion = try c.lesen(CodingKeys.schemaVersion)
        version = try c.lesen(CodingKeys.version)
        geloeschtAm = try c.lesenOptional(CodingKeys.geloeschtAm)
        kanalId = try c.lesen(CodingKeys.kanalId)
        bereich = try c.lesen(CodingKeys.bereich)
        ordnerId = try c.lesenOptional(CodingKeys.ordnerId)
        name = try c.lesen(CodingKeys.name)
        dateiname = try c.lesen(CodingKeys.dateiname)
        soundArt = try c.lesenOptional(CodingKeys.soundArt)
        dauerMs = try c.lesenOptional(CodingKeys.dauerMs)
        breite = try c.lesenOptional(CodingKeys.breite)
        hoehe = try c.lesenOptional(CodingKeys.hoehe)
        groesseBytes = try c.lesen(CodingKeys.groesseBytes)
        tags = try c.lesen(CodingKeys.tags)
        tagsKi = try c.lesen(CodingKeys.tagsKi)
        herkunft = try c.lesen(CodingKeys.herkunft)
        clipId = try c.lesenOptional(CodingKeys.clipId)
        liegtAuf = try c.lesen(CodingKeys.liegtAuf)
        vorschauBild = try c.lesenOptional(CodingKeys.vorschauBild)
        wellenform = try c.lesenOptional(CodingKeys.wellenform)
        angelegtAm = try c.lesen(CodingKeys.angelegtAm)
        ortId = try c.lesenOptional(CodingKeys.ortId)
        unbekannteFelder = try c.unbekannte(ausser: CodingKeys.namen)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: FeldSchluessel.self)
        try c.schreiben(id, CodingKeys.id)
        try c.schreiben(schemaVersion, CodingKeys.schemaVersion)
        try c.schreiben(version, CodingKeys.version)
        try c.schreibenOptional(geloeschtAm, CodingKeys.geloeschtAm)
        try c.schreiben(kanalId, CodingKeys.kanalId)
        try c.schreiben(bereich, CodingKeys.bereich)
        try c.schreibenOptional(ordnerId, CodingKeys.ordnerId)
        try c.schreiben(name, CodingKeys.name)
        try c.schreiben(dateiname, CodingKeys.dateiname)
        try c.schreibenOptional(soundArt, CodingKeys.soundArt)
        try c.schreibenOptional(dauerMs, CodingKeys.dauerMs)
        try c.schreibenOptional(breite, CodingKeys.breite)
        try c.schreibenOptional(hoehe, CodingKeys.hoehe)
        try c.schreiben(groesseBytes, CodingKeys.groesseBytes)
        try c.schreiben(tags, CodingKeys.tags)
        try c.schreiben(tagsKi, CodingKeys.tagsKi)
        try c.schreiben(herkunft, CodingKeys.herkunft)
        try c.schreibenOptional(clipId, CodingKeys.clipId)
        try c.schreiben(liegtAuf, CodingKeys.liegtAuf)
        try c.schreibenOptional(vorschauBild, CodingKeys.vorschauBild)
        try c.schreibenOptional(wellenform, CodingKeys.wellenform)
        try c.schreiben(angelegtAm, CodingKeys.angelegtAm)
        try c.schreibenOptional(ortId, CodingKeys.ortId)
        try c.schreibenUnbekannte(unbekannteFelder, ausser: CodingKeys.namen)
    }
}
