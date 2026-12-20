import Foundation

// Auftrag DA19: Bewertung der Takes (Konzept DA 4.11, Wirkung 2.5). Eine Stelle für die Regel der App und den Vorrang.
// - Die Regel (`TakeBewertungsRegel.empfehlung`) rechnet aus wenigen Merkmalen eines Takes eine Empfehlung mit Grund und einem Satz.
//   Sie wird nie gespeichert (ohne Netz, sofort). Merkmale: der Tipp danach (`grenze`), „ganz“ und Abdeckung (`takes_erkannt`),
//   wahlweise Versprecher aus den Wörtern.
// - Gespeichert wird nur `take_bewertet`: die Bewertung des Nutzers (◆) und die Empfehlung einer KI (◇, Quelle `ki`, VS12).
// - Vorrang je Take (`TakeBewertungen.lagen`): deine Bewertung > Empfehlung einer KI > Regel der App. Eine spätere Empfehlung
//   überschreibt deine Bewertung nie.
// - Wirkung auf „welcher Take gilt“ (2.5 Punkt 2): Ein Take mit „schlecht“ (deine Bewertung, sonst die Empfehlung) wird nie von selbst
//   gewählt. Ausnahme: Die Regel sagt „schlecht“ nur wegen des Abbruchs. Dann dienen seine ganzen Sätze weiter dem Zusammensetzen
//   (2.5 Punkt 4, Beispiel „Take 1: Satz 1 ✓, Satz 2 bricht ab“); als Ganzes gewählt wird er ohnehin nicht (nicht „ganz“).

/// Warum die Regel der App so empfiehlt (Konzept DA 4.11, Startwerte).
public enum EmpfehlungGrund: String, Hashable, Sendable, CaseIterable {
    /// gut: Du hast danach „Weiter“ getippt.
    case weiter
    /// gut: ganz, mindestens `TakeBewertungsRegel.gutAb` % erkannt, ohne Versprecher.
    case sauber
    /// teils gut: ganz, aber nur zu 70–90 % erkannt.
    case wenigErkannt = "wenig_erkannt"
    /// teils gut: ganz, aber ein Wort doppelt oder neu angesetzt.
    case doppelt
    /// teils gut: ganz, aber fremde Wörter mittendrin.
    case fremdeWoerter = "fremde_woerter"
    /// schlecht: Du hast danach „Nochmal“ getippt.
    case nochmal
    /// schlecht: bricht ab (nicht jeder Satz ist da).
    case abgebrochen
}

/// Die Empfehlung der Regel für einen Take: Wert, Grund, ein kurzer Satz.
public struct RegelEmpfehlung: Hashable, Sendable {
    public var wert: AufnahmeBewertung
    public var grund: EmpfehlungGrund
    /// Ein kurzer Satz für die Anzeige, z. B. „Du hast danach „Nochmal“ getippt.“
    public var satz: String

    /// Sperrt die Empfehlung den Take für die Wahl von selbst (2.5 Punkt 2)? Nur „schlecht“, und nicht beim Abbruch (siehe oben).
    public var sperrt: Bool { wert == .schlecht && grund != .abgebrochen }
}

/// Versprecher in einem Take, aus den Wörtern gegen den Text des Bereichs gezählt (nur zwischen dem ersten und letzten passenden Wort).
public struct TakeVersprecher: Hashable, Sendable {
    /// Wörter, die doppelt gesagt wurden, und Sprünge zurück mitten im Satz.
    public var doppelt: Int
    /// Wörter, die nicht im Text stehen (Zögerlaute zählen nicht; falsch verstandene an der erwarteten Stelle auch nicht).
    public var fremd: Int

    public init(doppelt: Int = 0, fremd: Int = 0) {
        self.doppelt = doppelt
        self.fremd = fremd
    }

    public static let keine = TakeVersprecher()
}

/// Was die Regel über einen Take weiß.
public struct TakeMerkmale: Hashable, Sendable {
    /// Der Tipp direkt nach dem Take (Weiter, Nochmal, Pille); nil = keiner (Pause, Ende).
    public var tipp: GrenzeTipp?
    /// Jeder Satz zu mindestens 70 % (`ErkannterTake.ganz`); nil = ohne Erkennung, freies Sprechen, Bereich ohne Text.
    public var ganz: Bool?
    /// Abdeckung des Bereichs in Prozent (`ErkannterTake.abdeckung`).
    public var abdeckung: Int?
    /// nil = die Wörter sind nicht bekannt (dann zählt nur die Abdeckung).
    public var versprecher: TakeVersprecher?

