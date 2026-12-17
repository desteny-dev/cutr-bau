import Foundation

/// `erwartet.json`: was nach dem Import in Resolve stehen muss, alles in ganzen Bildern.
/// Daran wird der Import gemessen (pc/RESOLVE_PRUEFUNG.md, pc/export_pruefen.mjs).
public struct Erwartet: Codable, Hashable, Sendable {
    public struct ClipAngabe: Codable, Hashable, Sendable {
        public var dateiname: String
        /// So heißt der Clip in Resolve.
        public var name: String
        public var dauerBilder: Int
        public var geraet: KameraBuchstabe

        enum CodingKeys: String, CodingKey {
            case dateiname, name, geraet
            case dauerBilder = "dauer_bilder"
        }
    }

    public struct StueckAngabe: Codable, Hashable, Sendable {
        public var nummer: Int
        public var name: String
        public var clip: String
        /// Erstes Bild im Clip.
        public var quelleVon: Int
        /// Bild nach dem letzten (quelle_von + laenge).
        public var quelleBis: Int
        public var laenge: Int
        /// Erstes Bild auf der Timeline (ab 0).
        public var platz: Int
        /// Spur ab 1 (unten).
        public var spur: Int
        /// Ton aus.
        public var stumm: Bool

        enum CodingKeys: String, CodingKey {
            case nummer, name, clip, laenge, platz, spur, stumm
            case quelleVon = "quelle_von"
            case quelleBis = "quelle_bis"
        }
    }

    /// Ein Gerät und die Clips, die von ihm kommen müssen.
    public struct GeraetAngabe: Codable, Hashable, Sendable {
        public var buchstabe: KameraBuchstabe
        public var dateien: [String]
    }

    public struct StelleAngabe: Codable, Hashable, Sendable {
        public var stueck: Int
        public var bild: Int
    }

    public struct MarkerAngabe: Codable, Hashable, Sendable {
        public var name: String
        public var art: SchnittMarkerArt
        /// `timeline` oder `clip` (Stelle im Clip, auch außerhalb des Schnitts).
        public var ort: String
        /// Bild auf der Timeline; nur bei Ort `timeline`.
        public var bild: Int?
        public var clip: String
        public var bildImClip: Int
        /// Alle Stellen, an denen der Marker auf der Timeline zu sehen ist.
        public var timeline: [StelleAngabe]

        enum CodingKeys: String, CodingKey {
            case name, art, ort, bild, clip, timeline
            case bildImClip = "bild_im_clip"
        }
    }

    public var fcpxmlFassung: String
    public var name: String
    public var bildrate: Int
    public var breite: Int
    public var hoehe: Int
    public var dauerBilder: Int
    public var fehlendeMedien: Int
    public var clips: [ClipAngabe]
    /// Je Gerät (nach Buchstabe) die erwarteten Clips.
    public var geraete: [GeraetAngabe]
    public var stuecke: [StueckAngabe]
    public var marker: [MarkerAngabe]

    enum CodingKeys: String, CodingKey {
        case name, bildrate, breite, hoehe, clips, geraete, stuecke, marker
        case fcpxmlFassung = "fcpxml_fassung"
        case dauerBilder = "dauer_bilder"
        case fehlendeMedien = "fehlende_medien"
    }

    public init(_ plan: Schnittplan) {
        fcpxmlFassung = FCPXML.fassung
        name = plan.name
        bildrate = plan.bildrate
        breite = plan.breite
        hoehe = plan.hoehe
        dauerBilder = plan.dauerBilder
        fehlendeMedien = 0
        clips = plan.clips.map {
            ClipAngabe(dateiname: $0.dateiname, name: $0.name, dauerBilder: $0.dauerBilder, geraet: $0.geraet)
        }
        let buchstaben: [KameraBuchstabe] = Set(plan.clips.map(\.geraet)).sorted { $0.rawValue < $1.rawValue }
        geraete = buchstaben
            .map { buchstabe in
                GeraetAngabe(
                    buchstabe: buchstabe,
                    dateien: plan.clips.filter { $0.geraet == buchstabe }.map(\.dateiname).sorted())
            }
        stuecke = plan.stuecke.map {
            StueckAngabe(
                nummer: $0.nummer, name: $0.name, clip: $0.clip,
                quelleVon: $0.quelleVon, quelleBis: $0.quelleBis, laenge: $0.laenge, platz: $0.platz,
                spur: $0.spur, stumm: $0.stumm)
        }
        marker = plan.marker.map { marker in
            MarkerAngabe(
                name: marker.name, art: marker.art, ort: marker.ort.rawValue,
                bild: marker.ort == .timeline ? marker.stellen.first?.bild : nil,
                clip: marker.clip, bildImClip: marker.bildImClip,
                timeline: marker.stellen.map { StelleAngabe(stueck: $0.stueck, bild: $0.bild) })
        }
    }

    /// Als JSON-Text (Schlüssel sortiert, eingerückt).
    public func json() throws -> Data {
        try Kodierung.schreiben(self)
    }
}

/// Beide Ausgaben des Exports auf einmal.
public enum Export {
    /// Dateinamen im Ausgabe-Ordner.
    public static let schnittDatei = "schnitt.fcpxml"
    public static let erwartetDatei = "erwartet.json"

    public static func dateien(_ liste: Schnittliste, medienOrdner: String? = nil) throws -> (fcpxml: String, erwartet: Data) {
        let plan = try Schnittplan(liste)
        return (FCPXML.text(plan, medienOrdner: medienOrdner), try Erwartet(plan).json())
    }
}
