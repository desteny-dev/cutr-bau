import Foundation

// Auftrag DA16 (DA_KONZEPT 2.11, 3.8, Ungenau 3): Die Lautstärke einer Aufnahme, gemessen aus ihren Samples.
// Die App liefert nur die Samples (beim Aufnehmen oder nachträglich aus dem Film); alles Rechnen steht hier:
// Samples → Pegel (Hüllkurve, je `schrittMs` ein Wert in dBFS) → Stille-Bereiche. Woran Grenzen einrasten: `Einrasten`.
// Gespeichert wird der Pegel klein neben der Aufnahme (`AufnahmeAblage.pegelSchreiben`), nie auf dem Server.

/// Die Lautstärke einer Aufnahme: je `schrittMs` ein Wert (Effektivwert der Samples in dBFS, in halben dB, ab −96 dB).
/// Zeit 0 = Beginn der Aufnahme. Eine Minute sind 6000 Werte (6 KB, als Text etwa 8 KB).
public struct Pegel: Codable, Hashable, Sendable {
    /// Ein Wert je 10 ms.
    public static let schrittMsVorgabe = 10
    /// Der leiseste Wert (Code 0): alles darunter, auch digitale Stille.
    public static let leisesterDb = -96.0
    /// Ein Code-Schritt (dB).
    public static let schrittDb = 0.5
    /// Der lauteste Code (0 dBFS).
    public static let hoechsterCode: UInt8 = 192

    public var schrittMs: Int
    /// Je Schritt ein Code: dB = `leisesterDb` + Code · `schrittDb`.
    public var werte: [UInt8]

    public init(schrittMs: Int = Pegel.schrittMsVorgabe, werte: [UInt8]) {
        self.schrittMs = max(1, schrittMs)
        self.werte = werte
    }

    /// Wie lang die gemessene Aufnahme ist (ms).
    public var dauerMs: Int { werte.count * schrittMs }

    /// Der Wert an Stelle `i` in dBFS.
    public func db(_ i: Int) -> Double {
        Self.leisesterDb + Double(werte[i]) * Self.schrittDb
    }

    /// Der Code zu einem Wert in dBFS (gerundet, begrenzt auf −96 … 0 dB).
    public static func code(db: Double) -> UInt8 {
        guard db.isFinite else { return 0 }
        let stufe = ((db - leisesterDb) / schrittDb).rounded()
        return UInt8(min(max(stufe, 0), Double(hoechsterCode)))
    }

    /// Der Code zum Effektivwert von Samples im Bereich −1 … 1.
    public static func code(effektivwert: Double) -> UInt8 {
        guard effektivwert > 0 else { return 0 }
        return code(db: 20 * log10(effektivwert))
    }

    /// Misst Samples (mono, −1 … 1) auf einmal; dasselbe wie `PegelSammler` Stück für Stück.
    public static func messen(_ samples: [Float], abtastrate: Double, schrittMs: Int = Pegel.schrittMsVorgabe) -> Pegel {
        var sammler = PegelSammler(abtastrate: abtastrate, schrittMs: schrittMs)
        sammler.anhaengen(samples)
        return sammler.fertig()
    }

    enum CodingKeys: String, CodingKey {
        case schrittMs = "schritt_ms"
        case werte
    }

    /// Die Werte stehen als Base64-Text in der Datei (ein Byte je Wert).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let schritt = try c.decode(Int.self, forKey: .schrittMs)
        let text = try c.decode(String.self, forKey: .werte)
        guard schritt > 0, let daten = Data(base64Encoded: text) else {
            throw DecodingError.dataCorruptedError(forKey: .werte, in: c, debugDescription: "Pegel nicht lesbar")
        }
        self.init(schrittMs: schritt, werte: [UInt8](daten))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schrittMs, forKey: .schrittMs)
        try c.encode(Data(werte).base64EncodedString(), forKey: .werte)
    }
}

/// Misst Samples Stück für Stück (so, wie sie beim Aufnehmen in Puffern kommen). Reste zwischen zwei Puffern zählen
/// zum nächsten. Die Schritte folgen der Abtastrate genau (48 kHz: 480 Samples je 10 ms; 44,1 kHz: 441).
public struct PegelSammler: Hashable, Sendable {
    public let abtastrate: Double
    public let schrittMs: Int
    private var werte: [UInt8] = []
    private var summe: Double = 0
    private var imSchritt = 0
    private var gelesen = 0
    private var schrittEnde = 0

    public init(abtastrate: Double, schrittMs: Int = Pegel.schrittMsVorgabe) {
        self.abtastrate = abtastrate > 0 ? abtastrate : 1
        self.schrittMs = max(1, schrittMs)
        schrittEnde = endeVonSchritt(0)
    }

    /// Wo Schritt `k` endet (Anzahl Samples ab Beginn), mindestens ein Sample nach dem vorigen.
    private func endeVonSchritt(_ k: Int) -> Int {
        let ende = Int((Double(k + 1) * abtastrate * Double(schrittMs) / 1000).rounded())
        return max(ende, gelesen + 1)
    }

