import Foundation

/// Ein Eintrag im Verlauf: ein Video und der Zeitpunkt, zu dem es online ging.
public struct VerlaufEintrag: Hashable, Sendable {
    public var video: Video
    /// Erster Post (bei Filter nach Plattform: erster Post auf dieser Plattform).
    public var zeit: Zeitpunkt

    public init(video: Video, zeit: Zeitpunkt) {
        self.video = video
        self.zeit = zeit
    }
}

/// Der Verlauf: alle Videos mit Post (ohne Papierkorb), neueste zuerst.
public enum Verlauf {
    /// - Parameters:
    ///   - plattform: nur Videos mit einem Post auf dieser Plattform (nil = alle).
    ///   - bildformat: nur Videos dieses Bildformats, z. B. quer oder hoch (nil = alle).
    public static func eintraege(
        videos: [Video],
        plattform: Plattform? = nil,
        bildformat: Bildformat? = nil
    ) -> [VerlaufEintrag] {
        var eintraege: [VerlaufEintrag] = []
        for video in videos.ohnePapierkorb {
            if let bildformat, video.art.bildformat != bildformat { continue }
            let posts = video.posts.filter { plattform == nil || $0.plattform == plattform }
            guard let zeit = posts.map(\.zeit).min() else { continue }
            eintraege.append(VerlaufEintrag(video: video, zeit: zeit))
        }
        return eintraege.sorted { links, rechts in
            if links.zeit != rechts.zeit { return links.zeit > rechts.zeit }
            return links.video.id < rechts.video.id
        }
    }
}
