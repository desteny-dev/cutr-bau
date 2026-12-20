import Foundation

// Auftrag DA12: die Erkennung auf der Dreh-Seite. Die Seite zeichnet nur; hier steht, was sie zeigt:
// - der Schalter „Takes von selbst erkennen“ (Standard an bei Ablesen, aus bei Frei) und wohin er wirkt,
// - womit die erste Aufnahme eines dynamischen Drehs beginnt (aus der Auswahl an der Pille),
// - die Timeline während des Drehs: aus den Drehs des Videos und dem, was die laufende Erkennung gerade sieht
//   (feste und vorläufige Takes zählen schon an der Pille, die Zahl stimmt danach mit dem End-Durchgang überein),
// - der Zeiger der Timeline und der Text der Szene, die gerade dran ist.
// Die Regeln der Erkennung selbst stehen in `Erkennung`/`LaufendeErkennung` (DA03, DA04, DA18), die der Timeline in `GrosseTimeline` (DA08).

/// Der Schalter „Takes von selbst erkennen“ auf der Seite. Er beginnt mit dem Standard zum Text-Modus (an bei Ablesen, aus bei Frei) und
/// folgt dem Text-Modus, solange der Nutzer ihn nicht selbst angetippt hat; danach gilt, was er gewählt hat.
public struct ErkennungsSchalter: Hashable, Sendable {
    public private(set) var an: Bool
    /// Der Nutzer hat den Schalter selbst gestellt.
    public private(set) var vomNutzer: Bool

    public init(textModus: DrehTextModus) {
        an = DrehSeite.erkennungStandard(textModus: textModus)
        vomNutzer = false
    }

    /// Der Text-Modus wurde umgeschaltet (Ablesen ⇄ Frei).
    public mutating func textModusGewechselt(_ modus: DrehTextModus) {
        if !vomNutzer { an = DrehSeite.erkennungStandard(textModus: modus) }
    }

    /// Der Nutzer tippt den Schalter.
    public mutating func setzen(_ ja: Bool) {
        an = ja
        vomNutzer = true
    }
}

/// Womit die erste Aufnahme eines dynamischen Drehs beginnt (`DrehSteuerung.startSetzen`).
public struct DrehStart: Hashable, Sendable {
    /// Der Bereich (Szene); nil = das ganze Video.
    public var bereichId: Kennung?
    /// „Ab hier“: die Aufnahme reicht bis zum Ende des Plans.
    public var abHier: Bool

    public init(bereichId: Kennung?, abHier: Bool) {
        self.bereichId = bereichId
        self.abHier = abHier
    }
}

/// Ein Take der laufenden Aufnahme als Chip unter der Timeline: wo er liegt und ob er fest ist.
public struct ErkennungsChip: Hashable, Sendable {
    public var takeId: Kennung
    public var bereichId: Kennung
    /// „1.2 Was wir bauen“ (Nummer und Name der Pille des Bereichs; ohne Pille nur das Wort „Take“).
    public var name: String
    public var fest: Bool
    /// „fest“ oder „vorläufig“.
    public var wort: String
}

/// Was die laufende Erkennung der Seite zu zeigen gibt.
public struct ErkennungsAnzeige: Hashable, Sendable {
    /// Alle Takes der laufenden Aufnahme in der Reihenfolge ihres Beginns.
    public var chips: [ErkennungsChip]
    /// Die Pillen (Kennung), in denen der vorläufige Take liegt (gestrichelter Rand): der Bereich und alles, was ihn enthält.
    public var vorlaeufigePillen: Set<Kennung>

    public static let leer = ErkennungsAnzeige(chips: [], vorlaeufigePillen: [])

    public var zahl: Int { chips.count }
}

/// Was die Timeline der Dreh-Seite in diesem Augenblick zeigt.
public struct DrehTimelineStand: Hashable, Sendable {
    public var timeline: GrosseTimeline
    /// Wo der Zeiger steht, solange aufgenommen wird; sonst nil.
    public var zeigerMs: Int?
    public var anzeige: ErkennungsAnzeige
}

