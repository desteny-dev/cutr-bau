import Foundation

// Die Achsen der Diagramme auf der Seite Verlauf (Auftrag D6, Punkt 3): 3 bis 4 Hilfslinien mit runden Zahlen (die Zahl steht links),
// und das Datum unten an drei Stellen. Die Oberfläche rechnet nichts: Sie setzt jede Linie auf ihre Höhe (`promille`, 0 unten … 1000 oben)
// und schreibt den Text daneben.

/// Eine waagrechte Hilfslinie: Höhe in Promille des Diagramms (0 = unten, 1000 = oben) und die Zahl dazu.
public struct AchsenLinie: Hashable, Sendable {
    public let promille: Int
    public let text: String

    public init(promille: Int, text: String) {
        self.promille = promille
        self.text = text
    }
}

/// Eine Stelle für das Datum unten: der Punkt (von links gezählt, ab 0) und der Text.
public struct DatumMarke: Hashable, Sendable {
    public let stelle: Int
    public let text: String

    public init(stelle: Int, text: String) {
        self.stelle = stelle
        self.text = text
    }
}

public enum VerlaufAchse {
    /// Die Schritte, aus denen der kleinste passende gewählt wird: 1, 1,2, 1,5, 2, 2,5, 3, 4, 5, 6, 8 mal eine Zehnerpotenz.
    static let schritte: [Int] = {
        let grundwerte = [10, 12, 15, 20, 25, 30, 40, 50, 60, 80]
        var liste: [Int] = []
        var faktor = 1
        for _ in 0..<10 {
            for wert in grundwerte {
                let schritt = wert * faktor / 10
                if schritt >= 1 && liste.last != schritt { liste.append(schritt) }
            }
            faktor *= 10
        }
        return liste
    }()

    /// Die Werte der Hilfslinien zwischen `niedrigster` und `hoechster` (beide eingeschlossen), von unten nach oben:
    /// Vielfache eines runden Schritts: 3 oder 4 (der kleinste Schritt, der das schafft; ab einer Spanne von 2 gelingt das immer, weil sich
    /// die Schritte höchstens um ein Drittel unterscheiden). Bei gleichen Werten eine Linie.
    public static func werte(niedrigster: Int, hoechster: Int) -> [Int] {
        guard hoechster > niedrigster else { return [niedrigster] }
        // Erstes Vielfaches ab `niedrigster` (auch bei negativen Werten aufgerundet) und wie viele es bis `hoechster` gibt.
        func erstesUndAnzahl(_ schritt: Int) -> (erstes: Int, anzahl: Int) {
            let rest = ((niedrigster % schritt) + schritt) % schritt
            let erstes = rest == 0 ? niedrigster : niedrigster + (schritt - rest)
            return (erstes, erstes <= hoechster ? (hoechster - erstes) / schritt + 1 : 0)
        }
        func vielfache(_ schritt: Int) -> [Int] {
            let (erstes, anzahl) = erstesUndAnzahl(schritt)
            return (0..<anzahl).map { erstes + $0 * schritt }
        }
        var beste: [Int] = []
        for schritt in schritte {
            let anzahl = erstesUndAnzahl(schritt).anzahl
            if (3...4).contains(anzahl) { return vielfache(schritt) }
            if anzahl <= 4 {
                beste = vielfache(schritt)
                break
            }
        }
        return beste
    }

    /// Die Hilfslinien mit Höhe und Text. `text` formt die Zahl (kurz oder genau).
    public static func linien(niedrigster: Int, hoechster: Int, text: (Int) -> String) -> [AchsenLinie] {
        let liste = werte(niedrigster: niedrigster, hoechster: hoechster)
        return liste.map { wert in
            let spanne = hoechster - niedrigster
            let promille = spanne > 0 ? ((wert - niedrigster) * 1000 + spanne / 2) / spanne : 500
            return AchsenLinie(promille: promille, text: text(wert))
        }
    }
}

extension ZahlenVerlauf {
    /// Hilfslinien der Aufrufe: von 0 bis zum höchsten Punkt (dessen Balken hat 1000). Leer ohne Aufrufe.
    public var aufrufeAchse: [AchsenLinie] {
        guard hatAufrufe, let hoechster = punkte.map(\.aufrufe).max(), hoechster > 0 else { return [] }
        return VerlaufAchse.linien(niedrigster: 0, hoechster: hoechster) { ZahlenText.kurz($0) }
    }

    /// Hilfslinien der Follower: zwischen dem niedrigsten und dem höchsten Stand (die Linie läuft zwischen 0 und 1000). Leer ohne Stand.
    public var followerAchse: [AchsenLinie] {
        let staende = punkte.compactMap(\.follower)
        guard let niedrigster = staende.min(), let hoechster = staende.max() else { return [] }
        return VerlaufAchse.linien(niedrigster: niedrigster, hoechster: hoechster) { ZahlenText.genau($0) }
    }
}
