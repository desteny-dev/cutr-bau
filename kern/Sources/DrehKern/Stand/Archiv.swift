import Foundation

// Das Archiv (Tab „Archiv“, Auftrag D6 Punkt 4): alles, was schon da ist – Videos, Clips, Sounds – in einer flachen Liste von
// Kacheln, filterbar. Die Oberfläche rechnet nichts: Reihenfolge, Texte und Filter kommen von hier.

/// Was das Archiv enthält.
public enum ArchivArt: String, CaseIterable, Sendable {
    case videos, clips, sounds

    /// Name der Art in der Wahl oben („Videos“, „Clips“, „Sounds“).
    public var titel: String {
        switch self {
        case .videos: return "Videos"
        case .clips: return "Clips"
        case .sounds: return "Sounds"
        }
    }

    /// Wonach die Kacheln dieser Art gefiltert werden: Videos nach Format, Clips nach Ort, Sounds nach Art.
    public var gruppeName: String {
        switch self {
        case .videos: return "Format"
        case .clips: return "Ort"
        case .sounds: return "Art"
        }
    }
}

/// Eine Kachel im Archiv.
public struct ArchivEintrag: Hashable, Sendable {
    /// Bei Videos die Kennung des Videos als Text; bei Clips und Sounds ein fester Name.
    public var id: String
    public var art: ArchivArt
    public var titel: String
    /// Videos: Name des Formats („Einzeln“ ohne Format); Clips: der Ort; Sounds: die Art (Musik, Effekte …).
    public var gruppe: String
    /// Nur Clips: die Tätigkeit („Sägen“); sonst nil.
    public var taetigkeit: String?
    /// „1:20“; „–“, wenn es keine Dauer gibt.
    public var dauerText: String
    /// Videos: „Mo 14:00“ oder „9.12.“ (Bezugszeit wie im Ordner); Clips und Sounds: das Datum, das der Aufrufer mitgibt.
    public var datumText: String
    /// Nur Videos: der Stand, den das Bild zeigt.
    public var bildStand: BildStand?
    /// Nur Videos: Kennung des Videos und seines Formats.
    public var videoId: Kennung?
    public var formatId: Kennung?
    /// Quer oder hoch: die Form des Bildes.
    public var bildformat: Bildformat
    /// Nur Videos: Bei einem Short das Video, aus dem er entstanden ist (D8: Die Ordner-Ansicht zeigt ihn dort).
    public var originalId: Kennung?
    /// Wonach sortiert wird (größer = weiter oben).
    public var bezugszeit: Zeitpunkt

    public init(
        id: String, art: ArchivArt, titel: String, gruppe: String, taetigkeit: String? = nil,
        dauerText: String, datumText: String, bildStand: BildStand? = nil,
        videoId: Kennung? = nil, formatId: Kennung? = nil, bildformat: Bildformat = .quer,
        originalId: Kennung? = nil, bezugszeit: Zeitpunkt
    ) {
        self.id = id
        self.art = art
        self.titel = titel
        self.gruppe = gruppe
        self.taetigkeit = taetigkeit
        self.dauerText = dauerText
        self.datumText = datumText
        self.bildStand = bildStand
        self.videoId = videoId
        self.formatId = formatId
        self.bildformat = bildformat
        self.originalId = originalId
        self.bezugszeit = bezugszeit
    }

    /// Die Zeile unter dem Titel: „1:20 · Mo 14:00“ (Teile, die fehlen, entfallen).
    public var angabenText: String {
        [dauerText, datumText].filter { !$0.isEmpty && $0 != ZahlenText.fehlt }.joined(separator: " · ")
    }
}

/// Ein Wert, nach dem gefiltert werden kann, mit der Zahl der Treffer.
public struct ArchivFilterWert: Hashable, Sendable {
    public var name: String
    public var anzahl: Int
}