extension DrehSeite {
    /// Die Beschriftung des Schalters im Menü „Optionen“.
    public static let erkennungWort = "Takes von selbst erkennen"
    public static let festWort = "fest"
    public static let vorlaeufigWort = "vorläufig"

    /// Standard des Schalters: an beim Ablesen (der Text sagt, wo man ist), aus beim freien Sprechen.
    public static func erkennungStandard(textModus: DrehTextModus) -> Bool {
        textModus == .ablesen
    }

    /// Die Erkennung gibt es im Dreh mit einem iPhone; mit den gekoppelten Kameras (E07) dreht die Seite wie bisher.
    public static func erkennungMoeglich(mitKameras: Bool) -> Bool {
        !mitKameras
    }

    /// Womit die erste Aufnahme beginnt, wenn an der Pille `auswahl` gewählt ist: alles = das ganze Video, eine Szene = nur sie,
    /// „Ab hier“ und „von–bis“ = von dort bis zum Ende.
    public static func start(auswahl: AufnahmeAuswahl, plan: Plan) -> DrehStart {
        switch auswahl {
        case .alles, .nochmal:
            return DrehStart(bereichId: nil, abHier: false)
        case .teil(let id):
            return DrehStart(bereichId: bekannt(id, plan: plan), abHier: false)
        case .abHier(let id):
            return DrehStart(bereichId: bekannt(id, plan: plan), abHier: bekannt(id, plan: plan) != nil)
        case .vonBis(let von, _):
            return DrehStart(bereichId: bekannt(von, plan: plan), abHier: bekannt(von, plan: plan) != nil)
        }
    }

    private static func bekannt(_ id: Kennung, plan: Plan) -> Kennung? {
        plan.alleTeile.first { $0.id == id && $0.art != .bRoll }?.id
    }

    /// Die Szene (Teil) hinter einer Pille: die Szene selbst, bei einem Abschnitt seine Szene, bei einem Kapitel die erste Szene darin.
    public static func szeneId(pille: GrossePille, plan: Plan) -> Kennung? {
        switch pille.ebene {
        case .szene:
            return plan.alleTeile.first { $0.id == pille.id }?.id
        case .kapitel:
            return plan.abschnitte.first { $0.id == pille.id }?.teile.first { $0.art != .bRoll }?.id
        case .abschnitt:
            return plan.alleTeile.first { teil in (teil.abschnitte ?? []).contains { $0.id == pille.id } }?.id
        }
    }

    // MARK: Zustand der Seite

    /// Der Stand für die Seite im dynamischen Dreh: Die Steuerung kennt dort keinen Teil (die Takes entstehen aus den Wörtern); die
    /// Szene, die gerade dran ist (der Zeiger), liefert Nummer und Text. Vor dem Start und nach dem Ende bleibt der Stand, wie er ist.
    public static func dynamischerStand(_ ansicht: SteuerungsAnsicht, zeigerBereich: Kennung?, plan: Plan) -> DrehSeitenStand {
        var stand = DrehSeitenStand(ansicht)
        switch ansicht.phase {
        case .aufnahme, .nachlauf, .pause, .countdown:
            guard let id = zeigerBereich, let nr = plan.alleTeile.firstIndex(where: { $0.id == id }) else { return stand }
            stand.teilId = id
            stand.teilNummer = nr + 1
        case .bereit, .fertig, .alleBestaetigen:
            break
        }
        return stand
    }

    // MARK: Timeline

