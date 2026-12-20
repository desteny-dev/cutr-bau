import Foundation

/// Wie eine Aufnahme ausgewertet wird (Konzept DA 3.1, 3.7, 3.8).
public enum ErkennungsArt: String, Hashable, Sendable, CaseIterable {
    /// Ablesen, Erkennung an: Takes aus der Stimme (3.2), Tipps sind sichere Grenzen.
    case ablesen
    /// Ablesen, Erkennung aus: Takes nur aus den Tipps, am Bereich unter dem Zeiger (3.7).
    case ohneErkennung = "ohne_erkennung"
    /// Frei: Takes nur aus den Tipps; „Nochmal“ schneidet nicht (3.8).
    case frei
}

/// Ein Tipp während der Aufnahme (Ereignis `grenze`) mit seiner Zeit in ms im Dreh.
public struct ErkennungsTipp: Hashable, Sendable {
    public var zeitMs: Int
    public var grenze: Grenze

    public init(zeitMs: Int, grenze: Grenze) {
        self.zeitMs = zeitMs
        self.grenze = grenze
    }
}

/// Eine gerechnete Auslassung (Konzept DA 2.11): eine Spanne einer Aufnahme in ms im Dreh, die der Rohschnitt überspringt. Der Take
/// bleibt, wie er ist; nichts wird gespeichert (gespeichert werden nur Auslassungen von Hand und von der KI, `auslassen`).
public struct GerechneteAuslassung: Hashable, Sendable {
    public var clip: Int
    public var vonMs: Int
    public var bisMs: Int
    /// Der Take, in dem die Spanne liegt.
    public var takeId: Kennung

    public init(clip: Int, vonMs: Int, bisMs: Int, takeId: Kennung) {
        self.clip = clip
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.takeId = takeId
    }
}

/// Alles, was die Erkennung danach für eine Aufnahme braucht. Zeiten in ms im Dreh.
public struct ErkennungsEingang: Hashable, Sendable {
    /// Die Bereiche der Auswahl in Plan-Reihenfolge (`TeilText.teilId` = Kennung des Bereichs; keine Sätze = ohne Text): mit Erkennung
    /// die kleinsten, ohne Erkennung und bei Frei die Ebene der gewählten Pille (`Erkennung.bereiche(plan:auswahl:abHier:schalter:art:)`).
    public var bereiche: [TeilText]
    public var woerter: [Wort]
    public var aufnahme: BelegungAufnahme
    public var tipps: [ErkennungsTipp]
    /// Der Bereich unter dem Zeiger beim Start (`aufnahme_start`); nil = der erste Bereich.
    public var startBereichId: Kennung?
    public var art: ErkennungsArt
    public var sprache: String
    /// Gemessene Stille der Aufnahme in ms im Dreh (`Pegel.stille(abMs:)` mit dem Beginn der Aufnahme im Dreh, Auftrag DA16):
    /// Grenzen an Wörtern rasten daran ein (`Einrasten`). Leer = ohne Pegel, wie vor DA16.
    public var stille: [DrehSpanne]

    public init(bereiche: [TeilText], woerter: [Wort], aufnahme: BelegungAufnahme, tipps: [ErkennungsTipp] = [],
                startBereichId: Kennung? = nil, art: ErkennungsArt = .ablesen, sprache: String = "en",
                stille: [DrehSpanne] = []) {
        self.bereiche = bereiche
        self.woerter = woerter
        self.aufnahme = aufnahme
        self.tipps = tipps
        self.startBereichId = startBereichId
        self.art = art
        self.sprache = sprache
        self.stille = stille
    }
}

/// Erkennung danach (Auftrag DA03, Konzept DA 3.2–3.8): aus den Wörtern einer ganzen Aufnahme, dem Text der gewählten
/// kleinsten Bereiche und den Tipps die Takes (je kleinstem Bereich, mit Satz-Zeiten) und die Prüf-Stücke.
///
/// Ablesen mit Erkennung (3.2):
/// - A: Weg durch den Text im Nachhinein (`Nachhinein.weg`, mit Speichergrenze).
/// - B: Ein Lauf endet am nächsten Bereich, an einem neuen Ansatz (Sprung zurück an einen Satzanfang), wenn die Stelle verloren
///   ist (`AbgleichRegeln.verlorenMs` ohne passendes Wort oder mehr als `fremdeWoerter` fremde Wörter am Stück), am Ende und an
///   jedem Tipp.
/// - C: Grenzen erstes Wort − `randMs`, letztes Wort + `randMs`; zu dicht: Mitte der Pause. Mit Pegel ab dem eingerasteten Punkt
///   (`Einrasten`, DA16). Danach durch die `Belegung`.
/// - D: Sicher ab `AbgleichRegeln.neustartWoerter` passenden Wörtern, 1 s Länge, `sicherAb` % erkannt und ohne zweiten Bereich,
///   der ebenso gut passt; sonst ein Prüf-Stück mit Vorschlag.
/// - E: Wörter in keinem Take: „Sonst gesagt“ (unter `sehrKurzUnter` Wörtern sehr kurz).
/// Ohne Erkennung und bei Frei entstehen die Takes nur aus den Tipps (3.7, 3.8). Ein Bereich ohne Text gilt wie Frei.
public enum Erkennung {
    /// Rand vor dem ersten und nach dem letzten Wort (dieselbe Zahl wie beim Zuordnen).
    public static let randMs = Zuordnen.randMs
    /// Ab so viel Prozent erkannt kann ein Take sicher sein.
    public static let sicherAb = Zuordnen.sicherAb
    /// Kürzeste Spanne (dieselbe Zahl wie in der Belegung).
    public static let kuerzesterMs = Belegung.kuerzesteSpanneMs
    /// Mehr fremde Wörter am Stück (nicht im Text, nicht nur falsch verstanden): die Stelle ist verloren (Konzept 3.2 B3, neu).
    public static let fremdeWoerter = 6
    /// „Sonst gesagt“ mit weniger Wörtern ist „sehr kurz“ (Konzept 3.2 E, neu).
    public static let sehrKurzUnter = 3
    /// Höchstens so viele Vorschläge an einem Prüf-Stück.
    static let hoechstensVorschlaege = 2

    // MARK: - Eingang

