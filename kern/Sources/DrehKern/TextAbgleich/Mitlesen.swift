import Foundation

/// Wo der Sprecher gerade ist.
public enum Stelle: Hashable, Sendable {
    case imText(StelleImText)
    /// Seit `seitMs` (Zeit des letzten passenden Worts) passt kein Wort mehr.
    case verloren(seitMs: Int)

    public var imText: StelleImText? {
        if case .imText(let s) = self { return s }
        return nil
    }
}

/// Die Stimme hat den Teil oder einen Satz deutlich neu begonnen.
public struct Neustart: Hashable, Sendable {
    /// Beginn des neuen Anlaufs (erstes Wort), ms.
    public var zeitMs: Int
    /// Stelle des Teils in der Liste der Teile.
    public var teil: Int
    public var teilId: Kennung
    /// Nummer des Teils zum Anzeigen.
    public var teilNummer: Int
    /// Satz (ab 0), mit dem neu begonnen wurde.
    public var satz: Int
    /// true = der ganze Teil beginnt neu (neuer Take); false = nur ein Satz.
    public var ganzerTeil: Bool
    /// Nummer des Takes, der jetzt beginnt (nur bei ganzem Teil, sonst der laufende).
    public var takeNummer: Int

    /// „Neustart erkannt: Teil 4, Take 2 beginnt“ bzw. „Neustart erkannt: Teil 4, Satz 2“.
    public var meldung: String {
        ganzerTeil
            ? "Neustart erkannt: Teil \(teilNummer), Take \(takeNummer) beginnt"
            : "Neustart erkannt: Teil \(teilNummer), Satz \(satz + 1)"
    }
}

/// Ergebnis nach einem gehörten Wort.
public struct MitlesenSchritt: Hashable, Sendable {
    public var stelle: Stelle
    public var neustart: Neustart?
}

/// Stelle im Text, während gesprochen wird: Wort für Wort, ohne Rückblick.
///
/// Verträgt falsch erkannte, fehlende und zusätzliche Wörter, Groß-/Kleinschreibung, Satzzeichen und
/// Zahlen als Wort oder Ziffer. Springt nie wegen eines einzelnen Worts (ein Sprung braucht mehrere
/// passende Wörter hintereinander, siehe `AbgleichRegeln`).
public struct Mitlesen: Sendable {
    public let teile: [TeilText]
    public let regeln: AbgleichRegeln
    let folge: TextFolge
    var abgleicher: Abgleicher
    var gemeldet: Set<Int> = []
    var beginnMs: Int?
    var aktuellerTeil: Int?
    /// Lauf, mit dem zuletzt der Teil gewechselt hat (damit ein Neustart in einen anderen Teil nur einmal zählt).
    var wechselLauf: Int?
    /// Teile, die schon begonnen wurden (ein Teil zählt beim ersten Mal als Take, danach nur durch Neustart).
    var begonnen: Set<Int> = []
    /// Takes je Teil (zählt weiter ab `bisherigeTakes`).
    public private(set) var takes: [Kennung: Int]
    public private(set) var neustarts: [Neustart] = []

    /// `bisherigeTakes`: Takes je Teil aus früheren Drehs (die Nummer zählt weiter).
    /// `startTeil`: Stelle des Teils, mit dem es losgeht.
    public init(teile: [TeilText], sprache: String = "en", regeln: AbgleichRegeln = .standard,
                bisherigeTakes: [Kennung: Int] = [:], startTeil: Int = 0) {
        self.teile = teile
        self.regeln = regeln
        folge = TextFolge(teile: teile, sprache: sprache)
        let start = folge.teilBereiche.indices.contains(startTeil) ? folge.teilBereiche[startTeil].lowerBound : 0
        abgleicher = Abgleicher(folge: folge, regeln: regeln, startZustand: start)
        takes = bisherigeTakes
    }

