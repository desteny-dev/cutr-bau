import Foundation

// Auftrag D10: kleine Regeln für den Tab Dreh und das Archiv. Die Oberfläche rechnet nichts: sie zeichnet, was hier steht.

// MARK: - Text im Ring eines Formats

/// Der Text in der Mitte eines Format-Rings, in zwei Größen (D10: „x von y“ besser lesbar): groß die erledigten Videos,
/// klein darunter „von 3“. Ohne Takt steht groß die Zahl dieser Woche und klein das Wort des Zeitraums („Woche“).
public struct RingText: Hashable, Sendable {
    public var gross: String
    public var klein: String
    /// So wird der Ring vorgelesen: „2 von 3“ oder „1 Woche“ ohne Takt.
    public var vorlesen: String { gross + " " + klein }
}

extension FormatRing {
    /// Der Text eines Rings mit Takt: „2“ groß, „von 3“ klein. Negative Zahlen zählen als 0.
    public static func text(erledigt: Int, ziel: Int) -> RingText {
        RingText(gross: String(max(erledigt, 0)), klein: "von " + String(max(ziel, 0)))
    }
}

extension FormatAktivitaet {
    /// Der Text im Ring (D10). Mit Takt aus `FormatRing.text`, ohne Takt die Zahl dieser Woche und „Woche“.
    public var ringText: RingText {
        if hatTakt, let strich = zahl.firstIndex(of: "/"),
           let erledigt = Int(zahl[zahl.startIndex..<strich]), let ziel = Int(zahl[zahl.index(after: strich)...]) {
            return FormatRing.text(erledigt: erledigt, ziel: ziel)
        }
        return RingText(gross: zahl, klein: zahlEinheit)
    }
}

// MARK: - Blatt „Neues Video“

/// Ein Feld im Blatt „Neues Video“ (D10): die Formate des Kanals, eine klar andere Box „ohne Format“ und eine Box „+ neues Format“.
public enum NeuesVideoFeld: Hashable, Sendable {
    case format(id: Kennung, name: String, kuerzel: String, farbe: FormatFarbe)
    case ohneFormat
    case neuesFormat

    /// Der Name im Feld.
    public var name: String {
        switch self {
        case .format(_, let name, _, _): return name
        case .ohneFormat: return "Ohne Format"
        case .neuesFormat: return "Neues Format"
        }
    }

    /// Die zweite Zeile im Feld: das Kürzel des Formats, bei „ohne Format“ und „neues Format“ ein kurzer Satz.
    public var zeile: String {
        switch self {
        case .format(_, _, let kuerzel, _): return kuerzel
        case .ohneFormat: return "Einzelnes Video"
        case .neuesFormat: return "Anlegen"
        }
    }

    /// Die Kennung des Formats, mit dem das Video angelegt wird; nil bei „ohne Format“ und „neues Format“.
    public var formatId: Kennung? {
        if case .format(let id, _, _, _) = self { return id }
        return nil
    }

    /// Das Feld legt direkt ein Video an (Format oder ohne Format); „neues Format“ öffnet erst das Anlegen eines Formats.
    public var legtVideoAn: Bool { self != .neuesFormat }

    /// Teil der Kennung des Felds (für die Bedienkennung).
    public var kennungTeil: String {
        switch self {
        case .format(let id, _, _, _): return id.text
        case .ohneFormat: return "ohne_format"
        case .neuesFormat: return "neues_format"
        }
    }

    /// Die Felder in Reihenfolge: die Formate (ohne Papierkorb, in der Reihenfolge von `formate`), dann „ohne Format“,
    /// dann „neues Format“.
    public static func felder(formate: [Format]) -> [NeuesVideoFeld] {
        formate.ohnePapierkorb.map { .format(id: $0.id, name: $0.name, kuerzel: $0.kuerzel, farbe: $0.farbe) }
            + [.ohneFormat, .neuesFormat]
    }
}

// MARK: - Archiv: Liste oder Kacheln

/// Wie das Archiv seine Einträge zeigt (D10): ein Umschalter oben neben der Suche, gilt für Videos, Clips und Sounds gleich.
public enum ArchivDarstellung: String, Hashable, Sendable, CaseIterable {
    case liste
    case kacheln

    public var wort: String {
        switch self {
        case .liste: return "Liste"
        case .kacheln: return "Kacheln"
        }
    }

    /// Das Zeichen auf dem Umschalter.
    public var symbol: String {
        switch self {
        case .liste: return "list.bullet"
        case .kacheln: return "square.grid.2x2"
        }
    }

    /// Die andere Darstellung (ein Tipp auf den Umschalter).
    public var umgeschaltet: ArchivDarstellung { self == .liste ? .kacheln : .liste }

    /// Gilt für alle Arten des Archivs: die Darstellung hängt nicht von der Art ab (eine Einstellung).
    public static let start: ArchivDarstellung = .kacheln
}

extension ArchivEintrag {
    /// D10: Das Zeichen Hochkant/Quer steht nur am einzelnen Video, nicht bei Formaten, Ordnern, Clips oder Sounds.
    public var zeigtBildformat: Bool { art == .videos && videoId != nil }
}

// MARK: - Tab Dreh als feste Fläche

/// D10: Der Tab Dreh scrollt nicht. Oben Ringe und Kalender, unten feste Knöpfe. Wie viele Zeilen des gewählten Tags unter dem
/// Kalender Platz haben, rechnet diese Regel aus der freien Höhe; was nicht passt, steht als „+ 2 weitere“ in der letzten Zeile.
public enum DrehFlaeche {
    /// Höhe einer Zeile der Tagesliste (pt), mit Abstand.
    public static let zeilenHoehe = 52.0

