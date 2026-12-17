import Foundation

// Die Seite eines Videos (Auftrag D4, Punkt 3 und 7): der Stand als Verlauf mit Datum, die passende nächste Handlung,
// die Zahlen je Post und die letzten Videos für das Dashboard. Alles, was die Seite zeigt, wird hier gerechnet;
// die Oberfläche übernimmt es. Die Regeln des Stands stehen weiter nur in `Stand.von` und `BildStand.von`,
// die des nächsten Schritts in `NaechsterSchritt.nach`: Dieser Teil ruft sie nur auf.

/// Die fünf Stufen des Verlaufs eines Videos, in der Reihenfolge, in der sie erreicht werden.
public enum VerlaufStufe: String, Hashable, Sendable, CaseIterable {
    case geplant
    case gedreht
    case imSchnitt = "im_schnitt"
    case fertig
    case online

    /// Das Wort in der Oberfläche.
    public var wort: String {
        switch self {
        case .geplant: return "Geplant"
        case .gedreht: return "Gedreht"
        case .imSchnitt: return "Im Schnitt"
        case .fertig: return "Fertig"
        case .online: return "Online"
        }
    }
}

extension VerlaufStufe {
    /// Die Stelle in der Reihenfolge (0 = Geplant … 4 = Online).
    public var rang: Int {
        switch self {
        case .geplant: return 0
        case .gedreht: return 1
        case .imSchnitt: return 2
        case .fertig: return 3
        case .online: return 4
        }
    }
}

/// Ein Schritt im Verlauf eines Videos.
public struct VerlaufSchritt: Hashable, Sendable {
    public var stufe: VerlaufStufe
    /// Ist dieser Schritt geschafft?
    public var erreicht: Bool
    /// Der erste Schritt, der noch nicht geschafft ist (höchstens einer je Video; ist das Video online, ist keiner dran).
    public var istDran: Bool
    /// Wann der Schritt geschafft wurde, soweit die Daten es wissen (sonst nil; nie geraten).
    public var zeit: Zeitpunkt?
    /// „Mo 18:00“ oder „3.12.“ (`Zahlen.zeitText`); nil ohne Zeit.
    public var zeitText: String?
    /// Eine kurze Angabe dazu, z. B. „2 von 3 Teilen“; nil, wenn es nichts zu sagen gibt.
    public var zusatz: String?
}

/// Was auf der Seite eines Videos der eine Knopf tut.
public enum VideoHandlung: String, Hashable, Sendable, CaseIterable {
    case drehen
    case uebergabe
    case posten

    /// Beschriftung des Knopfs.
    public var titel: String {
        switch self {
        case .drehen: return "Drehen"
        case .uebergabe: return "Übergabe"
        case .posten: return "Posten"
        }
    }
}

/// Eine Zeile „Zahlen je Plattform“ auf der Seite eines Videos.
public struct VideoPostZeile: Hashable, Sendable {
    public var plattform: Plattform
    /// YT · IG · TT · PI
    public var kuerzel: String
    /// „Mo 18:00“ bzw. „3.12.“
    public var zeitText: String
    /// Aufrufe im Kurz-Format; „–“, wenn die Daten sie für diesen Post nicht einzeln kennen.
    public var aufrufeText: String
    public var link: String?
}

/// Ein Teil des Plans auf der Seite eines Videos, mit dem Zeichen, das der Dreh ihm gegeben hat.
public struct VideoTeilZeile: Hashable, Sendable {
    public var id: Kennung
    /// Titel des Abschnitts, zu dem der Teil gehört.
    public var abschnitt: String
    public var titel: String
    /// ✓ · ? · ✕; nil, solange der Teil noch nicht gedreht wurde (kein Take, nichts von Hand).
    public var zeichen: TeilZeichen?
    public var takes: Int
}

/// Das Material eines Videos: was bisher gedreht wurde.
public struct VideoMaterial: Hashable, Sendable {
    public var drehs: Int
    public var takes: Int

    /// „2 Drehs · 5 Takes“; nil, wenn noch nichts gedreht wurde.
    public var text: String? {
        guard drehs > 0 else { return nil }
        let dreh = drehs == 1 ? "1 Dreh" : "\(drehs) Drehs"
        let take = takes == 1 ? "1 Take" : "\(takes) Takes"
        return "\(dreh) · \(take)"
    }
}

