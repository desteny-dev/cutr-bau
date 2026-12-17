import Foundation

/// Verweis eines Videos im Ordner.
public enum Verweis: Hashable, Sendable {
    /// Ein Short zeigt „↗ Original“.
    case original(Kennung)
    /// Ein Langvideo zeigt „▯ n Shorts“.
    case shorts(Int)
    /// Kein Verweis.
    case keiner
}

/// Ein Eintrag im offenen Ordner.
public struct OrdnerEintrag: Hashable, Sendable {
    public var video: Video
    public var verweis: Verweis
    /// Wonach sortiert wird: erster Post, sonst Termin (Tagesbeginn), sonst „angelegt am“.
    public var bezugszeit: Zeitpunkt

    public init(video: Video, verweis: Verweis, bezugszeit: Zeitpunkt) {
        self.video = video
        self.verweis = verweis
        self.bezugszeit = bezugszeit
    }
}

/// Ein Ordner: die Videos eines Formats (oder „Einzeln“).
public enum Ordner {
    /// Videos des Formats chronologisch wie ein Profil: Zukunft oben, dann neueste zuerst.
    /// - Parameters:
    ///   - formatId: das Format; nil = „Einzeln“ (Videos ohne Format).
    ///   - videos: alle Videos des Kanals (auch für das Zählen der Shorts); die im Papierkorb werden übergangen.
    public static func eintraege(
        formatId: Kennung?,
        videos: [Video],
        zeitzone: TimeZone = Takt.standardZeitzone
    ) -> [OrdnerEintrag] {
        let imOrdner = videos.ohnePapierkorb.filter { $0.formatId == formatId }
        let eintraege = imOrdner.map { video in
            OrdnerEintrag(
                video: video,
                verweis: verweis(von: video, videos: videos),
                bezugszeit: bezugszeit(von: video, zeitzone: zeitzone))
        }
        return eintraege.sorted { links, rechts in
            if links.bezugszeit != rechts.bezugszeit { return links.bezugszeit > rechts.bezugszeit }
            return links.video.id < rechts.video.id
        }
    }

    /// „↗ Original“ bei Shorts, „▯ n Shorts“ bei Videos, aus denen Shorts stammen (Shorts im Papierkorb zählen nicht).
    public static func verweis(von video: Video, videos: [Video]) -> Verweis {
        if let original = video.originalId { return .original(original) }
        let anzahl = videos.ohnePapierkorb.filter { $0.originalId == video.id }.count
        return anzahl > 0 ? .shorts(anzahl) : .keiner
    }

    /// Erster Post, sonst Termin (Tagesbeginn in der Zeitzone), sonst „angelegt am“.
    public static func bezugszeit(von video: Video, zeitzone: TimeZone = Takt.standardZeitzone) -> Zeitpunkt {
        if let erster = video.ersterPost { return erster }
        if let termin = video.termin { return termin.beginn(in: zeitzone) }
        return video.angelegtAm
    }
}