    public init(tipp: GrenzeTipp? = nil, ganz: Bool? = nil, abdeckung: Int? = nil, versprecher: TakeVersprecher? = nil) {
        self.tipp = tipp
        self.ganz = ganz
        self.abdeckung = abdeckung
        self.versprecher = versprecher
    }
}

/// Die Regel der App (Konzept DA 4.11). Startwerte an einer Stelle.
///
/// | Wert | Wann |
/// |---|---|
/// | gut | „Weiter“ danach. Oder: ganz, mindestens `gutAb` % erkannt, keine Versprecher. |
/// | teils gut | ganz, aber mit Versprecher (doppeltes Wort, fremde Wörter) oder nur zu `Zuordnen.sicherAb`–`gutAb` % erkannt |
/// | schlecht | „Nochmal“ danach. Oder: bricht ab (nicht ganz). |
/// | keine | ohne Erkennung oder frei, ohne Tipp: nur eine KI oder du bewertest. |
///
/// Der Tipp geht vor der Abdeckung. Was ein Tipp bedeutet, steht einmal in `AufnahmeBewertung.vorschlag(urteil:)`.
public enum TakeBewertungsRegel {
    /// Ab so viel Prozent erkannt ist ein ganzer Take „gut“ (darunter „teils gut“).
    public static let gutAb = 90
    /// Ab so vielen fremden Wörtern mittendrin ist ein ganzer Take nur „teils gut“.
    public static let fremdeAb = 1
    /// Ab so vielen doppelten Wörtern ist ein ganzer Take nur „teils gut“.
    public static let doppeltAb = 1

    /// Die Empfehlung aus den Merkmalen; nil = keine.
    public static func empfehlung(_ m: TakeMerkmale) -> RegelEmpfehlung? {
        if let tipp = m.tipp, let urteil = urteil(tipp), let wert = AufnahmeBewertung.vorschlag(urteil: urteil) {
            let grund: EmpfehlungGrund = tipp == .weiter ? .weiter : .nochmal
            return RegelEmpfehlung(wert: wert, grund: grund, satz: satz(grund, abdeckung: m.abdeckung))
        }
        guard let ganz = m.ganz else { return nil }
        guard ganz else {
            return RegelEmpfehlung(wert: .schlecht, grund: .abgebrochen, satz: satz(.abgebrochen, abdeckung: m.abdeckung))
        }
        let grund: EmpfehlungGrund
        if let a = m.abdeckung, a < gutAb {
            grund = .wenigErkannt
        } else if let v = m.versprecher, v.doppelt >= doppeltAb {
            grund = .doppelt
        } else if let v = m.versprecher, v.fremd >= fremdeAb {
            grund = .fremdeWoerter
        } else {
            grund = .sauber
        }
        let wert: AufnahmeBewertung = grund == .sauber ? .gut : .teilsGut
        return RegelEmpfehlung(wert: wert, grund: grund, satz: satz(grund, abdeckung: m.abdeckung))
    }

    /// Der Tipp als Urteil, wie bei den Knöpfen der alten Arten: Weiter = gut, Nochmal = nochmal; eine Pille sagt nichts über den Take.
    static func urteil(_ tipp: GrenzeTipp) -> TakeUrteil? {
        switch tipp {
        case .weiter: return .gut
        case .nochmal: return .nochmal
        case .pille: return nil
        }
    }

    /// Der kurze Satz zum Grund.
    public static func satz(_ grund: EmpfehlungGrund, abdeckung: Int? = nil) -> String {
        switch grund {
        case .weiter: return "Du hast danach „Weiter“ getippt."
        case .sauber: return "Ganz gesprochen, sauber erkannt."
        case .wenigErkannt:
            if let a = abdeckung { return "Ganz, aber nur zu " + String(a) + " % erkannt." }
            return "Ganz, aber nicht alles erkannt."
        case .doppelt: return "Ganz, aber mit Versprecher: ein Wort doppelt."
        case .fremdeWoerter: return "Ganz, aber mit fremden Wörtern mittendrin."
        case .nochmal: return "Du hast danach „Nochmal“ getippt."
        case .abgebrochen: return "Bricht ab: nicht jeder Satz ist da."
        }
    }

