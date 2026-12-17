import Foundation

// Auftrag VK7: aus der Auswahl („Abschnitt B und dazu Teil 6“) wird die Liste der Teile, die gedreht werden.
// Eine Stelle für diese Rechnung; die Seiten (Auswahl, Dreh) fragen nur hier und rechnen nichts.

/// Der Haken eines Abschnitts in der Auswahl.
public enum BereichHaken: String, Hashable, Sendable, CaseIterable {
    /// Alle Teile des Abschnitts sind gewählt.
    case alle
    /// Einige Teile des Abschnitts sind gewählt.
    case einige
    /// Kein Teil des Abschnitts ist gewählt (auch ein Abschnitt ohne Teile).
    case keine
}

/// Der Haken eines Abschnitts, in Plan-Reihenfolge.
public struct AbschnittHaken: Hashable, Sendable {
    public var abschnittId: Kennung
    public var haken: BereichHaken
}

/// Ein gewählter Teil, der in diesem Dreh nicht drankommt.
public struct AusgelassenerTeil: Hashable, Sendable {
    public var teilId: Kennung
    /// Nummer des Teils zum Anzeigen („Teil 5“), Stelle im ganzen Plan ab 1.
    public var nummer: Int
    public var art: TeilArt
}

/// Der Bereich eines Drehs: die gewählten Teile in Plan-Reihenfolge, jeder genau einmal.
public struct DrehBereich: Hashable, Sendable {
    /// Die Teile, die gedreht werden, in Plan-Reihenfolge.
    public var teilIds: [Kennung]
    /// Nummern dieser Teile zum Anzeigen (Stelle im ganzen Plan ab 1), gleiche Reihenfolge wie `teilIds`.
    public var nummern: [Int]
    /// Geschätzte Dauer aller Teile des Bereichs (`PlanRechnung`).
    public var dauerMs: Int
    /// Der Haken je Abschnitt (alle Abschnitte des Plans, in Plan-Reihenfolge). Er zeigt die Auswahl, nicht den Bereich.
    public var haken: [AbschnittHaken]
    /// Gewählte Teile, die in diesem Dreh nicht drankommen (bei „In einem durch“: B-Roll, Bildschirm-Aufnahme).
    public var ausgelassen: [AusgelassenerTeil]
    /// Ein Satz dazu („1 Teil (B-Roll) bleibt für später.“); nil, wenn nichts ausgelassen ist.
    public var ausgelassenSatz: String?
    /// „In einem durch“ geht mit dieser Auswahl (mindestens zwei Teile bleiben übrig), unabhängig von der Art des Drehs.
    public var inEinemDurchMoeglich: Bool
    /// Warum „In einem durch“ nicht geht; nil, wenn es geht.
    public var inEinemDurchSatz: String?
    /// Was im Weg steht, für die Art dieses Drehs: kein Teil übrig („Wähl mindestens einen Teil.“) oder bei
    /// „In einem durch“ nur ein Teil; sonst nil.
    public var satz: String?

    /// Es gibt einen Bereich (mindestens ein Teil).
    public var istBereich: Bool { !teilIds.isEmpty }

    /// „Teil 4–6 · 3 Teile“, bei Lücken „3 Teile“; leer ohne Bereich.
    public var bereichText: String { DrehBereich.bereichText(nummern: nummern) }

    // MARK: - Rechnen

    /// Teile, die nicht vor der Kamera gesprochen werden und darum bei „In einem durch“ draußen bleiben.
    /// Die einzige Stelle dieser Regel.
    public static func bleibtFuerSpaeter(_ art: TeilArt) -> Bool {
        art == .bRoll || art == .bildschirm
    }

