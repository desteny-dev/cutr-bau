import Foundation

/// Eine Zeile je Post im Modus „Zahlen“: „YT · Day 11 · Langvideo · Mo 18:00 · 1,2k“.
public struct PostZeile: Hashable, Sendable {
    public var plattform: Plattform
    /// YT · IG · TT · PI
    public var kuerzel: String
    /// „Day 11 · Langvideo“
    public var bezeichnung: String
    /// „Mo 18:00“ (Europe/Vienna); älter als 6 Tage „3.12.“
    public var zeitText: String
    /// Aufrufe im Kurz-Format bzw. „–“.
    public var aufrufeText: String
    public var link: String?
    public var postZeit: Zeitpunkt
}

extension Plattform {
    /// Kürzel für die Post-Zeilen.
    public var kuerzel: String {
        switch self {
        case .youtube: return "YT"
        case .instagram: return "IG"
        case .tiktok: return "TT"
        case .pinterest: return "PI"
        }
    }
}

extension VideoArt {
    /// Name der Art in der Oberfläche.
    public var name: String {
        switch self {
        case .langvideo: return "Langvideo"
        case .short: return "Short"
        case .bild: return "Bild"
        }
    }
}

extension Zahlen {
    /// Bis so viele Kalender-Tage zurück steht der Wochentag, sonst das Datum.
    public static let wochentagBisTage = 6

    /// Die Post-Zeilen, früheste Post-Zeit zuerst.
    /// - Parameters:
    ///   - name: Kurzname des Videos, z. B. „Day 11“ (die Oberfläche gibt ihn mit).
    ///   - jetzt: für „Wochentag oder Datum“; der Kern liest nie die Uhr.
    public static func postZeilen(
        _ antwort: ZahlenAntwort, name: String, art: VideoArt, jetzt: Zeitpunkt,
        zeitzone: TimeZone = Takt.standardZeitzone
    ) -> [PostZeile] {
        let geordnet = antwort.plattformen.enumerated()
            .sorted { $0.element.postZeit != $1.element.postZeit ? $0.element.postZeit < $1.element.postZeit : $0.offset < $1.offset }
            .map(\.element)
        return geordnet.map { post in
            PostZeile(
                plattform: post.plattform,
                kuerzel: post.plattform.kuerzel,
                bezeichnung: "\(name) · \(art.name)",
                zeitText: zeitText(post.postZeit, jetzt: jetzt, zeitzone: zeitzone),
                aufrufeText: ZahlenText.kurz(post.letzter?.aufrufe),
                link: post.link,
                postZeit: post.postZeit)
        }
    }

    /// „Mo 18:00“, wenn der Tag des Posts höchstens 6 Kalender-Tage vor heute liegt (in der Zeitzone), sonst „3.12.“.
    public static func zeitText(_ zeit: Zeitpunkt, jetzt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone) -> String {
        let post = Ortszeit(zeitpunkt: zeit, zeitzone: zeitzone)
        let abstand = Kalendertag(zeitpunkt: jetzt, zeitzone: zeitzone).tagNummer - post.tag.tagNummer
        if (0...wochentagBisTage).contains(abstand) {
            return post.wochentagName + " " + post.uhrzeit
        }
        return "\(post.tag.tag).\(post.tag.monat)."
    }
}