/// Das beste Video eines Kanals (Tab Kanal, Ansicht Gesamt).
public struct BestesVideo: Hashable, Sendable {
    public var video: Video
    public var aufrufe: Int

    public init(video: Video, aufrufe: Int) {
        self.video = video
        self.aufrufe = aufrufe
    }
}

public enum VideoVerlauf {
    /// So viele Videos zeigt das Dashboard unter „Letzte Videos“ (ein Raster zu 2 × 2).
    public static let anzahlLetzte = 4

    /// Die fünf Schritte eines Videos.
    /// - Parameters:
    ///   - bestand: der Bestand des Videos (`Bestand`): Stand und Bild-Stand.
    ///   - plan: sein Plan (für „2 von 3 Teilen“); nil ohne Plan.
    ///   - drehs: die Drehs dieses Videos (für den Tag des letzten Drehs); andere werden übergangen.
    ///   - jetzt: für den Text der Zeit; der Kern liest nie die Uhr.
    public static func schritte(
        bestand: VideoBestand, plan: Plan?, drehs: [Dreh], jetzt: Zeitpunkt
    ) -> [VerlaufSchritt] {
        let video = bestand.video
        let stand = bestand.stand
        let teile = zuDrehendeTeile(plan: plan, video: video)
        let gedrehtTeile = teile.filter { bestand.teileMitBrauchbaremTake.contains($0) }.count

        // Alle fünf Häkchen kommen aus einer Zahl: der erreichten Stufe (`erreichteStufe`). Dieselbe Quelle liest `handlung`.
        let erreicht = erreichteStufe(bestand: bestand)
        func schafft(_ stufe: VerlaufStufe) -> Bool {
            guard let erreicht else { return false }
            return erreicht.rang >= stufe.rang
        }
        let geplantErreicht = schafft(.geplant)
        let gedrehtErreicht = schafft(.gedreht)
        let schnittErreicht = schafft(.imSchnitt)
        let fertigErreicht = schafft(.fertig)
        let onlineErreicht = schafft(.online)

        let letzterDreh = drehs
            .filter { $0.videoId == video.id }
            .map { $0.ende ?? $0.start }
            .max()

        var zusatzGedreht: String?
        if !teile.isEmpty {
            zusatzGedreht = gedrehtErreicht
                ? "\(teile.count) Teile"
                : "\(gedrehtTeile) von \(teile.count) Teilen"
        }

        var schritte: [VerlaufSchritt] = []
        func dazu(_ stufe: VerlaufStufe, _ erreicht: Bool, zeit: Zeitpunkt?, zusatz: String?) {
            let istDran = !erreicht && !schritte.contains(where: { $0.istDran })
            let zeigtZeit: Zeitpunkt? = erreicht ? zeit : nil
            let zeigtZusatz: String? = (erreicht || istDran) ? zusatz : nil
            var zeitText: String?
            if let zeigtZeit {
                zeitText = Zahlen.zeitText(zeigtZeit, jetzt: jetzt)
            }
            schritte.append(VerlaufSchritt(
                stufe: stufe, erreicht: erreicht, istDran: istDran,
                zeit: zeigtZeit, zeitText: zeitText, zusatz: zeigtZusatz))
        }
        dazu(.geplant, geplantErreicht, zeit: video.angelegtAm, zusatz: nil)
        dazu(.gedreht, gedrehtErreicht, zeit: letzterDreh, zusatz: zusatzGedreht)
        dazu(.imSchnitt, schnittErreicht, zeit: video.zumSchnittUebergebenAm, zusatz: nil)
        dazu(.fertig, fertigErreicht, zeit: nil, zusatz: nil)
        dazu(.online, onlineErreicht, zeit: video.ersterPost, zusatz: nil)
        return schritte
    }

