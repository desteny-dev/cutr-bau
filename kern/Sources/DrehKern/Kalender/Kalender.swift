import Foundation

/// Der Kalender eines Kanals: nur eine Übersicht (keine Uhrzeiten, keine eigenen Termine).
/// Ein Video steht an jedem Tag, an dem es einen Post hat; ohne Post an seinem Termin; sonst nirgends.
/// Videos im Papierkorb stehen nie im Kalender. Tage gelten in der Zeitzone (Europe/Vienna), die Woche geht von Montag bis Sonntag.
/// „Heute“ wird hineingegeben; der Kalender liest nie die Uhr.
public struct Kalender: Sendable {
    public let heute: Kalendertag
    public let zeitzone: TimeZone
    /// Die Videos ohne Papierkorb.
    let videos: [Video]
    /// Kacheln je Tag, schon sortiert.
    let kachelnJeTag: [Kalendertag: [Kachel]]

    /// - Parameters:
    ///   - videos: die Videos des Kanals (auch die im Papierkorb; sie werden übergangen).
    ///   - formate: die Formate des Kanals.
    ///   - heute: der heutige Tag.
    ///   - plaene: die Pläne der Videos (für den Stand; ohne Plan ist ein Video ohne Post und Übergabe „Geplant“).
    ///   - teileMitBrauchbaremTake: Teile mit brauchbarem Take (für den Stand „Teils gedreht“ und „Gedreht“ → sichtbar „Im Schnitt“).
    public init(
        videos: [Video],
        formate: [Format],
        heute: Kalendertag,
        plaene: [Plan] = [],
        teileMitBrauchbaremTake: Set<Kennung> = [],
        zeitzone: TimeZone = Takt.standardZeitzone
    ) {
        self.heute = heute
        self.zeitzone = zeitzone
        let aktiv = videos.ohnePapierkorb
        self.videos = aktiv
        var jeTag: [Kalendertag: [Kachel]] = [:]
        for video in aktiv {
            let tage = Kalender.postsJeTag(von: video, zeitzone: zeitzone)
            if tage.isEmpty { continue }
            let plan = plaene.first { $0.videoId == video.id && !$0.imPapierkorb }
            let stand = Stand.von(video: video, plan: plan, teileMitBrauchbaremTake: teileMitBrauchbaremTake).sichtbar
            let formatFarbe = video.formatId.flatMap { id in formate.first { $0.id == id }?.farbe }
            let folge = FolgeFarbe.plakette(von: video, formate: formate, videos: videos)
            let kurztitel = Kurztitel.anzeige(von: video, formate: formate, videos: videos)
            for (tag, posts) in tage {
                var plattformen: [Plattform] = []
                for post in posts where !plattformen.contains(post.plattform) {
                    plattformen.append(post.plattform)
                }
                let kachel = Kachel(
                    video: video, art: video.art, stand: stand, formatFarbe: formatFarbe, folge: folge,
                    kurztitel: kurztitel, plattformen: plattformen, ersterPostDesTags: posts.first?.zeit)
                jeTag[tag, default: []].append(kachel)
            }
        }
        self.kachelnJeTag = jeTag.mapValues { $0.sorted(by: Kachel.kommtVor) }
    }

    // MARK: - Tage eines Videos

    /// Die Tage, an denen ein Video im Kalender steht: jeder Tag mit einem Post; ohne Post der Termin;
    /// sonst keiner. Im Papierkorb keiner. Aufsteigend.
    public static func tage(von video: Video, zeitzone: TimeZone = Takt.standardZeitzone) -> [Kalendertag] {
        postsJeTag(von: video, zeitzone: zeitzone).map { $0.tag }
    }

    /// Die Tage eines Videos mit den Posts des Tags (nach Zeit). Ein Tag nur aus dem Termin hat keine Posts.
    static func postsJeTag(von video: Video, zeitzone: TimeZone) -> [(tag: Kalendertag, posts: [Post])] {
        guard !video.imPapierkorb else { return [] }
        if video.posts.isEmpty {
            guard let termin = video.termin else { return [] }
            return [(termin, [])]
        }
        var gruppen: [Kalendertag: [Post]] = [:]
        for post in video.posts {
            gruppen[Kalendertag(zeitpunkt: post.zeit, zeitzone: zeitzone), default: []].append(post)
        }
        return gruppen.keys.sorted().map { tag -> (tag: Kalendertag, posts: [Post]) in
            let posts = (gruppen[tag] ?? []).sorted { links, rechts in
                (links.zeit, links.plattform.rawValue) < (rechts.zeit, rechts.plattform.rawValue)
            }
            return (tag, posts)
        }
    }

    // MARK: - Tag, Woche, Monat, Jahr

    /// Die Kacheln eines Tags, sortiert: Langvideo vor Short vor Bild, dann frühester Post, dann Titel.
    public func kacheln(am tag: Kalendertag) -> [Kachel] {
        kachelnJeTag[tag] ?? []
    }

