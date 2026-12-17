import Foundation

// Der Tab „Kanal“ (Auftrag D3, Punkt 9): der Kanal so, wie er auf einer Plattform aussieht – die Videos, die dort
// online sind, davor (oben) die, die noch kommen: wartende Posts, fertige Videos ohne Post, geplante Termine.
// Welche Videos auf welche Plattform gehören und in welcher Reihenfolge sie stehen, steht nur hier.

/// Ein Feld im Raster des Kanals.
public struct KanalFeedEintrag: Hashable, Sendable {
    public var video: Video
    public var bildStand: BildStand
    /// Der Tag: bei Online der erste Post auf dieser Plattform, bei Wartend der geplante Tag, bei einem Termin der Termin;
    /// fertig ohne Post: heute.
    public var tag: Kalendertag
    /// „10.12.“
    public var tagText: String

    public var istOnline: Bool { bildStand == .online }
}

extension Plattform {
    /// Ob ein Video, das noch nicht online ist, im Raster dieser Plattform vorkommt: nach seinem Bildformat.
    /// YouTube zeigt Quer- und Hochformat, die anderen Hoch- und Quadratisch (und Pinterest nur das, was dort Platz hat).
    public func zeigtNochNicht(_ bildformat: Bildformat) -> Bool {
        switch self {
        case .youtube: return bildformat != .quadratisch
        case .instagram, .tiktok, .pinterest: return bildformat != .quer
        }
    }
}

public enum KanalFeed {
    /// Die Felder für eine Plattform: erst alles, was noch kommt (weit Entferntes zuerst, so liegt das Nächste neben dem
    /// Online-Teil), dann das Online-Teil, das neueste zuerst. Gleicher Tag: kleinere Kennung zuerst. Papierkorb zählt nicht.
    /// - Parameters:
    ///   - lagen: alle Videos des Kanals mit ihrem Bild-Stand.
    ///   - laeufe: alle Post-Läufe (der Kanal darf andere enthalten, sie werden über das Video zugeordnet).
    public static func eintraege(
        plattform: Plattform, lagen: [VideoLage], laeufe: [PostLauf], heute: Kalendertag,
        zeitzone: TimeZone = Takt.standardZeitzone
    ) -> [KanalFeedEintrag] {
        var kommend: [KanalFeedEintrag] = []
        var online: [KanalFeedEintrag] = []
        for lage in lagen where lage.video.geloeschtAm == nil {
            let video = lage.video
            if let zeit = video.ersterPost(auf: plattform) {
                let tag = Kalendertag(zeitpunkt: zeit, zeitzone: zeitzone)
                online.append(eintrag(video, .online, tag))
                continue
            }
            let aktive = laeufe.filter { $0.videoId == video.id && $0.plattform == plattform && $0.zustand.istAktiv }
            if !aktive.isEmpty {
                let zeiten = aktive.compactMap(\.geplantFuer)
                let tag = zeiten.min().map { Kalendertag(zeitpunkt: $0, zeitzone: zeitzone) } ?? heute
                kommend.append(eintrag(video, .wartet, tag))
                continue
            }
            guard plattform.zeigtNochNicht(video.art.bildformat) else { continue }
            switch lage.bildStand {
            case .fertig:
                kommend.append(eintrag(video, .fertig, video.termin ?? heute))
            case .geplant, .imSchnitt:
                if let termin = video.termin { kommend.append(eintrag(video, lage.bildStand, termin)) }
            case .wartet, .online:
                continue
            }
        }
        let vorn = kommend.sorted { links, rechts in
            if links.tag != rechts.tag { return links.tag.tagNummer > rechts.tag.tagNummer }
            return links.video.id < rechts.video.id
        }
        let hinten = online.sorted { links, rechts in
            if links.tag != rechts.tag { return links.tag.tagNummer > rechts.tag.tagNummer }
            return links.video.id < rechts.video.id
        }
        return vorn + hinten
    }

    static func eintrag(_ video: Video, _ stand: BildStand, _ tag: Kalendertag) -> KanalFeedEintrag {
        KanalFeedEintrag(video: video, bildStand: stand, tag: tag, tagText: String(tag.tag) + "." + String(tag.monat) + ".")
    }
}
