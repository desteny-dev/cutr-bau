import Foundation

// Auftrag FP (Nachtrag 1): die Regel, wie ein Griff zwischen Zonen schiebt (`ZonenSchub`; die Aufnahme-Zonen `AufnahmeZonen.gezogen`
// rechnen mit ihr), und was sich die Film-Seite merkt. Wo auf der Dreh-Seite was steht, sagt seit Auftrag DR `DrehAufteilung`.

/// Wie ein Griff zwischen Zonen schiebt: Zuerst wird der Nachbar kleiner; ist er am kleinsten, schiebt der Griff den nächsten Griff vor
/// sich her und nimmt dem übernächsten Bereich den Platz, in beide Richtungen. Keine Zone wird kleiner als ihre Mindestgröße, die Summe
/// bleibt gleich. Gerechnet wird immer ab dem Beginn des Zugs: Zieht man zurück, steht alles wieder wie vorher.
public enum ZonenSchub {
    /// - Parameters:
    ///   - hoehen: die Höhen der Zonen von oben (beim Beginn des Zugs).
    ///   - mindest: je Zone die Mindesthöhe (gleich viele wie `hoehen`).
    ///   - griff: der Griff unter Zone `griff` (0 = zwischen der ersten und der zweiten).
    ///   - um: so weit ist gezogen (pt, positiv = nach unten).
    public static func gezogen(hoehen: [Double], mindest: [Double], griff: Int, um: Double) -> [Double] {
        guard hoehen.count >= 2, mindest.count == hoehen.count, hoehen.indices.dropLast().contains(griff) else { return hoehen }
        let summe = hoehen.reduce(0, +)
        // Die Grenzen von oben (unter jeder Zone außer der letzten).
        var grenzen: [Double] = []
        var bisher = 0.0
        for hoehe in hoehen.dropLast() {
            bisher += hoehe
            grenzen.append(bisher)
        }
        let oben = mindest[...griff].reduce(0, +)
        let unten = summe - mindest[(griff + 1)...].reduce(0, +)
        grenzen[griff] = min(max(grenzen[griff] + um, oben), max(oben, unten))
        // Nach unten: jede folgende Grenze mindestens so weit unter der vorigen, wie die Zone dazwischen braucht.
        var k = griff + 1
        while k < grenzen.count {
            grenzen[k] = max(grenzen[k], grenzen[k - 1] + mindest[k])
            k += 1
        }
        // Nach oben: jede vorige Grenze mindestens so weit über der nächsten.
        k = griff - 1
        while k >= 0 {
            grenzen[k] = min(grenzen[k], grenzen[k + 1] - mindest[k + 1])
            k -= 1
        }
        var neu: [Double] = []
        var vorher = 0.0
        for grenze in grenzen {
            neu.append(grenze - vorher)
            vorher = grenze
        }
        neu.append(summe - vorher)
        return neu
    }
}

/// Was sich die Film-Seite über Schließen und Neustart merkt (Nachtrag 3 zu FP): Größe des Textes, Kamera, Stand der zwei Griffe,
/// Bildhilfen, seit FP2 der Maßstab der Timeline. Gespeichert als JSON; was fehlt oder nicht passt, nimmt den Standard.
public struct FilmMerker: Hashable, Sendable, Codable {
    /// Auftrag DR: So viel größer oder kleiner als vorgesehen steht der Text (zwei Finger); 1 = wie vorgesehen.
    public var textFaktor: Double
    public var kameraSeite: KameraSeite
    /// Auftrag DR: Bild und Timeline, wie sie zuletzt gezogen wurden.
    public var griffe: DrehGriffe
    public var bildHilfen: [AufnahmeBildHilfe]

    public static let speicherSchluessel = "film_seite_merker"

    /// Auftrag FP2: der Maßstab der Timeline (Punkte je Sekunde, `SchnittMassstab`); gilt auf Dreh und Schnitt gleich.
    public var punkteJeSekunde: Double

    /// Kleiner und größer wird der Text nicht (bei der kleinsten Größe bleibt auch der ruhige Text lesbar).
    public static let textKleinst = 0.75
    public static let textGroesst = 2.2

    /// Zwei Finger am Text: die neue Größe aus der beim Beginn der Geste, in den Grenzen.
    public static func textGezogen(_ anfang: Double, um: Double) -> Double {
        let neu = anfang * um
        guard neu.isFinite else { return 1 }
        return min(max(neu, textKleinst), textGroesst)
    }

    public init(textFaktor: Double = 1, kameraSeite: KameraSeite = .vorn, griffe: DrehGriffe = DrehGriffe(),
                bildHilfen: [AufnahmeBildHilfe] = [], punkteJeSekunde: Double = SchnittMassstab.anfang) {
        self.textFaktor = Self.textGezogen(textFaktor, um: 1)
        self.kameraSeite = kameraSeite
        self.griffe = griffe
        self.bildHilfen = bildHilfen
        self.punkteJeSekunde = SchnittMassstab(punkteJeSekunde: punkteJeSekunde).punkteJeSekunde
    }

    /// Der gemerkte Maßstab (in den Grenzen von `SchnittMassstab`).
    public var massstab: SchnittMassstab {
        get { SchnittMassstab(punkteJeSekunde: punkteJeSekunde) }
        set { punkteJeSekunde = newValue.punkteJeSekunde }
    }

    private enum Schluessel: String, CodingKey { case textFaktor, schriftStufe, kameraSeite, griffe, bildHilfen, punkteJeSekunde }

    /// Vor Auftrag DR gab es drei Stufen (0 klein, 1 normal, 2 groß): so groß ist jede heute.
    static func faktor(alteStufe: Int) -> Double {
        switch alteStufe {
        case ..<1: return 0.85
        case 1: return 1
        default: return 1.25
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Schluessel.self)
        let faktor = (try? c.decodeIfPresent(Double.self, forKey: .textFaktor)) ?? nil
        let stufe = (try? c.decodeIfPresent(Int.self, forKey: .schriftStufe)) ?? nil
        let seite = (try? c.decodeIfPresent(KameraSeite.self, forKey: .kameraSeite)) ?? nil
        let griffe = (try? c.decodeIfPresent(DrehGriffe.self, forKey: .griffe)) ?? nil
        let roh = (try? c.decodeIfPresent([String].self, forKey: .bildHilfen)) ?? nil
        let punkte = (try? c.decodeIfPresent(Double.self, forKey: .punkteJeSekunde)) ?? nil
        self.init(textFaktor: faktor ?? stufe.map { Self.faktor(alteStufe: $0) } ?? 1, kameraSeite: seite ?? .vorn,
                  griffe: griffe ?? DrehGriffe(), bildHilfen: (roh ?? []).compactMap { AufnahmeBildHilfe(rawValue: $0) },
                  punkteJeSekunde: punkte.flatMap { $0.isFinite ? $0 : nil } ?? SchnittMassstab.anfang)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Schluessel.self)
        try c.encode(textFaktor, forKey: .textFaktor)
        try c.encode(kameraSeite, forKey: .kameraSeite)
        try c.encode(griffe, forKey: .griffe)
        try c.encode(bildHilfen.map { $0.rawValue }, forKey: .bildHilfen)
        try c.encode(punkteJeSekunde, forKey: .punkteJeSekunde)
    }

    /// Aus den gespeicherten Daten; nil oder kaputt = Standard.
    public static func lesen(_ daten: Data?) -> FilmMerker {
        guard let daten, let merker = try? JSONDecoder().decode(FilmMerker.self, from: daten) else { return FilmMerker() }
        return merker
    }

    public var daten: Data? { try? JSONEncoder().encode(self) }
}
