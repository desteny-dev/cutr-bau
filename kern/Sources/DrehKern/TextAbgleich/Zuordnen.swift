import Foundation

/// Warum ein Vorschlag unsicher ist.
public enum UnsicherGrund: String, Hashable, Sendable, CaseIterable {
    /// Abdeckung unter 70 %.
    case abdeckungNiedrig = "abdeckung_niedrig"
    /// Anfang oder Ende des Takes ist aus der Stimme nicht klar.
    case grenzeUnklar = "grenze_unklar"
    /// Knopf und Stimme sagen Verschiedenes.
    case widerspruchKnopf = "widerspruch_knopf"
    /// Teil ohne Text (Handlung, Stichworte): nur aus Knöpfen oder der Lücke zwischen zwei Teilen.
    case ohneText = "ohne_text"
    /// Teil mit Text, aber keine passende Stimme; nur aus Knöpfen.
    case ohneStimme = "ohne_stimme"
}

/// Ein Take-Vorschlag nach „In einem durch“ mit Abdeckung und Gründen.
public struct ZuordnungVorschlag: Hashable, Sendable {
    /// Stelle des Teils in der Liste der Teile.
    public var teil: Int
    public var teilId: Kennung
    /// Beginn und Ende in ms ab Start des Drehs.
    public var vonMs: Int
    public var bisMs: Int
    /// 0–100; nil bei Teilen ohne Text.
    public var abdeckung: Int?
    /// Leer = sicher.
    public var gruende: [UnsicherGrund]

    public var sicher: Bool { gruende.isEmpty }

    /// In der Form, die der Dreh-Ablauf annimmt (`DrehAblauf.vorschlaegeSetzen`).
    public var takeVorschlag: TakeVorschlag {
        TakeVorschlag(teilId: teilId, vonMs: vonMs, bisMs: bisMs, sicher: sicher, abdeckung: abdeckung, gruende: gruende)
    }
}

/// Alle Vorschläge eines Drehs, nach Beginn geordnet, und die erkannten Neustarts.
public struct ZuordnungErgebnis: Hashable, Sendable {
    public var vorschlaege: [ZuordnungVorschlag]
    public var neustarts: [Neustart]

    public var takeVorschlaege: [TakeVorschlag] { vorschlaege.map { $0.takeVorschlag } }
}

/// Zuordnen nach „In einem durch“: aus Plan, allen Wörtern der Aufnahme und den Knöpfen Take-Vorschläge.
///
/// - Wörter: Zeiten in ms ab Start des Drehs (bei mehreren Clips die Clip-Zeit plus Clip-Beginn).
/// - Ein Take beginnt, wenn die Stimme in einen neuen Teil kommt oder den Teil von vorn beginnt.
///   Ein neu begonnener Satz teilt den Take nicht.
/// - Ein Knopf (Weiter, Nochmal) geht als Grenze vor. Liegt er mitten in einem Stück Stimme, wird dort
///   geteilt und beide Hälften sind unsicher (Widerspruch).
/// - Unsicher: Abdeckung < 70 %, Grenze unklar, Widerspruch zum Knopf; Teile ohne Text immer.
/// - Pausen: Ein Vorschlag liegt immer in einem Clip (Aufnahme-Start bis Aufnahme-Ende). Stimme über eine Pause
///   hinweg wird an der Clip-Grenze geteilt; eine Lücke über eine Pause bekommt keinen Teil ohne Text.
public enum Zuordnen {
    /// Ab dieser Abdeckung kann ein Vorschlag sicher sein.
    public static let sicherAb = 70
    /// Rand vor dem ersten und nach dem letzten Wort eines Takes.
    public static let randMs = 250
    /// So weit darf ein Knopf neben einer Grenze der Stimme liegen, ohne zu widersprechen.
    public static let knopfToleranzMs = 1000
    /// So weit vor dem ersten bzw. nach dem letzten Wort wird ein Knopf als Grenze genommen.
    public static let knopfFangMs = 3000
    /// Kürzester Vorschlag für Teile ohne Text oder ohne Stimme.
    public static let kuerzesterMs = 1000

