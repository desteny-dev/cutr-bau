import Foundation

// Nachrichten zwischen den Geräten eines Drehs (Stufe 1, S01).
// Eine Nachricht = Kopf als JSON (Schlüssel sortiert, deutsch mit Unterstrich) + Anhang (Bytes, z. B. ein Bild).
// Kopf: `v` (Version, immer 1) · `art` · `von` (Kennung des Absenders) · `nr` (fortlaufend je Absender, ab 1)
// · `zeit_ms` (Uhr des Absenders beim Senden) · `daten` (je Art) · `anhang_bytes` (nur wenn es einen Anhang gibt).
// Format: `schema/nachricht.schema.json`. Auf der Leitung: `Rahmen` (Rahmen.swift).

/// Art einer Nachricht.
public enum NachrichtArt: String, Codable, Hashable, Sendable, CaseIterable {
    case hallo
    case willkommen
    case tschuess
    case zustand
    case uhrFrage = "uhr_frage"
    case uhrAntwort = "uhr_antwort"
    case befehl
    case quittung
    case ereignis
    case clip
    case standbild
    case vorschauStueck = "vorschau_stueck"
}

/// Art des Geräts, das sich meldet.
public enum GeraetArt: String, Codable, Hashable, Sendable, CaseIterable {
    case iphone
    case ipad
}

/// `hallo`: ein Gerät meldet sich bei der Regie.
public struct Hallo: Codable, Hashable, Sendable {
    /// Name des Geräts, z. B. „iPhone 18 Pro Max“.
    public var name: String
    public var geraetArt: GeraetArt
    /// Version der App, z. B. „0.2 (31)“.
    public var appVersion: String

    public init(name: String, geraetArt: GeraetArt, appVersion: String) {
        self.name = name
        self.geraetArt = geraetArt
        self.appVersion = appVersion
    }

    enum CodingKeys: String, CodingKey {
        case name
        case geraetArt = "geraet_art"
        case appVersion = "app_version"
    }
}

/// `willkommen`: die Regie nimmt das Gerät auf und sagt ihm Buchstabe und Platz.
public struct Willkommen: Codable, Hashable, Sendable {
    public var buchstabe: KameraBuchstabe
    public var platz: String
    public var regieId: Kennung

    public init(buchstabe: KameraBuchstabe, platz: String, regieId: Kennung) {
        self.buchstabe = buchstabe
        self.platz = platz
        self.regieId = regieId
    }

    enum CodingKeys: String, CodingKey {
        case buchstabe
        case platz
        case regieId = "regie_id"
    }
}

/// Wie warm ein Gerät ist (Stufen wie bei Apple: normal, warm, heiß).
public enum Hitze: String, Codable, Hashable, Sendable, CaseIterable {
    case normal
    case warm
    case heiss
}

/// Wie ein Gerät liegt.
public enum Lage: String, Codable, Hashable, Sendable, CaseIterable {
    case quer
    case hochkant
}

/// `zustand`: was ein Gerät über sich meldet (alle 2 s).
public struct GeraetZustand: Codable, Hashable, Sendable {
    /// Akku 0–100 %.
    public var akkuProzent: Int
    public var laedt: Bool
    public var speicherFreiBytes: Int
    /// So viele Minuten Aufnahme passen noch in den freien Speicher (rechnet das Gerät).
    public var reichtMinuten: Int
    public var hitze: Hitze
    public var lage: Lage
    public var kameraBereit: Bool
    public var nimmtAuf: Bool
    /// Kurzes Fehler-Wort, z. B. `speicher_voll`; fehlt = kein Fehler.
    public var fehler: String?
    /// Auftrag VK9: Stufe des Live-Bilds dieser Kamera (`normal`, `sparsam`, `nur_standbild`, `aus`); fehlt, solange die Regie
    /// nie Live-Bild verlangt hat und nichts es bremst (dann gilt „nur Standbild“).
    public var liveStufe: LiveStufe?
    /// Auftrag VK9: warum die Kamera das Live-Bild bremst (`hitze`, `akku`); fehlt = nichts bremst.
    public var liveGrund: LiveGrund?

