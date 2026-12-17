import Foundation

/// Folge-Plakette eines Videos: Text (Video-Kürzel, z. B. „D12“) und Folge-Ton 1–5.
public struct Plakette: Hashable, Sendable {
    public var text: String
    public var ton: Int

    public init(text: String, ton: Int) {
        self.text = text
        self.ton = ton
    }
}

/// Folge-Farben: fünf Töne, danach Wiederholung; Nachbarfolgen sind nie gleich.
/// Getrennt von den Format-Farben.
public enum FolgeFarbe {
    public static let anzahlToene = 5

    /// Kürzel für Videos ohne Format.
    public static let kuerzelEinzeln = "E"

    /// Ton 1–5 = ((Folge-Nummer − 1) mod 5) + 1.
    public static func ton(folgeNummer: Int) -> Int {
        (((folgeNummer - 1) % anzahlToene) + anzahlToene) % anzahlToene + 1
    }

    /// Ton eines Videos; ein Short erbt den Ton seines Originals. Nil ohne Folge-Nummer.
    public static func ton(von video: Video, videos: [Video]) -> Int? {
        guard let nummer = stammVideo(von: video, videos: videos).folgeNummer else { return nil }
        return ton(folgeNummer: nummer)
    }

    /// Video-Kürzel = Format-Kürzel + Folge-Nummer (D13); ohne Format `E` + laufende Nummer.
    /// Ein Short trägt das Kürzel seines Originals. Nil ohne Folge-Nummer oder bei unbekanntem Format.
    public static func kuerzel(von video: Video, formate: [Format], videos: [Video]) -> String? {
        let stamm = stammVideo(von: video, videos: videos)
        guard let nummer = stamm.folgeNummer else { return nil }
        guard let formatId = stamm.formatId else { return kuerzelEinzeln + String(nummer) }
        guard let format = formate.first(where: { $0.id == formatId }) else { return nil }
        return format.kuerzel + String(nummer)
    }

    /// Laufende Nummer eines Shorts unter den Shorts desselben Originals (ab 1), nach Anlage-Zeit; die im Papierkorb
    /// zählen mit, damit sich die Namen schon gedrehter oder gerenderter Dateien nie verschieben.
    /// Nil, wenn das Video kein Short mit Original ist. Diese Rechnung steht nur hier (Datei-Vorschlag und Dateikürzel).
    public static func shortNummer(von video: Video, videos: [Video]) -> Int? {
        guard video.art == .short, let originalId = video.originalId else { return nil }
        var alle = videos
        if !alle.contains(where: { $0.id == video.id }) { alle.append(video) }
        let geschwister = alle
            .filter { $0.art == .short && $0.originalId == originalId }
            .sorted { ($0.angelegtAm, $0.id) < ($1.angelegtAm, $1.id) }
        guard let platz = geschwister.firstIndex(where: { $0.id == video.id }) else { return nil }
        return platz + 1
    }

    /// Kürzel für die Namen der Dateien eines Videos (Clips `<Kürzel>_L01_D_001.mov`, Ordner `Dreh_<Kürzel>_<Tag>`):
    /// beim Langvideo sein Video-Kürzel (`D13`), bei einem Short das seines Originals und `S<Nummer>` (`D13S1`).
    /// So tragen Original und Short nie denselben Dateinamen (FP2 M7), und es bleibt ein gültiges Clip-Kürzel.
    /// Nil ohne Folge-Nummer oder bei unbekanntem Format.
    public static func dateiKuerzel(von video: Video, formate: [Format], videos: [Video]) -> String? {
        guard let kuerzel = kuerzel(von: video, formate: formate, videos: videos) else { return nil }
        guard let nummer = shortNummer(von: video, videos: videos) else { return kuerzel }
        return kuerzel + shortMarke + String(nummer)
    }

    /// Der Buchstabe vor der Short-Nummer im Dateikürzel.
    public static let shortMarke = "S"

    /// Plakette (Text = Video-Kürzel, Ton = Folge-Ton). Nil, wenn das Video keine Folge hat.
    public static func plakette(von video: Video, formate: [Format], videos: [Video]) -> Plakette? {
        guard let text = kuerzel(von: video, formate: formate, videos: videos),
              let farbton = ton(von: video, videos: videos)
        else { return nil }
        return Plakette(text: text, ton: farbton)
    }

    /// Folgt den Verweisen auf das Original bis zum Langvideo (höchstens 10 Schritte, gegen Kreise).
    static func stammVideo(von video: Video, videos: [Video]) -> Video {
        var aktuell = video
        var schritte = 0
        while let originalId = aktuell.originalId, schritte < 10,
              let original = videos.first(where: { $0.id == originalId }) {
            aktuell = original
            schritte += 1
        }
        return aktuell
    }
}
