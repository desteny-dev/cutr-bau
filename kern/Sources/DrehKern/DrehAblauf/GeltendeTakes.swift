import Foundation

// Auftrag DA05: Takes großer Bereiche als Gruppen, welcher Take gilt (auch zusammengesetzt), Stand je Bereich und
// Soll · Ist · Abweichung je Knoten (Konzept DA 2.4, 2.5, 2.10). Hier steht nur, was dazu neu ist:
// Nummern, bester Take, „brauchbar“ und „nie von selbst“ kommen aus `TakeAbleitung`, Sätze und Grenzen der Takes aus der `Belegung`,
// die Sätze je Bereich aus `Erkennung.bereiche`, das Soll aus `PlanGliederung`, „zusammen“ aus `AufnahmeStellenStand.zusammen`.

/// Ein Stück eines Takes, das für einen kleinsten Bereich gilt.
public struct GeltendesStueck: Hashable, Sendable {
    public var take: Take
    /// Was gilt, in ms ab Start des Drehs (immer im Take).
    public var vonMs: Int
    public var bisMs: Int
    /// Die Sätze des Bereichs (ab 0), die das Stück deckt.
    public var saetze: [Int]
    /// So viel zählt zum Ist dieses Bereichs. Ein ungeteilter Take gilt für mehrere kleinste Bereiche; er wird nach ihrem Soll
    /// aufgeteilt, damit er im Ist größerer Bereiche nur einmal zählt. Sonst die Dauer.
    public var zaehltMs: Int

    public var dauerMs: Int { bisMs - vonMs }
}

/// Warum gilt, was gilt (Konzept DA 2.5).
public enum GiltGrund: String, Hashable, Sendable, CaseIterable {
    /// Von Hand als Bester Take gewählt, am Bereich selbst oder über die Gruppe eines großen Bereichs (Punkt 1).
    case vonHand = "von_hand"
    /// Ein ungeteilter Take (ohne Erkennung, Frei) eines größeren Bereichs gilt für alle seine kleinsten Bereiche (2.4).
    case ungeteilt
    /// Der letzte ganze Take; im selben Dreh die höhere Abdeckung (Punkt 3).
    case ganz
    /// Je Satz der letzte Take mit mindestens 70 % (Punkt 4).
    case zusammengesetzt
    /// Kein Take taugt (alle „schlecht“ oder keiner deckt einen Satz): der letzte Take, markiert (Punkt 5).
    case notnahme
    /// Kein Take.
    case keiner
}

/// Was für einen kleinsten Bereich gilt, mit Stand und Soll · Ist.
public struct BereichGilt: Hashable, Sendable {
    /// `TeilAbschnitt.id`, sonst `Teil.id`.
    public var bereichId: Kennung
    public var saetzeAnzahl: Int
    /// Die eigenen Takes des Bereichs nach Nummer (ohne verworfene).
    public var takes: [Take]
    public var grund: GiltGrund
    /// Nach Satz geordnet; leer bei `keiner`.
    public var stuecke: [GeltendesStueck]
    /// Sätze (ab 0), die kein Stück deckt.
    public var fehlendeSaetze: [Int]
    /// Ein offenes Prüf-Stück („unklar“) nennt diesen Bereich oder einen größeren darüber.
    public var pruefungWartet: Bool
    public var stand: AufnahmeStellenStand
    public var sollMs: Int
    /// Summe der Stücke plus das Soll der fehlenden Sätze; ohne Take das Soll.
    public var istMs: Int
    /// Summe der Stücke (`zaehltMs`).
    public var gedrehtMs: Int

    /// Der Rohschnitt nimmt die Stelle trotzdem, markiert sie aber (Punkt 5).
    public var markiert: Bool { grund == .notnahme }
    public var abweichungMs: Int { istMs - sollMs }
    /// „Satz 2 fehlt“, „Sätze 2, 3 fehlen“; nil, wenn nichts fehlt.
    public var fehltText: String? { GeltendeTakes.fehltText(fehlendeSaetze) }
}

