import Foundation

// Das Archiv in Ordnern (Auftrag D8, Punkt 2). Unter der Wahl Videos · Clips · Sounds hat jede Art einen eigenen kleinen Filter
// (`ArchivSicht`): Ordner (2er-Raster aus Ordnern), bei Clips auch Orte, und Chronologisch (die flache Liste von D6).
// Die Wahl je Art wird gespeichert (die Oberfläche legt sie unter `ArchivArt.sichtSchluessel` ab). Die Oberfläche rechnet nichts:
// welche Ordner es gibt, wie sie heißen, was in ihnen liegt und wie viel, steht nur hier.
//
// Videos: Ebene 1 sind die Formate (und „Einzeln“); ein Format zeigt seine Videos; ein Video, aus dem Shorts entstanden sind,
// zeigt diese Shorts. Clips: Ordner nach der Tätigkeit (was im Clip passiert) oder nach dem Ort. Sounds: Ordner nach der Art
// (was zu hören ist: Musik, Effekte, Atmo, Stimme).

/// Wie eine Art im Archiv gezeigt wird (der kleine Filter unter der Wahl der Art).
public enum ArchivSicht: String, CaseIterable, Sendable {
    /// Ordner: Videos nach Format, Clips nach Tätigkeit, Sounds nach Art.
    case ordner
    /// Nur Clips: Ordner nach dem Ort.
    case ort
    /// Die flache Liste, neueste zuerst, mit den Chips der Filter (wie in D6).
    case chronologisch
}

extension ArchivArt {
    /// Die Sichten dieser Art in der Reihenfolge des kleinen Filters.
    public var sichten: [ArchivSicht] {
        switch self {
        case .videos, .sounds: return [.ordner, .chronologisch]
        case .clips: return [.ordner, .ort, .chronologisch]
        }
    }

    /// Womit die Art beim ersten Öffnen startet.
    public var standardSicht: ArchivSicht { .ordner }

    /// Der Name der Sicht im kleinen Filter.
    public func sichtTitel(_ sicht: ArchivSicht) -> String {
        switch sicht {
        case .ordner: return "Ordner"
        case .ort: return "Orte"
        case .chronologisch: return "Chronologisch"
        }
    }

    /// Unter diesem Namen wird die gewählte Sicht dieser Art gespeichert („archiv_sicht_videos“).
    public var sichtSchluessel: String { "archiv_sicht_" + rawValue }

    /// Die Sicht, die für diese Art gilt: die gespeicherte, wenn es sie für die Art gibt, sonst die Standard-Sicht.
    public func gueltigeSicht(_ roh: ArchivSicht?) -> ArchivSicht {
        if let roh, sichten.contains(roh) { return roh }
        return standardSicht
    }

    /// Die gespeicherte Sicht aus dem Text (der `rawValue`); ein unbekannter oder fehlender Text gibt die Standard-Sicht.
    public func gueltigeSicht(text: String?) -> ArchivSicht {
        gueltigeSicht(text.flatMap { ArchivSicht(rawValue: $0) })
    }
}

/// Ein Schritt in die Tiefe der Ordner-Ansicht.
public enum ArchivSchritt: Hashable, Sendable {
    /// Ein Ordner der obersten Ebene (`ArchivOrdnerKachel.id`).
    case ordner(String)
    /// Ein Video (Videos): Dort stehen die Shorts, die aus ihm entstanden sind.
    case video(Kennung)
}

/// Ein Ordner im 2er-Raster.
public struct ArchivOrdnerKachel: Hashable, Sendable {
    /// Kennung des Formats als Text („einzeln“ ohne Format) bzw. der Name der Tätigkeit, des Orts, der Art.
    public var id: String
    public var name: String
    /// So viele Einträge zeigt der Ordner beim Öffnen.
    public var anzahl: Int
    /// „5 Videos“, „1 Clip“.
    public var anzahlText: String
    /// Nur Videos: das Format; nil bei „Einzeln“.
    public var formatId: Kennung?
    /// Nur Videos: das Bildformat des Formats (seine Vorlage); nil bei „Einzeln“ und bei Clips und Sounds.
    public var bildformat: Bildformat?
}

