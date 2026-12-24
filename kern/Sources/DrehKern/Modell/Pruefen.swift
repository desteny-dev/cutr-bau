import Foundation

// FKA (M5): dieselben Grenzen wie das Daten-Format in `schema/`, geprüft, bevor ein Schritt in die Schlange kommt
// und bevor ein Ereignis gesendet wird. Jeder Mangel sagt in Alltagssprache, was fehlt.
// Das Daten-Format ist die Quelle; diese Datei spiegelt seine Grenzen an einer Stelle. Der Test `PruefenTests`
// vergleicht beide an allen Beispielen und Proben.
// Nicht hier: Kennung (immer klein), Zeitpunkt (immer mit ms) und feste Auswahlen (Enum) – der Kern schreibt sie
// immer richtig; was sich nicht lesen lässt, scheitert schon beim Lesen.

/// Ein Mangel eines Dokuments: wo (`pfad`, aus Feldnamen und Kennungen, bleibt gleich) und was (`text`, für Jonathan).
public struct Mangel: Hashable, Sendable {
    public var pfad: String
    public var text: String

    public init(pfad: String, text: String) {
        self.pfad = pfad
        self.text = text
    }
}

// MARK: - Grenzen (wie in schema/)

enum Grenzen {
    /// Wie das Format „uri“ des Daten-Formats (ajv-formats): Schema aus Buchstabe, dann Buchstaben, Ziffern, + - .,
    /// dann „:“ und ein nicht leerer Rest aus Zeichen, die in einem Link erlaubt sind (%-Zeichen mit zwei Hex-Ziffern,
    /// höchstens ein #).
    static func istLink(_ text: String) -> Bool {
        let z = Array(text.utf8)
        guard let doppelpunkt = z.firstIndex(of: UInt8(ascii: ":")), doppelpunkt > 0, istBuchstabe(z[0]) else { return false }
        for c in z[1..<doppelpunkt] {
            guard istBuchstabe(c) || istZiffer(c) || c == UInt8(ascii: "+") || c == UInt8(ascii: "-") || c == UInt8(ascii: ".")
            else { return false }
        }
        let rest = Array(z[(doppelpunkt + 1)...])
        guard !rest.isEmpty else { return false }
        var rauten = 0
        var i = 0
        while i < rest.count {
            let c = rest[i]
            if c == UInt8(ascii: "%") {
                guard i + 2 < rest.count, istHex(rest[i + 1]), istHex(rest[i + 2]) else { return false }
                i += 3
                continue
            }
            if c == UInt8(ascii: "#") { rauten += 1 }
            guard istBuchstabe(c) || istZiffer(c) || linkZeichen.contains(c) else { return false }
            i += 1
        }
        return rauten <= 1
    }

    /// Kennung als Text, wie das Daten-Format sie will (UUID, klein geschrieben).
    static func istKennung(_ text: String) -> Bool {
        Kennung(text: text)?.text == text
    }

    private static let linkZeichen: Set<UInt8> = Set("-._~!$&'()*+,;=:@/?#[]".utf8)

    private static func istBuchstabe(_ c: UInt8) -> Bool {
        (c >= UInt8(ascii: "a") && c <= UInt8(ascii: "z")) || (c >= UInt8(ascii: "A") && c <= UInt8(ascii: "Z"))
    }

    private static func istZiffer(_ c: UInt8) -> Bool { c >= UInt8(ascii: "0") && c <= UInt8(ascii: "9") }

    private static func istHex(_ c: UInt8) -> Bool {
        istZiffer(c) || (c >= UInt8(ascii: "a") && c <= UInt8(ascii: "f")) || (c >= UInt8(ascii: "A") && c <= UInt8(ascii: "F"))
    }
}

/// Sammelt Mängel (intern).
struct MaengelListe {
    private(set) var alle: [Mangel] = []

    mutating func wenn(_ bedingung: Bool, _ pfad: String, _ text: String) {
        if bedingung { alle.append(Mangel(pfad: pfad, text: text)) }
    }

