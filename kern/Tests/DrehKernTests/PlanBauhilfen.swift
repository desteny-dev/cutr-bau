import Foundation
@testable import DrehKern

/// Hand gebaute Pläne für die Rechen-Tests. Alles erfunden.
enum PlanBau {
    /// Ein Satz mit genau `n` Wörtern („w1 w2 …“).
    static func woerter(_ n: Int) -> String {
        (1...max(n, 1)).prefix(n).map { "w\($0)" }.joined(separator: " ")
    }

    static func sprechen(_ titel: String, woerter n: Int, kamera: KameraBuchstabe? = nil, marker: [Marker] = []) -> Teil {
        Teil(titel: titel, art: .sprechen, text: n > 0 ? [woerter(n)] : [], kameraWunsch: kamera, marker: marker)
    }

    static func handlung(_ titel: String, sekunden: Int?, marker: [Marker] = []) -> Teil {
        Teil(titel: titel, art: .handlung, marker: marker, festeDauerMs: sekunden.map { $0 * 1000 })
    }

    static func abschnitt(_ titel: String, farbe: Int = 1, ziel sekunden: Int, _ teile: [Teil] = []) -> Abschnitt {
        Abschnitt(titel: titel, farbe: farbe, zielDauerMs: sekunden * 1000, teile: teile)
    }

    static func plan(_ abschnitte: [Abschnitt]) -> Plan {
        Plan(videoId: Kennung(), abschnitte: abschnitte)
    }

    /// Das Beispiel des Auftrags (Tempo 152): Abschnitte 0:40 · 1:30 · 3:00 · 1:30, zusammen 6:40, Ziel 6:00.
    /// Abschnitt 3 hat 456 Wörter und das Ziel 2:20. (Die Dateien in `beispiele/day13/` ergeben andere Zahlen.)
    static func beispiel() -> Plan {
        plan([
            abschnitt("Hook & Stand", farbe: 1, ziel: 40, [handlung("Hook", sekunden: 40)]),
            abschnitt("Was schiefging", farbe: 2, ziel: 90, [handlung("Fehler", sekunden: 90)]),
            abschnitt("Der zweite Guss", farbe: 3, ziel: 140, [
                sprechen("Form und Ofen", woerter: 152, kamera: .d),
                sprechen("Warten", woerter: 152, kamera: .b),
                sprechen("Form öffnen", woerter: 152, kamera: .a),
            ]),
            abschnitt("Ergebnis", farbe: 4, ziel: 90, [handlung("Ergebnis", sekunden: 90)]),
        ])
    }

    /// Der Vorschlag zum Beispiel: Abschnitt 3 hat nur noch 354 Wörter (152 + 152 + 50) (gleiche Kennungen).
    static func beispielVorschlag(von plan: Plan) -> Plan {
        var neu = plan
        neu.abschnitte[2].teile[2].text = [woerter(50)]
        return neu
    }
}
