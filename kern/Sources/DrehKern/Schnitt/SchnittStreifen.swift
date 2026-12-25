import Foundation

// Auftrag SN (Soll-Bilder `plan/soll_schnitt/schnitt_1` bis `schnitt_6`): der Film-Streifen im Schnitt und die Übersicht darüber. Lineal,
// Zeiger und Bewegung sind die des Drehs (`TimelineLage`, `TimelineAusschnitt`); der Zeiger ist frei, der ganze Film passt ins Bild.

extension TimelineLage {
    /// Vor dem Anfang und hinter dem Ende des Films (Soll-Bild 1).
    public static let streifenRand = 12.0
    /// Ist ein Stück gewählt, muss sein weißer Griff auch am Rand des Films ganz zu sehen sein.
    public static let streifenLuft = 22.0
    /// So nah geht die Ansicht mindestens heran, sobald man eine Kante anfasst (Punkte je Sekunde).
    public static let kantePunkte = 40.0
    /// Oberkante des Lineals; seine Striche enden 10 über den Bildern.
    static let streifenLineal = 6.0

    /// Zeit, Lineal, Streifen (`reihen[0]`) und Zeiger. `streifen` = Höhe der Bilder.
    public static func streifen(breite: Double, streifen: Double, schrift: Double = 1) -> TimelineLage {
        let oben = SchnittAufteilung.streifenAb
        let h = max(0, streifen)
        var lage = TimelineLage(breite: breite, hoehe: oben + h + 20, reihen: 1, mitPlan: false, schrift: schrift)
        lage.kapsel = TimelineBand(y: 4, hoehe: kapselHoehe)
        lage.lineal = TimelineBand(y: streifenLineal, hoehe: linealHoehe)
        lage.reihen = [TimelineBand(y: oben, hoehe: h)]
        lage.zeiger = TimelineBand(y: lage.kapsel.ende, hoehe: oben + h + 7 - lage.kapsel.ende)
        lage.striche = lage.zeiger
        lage.griffe = nil
        return lage
    }

    /// Der ganze Film, von Rand zu Rand: So geht der Schnitt auf.
    public func ganzerFilm(gesamtMs: Int) -> TimelineAusschnitt {
        TimelineAusschnitt(gesamtMs: gesamtMs, breitePt: breite, randVorPt: Self.streifenRand, randNachPt: Self.streifenRand,
                           groesstPunkte: SchnittMassstab.groesst)
    }
}

extension TimelineAusschnitt {
    /// Auftrag SN: Luft am Anfang und Ende auf genau `rand` stellen. War der ganze Film zu sehen, ist er es danach
    /// wieder; sonst bleibt, was zu sehen ist, soweit es geht.
    public func mitRand(_ rand: Double) -> TimelineAusschnitt {
        var neu = self
        neu.randVorPt = max(0, rand)
        neu.randNachPt = max(0, rand)
        let ganz = punkteJeSekunde <= minPunkte * 1.001
        neu.punkteJeSekunde = ganz ? neu.minPunkte : min(max(punkteJeSekunde, neu.minPunkte), neu.maxPunkte)
        neu.versatzPt = min(max(versatzPt, neu.minVersatzPt), neu.maxVersatzPt)
        return neu
    }

    /// Auftrag SN: Nah genug, um eine Kante genau zu ziehen; die Kante bleibt dabei unter dem Finger. Ist die Ansicht schon so nah,
    /// bleibt alles.
    public func heran(anMs ms: Double, mindestens punkte: Double = TimelineLage.kantePunkte) -> TimelineAusschnitt {
        guard punkteJeSekunde < punkte else { return self }
        var neu = self
        neu.punkteJeSekunde = min(punkte, max(maxPunkte, punkteJeSekunde))
        // Nicht geklemmt: Am Anfang und Ende des Films stünde die Kante sonst nicht mehr unter dem Finger.
        neu.versatzPt = ms / 1000 * neu.punkteJeSekunde - x(ms: ms)
        return neu
    }
}

/// Der schmale Balken über dem Streifen: der ganze Film in Kapitelfarben und ein weißer Rahmen um das, was der Streifen zeigt.
public struct SchnittUebersicht: Hashable, Sendable {
    public static let hoehe = 8.0
    /// Der Rahmen steht oben und unten so weit über, links und rechts so weit.
    static let rahmenHoch = 4.0
    static let rahmenBreit = 2.0
    /// Schmaler wird der Rahmen nie: Man muss ihn sehen und fassen können.
    static let rahmenMindestens = 14.0
    /// Lücke zwischen zwei Kapiteln.
    static let luecke = 2.0

    public let breite: Double
    public let gesamtMs: Int

    public init(breite: Double, gesamtMs: Int) {
        self.breite = max(0, breite)
        self.gesamtMs = max(0, gesamtMs)
    }

    private var punkteJeMs: Double { gesamtMs > 0 ? breite / Double(gesamtMs) : 0 }

    /// Ein Kapitel (y ab der Oberkante des Balkens).
    public func kapitel(_ k: SchnittAbschnittLage) -> BildRechteck {
        let von = Double(k.filmVonMs) * punkteJeMs
        let bis = Double(k.filmBisMs) * punkteJeMs
        let luft = k.filmBisMs < gesamtMs ? min(Self.luecke, (bis - von) / 2) : 0
        return BildRechteck(x: von, y: 0, breite: max(0, bis - von - luft), hoehe: Self.hoehe)
    }

    /// Der weiße Rahmen, nie weiter als der Balken.
    public func rahmen(_ a: TimelineAusschnitt) -> BildRechteck {
        let von = min(max(a.sichtbarVonMs, 0), Double(gesamtMs)) * punkteJeMs
        let bis = min(max(a.sichtbarBisMs, 0), Double(gesamtMs)) * punkteJeMs
        let b = min(max(bis - von + 2 * Self.rahmenBreit, Self.rahmenMindestens), breite + 2 * Self.rahmenBreit)
        let x = min(max((von + bis) / 2 - b / 2, -Self.rahmenBreit), breite + Self.rahmenBreit - b)
        return BildRechteck(x: x, y: -Self.rahmenHoch, breite: b, hoehe: Self.hoehe + 2 * Self.rahmenHoch)
    }

    /// Wer den Rahmen um `pt` zieht, schiebt den Streifen um dasselbe Stück Film.
    public func gezogen(_ a: TimelineAusschnitt, um pt: Double) -> TimelineAusschnitt {
        guard punkteJeMs > 0 else { return a }
        return a.gescrollt(um: pt / punkteJeMs / 1000 * a.punkteJeSekunde)
    }

    /// Ein Finger neben dem Rahmen: Der Rahmen rückt mit seiner Mitte dorthin.
    public func zu(_ a: TimelineAusschnitt, x: Double) -> TimelineAusschnitt {
        guard punkteJeMs > 0 else { return a }
        return a.haltend(ms: x / punkteJeMs, beiX: a.breitePt / 2, punkte: a.punkteJeSekunde)
    }

    public func trifftRahmen(_ a: TimelineAusschnitt, x: Double) -> Bool {
        let r = rahmen(a)
        let halb = max(r.breite, TimelineLage.tippBreite) / 2
        return abs(x - r.mitteX) <= halb
    }
}