/// Stand und Soll · Ist eines Knotens der Gliederung (Kapitel, Szene, Abschnitt).
public struct KnotenLage: Hashable, Sendable {
    public var ebene: PlanEbene
    /// Kapitel: `Abschnitt.id`; Szene: `Teil.id`; Abschnitt: `TeilAbschnitt.id`.
    public var id: Kennung
    /// Die kleinsten Bereiche darunter, in Reihenfolge des Plans (ein kleinster Bereich: er selbst).
    public var bereiche: [Kennung]
    /// Fasst die Stände der kleinsten Bereiche zusammen, ohne B-Roll und Bildschirm.
    public var stand: AufnahmeStellenStand
    public var sollMs: Int
    public var istMs: Int
    public var gedrehtMs: Int

    public var abweichungMs: Int { istMs - sollMs }
    /// „+1:00“, „−1:00“, „± 0“.
    public var abweichungText: String { DauerText.abweichung(ms: abweichungMs) }
}

/// Alles zu einem Video: was je kleinstem Bereich gilt, die Knoten und der Kopf.
public struct BereichsUebersicht: Hashable, Sendable {
    /// Die kleinsten Bereiche in Reihenfolge des Plans.
    public var bereiche: [BereichGilt]
    /// Je Kapitel: das Kapitel, dann je Szene die Szene und ihre Abschnitte.
    public var knoten: [KnotenLage]
    public var stand: AufnahmeStellenStand
    /// Soll des Videos (`PlanGliederung.gesamtMs`).
    public var sollMs: Int
    public var istMs: Int
    public var gedrehtMs: Int

    public var abweichungMs: Int { istMs - sollMs }
    public var abweichungText: String { DauerText.abweichung(ms: abweichungMs) }
    /// „4:10 gedreht · Ziel 7:00 · wird 7:20“.
    public var kopfText: String {
        DauerText.uhr(ms: gedrehtMs) + " gedreht · Ziel " + DauerText.uhr(ms: sollMs) + " · wird " + DauerText.uhr(ms: istMs)
    }

    public func bereich(_ id: Kennung) -> BereichGilt? { bereiche.first { $0.bereichId == id } }
    public func knoten(_ id: Kennung) -> KnotenLage? { knoten.first { $0.id == id } }
}

/// Ein Take eines großen Bereichs: die kleinen Takes, die am Stück gesprochen wurden (Konzept DA 2.4).
public struct TakeGruppe: Hashable, Sendable {
    /// Der Bereich, zu dem die Gruppe gehört.
    public var bereichId: Kennung
    /// Ab 1, nach Dreh, Aufnahme und Beginn.
    public var nummer: Int
    /// Die Takes der Gruppe nach Beginn.
    public var takes: [Take]
    /// Die kleinsten Bereiche, die sie deckt, in Reihenfolge des Plans.
    public var bereiche: [Kennung]
    /// Sie deckt jeden kleinsten Bereich des Bereichs („ganz“).
    public var vollstaendig: Bool
}