    /// Versprecher eines Takes: `woerter` sind die gehörten Wörter des Takes, `saetze` der Text seines Bereichs. Abgleich wie bei der
    /// Erkennung (`Nachhinein.weg`). Gezählt wird nur zwischen dem ersten und dem letzten passenden Wort. Ein Wort, das nicht im Text
    /// steht und genauso klingt wie das passende Wort davor oder danach, ist doppelt; ein Sprung zurück auch. Sonst ist es fremd.
    public static func versprecher(saetze: [String], woerter: [Wort], sprache: String = "en") -> TakeVersprecher {
        let folge = TextFolge(teile: [TeilText(teilId: Kennung(), nummer: 1, saetze: saetze)], sprache: sprache)
        let weg = Nachhinein.weg(folge: folge, woerter: woerter)
        guard let erste = weg.firstIndex(where: { $0.trifft }), let letzte = weg.lastIndex(where: { $0.trifft }) else {
            return .keine
        }
        var ergebnis = TakeVersprecher()
        var vorigeMarke: Int?
        for i in erste...letzte {
            let s = weg[i]
            if s.trifft, let m = s.marke {
                if let v = vorigeMarke, m < v { ergebnis.doppelt += 1 }
                vorigeMarke = m
                continue
            }
            guard s.art == .zusatz else { continue }
            let wort = s.gehoert.marke.wort
            let davor = weg[erste..<i].last { $0.trifft }?.gehoert.marke.wort
            let danach = weg[(i + 1)..<(letzte + 1)].first { $0.trifft }?.gehoert.marke.wort
            if wort == davor || wort == danach {
                ergebnis.doppelt += 1
            } else {
                ergebnis.fremd += 1
            }
        }
        return ergebnis
    }
}

/// Alles zur Bewertung eines Takes, für die Anzeige und für „welcher Take gilt“.
public struct TakeBewertungsLage: Hashable, Sendable {
    public var takeId: Kennung
    /// Deine Bewertung (◆), die letzte gespeicherte.
    public var nutzer: AufnahmeBewertung?
    /// Die gespeicherte Empfehlung einer KI (die letzte), wenn es eine gibt.
    public var gespeicherteEmpfehlung: TakeEmpfehlung?
    /// Die Empfehlung der Regel der App (gerechnet).
    public var regel: RegelEmpfehlung?

    public init(takeId: Kennung, nutzer: AufnahmeBewertung? = nil, gespeicherteEmpfehlung: TakeEmpfehlung? = nil,
                regel: RegelEmpfehlung? = nil) {
        self.takeId = takeId
        self.nutzer = nutzer
        self.gespeicherteEmpfehlung = gespeicherteEmpfehlung
        self.regel = regel
    }

    /// Die Empfehlung, die gezeigt wird (◇): die einer KI, sonst die der Regel.
    public var empfehlung: TakeEmpfehlung? {
        if let k = gespeicherteEmpfehlung, k.quelle == .ki { return k }
        if let r = regel { return TakeEmpfehlung(wert: r.wert, quelle: .regel) }
        return gespeicherteEmpfehlung
    }

    /// Der kurze Satz zur Empfehlung; nur bei der Regel (eine KI speichert keinen Grund).
    public var begruendung: String? {
        empfehlung?.quelle == .regel ? regel?.satz : nil
    }

    /// Was gilt: deine Bewertung, sonst die Empfehlung.
    public var wirksam: AufnahmeBewertung? { nutzer ?? empfehlung?.wert }

    /// Kommt der Wert, der gilt, von dir (◆) oder ist er eine Empfehlung (◇)?
    public var vonNutzer: Bool { nutzer != nil }

    /// In Worten, woher der Wert kommt: „Deine Bewertung“, „Empfehlung von Claude“, „Empfehlung der App“; nil = keiner.
    public var herkunftText: String? {
        if nutzer != nil { return "Deine Bewertung" }
        switch empfehlung?.quelle {
        case .ki?: return "Empfehlung von Claude"
        case .regel?: return "Empfehlung der App"
        case nil: return nil
        }
    }

    /// Wird nie von selbst gewählt (2.5 Punkt 2): deine Bewertung „schlecht“; ohne deine Bewertung eine Empfehlung „schlecht“
    /// (bei der Regel nicht, wenn nur der Abbruch der Grund ist). Deine Bewertung „gut“ oder „teils gut“ widerspricht und hebt es auf.
    public var sperrt: Bool {
        if let n = nutzer { return n == .schlecht }
        guard let e = empfehlung else { return false }
        if e.quelle == .regel, let r = regel { return r.sperrt }
        return e.wert == .schlecht
    }
}