    public static func vorschlaege(plan: Plan, dreh: DrehMitEreignissen, woerter: [Wort], sprache: String = "en",
                                   regeln: AbgleichRegeln = .standard) -> ZuordnungErgebnis {
        vorschlaege(teile: TeilText.ausPlan(plan, teilIds: dreh.dreh.teilIds), woerter: woerter,
                    ereignisse: dreh.ereignisse, sprache: sprache, regeln: regeln)
    }

    public static func vorschlaege(teile: [TeilText], woerter: [Wort], ereignisse: [Ereignis],
                                   sprache: String = "en", regeln: AbgleichRegeln = .standard) -> ZuordnungErgebnis {
        let folge = TextFolge(teile: teile, sprache: sprache)
        let weg = Nachhinein.weg(folge: folge, woerter: woerter.sorted { $0.vonMs < $1.vonMs }, regeln: regeln)
        let roh = stimmStuecke(weg: weg, folge: folge, regeln: regeln)
        let satzNeustarts = roh.satzNeustarts
        let knoepfe = Knoepfe(ereignisse: ereignisse, teile: teile)
        let clips = clipGrenzen(ereignisse)

        var stuecke = knoepfeAnwenden(anClipsTeilen(roh.stuecke, clips: clips), knoepfe: knoepfe)
        grenzenSetzen(&stuecke, knoepfe: knoepfe)

        var vorschlaege: [ZuordnungVorschlag] = stuecke.map { st in
            let getroffen = Set(st.schritte.filter { $0.trifft }.compactMap { $0.marke })
            let abdeckung = Abdeckung.prozent(folge: folge, teil: st.teil, getroffen: getroffen) ?? 0
            var gruende: [UnsicherGrund] = []
            if abdeckung < sicherAb { gruende.append(.abdeckungNiedrig) }
            if !st.startKlar(folge) || !st.endeKlar { gruende.append(.grenzeUnklar) }
            if st.widerspruch || knoepfe.widerspricht(teil: st.teil, vonMs: st.vonMs, bisMs: st.bisMs) {
                gruende.append(.widerspruchKnopf)
            }
            return ZuordnungVorschlag(teil: st.teil, teilId: teile[st.teil].teilId, vonMs: st.vonMs, bisMs: st.bisMs,
                                      abdeckung: abdeckung, gruende: gruende)
        }
        vorschlaege = imClip(vorschlaege, clips: clips)
        vorschlaege += imClip(ohneStimme(teile: teile, stimme: vorschlaege, knoepfe: knoepfe, clips: clips), clips: clips)
        vorschlaege.sort { ($0.vonMs, $0.teil) < ($1.vonMs, $1.teil) }

        // Neustarts: jeder Take, der einen Teil von vorn beginnt, und jeder neu begonnene Satz.
        var neustarts: [Neustart] = []
        var takeZahl: [Int: Int] = [:]
        for st in stuecke.sorted(by: { $0.ersteMs < $1.ersteMs }) {
            takeZahl[st.teil, default: 0] += 1
            if st.neustartAmAnfang {
                let t = teile[st.teil]
                neustarts.append(Neustart(zeitMs: st.ersteMs, teil: st.teil, teilId: t.teilId, teilNummer: t.nummer,
                                          satz: folge.marken[st.schritte[0].marke!].satz, ganzerTeil: true,
                                          takeNummer: takeZahl[st.teil]!))
            }
            for n in satzNeustarts where n.teil == st.teil && n.zeitMs >= st.ersteMs && n.zeitMs <= st.letzteMs {
                var m = n
                m.takeNummer = takeZahl[st.teil]!
                neustarts.append(m)
            }
        }
        neustarts.sort { $0.zeitMs < $1.zeitMs }
        return ZuordnungErgebnis(vorschlaege: vorschlaege, neustarts: neustarts)
    }

    // MARK: - Stücke der Stimme