/// Welcher Take gilt, Gruppen, Stand und Soll · Ist (Konzept DA 2.4, 2.5, 2.10). Eine Stelle für diese Regeln.
///
/// Je kleinstem Bereich, in dieser Reihenfolge:
/// 1. Von Hand als Bester Take gewählt (auch über eine Gruppe: `bester_take` mit dem großen Bereich und einem Take der Gruppe).
/// 2. Ein ungeteilter Take eines größeren Bereichs, der dort gilt (bis zur Antwort auf „Grenze fehlt“ auch gegen neuere kleine Takes).
/// 3. Der beste Take von selbst aus `TakeAbleitung` (der letzte ganze; im selben Dreh die höhere Abdeckung; nie „schlecht“).
/// 4. Zusammengesetzt: je Satz der letzte Take (nach Nummer) mit mindestens `Zuordnen.sicherAb` %, der nicht „nie von selbst“ ist;
///    Nachbar-Sätze aus demselben Take sind ein Stück.
/// 5. Sonst der letzte Take, markiert.
public enum GeltendeTakes {
    /// Die Übersicht eines Videos aus Plan und Drehs.
    public static func uebersicht(plan: Plan, tempo: Int?, drehs: [DrehMitEreignissen]) -> BereichsUebersicht {
        let baum = Baum(plan: plan, tempo: tempo)
        let alleTakes = TakeAbleitung.takes(drehs)
        let rang = rangDerDrehs(drehs)
        var erkannt: [Kennung: ErkannterTake] = [:]
        var offen: [PruefStueck] = []
        var starts: [Kennung: Int] = [:]
        for d in drehs {
            starts[d.dreh.id] = d.dreh.start.millisekunden
            guard d.dreh.art == .dynamisch else { continue }
            let b = Belegung.aus(d)
            for s in b.takes { if let t = s.take { erkannt[t.takeId] = t } }
            offen += b.pruefStuecke.compactMap { $0.pruefStueck }.filter { $0.grund.gruppe == .unklar }
        }
        let mitWahl = mitGruppenWahl(drehs, baum: baum, takes: alleTakes, rang: rang)
        var ergebnis: [Kennung: TeilErgebnis] = [:]
        for e in TakeAbleitung.teile(mitWahl, teilIds: baum.knoten.map { $0.id }) { ergebnis[e.teilId] = e }

        let rechnung = Rechnung(baum: baum, tempo: tempo, ergebnis: ergebnis, erkannt: erkannt, offen: offen, starts: starts)
        let bereiche = baum.blaetter.indices.map { rechnung.gilt($0) }
        let knoten = baum.knoten.map { k -> KnotenLage in
            let teil = Array(bereiche[k.blaetter])
            return KnotenLage(
                ebene: k.ebene, id: k.id, bereiche: teil.map { $0.bereichId },
                stand: zusammen(teil, baum: baum, stellen: k.blaetter),
                sollMs: k.sollMs, istMs: k.sollMs + summe(teil) { $0.abweichungMs }, gedrehtMs: summe(teil) { $0.gedrehtMs })
        }
        let soll = baum.gesamtMs
        return BereichsUebersicht(
            bereiche: bereiche, knoten: knoten, stand: zusammen(bereiche, baum: baum, stellen: bereiche.indices),
            sollMs: soll, istMs: soll + summe(bereiche) { $0.abweichungMs }, gedrehtMs: summe(bereiche) { $0.gedrehtMs })
    }

    /// Die Takes eines Bereichs als Gruppen (Konzept DA 2.4). Eine Gruppe endet bei einem anderen Dreh, einer anderen Aufnahme oder
    /// wenn ein Take nicht hinter dem vorigen liegt (Neustart). Bei einem kleinsten Bereich ist jeder Take eine eigene Gruppe.
    public static func gruppen(plan: Plan, drehs: [DrehMitEreignissen], bereichId: Kennung) -> [TakeGruppe] {
        gruppen(baum: Baum(plan: plan, tempo: nil), takes: TakeAbleitung.takes(drehs), rang: rangDerDrehs(drehs), bereichId: bereichId)
    }

    // MARK: - intern

    /// Der Plan als Liste der kleinsten Bereiche (Blätter) und der Knoten darüber mit ihren Blatt-Stellen.
    struct Baum {
        struct Blatt {
            var id: Kennung
            var saetze: [String]
            var sollMs: Int
            var spaeter: Bool
            /// Die Knoten darüber, nächster zuerst (Szene, Kapitel).
            var vorfahren: [Kennung]
        }

        struct Knoten {
            var ebene: PlanEbene
            var id: Kennung
            var blaetter: Range<Int>
            var sollMs: Int
        }

        var blaetter: [Blatt] = []
        var knoten: [Knoten] = []
        var gesamtMs = 0
        private var stelle: [Kennung: Int] = [:]