    /// Die höchste Stufe, die ein Video erreicht hat; nil bei einer bloßen Idee. Die einzige Stelle dieser Regel:
    /// die Häkchen der Stand-Leiste (`schritte`) und der eine Knopf (`handlung`) lesen beide nur diese Stufe.
    /// „Fertig“ gilt nur, wenn alle Teile gedreht sind (Stand mindestens „gedreht“): Eine Datei an einem Video, das erst geplant ist,
    /// ist kein Fertig. Ausnahme: ein Short aus einem anderen Video (`originalId`) wird nicht eigens gedreht, bei ihm genügt die Datei
    /// (wie `BildStand.von`). Eine Stufe schließt alle davor ein; die Häkchen stehen immer von links lückenlos.
    public static func erreichteStufe(bestand: VideoBestand) -> VerlaufStufe? {
        let stand = bestand.stand
        if stand == .online { return .online }
        let dateiDa = bestand.bildStand == .fertig || bestand.bildStand == .wartet
        let brauchtKeinenDreh = bestand.video.originalId != nil
        if dateiDa && (stand >= .gedreht || brauchtKeinenDreh) { return .fertig }
        if stand >= .imSchnitt { return .imSchnitt }
        if stand >= .gedreht { return .gedreht }
        if stand >= .geplant { return .geplant }
        return nil
    }

    /// Der erste Schritt der Leiste, der noch nicht geschafft ist (nil, wenn das Video online ist).
    public static func draneStufe(bestand: VideoBestand) -> VerlaufStufe? {
        let erreicht = erreichteStufe(bestand: bestand)
        return VerlaufStufe.allCases.first { stufe in
            guard let erreicht else { return true }
            return stufe.rang > erreicht.rang
        }
    }

    /// Die Teile des Plans, die gedreht werden müssen (alle außer B-Roll), als Kennungen; ein Plan eines anderen Videos zählt nicht.
    static func zuDrehendeTeile(plan: Plan?, video: Video) -> [Kennung] {
        guard let plan, plan.videoId == video.id else { return [] }
        return plan.alleTeile.filter { $0.art != .bRoll }.map(\.id)
    }

    /// Der eine Knopf der Seite: Drehen, Übergabe oder Posten; nil, wenn nichts mehr zu tun ist.
    /// Der Schritt kommt aus `NaechsterSchritt.nach`; „Online eintragen“ heißt auf der Seite „Posten“.
    /// Liegt die fertige Datei da, alles gedreht ist und noch kein Post, ist Posten der nächste Schritt.
    /// Wartet schon ein Post, gibt es keinen Knopf.
    public static func handlung(bestand: VideoBestand, stammtAusAnderemVideo: Bool = false) -> VideoHandlung? {
        // Wie die Leiste: nur die erreichte Stufe zählt (`erreichteStufe`), nie die Datei allein.
        switch erreichteStufe(bestand: bestand) {
        case .online?: return nil
        case .fertig?: return bestand.bildStand == .wartet ? nil : .posten
        case .geplant?, .gedreht?, .imSchnitt?, nil: break
        }
        guard let schritt = NaechsterSchritt.nach(stand: bestand.stand, stammtAusAnderemVideo: stammtAusAnderemVideo) else {
            return nil
        }
        switch schritt {
        // .zuordnen (VK8) kommt nicht aus dem Stand, sondern aus den Drehs; das Zuordnen passiert im Dreh, also auch hier „Drehen“.
        case .planen, .drehen, .zuordnen: return .drehen
        case .uebergabe: return .uebergabe
        case .online: return .posten
        }
    }

    /// Die Zeilen „Zahlen je Plattform“: ein Post je Zeile, der früheste zuerst.
    /// Die Daten kennen bisher nur die Aufrufe des ganzen Videos. Hat das Video genau einen Post, gehören sie ihm;
    /// bei mehreren Posts steht je Post „–“ (nie geraten oder geteilt).
    /// - Parameters:
    ///   - aufrufeGesamt: Aufrufe des Videos, soweit bekannt.
    public static func postZeilen(video: Video, aufrufeGesamt: Int?, jetzt: Zeitpunkt) -> [VideoPostZeile] {
        let geordnet = video.posts.enumerated()
            .sorted { $0.element.zeit != $1.element.zeit ? $0.element.zeit < $1.element.zeit : $0.offset < $1.offset }
            .map(\.element)
        let einzigerPost = geordnet.count == 1
        return geordnet.map { post in
            VideoPostZeile(
                plattform: post.plattform,
                kuerzel: post.plattform.kuerzel,
                zeitText: Zahlen.zeitText(post.zeit, jetzt: jetzt),
                aufrufeText: einzigerPost ? ZahlenText.kurz(aufrufeGesamt) : ZahlenText.fehlt,
                link: post.link)
        }
    }