    /// Ein gehörtes Wort (Zeit in ms, gleiche Uhr wie `stelle(zeitMs:)`).
    public mutating func gehoert(_ wort: Wort) -> MitlesenSchritt {
        if beginnMs == nil { beginnMs = wort.vonMs }
        var neustart: Neustart?
        for h in folge.gehoert(wort) where folge.anzahl > 0 {
            abgleicher.schritt(h)
            if let n = neustartPruefen() { neustart = n }
        }
        return MitlesenSchritt(stelle: stelle(zeitMs: wort.bisMs), neustart: neustart)
    }

    /// „Satz n angetippt“: Die Stelle springt an den Anfang dieses Satzes (Teil und Satz ab 0).
    @discardableResult
    public mutating func satzAngetippt(teil: Int, satz: Int, zeitMs: Int) -> Stelle {
        if let z = folge.zustand(teil: teil, satz: satz) {
            abgleicher.setzen(z, zeitMs: zeitMs)
            teilWechsel(folge.marken[z].teil)
        }
        return stelle(zeitMs: zeitMs)
    }

    /// Die Stelle zur Zeit `zeitMs`: im Text oder verloren (länger als `verlorenMs` kein passendes Wort).
    public func stelle(zeitMs: Int) -> Stelle {
        let s = abgleicher.bester
        let spur = abgleicher.spuren[s]
        let bezug = spur.letzterTrefferMs ?? beginnMs ?? zeitMs
        if zeitMs - bezug > regeln.verlorenMs { return .verloren(seitMs: bezug) }
        guard let stelle = stelleImText(zustand: s, treffer: spur.treffer) else { return .verloren(seitMs: bezug) }
        return .imText(stelle)
    }

    /// Ohne Treffer seit dem Setzen zeigt die Stelle auf das nächste Wort, sonst auf das zuletzt gesagte.
    func stelleImText(zustand s: Int, treffer: Int) -> StelleImText? {
        guard folge.anzahl > 0 else { return nil }
        let i = treffer == 0 ? min(s, folge.anzahl - 1) : max(0, min(s - 1, folge.anzahl - 1))
        let m = folge.marken[i]
        return StelleImText(teil: m.teil, teilId: teile[m.teil].teilId, satz: m.satz, wort: m.wortImSatz)
    }

    /// Wechselt den Teil; true, wenn er dabei zum ersten Mal begonnen wurde (dann zählt ein Take).
    @discardableResult
    mutating func teilWechsel(_ teil: Int) -> Bool {
        guard teil != aktuellerTeil else { return false }
        aktuellerTeil = teil
        guard !begonnen.contains(teil) else { return false }
        begonnen.insert(teil)
        takes[teile[teil].teilId, default: 0] += 1
        return true
    }

    /// Neustart: Der beste Weg ist zurückgesprungen, an einen Satzanfang (oder sein zweites Wort),
    /// und hat seitdem mindestens `neustartWoerter` Treffer. Je Anlauf nur einmal gemeldet.
    mutating func neustartPruefen() -> Neustart? {
        let s = abgleicher.bester
        let spur = abgleicher.spuren[s]
        if spur.treffer > 0 || spur.gesprungen, s > 0 {
            let teilJetzt = folge.marken[s - 1].teil
            if teilJetzt != aktuellerTeil, teilWechsel(teilJetzt) {
                wechselLauf = spur.lauf
            }
            guard spur.gesprungen, spur.treffer >= regeln.neustartWoerter, spur.fruehFehler <= regeln.neustartFehler,
                  !gemeldet.contains(spur.lauf) else { return nil }
            let start = folge.marken[spur.startMarke]
            guard spur.startMarke <= start.satzAnfang + 1, spur.vonZustand >= spur.startMarke + 2 else { return nil }
            gemeldet.insert(spur.lauf)
            let ganz = spur.startMarke <= start.teilAnfang + 1
            let teilId = teile[start.teil].teilId
            if ganz && wechselLauf != spur.lauf { takes[teilId, default: 0] += 1 }
            let n = Neustart(zeitMs: spur.startMs, teil: start.teil, teilId: teilId, teilNummer: teile[start.teil].nummer,
                             satz: start.satz, ganzerTeil: ganz, takeNummer: takes[teilId] ?? 1)
            neustarts.append(n)
            return n
        }
        return nil
    }
}