    /// Die kleinsten Bereiche eines Plans in Reihenfolge: je Abschnitt (`TeilAbschnitt`) einer, sonst je Szene einer.
    /// Sätze nur, wenn die Szene gesprochen und als Text gezeigt wird (`PlanRechnung.abgleichText`), sonst ohne Text.
    /// `auswahl`: Kennung eines Kapitels, einer Szene oder eines Abschnitts (nil = das ganze Video); `abHier`: von dort bis zum Ende.
    /// Nummer = Stelle des Bereichs im ganzen Plan (ab 1).
    public static func bereiche(plan: Plan, auswahl: Kennung? = nil, abHier: Bool = false,
                                schalter: DrehTextModus? = nil) -> [TeilText] {
        var alle: [(text: TeilText, knoten: Set<Kennung>)] = []
        for kapitel in plan.abschnitte {
            for szene in kapitel.teile {
                let text = PlanRechnung.abgleichText(szene, schalter: schalter)
                let abschnitte = PlanGliederung.gueltigeAbschnitte(von: szene)
                if abschnitte.isEmpty {
                    let t = TeilText(teilId: szene.id, nummer: alle.count + 1, saetze: text, festeDauerMs: szene.festeDauerMs)
                    alle.append((t, [kapitel.id, szene.id]))
                    continue
                }
                for (stelle, abschnitt) in abschnitte.enumerated() {
                    let saetze = text.isEmpty ? [] : PlanGliederung.saetze(von: szene, abschnitt: stelle)
                    let t = TeilText(teilId: abschnitt.id, nummer: alle.count + 1, saetze: saetze)
                    alle.append((t, [kapitel.id, szene.id, abschnitt.id]))
                }
            }
        }
        guard let auswahl else { return alle.map { $0.text } }
        guard let erste = alle.firstIndex(where: { $0.knoten.contains(auswahl) }) else { return [] }
        if abHier { return alle[erste...].map { $0.text } }
        return alle.filter { $0.knoten.contains(auswahl) }.map { $0.text }
    }

    /// Die Bereiche einer Aufnahme nach ihrer Art (Konzept DA 3.7 „Ebene ohne Erkennung“, 2.4 „ungeteilte Takes“, Auftrag DA18).
    /// Ablesen mit Erkennung: die kleinsten Bereiche (wie oben). Ohne Erkennung und Frei: die Ebene der gewählten Pille.
    /// Ein Kapitel gewählt gibt einen Bereich je Kapitel (der Take daran ist ungeteilt), eine Szene einen je Szene, ein Abschnitt die
    /// kleinsten Bereiche; nichts gewählt gibt einen je Szene. `abHier`: auf dieser Ebene von dort bis zum Ende des Videos.
    /// Sätze ohne Erkennung = was dort gesprochen wird (`PlanRechnung.gesprochenImDreh`); sie sagen nur, ob der Bereich Text hat
    /// (Take an den Wörtern) oder nicht (Handlung: Take von Grenze zu Grenze). Nummer = Stelle auf dieser Ebene im ganzen Plan (ab 1).
    public static func bereiche(plan: Plan, auswahl: Kennung?, abHier: Bool, schalter: DrehTextModus?,
                                art: ErkennungsArt) -> [TeilText] {
        if art == .ablesen { return bereiche(plan: plan, auswahl: auswahl, abHier: abHier, schalter: schalter) }
        let ebene = ebeneOhneErkennung(plan: plan, auswahl: auswahl)
        var alle: [TeilText] = []
        for kapitel in plan.abschnitte {
            switch ebene {
            case .kapitel:
                let saetze = kapitel.teile.flatMap { PlanRechnung.gesprochenImDreh($0) }
                alle.append(TeilText(teilId: kapitel.id, nummer: alle.count + 1, saetze: saetze))
            case .szene:
                for szene in kapitel.teile {
                    alle.append(TeilText(teilId: szene.id, nummer: alle.count + 1, saetze: PlanRechnung.gesprochenImDreh(szene),
                                         festeDauerMs: szene.festeDauerMs))
                }
            case .kleinste:
                for szene in kapitel.teile {
                    let abschnitte = PlanGliederung.gueltigeAbschnitte(von: szene)
                    if abschnitte.isEmpty {
                        alle.append(TeilText(teilId: szene.id, nummer: alle.count + 1, saetze: PlanRechnung.gesprochenImDreh(szene),
                                             festeDauerMs: szene.festeDauerMs))
                        continue
                    }
                    for (stelle, abschnitt) in abschnitte.enumerated() {
                        alle.append(TeilText(teilId: abschnitt.id, nummer: alle.count + 1,
                                             saetze: PlanGliederung.saetze(von: szene, abschnitt: stelle)))
                    }
                }
            }
        }
        guard let auswahl else { return alle }
        guard let erste = alle.firstIndex(where: { $0.teilId == auswahl }) else { return [] }
        return abHier ? Array(alle[erste...]) : [alle[erste]]
    }

    /// Ebene der Bereiche ohne Erkennung.
    enum Ebene { case kapitel, szene, kleinste }

    /// Die Ebene der gewählten Pille: Kapitel, Szene oder Abschnitt (kleinste); nichts gewählt oder unbekannt = Szene.
    static func ebeneOhneErkennung(plan: Plan, auswahl: Kennung?) -> Ebene {
        guard let auswahl else { return .szene }
        for kapitel in plan.abschnitte {
            if kapitel.id == auswahl { return .kapitel }
            for szene in kapitel.teile {
                if szene.id == auswahl { return .szene }
                if PlanGliederung.gueltigeAbschnitte(von: szene).contains(where: { $0.id == auswahl }) { return .kleinste }
            }
        }
        return .szene
    }

    /// Wohin „Weiter“ den Zeiger schiebt (Konzept 3.7): zum nächsten Bereich der Auswahl. nil = der Zeiger stand auf dem letzten
    /// Bereich (oder auf keinem): der Knopf heißt dort „Fertig“ und macht Pause.
    public static func zielNachWeiter(bereiche: [TeilText], zeiger: Kennung?) -> Kennung? {
        guard let zeiger, let i = bereiche.firstIndex(where: { $0.teilId == zeiger }), i + 1 < bereiche.count else { return nil }
        return bereiche[i + 1].teilId
    }