    public init(akkuProzent: Int, laedt: Bool, speicherFreiBytes: Int, reichtMinuten: Int, hitze: Hitze, lage: Lage,
                kameraBereit: Bool, nimmtAuf: Bool, fehler: String? = nil, liveStufe: LiveStufe? = nil,
                liveGrund: LiveGrund? = nil) {
        self.akkuProzent = akkuProzent
        self.laedt = laedt
        self.speicherFreiBytes = speicherFreiBytes
        self.reichtMinuten = reichtMinuten
        self.hitze = hitze
        self.lage = lage
        self.kameraBereit = kameraBereit
        self.nimmtAuf = nimmtAuf
        self.fehler = fehler
        self.liveStufe = liveStufe
        self.liveGrund = liveGrund
    }

    enum CodingKeys: String, CodingKey {
        case akkuProzent = "akku_prozent"
        case laedt
        case speicherFreiBytes = "speicher_frei_bytes"
        case reichtMinuten = "reicht_minuten"
        case hitze
        case lage
        case kameraBereit = "kamera_bereit"
        case nimmtAuf = "nimmt_auf"
        case fehler
        case liveStufe = "live_stufe"
        case liveGrund = "live_grund"
    }
}

/// `uhr_antwort` auf eine `uhr_frage`. Die vier Zeiten des Abgleichs (S02):
/// t0 = `frage_zeit_ms` (Kopf `zeit_ms` der Frage, Uhr der Regie) · t1 = `empfangen_ms` (Uhr der Kamera)
/// · t2 = Kopf `zeit_ms` der Antwort (Uhr der Kamera) · t3 = Ankunft der Antwort (Uhr der Regie, steht in keiner Nachricht).
/// Die Frage selbst hat keine Daten: t0 ist ihr `zeit_ms`.
public struct UhrAntwort: Codable, Hashable, Sendable {
    /// `nr` der Frage.
    public var zuNr: Int
    public var frageZeitMs: Int
    public var empfangenMs: Int

    public init(zuNr: Int, frageZeitMs: Int, empfangenMs: Int) {
        self.zuNr = zuNr
        self.frageZeitMs = frageZeitMs
        self.empfangenMs = empfangenMs
    }

    enum CodingKeys: String, CodingKey {
        case zuNr = "zu_nr"
        case frageZeitMs = "frage_zeit_ms"
        case empfangenMs = "empfangen_ms"
    }
}

/// Angaben zum Befehl `vorbereiten`.
public struct DrehVorbereiten: Hashable, Sendable {
    /// Kürzel des Videos (z. B. `D13`); beim Frei drehen leer.
    public var videoKuerzel: String
    public var drehNummer: Int
    public var drehId: Kennung
    public var videoArt: VideoArt
    /// Frei drehen (FK3B M1): der Tag, nach dem die Clips heißen (`FREI_<Tag>_<Gerät>_<Nr>.mov`). nil = ein Dreh eines Videos.
    public var freiTag: Kalendertag?

    /// Ein Dreh eines Videos. nil, wenn das Kürzel nicht der Regel folgt (`Clipname.istKuerzel`): so lässt sich
    /// `vorbereiten` nur mit gültigem Kürzel bauen. Die Dreh-Nummer prüft die Kamera (1–99, sonst Fehlerwort `kein_name`).
    public init?(videoKuerzel: String, drehNummer: Int, drehId: Kennung, videoArt: VideoArt) {
        guard Clipname.istKuerzel(videoKuerzel) else { return nil }
        self.init(ungeprueft: videoKuerzel, drehNummer: drehNummer, drehId: drehId, videoArt: videoArt, freiTag: nil)
    }

    /// Frei drehen: ohne Video, die Clips heißen nach dem Tag.
    public init(freiTag: Kalendertag, drehId: Kennung, videoArt: VideoArt = .langvideo) {
        self.init(ungeprueft: "", drehNummer: 1, drehId: drehId, videoArt: videoArt, freiTag: freiTag)
    }

    /// Ohne Prüfung: für Nachrichten von der Leitung (eine ältere oder fremde Regie) und für Tests, die genau das nachstellen.
    init(ungeprueft videoKuerzel: String, drehNummer: Int, drehId: Kennung, videoArt: VideoArt, freiTag: Kalendertag?) {
        self.videoKuerzel = videoKuerzel
        self.drehNummer = drehNummer
        self.drehId = drehId
        self.videoArt = videoArt
        self.freiTag = freiTag
    }