    /// Wie viele Zeilen gezeigt werden und wie viele weitere es gibt.
    /// - Parameters:
    ///   - frei: freie Höhe für die Liste (pt).
    ///   - anzahl: Einträge des Tags.
    public static func tagesZeilen(frei: Double, anzahl: Int) -> (zeigen: Int, weitere: Int) {
        guard anzahl > 0 else { return (0, 0) }
        let passen = max(0, Int(frei / zeilenHoehe))
        if anzahl <= passen { return (anzahl, 0) }
        // Die letzte Zeile wird zu „+ n weitere“; mindestens eine Zeile bleibt sichtbar, wenn eine passt.
        let zeigen = max(0, passen - 1)
        return (zeigen, anzahl - zeigen)
    }

    /// Der Text der letzten Zeile, wenn nicht alles passt: „+ 2 weitere“.
    public static func weitereText(_ weitere: Int) -> String? {
        weitere > 0 ? "+ " + String(weitere) + " weitere" : nil
    }

    /// Auftrag SL: der Kopf über den Videos ohne Termin.
    public static let ohneTerminKopf = "Ohne Termin"

    /// Auftrag SL: Unter dem gewählten Tag stehen immer auch die Videos ohne Termin (`DrehUebersicht.ohneTermin`), damit der Tab
    /// zeigt, woran man weiterarbeiten kann. Von oben: die Videos des Tags (oder, ist der Tag leer, eine Zeile davor: der Eingang
    /// bzw. „Nichts geplant“, Höhe `vorne`), dann der Kopf „Ohne Termin“ (Höhe `kopf`) mit seinen Zeilen. Passt nicht alles, steht
    /// „+ n weitere“ (eins für beide Teile): Auftrag WG: rechts im Kopf „Ohne Termin“, sobald der steht – vorher kostete es eine
    /// eigene Zeile, und der Tab zeigte ein einziges Video ohne Termin über einer leeren Fläche. Ohne Kopf wird die letzte Zeile zu
    /// „+ n weitere“. Gibt es Videos ohne Termin, bleibt mindestens das jüngste sichtbar, sobald überhaupt eine Zeile passt; der
    /// Rest geht an den Tag, dann an die übrigen ohne Termin.
    /// - Parameters:
    ///   - frei: freie Höhe (pt).
    ///   - tag: Videos des Tags.
    ///   - ohneTermin: Videos ohne Termin.
    ///   - vorne: Höhe der Zeile vor allem anderen, wenn der Tag leer ist (0 = keine).
    ///   - kopf: Höhe des Kopfs „Ohne Termin“.
    public static func teilung(frei: Double, tag: Int, ohneTermin: Int, vorne: Double, kopf: Double) -> TagesTeilung {
        let tag = max(0, tag)
        let ohne = max(0, ohneTermin)
        var rest = frei
        if tag == 0 { rest -= max(0, vorne) }
        if ohne > 0 { rest -= max(0, kopf) }
        var plaetze = max(0, Int(rest / zeilenHoehe))
        if tag + ohne <= plaetze {
            return TagesTeilung(tag: tag, ohneTermin: ohne, weitere: 0)
        }
        if ohne > 0, plaetze > 0 {
            // „+ n weitere“ im Kopf „Ohne Termin“: alle Plätze bleiben für Videos.
            let zeigeTag = min(tag, plaetze - 1)
            let zeigeOhne = min(ohne, plaetze - zeigeTag)
            return TagesTeilung(
                tag: zeigeTag, ohneTermin: zeigeOhne, weitere: tag + ohne - zeigeTag - zeigeOhne, weitereImKopf: true)
        }
        // Die letzte Zeile wird zu „+ n weitere“.
        plaetze = max(0, plaetze - 1)
        let ohneMindestens = min(ohne, min(1, plaetze))
        let zeigeTag = min(tag, plaetze - ohneMindestens)
        let zeigeOhne = min(ohne, plaetze - zeigeTag)
        return TagesTeilung(tag: zeigeTag, ohneTermin: zeigeOhne, weitere: tag + ohne - zeigeTag - zeigeOhne)
    }

    /// Wie viele Zeilen jeder Teil zeigt und wie viele weitere es gibt (`teilung`).
    public struct TagesTeilung: Hashable, Sendable {
        /// Zeilen des Tags.
        public var tag: Int
        /// Zeilen ohne Termin.
        public var ohneTermin: Int
        /// Nicht gezeigte Videos (beide Teile zusammen); > 0 = die Zeile „+ n weitere“ steht.
        public var weitere: Int
        /// Auftrag WG: „+ n weitere“ steht rechts im Kopf „Ohne Termin“ statt in einer eigenen letzten Zeile.
        public var weitereImKopf: Bool
        /// Der Kopf „Ohne Termin“ steht, sobald eine Zeile ohne Termin steht.
        public var kopf: Bool { ohneTermin > 0 }
        /// Die eigene letzte Zeile „+ n weitere“ steht.
        public var weitereZeile: Bool { weitere > 0 && !weitereImKopf }

        public init(tag: Int, ohneTermin: Int, weitere: Int, weitereImKopf: Bool = false) {
            self.tag = tag
            self.ohneTermin = ohneTermin
            self.weitere = weitere
            self.weitereImKopf = weitereImKopf
        }
    }
}