    mutating func kopf(schemaVersion: Int, version: Int?) {
        wenn(schemaVersion != Kodierung.schemaVersion, "schema_version",
             "Diese Daten haben ein anderes Daten-Format (\(schemaVersion)) als die App (\(Kodierung.schemaVersion)).")
        if let version { wenn(version < 1, "version", "Die Versions-Nummer fehlt.") }
    }

    mutating func link(_ link: String?, _ pfad: String) {
        guard let link else { return }
        if link.isEmpty {
            alle.append(Mangel(pfad: pfad, text: "Der Link ist leer."))
        } else if !Grenzen.istLink(link) {
            let ohneSchema = !link.utf8.contains(UInt8(ascii: ":"))
            alle.append(Mangel(pfad: pfad, text: ohneSchema
                ? "Der Link „\(link)“ ist nicht vollständig – er muss z. B. mit https:// beginnen."
                : "Der Link „\(link)“ enthält Zeichen, die in einem Link nicht gehen (z. B. Leerzeichen)."))
        }
    }

    mutating func takt(_ takt: TaktZiel?, _ pfad: String) {
        guard let takt else { return }
        wenn(takt.anzahl < 0, pfad + "/anzahl", "Der Takt darf nicht unter 0 liegen.")
    }

    mutating func postEinstellungen(_ e: PostEinstellungen?, _ pfad: String) {
        guard let e else { return }
        wenn(e.playlist?.isEmpty == true, pfad + "/playlist", "Die Playlist ist leer.")
        wenn(e.kategorie?.isEmpty == true, pfad + "/kategorie", "Die Kategorie ist leer.")
        wenn(e.pinnwand?.isEmpty == true, pfad + "/pinnwand", "Die Pinnwand ist leer.")
        link(e.link, pfad + "/link")
    }
}

// MARK: - Je Dokument

extension Kanal {
    /// Was dem Kanal fehlt, damit das Daten-Format ihn annimmt (leer = in Ordnung).
    public var maengel: [Mangel] {
        var m = MaengelListe()
        m.kopf(schemaVersion: schemaVersion, version: version)
        m.wenn(name.isEmpty, "name", "Der Name des Kanals fehlt.")
        m.wenn(spracheVideos.count < 2, "sprache_videos", "Die Sprache der Videos fehlt (z. B. de).")
        m.wenn(tempoWoerterProMinute < 1, "tempo_woerter_pro_minute", "Das Sprech-Tempo muss mindestens 1 Wort pro Minute sein.")
        m.takt(taktEinzeln, "takt_einzeln")
        for v in verbindungen {
            let pfad = "verbindungen/" + v.plattform.rawValue
            m.wenn(v.name?.isEmpty == true, pfad + "/name", "Der Konto-Name bei \(v.plattform.rawValue) fehlt.")
            m.link(v.link, pfad + "/link")
            m.postEinstellungen(v.voreinstellungen, pfad + "/voreinstellungen")
        }
        return m.alle
    }
}

extension Format {
    /// Was dem Format fehlt, damit das Daten-Format es annimmt (leer = in Ordnung).
    public var maengel: [Mangel] {
        var m = MaengelListe()
        m.kopf(schemaVersion: schemaVersion, version: version)
        m.wenn(name.isEmpty, "name", "Der Name des Formats fehlt.")
        m.wenn(!Format.istGueltigesKuerzel(kuerzel), "kuerzel", "Das Kürzel muss aus 1 bis 3 Großbuchstaben bestehen (z. B. D).")
        m.takt(taktZiel, "takt_ziel")
        m.wenn(vorlage.zielLaengeMs < 0, "vorlage/ziel_laenge_ms", "Die Ziel-Länge darf nicht unter 0 liegen.")
        return m.alle
    }
}

