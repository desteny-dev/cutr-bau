import Foundation

// Auftrag DA08 (Konzept DA 4.8, 2.10): die Rechnung der großen Timeline. Die Seite zeichnet nur, was hier steht.
//
// Vier Teile, jeder mit seinen Tests in `DA08Tests`:
// 1. `GrosseTimeline`: die Pillen in drei Reihen (Kapitel, Szene, Abschnitt) auf einer Achse in ms. Gedreht = echte Breite (Ist),
//    offen = geplante Breite (Soll), dazu die Soll-Marke, die Take-Zahl, der Stand und die Farbstufe (D10, Farbfamilie).
// 2. `TimelineAusschnitt`: Zoom um einen Punkt, Scroll-Grenzen, „dieser Bereich füllt die Breite“, in pt.
// 3. `PillenInhalt`: was bei welcher Breite auf einer Pille steht (nichts, Nummer, Name, Name mit Take-Zahl).
// 4. `TimelineMitlauf`: beim Dreh läuft die Timeline mit; wer sie anfasst, schaut nur; nach 3 s ohne Berührung springt sie zurück.
//
// Die alte Rechnung (`AufnahmeTimelineBau`, `AufnahmeZoom` mit den Stufen 1·2·4) bleibt unverändert: Die Seite ruft sie noch auf.
// Umgestellt wird mit der Seite (DA12); dann entfällt sie.

// MARK: - Maße

public enum TimelineMass {
    /// Am weitesten herangezoomt: 1 Sekunde = 60 Punkte (Konzept 4.8).
    public static let punkteJeSekundeMax = 60.0
    /// So lange nach der letzten Berührung schaut man nur; danach springt die Timeline wieder mit (Konzept 4.8).
    public static let mitlaufPauseMs = 3000
    /// Beim Mitlaufen steht der Zeiger in der Mitte der Breite (0…1).
    public static let mitlaufZeigerAnteil = 0.5
    /// Breite eines Zeichens der Pillen-Schrift in pt (13 pt, Mittel über Buchstaben und Ziffern). Der Kern misst keinen Text;
    /// die Schätzung ist etwas großzügig, damit ein Name nie abgeschnitten wird.
    public static let zeichenPt = 7.5
    /// Innenrand einer Pille links und rechts zusammen, in pt.
    public static let pillenRandPt = 12.0
}

// MARK: - Pillen und Reihen

/// Eine Pille der großen Timeline: ein Kapitel, eine Szene oder ein Abschnitt auf der Achse.
public struct GrossePille: Hashable, Sendable {
    public var ebene: PlanEbene
    /// Kapitel: `Abschnitt.id`; Szene: `Teil.id`; Abschnitt: `TeilAbschnitt.id` (wie `KnotenLage.id`).
    public var id: Kennung
    /// Der Name (eingegeben oder „Szene 2“) und die Nummer in der Ebene („2“), beides aus `PlanGliederung`.
    public var name: String
    public var nummer: String
    /// Ton 1–5 des Kapitels.
    public var farbe: Int
    /// Wie viel Farbe die Füllung trägt (D10, Farbfamilie: kräftig → zart); Rand und Punkt der Fassung „Familie“ sind aus.
    public var stil: EbenenStil
    /// Rand der Pille: offen, in Arbeit, fertig (`KnotenLage.stand`).
    public var stand: AufnahmeStellenStand
    /// Stelle auf der Achse in ms; die Breite ist die Summe der kleinsten Bereiche darunter (gedreht: Ist, offen: Soll).
    public var vonMs: Int
    public var bisMs: Int
    /// Wo der Bereich laut Plan enden sollte: sein Anfang auf der Achse plus das Soll seiner kleinsten Bereiche. Liegt die Marke
    /// vor dem Ende, ist der Bereich länger als geplant; dahinter, kürzer.
    public var sollEndeMs: Int
    public var sollMs: Int
    public var istMs: Int
    public var abweichungMs: Int
    /// „+1:00“, „−1:00“, „± 0“ (`DauerText.abweichung`).
    public var abweichungText: String
    /// Es ist etwas gedreht (die Breite ist echt, nicht geplant).
    public var gedreht: Bool
    /// Wie oft der Bereich gedreht wurde: bei einem kleinsten Bereich seine Takes, bei einem größeren die Anläufe am Stück
    /// (`GeltendeTakes.gruppen`, Konzept 2.4).
    public var takes: Int
    /// Die kleinsten Bereiche darunter (bei einem kleinsten Bereich er selbst), in Reihenfolge des Plans.
    public var bereiche: [Kennung]