        init(plan: Plan, tempo: Int?) {
            let gliederung = PlanGliederung.bauen(plan: plan, tempo: tempo)
            gesamtMs = gliederung.gesamtMs
            var saetzeJe: [Kennung: [String]] = [:]
            for t in Erkennung.bereiche(plan: plan) { saetzeJe[t.teilId] = t.saetze }
            for (k, kapitel) in plan.abschnitte.enumerated() where gliederung.kapitel.indices.contains(k) {
                let kNoten = gliederung.kapitel[k]
                let kStelle = neuerKnoten(.kapitel, kapitel.id, sollMs: kNoten.kapitel.dauerMs)
                let kAnfang = blaetter.count
                for (s, szene) in kapitel.teile.enumerated() where kNoten.szenen.indices.contains(s) {
                    let sNoten = kNoten.szenen[s]
                    let sStelle = neuerKnoten(.szene, szene.id, sollMs: sNoten.szene.dauerMs)
                    let sAnfang = blaetter.count
                    let spaeter = sNoten.szene.bleibtFuerSpaeter
                    let abschnitte = PlanGliederung.gueltigeAbschnitte(von: szene)
                    if abschnitte.isEmpty || abschnitte.count != sNoten.abschnitte.count {
                        blaetter.append(Blatt(id: szene.id, saetze: saetzeJe[szene.id] ?? [], sollMs: sNoten.szene.dauerMs,
                                              spaeter: spaeter, vorfahren: [kapitel.id]))
                    } else {
                        for (a, abschnitt) in abschnitte.enumerated() {
                            let soll = sNoten.abschnitte[a].dauerMs
                            let aStelle = neuerKnoten(.abschnitt, abschnitt.id, sollMs: soll)
                            knoten[aStelle].blaetter = blaetter.count..<(blaetter.count + 1)
                            blaetter.append(Blatt(id: abschnitt.id, saetze: saetzeJe[abschnitt.id] ?? [], sollMs: soll,
                                                  spaeter: spaeter, vorfahren: [szene.id, kapitel.id]))
                        }
                    }
                    knoten[sStelle].blaetter = sAnfang..<blaetter.count
                }
                knoten[kStelle].blaetter = kAnfang..<blaetter.count
            }
            for (i, k) in knoten.enumerated() where stelle[k.id] == nil { stelle[k.id] = i }
        }

        private mutating func neuerKnoten(_ ebene: PlanEbene, _ id: Kennung, sollMs: Int) -> Int {
            knoten.append(Knoten(ebene: ebene, id: id, blaetter: 0..<0, sollMs: sollMs))
            return knoten.count - 1
        }

        /// Die Blatt-Stellen eines Knotens; nil, wenn es ihn im Plan nicht gibt.
        func stellen(von id: Kennung) -> Range<Int>? {
            stelle[id].map { knoten[$0].blaetter }
        }

        func istBlatt(_ id: Kennung) -> Bool {
            guard let r = stellen(von: id), r.count == 1 else { return false }
            return blaetter[r.lowerBound].id == id
        }
    }

    /// Reihenfolge der Drehs nach Nummer (wie die Take-Nummern).
    static func rangDerDrehs(_ drehs: [DrehMitEreignissen]) -> [Kennung: Int] {
        var rang: [Kennung: Int] = [:]
        for (i, d) in TakeAbleitung.sortiert(drehs).enumerated() where rang[d.dreh.id] == nil { rang[d.dreh.id] = i }
        return rang
    }

