import Foundation

// Auftrag WG: Wo ein Tipp in der Bild-Zeile der Schnitt-Timeline landet. Vorher lagen die Tippflächen übereinander: die Griffe des
// gewählten Stücks (44 pt) und die Kreise an den Nähten deckten ein schmales Nachbar-Stück ganz zu (Rundgang Build 16, Bild 014: der
// Tipp auf Stück 1 traf den Griff von Stück 2, der neue Take landete bei Stück 2). Jetzt teilt der Kern die Zeile in Zonen, die sich
// nicht überlappen; jede Fläche der Oberfläche ist genau so breit wie ihre Zone.
//
// Vorrang, wo Ansprüche sich überschneiden: die Griffe des gewählten Stücks, dann schmale Stücke (unter `mindest` breit, sie bekommen
// eine Fläche von `mindest` um ihre Mitte), dann die Nähte (so breit wie ihr Kreis), dann die übrigen Stücke. Ein Griff ragt nicht über
// ein schmales Nachbar-Stück hinaus, er greift dann nur innen. Zwei schmale Stücke teilen sich die Mitte zwischen ihren Mitten.

/// Was ein Tipp in der Bild-Zeile trifft.
public enum SchnittTrefferZiel: Hashable, Sendable {
    /// Das Stück an dieser Stelle der Reihe.
    case stueck(Int)
    /// Die Naht an dieser Stelle der Reihe.
    case naht(Int)
    /// Ein Griff des gewählten Stücks.
    case griff(RandSeite)
}

/// Eine Zone der Bild-Zeile (Punkte auf dem Bildschirm, `von` < `bis`).
public struct SchnittTrefferZone: Hashable, Sendable {
    public var ziel: SchnittTrefferZiel
    public var von: Double
    public var bis: Double

    public init(ziel: SchnittTrefferZiel, von: Double, bis: Double) {
        self.ziel = ziel
        self.von = von
        self.bis = bis
    }

    public var breite: Double { bis - von }
}

/// Die Zonen der Bild-Zeile.
public struct SchnittTreffer: Hashable, Sendable {
    /// So breit ist eine Tippfläche mindestens (Punkte).
    public static let mindest = 44.0
    /// Breite des sichtbaren Griffs außen am gewählten Stück.
    public static let griff = 14.0
    /// Durchmesser des Kreises an einer Naht.
    public static let naht = 26.0

    /// Von links nach rechts, ohne Überlappung.
    public let zonen: [SchnittTrefferZone]

    /// - Parameters:
    ///   - stuecke: wo die Stücke auf dem Bildschirm stehen (in der Reihenfolge des Films).
    ///   - naehte: wo die Nähte stehen.
    ///   - gewaehlt: die Stelle des gewählten Stücks (es trägt die Griffe); nil = keins.
    public init(
        stuecke: [ClosedRange<Double>], naehte: [Double], gewaehlt: Int?,
        mindest: Double = SchnittTreffer.mindest, griff: Double = SchnittTreffer.griff, naht: Double = SchnittTreffer.naht
    ) {
        var ansprueche: [Anspruch] = []
        func schmal(_ stelle: Int) -> Bool {
            stelle != gewaehlt && stuecke[stelle].upperBound - stuecke[stelle].lowerBound < mindest
        }
        for (stelle, s) in stuecke.enumerated() {
            let mitte = (s.lowerBound + s.upperBound) / 2
            if schmal(stelle) {
                ansprueche.append(Anspruch(ziel: .stueck(stelle), von: mitte - mindest / 2, bis: mitte + mindest / 2, rang: 2, mitte: mitte))
            } else {
                ansprueche.append(Anspruch(ziel: .stueck(stelle), von: s.lowerBound, bis: s.upperBound, rang: 0, mitte: mitte))
            }
        }
        for (stelle, x) in naehte.enumerated() {
            ansprueche.append(Anspruch(ziel: .naht(stelle), von: x - naht / 2, bis: x + naht / 2, rang: 1, mitte: x))
        }
        if let g = gewaehlt, stuecke.indices.contains(g) {
            let s = stuecke[g]
            let innen = min(max(mindest - griff, 0), (s.upperBound - s.lowerBound) / 2)
            // Liegt ein schmales Stück direkt daneben, ragt der Griff nicht darüber (er greift dann nur innen).
            func schmalDaneben(_ stelle: Int, kante: Double) -> Bool {
                stuecke.indices.contains(stelle) && schmal(stelle)
                    && abs((stelle < g ? stuecke[stelle].upperBound : stuecke[stelle].lowerBound) - kante) <= 1
            }
            let aussenLinks = schmalDaneben(g - 1, kante: s.lowerBound) ? 0 : griff
            let aussenRechts = schmalDaneben(g + 1, kante: s.upperBound) ? 0 : griff
            ansprueche.append(Anspruch(
                ziel: .griff(.anfang), von: s.lowerBound - aussenLinks, bis: s.lowerBound + innen, rang: 3, mitte: s.lowerBound))
            ansprueche.append(Anspruch(
                ziel: .griff(.ende), von: s.upperBound - innen, bis: s.upperBound + aussenRechts, rang: 3, mitte: s.upperBound))
        }
        zonen = Self.aufteilen(ansprueche)
    }

