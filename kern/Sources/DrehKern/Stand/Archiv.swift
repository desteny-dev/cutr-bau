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

    /// Platzhalter der Suchleiste: „In Clips suchen“ (D9: Die Suche sucht im gewählten Bereich).
    public var suchHinweis: String { "In " + titel + " suchen" }

    /// D9: Nur Clips haben einen Filter neben den Ordnern, den Ort. Videos (Ordner = Format) und Sounds (Ordner = Art) nicht.
    public var hatOrtFilter: Bool { self == .clips }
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

    // MARK: - Suche und Ort-Filter (Auftrag D9)

    /// Die Wörter des Suchtexts: an Leerzeichen getrennt, ohne leere Stücke.
    public static func suchWoerter(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).map(String.init)
    }

    /// Ob der Text eine Suche ist (mindestens ein Wort). Leerer Text oder nur Leerzeichen: keine Suche, die Ordner bleiben.
    public static func sucht(_ text: String) -> Bool {
        !suchWoerter(text).isEmpty
    }

    /// Die Suchregel: Jedes Wort des Texts muss im Titel, in der Gruppe (Format, Ort, Art) oder in der Tätigkeit vorkommen,
    /// ohne Rücksicht auf Groß/klein und Akzente („sagen“ findet „Sägen“). Leerer Text: alle. Die Reihenfolge bleibt.
    public static func suchen(_ eintraege: [ArchivEintrag], text: String) -> [ArchivEintrag] {
        let woerter = suchWoerter(text).map(gefaltet)
        if woerter.isEmpty { return eintraege }
        return eintraege.filter { eintrag in
            let heuhaufen = gefaltet([eintrag.titel, eintrag.gruppe, eintrag.taetigkeit ?? ""].joined(separator: " "))
            return woerter.allSatisfy { heuhaufen.contains($0) }
        }
    }

    /// Die Treffer der Suche im gewählten Bereich als flache Liste, neueste zuerst. `ort` (nur Clips): nur Clips dieses Orts.
    public static func treffer(
        art: ArchivArt, text: String, ort: String? = nil, eintraege: [ArchivEintrag]
    ) -> [ArchivEintrag] {
        sortiert(suchen(nurArt(art, ort: ort, eintraege: eintraege), text: text))
    }

    /// Die Einträge der Art; bei Clips mit gewähltem Ort nur die dieses Orts (der Ort-Filter wirkt auf Ordner und Inhalt).
    /// Bei Videos und Sounds gilt `ort` nicht.
    public static func nurArt(_ art: ArchivArt, ort: String?, eintraege: [ArchivEintrag]) -> [ArchivEintrag] {
        let vonArt = eintraege.filter { $0.art == art }
        guard art.hatOrtFilter, let ort else { return vonArt }
        return filtern(vonArt, gruppe: ort)
    }

    /// Die Orte, nach denen der Ort-Filter filtert (nur Clips), nach Namen geordnet, mit der Zahl der Clips. Sonst leer.
    public static func orte(art: ArchivArt, eintraege: [ArchivEintrag]) -> [ArchivFilterWert] {
        guard art.hatOrtFilter else { return [] }
        return gruppen(eintraege.filter { $0.art == art }).sorted { links, rechts in
            let l = links.name.lowercased()
            let r = rechts.name.lowercased()
            if l != r { return l < r }
            return links.name < rechts.name
        }
    }

    /// Der Ort, der wirklich gilt: nil, wenn es ihn (nicht mehr) gibt oder die Art keinen Ort-Filter hat.
    public static func gueltigerOrt(_ ort: String?, art: ArchivArt, eintraege: [ArchivEintrag]) -> String? {
        guard let ort else { return nil }
        return orte(art: art, eintraege: eintraege).contains { $0.name == ort } ? ort : nil
    }

    /// Was der Knopf des Ort-Filters zeigt: „Alle Orte“ oder der gewählte Ort.
    public static func ortFilterText(_ ort: String?) -> String {
        ort ?? alleOrte
    }

    /// Erster Eintrag der Ort-Liste.
    public static let alleOrte = "Alle Orte"

    /// Die Zahl über den Treffern der Suche: „Kein Treffer“, sonst wie überall („1 Clip“, „3 Clips“).
    public static func trefferText(art: ArchivArt, anzahl: Int) -> String {
        anzahl == 0 ? keinTreffer : anzahlText(art: art, anzahl: anzahl)
    }

    /// Was über einer Suche ohne Treffer steht.
    public static let keinTreffer = "Kein Treffer"

    /// Auftrag PE: Die Arten, die das Archiv zur Wahl stellt: Videos immer, Clips und Sounds nur, wenn etwas darin liegt (leere
    /// Tabs sind eine Sackgasse). Reihenfolge wie `ArchivArt.allCases`.
    /// - Parameter mitInhalt: die Arten, in denen mindestens ein Eintrag liegt.
    public static func sichtbareArten(mitInhalt: Set<ArchivArt>) -> [ArchivArt] {
        ArchivArt.allCases.filter { $0 == .videos || mitInhalt.contains($0) }
    }

    /// Die Art, die wirklich gezeigt wird: die gewählte, solange sie sichtbar ist, sonst Videos.
    public static func gezeigteArt(_ gewaehlt: ArchivArt, sichtbar: [ArchivArt]) -> ArchivArt {
        sichtbar.contains(gewaehlt) ? gewaehlt : .videos
    }

    /// Ob die Wahl der Art oben steht: nur, wenn es mehr als eine Art zu wählen gibt.
    public static func zeigtArtWahl(_ sichtbar: [ArchivArt]) -> Bool {
        sichtbar.count > 1
    }

    /// Klein und ohne Akzente, für den Vergleich in der Suche.
    static func gefaltet(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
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