    static func gruppen(baum: Baum, takes: [Take], rang: [Kennung: Int], bereichId: Kennung) -> [TakeGruppe] {
        guard let bereich = baum.stellen(von: bereichId), !bereich.isEmpty else { return [] }
        var eintraege: [(take: Take, stellen: Range<Int>)] = []
        for t in takes {
            guard let r = baum.stellen(von: t.teilId), !r.isEmpty,
                  r.lowerBound >= bereich.lowerBound, r.upperBound <= bereich.upperBound
            else { continue }
            eintraege.append((take: t, stellen: r))
        }
        eintraege.sort { a, b in
            let ra = rang[a.take.drehId] ?? 0
            let rb = rang[b.take.drehId] ?? 0
            return (ra, a.take.clip, a.take.vonMs, a.stellen.lowerBound) < (rb, b.take.clip, b.take.vonMs, b.stellen.lowerBound)
        }
        var ergebnis: [TakeGruppe] = []
        var gedeckt: [Set<Int>] = []
        var letzte: (drehId: Kennung, clip: Int, bis: Int)?
        for e in eintraege {
            if let l = letzte, l.drehId == e.take.drehId, l.clip == e.take.clip, e.stellen.lowerBound >= l.bis, !ergebnis.isEmpty {
                ergebnis[ergebnis.count - 1].takes.append(e.take)
                gedeckt[gedeckt.count - 1].formUnion(e.stellen)
            } else {
                ergebnis.append(TakeGruppe(bereichId: bereichId, nummer: ergebnis.count + 1, takes: [e.take], bereiche: [],
                                           vollstaendig: false))
                gedeckt.append(Set(e.stellen))
            }
            letzte = (drehId: e.take.drehId, clip: e.take.clip, bis: e.stellen.upperBound)
        }
        for i in ergebnis.indices {
            ergebnis[i].bereiche = gedeckt[i].sorted().map { baum.blaetter[$0].id }
            ergebnis[i].vollstaendig = gedeckt[i].count == bereich.count
        }
        return ergebnis
    }

    /// Hand-Wahl über eine Gruppe: Ein `bester_take` mit einem großen Bereich und einem Take, der dort zu einer Gruppe gehört, wird zu
    /// je einem `bester_take` für jeden Take der Gruppe (gleiche Zeit, gleiches Gerät). Wer bei der Szene „Take 1“ wählt, wählt für
    /// jeden ihrer kleinsten Bereiche dessen Take aus dieser Gruppe (Konzept DA 2.4). Ein ungeteilter Take am großen Bereich bleibt, wie er ist.
    static func mitGruppenWahl(_ drehs: [DrehMitEreignissen], baum: Baum, takes: [Take], rang: [Kennung: Int]) -> [DrehMitEreignissen] {
        var gruppenJe: [Kennung: [TakeGruppe]] = [:]
        return drehs.map { d in
            guard d.dreh.art == .dynamisch else { return d }
            var neu: [Ereignis] = []
            for e in d.ereignisse {
                guard case .besterTake(let takeId, let bereichId)? = e.dynamisch, !baum.istBlatt(bereichId),
                      baum.stellen(von: bereichId) != nil,
                      !takes.contains(where: { $0.teilId == bereichId && $0.takeId == takeId })
                else {
                    neu.append(e)
                    continue
                }
                if gruppenJe[bereichId] == nil {
                    gruppenJe[bereichId] = gruppen(baum: baum, takes: takes, rang: rang, bereichId: bereichId)
                }
                guard let gruppe = gruppenJe[bereichId]?.first(where: { g in g.takes.contains { $0.takeId == takeId } }) else {
                    neu.append(e)
                    continue
                }
                for t in gruppe.takes {
                    guard let id = t.takeId else { continue }
                    neu.append(Ereignis.besterTake(drehId: d.dreh.id, regieId: e.geraetId, zeitMs: e.zeitMs, takeId: id, bereichId: t.teilId))
                }
            }
            return DrehMitEreignissen(dreh: d.dreh, ereignisse: neu)
        }
    }

    /// Die Rechnung je kleinstem Bereich.
    struct Rechnung {
        var baum: Baum
        var tempo: Int?
        var ergebnis: [Kennung: TeilErgebnis]
        var erkannt: [Kennung: ErkannterTake]
        var offen: [PruefStueck]
        /// Start jedes Drehs in echter Zeit (für „der neuere ungeteilte Take“).
        var starts: [Kennung: Int]