    /// Ein zusammenhängendes Stück Stimme zu einem Teil (ein möglicher Take).
    struct StimmStueck {
        var teil: Int
        /// Nur Wörter, die einer Marke zugeordnet sind.
        var schritte: [WegSchritt]
        /// Beginnt mit einem Sprung zurück an den Anfang des Teils.
        var neustartAmAnfang = false
        /// Danach beginnt derselbe Teil von vorn (dann ist das Ende klar).
        var neustartDanach = false
        var widerspruch = false
        var knopfVon: Int?
        var knopfBis: Int?
        var vonMs = 0
        var bisMs = 0

        var ersteMs: Int { schritte.first?.gehoert.vonMs ?? 0 }
        var letzteMs: Int { schritte.last?.gehoert.bisMs ?? 0 }
        var treffer: Int { schritte.filter { $0.trifft }.count }

        /// Anfang klar: Knopf, oder von den ersten drei Wörtern passen zwei und es beginnt an einem Satzanfang.
        func startKlar(_ folge: TextFolge) -> Bool {
            if knopfVon != nil { return true }
            guard let erste = schritte.first?.marke else { return false }
            let m = folge.marken[erste]
            return schritte.prefix(3).filter { $0.trifft }.count >= 2 && erste - m.satzAnfang <= 1
        }

        /// Ende klar: Knopf, Neustart danach, oder von den letzten drei Wörtern passen zwei.
        var endeKlar: Bool {
            knopfBis != nil || neustartDanach || schritte.suffix(3).filter { $0.trifft }.count >= 2
        }
    }

    static func stimmStuecke(weg: [WegSchritt], folge: TextFolge, regeln: AbgleichRegeln)
        -> (stuecke: [StimmStueck], satzNeustarts: [Neustart]) {
        var stuecke: [StimmStueck] = []
        var satzNeustarts: [Neustart] = []
        var aktuell: StimmStueck?
        func abschliessen() {
            if let a = aktuell, a.treffer >= regeln.neustartWoerter { stuecke.append(a) }
            aktuell = nil
        }
        for w in weg {
            guard let i = w.marke else { continue }
            let m = folge.marken[i]
            let zurueck = w.art == .sprung && w.von >= i + 2
            let teilNeu = zurueck && i <= m.teilAnfang + 1
            if zurueck && !teilNeu && i <= m.satzAnfang + 1 {
                let t = folge.teile[m.teil]
                satzNeustarts.append(Neustart(zeitMs: w.gehoert.vonMs, teil: m.teil, teilId: t.teilId,
                                              teilNummer: t.nummer, satz: m.satz, ganzerTeil: false, takeNummer: 1))
            }
            if aktuell == nil || aktuell!.teil != m.teil || teilNeu {
                if teilNeu, aktuell?.teil == m.teil { aktuell!.neustartDanach = true }
                abschliessen()
                aktuell = StimmStueck(teil: m.teil, schritte: [], neustartAmAnfang: teilNeu)
            }
            aktuell!.schritte.append(w)
        }
        abschliessen()
        return (stuecke, satzNeustarts)
    }

    // MARK: - Knöpfe

    /// Die Knöpfe eines Drehs: Grenzen (Weiter, Nochmal) und die Abschnitte je Teil dazwischen.
    struct Knoepfe {
        struct Abschnitt {
            var teil: Int
            var vonMs: Int
            var bisMs: Int
            /// Von einem Knopf begrenzt (nicht nur Start und Ende der Aufnahme).
            var echt: Bool
        }

        var grenzen: [Int] = []
        var abschnitte: [Abschnitt] = []

        init(ereignisse: [Ereignis], teile: [TeilText]) {
            let gueltig = TakeAbleitung.gueltig(ereignisse)
            grenzen = gueltig
                .filter { $0.art == .takeEnde && ($0.urteil == .gut || $0.urteil == .nochmal) }
                .map { $0.zeitMs }
            let grenzSet = Set(grenzen)
            var offen: (teil: Int, vonMs: Int, echt: Bool)?
            func schliessen(_ zeit: Int, echt: Bool) {
                if let o = offen, zeit > o.vonMs {
                    abschnitte.append(Abschnitt(teil: o.teil, vonMs: o.vonMs, bisMs: zeit, echt: o.echt || echt))
                }
                offen = nil
            }
            for e in gueltig {
                switch e.art {
                case .takeStart:
                    schliessen(e.zeitMs, echt: false)
                    if let id = e.teilId, let t = teile.firstIndex(where: { $0.teilId == id }) {
                        offen = (t, e.zeitMs, grenzSet.contains(e.zeitMs))
                    }
                case .takeEnde:
                    schliessen(e.zeitMs, echt: e.urteil == .gut || e.urteil == .nochmal)
                case .aufnahmeEnde:
                    schliessen(e.zeitMs, echt: false)
                default:
                    break
                }
            }
            // Ohne Ende (App beendet): am letzten Ereignis der Aufnahme, nicht an einer späteren Entscheidung.
            schliessen(TakeAbleitung.letzteAufnahmeMs(gueltig), echt: false)
        }

