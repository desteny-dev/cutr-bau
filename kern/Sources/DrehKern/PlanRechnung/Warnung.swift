import Foundation

/// Eine Warnung „zu lang“, als Daten und als fertiger Satz (was · warum · wie viel).
public struct PlanWarnung: Hashable, Sendable {
    /// Nummer des Abschnitts (ab 1); nil = das ganze Video.
    public var abschnittNummer: Int?
    public var istMs: Int
    public var sollMs: Int
    /// Überhang in Sekunden × Tempo ÷ 60, auf 10 gerundet (mindestens 10).
    public var zuKuerzendeWoerter: Int
    public var tempo: Int
    /// Beispiel: „③ 3:00 statt 2:20 · ~100 Wörter kürzen · dein Tempo 152 W/min“.
    public var satz: String

    public var ueberhangMs: Int { istMs - sollMs }
}

extension PlanRechnung {
    /// Ist `ist` mehr als 10 % und mehr als 5 s länger als `soll`?
    static func istZuLang(ist: Int, soll: Int, auch5Sekunden: Bool) -> Bool {
        let ueberhang = ist - soll
        guard ueberhang * 10 > soll else { return false }
        return auch5Sekunden ? ueberhang > 5000 : true
    }

    /// „①“ bis „⑳“; darüber „Abschnitt 21“.
    static func abschnittMarke(_ nummer: Int) -> String {
        if (1...20).contains(nummer), let zeichen = Unicode.Scalar(UInt32(0x2460 + nummer - 1)) {
            return String(Character(zeichen))
        }
        return "Abschnitt \(nummer)"
    }

    /// Auf 10 gerundete Wörter für diesen Überhang (mindestens 10).
    static func kuerzenWoerter(ueberhangMs: Int, tempo: Int) -> Int {
        let roh = Double(ueberhangMs) * Double(tempo) / 60_000
        return max(10, Int((roh / 10).rounded()) * 10)
    }

    /// Alle Warnungen, die wichtigste zuerst: erst die Abschnitte (größter Überhang zuerst), dann das Video.
    /// Abschnitt: mehr als 10 % und mehr als 5 s über dem Ziel. Video: mehr als 10 % über der Ziel-Länge;
    /// ohne Ziel-Länge gibt es keine Video-Warnung.
    public static func warnungen(plan: Plan, zielLaengeMs: Int?, tempo tempoWert: Int?) -> [PlanWarnung] {
        let t = tempo(tempoWert)
        var abschnitte: [PlanWarnung] = []
        for (index, abschnitt) in plan.abschnitte.enumerated() {
            let ist = dauerMs(abschnitt: abschnitt, tempo: t)
            let soll = max(0, abschnitt.zielDauerMs)
            guard istZuLang(ist: ist, soll: soll, auch5Sekunden: true) else { continue }
            let woerter = kuerzenWoerter(ueberhangMs: ist - soll, tempo: t)
            abschnitte.append(PlanWarnung(
                abschnittNummer: index + 1, istMs: ist, sollMs: soll, zuKuerzendeWoerter: woerter, tempo: t,
                satz: satz(marke: abschnittMarke(index + 1), ist: ist, soll: soll, woerter: woerter, tempo: t)))
        }
        // Größter Überhang zuerst; bei Gleichstand der frühere Abschnitt.
        abschnitte.sort { ($0.ueberhangMs, -($0.abschnittNummer ?? 0)) > ($1.ueberhangMs, -($1.abschnittNummer ?? 0)) }
        var alle = abschnitte
        if let ziel = zielLaengeMs {
            let ist = dauerMs(plan: plan, tempo: t)
            if istZuLang(ist: ist, soll: ziel, auch5Sekunden: false) {
                let woerter = kuerzenWoerter(ueberhangMs: ist - ziel, tempo: t)
                alle.append(PlanWarnung(
                    abschnittNummer: nil, istMs: ist, sollMs: ziel, zuKuerzendeWoerter: woerter, tempo: t,
                    satz: satz(marke: "Video", ist: ist, soll: ziel, woerter: woerter, tempo: t)))
            }
        }
        return alle
    }

    /// Die eine Zeile für die Planen-Seite: die wichtigste Warnung oder nil, wenn nichts zu lang ist.
    public static func warnung(plan: Plan, zielLaengeMs: Int?, tempo: Int?) -> PlanWarnung? {
        warnungen(plan: plan, zielLaengeMs: zielLaengeMs, tempo: tempo).first
    }

    private static func satz(marke: String, ist: Int, soll: Int, woerter: Int, tempo: Int) -> String {
        "\(marke) \(DauerText.uhr(ms: ist)) statt \(DauerText.uhr(ms: soll)) · ~\(woerter) Wörter kürzen · dein Tempo \(tempo) W/min"
    }
}