        func gilt(_ stelle: Int) -> BereichGilt {
            let blatt = baum.blaetter[stelle]
            let n = blatt.saetze.count
            let eigen = ergebnis[blatt.id]
            let takes = eigen?.takes ?? []
            var grund = GiltGrund.keiner
            var stuecke: [GeltendesStueck] = []
            if let t = eigen?.besterTake, eigen?.besterVonHand == true {
                grund = .vonHand
                stuecke = [ganzesStueck(t, blatt: blatt, n: n)]
            } else if let u = ungeteilt(blatt) {
                grund = .ungeteilt
                stuecke = [anteil(u.take, an: u.knoten, stelle: stelle, n: n)]
            } else if let t = eigen?.besterTake {
                grund = .ganz
                stuecke = [ganzesStueck(t, blatt: blatt, n: n)]
            } else {
                stuecke = zusammensetzen(takes, blatt: blatt, n: n)
                if !stuecke.isEmpty {
                    grund = .zusammengesetzt
                } else if let letzter = takes.last {
                    grund = .notnahme
                    stuecke = [ganzesStueck(letzter, blatt: blatt, n: n)]
                } else if let fremd = fremderLetzter(blatt) {
                    grund = .notnahme
                    stuecke = [anteil(fremd.take, an: fremd.knoten, stelle: stelle, n: n)]
                }
            }
            let gedeckt = Set(stuecke.flatMap { $0.saetze })
            let fehlend = grund == .keiner ? [] : (0..<n).filter { !gedeckt.contains($0) }
            let wartet = offen.contains { GeltendeTakes.nenntBereich($0, bereich: blatt.id, vorfahren: blatt.vorfahren) }
            let stand: AufnahmeStellenStand
            if grund == .keiner {
                stand = .offen
            } else if !fehlend.isEmpty || grund == .notnahme || wartet {
                stand = .inArbeit
            } else {
                stand = .fertig
            }
            let gedreht = stuecke.reduce(0) { $0 + $1.zaehltMs }
            let fehltSoll = fehlend.reduce(0) { summe, satz in
                summe + PlanRechnung.dauerMs(woerter: PlanRechnung.woerter(in: blatt.saetze[satz]), tempo: tempo)
            }
            return BereichGilt(
                bereichId: blatt.id, saetzeAnzahl: n, takes: takes, grund: grund, stuecke: stuecke, fehlendeSaetze: fehlend,
                pruefungWartet: wartet, stand: stand, sollMs: blatt.sollMs,
                istMs: grund == .keiner ? blatt.sollMs : gedreht + fehltSoll, gedrehtMs: gedreht)
        }

        /// Der ganze Take als ein Stück mit den Sätzen, die er deckt.
        func ganzesStueck(_ t: Take, blatt: Baum.Blatt, n: Int) -> GeltendesStueck {
            GeltendesStueck(take: t, vonMs: t.vonMs, bisMs: t.bisMs, saetze: gedeckteSaetze(t, blatt: blatt, n: n), zaehltMs: t.dauerMs)
        }

        /// Die Sätze, die ein ganzer Take deckt: Mit Erkennung am Bereich die Sätze mit mindestens `Zuordnen.sicherAb` % (bei „ganz“
        /// alle). Ohne Erkennung, beim freien Sprechen, aus Knöpfen oder an einem größeren Bereich (ungeteilt): alle.
        func gedeckteSaetze(_ t: Take, blatt: Baum.Blatt, n: Int) -> [Int] {
            GeltendeTakes.gedeckteSaetze(erkenntSaetze(t, blatt: blatt), n: n)
        }

        /// Der erkannte Take mit Sätzen, wenn er am Bereich selbst hängt und eine Erkennung hatte.
        func erkenntSaetze(_ t: Take, blatt: Baum.Blatt) -> ErkannterTake? {
            guard let id = t.takeId, let ek = erkannt[id], ek.bereichId == blatt.id, ek.ganz != nil else { return nil }
            return ek
        }