    /// Der Eingang für Aufnahme `clip` (ab 1) aus den Ereignissen eines Drehs: Aufnahme-Grenzen (`TakeAbleitung`), Bereich beim
    /// Start, Erkennung an/aus (`aufnahme_start`), Ablesen/Frei (letztes `text_modus` vor dem Start, sonst `modus`) und die Tipps.
    /// Ohne Aufnahme-Ende endet die Aufnahme nach dem letzten Wort (+ `randMs`) oder am letzten Ereignis. nil, wenn es den Clip nicht gibt.
    public static func eingang(bereiche: [TeilText], woerter: [Wort], ereignisse: [Ereignis], clip: Int = 1,
                               modus: DrehTextModus = .ablesen, sprache: String = "en") -> ErkennungsEingang? {
        let gueltig = TakeAbleitung.gueltig(ereignisse)
        guard let c = TakeAbleitung.clips(gueltig).first(where: { $0.nummer == clip }) else { return nil }
        let start = startEreignis(gueltig, clip: clip)
        let mitEnde = gueltig.contains { $0.art == .aufnahmeEnde && $0.zeitMs == c.endeMs && $0.zeitMs > c.startMs }
        let imClip = woerter.filter { $0.vonMs >= c.startMs && (!mitEnde || $0.vonMs < c.endeMs) }
        var ende = c.endeMs
        if !mitEnde, let letztes = imClip.map({ $0.bisMs }).max() { ende = max(ende, letztes + randMs) }
        var art: ErkennungsArt = .ablesen
        let schalter = gueltig.last { $0.art == .textModus && $0.zeitMs <= c.startMs }?.daten[DatenSchluessel.modus]?.textWert
        let sprechArt = schalter.flatMap(DrehTextModus.init(rawValue:)) ?? modus
        if sprechArt == .frei {
            art = .frei
        } else if start?.aufnahmeErkennung == false {
            art = .ohneErkennung
        }
        let tipps: [ErkennungsTipp] = gueltig.compactMap { e in
            guard e.zeitMs > c.startMs, e.zeitMs < ende, case .grenze(let g)? = e.dynamisch else { return nil }
            return ErkennungsTipp(zeitMs: e.zeitMs, grenze: g)
        }
        return ErkennungsEingang(bereiche: bereiche, woerter: imClip,
                                 aufnahme: BelegungAufnahme(nummer: clip, startMs: c.startMs, endeMs: ende),
                                 tipps: tipps, startBereichId: start?.aufnahmeBereichId, art: art, sprache: sprache)
    }

    /// Das `aufnahme_start` der Aufnahme `clip` (ab 1) unter den gültigen Ereignissen.
    static func startEreignis(_ gueltig: [Ereignis], clip: Int) -> Ereignis? {
        let starts = gueltig.filter { $0.art == .aufnahmeStart }
        return starts.count >= clip ? starts[clip - 1] : nil
    }

    /// Wie `eingang(bereiche:…)`, die Bereiche aber aus dem Plan nach der Art der Aufnahme (Auftrag DA18): Auswahl und „Ab hier“ aus
    /// `aufnahme_start`, Ebene wie in `bereiche(plan:auswahl:abHier:schalter:art:)`. Liegt das Ziel einer Pille außerhalb der Auswahl,
    /// kommt es dazu (mit Erkennung seine kleinsten Bereiche, in Plan-Reihenfolge; ohne Erkennung der Bereich auf seiner Ebene).
    public static func eingang(plan: Plan, woerter: [Wort], ereignisse: [Ereignis], clip: Int = 1,
                               modus: DrehTextModus = .ablesen, sprache: String = "en") -> ErkennungsEingang? {
        guard var e = eingang(bereiche: [], woerter: woerter, ereignisse: ereignisse, clip: clip, modus: modus,
                              sprache: sprache) else { return nil }
        let start = startEreignis(TakeAbleitung.gueltig(ereignisse), clip: clip)
        let schalter: DrehTextModus = e.art == .frei ? .frei : .ablesen
        let liste = bereiche(plan: plan, auswahl: e.startBereichId, abHier: start?.aufnahmeAbHier ?? false,
                             schalter: schalter, art: e.art)
        e.bereiche = bereicheMitZielen(liste, tipps: e.tipps, plan: plan, schalter: schalter, art: e.art)
        return e
    }

    /// Zur Liste der Bereiche kommen die Ziele der Tipps, die außerhalb der Auswahl liegen (mit Erkennung ihre kleinsten Bereiche in
    /// Plan-Reihenfolge, ohne Erkennung der Bereich auf seiner Ebene). Auch der Steuerung des dynamischen Drehs (DA10) dient sie,
    /// wenn ein Tipp neu dazukommt oder eine Aufnahme nach einem Absturz neu aufgebaut wird: eine Regel an einer Stelle.
    public static func bereicheMitZielen(_ start: [TeilText], tipps: [ErkennungsTipp], plan: Plan, schalter: DrehTextModus,
                                         art: ErkennungsArt) -> [TeilText] {
        var liste = start
        for t in tipps {
            guard let ziel = t.grenze.zielBereichId, !liste.contains(where: { $0.teilId == ziel }) else { continue }
            let dazu = bereiche(plan: plan, auswahl: ziel, abHier: false, schalter: schalter, art: art)
            for d in dazu where !liste.contains(where: { $0.teilId == d.teilId }) { liste.append(d) }
        }
        if art == .ablesen { liste.sort { $0.nummer < $1.nummer } }
        return liste
    }

    // MARK: - Erkennen

    /// Takes und Prüf-Stücke einer Aufnahme, schon durch die `Belegung` (nichts doppelt, jede Spanne ≥ 1 s, in der Aufnahme).
    public static func erkennen(_ e: ErkennungsEingang, regeln: AbgleichRegeln = .standard) -> TakesErkannt {
        auswerten(e, regeln: regeln).ergebnis
    }

    /// Ergebnis einer Auswertung samt den Läufen (für die laufende Erkennung, Auftrag DA04).
    struct Auswertung {
        var ergebnis: TakesErkannt
        /// Die Läufe mit mindestens `neustartWoerter` Treffern (nur Ablesen mit Erkennung; ohne den Lauf `davor`).
        var laeufe: [Lauf]
    }

    /// Was vor dem Anfang der Aufnahme `e` schon fest ist (laufende Erkennung): der letzte feste Take als Stück und, wenn er aus
    /// der Stimme kam, sein Lauf. Er rechnet mit, damit Nachbar-Regeln (Reihenfolge, Mitte der Pause, Bereich ohne Text) dasselbe
    /// sehen wie die Auswertung der ganzen Aufnahme, und fällt danach wieder heraus.
    struct Davor {
        var stueck: Stueck
        var lauf: Lauf?
    }