        /// Ein Knopf-Abschnitt sagt für die Mitte des Takes einen anderen Teil.
        func widerspricht(teil: Int, vonMs: Int, bisMs: Int) -> Bool {
            let mitte = (vonMs + bisMs) / 2
            return abschnitte.contains { $0.echt && $0.vonMs <= mitte && mitte < $0.bisMs && $0.teil != teil }
        }
    }

    /// Knöpfe mitten in einem Stück teilen es (Widerspruch); Knöpfe nahe einer Grenze werden die Grenze.
    static func knoepfeAnwenden(_ stuecke: [StimmStueck], knoepfe: Knoepfe) -> [StimmStueck] {
        var ergebnis: [StimmStueck] = []
        for st in stuecke {
            let innen = knoepfe.grenzen
                .filter { $0 > st.ersteMs + knopfToleranzMs && $0 < st.letzteMs - knopfToleranzMs }
                .sorted()
            var teile: [StimmStueck] = []
            var rest = st.schritte
            var vorher: Int?
            for g in innen {
                let links = rest.filter { $0.gehoert.vonMs < g }
                rest = rest.filter { $0.gehoert.vonMs >= g }
                if !links.isEmpty {
                    var t = StimmStueck(teil: st.teil, schritte: links, widerspruch: true)
                    t.knopfVon = vorher
                    t.knopfBis = g
                    teile.append(t)
                }
                vorher = g
            }
            if innen.isEmpty {
                ergebnis.append(st)
                continue
            }
            if !rest.isEmpty {
                var t = StimmStueck(teil: st.teil, schritte: rest, widerspruch: true)
                t.knopfVon = vorher
                teile.append(t)
            }
            if !teile.isEmpty {
                teile[0].neustartAmAnfang = st.neustartAmAnfang
                teile[teile.count - 1].neustartDanach = st.neustartDanach
                if teile[0].knopfVon == nil { teile[0].knopfVon = st.knopfVon }
            }
            ergebnis += teile
        }
        // Knöpfe kurz vor dem ersten bzw. kurz nach dem letzten Wort sind die Grenze.
        for i in ergebnis.indices {
            let st = ergebnis[i]
            if st.knopfVon == nil {
                ergebnis[i].knopfVon = knoepfe.grenzen
                    .filter { $0 >= st.ersteMs - knopfFangMs && $0 <= st.ersteMs + knopfToleranzMs }.max()
            }
            if st.knopfBis == nil {
                ergebnis[i].knopfBis = knoepfe.grenzen
                    .filter { $0 >= st.letzteMs - knopfToleranzMs && $0 <= st.letzteMs + knopfFangMs }.min()
            }
        }
        return ergebnis.sorted { $0.ersteMs < $1.ersteMs }
    }