    /// Ein Tag in Woche oder Monat. `monat` = der Monat, der gerade gezeigt wird (nil in der Woche).
    func tagesfeld(_ tag: Kalendertag, monat: (jahr: Int, monat: Int)? = nil) -> Tagesfeld {
        let andererMonat: Bool
        if let monat {
            andererMonat = tag.jahr != monat.jahr || tag.monat != monat.monat
        } else {
            andererMonat = false
        }
        return Tagesfeld(
            tag: tag, istHeute: tag == heute, inVergangenheit: tag < heute,
            gehoertZuAnderemMonat: andererMonat, kacheln: kacheln(am: tag))
    }

    /// Die Woche (Montag bis Sonntag), in der `tag` liegt. So liefert die Wahl eines Tags im Monat oder Jahr seine Woche.
    public func woche(mit tag: Kalendertag) -> KalenderWoche {
        woche(montag: tag.montag, monat: nil)
    }

    /// Die Woche, in der heute liegt.
    public var dieseWoche: KalenderWoche { woche(mit: heute) }

    func woche(montag: Kalendertag, monat: (jahr: Int, monat: Int)?) -> KalenderWoche {
        let tage = (0..<7).map { tagesfeld(montag.plus(tage: $0), monat: monat) }
        let kw = montag.kalenderwoche
        return KalenderWoche(
            kalenderwoche: kw.woche, jahrDerWoche: kw.jahr, tage: tage,
            kopf: KalenderText.wochenKopf(montag: montag, sonntag: montag.plus(tage: 6), kalenderwoche: kw.woche))
    }

    /// Der Monat, in dem `tag` liegt: alle Wochen, die ihn berühren (4 bis 6).
    public func monat(mit tag: Kalendertag) -> KalenderMonat {
        let erster = tag.monatsErster
        let letzter = Kalendertag(jahr: tag.jahr, monat: tag.monat, tag: tag.tageImMonat)
        var wochen: [KalenderWoche] = []
        var montag = erster.montag
        while montag <= letzter {
            wochen.append(woche(montag: montag, monat: (tag.jahr, tag.monat)))
            montag = montag.plus(tage: 7)
        }
        return KalenderMonat(
            jahr: tag.jahr, monat: tag.monat,
            kopf: KalenderText.monatsKopf(jahr: tag.jahr, monat: tag.monat), wochen: wochen)
    }

    /// Das Jahr, in dem `tag` liegt: 12 Monate, je Tag ein Kästchen mit Farbe und Stand des wichtigsten Videos.
    public func jahr(mit tag: Kalendertag) -> KalenderJahr {
        let monate = (1...12).map { nummer -> JahresMonat in
            let erster = Kalendertag(jahr: tag.jahr, monat: nummer, tag: 1)
            let kaestchen = (0..<erster.tageImMonat).map { versatz -> JahresKaestchen in
                let tagImMonat = erster.plus(tage: versatz)
                let amTag = self.kacheln(am: tagImMonat)
                let wichtigstes = amTag.first
                return JahresKaestchen(
                    tag: tagImMonat, anzahl: amTag.count,
                    formatFarbe: wichtigstes?.formatFarbe, stand: wichtigstes?.stand,
                    istHeute: tagImMonat == heute, inVergangenheit: tagImMonat < heute)
            }
            return JahresMonat(
                monat: nummer, name: KalenderText.monat(nummer), kurzname: KalenderText.monatKurz(nummer),
                ersterWochentag: erster.wochentag, kaestchen: kaestchen)
        }
        return KalenderJahr(jahr: tag.jahr, kopf: String(tag.jahr), monate: monate)
    }

    // MARK: - Liste eines Tags

    /// Die Liste unter der Woche: dieselben Zeilen wie im Ordner (`Ordner.verweis`, `Ordner.bezugszeit`),
    /// in der Reihenfolge der Kacheln. Leer heute/Zukunft: Eingang mit dem Tag als Termin; leer in der Vergangenheit: nichts.
    public func liste(am tag: Kalendertag) -> TagesListe {
        let amTag = self.kacheln(am: tag)
        if amTag.isEmpty {
            return tag < heute ? .nichts : .neuesVideo(termin: tag)
        }
        return .eintraege(amTag.map { kachel in
            OrdnerEintrag(
                video: kachel.video,
                verweis: Ordner.verweis(von: kachel.video, videos: videos),
                bezugszeit: Ordner.bezugszeit(von: kachel.video, zeitzone: zeitzone))
        })
    }

    // MARK: - Blättern

    /// Der Bezugstag nach dem Blättern: Woche ±7 Tage, Monat ±1 Monat, Jahr ±12 Monate
    /// (gibt es den Tag dort nicht, der letzte des Monats). „Heute“ = `heute`.
    public static func blaettern(_ ansicht: KalenderAnsicht, von bezug: Kalendertag, um schritte: Int) -> Kalendertag {
        switch ansicht {
        case .woche: return bezug.plus(tage: 7 * schritte)
        case .monat: return bezug.plus(monate: schritte)
        case .jahr: return bezug.plus(monate: 12 * schritte)
        }
    }
}