    public var breiteMs: Int { bisMs - vonMs }

    /// Die Soll-Marke ist nur da, wo sie vom Ende abweicht: ab einer halben Sekunde (`DauerText.abweichung` zeigt dann nicht „± 0“).
    public var zeigtSollMarke: Bool { abs(sollEndeMs - bisMs) >= 500 }

    /// Was auf der Pille steht, wenn sie `breitePt` breit ist.
    public func inhalt(breitePt: Double) -> PillenInhalt {
        PillenInhalt.fuer(breitePt: breitePt, nummer: nummer, name: name, takes: takes)
    }
}

/// Eine Reihe der großen Timeline: alle Pillen einer Ebene, ohne Lücke hintereinander (Abschnitte nur, wo es sie gibt).
public struct GrosseReihe: Hashable, Sendable {
    public var ebene: PlanEbene
    public var pillen: [GrossePille]

    /// Die Pillen, die ganz oder zum Teil im Ausschnitt liegen.
    public func sichtbar(in ausschnitt: TimelineAusschnitt) -> [GrossePille] {
        let von = ausschnitt.sichtbarVonMs
        let bis = ausschnitt.sichtbarBisMs
        return pillen.filter { Double($0.bisMs) > von && Double($0.vonMs) < bis }
    }
}

/// Ein Take, der gerade aufgenommen wird: Er läuft in diesem kleinsten Bereich schon so lange.
public struct MitlaufTake: Hashable, Sendable {
    public var bereichId: Kennung
    public var dauerMs: Int

    public init(bereichId: Kennung, dauerMs: Int) {
        self.bereichId = bereichId
        self.dauerMs = max(0, dauerMs)
    }
}

/// Die große Timeline als Rechnung: Reihen mit Pillen auf einer Achse in ms.
public struct GrosseTimeline: Hashable, Sendable {
    /// Kapitel, Szene und, wo es sie gibt, Abschnitt. Eine Ebene ohne Pillen (kein Abschnitt im ganzen Plan) fehlt.
    public var reihen: [GrosseReihe]
    /// Länge der Achse: die Summe aller kleinsten Bereiche (gedreht: Ist, offen: Soll; ein laufender Take verlängert sie, wenn er
    /// länger ist als das, was dort schon galt).
    public var gesamtMs: Int
    /// Dasselbe nur nach Plan.
    public var sollGesamtMs: Int
    /// Anfang jedes kleinsten Bereichs auf der Achse (und sein Ende) für Zeiger und „wer ist aktiv“.
    var blattStellen: [(id: Kennung, vonMs: Int, bisMs: Int)]

    public static func == (a: GrosseTimeline, b: GrosseTimeline) -> Bool {
        a.reihen == b.reihen && a.gesamtMs == b.gesamtMs && a.sollGesamtMs == b.sollGesamtMs
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(reihen)
        hasher.combine(gesamtMs)
        hasher.combine(sollGesamtMs)
    }

    /// Alle Pillen, Reihe für Reihe.
    public var pillen: [GrossePille] { reihen.flatMap { $0.pillen } }

    public func pille(_ id: Kennung) -> GrossePille? { pillen.first { $0.id == id } }

    /// Der kleinste Bereich an einer Stelle der Achse: der letzte, der nicht nach ihr beginnt (davor: der erste); nil ohne Bereiche.
    public func bereichAm(ms: Int) -> Kennung? {
        (blattStellen.last { $0.vonMs <= ms } ?? blattStellen.first)?.id
    }

    /// Die Pillen, in denen die Stelle liegt: der kleinste Bereich dort und alles, was ihn enthält (Weißer Rand der Pille).
    public func aktiv(bei ms: Int) -> Set<Kennung> {
        guard let blatt = bereichAm(ms: ms) else { return [] }
        return Set(pillen.filter { $0.bereiche.contains(blatt) }.map { $0.id })
    }

    /// Die Stelle des Zeigers, solange aufgenommen wird: am Ende dessen, was der laufende Take bisher gedreht hat, im Bereich,
    /// in dem er läuft. nil, wenn es den Bereich nicht gibt.
    public func zeigerMs(laufend: MitlaufTake) -> Int? {
        guard let stelle = blattStellen.first(where: { $0.id == laufend.bereichId }) else { return nil }
        return min(stelle.bisMs, stelle.vonMs + laufend.dauerMs)
    }