extension Ort {
    /// Was dem Ort fehlt, damit das Daten-Format es annimmt (leer = in Ordnung). Dazu zwei Regeln des Kerns, die das Schema
    /// nicht ausdrückt: Breite und Länge nur zusammen; ein Ort steht nicht unter sich selbst.
    public var maengel: [Mangel] {
        var m = MaengelListe()
        m.kopf(schemaVersion: schemaVersion, version: version)
        m.wenn(name.isEmpty, "name", "Der Name des Ortes fehlt.")
        m.wenn(ueberId == id, "ueber_id", "Ein Ort kann nicht unter sich selbst stehen.")
        m.wenn((breite == nil) != (laenge == nil), "lat", "Breite und Länge gehören zusammen.")
        if let breite { m.wenn(!(-90.0...90.0).contains(breite), "lat", "Die Breite liegt zwischen -90 und 90.") }
        if let laenge { m.wenn(!(-180.0...180.0).contains(laenge), "lon", "Die Länge liegt zwischen -180 und 180.") }
        return m.alle
    }
}

extension Video {
    /// Was dem Video fehlt, damit das Daten-Format es annimmt (leer = in Ordnung).
    public var maengel: [Mangel] {
        var m = MaengelListe()
        m.kopf(schemaVersion: schemaVersion, version: version)
        m.wenn(titel.isEmpty, "titel", "Der Titel fehlt.")
        if let kurztitel {
            m.wenn(!Kurztitel.istGueltig(kurztitel), "kurztitel",
                   "Der Kurztitel muss ein Wort mit 1 bis \(Kurztitel.hoechstens) Zeichen sein.")
        }
        m.wenn((zielLaengeMs ?? 0) < 0, "ziel_laenge_ms", "Die Ziel-Länge darf nicht unter 0 liegen.")
        m.wenn((folgeNummer ?? 1) < 1, "folge_nummer", "Die Nummer der Folge muss mindestens 1 sein.")
        for post in posts {
            m.link(post.link, "posts/" + post.plattform.rawValue + "/link")
        }
        return m.alle
    }
}

extension Plan {
    /// Was dem Plan fehlt, damit das Daten-Format ihn annimmt (leer = in Ordnung).
    public var maengel: [Mangel] {
        var m = MaengelListe()
        m.kopf(schemaVersion: schemaVersion, version: version)
        for abschnitt in abschnitte {
            let a = "abschnitte/" + abschnitt.id.text
            m.wenn(abschnitt.titel.isEmpty, a + "/titel", "Ein Abschnitt hat keinen Titel.")
            m.wenn(!(1...5).contains(abschnitt.farbe), a + "/farbe", "Die Farbe von „\(abschnitt.titel)“ muss 1 bis 5 sein.")
            m.wenn(abschnitt.zielDauerMs < 0, a + "/ziel_dauer_ms", "Die Ziel-Dauer von „\(abschnitt.titel)“ darf nicht unter 0 liegen.")
            for teil in abschnitt.teile {
                let t = a + "/teile/" + teil.id.text
                let name = teil.titel.isEmpty ? "einem Teil" : "„\(teil.titel)“"
                m.wenn(teil.titel.isEmpty, t + "/titel", "Ein Teil in „\(abschnitt.titel)“ hat keinen Titel.")
                m.wenn(teil.text.contains(where: \.isEmpty), t + "/text", "Im Text von \(name) ist eine leere Zeile.")
                m.wenn(teil.stichworte.contains(where: \.isEmpty), t + "/stichworte", "Ein Stichwort von \(name) ist leer.")
                m.wenn(teil.marker.contains(where: { $0.text.isEmpty }), t + "/marker", "Ein Marker in \(name) hat keinen Text.")
                m.wenn(teil.marker.contains(where: { ($0.stelleMs ?? 0) < 0 }), t + "/marker/stelle_ms",
                       "Ein Marker in \(name) liegt vor dem Anfang des Teils.")
                m.wenn((teil.festeDauerMs ?? 0) < 0, t + "/feste_dauer_ms", "Die Dauer von \(name) darf nicht unter 0 liegen.")
                for unterAbschnitt in teil.abschnitte ?? [] {
                    m.wenn(unterAbschnitt.abSatz < 0, t + "/abschnitte/" + unterAbschnitt.id.text + "/ab_satz",
                           "Ein Abschnitt in \(name) beginnt vor dem ersten Satz.")
                }
            }
        }
        return m.alle
    }
}

