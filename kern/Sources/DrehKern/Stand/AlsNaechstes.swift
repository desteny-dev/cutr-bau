import Foundation

// „Als Nächstes“ auf Start (Auftrag D1): die Videos, die noch nicht online sind, und ihr nächster Schritt.
// Die Regel „welcher Schritt folgt auf welchen Stand“ steht nur hier.

/// Der nächste Schritt eines Videos auf dem Weg zu „Online“.
public enum NaechsterSchritt: String, Hashable, Sendable, CaseIterable {
    case planen
    case drehen
    case schneiden
    case online
    /// Ein Dreh „In einem durch“ ist fertig und wartet aufs Zuordnen der Takes (VK8). Kommt nicht aus dem Stand, sondern
    /// aus den Drehs (`Bestand.wartendeDrehs`) und gilt vor „Drehen“.
    case zuordnen

    /// Beschriftung des Knopfs.
    public var titel: String {
        switch self {
        case .planen: return "Planen"
        case .drehen: return "Drehen"
        case .schneiden: return "Schneiden"
        case .online: return "Online eintragen"
        case .zuordnen: return "Zuordnen"
        }
    }

    /// Der Schritt nach einem Stand; nil, wenn das Video online ist.
    /// Ein Video, das aus einem anderen stammt (Short aus einem Langvideo), wird nicht eigens geplant
    /// und gedreht: Bei ihm fehlt nur noch „Online eintragen“.
    public static func nach(stand: Stand, stammtAusAnderemVideo: Bool = false) -> NaechsterSchritt? {
        if stand == .online { return nil }
        if stammtAusAnderemVideo { return .online }
        switch stand {
        case .idee: return .planen
        case .geplant, .teilsGedreht: return .drehen
        case .gedreht: return .schneiden
        case .imSchnitt: return .online
        case .online: return nil
        }
    }

    /// Der Schritt nach dem Stand, mit dem Zuordnen davor: Wartet ein Dreh aufs Zuordnen, kommt es vor „Drehen“.
    /// Ein Video, das online ist oder aus einem anderen stammt, hat kein Zuordnen.
    public static func nach(stand: Stand, stammtAusAnderemVideo: Bool = false, zuordnenWartet: Bool) -> NaechsterSchritt? {
        let schritt = nach(stand: stand, stammtAusAnderemVideo: stammtAusAnderemVideo)
        if schritt != nil, zuordnenWartet, !stammtAusAnderemVideo { return .zuordnen }
        return schritt
    }
}

/// Ein Eintrag in „Als Nächstes“.
public struct NaechstesVideo: Hashable, Sendable {
    public var video: Video
    public var stand: Stand
    public var schritt: NaechsterSchritt
    /// „Heute“, „Morgen“, „Sa“, „Mi 16.12.“; nil ohne Termin.
    public var terminText: String?
    /// Warum das Video jetzt dran ist: „Termin Donnerstag, noch nicht gedreht“ (`AlsNaechstes.grund`).
    public var grund: String
    /// „Dreh vom 11.12. wartet aufs Zuordnen.“ beim Schritt `zuordnen`; sonst nil.
    public var zuordnenSatz: String? = nil
}