    /// Der Dateiname des Clips Nr. `nummer` dieses Geräts; nil, wenn sich kein Name bilden lässt
    /// (Kürzel ungültig, Dreh-Nummer nicht 1–99, Nummer nicht 1–999). Die Regel für Namen steht in `Clipname` und `FreiClipname`.
    public func clipDateiname(geraet: KameraBuchstabe, nummer: Int) -> String? {
        if let tag = freiTag {
            return FreiClipname(tag: tag, geraet: geraet, nummer: nummer)?.text
        }
        return Clipname(videoKuerzel: videoKuerzel, drehNummer: drehNummer, geraet: geraet, nummer: nummer)?.text
    }
}

/// `befehl` der Regie an ein Gerät. Im JSON: `daten.befehl` ist der Name, dazu die Angaben.
public enum Befehl: Hashable, Sendable {
    case vorbereiten(DrehVorbereiten)
    case start
    case pause
    case fortsetzen
    case ende
    case tonMarke
    case liveAn
    case liveAus
    /// Fehlende Vorschau-Stücke eines Clips noch einmal schicken (S03).
    case vorschauNachfordern(VorschauNachfordern)

    public var name: String {
        switch self {
        case .vorbereiten: return "vorbereiten"
        case .start: return "start"
        case .pause: return "pause"
        case .fortsetzen: return "fortsetzen"
        case .ende: return "ende"
        case .tonMarke: return "ton_marke"
        case .liveAn: return "live_an"
        case .liveAus: return "live_aus"
        case .vorschauNachfordern: return "vorschau_nachfordern"
        }
    }
}

extension Befehl: Codable {
    enum CodingKeys: String, CodingKey {
        case befehl
        case videoKuerzel = "video_kuerzel"
        case drehNummer = "dreh_nummer"
        case drehId = "dreh_id"
        case videoArt = "video_art"
        case freiTag = "frei_tag"
        case clipId = "clip_id"
        case stuecke
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let name = try c.decode(String.self, forKey: .befehl)
        switch name {
        case "vorbereiten":
            // Das Kürzel prüft erst die Kamera (Fehlerwort `kein_name`), damit die Regie erfährt, warum sie nicht aufnimmt.
            let freiTag = try c.decodeIfPresent(Kalendertag.self, forKey: .freiTag)
            var kuerzel = ""
            if freiTag == nil {
                kuerzel = try c.decode(String.self, forKey: .videoKuerzel)
            } else if let k = try c.decodeIfPresent(String.self, forKey: .videoKuerzel) {
                kuerzel = k
            }
            self = .vorbereiten(DrehVorbereiten(
                ungeprueft: kuerzel,
                drehNummer: try c.decode(Int.self, forKey: .drehNummer),
                drehId: try c.decode(Kennung.self, forKey: .drehId),
                videoArt: try c.decode(VideoArt.self, forKey: .videoArt),
                freiTag: freiTag))
        case "start": self = .start
        case "pause": self = .pause
        case "fortsetzen": self = .fortsetzen
        case "ende": self = .ende
        case "ton_marke": self = .tonMarke
        case "live_an": self = .liveAn
        case "live_aus": self = .liveAus
        case "vorschau_nachfordern":
            self = .vorschauNachfordern(VorschauNachfordern(
                clipId: try c.decode(Kennung.self, forKey: .clipId),
                stuecke: try c.decode([Int].self, forKey: .stuecke)))
        default:
            throw DecodingError.dataCorruptedError(forKey: .befehl, in: c, debugDescription: "Unbekannter Befehl \(name)")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .befehl)
        if case .vorbereiten(let v) = self {
            if let tag = v.freiTag {
                try c.encode(tag, forKey: .freiTag)
            } else {
                try c.encode(v.videoKuerzel, forKey: .videoKuerzel)
            }
            try c.encode(v.drehNummer, forKey: .drehNummer)
            try c.encode(v.drehId, forKey: .drehId)
            try c.encode(v.videoArt, forKey: .videoArt)
        }
        if case .vorschauNachfordern(let n) = self {
            try c.encode(n.clipId, forKey: .clipId)
            try c.encode(n.stuecke, forKey: .stuecke)
        }
    }
}