    /// Was ein Tipp an der Stelle `x` trifft; nil = nichts (ins Leere).
    public func ziel(bei x: Double) -> SchnittTrefferZiel? {
        zonen.first { $0.von <= x && x <= $0.bis }?.ziel
    }

    /// Die Zone eines Ziels (hat es mehrere Stücke, das breiteste); nil, wenn es keine hat.
    public func zone(_ ziel: SchnittTrefferZiel) -> SchnittTrefferZone? {
        zonen.filter { $0.ziel == ziel }.max { $0.breite < $1.breite }
    }

    // MARK: Aufteilen

    private struct Anspruch {
        let ziel: SchnittTrefferZiel
        let von: Double
        let bis: Double
        let rang: Int
        let mitte: Double
    }

    /// Jede Strecke zwischen zwei Rändern bekommt der Anspruch mit dem höchsten Rang; bei gleichem Rang der, dessen Mitte näher liegt.
    private static func aufteilen(_ ansprueche: [Anspruch]) -> [SchnittTrefferZone] {
        let gueltig = ansprueche.filter { $0.bis > $0.von }
        var punkte = Set(gueltig.flatMap { [$0.von, $0.bis] })
        // Wo sich zwei Ansprüche mit gleichem Rang überschneiden, wechselt der Sieger auf halbem Weg zwischen ihren Mitten.
        for (i, a) in gueltig.enumerated() {
            for b in gueltig[(i + 1)...] where a.rang == b.rang && a.von < b.bis && b.von < a.bis {
                let halb = (a.mitte + b.mitte) / 2
                if max(a.von, b.von) < halb && halb < min(a.bis, b.bis) { punkte.insert(halb) }
            }
        }
        let raender = punkte.sorted()
        var zonen: [SchnittTrefferZone] = []
        for (von, bis) in zip(raender, raender.dropFirst()) where bis > von {
            let mitte = (von + bis) / 2
            let bewerber = gueltig.filter { $0.von <= mitte && mitte <= $0.bis }
            guard let sieger = bewerber.max(by: { a, b in
                if a.rang != b.rang { return a.rang < b.rang }
                return abs(a.mitte - mitte) > abs(b.mitte - mitte)
            }) else { continue }
            if let letzte = zonen.last, letzte.ziel == sieger.ziel, letzte.bis == von {
                zonen[zonen.count - 1].bis = bis
            } else {
                zonen.append(SchnittTrefferZone(ziel: sieger.ziel, von: von, bis: bis))
            }
        }
        return zonen
    }
}
