import Foundation

// Auftrag FP (Nachtrag 1): die Höhen der Zonen auf der Film-Seite und die Regel, wie ein Griff schiebt. Die Regel steht nur hier
// (`ZonenSchub`); die Aufnahme-Zonen (`AufnahmeZonen.gezogen`) rechnen mit ihr.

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

/// Die drei Zonen der Film-Seite mit Plan (Nachtrag 2): Bild, Text, Timeline, dazwischen je ein Griff.
public struct FilmZonen: Hashable, Sendable, Codable {
    public var bild: Double
    public var text: Double
    public var timeline: Double

    /// Mindesthöhen (pt): ein Streifen Bild, zwei Zeilen Text, die Timeline mit zwei Reihen.
    public static let mindestBild = 120.0
    public static let mindestText = 72.0
    public static let mindestTimeline = 88.0

    /// Die Griffe von oben.
    public enum Griff: Int, Hashable, Sendable, CaseIterable {
        case bildText
        case textTimeline
    }

    public init(bild: Double, text: Double, timeline: Double) {
        self.bild = bild
        self.text = text
        self.timeline = timeline
    }

    public var gesamt: Double { bild + text + timeline }

    /// Auftrag WG: wie weit die Tippfläche eines Griffs (Höhe `tipp`) über seine Lücke (Höhe `luecke`) nach oben und unten hinausragt.
    /// Der Griff direkt über der Timeline ragt nur nach oben: Darunter liegt die schmale Kapitel-Zeile, die sonst fast ganz unter
    /// seiner Tippfläche läge (Rundgang Build 16, Bild 009: das Kapitel ließ sich nicht antippen, die Spanne über den ganzen Plan ging
    /// nicht). Die anderen Griffe ragen nach beiden Seiten gleich weit.
    public static func tippUeberstand(_ griff: Griff, mitText: Bool, tipp: Double, luecke: Double) -> (oben: Double, unten: Double) {
        let mehr = max(0, tipp - luecke)
        let ueberTimeline = griff == .textTimeline || !mitText
        return ueberTimeline ? (mehr, 0) : (mehr / 2, mehr / 2)
    }

    /// Am Anfang: das Bild groß (gut die Hälfte), der Text ein Viertel, die Timeline den Rest; ohne Text bekommt das Bild dessen Platz.
    public static func start(gesamt: Double, mitText: Bool) -> FilmZonen {
        let text = mitText ? gesamt * 0.24 : 0
        let timeline = gesamt * 0.2
        return geklemmt(FilmZonen(bild: gesamt - text - timeline, text: text, timeline: timeline), mitText: mitText)
    }

    /// Ein Griff wird um `um` pt gezogen (Regel: `ZonenSchub`). Ohne Text gibt es nur den Griff zwischen Bild und Timeline.
    public func gezogen(_ griff: Griff, um: Double, mitText: Bool) -> FilmZonen {
        if !mitText {
            let neu = ZonenSchub.gezogen(hoehen: [bild, timeline], mindest: [Self.mindestBild, Self.mindestTimeline], griff: 0, um: um)
            return FilmZonen(bild: neu[0], text: 0, timeline: neu[1])
        }
        let neu = ZonenSchub.gezogen(hoehen: [bild, text, timeline],
                                     mindest: [Self.mindestBild, Self.mindestText, Self.mindestTimeline], griff: griff.rawValue, um: um)
        return FilmZonen(bild: neu[0], text: neu[1], timeline: neu[2])
    }

    /// Gemerkte Höhen auf neuen Platz (Nachtrag 3 zu FP: ein Tipp, die Info-Zone oder eine neue Text-Zone werfen selbst gezogene
    /// Höhen nicht um): Text und Timeline behalten ihren Anteil, das Bild bekommt den Rest. Fällt der Text weg, geht sein Platz ans
    /// Bild; kommt er dazu, nimmt er dem Bild seinen Anfangs-Anteil.
    public func angepasst(gesamt neu: Double, mitText: Bool) -> FilmZonen {
        let alt = gesamt
        guard alt > 0, neu > 0 else { return Self.start(gesamt: max(0, neu), mitText: mitText) }
        let faktor = neu / alt
        let timeline = timeline * faktor
        var text = text * faktor
        if !mitText {
            text = 0
        } else if text == 0 {
            text = neu * 0.24
        }
        return Self.geklemmt(FilmZonen(bild: neu - text - timeline, text: text, timeline: timeline), mitText: mitText)
    }