/// Daten zu `vorschau_nachfordern`: welcher Clip, welche Stücke (ab 1, höchstens 20 je Befehl).
public struct VorschauNachfordern: Hashable, Sendable {
    public var clipId: Kennung
    public var stuecke: [Int]

    public init(clipId: Kennung, stuecke: [Int]) {
        self.clipId = clipId
        self.stuecke = stuecke
    }
}

/// `quittung` auf eine Nachricht: ok oder ein Fehler-Wort.
public struct Quittung: Hashable, Sendable {
    /// `nr` der quittierten Nachricht.
    public var zuNr: Int
    /// Fehler-Wort, z. B. `speicher_voll`; nil = ok.
    public var fehler: String?

    public var ok: Bool { fehler == nil }

    public init(zuNr: Int, fehler: String? = nil) {
        self.zuNr = zuNr
        self.fehler = fehler
    }
}

extension Quittung: Codable {
    enum CodingKeys: String, CodingKey {
        case zuNr = "zu_nr"
        case ok
        case fehler
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        zuNr = try c.decode(Int.self, forKey: .zuNr)
        let ok = try c.decode(Bool.self, forKey: .ok)
        let wort = try c.decodeIfPresent(String.self, forKey: .fehler)
        fehler = ok ? nil : (wort ?? "unbekannt")
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(zuNr, forKey: .zuNr)
        try c.encode(ok, forKey: .ok)
        try c.encodeIfPresent(fehler, forKey: .fehler)
    }
}

/// `standbild`: ein kleines Bild der Kamera (die Bytes hängen an, JPEG).
/// Auftrag VK9: Das Live-Bild besteht aus solchen einzelnen Bildern. Drei wahlweise Felder (ein altes Gerät ohne sie wird
/// weiter verstanden): `nummer` (fortlaufend je Kamera, ab 1), `aufnahme_ms` (Uhr der Kamera, als das Bild entstand; die
/// Regie rechnet es über den gemessenen Versatz um, wie `geraet_zeit_ms`) und `live` (ja = Teil des Live-Bilds).
public struct Standbild: Codable, Hashable, Sendable {
    public var breite: Int
    public var hoehe: Int
    public var nummer: Int?
    public var aufnahmeMs: Int?
    public var live: Bool?

    public init(breite: Int, hoehe: Int, nummer: Int? = nil, aufnahmeMs: Int? = nil, live: Bool? = nil) {
        self.breite = breite
        self.hoehe = hoehe
        self.nummer = nummer
        self.aufnahmeMs = aufnahmeMs
        self.live = live
    }

    enum CodingKeys: String, CodingKey {
        case breite
        case hoehe
        case nummer
        case aufnahmeMs = "aufnahme_ms"
        case live
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        breite = try c.decode(Int.self, forKey: .breite)
        hoehe = try c.decode(Int.self, forKey: .hoehe)
        nummer = try c.decodeIfPresent(Int.self, forKey: .nummer)
        aufnahmeMs = try c.decodeIfPresent(Int.self, forKey: .aufnahmeMs)
        live = try c.decodeIfPresent(Bool.self, forKey: .live)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(breite, forKey: .breite)
        try c.encode(hoehe, forKey: .hoehe)
        try c.encodeIfPresent(nummer, forKey: .nummer)
        try c.encodeIfPresent(aufnahmeMs, forKey: .aufnahmeMs)
        try c.encodeIfPresent(live, forKey: .live)
    }
}

/// `vorschau_stueck`: ein Stück der Vorschau-Datei eines Clips (die Bytes hängen an; Größe = `anhang_bytes`).
public struct VorschauStueck: Codable, Hashable, Sendable {
    public var clipId: Kennung
    /// Nummer des Stücks im Clip, ab 1.
    public var stueck: Int

    public init(clipId: Kennung, stueck: Int) {
        self.clipId = clipId
        self.stueck = stueck
    }

    enum CodingKeys: String, CodingKey {
        case clipId = "clip_id"
        case stueck
    }
}