    /// Die letzten Videos für das Dashboard: die zuletzt online gegangenen, das neueste zuerst, höchstens `anzahlLetzte`.
    /// - Parameters:
    ///   - plattform: nur Videos mit einem Post auf dieser Plattform (nil = alle).
    public static func letzte(videos: [Video], plattform: Plattform? = nil) -> [VerlaufEintrag] {
        Array(Verlauf.eintraege(videos: videos, plattform: plattform).prefix(anzahlLetzte))
    }

    /// Das beste Video des Kanals: unter den Videos, die online sind, das mit den meisten bekannten Aufrufen
    /// (gleich viele: die kleinere Kennung). Videos, zu denen die Daten keine Aufrufe kennen, zählen nicht; ohne Treffer nil.
    public static func bestes(videos: [Video], aufrufe: [Kennung: Int]) -> BestesVideo? {
        var treffer: BestesVideo?
        for eintrag in Verlauf.eintraege(videos: videos, plattform: nil) {
            guard let zahl = aufrufe[eintrag.video.id] else { continue }
            if let bisher = treffer {
                let mehr = zahl > bisher.aufrufe
                let gleichUndFrueher = zahl == bisher.aufrufe && eintrag.video.id < bisher.video.id
                if mehr || gleichUndFrueher { treffer = BestesVideo(video: eintrag.video, aufrufe: zahl) }
            } else {
                treffer = BestesVideo(video: eintrag.video, aufrufe: zahl)
            }
        }
        return treffer
    }

    /// Die kurze Angabe unter einem Video im Raster „Letzte Videos“: Aufrufe und der Tag des Posts, z. B. „1,2k Aufrufe · 3.12.“.
    /// Ohne bekannte Aufrufe steht dort „– Aufrufe“ (nie eine geratene Zahl).
    public static func kurzeZahlen(eintrag: VerlaufEintrag, aufrufe: Int?, jetzt: Zeitpunkt) -> String {
        let aufrufeText = ZahlenText.kurz(aufrufe)
        let tag = Zahlen.zeitText(eintrag.zeit, jetzt: jetzt)
        return "\(aufrufeText) Aufrufe · \(tag)"
    }

    /// Die Teile des Plans mit ihrem Zeichen (✓ · ? · ✕) nach den Drehs dieses Videos; die Zeichen rechnet `TakeAbleitung.teile`.
    /// Ohne Plan (oder bei dem eines anderen Videos) ist die Liste leer.
    public static func teileZeilen(plan: Plan?, video: Video, drehs: [DrehMitEreignissen]) -> [VideoTeilZeile] {
        guard let plan, plan.videoId == video.id else { return [] }
        let eigene = drehs.filter { $0.dreh.videoId == video.id }
        let ids = plan.alleTeile.map(\.id)
        var ergebnis: [Kennung: TeilErgebnis] = [:]
        for eintrag in TakeAbleitung.teile(eigene, teilIds: ids) {
            ergebnis[eintrag.teilId] = eintrag
        }
        var zeilen: [VideoTeilZeile] = []
        for abschnitt in plan.abschnitte {
            for teil in abschnitt.teile {
                let treffer = ergebnis[teil.id]
                let gedreht = (treffer?.takes.isEmpty == false) || treffer?.vonHand == true
                zeilen.append(VideoTeilZeile(
                    id: teil.id, abschnitt: abschnitt.titel, titel: teil.titel,
                    zeichen: gedreht ? treffer?.zeichen : nil, takes: treffer?.takes.count ?? 0))
            }
        }
        return zeilen
    }

    /// Das Material des Videos: wie viele Drehs und Takes es bisher gibt (nur Drehs dieses Videos).
    public static func material(video: Video, drehs: [DrehMitEreignissen]) -> VideoMaterial {
        let eigene = drehs.filter { $0.dreh.videoId == video.id }
        return VideoMaterial(drehs: eigene.count, takes: TakeAbleitung.takes(eigene).count)
    }
}
