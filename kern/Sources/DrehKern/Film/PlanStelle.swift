import Foundation

// Auftrag FS1: Wo eine Kennung der Film-Seite (Kapitel, Szene, Abschnitt oder kleinster Bereich) im Plan steht. Info-Zone und Titelkarte
// fragen hier, damit Nummer, Name und Zeit überall gleich sind (Namen aus `PlanNamen`, Zeiten aus `PlanGliederung`, Erben über `ErbeStelle`).

public struct PlanStelle: Hashable, Sendable {
    /// Stelle des Kapitels im Plan (ab 0).
    public var kapitelStelle: Int
    /// Stelle der Szene im Kapitel (ab 0); nil bei einem Kapitel.
    public var szeneStelle: Int?
    /// Stelle des Abschnitts in `PlanGliederung.gueltigeAbschnitte` (ab 0); nil, wenn die Stelle kein Abschnitt ist.
    public var abschnittStelle: Int?
    public var kapitel: Abschnitt
    public var szene: Teil?
    public var abschnitt: TeilAbschnitt?
    /// Das Kapitel in der Gliederung (Name, Zeit).
    public var kapitelKnoten: PlanKnoten
    /// Die Szene in der Gliederung; nil bei einem Kapitel.
    public var szeneKnoten: PlanKnoten?
    /// Die tiefste Ebene der Stelle in der Gliederung (ihre Zeit ist die Dauer des Bereichs).
    public var knoten: PlanKnoten

    /// „2“, „2.1“ oder „2.1 b“ (`PlanNamen.kurzname`).
    public var kurzname: String {
        PlanNamen.kurzname(kapitel: kapitelStelle, szene: szeneStelle, abschnitt: abschnittStelle)
    }

    /// Die Stelle zum Erben (`PlanErbe`).
    public var erbe: ErbeStelle { ErbeStelle(kapitel: kapitel, szene: szene, abschnitt: abschnitt) }

    /// Die Stelle einer Kennung; nil, wenn es sie im Plan nicht gibt (oder ein Abschnitt nicht gilt).
    public static func finden(_ id: Kennung, plan: Plan, gliederung: PlanGliederung) -> PlanStelle? {
        for (k, kapitel) in plan.abschnitte.enumerated() {
            guard k < gliederung.kapitel.count else { return nil }
            let kapKnoten = gliederung.kapitel[k]
            if kapitel.id == id {
                return PlanStelle(kapitelStelle: k, szeneStelle: nil, abschnittStelle: nil, kapitel: kapitel, szene: nil, abschnitt: nil,
                                  kapitelKnoten: kapKnoten.kapitel, szeneKnoten: nil, knoten: kapKnoten.kapitel)
            }
            for (s, szene) in kapitel.teile.enumerated() where s < kapKnoten.szenen.count {
                let szKnoten = kapKnoten.szenen[s]
                if szene.id == id {
                    return PlanStelle(kapitelStelle: k, szeneStelle: s, abschnittStelle: nil, kapitel: kapitel, szene: szene,
                                      abschnitt: nil, kapitelKnoten: kapKnoten.kapitel, szeneKnoten: szKnoten.szene,
                                      knoten: szKnoten.szene)
                }
                for (a, abschnitt) in PlanGliederung.gueltigeAbschnitte(von: szene).enumerated()
                where abschnitt.id == id && a < szKnoten.abschnitte.count {
                    return PlanStelle(kapitelStelle: k, szeneStelle: s, abschnittStelle: a, kapitel: kapitel, szene: szene,
                                      abschnitt: abschnitt, kapitelKnoten: kapKnoten.kapitel, szeneKnoten: szKnoten.szene,
                                      knoten: szKnoten.abschnitte[a])
                }
            }
        }
        return nil
    }
}