    /// Wie `erkennen`, mit dem, was die laufende Erkennung vorgibt: `folge` (sonst neu aus den Bereichen), `weg` (sonst der Weg im
    /// Nachhinein über die Wörter von `e`) und `davor`.
    static func auswerten(_ e: ErkennungsEingang, regeln: AbgleichRegeln, folge vorgegeben: TextFolge? = nil,
                          weg: [WegSchritt]? = nil, davor: Davor? = nil) -> Auswertung {
        let woerter = e.woerter
            .filter { $0.vonMs >= e.aufnahme.startMs && $0.vonMs < e.aufnahme.endeMs }
            .sorted { $0.vonMs < $1.vonMs }
        var stuecke: [Stueck]
        var laeufe: [Lauf] = []
        let folge = vorgegeben ?? TextFolge(teile: e.bereiche, sprache: e.sprache)
        switch e.art {
        case .ablesen where folge.anzahl > 0:
            (stuecke, laeufe) = ablesen(e, folge: folge, woerter: woerter, regeln: regeln, weg: weg, davor: davor)
        case .ohneErkennung:
            stuecke = ausTipps(e, woerter: woerter, nochmalSchneidet: true)
        default:
            stuecke = ausTipps(e, woerter: woerter, nochmalSchneidet: false)
        }
        stuecke.sort { $0.vonMs < $1.vonMs }
        kurzeStrecken(&stuecke, aufnahme: e.aufnahme)
        stuecke.removeAll { $0.kontext }

        var takes: [ErkannterTake] = []
        var pruefen: [PruefStueck] = []
        for s in stuecke {
            switch s.inhalt {
            case .take(let t):
                var take = t
                take.vonMs = s.vonMs
                take.bisMs = s.bisMs
                takes.append(take)
            case .pruef(let grund, let vorschlag):
                pruefen.append(PruefStueck(vonMs: s.vonMs, bisMs: s.bisMs, grund: grund, vorschlag: vorschlag))
            }
        }
        var belegung = Belegung(aufnahmen: [e.aufnahme])
        belegung.anwenden(.einfuegen(TakesErkannt(clip: e.aufnahme.nummer, takes: takes, pruefen: pruefen)))
        let ergebnis = TakesErkannt(clip: e.aufnahme.nummer,
                                    takes: belegung.takes.compactMap { $0.take },
                                    pruefen: belegung.pruefStuecke.compactMap { $0.pruefStueck })
        return Auswertung(ergebnis: ergebnis, laeufe: laeufe)
    }

    /// Wie `eingang` und `erkennen` hintereinander.
    public static func erkennen(bereiche: [TeilText], woerter: [Wort], ereignisse: [Ereignis], clip: Int = 1,
                                modus: DrehTextModus = .ablesen, sprache: String = "en",
                                regeln: AbgleichRegeln = .standard) -> TakesErkannt? {
        eingang(bereiche: bereiche, woerter: woerter, ereignisse: ereignisse, clip: clip, modus: modus, sprache: sprache)
            .map { erkennen($0, regeln: regeln) }
    }

    // MARK: - intern: Stücke

    /// Eine Spanne, bevor sie in die Belegung geht. `ersteMs`/`letzteMs`: erstes und letztes Wort (fest bei Knopf-Takes).
    struct Stueck {
        enum Inhalt {
            case take(ErkannterTake)
            case pruef(PruefGrund, [Kennung])
        }

        var inhalt: Inhalt
        var ersteMs: Int
        var letzteMs: Int
        var vonMs: Int
        var bisMs: Int
        /// Grenzen kommen von Tipps (nicht von Wörtern) und bleiben.
        var fest = false
        /// Nur Umfeld (`Davor`): rechnet mit, kommt nicht ins Ergebnis.
        var kontext = false

        var istTake: Bool {
            if case .take = inhalt { return true }
            return false
        }
    }

    /// Ein Lauf vorwärts durch einen Bereich: die passenden Schritte (Treffer und Sprünge).
    struct Lauf {
        var bereich: Int
        var treffer: [WegSchritt] = []
        var ersteMs: Int { treffer.first?.gehoert.vonMs ?? 0 }
        var letzteMs: Int { treffer.last?.gehoert.bisMs ?? 0 }
        var marken: Set<Int> { Set(treffer.compactMap { $0.marke }) }
    }

    // MARK: - Ablesen mit Erkennung

    /// `weg`: vorgegeben von der laufenden Erkennung, sonst der Weg im Nachhinein. `davor`: siehe `Davor`.
    static func ablesen(_ e: ErkennungsEingang, folge: TextFolge, woerter: [Wort], regeln: AbgleichRegeln,
                        weg vorgegeben: [WegSchritt]? = nil, davor: Davor? = nil) -> (stuecke: [Stueck], laeufe: [Lauf]) {
        let weg = vorgegeben ?? Nachhinein.weg(folge: folge, woerter: woerter, regeln: regeln)
        let alleLaeufe = laeufe(weg: weg, folge: folge, tippZeiten: e.tipps.map { $0.zeitMs }.sorted(), regeln: regeln)
        let eigene = alleLaeufe.filter { $0.treffer.count >= regeln.neustartWoerter }
        let vorne = davor?.lauf.map { [$0] } ?? []
        let laeufe = vorne + eigene

        // D · sicher oder prüfen
        var stuecke: [Stueck] = []
        var anker: [Int] = []
        var unsicher: [Int: Int] = [:]
        for (k, lauf) in laeufe.enumerated() {
            if k < vorne.count {
                // der feste Take davor: ein Anker, sein Stück kommt unten dazu
                anker.append(k)
                continue
            }
            let id = e.bereiche[lauf.bereich].teilId
            let lang = lauf.letzteMs - lauf.ersteMs + 2 * randMs >= kuerzesterMs
            if erkanntProzent(lauf, folge: folge) < sicherAb || !lang {
                stuecke.append(Stueck(inhalt: .pruef(.zuWenigErkannt, [id]), ersteMs: lauf.ersteMs, letzteMs: lauf.letzteMs,
                                      vonMs: lauf.ersteMs, bisMs: lauf.letzteMs))
                anker.append(k)
                unsicher[k] = stuecke.count - 1
                continue
            }
            if let zwilling = zwilling(lauf, folge: folge), !gestuetzt(k, laeufe: laeufe, regeln: regeln) {
                let vorschlag = [lauf.bereich, zwilling].sorted().map { e.bereiche[$0].teilId }
                stuecke.append(Stueck(inhalt: .pruef(.zweiStellen, vorschlag), ersteMs: lauf.ersteMs, letzteMs: lauf.letzteMs,
                                      vonMs: lauf.ersteMs, bisMs: lauf.letzteMs))
                continue
            }
            stuecke.append(Stueck(inhalt: .take(take(lauf, folge: folge, id: id)), ersteMs: lauf.ersteMs,
                                  letzteMs: lauf.letzteMs, vonMs: lauf.ersteMs, bisMs: lauf.letzteMs))
            anker.append(k)
        }

        // E · Rest: Wörter außerhalb aller Läufe
        restStuecke(&stuecke, woerter: woerter, laeufe: laeufe, anker: anker, unsicher: unsicher, weg: weg, e: e, regeln: regeln)
        if let d = davor { stuecke.append(d.stueck) }

        // C · Grenzen
        stuecke.sort { $0.ersteMs < $1.ersteMs }
        grenzenSetzen(&stuecke, aufnahme: e.aufnahme, stille: e.stille)

        // Bereiche ohne Text: aus Tipps (von Tipp zu Tipp) oder aus der Lücke zwischen zwei Takes.
        ohneText(&stuecke, e: e)
        return (stuecke, eigene)
    }