/// Die Daten einer Nachricht, je Art.
public enum NachrichtInhalt: Hashable, Sendable {
    case hallo(Hallo)
    case willkommen(Willkommen)
    case tschuess
    case zustand(GeraetZustand)
    /// Frage nach der Uhr; t0 ist `zeit_ms` im Kopf.
    case uhrFrage
    case uhrAntwort(UhrAntwort)
    case befehl(Befehl)
    case quittung(Quittung)
    /// Ein Dreh-Ereignis des Kamera-Geräts, z. B. `aufnahme_start`.
    case ereignis(Ereignis)
    /// Das Clip-Dokument nach Ende der Aufnahme.
    case clip(Clip)
    case standbild(Standbild)
    case vorschauStueck(VorschauStueck)

    public var art: NachrichtArt {
        switch self {
        case .hallo: return .hallo
        case .willkommen: return .willkommen
        case .tschuess: return .tschuess
        case .zustand: return .zustand
        case .uhrFrage: return .uhrFrage
        case .uhrAntwort: return .uhrAntwort
        case .befehl: return .befehl
        case .quittung: return .quittung
        case .ereignis: return .ereignis
        case .clip: return .clip
        case .standbild: return .standbild
        case .vorschauStueck: return .vorschauStueck
        }
    }
}

/// Benannte Fehler beim Lesen und Schreiben von Nachrichten.
public enum NachrichtFehler: Error, Hashable, Sendable {
    /// Anderes `v` als 1: „Version passt nicht“.
    case versionPasstNicht(Int)
    /// Rahmen über 4 MB (Zahl = Größe in Bytes).
    case rahmenZuGross(Int)
    /// Kopf ist kein lesbares JSON oder ohne `v`, `art`, gültiges `anhang_bytes`.
    case kopfKaputt
    /// Bekannte Art, aber Daten passen nicht (Text = Art).
    case datenKaputt(String)
    /// Art unbekannt (nur beim Lesen einer einzelnen Nachricht; der Leser überspringt sie).
    case unbekannteArt(String)

    /// Text für Protokoll und Anzeige.
    public var text: String {
        switch self {
        case .versionPasstNicht(let v): return "Version passt nicht (\(v))"
        case .rahmenZuGross(let n): return "Nachricht zu groß (\(n) Bytes)"
        case .kopfKaputt: return "Nachricht nicht lesbar"
        case .datenKaputt(let art): return "Daten passen nicht (\(art))"
        case .unbekannteArt(let art): return "Unbekannte Nachricht (\(art))"
        }
    }
}

/// Eine Nachricht zwischen zwei Geräten.
public struct Nachricht: Hashable, Sendable {
    /// Version des Nachrichten-Formats.
    public static let version = 1

    public var von: Kennung
    public var nr: Int
    /// Uhr des Absenders beim Senden, in ms.
    public var zeitMs: Int
    public var inhalt: NachrichtInhalt
    /// Bytes, die an der Nachricht hängen (Standbild, Vorschau-Stück); sonst leer.
    public var anhang: Data

    public var art: NachrichtArt { inhalt.art }

    public init(von: Kennung, nr: Int, zeitMs: Int, inhalt: NachrichtInhalt, anhang: Data = Data()) {
        self.von = von
        self.nr = nr
        self.zeitMs = zeitMs
        self.inhalt = inhalt
        self.anhang = anhang
    }

    /// Nur der Kopf als JSON (eine Zeile, Schlüssel sortiert; ohne Anhang).
    public func kopfJSON() throws -> Data {
        let kodierer = JSONEncoder()
        kodierer.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try kodierer.encode(self)
    }

    /// Liest einen Kopf (z. B. eine Zeile einer Gesprächs-Datei). Der Anhang bleibt leer.
    public static func lesen(kopf: Data) throws -> Nachricht {
        let probe: KopfProbe
        do {
            probe = try JSONDecoder().decode(KopfProbe.self, from: kopf)
        } catch {
            throw NachrichtFehler.kopfKaputt
        }
        guard probe.v == version else { throw NachrichtFehler.versionPasstNicht(probe.v) }
        guard let art = NachrichtArt(rawValue: probe.art) else { throw NachrichtFehler.unbekannteArt(probe.art) }
        do {
            return try JSONDecoder().decode(Nachricht.self, from: kopf)
        } catch {
            throw NachrichtFehler.datenKaputt(art.rawValue)
        }
    }
}

