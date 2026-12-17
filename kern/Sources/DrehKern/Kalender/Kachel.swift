import Foundation

/// Ein Video an einem Tag im Kalender: alles, was die Oberfläche zum Zeichnen braucht.
/// Form = Art · Füllung = Stand · Farbe = Format · Plakette = Folge · Buchstaben = Plattformen.
public struct Kachel: Hashable, Sendable {
    public var video: Video
    /// Form der Kachel (quer, hoch, quadratisch).
    public var art: VideoArt
    /// Füllung: Geplant (gestrichelt) · Im Schnitt (gestreift) · Online (voll).
    public var stand: SichtbarerStand
    /// Farbe des Formats; nil bei Videos ohne Format („Einzeln“) oder unbekanntem Format.
    public var formatFarbe: FormatFarbe?
    /// Folge-Plakette (Ton und Kürzel wie „D11“); nil ohne Folge.
    public var folge: Plakette?
    /// Kurztitel für die Anzeige (`Kurztitel.anzeige`).
    public var kurztitel: String
    /// Plattformen der Posts an diesem Tag, nach Zeit, jede einmal. Leer, wenn das Video nur über den Termin hier steht.
    public var plattformen: [Plattform]
    /// Frühester Post an diesem Tag; nil, wenn das Video nur über den Termin hier steht.
    public var ersterPostDesTags: Zeitpunkt?

    public init(
        video: Video,
        art: VideoArt,
        stand: SichtbarerStand,
        formatFarbe: FormatFarbe?,
        folge: Plakette?,
        kurztitel: String,
        plattformen: [Plattform],
        ersterPostDesTags: Zeitpunkt?
    ) {
        self.video = video
        self.art = art
        self.stand = stand
        self.formatFarbe = formatFarbe
        self.folge = folge
        self.kurztitel = kurztitel
        self.plattformen = plattformen
        self.ersterPostDesTags = ersterPostDesTags
    }

    /// „YT“, „IG“ … in der Reihenfolge der Posts.
    public var plattformBuchstaben: [String] { plattformen.map(\.kuerzel) }

    /// Rang der Art: Langvideo vor Short vor Bild.
    static func rang(_ art: VideoArt) -> Int {
        switch art {
        case .langvideo: return 0
        case .short: return 1
        case .bild: return 2
        }
    }

    /// Reihenfolge an einem Tag: Langvideo vor Short vor Bild, dann frühester Post
    /// (Videos nur mit Termin nach denen mit Post), dann Titel, zuletzt die Kennung.
    /// Die erste Kachel ist das wichtigste Video des Tags (Kästchen im Jahr).
    public static func kommtVor(_ links: Kachel, _ rechts: Kachel) -> Bool {
        let rangLinks = rang(links.art)
        let rangRechts = rang(rechts.art)
        if rangLinks != rangRechts { return rangLinks < rangRechts }
        switch (links.ersterPostDesTags, rechts.ersterPostDesTags) {
        case let (.some(a), .some(b)) where a != b: return a < b
        case (.some, .none): return true
        case (.none, .some): return false
        default: break
        }
        if links.video.titel != rechts.video.titel { return links.video.titel < rechts.video.titel }
        return links.video.id < rechts.video.id
    }
}

/// Ein Tag in Woche oder Monat.
public struct Tagesfeld: Hashable, Sendable {
    /// So viele Kacheln zeigt die Oberfläche; der Rest steht als „+n“ da.
    public static let sichtbar = 3

    public var tag: Kalendertag
    public var istHeute: Bool
    public var inVergangenheit: Bool
    /// Nur im Monat: der Tag gehört zum vorigen oder nächsten Monat. In der Woche immer false.
    public var gehoertZuAnderemMonat: Bool
    /// Alle Kacheln des Tags, sortiert (`Kachel.kommtVor`).
    public var kacheln: [Kachel]

    public init(tag: Kalendertag, istHeute: Bool, inVergangenheit: Bool, gehoertZuAnderemMonat: Bool, kacheln: [Kachel]) {
        self.tag = tag
        self.istHeute = istHeute
        self.inVergangenheit = inVergangenheit
        self.gehoertZuAnderemMonat = gehoertZuAnderemMonat
        self.kacheln = kacheln
    }

    /// Die ersten 3 Kacheln.
    public var sichtbareKacheln: [Kachel] { Array(kacheln.prefix(Self.sichtbar)) }
    /// Mehr als 3 Kacheln an diesem Tag.
    public var mehrAlsDrei: Bool { kacheln.count > Self.sichtbar }
    /// Wie viele Kacheln nicht gezeigt werden (0 bei höchstens 3).
    public var weitere: Int { max(0, kacheln.count - Self.sichtbar) }
    /// „+2“ bei 5 Kacheln; nil bei höchstens 3.
    public var weitereText: String? { weitere > 0 ? "+\(weitere)" : nil }
    /// Zahl des Tags: „7“.
    public var zahl: String { String(tag.tag) }
    /// „Mo“ … „So“.
    public var wochentag: String { KalenderText.wochentage[tag.wochentag] }
}