    /// B · Läufe schneiden.
    static func laeufe(weg: [WegSchritt], folge: TextFolge, tippZeiten: [Int], regeln: AbgleichRegeln) -> [Lauf] {
        var ergebnis: [Lauf] = []
        var aktuell: Lauf?
        var fremd = 0
        var tipp = 0
        func schliessen() {
            if let a = aktuell, !a.treffer.isEmpty { ergebnis.append(a) }
            aktuell = nil
            fremd = 0
        }
        for w in weg {
            // 5 · ein Tipp zwischen dem vorigen und diesem Wort
            while tipp < tippZeiten.count && tippZeiten[tipp] <= w.gehoert.vonMs {
                tipp += 1
                schliessen()
            }
            guard w.trifft, let i = w.marke else {
                // 3 · fremde Wörter am Stück (falsch verstandene an der erwarteten Stelle zählen nicht)
                if w.art == .zusatz, aktuell != nil {
                    fremd += 1
                    if fremd > fremdeWoerter { schliessen() }
                }
                continue
            }
            let m = folge.marken[i]
            // 2 · neu angesetzt: Sprung zurück an einen Satzanfang (oder sein zweites Wort)
            let neuAnsatz = w.art == .sprung && w.von >= i + 2 && i <= m.satzAnfang + 1
            // 3 · Stelle verloren: zu lange kein passendes Wort
            let verloren = aktuell.map { w.gehoert.vonMs - $0.letzteMs > regeln.verlorenMs } ?? false
            // 1 · nächster Bereich
            if aktuell == nil || aktuell!.bereich != m.teil || neuAnsatz || verloren {
                schliessen()
                aktuell = Lauf(bereich: m.teil)
            }
            aktuell!.treffer.append(w)
            fremd = 0
        }
        schliessen()
        return ergebnis
    }

    /// Wie viel Prozent der gesprochenen Stelle erkannt ist: getroffene Marken je Satz, den der Lauf berührt; der letzte berührte Satz
    /// zählt nur bis zur letzten getroffenen Marke (ein Abbruch ist kein schlechtes Erkennen), ganz fehlende Sätze zählen nicht mit
    /// (ein ausgelassener Satz macht den Take nur unvollständig).
    static func erkanntProzent(_ lauf: Lauf, folge: TextFolge) -> Int {
        let getroffen = lauf.marken
        let saetze = Set(getroffen.map { folge.marken[$0].satz }).sorted()
        let bereich = folge.teilBereiche[lauf.bereich]
        var gespannt = 0
        var treffer = 0
        for (k, satz) in saetze.enumerated() {
            let imSatz = bereich.filter { folge.marken[$0].satz == satz }
            guard let erste = imSatz.first, let letzte = imSatz.last else { continue }
            let bis = k == saetze.count - 1 ? (getroffen.filter { imSatz.contains($0) }.max() ?? letzte) : letzte
            gespannt += bis - erste + 1
            treffer += getroffen.filter { $0 >= erste && $0 <= bis }.count
        }
        return gespannt == 0 ? 0 : treffer * 100 / gespannt
    }

    /// Ein zweiter Bereich der Auswahl, in dem jeder Satz, den der Lauf berührt, genauso steht; nil, wenn es keinen gibt.
    static func zwilling(_ lauf: Lauf, folge: TextFolge) -> Int? {
        func satzText(_ teil: Int, _ satz: Int) -> String {
            folge.teilBereiche[teil].filter { folge.marken[$0].satz == satz }.map { folge.marken[$0].marke.wort }
                .joined(separator: " ")
        }
        let saetze = Set(lauf.marken.map { folge.marken[$0].satz })
        let gesagt = saetze.map { satzText(lauf.bereich, $0) }
        for y in folge.teile.indices where y != lauf.bereich {
            let dort = Set((0..<folge.teile[y].saetze.count).map { satzText(y, $0) })
            if gesagt.allSatisfy({ !$0.isEmpty && dort.contains($0) }) { return y }
        }
        return nil
    }

    /// Ein Nachbar-Lauf (ohne verlorene Stelle dazwischen) liegt in der Reihenfolge des Plans direkt davor oder danach:
    /// „in der Reihenfolge gesprochen“, dann ist der Bereich klar (Konzept 3.4).
    static func gestuetzt(_ k: Int, laeufe: [Lauf], regeln: AbgleichRegeln) -> Bool {
        let x = laeufe[k].bereich
        if k > 0 {
            let p = laeufe[k - 1]
            if laeufe[k].ersteMs - p.letzteMs <= regeln.verlorenMs && (p.bereich == x || p.bereich == x - 1) { return true }
        }
        if k + 1 < laeufe.count {
            let n = laeufe[k + 1]
            if n.ersteMs - laeufe[k].letzteMs <= regeln.verlorenMs && (n.bereich == x || n.bereich == x + 1) { return true }
        }
        return false
    }

    /// Der Take eines sicheren Laufs: Sätze mit Zeiten und Abdeckung, Abdeckung des Bereichs, „ganz“.
    static func take(_ lauf: Lauf, folge: TextFolge, id: Kennung) -> ErkannterTake {
        let getroffen = lauf.marken
        var saetze: [TakeSatz] = []
        for w in lauf.treffer {
            guard let i = w.marke else { continue }
            let satz = folge.marken[i].satz
            if let k = saetze.firstIndex(where: { $0.satz == satz }) {
                saetze[k].vonMs = min(saetze[k].vonMs, w.gehoert.vonMs)
                saetze[k].bisMs = max(saetze[k].bisMs, w.gehoert.bisMs)
            } else {
                let prozent = Abdeckung.prozent(folge: folge, teil: lauf.bereich, satz: satz, getroffen: getroffen) ?? 0
                saetze.append(TakeSatz(satz: satz, vonMs: w.gehoert.vonMs, bisMs: w.gehoert.bisMs, abdeckung: prozent))
            }
        }
        saetze.sort { $0.satz < $1.satz }
        let alleSaetze = folge.teile[lauf.bereich].saetze.indices.compactMap {
            Abdeckung.prozent(folge: folge, teil: lauf.bereich, satz: $0, getroffen: getroffen)
        }
        let ganz = alleSaetze.allSatisfy { $0 >= sicherAb }
        let abdeckung = Abdeckung.prozent(folge: folge, teil: lauf.bereich, getroffen: getroffen) ?? 0
        return ErkannterTake(bereichId: folge.teile[lauf.bereich].teilId, vonMs: lauf.ersteMs, bisMs: lauf.letzteMs,
                             saetze: saetze, abdeckung: abdeckung, ganz: ganz, herkunft: .stimme)
    }

