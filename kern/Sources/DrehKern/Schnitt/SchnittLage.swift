import Foundation

// Auftrag TL: die Timeline im Schnitt. Sie benutzt dasselbe Lineal, denselben Zeiger und dieselbe Bewegung wie der Dreh
// (`TimelineLage`, `TimelineAusschnitt`); nur steht der Zeiger hier fest in der Mitte, und der Film läuft darunter. Oben Zeit und Lineal,
// darunter die Bilder, darunter die Marken (Pausen, herausgenommene Stellen). Hier steht, wo was liegt und was ein Finger trifft.

extension TimelineLage {
    /// Höhe über den Bildern: Zeit am Zeiger und Lineal.
    public static let schnittOben = 38.0
    /// Höhe der Marken unter den Bildern (Tippfläche) und so hoch ist eine Marke zu sehen.
    public static let schnittMarken = 44.0
    public static let schnittMarke = 8.0

    /// So viel weiter als der Film läuft die Timeline, solange eine Kante gezogen wird (`mitLuft`); vorher hält die Kante an ihrer Grenze.
    public static let schnittLuft = 20_000.0

    /// So hoch ist die ganze Timeline im Schnitt, und so hoch werden darin die Bilder.
    public static func schnittHoehe(bildHoehe: Double) -> Double { schnittOben + bildHoehe + schnittMarken }
    public static func schnittBildHoehe(hoehe: Double) -> Double { hoehe - schnittOben - schnittMarken }

    /// Zeit, Lineal, Bilder und Zeiger im Schnitt; die Bilder sind `reihen[0]`.
    public static func schnitt(breite: Double, bildHoehe: Double, schrift: Double = 1) -> TimelineLage {
        TimelineLage(breite: breite, hoehe: schnittOben + bildHoehe + 16, reihen: 1, mitPlan: false, schrift: schrift)
    }
}

extension TimelineAusschnitt {
    /// Der Zeiger steht fest in der Mitte: Der Film lässt sich von seinem Anfang bis zu seinem Ende unter ihm durchschieben. Ganz
    /// herausgezoomt passt er zwischen die Ränder (`rand` Punkte an jeder Seite).
    public static func mitte(_ s: SchnittAusschnitt, filmMs: Int, breite: Double, rand: Double) -> TimelineAusschnitt {
        let ganz = minPunkteJeSekunde(gesamtMs: filmMs, breitePt: max(0, breite - 2 * rand))
        let a = TimelineAusschnitt(gesamtMs: filmMs, breitePt: breite, randVorPt: breite / 2, randNachPt: breite / 2,
                                   groesstPunkte: SchnittMassstab.groesst, ganzHoechstens: ganz)
        return a.haltend(ms: Double(s.zeigerMs), beiX: breite / 2, punkte: s.massstab.punkteJeSekunde)
    }

    /// Die Stelle unter der Mitte, nie außerhalb des Films (auch wenn die Timeline am Ende federt).
    public var mitteMs: Double { min(max(ms(beiX: breitePt / 2), 0), Double(gesamtMs)) }

    /// Steht die Ansicht schon so: diese Stelle unter der Mitte, dieser Maßstab?
    public func steht(_ s: SchnittAusschnitt) -> Bool {
        abs(mitteMs - Double(s.zeigerMs)) < 1 && abs(punkteJeSekunde - s.massstab.punkteJeSekunde) < 0.001
    }

    /// Solange eine Kante gezogen wird, darf die Timeline weiter laufen als der Film: Das Stück kann ja länger werden.
    public func mitLuft(_ pt: Double) -> TimelineAusschnitt {
        var neu = self
        neu.randVorPt += max(0, pt)
        neu.randNachPt += max(0, pt)
        return neu
    }
}

/// Was ein Tipp im Schnitt trifft.
public enum SchnittTipp: Hashable, Sendable {
    case waehlen(SchnittAuswahl)
    case zurueckholen(SchnittStelle)
    /// Das Lineal: dorthin springen.
    case stelle(ms: Int)
    /// Ein Griff: nur antippen ändert nichts.
    case griff
    /// Nichts getroffen: hebt die Wahl auf.
    case leer
}

/// Was unter dem Finger liegt, für genau diesen Ausschnitt.
public struct SchnittFinger: Sendable {
    public let ansicht: SchnittAnsicht
    public let lage: TimelineLage
    public let ausschnitt: TimelineAusschnitt
    /// Die Zonen der Bild-Zeile (Auftrag WG).
    public let zonen: SchnittTreffer