    /// Hängt Samples (mono, −1 … 1) an.
    public mutating func anhaengen<S: Sequence>(_ samples: S) where S.Element == Float {
        for s in samples {
            let wert = Double(s)
            summe += wert * wert
            imSchritt += 1
            gelesen += 1
            if gelesen >= schrittEnde { schrittSchliessen() }
        }
    }

    private mutating func schrittSchliessen() {
        werte.append(Pegel.code(effektivwert: (summe / Double(max(imSchritt, 1))).squareRoot()))
        summe = 0
        imSchritt = 0
        schrittEnde = endeVonSchritt(werte.count)
    }

    /// Die fertigen Schritte (ohne den angefangenen).
    public var pegel: Pegel { Pegel(schrittMs: schrittMs, werte: werte) }

    /// Alle Schritte; ein angefangener letzter Schritt zählt mit.
    public func fertig() -> Pegel {
        var kopie = self
        if kopie.imSchritt > 0 { kopie.schrittSchliessen() }
        return kopie.pegel
    }
}

/// Wie aus dem Pegel Stille wird. Die Schwelle kommt aus der Aufnahme selbst (das Mikrofon und der Raum ändern sich):
/// Grund = das leise Zehntel der Werte, Spitze = das laute Tausendstel (auch eine lange Aufnahme mit wenig Sprechen hat
/// eine Spitze; ein einzelnes Klicken zählt nicht); still ist, was weniger als ein Viertel des Umfangs
/// (mindestens 6 dB, höchstens 12 dB) über dem Grund liegt. Echte Stille dauert mindestens `mindestMs`: kürzere Lücken sind
/// Laute im Wort (Verschluss vor p, t, k) oder Atem zwischen zwei Wörtern.
public struct StilleMessung: Hashable, Sendable {
    /// So lang muss Stille mindestens sein (ms).
    public var mindestMs: Int
    /// Anteil der leisesten Werte, aus dem der Grund kommt.
    public var grundAnteil: Double
    /// Anteil der lautesten Werte, aus dem die Spitze kommt.
    public var spitzeAnteil: Double
    /// Liegen Spitze und Grund näher beieinander, ist nichts zu unterscheiden (nur Rauschen oder nur Sprechen): keine Stille.
    public var mindestUmfangDb: Double
    /// Die Schwelle liegt so weit über dem Grund: ein Viertel des Umfangs, mindestens …
    public var abstandMinDb: Double
    /// … höchstens so viel.
    public var abstandMaxDb: Double

    public init(mindestMs: Int, grundAnteil: Double, spitzeAnteil: Double, mindestUmfangDb: Double, abstandMinDb: Double,
                abstandMaxDb: Double) {
        self.mindestMs = mindestMs
        self.grundAnteil = grundAnteil
        self.spitzeAnteil = spitzeAnteil
        self.mindestUmfangDb = mindestUmfangDb
        self.abstandMinDb = abstandMinDb
        self.abstandMaxDb = abstandMaxDb
    }

    public static let standard = StilleMessung(mindestMs: 150, grundAnteil: 0.10, spitzeAnteil: 0.001, mindestUmfangDb: 10,
                                               abstandMinDb: 6, abstandMaxDb: 12)
}

extension Pegel {
    /// Die Schwelle in dBFS (darunter still); nil, wenn sich Stille und Sprechen nicht unterscheiden lassen.
    public func schwelleDb(_ messung: StilleMessung = .standard) -> Double? {
        guard !werte.isEmpty else { return nil }
        let geordnet = werte.sorted()
        let letzte = geordnet.count - 1
        let grundStelle = min(letzte, Int(Double(geordnet.count) * messung.grundAnteil))
        let spitzeStelle = max(0, min(letzte, Int((Double(geordnet.count) * (1 - messung.spitzeAnteil)).rounded(.up)) - 1))
        let grund = Self.leisesterDb + Double(geordnet[grundStelle]) * Self.schrittDb
        let spitze = Self.leisesterDb + Double(geordnet[spitzeStelle]) * Self.schrittDb
        let umfang = spitze - grund
        guard umfang >= messung.mindestUmfangDb else { return nil }
        return grund + min(max(umfang / 4, messung.abstandMinDb), messung.abstandMaxDb)
    }

    /// Die Stille-Bereiche, geordnet und ohne Überlappung. `abMs` = wo die Aufnahme beginnt (z. B. im Dreh); Bereiche am
    /// Anfang und Ende der Aufnahme reichen bis an deren Rand. Leer, wenn sich nichts unterscheiden lässt (`schwelleDb`).
    public func stille(abMs: Int = 0, messung: StilleMessung = .standard) -> [DrehSpanne] {
        guard let schwelle = schwelleDb(messung) else { return [] }
        let grenze = Self.code(db: schwelle)
        let mindest = max(1, Int((Double(messung.mindestMs) / Double(schrittMs)).rounded(.up)))
        var aus: [DrehSpanne] = []
        var beginn: Int?
        for i in 0...werte.count {
            let still = i < werte.count && werte[i] < grenze
            if still {
                if beginn == nil { beginn = i }
            } else if let b = beginn {
                if i - b >= mindest { aus.append(DrehSpanne(vonMs: abMs + b * schrittMs, bisMs: abMs + i * schrittMs)) }
                beginn = nil
            }
        }
        return aus
    }
}