/// Was die Ordner-Ansicht auf einer Ebene zeigt.
public struct ArchivEbene: Hashable, Sendable {
    /// Der Weg hierher, so weit er gültig ist (ein Ordner, der es nicht mehr gibt, fällt weg).
    public var pfad: [ArchivSchritt]
    /// Der Name der Ebene („60 Days“, der Titel des Videos); nil = oberste Ebene.
    public var titel: String?
    /// Die Ordner dieser Ebene (nur die oberste hat welche).
    public var ordner: [ArchivOrdnerKachel]
    /// Die Einträge dieser Ebene, neueste zuerst.
    public var eintraege: [ArchivEintrag]
    /// Auf der Ebene eines Videos: das Video selbst.
    public var video: ArchivEintrag?
    /// „4 Ordner“, „12 Videos“, „2 Shorts“.
    public var anzahlText: String

    /// Gibt es auf dieser Ebene nichts zu zeigen?
    public var istLeer: Bool { ordner.isEmpty && eintraege.isEmpty }
}

extension Archiv {
    /// Name des Ordners für Clips ohne Tätigkeit und für Einträge ohne Namen.
    public static let nameSonstiges = "Sonstiges"
    /// Kennung des Ordners „Einzeln“.
    public static let ordnerEinzeln = "einzeln"

    /// „Noch kein Ordner“, „1 Ordner“, „4 Ordner“.
    public static func ordnerAnzahlText(_ anzahl: Int) -> String {
        switch anzahl {
        case 0: return "Noch kein Ordner"
        case 1: return "1 Ordner"
        default: return String(anzahl) + " Ordner"
        }
    }

    /// „Noch kein Short“, „1 Short“, „3 Shorts“.
    public static func shortsText(_ anzahl: Int) -> String {
        switch anzahl {
        case 0: return "Noch kein Short"
        case 1: return "1 Short"
        default: return String(anzahl) + " Shorts"
        }
    }

    /// Die Shorts, die aus einem Video entstanden sind (egal in welchem Format sie liegen), neueste zuerst.
    public static func shorts(aus videoId: Kennung, in eintraege: [ArchivEintrag]) -> [ArchivEintrag] {
        sortiert(eintraege.filter { $0.originalId == videoId && $0.videoId != videoId })
    }

    /// Welche Ordner es für die Art in dieser Sicht gibt. Videos: die Formate in der Reihenfolge des Kanals, „Einzeln“ zuletzt,
    /// nur mit Videos darin. Clips und Sounds: nach Namen geordnet. In der Sicht Chronologisch gibt es keine.
    public static func ordner(
        art: ArchivArt, sicht: ArchivSicht, eintraege: [ArchivEintrag], formate: [Format]
    ) -> [ArchivOrdnerKachel] {
        let sicht = art.gueltigeSicht(sicht)
        if sicht == .chronologisch { return [] }
        let alle = eintraege.filter { $0.art == art }
        let formatIds = Set(formate.map(\.id))
        var reihenfolge: [String] = []
        var gruppen: [String: [ArchivEintrag]] = [:]
        for eintrag in alle {
            let schluessel = ordnerId(eintrag, sicht: sicht, formatIds: formatIds)
            if gruppen[schluessel] == nil { reihenfolge.append(schluessel) }
            gruppen[schluessel, default: []].append(eintrag)
        }
        var kacheln: [ArchivOrdnerKachel] = []
        for schluessel in reihenfolge {
            let drin = gruppen[schluessel] ?? []
            let sichtbar = sichtbareImOrdner(drin, alle: alle, art: art)
            let format = formate.first { $0.id.text == schluessel }
            let name = art == .videos ? (format?.name ?? Formate.nameEinzeln) : schluessel
            kacheln.append(
                ArchivOrdnerKachel(
                    id: schluessel, name: name, anzahl: sichtbar.count,
                    anzahlText: anzahlText(art: art, anzahl: sichtbar.count),
                    formatId: format?.id, bildformat: format?.vorlage.bildformat))
        }
        if art == .videos {
            return kacheln.sorted { links, rechts in
                let l = rang(links.id, formate: formate)
                let r = rang(rechts.id, formate: formate)
                if l != r { return l < r }
                return links.id < rechts.id
            }
        }
        return kacheln.sorted { links, rechts in
            let l = links.name.lowercased()
            let r = rechts.name.lowercased()
            if l != r { return l < r }
            return links.name < rechts.name
        }
    }