/// Eine Woche: Montag bis Sonntag.
public struct KalenderWoche: Hashable, Sendable {
    /// Kalenderwoche nach ISO 8601 und das Jahr, zu dem sie gehört (28.12.2026 → KW 53 von 2026).
    public var kalenderwoche: Int
    public var jahrDerWoche: Int
    /// Genau 7 Tage, Montag zuerst.
    public var tage: [Tagesfeld]
    /// „KW 50 · 7.–13. Dez.“
    public var kopf: String

    public init(kalenderwoche: Int, jahrDerWoche: Int, tage: [Tagesfeld], kopf: String) {
        self.kalenderwoche = kalenderwoche
        self.jahrDerWoche = jahrDerWoche
        self.tage = tage
        self.kopf = kopf
    }

    public var montag: Kalendertag { tage[0].tag }
    public var sonntag: Kalendertag { tage[6].tag }
}

/// Ein Monat: alle Wochen, die ihn berühren (4 bis 6).
public struct KalenderMonat: Hashable, Sendable {
    public var jahr: Int
    public var monat: Int
    /// „Dezember 2026“
    public var kopf: String
    /// Die Wochen; Tage anderer Monate tragen `gehoertZuAnderemMonat`.
    public var wochen: [KalenderWoche]

    public init(jahr: Int, monat: Int, kopf: String, wochen: [KalenderWoche]) {
        self.jahr = jahr
        self.monat = monat
        self.kopf = kopf
        self.wochen = wochen
    }
}

/// Ein Kästchen im Jahr: ein Tag.
public struct JahresKaestchen: Hashable, Sendable {
    public var tag: Kalendertag
    /// Zahl der Videos an diesem Tag.
    public var anzahl: Int
    /// Format-Farbe des wichtigsten Videos; nil an leeren Tagen und bei Videos ohne Format.
    public var formatFarbe: FormatFarbe?
    /// Stand des wichtigsten Videos; nil an leeren Tagen.
    public var stand: SichtbarerStand?
    public var istHeute: Bool
    public var inVergangenheit: Bool

    public init(tag: Kalendertag, anzahl: Int, formatFarbe: FormatFarbe?, stand: SichtbarerStand?, istHeute: Bool, inVergangenheit: Bool) {
        self.tag = tag
        self.anzahl = anzahl
        self.formatFarbe = formatFarbe
        self.stand = stand
        self.istHeute = istHeute
        self.inVergangenheit = inVergangenheit
    }

    public var istLeer: Bool { anzahl == 0 }
}

/// Ein Monat im Jahr.
public struct JahresMonat: Hashable, Sendable {
    public var monat: Int
    /// „Dezember“
    public var name: String
    /// „Dez.“
    public var kurzname: String
    /// Wochentag des 1. (0 = Montag): so viele leere Plätze stehen vor dem ersten Kästchen.
    public var ersterWochentag: Int
    /// Ein Kästchen je Tag, vom 1. an.
    public var kaestchen: [JahresKaestchen]

    public init(monat: Int, name: String, kurzname: String, ersterWochentag: Int, kaestchen: [JahresKaestchen]) {
        self.monat = monat
        self.name = name
        self.kurzname = kurzname
        self.ersterWochentag = ersterWochentag
        self.kaestchen = kaestchen
    }
}

/// Ein Jahr: 12 Monate.
public struct KalenderJahr: Hashable, Sendable {
    public var jahr: Int
    /// „2026“
    public var kopf: String
    public var monate: [JahresMonat]

    public init(jahr: Int, kopf: String, monate: [JahresMonat]) {
        self.jahr = jahr
        self.kopf = kopf
        self.monate = monate
    }
}

/// Die Liste unter der Woche für den gewählten Tag.
public enum TagesListe: Hashable, Sendable {
    /// Dieselben Zeilen wie im Ordner, in der Reihenfolge der Kacheln.
    case eintraege([OrdnerEintrag])
    /// Leerer Tag heute oder in der Zukunft: Eingang „＋ Video für diesen Tag“, `termin` als Vorgabe.
    case neuesVideo(termin: Kalendertag)
    /// Leerer Tag in der Vergangenheit: „Nichts an diesem Tag“.
    case nichts
}

/// Welche Ansicht beim Blättern.
public enum KalenderAnsicht: String, Hashable, Sendable, CaseIterable {
    case woche
    case monat
    case jahr
}