    /// E · Wörter, die in keinem Lauf liegen, als Stücke „Sonst gesagt“: getrennt an Läufen und an Stille über `verlorenMs`.
    /// Liegt ein solches Stück ohne lange Stille direkt an einem Lauf, der zu wenig erkannt ist, gehört es zu dessen Prüf-Stück
    /// (derselbe Anlauf, nur unsicher). Sonst: unter `sehrKurzUnter` Wörtern sehr kurz; „zu wenig erkannt“, wenn das Stück passende
    /// Wörter hat und zwischen den Nachbarn (Takes und unsichere Läufe) Bereiche mit Text ohne solchen Nachbarn liegen (Vorschlag nach
    /// der Reihenfolge: das k-te Stück dort bekommt den k-ten Bereich, Konzept 3.4 „Frei nach Stichworten“); sonst „nicht im Text“.
    /// `anker`: Lauf-Stellen mit sicherem Take oder „zu wenig erkannt“; `unsicher`: Lauf → Stelle seines Prüf-Stücks in `stuecke`.
    static func restStuecke(_ stuecke: inout [Stueck], woerter: [Wort], laeufe: [Lauf], anker: [Int], unsicher: [Int: Int],
                            weg: [WegSchritt], e: ErkennungsEingang, regeln: AbgleichRegeln) {
        func inLauf(_ w: Wort) -> Bool { laeufe.contains { w.vonMs >= $0.ersteMs && w.bisMs <= $0.letzteMs } }
        let trefferZeiten = Set(weg.filter { $0.trifft }.map { $0.gehoert.vonMs })
        var gruppen: [[Wort]] = []
        var letzteZeit: Int?
        for w in woerter {
            if inLauf(w) {
                letzteZeit = nil
                continue
            }
            let lueckeZuLauf = laeufe.contains { l in letzteZeit.map { $0 <= l.ersteMs && l.letzteMs <= w.vonMs } ?? false }
            if let l = letzteZeit, w.vonMs - l <= regeln.verlorenMs, !lueckeZuLauf {
                gruppen[gruppen.count - 1].append(w)
            } else {
                gruppen.append([w])
            }
            letzteZeit = w.bisMs
        }
        let besetzt = Set(anker.map { laeufe[$0].bereich })
        var zaehler: [String: Int] = [:]
        for g in gruppen {
            let erste = g[0].vonMs
            let letzte = g.map { $0.bisMs }.max() ?? erste
            // direkt an einem unsicheren Lauf?
            let davor = laeufe.lastIndex { $0.letzteMs <= erste }
            let danach = laeufe.firstIndex { $0.ersteMs >= letzte }
            let abstandDavor = davor.map { erste - laeufe[$0].letzteMs } ?? Int.max
            let abstandDanach = danach.map { laeufe[$0].ersteMs - letzte } ?? Int.max
            var nachbarn: [(Int, Int)] = []
            if let d = davor, let s = unsicher[d], abstandDavor <= regeln.verlorenMs { nachbarn.append((abstandDavor, s)) }
            if let d = danach, let s = unsicher[d], abstandDanach <= regeln.verlorenMs { nachbarn.append((abstandDanach, s)) }
            if let (_, s) = nachbarn.min(by: { $0.0 < $1.0 }) {
                stuecke[s].ersteMs = min(stuecke[s].ersteMs, erste)
                stuecke[s].letzteMs = max(stuecke[s].letzteMs, letzte)
                continue
            }
            var grund = PruefGrund.nichtImText
            var vorschlag: [Kennung] = []
            if g.count < sehrKurzUnter {
                grund = .sehrKurz
            } else if g.contains(where: { trefferZeiten.contains($0.vonMs) }) {
                let vorher = anker.last { laeufe[$0].letzteMs <= erste }.map { laeufe[$0].bereich } ?? -1
                let nachher = anker.first { laeufe[$0].ersteMs >= letzte }.map { laeufe[$0].bereich } ?? e.bereiche.count
                let kandidaten = (0..<e.bereiche.count).filter {
                    $0 > vorher && $0 < nachher && e.bereiche[$0].hatText && !besetzt.contains($0)
                }
                if !kandidaten.isEmpty {
                    let schluessel = "\(vorher)-\(nachher)"
                    let k = min(zaehler[schluessel, default: 0], kandidaten.count - 1)
                    zaehler[schluessel] = k + 1
                    grund = .zuWenigErkannt
                    vorschlag = [e.bereiche[kandidaten[k]].teilId]
                }
            }
            stuecke.append(Stueck(inhalt: .pruef(grund, vorschlag), ersteMs: erste, letzteMs: letzte, vonMs: erste, bisMs: letzte))
        }
    }

    /// C · Grenzen: erstes Wort − Rand, letztes Wort + Rand, in der Aufnahme; zu dicht: Mitte der Pause. `stuecke` nach Beginn sortiert.
    /// Mit gemessener Stille (`stille`, DA16) zählen Rand und Mitte ab dem eingerasteten Beginn und Ende des Sprechens
    /// (`Einrasten`, nie über das Wort des Nachbarn hinweg); feste Grenzen (von Tipps) bleiben.
    static func grenzenSetzen(_ stuecke: inout [Stueck], aufnahme: BelegungAufnahme, stille: [DrehSpanne] = []) {
        // Beginn und Ende des Sprechens je Stück.
        var anfang = stuecke.map { $0.ersteMs }
        var ende = stuecke.map { $0.letzteMs }
        if !stille.isEmpty {
            for i in stuecke.indices where !stuecke[i].fest {
                let davor = i > 0 ? stuecke[i - 1].letzteMs : nil
                let danach = i + 1 < stuecke.count ? stuecke[i + 1].ersteMs : nil
                anfang[i] = Einrasten.sprechAnfang(vorWort: stuecke[i].ersteMs, stille: stille, fruehestens: davor)
                ende[i] = Einrasten.sprechEnde(nachWort: stuecke[i].letzteMs, stille: stille, spaetestens: danach)
            }
        }
        for i in stuecke.indices where !stuecke[i].fest {
            stuecke[i].vonMs = max(aufnahme.startMs, anfang[i] - randMs)
            stuecke[i].bisMs = min(aufnahme.endeMs, ende[i] + randMs)
        }
        guard stuecke.count > 1 else { return }
        for i in 0..<(stuecke.count - 1) {
            let a = stuecke[i]
            let b = stuecke[i + 1]
            guard a.bisMs > b.vonMs else { continue }
            let mitte = (ende[i] + anfang[i + 1]) / 2
            stuecke[i].bisMs = max(min(a.bisMs, mitte), ende[i])
            stuecke[i + 1].vonMs = min(max(b.vonMs, mitte), anfang[i + 1])
        }
    }