        /// Ein ungeteilter Take darüber, der gilt (der neuere, wenn Szene und Kapitel einen haben).
        func ungeteilt(_ blatt: Baum.Blatt) -> (take: Take, knoten: Kennung)? {
            var beste: (take: Take, knoten: Kennung, echt: Int)?
            for v in blatt.vorfahren {
                guard let t = ergebnis[v]?.besterTake else { continue }
                let echt = (starts[t.drehId] ?? 0) + t.bisMs
                if beste == nil || echt > beste!.echt { beste = (take: t, knoten: v, echt: echt) }
            }
            return beste.map { (take: $0.take, knoten: $0.knoten) }
        }

        /// Hat der Bereich keine eigenen Takes und taugt keiner darüber: der letzte Take eines größeren Bereichs darüber (nächster zuerst).
        func fremderLetzter(_ blatt: Baum.Blatt) -> (take: Take, knoten: Kennung)? {
            for v in blatt.vorfahren {
                if let t = ergebnis[v]?.takes.last { return (take: t, knoten: v) }
            }
            return nil
        }

        /// Der Anteil eines Takes an einem größeren Bereich für den kleinsten Bereich `stelle`: nach dem Soll verteilt (ohne Soll gleich),
        /// so dass die Anteile zusammen genau die Dauer ergeben. Er deckt alle Sätze.
        func anteil(_ t: Take, an knoten: Kennung, stelle: Int, n: Int) -> GeltendesStueck {
            let r = baum.stellen(von: knoten) ?? stelle..<(stelle + 1)
            let gewichte = r.map { baum.blaetter[$0].sollMs }
            let gesamt = gewichte.reduce(0, +)
            let vorher = r.lowerBound..<stelle
            func bis(_ k: Int) -> Int {
                // Anteil der ersten k Bereiche, gerundet wie eine Ganzzahl-Teilung.
                if gesamt > 0 { return t.dauerMs * gewichte.prefix(k).reduce(0, +) / gesamt }
                return t.dauerMs * k / max(1, gewichte.count)
            }
            let k = vorher.count
            return GeltendesStueck(take: t, vonMs: t.vonMs, bisMs: t.bisMs, saetze: Array(0..<n), zaehltMs: bis(k + 1) - bis(k))
        }

        /// Punkt 4: je Satz der letzte Take (nach Nummer) mit mindestens `Zuordnen.sicherAb` %, der nicht „nie von selbst“ ist.
        /// Nachbar-Sätze aus demselben Take sind ein Stück. Nur Takes mit Erkennung am Bereich können Sätze einzeln decken.
        func zusammensetzen(_ takes: [Take], blatt: Baum.Blatt, n: Int) -> [GeltendesStueck] {
            var wahl: [Take?] = Array(repeating: nil, count: n)
            for satz in 0..<n {
                wahl[satz] = takes.last { t in
                    guard !TakeAbleitung.nieVonSelbst(t), let ek = erkenntSaetze(t, blatt: blatt) else { return false }
                    return ek.saetze.contains { $0.satz == satz && $0.abdeckung >= Zuordnen.sicherAb }
                }
            }
            var stuecke: [GeltendesStueck] = []
            var satz = 0
            while satz < n {
                guard let t = wahl[satz] else {
                    satz += 1
                    continue
                }
                var ende = satz
                while ende + 1 < n, wahl[ende + 1] == t { ende += 1 }
                let g = grenzen(t, blatt: blatt, von: satz, bis: ende)
                stuecke.append(GeltendesStueck(take: t, vonMs: g.von, bisMs: g.bis, saetze: Array(satz...ende), zaehltMs: g.bis - g.von))
                satz = ende + 1
            }
            return stuecke
        }

