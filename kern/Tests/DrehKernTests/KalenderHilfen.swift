import Foundation
@testable import DrehKern

/// Der erfundene Beispiel-Kanal für den Kalender (`beispiele/kalender/`, Erzeuger `werkzeug/kalender_erzeugen.mjs`).
/// Heute ist Donnerstag, 10.12.2026.
struct KalenderBeispiel {
    var formate: [Format]
    var videos: [String: Video]

    static let ordner: URL = Beispiele.ordner.deletingLastPathComponent().appendingPathComponent("kalender")

    static let heute = Kalendertag(jahr: 2026, monat: 12, tag: 10)

    static func dateien(_ ding: String) throws -> [URL] {
        try FileManager.default
            .contentsOfDirectory(at: ordner.appendingPathComponent(ding), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func laden() throws -> KalenderBeispiel {
        var videos: [String: Video] = [:]
        for datei in try dateien("video") {
            videos[datei.deletingPathExtension().lastPathComponent] =
                try Kodierung.lesen(Video.self, aus: Data(contentsOf: datei))
        }
        let formate = try dateien("format").map { try Kodierung.lesen(Format.self, aus: Data(contentsOf: $0)) }
        return KalenderBeispiel(formate: formate, videos: videos)
    }

    var alleVideos: [Video] { videos.values.sorted { $0.id < $1.id } }

    func video(_ name: String) -> Video { videos[name]! }

    /// Name der Beispiel-Datei eines Videos (für lesbare Vergleiche).
    func name(_ video: Video) -> String {
        videos.first { $0.value.id == video.id }?.key ?? video.id.text
    }

    func kalender(heute: Kalendertag = KalenderBeispiel.heute) -> Kalender {
        Kalender(videos: alleVideos, formate: formate, heute: heute)
    }

    func kurztitel(_ name: String) -> String {
        Kurztitel.anzeige(von: video(name), formate: formate, videos: alleVideos)
    }
}

/// Kurze Schreibweisen für die Kalender-Tests.
enum K {
    static let kanal = Kennung(text: "00000000-0000-4000-8000-00000000000a")!
    static let wien = TimeZone(identifier: "Europe/Vienna")!
    static let utc = TimeZone(secondsFromGMT: 0)!

    /// „2026-12-10“ → Kalendertag.
    static func tag(_ text: String) -> Kalendertag { Kalendertag(text: text)! }

    /// „2026-12-10T22:30:00.000Z“ → Zeitpunkt.
    static func zeit(_ text: String) -> Zeitpunkt { Zeitpunkt(text: text)! }

    /// Ein erfundenes Video (angelegt am 1.1.1970, damit kein Test die Uhr braucht).
    static func video(
        _ titel: String,
        formatId: Kennung? = nil,
        kurztitel: String? = nil,
        art: VideoArt = .langvideo,
        folgeNummer: Int? = nil,
        originalId: Kennung? = nil,
        termin: String? = nil,
        posts: [Post] = [],
        geloeschtAm: Zeitpunkt? = nil
    ) -> Video {
        Video(
            kanalId: kanal, formatId: formatId, titel: titel, kurztitel: kurztitel, art: art,
            folgeNummer: folgeNummer, originalId: originalId, termin: termin.map { tag($0) }, posts: posts,
            angelegtAm: Zeitpunkt(millisekunden: 0), geloeschtAm: geloeschtAm)
    }

    static func post(_ plattform: Plattform, _ zeit: String) -> Post {
        Post(plattform: plattform, zeit: K.zeit(zeit))
    }
}
