import Foundation

// Die Kacheln auf der Seite Videos und die Übersicht eines Formats (Auftrag D2, Punkte 10 und 13).
// Die Oberfläche rechnet nichts: Anzahl, Stände und Leistung kommen von hier.

/// Ein Video eines Formats mit dem, was die Kachel über es wissen muss.
public struct VideoLage: Hashable, Sendable {
    public var video: Video
    public var bildStand: BildStand
    /// Aufrufe über alle Plattformen; nil = unbekannt.
    public var aufrufe: Int?

    public init(video: Video, bildStand: BildStand, aufrufe: Int? = nil) {
        self.video = video
        self.bildStand = bildStand
        self.aufrufe = aufrufe
    }
}

/// So viele Videos stehen auf einem Stand.
public struct StandAnzahl: Hashable, Sendable {
    public var bildStand: BildStand
    public var anzahl: Int
}

/// Leistung eines Formats: Aufrufe der Videos, zu denen es Zahlen gibt.
public struct FormatLeistung: Hashable, Sendable {
    /// Summe, genau: „13.640“; „–“ ohne Zahlen.
    public var summeText: String
    /// Durchschnitt je Video im Kurz-Format: „1,2k“; „–“ ohne Zahlen.
    public var durchschnittText: String
    /// Das Video mit den meisten Aufrufen (Titel); nil ohne Zahlen.
    public var besteTitel: String?
    public var besteText: String?
    public var hatZahlen: Bool
}

/// Die Kachel eines Formats (oder „Einzeln“) auf der Seite Videos.
public struct FormatKachel: Hashable, Sendable {
    /// Das Format; nil = „Einzeln“ (Videos ohne Format).
    public var formatId: Kennung?
    public var name: String
    public var anzahl: Int
    /// „8 Videos“, „1 Video“, „Noch kein Video“.
    public var anzahlText: String
    /// „5 online · 3 offen“, „alle online“, „3 offen“; leer ohne Videos.
    public var standText: String
    /// Stände mit mindestens einem Video, in der Reihenfolge Geplant … Online.
    public var staende: [StandAnzahl]
    /// „Ø 1,2k Aufrufe“; „Noch keine Aufrufe“ ohne Zahlen.
    public var leistungText: String
    public var leistung: FormatLeistung
    /// Das Video, dessen Bild die Kachel zeigt (`Formate.titelVideo`); nil ohne Video.
    public var titelVideoId: Kennung?
}

public enum Formate {
    /// Name der Kachel „Einzeln“ (Videos ohne Format).
    public static let nameEinzeln = "Einzeln"

    /// „8 Videos“, „1 Video“, „Noch kein Video“.
    public static func anzahlText(_ anzahl: Int) -> String {
        switch anzahl {
        case 0: return "Noch kein Video"
        case 1: return "1 Video"
        default: return String(anzahl) + " Videos"
        }
    }

    /// Stände mit mindestens einem Video, von „Geplant“ bis „Online“.
    public static func staende(_ lagen: [VideoLage]) -> [StandAnzahl] {
        BildStand.allCases
            .sorted { $0.stufe < $1.stufe }
            .map { stand in StandAnzahl(bildStand: stand, anzahl: lagen.filter { $0.bildStand == stand }.count) }
            .filter { $0.anzahl > 0 }
    }

    /// Aufrufe der Videos eines Formats.
    public static func leistung(_ lagen: [VideoLage]) -> FormatLeistung {
        var mitZahlen: [(Video, Int)] = []
        for lage in lagen {
            if let aufrufe = lage.aufrufe { mitZahlen.append((lage.video, aufrufe)) }
        }
        guard !mitZahlen.isEmpty else {
            return FormatLeistung(
                summeText: ZahlenText.fehlt, durchschnittText: ZahlenText.fehlt,
                besteTitel: nil, besteText: nil, hatZahlen: false)
        }
        let summe = mitZahlen.reduce(0) { $0 + $1.1 }
        let schnitt = (summe + mitZahlen.count / 2) / mitZahlen.count
        // Bei gleich vielen Aufrufen gewinnt das Video mit der kleineren Kennung (stabile Reihenfolge).
        let beste = mitZahlen.max { links, rechts in
            if links.1 != rechts.1 { return links.1 < rechts.1 }
            return links.0.id > rechts.0.id
        }
        return FormatLeistung(
            summeText: ZahlenText.genau(summe),
            durchschnittText: ZahlenText.kurz(schnitt),
            besteTitel: beste?.0.titel,
            besteText: beste.map { ZahlenText.kurz($0.1) },
            hatZahlen: true)
    }

    /// Die Kachel eines Formats. Papierkorb-Videos zählen nicht.
    public static func kachel(formatId: Kennung?, name: String, lagen alle: [VideoLage]) -> FormatKachel {
        let lagen = alle.filter { $0.video.geloeschtAm == nil && $0.video.formatId == formatId }
        let leistung = leistung(lagen)
        let online = lagen.filter { $0.bildStand == .online }.count
        let offen = lagen.count - online
        return FormatKachel(
            formatId: formatId,
            name: name,
            anzahl: lagen.count,
            anzahlText: anzahlText(lagen.count),
            standText: standText(online: online, offen: offen),
            staende: staende(lagen),
            leistungText: leistung.hatZahlen ? "Ø " + leistung.durchschnittText + " Aufrufe" : "Noch keine Aufrufe",
            leistung: leistung,
            titelVideoId: titelVideo(lagen)?.video.id)
    }

    /// Das Video, dessen Bild ein Format zeigt (das „letzte Thumbnail“): das zuletzt online gegangene (erster Post),
    /// gibt es keins, das zuletzt angelegte. Bei Gleichstand die kleinere Kennung. Papierkorb zählt nicht. Nil ohne Video.
    public static func titelVideo(_ lagen: [VideoLage]) -> VideoLage? {
        let sichtbar = lagen.filter { $0.video.geloeschtAm == nil }
        let online = sichtbar.filter { $0.video.ersterPost != nil }
        if !online.isEmpty {
            return online.min { links, rechts in
                let l = links.video.ersterPost?.millisekunden ?? 0
                let r = rechts.video.ersterPost?.millisekunden ?? 0
                if l != r { return l > r }
                return links.video.id < rechts.video.id
            }
        }
        return sichtbar.min { links, rechts in
            if links.video.angelegtAm != rechts.video.angelegtAm { return links.video.angelegtAm > rechts.video.angelegtAm }
            return links.video.id < rechts.video.id
        }
    }

    /// Die Nummer der nächsten Folge eines Formats (nil = „Einzeln“): die höchste vergebene plus 1, ab 1.
    /// Papierkorb zählt mit, damit sich eine Nummer nie wiederholt (die Namen gedrehter Dateien bleiben).
    public static func naechsteFolge(formatId: Kennung?, videos: [Video]) -> Int {
        let hoechste = videos.filter { $0.formatId == formatId }.compactMap(\.folgeNummer).max() ?? 0
        return hoechste + 1
    }

    static func standText(online: Int, offen: Int) -> String {
        if online == 0 && offen == 0 { return "" }
        if offen == 0 { return "alle online" }
        if online == 0 { return String(offen) + " offen" }
        return String(online) + " online · " + String(offen) + " offen"
    }
}