public enum AlsNaechstes {
    /// Alle Videos, die noch nicht online sind (ohne Papierkorb), das dringendste zuerst:
    /// erst die mit Termin (frühester zuerst), dann die ohne Termin (zuletzt angelegt zuerst).
    /// - Parameters:
    ///   - videos: die Videos eines Kanals.
    ///   - plaene: ihre Pläne (für den Stand).
    ///   - heute: für „Heute“ und „Morgen“; der Kern liest nie die Uhr.
    ///   - teileMitBrauchbaremTake: Kennungen der Teile mit brauchbarem Take (für den Stand „Teils gedreht“ und „Gedreht“).
    ///   - wartendeDrehs: je Video der Dreh, der aufs Zuordnen wartet (`Bestand.wartendeDrehs`); dann ist der Schritt „Zuordnen“.
    ///   - zeitzone: für das Datum im Satz „Dreh vom 11.12. wartet aufs Zuordnen.“
    public static func eintraege(
        videos: [Video], plaene: [Plan], heute: Kalendertag,
        teileMitBrauchbaremTake: Set<Kennung> = [],
        wartendeDrehs: [Kennung: WartenderDreh] = [:],
        zeitzone: TimeZone = Takt.standardZeitzone
    ) -> [NaechstesVideo] {
        var planJeVideo: [Kennung: Plan] = [:]
        for plan in plaene.ohnePapierkorb {
            planJeVideo[plan.videoId] = plan
        }
        var eintraege: [NaechstesVideo] = []
        for video in videos.ohnePapierkorb {
            let stand = Stand.von(
                video: video, plan: planJeVideo[video.id],
                teileMitBrauchbaremTake: teileMitBrauchbaremTake)
            let stammt = video.originalId != nil
            let wartend = wartendeDrehs[video.id]
            guard let schritt = NaechsterSchritt.nach(
                stand: stand, stammtAusAnderemVideo: stammt, zuordnenWartet: wartend != nil) else { continue }
            eintraege.append(NaechstesVideo(
                video: video, stand: stand, schritt: schritt,
                terminText: video.termin.map { KalenderText.tag($0, heute: heute) },
                grund: grund(
                    video: video, stand: stand, schritt: schritt, heute: heute,
                    zuordnenSatz: wartend?.satz(zeitzone: zeitzone)),
                zuordnenSatz: schritt == .zuordnen ? wartend?.satz(zeitzone: zeitzone) : nil))
        }
        return eintraege.sorted { links, rechts in
            kommtVor(links.video, rechts.video)
        }
    }

    /// Mit Termin vor ohne Termin; früherer Termin zuerst; ohne Termin zuletzt angelegt zuerst; sonst nach Kennung.
    static func kommtVor(_ links: Video, _ rechts: Video) -> Bool {
        if let terminLinks = links.termin, let terminRechts = rechts.termin {
            if terminLinks != terminRechts { return terminLinks < terminRechts }
            return links.id < rechts.id
        }
        if links.termin != nil { return true }
        if rechts.termin != nil { return false }
        if links.angelegtAm != rechts.angelegtAm { return links.angelegtAm > rechts.angelegtAm }
        return links.id < rechts.id
    }
}

extension AlsNaechstes {
    /// Beschriftung der Aufklapp-Zeile unter dem nächsten Video: „1 weiteres“, „3 weitere“.
    public static func weitereText(_ anzahl: Int) -> String {
        anzahl == 1 ? "1 weiteres" : String(anzahl) + " weitere"
    }
}

extension KalenderText {
    /// Die Kalenderwoche als Text: „KW 50“. (Dieselbe Regel nutzt `wochenKopf`.)
    public static func woche(_ kalenderwoche: Int) -> String {
        "KW " + String(kalenderwoche)
    }

    /// Ein Tag, von heute aus gesehen: „Heute“, „Morgen“, „Fr“ (die nächsten 6 Tage), sonst „Fr 24.12.“.
    /// (Dieselbe Regel nutzt `PostZeit.text` für Tag und Uhrzeit.)
    public static func tag(_ tag: Kalendertag, heute: Kalendertag) -> String {
        let wochentag = wochentage[tag.wochentag]
        switch tag.tagNummer - heute.tagNummer {
        case 0: return "Heute"
        case 1: return "Morgen"
        case 2...6: return wochentag
        default: return wochentag + " " + tagMonat(tag)
        }
    }

    /// „11.12.“ (ohne führende Null, mit Punkt am Ende).
    public static func tagMonat(_ tag: Kalendertag) -> String {
        String(tag.tag) + "." + String(tag.monat) + "."
    }
}
