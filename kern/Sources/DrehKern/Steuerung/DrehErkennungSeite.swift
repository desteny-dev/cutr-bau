import Foundation

// Auftrag DA12: die Erkennung im Dreh: ob es sie gibt, die Szene hinter einer Pille und der Stand im dynamischen Dreh.
// Die Timeline der Probe (`DrehTimelineStand`, gebaut in `ProbePlan`) und ihre Chips. Seit Auftrag FP zeigt die Film-Seite den Dreh;
// die Timeline-Regeln der alten Dreh-Seite (Schalter, Start aus der Pille, laufende Timeline, Beispiel-Timeline) sind weg.
// Die Regeln der Erkennung selbst stehen in `Erkennung`/`LaufendeErkennung` (DA03, DA04, DA18), die der Timeline in `GrosseTimeline` (DA08).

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
    public static let vorlaeufigWort = "vorläufig"

    /// Die Erkennung gibt es im Dreh mit einem iPhone; mit den gekoppelten Kameras (E07) dreht die Seite wie bisher.
    public static func erkennungMoeglich(mitKameras: Bool) -> Bool {
        !mitKameras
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
}