public enum Archiv {
    /// Die Kacheln der Videos eines Kanals, neueste zuerst (Zukunft oben, wie im Ordner). Papierkorb-Videos fehlen.
    /// - Parameters:
    ///   - staende: der Stand des Bilds je Video (aus dem Bestand); fehlt ein Video, gilt „Geplant“.
    ///   - tempo: Wörter pro Minute des Kanals; nil = Standard.
    public static func videoEintraege(
        videos: [Video],
        formate: [Format],
        plaene: [Plan],
        staende: [Kennung: BildStand],
        tempo: Int?,
        jetzt: Zeitpunkt,
        zeitzone: TimeZone = Takt.standardZeitzone
    ) -> [ArchivEintrag] {
        let sichtbar = videos.ohnePapierkorb
        let eintraege = sichtbar.map { video -> ArchivEintrag in
            let plan = plaene.first { $0.videoId == video.id && $0.geloeschtAm == nil }
            let bezug = Ordner.bezugszeit(von: video, zeitzone: zeitzone)
            let formatName = formate.first { $0.id == video.formatId }?.name ?? Formate.nameEinzeln
            return ArchivEintrag(
                id: video.id.text, art: .videos, titel: video.titel, gruppe: formatName,
                dauerText: VideoSeiteInhalt.dauerText(video: video, plan: plan, tempo: tempo),
                datumText: Zahlen.zeitText(bezug, jetzt: jetzt, zeitzone: zeitzone),
                bildStand: staende[video.id] ?? .geplant, videoId: video.id, formatId: video.formatId,
                bildformat: video.art.bildformat, originalId: video.originalId, bezugszeit: bezug)
        }
        return sortiert(eintraege)
    }

    /// Neueste zuerst; bei Gleichstand nach Titel, dann nach Kennung (stabil).
    public static func sortiert(_ eintraege: [ArchivEintrag]) -> [ArchivEintrag] {
        eintraege.sorted { links, rechts in
            if links.bezugszeit != rechts.bezugszeit { return links.bezugszeit > rechts.bezugszeit }
            if links.titel != rechts.titel { return links.titel < rechts.titel }
            return links.id < rechts.id
        }
    }

    /// Die Filter-Werte der Gruppe (Format, Ort, Art) in der Reihenfolge, in der sie zuerst vorkommen.
    public static func gruppen(_ eintraege: [ArchivEintrag]) -> [ArchivFilterWert] {
        werte(eintraege.map(\.gruppe))
    }

    /// Die Filter-Werte der Tätigkeit (nur Clips), in der Reihenfolge des ersten Vorkommens.
    public static func taetigkeiten(_ eintraege: [ArchivEintrag]) -> [ArchivFilterWert] {
        werte(eintraege.compactMap(\.taetigkeit))
    }

    /// Filtert nach Gruppe und Tätigkeit; nil = alle. Die Reihenfolge bleibt.
    public static func filtern(_ eintraege: [ArchivEintrag], gruppe: String?, taetigkeit: String? = nil) -> [ArchivEintrag] {
        eintraege.filter { eintrag in
            if let gruppe, eintrag.gruppe != gruppe { return false }
            if let taetigkeit, eintrag.taetigkeit != taetigkeit { return false }
            return true
        }
    }

    /// „12 Videos“, „1 Clip“, „Noch kein Sound“.
    public static func anzahlText(art: ArchivArt, anzahl: Int) -> String {
        let einzahl: String
        let mehrzahl: String
        switch art {
        case .videos: (einzahl, mehrzahl) = ("Video", "Videos")
        case .clips: (einzahl, mehrzahl) = ("Clip", "Clips")
        case .sounds: (einzahl, mehrzahl) = ("Sound", "Sounds")
        }
        switch anzahl {
        case 0: return "Noch kein " + einzahl
        case 1: return "1 " + einzahl
        default: return String(anzahl) + " " + mehrzahl
        }
    }

    private static func werte(_ namen: [String]) -> [ArchivFilterWert] {
        var reihenfolge: [String] = []
        var zaehler: [String: Int] = [:]
        for name in namen {
            if zaehler[name] == nil { reihenfolge.append(name) }
            zaehler[name, default: 0] += 1
        }
        return reihenfolge.map { ArchivFilterWert(name: $0, anzahl: zaehler[$0] ?? 0) }
    }
}