    /// Die Timeline eines Videos.
    /// - Parameters:
    ///   - drehs: alle Drehs des Videos (wie bei `GeltendeTakes.uebersicht`).
    ///   - laufend: der Take, der gerade aufgenommen wird; er verbreitert seinen Bereich, wenn er länger ist als das Ist dort.
    public static func bauen(
        plan: Plan, tempo: Int?, drehs: [DrehMitEreignissen], laufend: MitlaufTake? = nil
    ) -> GrosseTimeline {
        let uebersicht = GeltendeTakes.uebersicht(plan: plan, tempo: tempo, drehs: drehs)
        let baum = GeltendeTakes.Baum(plan: plan, tempo: tempo)
        let alleTakes = TakeAbleitung.takes(drehs)
        let rang = GeltendeTakes.rangDerDrehs(drehs)
        return bauen(plan: plan, tempo: tempo, uebersicht: uebersicht, laufend: laufend) { id in
            GeltendeTakes.gruppen(baum: baum, takes: alleTakes, rang: rang, bereichId: id).count
        }
    }

    /// Wie `bauen(plan:tempo:drehs:laufend:)`, aus einer fertigen Übersicht (`takeZahl` liefert die Zahl der Takes je Bereich).
    static func bauen(
        plan: Plan, tempo: Int?, uebersicht: BereichsUebersicht, laufend: MitlaufTake?, takeZahl: (Kennung) -> Int
    ) -> GrosseTimeline {
        // Die kleinsten Bereiche der Reihe nach auf die Achse legen.
        var stellen: [(id: Kennung, vonMs: Int, bisMs: Int, sollMs: Int)] = []
        var ort = 0
        for b in uebersicht.bereiche {
            var breite = max(0, b.istMs)
            if let laufend, laufend.bereichId == b.bereichId { breite = max(breite, laufend.dauerMs) }
            stellen.append((id: b.bereichId, vonMs: ort, bisMs: ort + breite, sollMs: b.sollMs))
            ort += breite
        }
        var stelleJe: [Kennung: Int] = [:]
        for (i, s) in stellen.enumerated() where stelleJe[s.id] == nil { stelleJe[s.id] = i }

        func pille(_ ebene: PlanEbene, _ id: Kennung, name: String, nummer: Int, farbe: Int) -> GrossePille? {
            guard let lage = uebersicht.knoten(id) else { return nil }
            let teil = lage.bereiche.compactMap { stelleJe[$0] }
            guard let erste = teil.min(), let letzte = teil.max() else { return nil }
            let von = stellen[erste].vonMs
            let bis = stellen[letzte].bisMs
            let soll = teil.reduce(0) { $0 + stellen[$1].sollMs }
            return GrossePille(
                ebene: ebene, id: id, name: name, nummer: String(nummer), farbe: farbe,
                stil: EbenenFarbe.stil(ebene, fassung: EbenenFarbe.gewaehlt), stand: lage.stand, vonMs: von, bisMs: bis,
                sollEndeMs: von + soll, sollMs: lage.sollMs, istMs: lage.istMs, abweichungMs: lage.abweichungMs,
                abweichungText: lage.abweichungText, gedreht: lage.gedrehtMs > 0, takes: takeZahl(id), bereiche: lage.bereiche)
        }

        // Die Knoten in der Reihenfolge und mit den Ausnahmen, die `GeltendeTakes` selbst benutzt: ein Abschnitt zählt nur, wenn alle
        // gültigen Abschnitte der Szene eine Zeit im Plan haben.
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: tempo)
        var kapitelReihe: [GrossePille] = []
        var szenenReihe: [GrossePille] = []
        var abschnittReihe: [GrossePille] = []
        for (k, kapitel) in plan.abschnitte.enumerated() where gliederung.kapitel.indices.contains(k) {
            let kn = gliederung.kapitel[k]
            if let p = pille(.kapitel, kapitel.id, name: kn.kapitel.name, nummer: kn.kapitel.nummer, farbe: kn.kapitel.farbe) {
                kapitelReihe.append(p)
            }
            for (s, szene) in kapitel.teile.enumerated() where kn.szenen.indices.contains(s) {
                let sn = kn.szenen[s]
                if let p = pille(.szene, szene.id, name: sn.szene.name, nummer: sn.szene.nummer, farbe: sn.szene.farbe) {
                    szenenReihe.append(p)
                }
                let abschnitte = PlanGliederung.gueltigeAbschnitteOderLeer(szene, erwartet: sn.abschnitte.count)
                for (a, abschnitt) in abschnitte.enumerated() {
                    let knoten = sn.abschnitte[a]
                    if let p = pille(.abschnitt, abschnitt.id, name: knoten.name, nummer: knoten.nummer, farbe: knoten.farbe) {
                        abschnittReihe.append(p)
                    }
                }
            }
        }
        var reihen: [GrosseReihe] = []
        for (ebene, liste) in [(PlanEbene.kapitel, kapitelReihe), (.szene, szenenReihe), (.abschnitt, abschnittReihe)] where !liste.isEmpty {
            reihen.append(GrosseReihe(ebene: ebene, pillen: liste))
        }
        return GrosseTimeline(
            reihen: reihen, gesamtMs: ort, sollGesamtMs: stellen.reduce(0) { $0 + $1.sollMs },
            blattStellen: stellen.map { (id: $0.id, vonMs: $0.vonMs, bisMs: $0.bisMs) })
    }
}