        /// Grenzen eines Stücks aus den Sätzen `von`…`bis` eines Takes: Liegt davor (danach) noch ein Satz im Take, beginnt (endet) es
        /// beim Wort mit `Erkennung.randMs` Rand, aber nie über die Mitte der Pause zum Nachbar-Satz; sonst an der Grenze des Takes.
        /// Immer im Take.
        func grenzen(_ t: Take, blatt: Baum.Blatt, von: Int, bis: Int) -> (von: Int, bis: Int) {
            guard let ek = erkenntSaetze(t, blatt: blatt) else { return (von: t.vonMs, bis: t.bisMs) }
            let imTake = ek.saetze.sorted { ($0.vonMs, $0.satz) < ($1.vonMs, $1.satz) }
            let stellen = imTake.indices.filter { imTake[$0].satz >= von && imTake[$0].satz <= bis }
            guard let erste = stellen.min(), let letzte = stellen.max() else { return (von: t.vonMs, bis: t.bisMs) }
            var anfang = t.vonMs
            var schluss = t.bisMs
            if erste > 0 {
                let a = imTake[erste]
                let mitte = (imTake[erste - 1].bisMs + a.vonMs) / 2
                anfang = max(a.vonMs - Erkennung.randMs, mitte)
            }
            if letzte + 1 < imTake.count {
                let b = imTake[letzte]
                let mitte = (b.bisMs + imTake[letzte + 1].vonMs) / 2
                schluss = min(b.bisMs + Erkennung.randMs, mitte)
            }
            anfang = min(max(anfang, t.vonMs), t.bisMs)
            schluss = max(min(schluss, t.bisMs), anfang)
            return (von: anfang, bis: schluss)
        }
    }

    /// Stand mehrerer kleinster Bereiche zusammen (`AufnahmeStellenStand.zusammen`), ohne B-Roll und Bildschirm.
    static func zusammen(_ bereiche: [BereichGilt], baum: Baum, stellen: Range<Int>) -> AufnahmeStellenStand {
        var staende: [AufnahmeStellenStand] = []
        for (i, b) in zip(stellen, bereiche) where !baum.blaetter[i].spaeter { staende.append(b.stand) }
        return AufnahmeStellenStand.zusammen(staende)
    }

    static func summe(_ bereiche: [BereichGilt], _ wert: (BereichGilt) -> Int) -> Int {
        bereiche.reduce(0) { $0 + wert($1) }
    }

    /// Die Sätze (ab 0), die ein ganzer Take deckt, wenn `erkannt` seine Erkennung am Bereich ist (nil: keine, dann alle `n`).
    /// Mit Erkennung die Sätze mit mindestens `Zuordnen.sicherAb` % (bei „ganz“ alle). Die eine Stelle dieser Regel.
    static func gedeckteSaetze(_ erkannt: ErkannterTake?, n: Int) -> [Int] {
        guard let ek = erkannt, ek.ganz == false else { return Array(0..<n) }
        return Array(Set(ek.saetze.filter { $0.abdeckung >= Zuordnen.sicherAb && $0.satz < n }.map { $0.satz })).sorted()
    }

    /// Nennt der Vorschlag eines Prüf-Stücks diesen Bereich oder einen größeren darüber (`vorfahren`)? Die eine Stelle dieser Regel:
    /// `pruefungWartet` und die Prüfliste (DA09) rufen sie auf.
    static func nenntBereich(_ stueck: PruefStueck, bereich: Kennung, vorfahren: [Kennung]) -> Bool {
        stueck.vorschlag.contains(bereich) || stueck.vorschlag.contains { vorfahren.contains($0) }
    }

    /// „Satz 2 fehlt“, „Sätze 2, 3 fehlen“ (Nummern ab 1); nil, wenn nichts fehlt.
    public static func fehltText(_ saetze: [Int]) -> String? {
        guard !saetze.isEmpty else { return nil }
        let nummern = saetze.map { String($0 + 1) }.joined(separator: ", ")
        return saetze.count == 1 ? "Satz " + nummern + " fehlt" : "Sätze " + nummern + " fehlen"
    }
}