    /// Der Dreh, wie er jetzt aussähe, wenn die Aufnahme hier endete: die offene Aufnahme geschlossen und das, was die laufende
    /// Erkennung sieht (feste und vorläufige Takes), als `takes_erkannt` dazu. Es ändert nichts am Ablauf der Steuerung (Kopie).
    /// Ohne laufende Erkennung bleibt der Ablauf, wie er ist.
    public static func laufenderDreh(ablauf: DrehAblauf, stand: LaufenderStand?, jetztMs: Int) -> DrehMitEreignissen {
        guard ablauf.dreh.art == .dynamisch, let stand, !stand.takes.isEmpty, ablauf.aufnahmeOffen else {
            return ablauf.mitEreignissen
        }
        var kopie = ablauf
        let clip = ablauf.ereignisse.filter { $0.art == .aufnahmeStart }.count
        kopie.offeneAufnahmeBeenden(nichtFruehrerAlsMs: jetztMs)
        let inhalt = TakesErkannt(clip: clip, takes: stand.takes.map { $0.take }, pruefen: [])
        _ = try? kopie.takesErkanntSchreiben(inhalt, zeitMs: max(jetztMs, TakeAbleitung.letzteAufnahmeMs(kopie.ereignisse)))
        return kopie.mitEreignissen
    }

    /// Die Timeline der Dreh-Seite mit dem laufenden Dreh an seiner Stelle.
    /// - Parameters:
    ///   - drehs: alle gespeicherten Drehs des Videos (der laufende darf dabei sein, `laufend` ersetzt ihn).
    ///   - laufend: der Ablauf des Drehs (dynamisch: mit der laufenden Erkennung), nil vor dem ersten Dreh.
    ///   - stand: was die laufende Erkennung gerade sieht (nil: keine Erkennung oder keine Aufnahme).
    ///   - zeigerBereich: der Bereich, in dem es gerade weitergeht (Zeiger der Steuerung); nil, wenn keiner.
    ///   - jetztMs: Zeit im Dreh.
    ///   - aufnahmeLaeuft: es wird aufgenommen (sonst gibt es keinen Zeiger).
    public static func timelineStand(
        plan: Plan, tempo: Int?, drehs: [DrehMitEreignissen], laufend: DrehAblauf?, stand: LaufenderStand?,
        zeigerBereich: Kennung?, jetztMs: Int, aufnahmeLaeuft: Bool
    ) -> DrehTimelineStand {
        // Die Erkennung zählt nur, wenn sie beim Start der laufenden Aufnahme an war (`aufnahme_start.erkennung`); sonst gibt es keine Takes zu zeigen.
        let erkennt = laufend?.ereignisse.last { $0.art == .aufnahmeStart }?.aufnahmeErkennung ?? false
        let stand = (aufnahmeLaeuft && erkennt) ? stand : nil
        let live = laufend.map { laufenderDreh(ablauf: $0, stand: stand, jetztMs: jetztMs) }
        let alle = mitLaufendem(drehs, laufend: live)
        var timeline = GrosseTimeline.bauen(plan: plan, tempo: tempo, drehs: alle)
        var zeiger: Int?
        if aufnahmeLaeuft, let id = zeigerBereich, let ablauf = laufend {
            // Der Zeiger steht am Ende dessen, was im Bereich bisher aufgenommen wurde: seit dem letzten Take dort, sonst seit Beginn der
            // Aufnahme. Läuft der Take länger, als dort schon gilt (Erkennung aus), wird der Bereich so breit.
            let blatt = timeline.pille(id)?.bereiche.first ?? id
            let hierher = Set((timeline.pille(id)?.bereiche ?? []) + [id])
            let letzter = stand?.takes.last { hierher.contains($0.take.bereichId) }
            let beginn = letzter?.take.vonMs ?? ablauf.ereignisse.last { $0.art == .aufnahmeStart || $0.art == .grenze }?.zeitMs ?? 0
            let mitlauf = MitlaufTake(bereichId: blatt, dauerMs: max(0, jetztMs - beginn))
            timeline = GrosseTimeline.bauen(plan: plan, tempo: tempo, drehs: alle, laufend: mitlauf)
            zeiger = timeline.zeigerMs(laufend: mitlauf)
        }
        let anzeige = erkennungsAnzeige(stand: stand, timeline: timeline)
        return DrehTimelineStand(timeline: timeline, zeigerMs: zeiger, anzeige: anzeige)
    }