extension PlanGliederung {
    /// Die gültigen Abschnitte einer Szene, aber nur wenn ihre Zahl zu den Knoten der Gliederung passt (sonst ist die Szene ein
    /// kleinster Bereich ohne Abschnitte, wie in `GeltendeTakes.Baum`).
    static func gueltigeAbschnitteOderLeer(_ szene: Teil, erwartet: Int) -> [TeilAbschnitt] {
        let liste = gueltigeAbschnitte(von: szene)
        return liste.isEmpty || liste.count != erwartet ? [] : liste
    }
}

// MARK: - Ausschnitt: Zoom, Scrollen

/// Was von der Achse zu sehen ist: wie groß (Punkte je Sekunde) und wie weit nach links gescrollt. Alle Rechnungen in pt und ms;
/// die Seite reicht Breite, Fingerstellen und Wischwege durch und zeichnet das Ergebnis.
public struct TimelineAusschnitt: Hashable, Sendable {
    /// Länge der Achse in ms.
    public var gesamtMs: Int
    /// Sichtbare Breite in pt.
    public var breitePt: Double
    public var punkteJeSekunde: Double
    /// Wie weit der Inhalt nach links geschoben ist (pt), 0 = Anfang.
    public var versatzPt: Double
    /// Auftrag TL: Luft vor dem Anfang und hinter dem Ende (pt): die weichen Ränder, ohne Plan rechts auch das nächste leere Stück.
    public var randVorPt: Double = 0
    public var randNachPt: Double = 0
    /// Auftrag TL: bis hierher lässt sich heranzoomen (Punkte je Sekunde).
    public var groesstPunkte: Double = TimelineMass.punkteJeSekundeMax
    /// Auftrag TL: Ein kurzer Film wird im Ganzen nicht breiter als so gezeigt (Punkte je Sekunde); nil = er füllt die Breite.
    public var ganzHoechstens: Double?

    /// Ganz herausgezoomt: das ganze Video passt in die Breite (Konzept 4.8). Bei einer leeren Achse: nichts zu sehen, größte Stufe.
    public static func minPunkteJeSekunde(gesamtMs: Int, breitePt: Double) -> Double {
        guard gesamtMs > 0, breitePt > 0 else { return TimelineMass.punkteJeSekundeMax }
        return breitePt / (Double(gesamtMs) / 1000)
    }

    /// Am weitesten herangezoomt: 60 Punkte je Sekunde. Ist ein Video so kurz, dass es schon bei „passt“ mehr Punkte je Sekunde hat,
    /// gibt es nichts zu zoomen: beide Grenzen sind dann gleich.
    public static func maxPunkteJeSekunde(gesamtMs: Int, breitePt: Double) -> Double {
        max(TimelineMass.punkteJeSekundeMax, minPunkteJeSekunde(gesamtMs: gesamtMs, breitePt: breitePt))
    }

    /// Das ganze Video in der Breite, am Anfang.
    public init(gesamtMs: Int, breitePt: Double) {
        self.gesamtMs = max(0, gesamtMs)
        self.breitePt = max(0, breitePt)
        self.punkteJeSekunde = Self.minPunkteJeSekunde(gesamtMs: self.gesamtMs, breitePt: self.breitePt)
        self.versatzPt = 0
    }