    /// Bereiche ohne Text bei Ablesen: Liegt der Zeiger zwischen zwei Tipps auf einem Bereich ohne Text, ist das freie Stück dort
    /// ein Take (Herkunft Knopf, Konzept 3.7). Sonst wird die Lücke zwischen zwei Takes, zwischen denen im Plan nur Bereiche ohne Text
    /// liegen, ein Prüf-Stück „Bereich ohne Text“ (Konzept 3.4); „Sonst gesagt“ in dieser Lücke geht darin auf.
    static func ohneText(_ stuecke: inout [Stueck], e: ErkennungsEingang) {
        let index = Dictionary(e.bereiche.enumerated().map { ($1.teilId, $0) }, uniquingKeysWith: { a, _ in a })
        var vergeben = Set<Int>()
        for z in zeigerStuecke(e, nochmalSchneidet: true) {
            guard let id = z.bereichId, let k = index[id], !e.bereiche[k].hatText else { continue }
            let belegt = stuecke.filter { s in s.istTake || s.vonMs < z.vonMs || s.bisMs > z.bisMs }.map { ($0.vonMs, $0.bisMs) }
            guard let frei = Zuordnen.groesstesFreies(von: z.vonMs, bis: z.bisMs, belegt: belegt),
                  frei.bis - frei.von >= kuerzesterMs else { continue }
            stuecke.removeAll { s in !s.istTake && s.vonMs >= z.vonMs && s.bisMs <= z.bisMs }
            let take = ErkannterTake(bereichId: id, vonMs: frei.von, bisMs: frei.bis, saetze: [], herkunft: .knopf)
            stuecke.append(Stueck(inhalt: .take(take), ersteMs: frei.von, letzteMs: frei.bis, vonMs: frei.von, bisMs: frei.bis,
                                  fest: true))
            vergeben.insert(k)
        }
        stuecke.sort { $0.vonMs < $1.vonMs }

        let takes: [(stelle: Int, bereich: Int)] = stuecke.enumerated().compactMap { i, s in
            guard case .take(let t) = s.inhalt, let k = index[t.bereichId] else { return nil }
            return (i, k)
        }
        guard takes.count > 1 else { return }
        var neu: [Stueck] = []
        for j in 0..<(takes.count - 1) {
            let p = takes[j]
            let n = takes[j + 1]
            guard n.bereich > p.bereich + 1 else { continue }
            let zwischen = Array((p.bereich + 1)..<n.bereich)
            guard zwischen.allSatisfy({ !e.bereiche[$0].hatText && !vergeben.contains($0) }) else { continue }
            let von = stuecke[p.stelle].bisMs
            let bis = stuecke[n.stelle].vonMs
            guard bis - von >= kuerzesterMs else { continue }
            let vorschlag = zwischen.prefix(hoechstensVorschlaege).map { e.bereiche[$0].teilId }
            neu.append(Stueck(inhalt: .pruef(.bereichOhneText, vorschlag), ersteMs: von, letzteMs: bis, vonMs: von, bisMs: bis,
                              fest: true))
        }
        for s in neu {
            stuecke.removeAll { !$0.istTake && $0.vonMs >= s.vonMs && $0.bisMs <= s.bisMs }
        }
        stuecke += neu
        stuecke.sort { $0.vonMs < $1.vonMs }
    }

    // MARK: - Ohne Erkennung und Frei

    /// Die Stücke zwischen den Tipps mit dem Bereich unter dem Zeiger (Konzept 3.7): am Start der Bereich aus `aufnahme_start`
    /// (sonst der erste); nach „Nochmal“ derselbe, nach „Weiter“ und einer Pille das Ziel (ohne Ziel: „Fertig“, kein Bereich mehr).
    static func zeigerStuecke(_ e: ErkennungsEingang, nochmalSchneidet: Bool) -> [(vonMs: Int, bisMs: Int, bereichId: Kennung?)] {
        var ergebnis: [(vonMs: Int, bisMs: Int, bereichId: Kennung?)] = []
        var zeiger = e.startBereichId ?? e.bereiche.first?.teilId
        var von = e.aufnahme.startMs
        for t in e.tipps.sorted(by: { $0.zeitMs < $1.zeitMs })
        where t.zeitMs > e.aufnahme.startMs && t.zeitMs < e.aufnahme.endeMs {
            if t.grenze.tipp == .nochmal && !nochmalSchneidet { continue }
            let hier = t.grenze.bereichId ?? zeiger
            ergebnis.append((von, t.zeitMs, hier))
            von = t.zeitMs
            zeiger = t.grenze.tipp == .nochmal ? hier : t.grenze.zielBereichId
        }
        ergebnis.append((von, e.aufnahme.endeMs, zeiger))
        return ergebnis
    }

