import Foundation

// Auftrag DA10: die Erkennung im dynamischen Dreh, soweit sie aus Ereignissen und Wörtern entsteht und kein Zustand der Steuerung ist.
// Die Regeln selbst stehen in `Erkennung` und `LaufendeErkennung` (DA03, DA04, DA18); hier wird nur zusammengesetzt:
// - `aufbauen`: die laufende Erkennung einer Aufnahme aus den Ereignissen und den Wörtern bisher (live nach einem neuen Bereich, nach einem
//   Absturz zum Nachholen).
// - `nachholen`: nach einem Absturz die offene Aufnahme beenden und jede Aufnahme ohne Ergebnis nachtragen.

enum DrehErkennung {
    /// Die laufende Erkennung für Aufnahme `clip` (ab 1) aus den Ereignissen und den Wörtern (Zeit ab Start des Drehs), mit allen Tipps
    /// bis zum Ende der Aufnahme. Wörter und Tipps kommen in der Reihenfolge der Zeit (ein Tipp vor einem Wort zur selben Zeit).
    /// `Erkennung.eingang(plan:…)` sieht einen Tipp erst vor dem Ende der Aufnahme: ein Tipp als letztes Ereignis wäre dort
    /// verloren und sein Ziel-Bereich fehlte. Darum kommen die Tipps hier selbst aus den Ereignissen, bis einschließlich zum Ende.
    /// nil, wenn es die Aufnahme nicht gibt.
    static func aufbauen(plan: Plan, ereignisse: [Ereignis], clip: Int, modus: DrehTextModus, sprache: String,
                         woerter: [Wort]) -> LaufendeErkennung? {
        guard var e = Erkennung.eingang(plan: plan, woerter: woerter, ereignisse: ereignisse, clip: clip, modus: modus,
                                        sprache: sprache) else { return nil }
        let gueltig = TakeAbleitung.gueltig(ereignisse)
        let tipps: [ErkennungsTipp] = gueltig.compactMap { ereignis in
            guard ereignis.zeitMs > e.aufnahme.startMs, ereignis.zeitMs <= e.aufnahme.endeMs,
                  case .grenze(let g)? = ereignis.dynamisch else { return nil }
            return ErkennungsTipp(zeitMs: ereignis.zeitMs, grenze: g)
        }
        let schalter: DrehTextModus = e.art == .frei ? .frei : .ablesen
        e.bereiche = Erkennung.bereicheMitZielen(e.bereiche, tipps: tipps, plan: plan, schalter: schalter, art: e.art)
        var lauf = LaufendeErkennung(e)
        var naechsterTipp = 0
        for w in e.woerter {
            while naechsterTipp < tipps.count, tipps[naechsterTipp].zeitMs <= w.vonMs {
                lauf.tipp(tipps[naechsterTipp])
                naechsterTipp += 1
            }
            lauf.wort(w)
        }
        while naechsterTipp < tipps.count {
            lauf.tipp(tipps[naechsterTipp])
            naechsterTipp += 1
        }
        return lauf
    }

    /// Nach einem Absturz (dynamischer Dreh): beendet die offene Aufnahme und trägt das Ergebnis jeder Aufnahme nach, zu der noch keines
    /// steht. `woerterJeClip`: die Wörter je Aufnahme (Nummer ab 1), Zeit ab Anfang der Aufnahme.
    /// Die offene Aufnahme endet frühestens beim letzten Wort + `Erkennung.randMs`: Was nach dem letzten Knopf noch gesprochen wurde,
    /// gehört dazu und ginge sonst verloren. `filmEndeMs` (Auftrag AF): das Ende ihrer Datei (Dreh-Zeit), wenn bekannt; auch ohne ein
    /// Wort ist bis dahin gefilmt. Gibt alle neuen Ereignisse zurück, in der Reihenfolge, in der sie entstanden.
    static func nachholen(_ ablauf: inout DrehAblauf, plan: Plan, modus: DrehTextModus, sprache: String,
                          woerterJeClip: [Int: [Wort]], filmEndeMs: Int = 0) -> [Ereignis] {
        var neu: [Ereignis] = []
        if ablauf.aufnahmeOffen || ablauf.zustand == .laeuft {
            let clips = TakeAbleitung.clips(TakeAbleitung.gueltig(ablauf.ereignisse))
            var fruehestens = filmEndeMs
            if let letzter = clips.last, let letztes = (woerterJeClip[letzter.nummer] ?? []).map({ $0.bisMs }).max() {
                fruehestens = max(fruehestens, letzter.startMs + letztes + Erkennung.randMs)
            }
            neu += ablauf.offeneAufnahmeBeenden(nichtFruehrerAlsMs: fruehestens)
        }
        for c in TakeAbleitung.clips(TakeAbleitung.gueltig(ablauf.ereignisse)) where !ablauf.clipsMitTakes.contains(c.nummer) {
            let imDreh = (woerterJeClip[c.nummer] ?? []).map {
                Wort(wort: $0.wort, vonMs: $0.vonMs + c.startMs, bisMs: $0.bisMs + c.startMs)
            }
            let inhalt: TakesErkannt
            if let lauf = aufbauen(plan: plan, ereignisse: ablauf.ereignisse, clip: c.nummer, modus: modus,
                                   sprache: sprache, woerter: imDreh) {
                inhalt = lauf.ende(endeMs: c.endeMs)
            } else {
                inhalt = TakesErkannt(clip: c.nummer, takes: [], pruefen: [])
            }
            if let e = try? ablauf.takesErkanntSchreiben(inhalt, zeitMs: c.endeMs) { neu += e }
        }
        return neu
    }
}