    /// Auftrag TL: mit Luft an den Rändern, eigener größter Stufe und einem Deckel für kurze Filme; steht am Anfang, der ganze Film ist
    /// zu sehen.
    public init(gesamtMs: Int, breitePt: Double, randVorPt: Double, randNachPt: Double, groesstPunkte: Double,
                ganzHoechstens: Double? = nil) {
        self.init(gesamtMs: gesamtMs, breitePt: breitePt)
        self.randVorPt = max(0, randVorPt)
        self.randNachPt = max(0, randNachPt)
        self.groesstPunkte = groesstPunkte
        self.ganzHoechstens = ganzHoechstens
        punkteJeSekunde = minPunkte
        versatzPt = minVersatzPt
    }

    public var minPunkte: Double {
        let ganz = Self.minPunkteJeSekunde(gesamtMs: gesamtMs, breitePt: max(0, breitePt - randVorPt - randNachPt))
        return ganzHoechstens.map { min(ganz, $0) } ?? ganz
    }
    public var maxPunkte: Double { max(groesstPunkte, minPunkte) }

    /// Länge der Achse in pt bei diesem Zoom.
    public var inhaltPt: Double { Double(gesamtMs) / 1000 * punkteJeSekunde }
    /// Der Versatz ganz am Anfang (0 ohne Rand).
    public var minVersatzPt: Double { -randVorPt }
    /// Wie weit man höchstens scrollen kann (der Anfang, wenn alles passt).
    public var maxVersatzPt: Double { max(minVersatzPt, inhaltPt + randNachPt - breitePt) }

    /// Die Stelle (ms) unter einem x in pt der sichtbaren Breite.
    public func ms(beiX x: Double) -> Double {
        guard punkteJeSekunde > 0 else { return 0 }
        return (versatzPt + x) / punkteJeSekunde * 1000
    }

    /// Das x (pt der sichtbaren Breite) einer Stelle in ms; kann außerhalb 0…Breite liegen.
    public func x(ms: Double) -> Double { ms / 1000 * punkteJeSekunde - versatzPt }

    public var sichtbarVonMs: Double { ms(beiX: 0) }
    public var sichtbarBisMs: Double { ms(beiX: breitePt) }

    /// Wie breit ein Stück in pt ist.
    public func breite(vonMs: Int, bisMs: Int) -> Double { Double(bisMs - vonMs) / 1000 * punkteJeSekunde }

    private func geklemmt(zoom: Double, versatz: Double) -> TimelineAusschnitt {
        var neu = self
        neu.punkteJeSekunde = min(max(zoom, minPunkte), maxPunkte)
        neu.versatzPt = min(max(versatz, neu.minVersatzPt), neu.maxVersatzPt)
        return neu
    }

    /// Wischen: um `pt` nach links (positiv) oder rechts (negativ) schauen, nie über den Anfang oder das Ende hinaus.
    public func gescrollt(um pt: Double) -> TimelineAusschnitt {
        geklemmt(zoom: punkteJeSekunde, versatz: versatzPt + pt)
    }

    /// Zwei Finger: Die Stelle unter `fokusPt` bleibt stehen, solange die Grenzen es zulassen. `faktor` > 1 zieht auf (größer).
    public func gezoomt(faktor: Double, fokusPt: Double) -> TimelineAusschnitt {
        guard faktor > 0, faktor.isFinite else { return self }
        return gezoomt(auf: punkteJeSekunde * faktor, fokusPt: fokusPt)
    }

    /// Wie `gezoomt(faktor:fokusPt:)`, mit dem Ziel in Punkten je Sekunde (wird auf die Grenzen geklemmt).
    public func gezoomt(auf punkte: Double, fokusPt: Double) -> TimelineAusschnitt {
        guard punkteJeSekunde > 0, punkte.isFinite else { return self }
        let fokus = min(max(fokusPt, 0), breitePt)
        return haltend(ms: ms(beiX: fokus), beiX: fokus, punkte: punkte)
    }

    /// Auftrag TL: Diese Stelle des Films steht unter diesem x, mit diesem Zoom (beides geklemmt). So bleibt beim Vergrößern die Stelle
    /// zwischen den Fingern unter den Fingern, auch wenn die Finger dabei wandern.
    public func haltend(ms: Double, beiX x: Double, punkte: Double) -> TimelineAusschnitt {
        guard ms.isFinite, x.isFinite, punkte.isFinite else { return self }
        let ziel = min(max(punkte, minPunkte), maxPunkte)
        return geklemmt(zoom: ziel, versatz: ms / 1000 * ziel - x)
    }

