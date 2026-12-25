import Foundation

extension Plan {
    /// Auftrag SN: der Plan, wie der Film ihn braucht. Ist eine Szene Abschnitt für Abschnitt gedreht („2.1 a“, „2.1 b“), steht jeder
    /// Abschnitt als eigenes Stück da; sonst fehlten seine Takes im Film. Gilt für einen Abschnitt noch ein Take der ganzen Szene, oder
    /// ist gar nichts gedreht, bleibt die Szene ein Stück. Welcher Take gilt, sagt `GeltendeTakes`.
    func fuerFilm(drehs: [DrehMitEreignissen], tempo: Int? = nil) -> Plan {
        guard alleTeile.contains(where: { !PlanGliederung.gueltigeAbschnitte(von: $0).isEmpty }) else { return self }
        let gilt = GeltendeTakes.uebersicht(plan: self, tempo: tempo, drehs: drehs)
        var neu = self
        for k in neu.abschnitte.indices {
            neu.abschnitte[k].teile = neu.abschnitte[k].teile.flatMap { szene -> [Teil] in
                let abschnitte = PlanGliederung.gueltigeAbschnitte(von: szene)
                let takes = abschnitte.flatMap { a in gilt.bereich(a.id)?.stuecke.map { $0.take } ?? [] }
                guard !takes.isEmpty, !takes.contains(where: { $0.teilId == szene.id }) else { return [szene] }
                return abschnitte.enumerated().map { stelle, a in
                    var teil = szene
                    teil.id = a.id
                    let eigener = a.titel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    teil.titel = eigener.isEmpty ? szene.titel + " " + PlanNamen.buchstabe(stelle) : eigener
                    teil.text = PlanGliederung.saetze(von: szene, abschnitt: stelle)
                    teil.kameraWunsch = a.kameraWunsch ?? szene.kameraWunsch
                    teil.ortId = a.ortId ?? szene.ortId
                    teil.festeDauerMs = nil
                    teil.abschnitte = nil
                    // Zugaben und Marker der Szene stehen einmal da: am Anfang.
                    if stelle > 0 {
                        teil.dazu = []
                        teil.marker = []
                    }
                    return teil
                }
            }
        }
        return neu
    }
}