    /// Was die Ordner-Ansicht auf der Ebene zeigt, die der Weg `pfad` beschreibt. Ein Schritt, den es nicht mehr gibt (Ordner leer,
    /// Video weg), und alles danach fällt weg; die Ebene davor wird gezeigt.
    /// - Parameters:
    ///   - eintraege: alle Einträge der Art (bei Videos auch die Shorts).
    ///   - formate: die Formate des Kanals (Reihenfolge und Namen der Ordner der Videos).
    public static func ebene(
        art: ArchivArt, sicht: ArchivSicht, pfad: [ArchivSchritt], eintraege: [ArchivEintrag], formate: [Format]
    ) -> ArchivEbene {
        let sicht = art.gueltigeSicht(sicht)
        let alle = sortiert(eintraege.filter { $0.art == art })
        let ordnerListe = ordner(art: art, sicht: sicht, eintraege: alle, formate: formate)
        let oberste = ArchivEbene(
            pfad: [], titel: nil, ordner: ordnerListe, eintraege: [], video: nil,
            anzahlText: ordnerAnzahlText(ordnerListe.count))
        guard sicht != .chronologisch, case .ordner(let ordnerKennung)? = pfad.first,
            let gewaehlt = ordnerListe.first(where: { $0.id == ordnerKennung })
        else { return oberste }
        let formatIds = Set(formate.map(\.id))
        let drin = alle.filter { ordnerId($0, sicht: sicht, formatIds: formatIds) == gewaehlt.id }
        let sichtbar = sichtbareImOrdner(drin, alle: alle, art: art)
        let ordnerEbene = ArchivEbene(
            pfad: [.ordner(gewaehlt.id)], titel: gewaehlt.name, ordner: [], eintraege: sichtbar, video: nil,
            anzahlText: anzahlText(art: art, anzahl: sichtbar.count))
        guard art == .videos, pfad.count >= 2, case .video(let videoKennung) = pfad[1],
            let video = alle.first(where: { $0.videoId == videoKennung })
        else { return ordnerEbene }
        let kurze = shorts(aus: videoKennung, in: alle)
        return ArchivEbene(
            pfad: [.ordner(gewaehlt.id), .video(videoKennung)], titel: video.titel, ordner: [], eintraege: kurze,
            video: video, anzahlText: shortsText(kurze.count))
    }

    // MARK: - Hilfen

    /// In welchem Ordner der Eintrag liegt.
    static func ordnerId(_ eintrag: ArchivEintrag, sicht: ArchivSicht, formatIds: Set<Kennung>) -> String {
        switch eintrag.art {
        case .videos:
            if let formatId = eintrag.formatId, formatIds.contains(formatId) { return formatId.text }
            return ordnerEinzeln
        case .clips:
            if sicht == .ort { return sauber(eintrag.gruppe) ?? nameSonstiges }
            return sauber(eintrag.taetigkeit) ?? nameSonstiges
        case .sounds:
            return sauber(eintrag.gruppe) ?? nameSonstiges
        }
    }

    /// Ein Short, dessen Video im selben Format liegt, steht nicht im Ordner, sondern im Video. Liegt das Video in einem anderen
    /// Format (oder gibt es es nicht mehr), steht der Short auch im Ordner seines Formats. Gäbe das den Ordner leer, bleibt alles.
    static func sichtbareImOrdner(_ drin: [ArchivEintrag], alle: [ArchivEintrag], art: ArchivArt) -> [ArchivEintrag] {
        guard art == .videos else { return drin }
        let sichtbar = drin.filter { eintrag in
            guard let originalId = eintrag.originalId else { return true }
            return !alle.contains { $0.videoId == originalId && $0.formatId == eintrag.formatId }
        }
        return sichtbar.isEmpty ? drin : sichtbar
    }

    private static func sauber(_ text: String?) -> String? {
        guard let text else { return nil }
        let gekuerzt = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return gekuerzt.isEmpty ? nil : gekuerzt
    }

    /// Stelle des Ordners unter den Formaten; „Einzeln“ und Unbekanntes stehen hinten.
    private static func rang(_ ordnerKennung: String, formate: [Format]) -> Int {
        formate.firstIndex { $0.id.text == ordnerKennung } ?? formate.count
    }
}
