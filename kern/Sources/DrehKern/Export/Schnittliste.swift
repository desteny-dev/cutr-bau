import Foundation

// Eingabe für den Export an Resolve: welche Clips, welche Stücke in welcher Reihenfolge, welche Marker.
// Zeiten in ganzen Millisekunden; erst der Export rundet sie auf ganze Bilder (siehe `Bilder`).
// JSON-Form: schema/export.schema.json, Beispiel: beispiele/export/schnittliste.json.

/// Art eines Markers in der Schnitt-Datei.
public enum SchnittMarkerArt: String, Codable, Hashable, Sendable, CaseIterable {
    /// Beginn eines Teils, z. B. „Teil 1 · Hook“.
    case teil
    /// Im Dreh mit „Merken“ gesetzt.
    case merken
    /// Piep der App bei Start und Ende; daran legt Jonathan den Sony-Clip an.
    case tonMarke = "ton_marke"
    /// Marker aus dem Plan (z. B. B-Roll, Overlay).
    case planMarker = "plan_marker"
    /// Ein Teil hat keinen brauchbaren Take.
    case fehlt
    /// Hinweis zu einer Kamera: sie fehlt in einem Teil oder ihre Uhr ist ungenau (mehrere Kameras, S04).
    case kamera

    /// So heißt die Art in Resolve (steht in der Notiz des Markers).
    public var anzeige: String {
        switch self {
        case .teil: return "Teil"
        case .merken: return "Merken"
        case .tonMarke: return "Ton-Marke"
        case .planMarker: return "Plan-Marker"
        case .fehlt: return "Fehlt"
        case .kamera: return "Kamera"
        }
    }
}

/// Ein Clip, aus dem Stücke geschnitten werden.
public struct SchnittClip: Codable, Hashable, Sendable {
    /// Fester Name (siehe `Clipname`), z. B. `D13_L02_D_001.mov`. Eindeutig in der Schnittliste.
    public var dateiname: String
    public var dauerMs: Int
    /// Wann die Aufnahme begann.
    public var start: Zeitpunkt
    public var geraet: KameraBuchstabe

    public init(dateiname: String, dauerMs: Int, start: Zeitpunkt, geraet: KameraBuchstabe) {
        self.dateiname = dateiname
        self.dauerMs = dauerMs
        self.start = start
        self.geraet = geraet
    }

    enum CodingKeys: String, CodingKey {
        case dateiname
        case dauerMs = "dauer_ms"
        case start
        case geraet
    }
}

/// Ein Stück der Timeline: Clip von … bis (ms im Clip).
/// Die Stücke auf Spur 1 liegen in Reihenfolge ohne Lücke hintereinander. Ein Stück auf Spur 2, 3, … liegt genau über
/// dem letzten Stück auf Spur 1 davor (gleicher Platz, gleiche Länge in Bildern) – so entstehen mehrere Kameras übereinander.
public struct Stueck: Codable, Hashable, Sendable {
    /// Dateiname des Clips.
    public var clip: String
    public var vonMs: Int
    public var bisMs: Int
    public var name: String
    /// Spur ab 1 (unten). Ohne Angabe 1.
    public var spur: Int
    /// Ton aus (nur das Ton-Gerät bleibt hörbar). Ohne Angabe nein.
    public var stumm: Bool

    public init(clip: String, vonMs: Int, bisMs: Int, name: String, spur: Int = 1, stumm: Bool = false) {
        self.clip = clip
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.name = name
        self.spur = spur
        self.stumm = stumm
    }

    enum CodingKeys: String, CodingKey {
        case clip
        case vonMs = "von_ms"
        case bisMs = "bis_ms"
        case name
        case spur
        case stumm
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clip = try c.decode(String.self, forKey: .clip)
        vonMs = try c.decode(Int.self, forKey: .vonMs)
        bisMs = try c.decode(Int.self, forKey: .bisMs)
        name = try c.decode(String.self, forKey: .name)
        spur = try c.decodeIfPresent(Int.self, forKey: .spur) ?? 1
        stumm = try c.decodeIfPresent(Bool.self, forKey: .stumm) ?? false
    }

    /// Spur 1 und „nicht stumm“ werden weggelassen: eine Schnittliste mit einem Gerät bleibt wie in Auftrag 13.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(clip, forKey: .clip)
        try c.encode(vonMs, forKey: .vonMs)
        try c.encode(bisMs, forKey: .bisMs)
        try c.encode(name, forKey: .name)
        if spur != 1 { try c.encode(spur, forKey: .spur) }
        if stumm { try c.encode(stumm, forKey: .stumm) }
    }
}

/// Ein Marker. Ohne `clip` liegt die Stelle auf der Timeline (ms ab Beginn),
/// mit `clip` liegt sie im Clip (ms ab Beginn des Clips), auch wenn diese Stelle nicht im Schnitt ist.
public struct SchnittMarker: Codable, Hashable, Sendable {
    public var stelleMs: Int
    public var name: String
    public var art: SchnittMarkerArt
    public var clip: String?

    public init(stelleMs: Int, name: String, art: SchnittMarkerArt, clip: String? = nil) {
        self.stelleMs = stelleMs
        self.name = name
        self.art = art
        self.clip = clip
    }

    enum CodingKeys: String, CodingKey {
        case stelleMs = "stelle_ms"
        case name
        case art
        case clip
    }
}

/// Alles, was der Export braucht.
public struct Schnittliste: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    /// Name der Timeline in Resolve, z. B. „D13 L02“.
    public var name: String
    /// Bilder je Sekunde, ganze Zahl (z. B. 25).
    public var bildrate: Int
    public var breite: Int
    public var hoehe: Int
    public var clips: [SchnittClip]
    public var stuecke: [Stueck]
    public var marker: [SchnittMarker]

    public init(
        schemaVersion: Int = Kodierung.schemaVersion,
        name: String,
        bildrate: Int = KameraFormat.zielBildrate,
        breite: Int = 1920,
        hoehe: Int = 1080,
        clips: [SchnittClip],
        stuecke: [Stueck],
        marker: [SchnittMarker] = []
    ) {
        self.schemaVersion = schemaVersion
        self.name = name
        self.bildrate = bildrate
        self.breite = breite
        self.hoehe = hoehe
        self.clips = clips
        self.stuecke = stuecke
        self.marker = marker
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case name
        case bildrate
        case breite
        case hoehe
        case clips
        case stuecke
        case marker
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        name = try c.decode(String.self, forKey: .name)
        bildrate = try c.decode(Int.self, forKey: .bildrate)
        breite = try c.decode(Int.self, forKey: .breite)
        hoehe = try c.decode(Int.self, forKey: .hoehe)
        clips = try c.decode([SchnittClip].self, forKey: .clips)
        stuecke = try c.decode([Stueck].self, forKey: .stuecke)
        marker = try c.decodeIfPresent([SchnittMarker].self, forKey: .marker) ?? []
    }
}