    /// Die Chips der laufenden Aufnahme und die Pillen mit dem vorläufigen Take.
    public static func erkennungsAnzeige(stand: LaufenderStand?, timeline: GrosseTimeline) -> ErkennungsAnzeige {
        guard let stand, !stand.takes.isEmpty else { return .leer }
        let chips = stand.takes.map { t -> ErkennungsChip in
            let pille = timeline.pille(t.take.bereichId)
            let name = pille.map { $0.nummer + " " + $0.name } ?? "Take"
            return ErkennungsChip(takeId: t.take.takeId, bereichId: t.take.bereichId, name: name, fest: t.fest,
                                  wort: t.fest ? festWort : vorlaeufigWort)
        }
        var pillen: Set<Kennung> = []
        for t in stand.takes where !t.fest {
            let id = t.take.bereichId
            let blaetter = Set((timeline.pille(id)?.bereiche ?? []) + [id])
            for p in timeline.pillen where p.id == id || !blaetter.isDisjoint(with: Set(p.bereiche)) {
                pillen.insert(p.id)
            }
        }
        return ErkennungsAnzeige(chips: chips, vorlaeufigePillen: pillen)
    }
}

extension DrehSeite {
    /// Für die Bilder (Katalog): die Timeline mitten in einer Aufnahme mit erfundenen Takes. `fest` und `vorlaeufig` sind Bereiche
    /// (Szenen) des Plans; jeder Take dauert `dauerJeTakeMs`, danach läuft die Aufnahme noch `weiterMs` im Bereich unter dem Zeiger
    /// (der letzte Take, sonst `zeigerBereich`). Es ist derselbe Weg wie in der App (`timelineStand`), nur ohne Steuerung und Mikrofon.
    /// Mit `erkennung` false gibt es keine Chips: Die Takes entstünden erst aus den Tipps. Mit `laeuft` false steht die Seite vor dem
    /// Start: kein Zeiger, keine Chips, die Takes der Aufnahme zählen als gedreht.
    public static func beispielTimeline(
        plan: Plan, tempo: Int?, fest: [Kennung], vorlaeufig: Kennung?, erkennung: Bool = true,
        zeigerBereich: Kennung? = nil, dauerJeTakeMs: Int = 4_000, weiterMs: Int = 3_000, laeuft: Bool = true
    ) -> DrehTimelineStand {
        let dreh = Dreh(id: Kennung(), videoId: plan.videoId, nummer: 1, art: .dynamisch, teilIds: [],
                        start: Zeitpunkt(millisekunden: 0))
        var ablauf = DrehAblauf(dreh: dreh, plan: plan, geraetId: Kennung())
        _ = try? ablauf.aufnahmeStarten(bereichId: nil, erkennung: erkennung, abHier: false, zeitMs: 0)
        var takes: [LaufenderTake] = []
        var ort = 0
        for id in fest {
            let take = ErkannterTake(bereichId: id, vonMs: ort, bisMs: ort + dauerJeTakeMs, saetze: [])
            takes.append(LaufenderTake(take: take, fest: true))
            ort += dauerJeTakeMs
        }
        if let id = vorlaeufig {
            let take = ErkannterTake(bereichId: id, vonMs: ort, bisMs: ort + dauerJeTakeMs, saetze: [])
            takes.append(LaufenderTake(take: take, fest: false))
            ort += dauerJeTakeMs
        }
        let stand = LaufenderStand(takes: takes, pruefen: [], festBisMs: fest.isEmpty ? 0 : dauerJeTakeMs * fest.count)
        if !laeuft {
            let gedreht = laufenderDreh(ablauf: ablauf, stand: stand, jetztMs: ort)
            return DrehTimelineStand(
                timeline: GrosseTimeline.bauen(plan: plan, tempo: tempo, drehs: [gedreht]), zeigerMs: nil, anzeige: .leer)
        }
        return timelineStand(
            plan: plan, tempo: tempo, drehs: [], laufend: ablauf, stand: stand,
            zeigerBereich: vorlaeufig ?? fest.last ?? zeigerBereich, jetztMs: ort + weiterMs, aufnahmeLaeuft: true)
    }
}