    /// Auftrag TL: Diese Spanne ist ganz zu sehen, mit `luftPt` Luft links und rechts: Ist sie es schon, bleibt alles; sonst rückt die
    /// Ansicht so wenig wie nötig. Passt sie bei diesem Zoom nicht in die Breite, steht ihr Anfang links.
    public func gerueckt(zuVonMs von: Int, bisMs bis: Int, luftPt: Double) -> TimelineAusschnitt {
        let links = x(ms: Double(von))
        let rechts = x(ms: Double(bis))
        let platz = breitePt - 2 * luftPt
        if rechts - links > platz || links < luftPt { return gescrollt(um: links - luftPt) }
        if rechts > breitePt - luftPt { return gescrollt(um: rechts - (breitePt - luftPt)) }
        return self
    }

    /// Auftrag TL: Mitlaufen. In der linken Hälfte wandert der Zeiger frei; ab der Mitte wandert der Film unter ihm. Verlässt er links
    /// das Bild (Rücksprung), steht er danach in der Mitte.
    public func mitlaufend(zeigerMs: Double) -> TimelineAusschnitt {
        let stelle = x(ms: zeigerMs)
        guard stelle > breitePt / 2 || stelle < 0 else { return self }
        return haltend(ms: zeigerMs, beiX: breitePt / 2, punkte: punkteJeSekunde)
    }

    /// Auftrag TL: ein Schritt auf dem Weg zu einem anderen Ausschnitt (`anteil` 0…1): Beide Ränder wandern gleichmäßig, darum bleibt
    /// der Blick auf der Stelle, auch wenn sich der Zoom dabei ändert.
    public func unterwegs(zu ziel: TimelineAusschnitt, anteil: Double) -> TimelineAusschnitt {
        let a = min(max(anteil, 0), 1)
        guard a < 1, breitePt > 0, punkteJeSekunde > 0, ziel.punkteJeSekunde > 0 else { return ziel }
        let von = sichtbarVonMs + (ziel.sichtbarVonMs - sichtbarVonMs) * a
        let bis = sichtbarBisMs + (ziel.sichtbarBisMs - sichtbarBisMs) * a
        guard bis > von else { return ziel }
        var neu = ziel
        neu.punkteJeSekunde = breitePt / (bis - von) * 1000
        neu.versatzPt = von / 1000 * neu.punkteJeSekunde
        return neu
    }

    /// Doppeltipp auf eine Pille: Dieser Bereich füllt die Breite. Ist er so kurz, dass der größte Zoom nicht reicht, steht er in der
    /// Mitte. Ein Bereich ohne Länge ändert nichts.
    public func gefuellt(vonMs: Int, bisMs: Int) -> TimelineAusschnitt {
        let dauer = Double(bisMs - vonMs) / 1000
        guard dauer > 0, breitePt > 0 else { return self }
        let ziel = min(max(breitePt / dauer, minPunkte), maxPunkte)
        let rest = breitePt - dauer * ziel
        return geklemmt(zoom: ziel, versatz: Double(vonMs) / 1000 * ziel - rest / 2)
    }

    /// Eine Stelle in `anteil` (0…1) der Breite zeigen, soweit die Grenzen es zulassen (Mitlaufen).
    public func zeigend(ms: Int, anteil: Double) -> TimelineAusschnitt {
        let a = min(max(anteil, 0), 1)
        return geklemmt(zoom: punkteJeSekunde, versatz: Double(ms) / 1000 * punkteJeSekunde - a * breitePt)
    }

    /// Dieselbe Ansicht, wenn sich die Achse oder die Breite ändert (ein Take wächst, das Gerät dreht sich): der Zoom bleibt,
    /// soweit er noch erlaubt ist, der Versatz wird geklemmt. Wer ganz herausgezoomt war, bleibt es.
    public func angepasst(gesamtMs neu: Int, breitePt neueBreite: Double) -> TimelineAusschnitt {
        var ziel = TimelineAusschnitt(gesamtMs: neu, breitePt: neueBreite, randVorPt: randVorPt, randNachPt: randNachPt,
                                      groesstPunkte: groesstPunkte, ganzHoechstens: ganzHoechstens)
        let warGanz = abs(punkteJeSekunde - minPunkte) < 1e-9
        if !warGanz { ziel.punkteJeSekunde = min(max(punkteJeSekunde, ziel.minPunkte), ziel.maxPunkte) }
        ziel.versatzPt = min(max(versatzPt, ziel.minVersatzPt), ziel.maxVersatzPt)
        return ziel
    }
}