    /// Beginn und Ende: Knopf, sonst erstes/letztes Wort mit Rand; nie über die Mitte zum Nachbarn oder über einen Knopf.
    static func grenzenSetzen(_ stuecke: inout [StimmStueck], knoepfe: Knoepfe) {
        for i in stuecke.indices {
            let st = stuecke[i]
            var von = st.knopfVon ?? max(0, st.ersteMs - randMs)
            var bis = st.knopfBis ?? (st.letzteMs + randMs)
            if st.knopfVon == nil, let g = knoepfe.grenzen.filter({ $0 > von && $0 <= st.ersteMs }).max() { von = g }
            if st.knopfBis == nil, let g = knoepfe.grenzen.filter({ $0 >= st.letzteMs && $0 < bis }).min() { bis = g }
            stuecke[i].vonMs = von
            stuecke[i].bisMs = bis
        }
        guard stuecke.count > 1 else { return }
        for i in 0..<(stuecke.count - 1) {
            let a = stuecke[i], b = stuecke[i + 1]
            guard a.bisMs > b.vonMs else { continue }
            if a.knopfBis != nil && b.knopfVon == nil {
                stuecke[i + 1].vonMs = min(max(b.vonMs, a.bisMs), b.ersteMs)
            } else if b.knopfVon != nil && a.knopfBis == nil {
                stuecke[i].bisMs = max(min(a.bisMs, b.vonMs), a.letzteMs)
            } else {
                let mitte = (a.letzteMs + b.ersteMs) / 2
                stuecke[i].bisMs = max(min(a.bisMs, mitte), a.letzteMs)
                stuecke[i + 1].vonMs = min(max(b.vonMs, mitte), b.ersteMs)
            }
        }
    }

    // MARK: - Teile ohne Text oder ohne Stimme

    static func ohneStimme(teile: [TeilText], stimme: [ZuordnungVorschlag], knoepfe: Knoepfe,
                           clips: [TakeAbleitung.ClipBereich] = []) -> [ZuordnungVorschlag] {
        var neu: [ZuordnungVorschlag] = []
        var vergeben = Set<Int>()
        let belegt = stimme.map { ($0.vonMs, $0.bisMs) }

        // a) Knopf-Abschnitte (mit echtem Knopf) für Teile ohne Text oder ohne passende Stimme.
        for a in knoepfe.abschnitte where a.echt {
            let t = a.teil
            let hatText = teile[t].hatText
            if hatText && stimme.contains(where: { $0.teil == t && $0.vonMs < a.bisMs && a.vonMs < $0.bisMs }) { continue }
            guard let stueck = groesstesFreies(von: a.vonMs, bis: a.bisMs, belegt: belegt),
                  stueck.bis - stueck.von >= kuerzesterMs else { continue }
            neu.append(ZuordnungVorschlag(teil: t, teilId: teile[t].teilId, vonMs: stueck.von, bisMs: stueck.bis,
                                          abdeckung: hatText ? 0 : nil, gruende: [hatText ? .ohneStimme : .ohneText]))
            vergeben.insert(t)
        }

        // b) Lücke zwischen zwei erkannten Teilen, dazwischen nur Teile ohne Text.
        let folge = stimme.sorted { $0.vonMs < $1.vonMs }
        guard folge.count > 1 else { return neu }
        for k in 0..<(folge.count - 1) {
            let p = folge[k], n = folge[k + 1]
            guard n.teil > p.teil + 1 else { continue }
            // Über eine Pause hinweg ist die Lücke kein Material.
            if !clips.isEmpty, !clips.contains(where: { $0.startMs <= p.bisMs && n.vonMs <= $0.endeMs }) { continue }
            let zwischen = Array((p.teil + 1)..<n.teil)
            guard zwischen.allSatisfy({ !teile[$0].hatText && !vergeben.contains($0) }) else { continue }
            let luecke = n.vonMs - p.bisMs
            guard luecke >= kuerzesterMs * zwischen.count else { continue }
            let dauern = zwischen.map { teile[$0].festeDauerMs }
            let gewichte = dauern.contains(where: { $0 == nil || $0! <= 0 }) ? zwischen.map { _ in 1 } : dauern.map { $0! }
            let summe = gewichte.reduce(0, +)
            var beginn = p.bisMs
            var bisher = 0
            for (t, g) in zip(zwischen, gewichte) {
                bisher += g
                let ende = p.bisMs + luecke * bisher / summe
                neu.append(ZuordnungVorschlag(teil: t, teilId: teile[t].teilId, vonMs: beginn, bisMs: ende,
                                              abdeckung: nil, gruende: [.ohneText]))
                vergeben.insert(t)
                beginn = ende
            }
        }
        return neu
    }