    /// Der Bereich zur Auswahl.
    /// - Parameters:
    ///   - abschnittIds: gewählte Abschnitte (alle ihre Teile sind gewählt).
    ///   - teilIds: gewählte einzelne Teile.
    ///   - art: Art des Drehs; nur bei „In einem durch“ bleiben B-Roll und Bildschirm-Aufnahme draußen.
    ///   - tempo: Wörter je Minute für die Dauer (nil = Standard).
    /// Unbekannte Kennungen zählen nicht. Jeder Teil kommt genau einmal vor, auch wenn er doppelt gewählt ist.
    public static func berechnen(plan: Plan, abschnittIds: [Kennung] = [], teilIds: [Kennung] = [],
                                 art: DrehArt, tempo: Int? = nil) -> DrehBereich {
        let gewaehlteAbschnitte = Set(abschnittIds)
        let gewaehlteTeile = Set(teilIds)
        var nummer = 0
        var haken: [AbschnittHaken] = []
        var gewaehlt: [(teil: Teil, nummer: Int)] = []
        for abschnitt in plan.abschnitte {
            var imAbschnitt = 0
            for teil in abschnitt.teile {
                nummer += 1
                if gewaehlteAbschnitte.contains(abschnitt.id) || gewaehlteTeile.contains(teil.id) {
                    imAbschnitt += 1
                    gewaehlt.append((teil, nummer))
                }
            }
            let h: BereichHaken
            if imAbschnitt == 0 {
                h = .keine
            } else if imAbschnitt == abschnitt.teile.count {
                h = .alle
            } else {
                h = .einige
            }
            haken.append(AbschnittHaken(abschnittId: abschnitt.id, haken: h))
        }

        let kameraTeile = gewaehlt.filter { !bleibtFuerSpaeter($0.teil.art) }
        let draussen = gewaehlt.filter { bleibtFuerSpaeter($0.teil.art) }
        let inEinemDurch = art == .inEinemDurch
        let drin = inEinemDurch ? kameraTeile : gewaehlt
        let ausgelassen = inEinemDurch
            ? draussen.map { AusgelassenerTeil(teilId: $0.teil.id, nummer: $0.nummer, art: $0.teil.art) }
            : []

        var durchSatz: String?
        if kameraTeile.isEmpty {
            durchSatz = DrehBereichSaetze.mindestensEinTeil
        } else if kameraTeile.count < 2 {
            durchSatz = DrehBereichSaetze.inEinemDurchBrauchtZwei
        }
        var satz: String?
        if drin.isEmpty {
            satz = DrehBereichSaetze.mindestensEinTeil
        } else if inEinemDurch {
            satz = durchSatz
        }

        return DrehBereich(
            teilIds: drin.map { $0.teil.id },
            nummern: drin.map { $0.nummer },
            dauerMs: drin.reduce(0) { $0 + PlanRechnung.dauerMs(teil: $1.teil, tempo: tempo) },
            haken: haken,
            ausgelassen: ausgelassen,
            ausgelassenSatz: DrehBereichSaetze.ausgelassen(ausgelassen.map { $0.art }),
            inEinemDurchMoeglich: kameraTeile.count >= 2,
            inEinemDurchSatz: durchSatz,
            satz: satz)
    }

    /// „Teil 4–6 · 3 Teile“ (lückenlos), „3 Teile“ (mit Lücken), „Teil 4 · 1 Teil“; leer bei keinem Teil.
    /// Eine Stelle für die Auswahl und die Dreh-Seite (`SteuerungsAnsicht.bereichText`).
    public static func bereichText(nummern: [Int]) -> String {
        guard let erste = nummern.first, let letzte = nummern.last else { return "" }
        let zahl = DrehBereichSaetze.teile(nummern.count)
        let luecke = nummern.count > 1 && nummern.indices.dropFirst().contains { nummern[$0] != nummern[$0 - 1] + 1 }
        if luecke { return zahl }
        let spanne = erste == letzte ? "Teil " + String(erste) : "Teil " + String(erste) + "–" + String(letzte)
        return spanne + " · " + zahl
    }
}

/// Die Sätze zum Bereich, an einer Stelle.
public enum DrehBereichSaetze {
    public static let mindestensEinTeil = "Wähl mindestens einen Teil."
    public static let inEinemDurchBrauchtZwei = "In einem durch braucht mindestens zwei Teile."

    /// „1 Teil“, „3 Teile“.
    public static func teile(_ zahl: Int) -> String {
        String(zahl) + (zahl == 1 ? " Teil" : " Teile")
    }

    /// „1 Teil (B-Roll) bleibt für später.“ · „2 Teile (B-Roll, Bildschirm-Aufnahme) bleiben für später.“; nil ohne Teile.
    public static func ausgelassen(_ arten: [TeilArt]) -> String? {
        guard !arten.isEmpty else { return nil }
        var namen: [String] = []
        if arten.contains(.bRoll) { namen.append("B-Roll") }
        if arten.contains(.bildschirm) { namen.append("Bildschirm-Aufnahme") }
        let verb = arten.count == 1 ? " bleibt" : " bleiben"
        return teile(arten.count) + " (" + namen.joined(separator: ", ") + ")" + verb + " für später."
    }
}