    /// `gewaehlt`: Dieses Stück trägt die Griffe.
    public init(ansicht: SchnittAnsicht, lage: TimelineLage, ausschnitt: TimelineAusschnitt, gewaehlt: Kennung?) {
        self.ansicht = ansicht
        self.lage = lage
        self.ausschnitt = ausschnitt
        let stuecke = ansicht.stuecke.map { s -> ClosedRange<Double> in
            let von = ausschnitt.x(ms: Double(s.filmVonMs))
            return von...max(von, ausschnitt.x(ms: Double(s.filmBisMs)))
        }
        zonen = SchnittTreffer(
            stuecke: stuecke, naehte: ansicht.naehte.map { ausschnitt.x(ms: Double($0.filmMs)) },
            gewaehlt: gewaehlt.flatMap { teil in ansicht.stuecke.firstIndex { $0.teilId == teil } })
    }

    private var bilder: TimelineBand { lage.reihen[0] }

    /// Die Fläche einer Zone, soweit sie zu sehen ist; nil = nicht im Bild.
    public func flaeche(_ ziel: SchnittTrefferZiel) -> BildRechteck? {
        guard let z = zonen.zone(ziel) else { return nil }
        let von = max(z.von, 0)
        let bis = min(z.bis, lage.breite)
        guard bis - von >= 1 else { return nil }
        return BildRechteck(x: von, y: bilder.y, breite: bis - von, hoehe: bilder.hoehe)
    }

    /// So breit ist eine Pause zu sehen, ab ihrer Stelle: fällt sie heraus, nur ein kurzer Strich um die Stelle.
    public static func marke(_ p: SchnittPause, _ a: TimelineAusschnitt) -> (x: Double, breite: Double) {
        let x = a.x(ms: Double(p.filmMs))
        let kurz = TimelineLage.schnittMarke
        return p.raus ? (x - kurz / 2, kurz) : (x, max(a.breite(vonMs: 0, bisMs: p.dauerMs), kurz))
    }

    /// Die Tippfläche einer Marke, mindestens 44 breit.
    public func flaeche(_ p: SchnittPause) -> BildRechteck {
        let m = Self.marke(p, ausschnitt)
        return markenFlaeche(m.x, m.breite)
    }

    public func flaeche(_ s: SchnittStelle) -> BildRechteck {
        markenFlaeche(ausschnitt.x(ms: Double(s.filmMs)), 0)
    }

    private func markenFlaeche(_ x: Double, _ breite: Double) -> BildRechteck {
        let b = max(breite, TimelineLage.tippBreite)
        return BildRechteck(x: x + breite / 2 - b / 2, y: bilder.ende, breite: b, hoehe: TimelineLage.schnittMarken)
    }

    /// Welche Kante des gewählten Stücks ein Finger hier anfasst; nil = keine, dann schiebt er.
    public func kante(x: Double, y: Double) -> RandSeite? {
        guard y >= bilder.y, y <= bilder.ende, case .griff(let seite)? = zonen.ziel(bei: x) else { return nil }
        return seite
    }

    /// „Stelle raus“: welchen der zwei Griffe ein Finger hier anfasst; liegen beide nah, zählt der nähere.
    public func rausGriff(x: Double, y: Double, vonMs: Int, bisMs: Int) -> RandSeite? {
        guard y >= bilder.y, y <= bilder.ende else { return nil }
        let von = abs(ausschnitt.x(ms: Double(vonMs)) - x)
        let bis = abs(ausschnitt.x(ms: Double(bisMs)) - x)
        guard min(von, bis) <= TimelineLage.tippBreite / 2 else { return nil }
        if von == bis { return x < ausschnitt.x(ms: Double(vonMs)) ? .anfang : .ende }
        return von < bis ? .anfang : .ende
    }

    /// Was ein Tipp trifft: oben das Lineal, in der Mitte Stück oder Schnittstelle, unten die nächste Marke.
    public func tipp(x: Double, y: Double) -> SchnittTipp {
        if y < bilder.y {
            let ms = ausschnitt.ms(beiX: x)
            return ms >= 0 && ms <= Double(ausschnitt.gesamtMs) ? .stelle(ms: Int(ms.rounded())) : .leer
        }
        if y <= bilder.ende {
            switch zonen.ziel(bei: x) {
            case .stueck(let stelle)?: return .waehlen(.stueck(ansicht.stuecke[stelle].teilId))
            case .naht(let stelle)?: return .waehlen(.schnittstelle(ansicht.naehte[stelle].teilId))
            case .griff?: return .griff
            case nil: return .leer
            }
        }
        var naechste: (weg: Double, tipp: SchnittTipp)?
        func pruefe(_ f: BildRechteck, _ tipp: SchnittTipp) {
            guard x >= f.x, x <= f.x + f.breite else { return }
            let weg = abs(f.x + f.breite / 2 - x)
            if weg < naechste?.weg ?? .infinity { naechste = (weg, tipp) }
        }
        for p in ansicht.pausen { pruefe(flaeche(p), .waehlen(.pause(teil: p.teilId, drehVonMs: p.drehVonMs))) }
        for s in ansicht.stellen where !s.gestrichelt { pruefe(flaeche(s), .zurueckholen(s)) }
        return naechste?.tipp ?? .leer
    }
}
