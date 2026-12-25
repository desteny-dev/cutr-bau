import Foundation

// Auftrag WG: Wo ein Tipp in der Bild-Zeile der Schnitt-Timeline landet. Vorher lagen die Tippflächen übereinander: die Griffe des
// gewählten Stücks (44 pt) und die Kreise an den Nähten deckten ein schmales Nachbar-Stück ganz zu (Rundgang Build 16, Bild 014: der
// Tipp auf Stück 1 traf den Griff von Stück 2, der neue Take landete bei Stück 2). Jetzt teilt der Kern die Zeile in Zonen, die sich
// nicht überlappen; jede Fläche der Oberfläche ist genau so breit wie ihre Zone.
//
// Vorrang, wo Ansprüche sich überschneiden: die Griffe des gewählten Stücks, dann schmale Stücke (unter `mindest` breit, sie bekommen
// eine Fläche von `mindest` um ihre Mitte), dann die Nähte (so breit wie ihr Kreis), dann die übrigen Stücke. Ein Griff ragt nicht über
// ein schmales Nachbar-Stück hinaus, er greift dann nur innen. Zwei schmale Stücke teilen sich die Mitte zwischen ihren Mitten.
//
// Auftrag AS: Dieselbe Regel gilt im Dreh. Dort trägt eine Spanne über mehrere Stücke die Griffe (Rundgang Build 17, Foto 012: der
// Griff am Anfang der Spanne lag mit 44 pt über dem schmalen ersten Stück, der Tipp darauf traf den Griff, die Spanne blieb 1 bis 3).
// Liegt innen am Rand einer solchen Spanne ein schmales Stück, greift der Griff dort nur außen; ein breites Randstück gibt ihm höchstens
// ein Viertel seiner Breite, damit seine Mitte antippbar bleibt. Wäre ein Griff so ganz ohne Fläche, bekommt er `griff` um die Kante.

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
        let spanne = gewaehlt.flatMap { stuecke.indices.contains($0) ? stuecke[$0] : nil }
        self.init(stuecke: stuecke, naehte: naehte, gewaehlt: gewaehlt, spanne: spanne, mindest: mindest, griff: griff, naht: naht)
    }

    /// Auftrag AS: Die Griffe stehen an den Enden einer Spanne, die mehrere Stücke umfassen kann (Dreh).
    /// - Parameters:
    ///   - gewaehlt: das Stück, das genau die Spanne ist (ein Tipp darauf ändert nichts); nil = keins.
    ///   - spanne: wo die Griffe stehen (Anfang, Ende); nil = keine Griffe.
    public init(
        stuecke: [ClosedRange<Double>], naehte: [Double], gewaehlt: Int?, spanne: ClosedRange<Double>?,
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
        if let spanne {
            let a = spanne.lowerBound
            let e = spanne.upperBound
            let halb = min(max(mindest - griff, 0), (e - a) / 2)
            func breite(_ stelle: Int) -> Double { stuecke[stelle].upperBound - stuecke[stelle].lowerBound }
            /// Das Stück innen an der Kante (am Anfang: es beginnt dort; am Ende: es endet dort).
            func drinnen(kante: Double, anfang: Bool) -> Int? {
                stuecke.indices.first { stelle in
                    let s = stuecke[stelle]
                    return anfang ? abs(s.lowerBound - kante) <= 1 && s.upperBound > kante + 1
                        : abs(s.upperBound - kante) <= 1 && s.lowerBound < kante - 1
                }
            }
            /// Ein schmales Stück außen an der Kante (nicht das gewählte).
            func schmalDraussen(kante: Double, anfang: Bool) -> Int? {
                stuecke.indices.first { stelle in
                    let s = stuecke[stelle]
                    let trifft = anfang ? abs(s.upperBound - kante) <= 1 && s.lowerBound < kante + 1
                        : abs(s.lowerBound - kante) <= 1 && s.upperBound > kante - 1
                    return trifft && schmal(stelle)
                }
            }
            /// Innen gibt ein schmales Stück nichts her, ein anderes als das gewählte höchstens ein Viertel; außen ragt der Griff nicht
            /// über ein schmales Nachbar-Stück. Bliebe so nichts, greift er um die Kante, höchstens ein Viertel der Nachbarn breit.
            func flaeche(kante: Double, anfang: Bool) -> (von: Double, bis: Double) {
                let drin = drinnen(kante: kante, anfang: anfang)
                let draussen = schmalDraussen(kante: kante, anfang: anfang)
                var rein = halb
                if let drin, drin != gewaehlt { rein = schmal(drin) ? 0 : min(halb, breite(drin) / 4) }
                let raus = draussen == nil ? griff : 0
                if rein <= 0 && raus <= 0 {
                    let nachbarn = [drin, draussen].compactMap { $0 }.map { breite($0) / 4 }
                    let um = ([griff / 2] + nachbarn).min() ?? griff / 2
                    return (kante - um, kante + um)
                }
                return anfang ? (kante - raus, kante + rein) : (kante - rein, kante + raus)
            }
            let links = flaeche(kante: a, anfang: true)
            let rechts = flaeche(kante: e, anfang: false)
            ansprueche.append(Anspruch(ziel: .griff(.anfang), von: links.von, bis: links.bis, rang: 3, mitte: a))
            ansprueche.append(Anspruch(ziel: .griff(.ende), von: rechts.von, bis: rechts.bis, rang: 3, mitte: e))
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