    /// Reicht die Höhe nicht für alle Mindesthöhen, werden sie im gleichen Verhältnis kleiner.
    static func geklemmt(_ z: FilmZonen, mitText: Bool) -> FilmZonen {
        let minText = mitText ? mindestText : 0
        let mindest = mindestBild + minText + mindestTimeline
        let gesamt = z.gesamt
        if gesamt <= mindest {
            let faktor = gesamt > 0 ? gesamt / mindest : 0
            return FilmZonen(bild: mindestBild * faktor, text: minText * faktor, timeline: max(0, gesamt - (mindestBild + minText) * faktor))
        }
        let timeline = max(z.timeline, mindestTimeline)
        let text = mitText ? max(z.text, minText) : 0
        return FilmZonen(bild: gesamt - text - timeline, text: text, timeline: timeline)
    }
}

/// Was sich die Film-Seite über Schließen und Neustart merkt (Nachtrag 3 zu FP): Schriftgröße, Kamera, Höhen der Bereiche,
/// Bildhilfen, seit FP2 der Maßstab der Timeline. Gespeichert als JSON; was fehlt oder nicht passt, nimmt den Standard.
public struct FilmMerker: Hashable, Sendable, Codable {
    public var schriftStufe: Int
    public var kameraSeite: KameraSeite
    public var zonen: FilmZonen?
    public var bildHilfen: [AufnahmeBildHilfe]

    public static let speicherSchluessel = "film_seite_merker"

    /// Auftrag FP2: der Maßstab der Timeline (Punkte je Sekunde, `SchnittMassstab`); gilt auf Dreh und Schnitt gleich.
    public var punkteJeSekunde: Double

    public init(schriftStufe: Int = 1, kameraSeite: KameraSeite = .vorn, zonen: FilmZonen? = nil, bildHilfen: [AufnahmeBildHilfe] = [],
                punkteJeSekunde: Double = SchnittMassstab.anfang) {
        self.schriftStufe = min(max(schriftStufe, 0), 2)
        self.kameraSeite = kameraSeite
        self.zonen = zonen
        self.bildHilfen = bildHilfen
        self.punkteJeSekunde = SchnittMassstab(punkteJeSekunde: punkteJeSekunde).punkteJeSekunde
    }

    /// Der gemerkte Maßstab (in den Grenzen von `SchnittMassstab`).
    public var massstab: SchnittMassstab {
        get { SchnittMassstab(punkteJeSekunde: punkteJeSekunde) }
        set { punkteJeSekunde = newValue.punkteJeSekunde }
    }

    private enum Schluessel: String, CodingKey { case schriftStufe, kameraSeite, zonen, bildHilfen, punkteJeSekunde }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Schluessel.self)
        let stufe = (try? c.decodeIfPresent(Int.self, forKey: .schriftStufe)) ?? nil
        let seite = (try? c.decodeIfPresent(KameraSeite.self, forKey: .kameraSeite)) ?? nil
        let zonen = (try? c.decodeIfPresent(FilmZonen.self, forKey: .zonen)) ?? nil
        let roh = (try? c.decodeIfPresent([String].self, forKey: .bildHilfen)) ?? nil
        let punkte = (try? c.decodeIfPresent(Double.self, forKey: .punkteJeSekunde)) ?? nil
        self.init(schriftStufe: stufe ?? 1, kameraSeite: seite ?? .vorn, zonen: zonen,
                  bildHilfen: (roh ?? []).compactMap { AufnahmeBildHilfe(rawValue: $0) },
                  punkteJeSekunde: punkte.flatMap { $0.isFinite ? $0 : nil } ?? SchnittMassstab.anfang)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Schluessel.self)
        try c.encode(schriftStufe, forKey: .schriftStufe)
        try c.encode(kameraSeite, forKey: .kameraSeite)
        try c.encodeIfPresent(zonen, forKey: .zonen)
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