    /// Takes nur aus den Tipps: je Stück zwischen zwei Grenzen ein Take am Bereich unter dem Zeiger. Geschnitten wird wie bei der
    /// Erkennung (Konzept 3.7 „Wo genau geschnitten wird“, Auftrag DA18): am ersten Wort − Rand und letzten Wort + Rand, nicht am Tipp;
    /// liegen die Wörter zweier Takes zu dicht, in der Mitte der Pause (`grenzenSetzen`). Ohne Wort kein Take, außer bei einem Bereich
    /// ohne Text: dann von Grenze zu Grenze; daran endet auch der Nachbar-Take.
    static func ausTipps(_ e: ErkennungsEingang, woerter: [Wort], nochmalSchneidet: Bool) -> [Stueck] {
        let ohneText = Set(e.bereiche.filter { !$0.hatText }.map { $0.teilId })
        let alleOhneText = e.bereiche.allSatisfy { !$0.hatText }
        var anWoertern: [Stueck] = []
        var vonGrenzeZuGrenze: [Stueck] = []
        for z in zeigerStuecke(e, nochmalSchneidet: nochmalSchneidet) {
            guard let id = z.bereichId else { continue }
            let darin = woerter.filter { $0.vonMs >= z.vonMs && $0.vonMs < z.bisMs }
            let take = ErkannterTake(bereichId: id, vonMs: z.vonMs, bisMs: z.bisMs, saetze: [], herkunft: .knopf)
            if ohneText.contains(id) || (alleOhneText && e.art == .ablesen) {
                guard z.bisMs > z.vonMs else { continue }
                vonGrenzeZuGrenze.append(Stueck(inhalt: .take(take), ersteMs: z.vonMs, letzteMs: z.bisMs, vonMs: z.vonMs,
                                                bisMs: z.bisMs, fest: true))
            } else if let erste = darin.first, let letzte = darin.map({ $0.bisMs }).max() {
                anWoertern.append(Stueck(inhalt: .take(take), ersteMs: erste.vonMs, letzteMs: letzte, vonMs: erste.vonMs,
                                         bisMs: letzte))
            }
        }
        anWoertern.sort { $0.ersteMs < $1.ersteMs }
        grenzenSetzen(&anWoertern, aufnahme: e.aufnahme, stille: e.stille)
        for i in anWoertern.indices {
            for f in vonGrenzeZuGrenze {
                if f.bisMs <= anWoertern[i].ersteMs { anWoertern[i].vonMs = max(anWoertern[i].vonMs, f.bisMs) }
                if f.vonMs >= anWoertern[i].letzteMs { anWoertern[i].bisMs = min(anWoertern[i].bisMs, f.vonMs) }
            }
        }
        return (anWoertern + vonGrenzeZuGrenze).filter { $0.bisMs > $0.vonMs }
    }

    // MARK: - Frei: „Nochmal“ lässt das letzte Stück aus

    /// Frei (Konzept 3.7, 2.11, Auftrag DA18): Je „Nochmal“ fällt das letzte Stück davor aus dem Rohschnitt, der Take läuft weiter.
    /// Das Stück reicht vom letzten Wort vor dem Tipp zurück bis zur letzten Sprechpause (Lücke ab `Sprechauswertung.schwelleFreiMs`,
    /// dieselbe Schwelle, ab der Stille beim freien Sprechen herausfällt), höchstens bis zur Grenze davor (einem früheren Tipp).
    /// Spanne: letztes Wort davor + Rand (sonst Anfang des Takes) bis erstes Wort nach dem Tipp − Rand (auch über ein weiteres
    /// „Nochmal“ hinweg, bis zum nächsten „Weiter“ oder zur Pille; sonst Ende des Takes), im Take.
    /// Ohne Wort seit der Grenze davor nichts. Gerechnet, nicht gespeichert; der Rohschnitt wendet sie an (DA20). Nur bei Frei.
    public static func nochmalAuslassungen(_ e: ErkennungsEingang, takes: [ErkannterTake]) -> [GerechneteAuslassung] {
        guard e.art == .frei else { return [] }
        let woerter = e.woerter
            .filter { $0.vonMs >= e.aufnahme.startMs && $0.vonMs < e.aufnahme.endeMs }
            .sorted { $0.vonMs < $1.vonMs }
        let imClip = e.tipps.filter { $0.zeitMs > e.aufnahme.startMs && $0.zeitMs < e.aufnahme.endeMs }
        let tipps = imClip.map { $0.zeitMs }.sorted()
        // Nach vorn zählt nur ein Tipp, der den Bereich wechselt: nach „Nochmal, Nochmal“ beginnt der neue Anlauf am ersten Wort danach.
        let wechsel = imClip.filter { $0.grenze.tipp != .nochmal }.map { $0.zeitMs }.sorted()
        var ergebnis: [GerechneteAuslassung] = []
        for t in e.tipps where t.grenze.tipp == .nochmal {
            let grenzeDavor = tipps.last { $0 < t.zeitMs } ?? e.aufnahme.startMs
            let grenzeDanach = wechsel.first { $0 > t.zeitMs } ?? e.aufnahme.endeMs
            let davor = woerter.filter { $0.vonMs >= grenzeDavor && $0.vonMs < t.zeitMs }
            guard var erste = davor.indices.last else { continue }
            while erste > 0 && davor[erste].vonMs - davor[erste - 1].bisMs < Sprechauswertung.schwelleFreiMs { erste -= 1 }
            guard let take = takes.first(where: { $0.vonMs <= davor[erste].vonMs && davor[erste].vonMs < $0.bisMs }) else { continue }
            let nach = woerter.first { $0.vonMs >= t.zeitMs && $0.vonMs < grenzeDanach }
            var von = erste > 0 ? davor[erste - 1].bisMs + randMs : take.vonMs
            var bis = nach.map { $0.vonMs - randMs } ?? take.bisMs
            von = max(von, take.vonMs)
            bis = min(bis, take.bisMs)
            guard bis > von else { continue }
            ergebnis.append(GerechneteAuslassung(clip: e.aufnahme.nummer, vonMs: von, bisMs: bis, takeId: take.takeId))
        }
        return ergebnis
    }

    // MARK: - Kurze Stücke

    /// Stücke unter 1 s werden in den freien Platz daneben gestreckt (gleich viel nach beiden Seiten, was fehlt, auf der anderen).
    /// Reicht der Platz nicht, geht ein Prüf-Stück im Nachbarn auf (der Nachbar wird so weit verlängert); ein zu kurzer Take bleibt
    /// so und wird von der Belegung abgewiesen. `stuecke` nach Beginn sortiert, ohne Überschneidung.
    static func kurzeStrecken(_ stuecke: inout [Stueck], aufnahme: BelegungAufnahme) {
        var i = 0
        while i < stuecke.count {
            let s = stuecke[i]
            let fehlt = kuerzesterMs - (s.bisMs - s.vonMs)
            guard fehlt > 0 else {
                i += 1
                continue
            }
            let links = s.vonMs - (i > 0 ? stuecke[i - 1].bisMs : aufnahme.startMs)
            let rechts = (i + 1 < stuecke.count ? stuecke[i + 1].vonMs : aufnahme.endeMs) - s.bisMs
            if links + rechts >= fehlt {
                var nachLinks = min(links, fehlt / 2)
                let nachRechts = min(rechts, fehlt - nachLinks)
                nachLinks = fehlt - nachRechts
                stuecke[i].vonMs -= nachLinks
                stuecke[i].bisMs += nachRechts
                i += 1
            } else if !s.istTake && i > 0 {
                stuecke[i - 1].bisMs = s.bisMs
                stuecke.remove(at: i)
            } else if !s.istTake && i + 1 < stuecke.count {
                stuecke[i + 1].vonMs = s.vonMs
                stuecke.remove(at: i)
            } else {
                i += 1
            }
        }
    }
}
