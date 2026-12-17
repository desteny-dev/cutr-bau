import Foundation

// Der Bestand eines Kontos (Auftrag VK1): je Video der Stand und der Stand am Bild, aus den Dokumenten
// und den Ereignissen der Drehs gerechnet. Die App übernimmt diese Werte und rechnet nichts selbst.
// Nichts davon wird gespeichert oder von Hand gesetzt. Die Regeln stehen woanders und werden nur aufgerufen:
// Takes und brauchbare Teile in `TakeAbleitung`, der Stand in `Stand.von`, das Bild in `BildStand.von`,
// ob ein Post unterwegs ist in `PostLauf.haeltVideoDa`.

/// Ein Dreh „In einem durch“, der fertig gedreht ist und auf das Zuordnen der Takes wartet (VK8).
public struct WartenderDreh: Hashable, Sendable {
    public var drehId: Kennung
    /// Nummer des Drehs im Video.
    public var nummer: Int
    public var start: Zeitpunkt

    /// „Dreh vom 11.12. wartet aufs Zuordnen.“
    public func satz(zeitzone: TimeZone = Takt.standardZeitzone) -> String {
        "Dreh vom " + KalenderText.tagMonat(Kalendertag(zeitpunkt: start, zeitzone: zeitzone)) + " wartet aufs Zuordnen."
    }
}

/// Was der Bestand von einem Video weiß.
public struct VideoBestand: Hashable, Sendable {
    public var video: Video
    /// Der genaue Stand (`Stand.von`).
    public var stand: Stand
    /// Der Stand am Bild (`BildStand.von`).
    public var bildStand: BildStand
    /// Die Teile des Plans mit einem brauchbaren Take (Zeichen ✓).
    public var teileMitBrauchbaremTake: Set<Kennung>
    /// Die Drehs „In einem durch“, die fertig sind und aufs Zuordnen warten (`DrehAblauf.wartetAufZuordnung`),
    /// der älteste zuerst. Leer, wenn keiner wartet (VK8).
    public var wartendeDrehs: [WartenderDreh]
    /// Der Satz zur Zeile in der Liste „wartet“ (VK4): was mit dem Post gerade geschieht, z. B. „Wird gerade hochgeladen“,
    /// oder bei einem endgültigen Fehler dessen Satz. `nil`, wenn nichts zu sagen ist (auch bei „Online“).
    public var postSatz: String?
    /// Wann der Post kommt (VK4): der früheste geplante Zeitpunkt der Läufe, die das Video „da“ halten. `nil` bei „Jetzt“ und ohne Post.
    public var postZeit: Zeitpunkt?

    /// Es wartet ein Dreh aufs Zuordnen.
    public var zuordnenWartet: Bool { !wartendeDrehs.isEmpty }

    public init(video: Video, stand: Stand, bildStand: BildStand, teileMitBrauchbaremTake: Set<Kennung>,
                wartendeDrehs: [WartenderDreh] = [], postSatz: String? = nil, postZeit: Zeitpunkt? = nil) {
        self.video = video
        self.stand = stand
        self.bildStand = bildStand
        self.teileMitBrauchbaremTake = teileMitBrauchbaremTake
        self.wartendeDrehs = wartendeDrehs
        self.postSatz = postSatz
        self.postZeit = postZeit
    }
}

/// Der Bestand aller Videos eines Kontos (ohne Papierkorb), in der Reihenfolge der Eingabe.
public struct Bestand: Sendable {
    public let videos: [VideoBestand]
    private let nachKennung: [Kennung: VideoBestand]