    /// Das größte Stück von `von`–`bis`, das von keinem belegten Stück überdeckt wird.
    static func groesstesFreies(von: Int, bis: Int, belegt: [(Int, Int)]) -> (von: Int, bis: Int)? {
        var frei = [(von, bis)]
        for (bv, bb) in belegt {
            frei = frei.flatMap { (fv, fb) -> [(Int, Int)] in
                if bb <= fv || bv >= fb { return [(fv, fb)] }
                var r: [(Int, Int)] = []
                if bv > fv { r.append((fv, bv)) }
                if bb < fb { r.append((bb, fb)) }
                return r
            }
        }
        return frei.max { ($0.1 - $0.0) < ($1.1 - $1.0) }.map { (von: $0.0, bis: $0.1) }
    }

    // MARK: - Clips

    /// Die Clips des Drehs. Eine Aufnahme ohne Ende (z. B. Messung nur mit Aufnahme-Start) begrenzt nach hinten nicht.
    static func clipGrenzen(_ ereignisse: [Ereignis]) -> [TakeAbleitung.ClipBereich] {
        let gueltig = TakeAbleitung.gueltig(ereignisse)
        var clips = TakeAbleitung.clips(gueltig)
        let letzte = gueltig.last { $0.art == .aufnahmeStart || $0.art == .aufnahmeEnde }
        if letzte?.art == .aufnahmeStart, !clips.isEmpty {
            clips[clips.count - 1].endeMs = Int.max
        }
        return clips
    }

    /// Stelle des Clips, in dem die Zeit liegt (davor: der erste Clip); nil ohne Clips.
    static func clipStelle(_ ms: Int, clips: [TakeAbleitung.ClipBereich]) -> Int? {
        guard !clips.isEmpty else { return nil }
        return clips.lastIndex { $0.startMs <= ms } ?? 0
    }

    /// Teilt Stücke Stimme an Clip-Grenzen (nach dem Clip jedes Worts). Teile ohne Treffer fallen weg.
    static func anClipsTeilen(_ stuecke: [StimmStueck], clips: [TakeAbleitung.ClipBereich]) -> [StimmStueck] {
        guard clips.count > 1 else { return stuecke }
        var ergebnis: [StimmStueck] = []
        for st in stuecke {
            var teilStuecke: [StimmStueck] = []
            var clipVorher: Int?
            for s in st.schritte {
                let c = clipStelle(s.gehoert.vonMs, clips: clips)
                if teilStuecke.isEmpty || c != clipVorher {
                    teilStuecke.append(StimmStueck(teil: st.teil, schritte: []))
                    clipVorher = c
                }
                teilStuecke[teilStuecke.count - 1].schritte.append(s)
            }
            if teilStuecke.count == 1 {
                ergebnis.append(st)
                continue
            }
            teilStuecke = teilStuecke.filter { $0.treffer > 0 }
            guard !teilStuecke.isEmpty else { continue }
            teilStuecke[0].neustartAmAnfang = st.neustartAmAnfang
            teilStuecke[teilStuecke.count - 1].neustartDanach = st.neustartDanach
            ergebnis += teilStuecke
        }
        return ergebnis
    }

    /// Hält jeden Vorschlag in dem Clip, in dem der größte Teil liegt (wie `TakeAbleitung`). Was in keinem Clip
    /// liegt, fällt weg. Ohne Clips bleibt alles, wie es ist.
    static func imClip(_ vorschlaege: [ZuordnungVorschlag], clips: [TakeAbleitung.ClipBereich]) -> [ZuordnungVorschlag] {
        guard !clips.isEmpty else { return vorschlaege }
        return vorschlaege.compactMap { v -> ZuordnungVorschlag? in
            guard let c = clips.max(by: {
                TakeAbleitung.ueberlappung($0, v.vonMs, v.bisMs) < TakeAbleitung.ueberlappung($1, v.vonMs, v.bisMs)
            }), TakeAbleitung.ueberlappung(c, v.vonMs, v.bisMs) > 0 else { return nil }
            var neu = v
            neu.vonMs = max(v.vonMs, c.startMs)
            neu.bisMs = min(v.bisMs, c.endeMs)
            return neu
        }
    }
}