// MARK: - Was auf der Pille steht

/// Was eine Pille zeigt: Im Kleinen nur ihre Nummer, im Großen den Namen und die Take-Zahl (Konzept 4.8).
public enum PillenInhalt: Hashable, Sendable {
    /// So schmal, dass nichts lesbar wäre: nur die Füllung.
    case leer
    case nummer(String)
    case name(String)
    /// Name und Take-Zahl (ab einem Take).
    case nameMitTakes(String, Int)

    /// Von wenig zu viel: leer 0, Nummer 1, Name 2, Name mit Take-Zahl 3. Mit mehr Breite wird es nie weniger.
    public var stufe: Int {
        switch self {
        case .leer: return 0
        case .nummer: return 1
        case .name: return 2
        case .nameMitTakes: return 3
        }
    }

    /// Wie breit ein Text in pt mindestens sein muss.
    public static func brauchtPt(zeichen: Int) -> Double {
        Double(zeichen) * TimelineMass.zeichenPt + TimelineMass.pillenRandPt
    }

    /// Was bei dieser Breite auf der Pille steht: das Meiste, was hineinpasst. Die Take-Zahl steht ab einem Take, im Abstand
    /// von einem Zeichen hinter dem Namen.
    public static func fuer(breitePt: Double, nummer: String, name: String, takes: Int) -> PillenInhalt {
        if takes > 0 {
            let zahl = String(takes).count
            if breitePt >= brauchtPt(zeichen: name.count + 1 + zahl) { return .nameMitTakes(name, takes) }
        }
        if !name.isEmpty, breitePt >= brauchtPt(zeichen: name.count) { return .name(name) }
        if !nummer.isEmpty, breitePt >= brauchtPt(zeichen: nummer.count) { return .nummer(nummer) }
        return .leer
    }
}

// MARK: - Mitlaufen

/// Beim Dreh läuft die große Timeline mit. Zieht man währenddessen, schaut man nur; 3 s nach der letzten Berührung springt sie
/// wieder mit (Konzept 4.8). Die Zeit kommt immer von außen (`jetztMs`, Uhr der Seite), nie aus dem Kern.
public struct TimelineMitlauf: Hashable, Sendable {
    /// Ein Finger liegt auf der Timeline.
    public private(set) var beruehrt = false
    /// Wann die letzte Berührung endete; nil = seit dem Start keine.
    public private(set) var zuletztMs: Int?

    public init() {}

    public mutating func beruehrungBeginnt() {
        beruehrt = true
    }

    public mutating func beruehrungEndet(jetztMs: Int) {
        beruehrt = false
        zuletztMs = jetztMs
    }

    /// Ein neuer Dreh beginnt: es läuft sofort mit.
    public mutating func zuruecksetzen() {
        beruehrt = false
        zuletztMs = nil
    }

    /// Die Timeline läuft mit: Es wird aufgenommen, kein Finger liegt auf ihr, und die letzte Berührung ist mindestens 3 s her.
    public func folgt(jetztMs: Int, aufnahmeLaeuft: Bool) -> Bool {
        guard aufnahmeLaeuft, !beruehrt else { return false }
        guard let zuletztMs else { return true }
        return jetztMs - zuletztMs >= TimelineMass.mitlaufPauseMs
    }

    /// Der Ausschnitt, den die Seite zeigt: beim Mitlaufen mit dem Zeiger in der Mitte, sonst unverändert (der Nutzer bestimmt ihn).
    public func ausschnitt(
        _ ausschnitt: TimelineAusschnitt, zeigerMs: Int?, jetztMs: Int, aufnahmeLaeuft: Bool
    ) -> TimelineAusschnitt {
        guard let zeigerMs, folgt(jetztMs: jetztMs, aufnahmeLaeuft: aufnahmeLaeuft) else { return ausschnitt }
        return ausschnitt.zeigend(ms: zeigerMs, anteil: TimelineMass.mitlaufZeigerAnteil)
    }
}