    /// - Parameters:
    ///   - videos: die Videos des Kontos (auch die im Papierkorb; sie werden übergangen).
    ///   - plaene: ihre Pläne (Pläne im Papierkorb und Pläne anderer Videos zählen nicht).
    ///   - drehs: alle Drehs mit ihren Ereignissen, so, wie `TakeAbleitung` sie nimmt. Drehs ohne Video (frei) zählen nicht.
    ///   - blaetter: Post-Blätter (vom Server; ohne sie gibt es kein „Fertig“).
    ///   - laeufe: Post-Läufe (vom Server; ohne sie gibt es kein „Wartet“).
    ///   - dateien: die Dateien der Kanäle (vom Server). Mit ihnen zählt eine gewählte Datei nur, wenn es sie gibt; `nil`: ungeprüft.
    ///   - jetzt: für die Sätze der Läufe (z. B. „Cutr versucht es um 14:05 noch einmal“).
    public init(
        videos: [Video],
        plaene: [Plan],
        drehs: [DrehMitEreignissen],
        blaetter: [PostBlatt] = [],
        laeufe: [PostLauf] = [],
        dateien: [Datei]? = nil,
        jetzt: Zeitpunkt = Zeitpunkt(Date()),
        zeitzone: TimeZone = Takt.standardZeitzone
    ) {
        var planJeVideo: [Kennung: Plan] = [:]
        for plan in plaene.ohnePapierkorb {
            planJeVideo[plan.videoId] = plan
        }
        var drehsJeVideo: [Kennung: [DrehMitEreignissen]] = [:]
        for dreh in drehs {
            guard let videoId = dreh.dreh.videoId else { continue }
            drehsJeVideo[videoId, default: []].append(dreh)
        }
        var liste: [VideoBestand] = []
        var jeKennung: [Kennung: VideoBestand] = [:]
        for video in videos.ohnePapierkorb {
            let plan = planJeVideo[video.id]
            var teile = TakeAbleitung.teileMitBrauchbaremTake(drehsJeVideo[video.id] ?? [])
            if let plan {
                teile.formIntersection(plan.alleTeile.map(\.id))
            }
            let stand = Stand.von(video: video, plan: plan, teileMitBrauchbaremTake: teile)
            let bild = BildStand.von(video: video, stand: stand, blaetter: blaetter, laeufe: laeufe, dateien: dateien)
            let wartende = Self.drehsDieWarten(drehsJeVideo[video.id] ?? [], plan: plan)
            let post = Self.postAngaben(video: video.id, bild: bild, laeufe: laeufe, jetzt: jetzt, zeitzone: zeitzone)
            let eintrag = VideoBestand(video: video, stand: stand, bildStand: bild, teileMitBrauchbaremTake: teile,
                                       wartendeDrehs: wartende, postSatz: post.satz, postZeit: post.zeit)
            liste.append(eintrag)
            jeKennung[video.id] = eintrag
        }
        self.videos = liste
        self.nachKennung = jeKennung
    }

    /// Je Video der älteste Dreh, der aufs Zuordnen wartet: die Eingabe für `AlsNaechstes.eintraege`.
    public var wartendeDrehs: [Kennung: WartenderDreh] {
        var ergebnis: [Kennung: WartenderDreh] = [:]
        for v in videos {
            if let erster = v.wartendeDrehs.first { ergebnis[v.video.id] = erster }
        }
        return ergebnis
    }

    /// Satz und Zeit zum Post eines Videos. Je Plattform zählt nur der neueste Lauf (`geaendertAm`). „Wartet“: der Satz des ersten
    /// Laufs (Reihenfolge der Plattformen), der das Video „da“ hält (`PostLauf.haeltVideoDa`), die Zeit der früheste geplante.
    /// Sonst, wenn nichts mehr läuft: der Satz eines endgültigen Fehlers. Bei „Online“ gibt es keinen Satz.
    private static func postAngaben(video: Kennung, bild: BildStand, laeufe: [PostLauf], jetzt: Zeitpunkt,
                                    zeitzone: TimeZone) -> (satz: String?, zeit: Zeitpunkt?) {
        guard bild != .online else { return (nil, nil) }
        var neueste: [PostLauf] = []
        for plattform in Plattform.allCases {
            let seine = laeufe.filter { $0.videoId == video && $0.plattform == plattform }
            if let lauf = seine.max(by: { $0.geaendertAm < $1.geaendertAm }) { neueste.append(lauf) }
        }
        let haltende = neueste.filter { $0.haeltVideoDa && $0.zustand != .online }
        if let erster = haltende.first {
            let zeit = haltende.compactMap(\.geplantFuer).min()
            return (PostZustandSatz.kurzSatz(erster, jetzt: jetzt, zeitzone: zeitzone), zeit)
        }
        if let fehler = neueste.first(where: { $0.zustand == .fehler }) {
            return (PostZustandSatz.anzeige(fehler, jetzt: jetzt, zeitzone: zeitzone).satz, nil)
        }
        return (nil, nil)
    }

    /// Die Drehs „In einem durch“ mit Ereignissen, die fertig sind und nicht bestätigt (Regel: `DrehAblauf.wartetAufZuordnung`).
    private static func drehsDieWarten(_ drehs: [DrehMitEreignissen], plan: Plan?) -> [WartenderDreh] {
        guard let plan else { return [] }
        var wartende: [WartenderDreh] = []
        for d in drehs where d.dreh.art == .inEinemDurch {
            guard let geraet = TakeAbleitung.regieGeraet(d) else { continue }
            let ablauf = DrehAblauf.wiederherstellen(dreh: d.dreh, plan: plan, geraetId: geraet, ereignisse: d.ereignisse)
            if ablauf.wartetAufZuordnung {
                wartende.append(WartenderDreh(drehId: d.dreh.id, nummer: d.dreh.nummer, start: d.dreh.start))
            }
        }
        return wartende.sorted { ($0.nummer, $0.drehId) < ($1.nummer, $1.drehId) }
    }

    /// Der Bestand eines Videos; nil, wenn es nicht zum Konto gehört oder im Papierkorb liegt.
    public subscript(videoId: Kennung) -> VideoBestand? {
        nachKennung[videoId]
    }
}
