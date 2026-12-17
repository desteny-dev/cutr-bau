import Foundation

// Auftrag D8, Punkt 7: „Mehr Zeit geben“. Eine Szene bekommt mehr Zeit; alles danach rückt nach rechts. Die Zugabe steht je Szene
// (Kennung → ms) und wird auf die Gliederung des Plans gelegt (`PlanGliederung`); die Timeline der Aufnahme rechnet damit. Der Plan
// selbst bleibt, wie er ist. Eine Stelle für diese Rechnung: die Oberfläche tippt nur „+“ und zeichnet das Ergebnis.

public enum AufnahmeZugabe {
    /// Um wie viel eine Szene mit einem Tipp mehr Zeit bekommt.
    public static let schrittMs = 5_000
    /// Mehr als das gibt es je Szene nicht.
    public static let hoechstMs = 60_000

    /// Gibt der Szene mehr Zeit (`ms` negativ = zurücknehmen). Das Ergebnis liegt zwischen 0 und `hoechstMs`; 0 steht nicht in der Liste.
    public static func mehrZeit(_ zugaben: [Kennung: Int], szene: Kennung, ms: Int = schrittMs) -> [Kennung: Int] {
        var neu = zugaben
        let wert = min(hoechstMs, max(0, (zugaben[szene] ?? 0) + ms))
        neu[szene] = wert == 0 ? nil : wert
        return neu
    }

    /// „+0:10“ bei einer Zugabe, sonst nil.
    public static func text(ms: Int) -> String? {
        ms > 0 ? "+" + DauerText.uhr(ms: ms) : nil
    }

    /// Die Gliederung mit den Zugaben: Die Szene wird um ihre Zugabe länger (ihr letzter Abschnitt mit), und alle Stellen danach
    /// rücken um die Summe der Zugaben davor. Kapitel und das Ende des Videos wachsen mit. Szenen, die es nicht gibt, zählen nicht.
    public static func verschieben(_ gliederung: PlanGliederung, zugaben: [Kennung: Int]) -> PlanGliederung {
        var versatz = 0
        var kapitelListe: [PlanKapitelKnoten] = []
        for eintrag in gliederung.kapitel {
            var kapitel = eintrag.kapitel
            kapitel.vonMs += versatz
            var szenenListe: [PlanSzeneKnoten] = []
            for szeneneintrag in eintrag.szenen {
                var szene = szeneneintrag.szene
                var abschnitte = szeneneintrag.abschnitte
                var zusatz = 0
                if let id = szene.szeneId { zusatz = max(0, zugaben[id] ?? 0) }
                szene.vonMs += versatz
                szene.bisMs += versatz + zusatz
                for stelle in abschnitte.indices {
                    abschnitte[stelle].vonMs += versatz
                    abschnitte[stelle].bisMs += versatz
                }
                // Der letzte Abschnitt reicht bis zum Ende der Szene, also auch über die Zugabe.
                if !abschnitte.isEmpty { abschnitte[abschnitte.count - 1].bisMs += zusatz }
                szenenListe.append(PlanSzeneKnoten(szene: szene, abschnitte: abschnitte))
                versatz += zusatz
            }
            kapitel.bisMs += versatz
            kapitelListe.append(PlanKapitelKnoten(kapitel: kapitel, szenen: szenenListe))
        }
        return PlanGliederung(kapitel: kapitelListe, gesamtMs: gliederung.gesamtMs + versatz)
    }
}