extension Dreh {
    /// Was dem Dreh fehlt, damit das Daten-Format ihn annimmt (leer = in Ordnung).
    public var maengel: [Mangel] {
        var m = MaengelListe()
        m.kopf(schemaVersion: schemaVersion, version: nil)
        m.wenn(nummer < 1, "nummer", "Die Nummer des Drehs muss mindestens 1 sein.")
        if art == .frei {
            m.wenn(!teilIds.isEmpty, "teil_ids", "Ein freier Dreh hat keine Teile.")
            m.wenn(videoId != nil, "video_id", "Ein freier Dreh gehört zu keinem Video.")
        } else {
            m.wenn(videoId == nil, "video_id", "Der Dreh gehört zu keinem Video.")
        }
        if art == .dynamisch {
            m.wenn(!teilIds.isEmpty, "teil_ids", "Ein dynamischer Dreh hat keine Teile: Der Bereich steht in jeder Aufnahme.")
        }
        return m.alle
    }
}

extension Ereignis {
    /// Was dem Ereignis fehlt, damit das Daten-Format es annimmt (leer = in Ordnung).
    public var maengel: [Mangel] {
        var m = MaengelListe()
        m.kopf(schemaVersion: schemaVersion, version: nil)
        m.wenn(zeitMs < 0, "zeit_ms", "Die Zeit des Ereignisses liegt vor dem Start des Drehs.")
        let geraet = daten[DatenSchluessel.geraetId]
        let geraetFehlt = !(geraet?.textWert.map(Grenzen.istKennung) ?? false)
        switch art {
        case .geraetDa:
            m.wenn(geraetFehlt, "daten/geraet_id", "Das Gerät fehlt.")
            let buchstabe = daten[DatenSchluessel.buchstabe]?.textWert.flatMap(KameraBuchstabe.init(rawValue:))
            m.wenn(buchstabe == nil, "daten/buchstabe", "Der Buchstabe des Geräts fehlt (A bis D).")
        case .geraetWeg, .kameraGewaehlt:
            m.wenn(geraetFehlt, "daten/geraet_id", "Das Gerät fehlt.")
        case .uhrGemessen:
            m.wenn(geraetFehlt, "daten/geraet_id", "Das Gerät fehlt.")
            m.wenn(daten[DatenSchluessel.versatzMs]?.ganzzahl == nil, "daten/versatz_ms", "Der Versatz der Uhr fehlt.")
            let genauigkeit = daten[DatenSchluessel.genauigkeitMs]?.ganzzahl
            m.wenn((genauigkeit ?? -1) < 0, "daten/genauigkeit_ms", "Die Genauigkeit der Uhr fehlt.")
        // Dynamischer Dreh (DA01), Inhalt: DynamischerDreh.swift.
        case .aufnahmeStart:
            m.aufnahmeStartDynamisch(daten)
        case .besterTake:
            m.besterTakeDynamisch(daten)
        case .takesErkannt:
            m.takesErkanntMaengel(daten)
        case .takeGrenzen:
            m.takeGrenzenMaengel(daten)
        case .takeVerworfen:
            m.takeVerworfenMaengel(daten)
        case .pruefenGeloest:
            m.pruefenGeloestMaengel(daten)
        case .takeKamera:
            m.takeKameraMaengel(daten)
        case .grenze:
            m.grenzeMaengel(daten)
        case .takeBewertet:
            m.takeBewertetMaengel(daten)
        case .takeWoerter:
            m.takeWoerterMaengel(daten)
        default:
            break
        }
        return m.alle
    }
}

extension Dokument {
    /// Was dem Dokument fehlt, damit das Daten-Format es annimmt (leer = in Ordnung).
    public var maengel: [Mangel] {
        switch self {
        case .kanal(let d): return d.maengel
        case .format(let d): return d.maengel
        case .video(let d): return d.maengel
        case .plan(let d): return d.maengel
        case .dreh(let d): return d.maengel
        case .schnitt(let d): return d.maengel
        case .postblatt: return []
        case .ort(let d): return d.maengel
        }
    }
}