/// Das Mindeste eines Kopfs, um über ihn zu entscheiden (Version, Art, Länge des Anhangs).
struct KopfProbe: Decodable {
    var v: Int
    var art: String
    var anhangBytes: Int?

    enum CodingKeys: String, CodingKey {
        case v
        case art
        case anhangBytes = "anhang_bytes"
    }
}

extension Nachricht: Codable {
    enum CodingKeys: String, CodingKey {
        case v
        case art
        case von
        case nr
        case zeitMs = "zeit_ms"
        case daten
        case anhangBytes = "anhang_bytes"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let v = try c.decode(Int.self, forKey: .v)
        guard v == Nachricht.version else { throw NachrichtFehler.versionPasstNicht(v) }
        let artText = try c.decode(String.self, forKey: .art)
        guard let art = NachrichtArt(rawValue: artText) else { throw NachrichtFehler.unbekannteArt(artText) }
        von = try c.decode(Kennung.self, forKey: .von)
        nr = try c.decode(Int.self, forKey: .nr)
        zeitMs = try c.decode(Int.self, forKey: .zeitMs)
        anhang = Data()
        switch art {
        case .hallo: inhalt = .hallo(try c.decode(Hallo.self, forKey: .daten))
        case .willkommen: inhalt = .willkommen(try c.decode(Willkommen.self, forKey: .daten))
        case .tschuess: inhalt = .tschuess
        case .zustand: inhalt = .zustand(try c.decode(GeraetZustand.self, forKey: .daten))
        case .uhrFrage: inhalt = .uhrFrage
        case .uhrAntwort: inhalt = .uhrAntwort(try c.decode(UhrAntwort.self, forKey: .daten))
        case .befehl: inhalt = .befehl(try c.decode(Befehl.self, forKey: .daten))
        case .quittung: inhalt = .quittung(try c.decode(Quittung.self, forKey: .daten))
        case .ereignis: inhalt = .ereignis(try c.decode(Ereignis.self, forKey: .daten))
        case .clip: inhalt = .clip(try c.decode(Clip.self, forKey: .daten))
        case .standbild: inhalt = .standbild(try c.decode(Standbild.self, forKey: .daten))
        case .vorschauStueck: inhalt = .vorschauStueck(try c.decode(VorschauStueck.self, forKey: .daten))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Nachricht.version, forKey: .v)
        try c.encode(art.rawValue, forKey: .art)
        try c.encode(von, forKey: .von)
        try c.encode(nr, forKey: .nr)
        try c.encode(zeitMs, forKey: .zeitMs)
        if !anhang.isEmpty { try c.encode(anhang.count, forKey: .anhangBytes) }
        switch inhalt {
        case .hallo(let d): try c.encode(d, forKey: .daten)
        case .willkommen(let d): try c.encode(d, forKey: .daten)
        case .tschuess, .uhrFrage: try c.encode([String: Int](), forKey: .daten)
        case .zustand(let d): try c.encode(d, forKey: .daten)
        case .uhrAntwort(let d): try c.encode(d, forKey: .daten)
        case .befehl(let d): try c.encode(d, forKey: .daten)
        case .quittung(let d): try c.encode(d, forKey: .daten)
        case .ereignis(let d): try c.encode(d, forKey: .daten)
        case .clip(let d): try c.encode(d, forKey: .daten)
        case .standbild(let d): try c.encode(d, forKey: .daten)
        case .vorschauStueck(let d): try c.encode(d, forKey: .daten)
        }
    }
}

/// Stempelt die Nachrichten eines Absenders: eigene Kennung und fortlaufende `nr` ab 1.
public struct Absender: Hashable, Sendable {
    public let von: Kennung
    public private(set) var naechsteNr: Int

    public init(von: Kennung, naechsteNr: Int = 1) {
        self.von = von
        self.naechsteNr = naechsteNr
    }

    /// Neue Nachricht mit der nächsten Nummer; `zeitMs` ist die eigene Uhr jetzt.
    public mutating func nachricht(_ inhalt: NachrichtInhalt, zeitMs: Int, anhang: Data = Data()) -> Nachricht {
        defer { naechsteNr += 1 }
        return Nachricht(von: von, nr: naechsteNr, zeitMs: zeitMs, inhalt: inhalt, anhang: anhang)
    }
}