/// Die Bewertungen aller Takes eines dynamischen Drehs (Konzept DA 4.11). Eine Stelle für Tipp-Zuordnung und Vorrang.
public enum TakeBewertungen {
    /// Je Take (auch verworfene) die Lage. `modus`: Ablesen oder Frei, wie das Video spricht, wenn kein `text_modus` davor steht
    /// (`Video.wirksamerDrehText`). `woerter` (Dreh-Zeit) und `plan`: wenn bekannt, zählen Versprecher; ohne sie nur Abdeckung und Tipps.
    public static func lagen(_ d: DrehMitEreignissen, modus: DrehTextModus = .ablesen, woerter: [Wort] = [], plan: Plan? = nil,
                             sprache: String = "en") -> [Kennung: TakeBewertungsLage] {
        guard d.dreh.art == .dynamisch else { return [:] }
        let belegung = Belegung.aus(d)
        let tipps = tippsNachTakes(d, belegung: belegung, modus: modus)
        var texte: [Kennung: [String]] = [:]
        if let plan, !woerter.isEmpty {
            for t in Erkennung.bereiche(plan: plan) { texte[t.teilId] = t.saetze }
        }
        var lagen: [Kennung: TakeBewertungsLage] = [:]
        for s in belegung.takes + belegung.verworfen {
            guard let t = s.take else { continue }
            var versprecher: TakeVersprecher?
            if t.ganz == true, let saetze = texte[t.bereichId] {
                let imTake = woerter.filter { $0.vonMs >= s.erkanntVonMs && $0.bisMs <= s.erkanntBisMs }
                versprecher = TakeBewertungsRegel.versprecher(saetze: saetze, woerter: imTake, sprache: sprache)
            }
            let m = TakeMerkmale(tipp: tipps[t.takeId], ganz: t.ganz, abdeckung: t.abdeckung, versprecher: versprecher)
            lagen[t.takeId] = TakeBewertungsLage(takeId: t.takeId, regel: TakeBewertungsRegel.empfehlung(m))
        }
        // Gespeichert (nach Zeit): je Take die letzte Bewertung des Nutzers und die letzte Empfehlung.
        for e in TakeAbleitung.gueltig(d.ereignisse) {
            guard case .takeBewertet(let b)? = e.dynamisch else { continue }
            var lage = lagen[b.takeId] ?? TakeBewertungsLage(takeId: b.takeId)
            if let n = b.nutzer { lage.nutzer = n }
            if let em = b.empfehlung { lage.gespeicherteEmpfehlung = em }
            lagen[b.takeId] = lage
        }
        return lagen
    }

    /// Je Take der Tipp direkt danach. Ein Tipp gehört zur letzten Spanne (Take, auch verworfen, oder Prüf-Stück), die mehr als
    /// `Erkennung.randMs` vor ihm beginnt, wenn er nicht früher als `Erkennung.randMs` vor ihrem gefundenen Ende liegt (geschnitten wird
    /// am letzten Wort + Rand, nicht am Tipp; Konzept 3.7). Liegt er mitten in ihr, gehört er zu keiner. Je Take zählt der erste Tipp.
    /// Frei: „Nochmal“ beendet den Take nicht (Konzept 3.7, 3.8) und sagt nichts über ihn.
    static func tippsNachTakes(_ d: DrehMitEreignissen, belegung: Belegung, modus: DrehTextModus) -> [Kennung: GrenzeTipp] {
        var ergebnis: [Kennung: GrenzeTipp] = [:]
        for aufnahme in belegung.aufnahmen {
            guard let eingang = Erkennung.eingang(bereiche: [], woerter: [], ereignisse: d.ereignisse, clip: aufnahme.nummer,
                                                  modus: modus) else { continue }
            var alle: [BelegteSpanne] = belegung.spannen(clip: aufnahme.nummer)
            alle.append(contentsOf: belegung.verworfen.filter { $0.clip == aufnahme.nummer })
            alle.append(contentsOf: belegung.weg.filter { $0.clip == aufnahme.nummer })
            let spannen = alle.sorted { a, b in (a.erkanntVonMs, a.erkanntBisMs) < (b.erkanntVonMs, b.erkanntBisMs) }
            for tipp in eingang.tipps.sorted(by: { $0.zeitMs < $1.zeitMs }) {
                if eingang.art == .frei && tipp.grenze.tipp == .nochmal { continue }
                guard let s = spannen.last(where: { $0.erkanntVonMs < tipp.zeitMs - Erkennung.randMs }), let t = s.take,
                      tipp.zeitMs >= s.erkanntBisMs - Erkennung.randMs, ergebnis[t.takeId] == nil
                else { continue }
                ergebnis[t.takeId] = tipp.grenze.tipp
            }
        }
        return ergebnis
    }
}
