import Foundation

/// Stellschrauben des Abgleichs. Punkte je gehörtem Wort; der Weg mit den meisten Punkten ist die Stelle.
public struct AbgleichRegeln: Hashable, Sendable {
    /// Gehörtes Wort, das nicht im Text steht (Zwischenrede, Versprecher).
    public var zusatz = -0.5
    /// Je ausgelassenes Wort des Texts (verschluckt, nicht erkannt).
    public var auslassen = -0.4
    /// So viele Wörter dürfen ohne Sprung fehlen.
    public var hoechstensAuslassen = 4
    /// Gehört wurde etwas anderes an der erwarteten Stelle (falsch erkannt).
    public var ersetzen = -0.6
    /// Sprung an einen Satzanfang (oder sein zweites Wort). Höher als 2 Treffer: Ein einzelnes Wort springt nie.
    public var sprungSatz = 3.0
    /// Sprung mitten in einen Satz.
    public var sprung = 4.0
    /// So lange ohne passendes Wort, dann „Stelle verloren“.
    public var verlorenMs = 8000
    /// So viele passende Wörter am Anfang, dann ist ein Neustart erkannt.
    public var neustartWoerter = 3
    /// So viele Fehlgriffe darf ein Neustart unter seinen ersten Wörtern haben (sonst ist es freies Reden).
    public var neustartFehler = 1

    public init() {}

    public static let standard = AbgleichRegeln()
}

/// Wie ein Weg zum Zustand kam.
enum SchrittArt: UInt8, Sendable {
    /// Wort nicht im Text, Stelle bleibt.
    case zusatz
    /// Nächstes Wort des Texts gesagt (Ähnlichkeit ≥ 0,7).
    case treffer
    /// An der erwarteten Stelle etwas anderes gehört.
    case ersetzt
    /// Gesprungen (zurück = Neustart oder vor = übersprungen).
    case sprung
}

/// Was ein Weg mitträgt: seit wann er läuft und wie viele Treffer er hat.
struct Spur: Hashable, Sendable {
    /// Kennnummer des Laufs (neu bei jedem Sprung).
    var lauf: Int
    /// Marke, auf der der Lauf begann.
    var startMarke: Int
    var startMs: Int
    var treffer: Int
    /// Zustand, von dem aus gesprungen wurde.
    var vonZustand: Int
    var gesprungen: Bool
    var letzterTrefferMs: Int?
    /// Fehlgriffe (Zusatz, Ersetzt, Ausgelassen) nach dem Sprung, solange noch keine `neustartWoerter` Treffer da sind.
    var fruehFehler = 0

    /// Nach einem Sprung: noch in der Anfangsstrecke, in der Fehlgriffe gezählt werden.
    func anfang(_ regeln: AbgleichRegeln) -> Bool { gesprungen && treffer < regeln.neustartWoerter }
}

/// Der Abgleich Wort für Wort (Viterbi über die Zustände 0 … N = so viele Marken des Texts sind vorbei).
struct Abgleicher: Sendable {
    let folge: TextFolge
    let regeln: AbgleichRegeln
    private(set) var punkte: [Double]
    private(set) var spuren: [Spur]
    private(set) var bester: Int
    private var naechsterLauf = 1
    /// Verschiedene Wörter des Texts und je Marke die Nummer ihres Worts (spart Vergleiche).
    private let vokabeln: [Marke]
    private let vokabelNr: [Int]

    static let unmoeglich = -1e9

    init(folge: TextFolge, regeln: AbgleichRegeln, startZustand: Int = 0) {
        self.folge = folge
        self.regeln = regeln
        var nr: [String: Int] = [:]
        var vokabeln: [Marke] = []
        var vokabelNr: [Int] = []
        for m in folge.marken {
            if let i = nr[m.marke.wort] {
                vokabelNr.append(i)
            } else {
                nr[m.marke.wort] = vokabeln.count
                vokabelNr.append(vokabeln.count)
                vokabeln.append(m.marke)
            }
        }
        self.vokabeln = vokabeln
        self.vokabelNr = vokabelNr
        let n = folge.anzahl
        let start = max(0, min(startZustand, n))
        punkte = [Double](repeating: Abgleicher.unmoeglich, count: n + 1)
        punkte[start] = 0
        let leer = Spur(lauf: 0, startMarke: start, startMs: 0, treffer: 0, vonZustand: start,
                        gesprungen: false, letzterTrefferMs: nil)
        spuren = [Spur](repeating: leer, count: n + 1)
        bester = start
    }

    /// Ähnlichkeit des gehörten Worts mit jeder Marke des Texts.
    func aehnlichkeiten(_ h: Marke) -> [Double] {
        let jeWort = vokabeln.map { Normalisieren.aehnlichkeit($0, h) }
        return vokabelNr.map { jeWort[$0] }
    }

    /// Ein gehörtes Wort weiter. Gibt je Zustand Herkunft und Art zurück (für den Rückweg im Nachhinein).
    @discardableResult
    mutating func schritt(_ h: GehoerteMarke) -> (herkunft: [Int32], art: [SchrittArt]) {
        let n = folge.anzahl
        let sims = aehnlichkeiten(h.marke)
        let b = bester
        let bPunkte = punkte[b]
        var neu = [Double](repeating: Abgleicher.unmoeglich, count: n + 1)
        var neuSpuren = spuren
        var herkunft = [Int32](repeating: 0, count: n + 1)
        var arten = [SchrittArt](repeating: .zusatz, count: n + 1)
        let lauf = naechsterLauf
        naechsterLauf += n + 1

        for s in 0...n {
            var p = punkte[s] + regeln.zusatz
            var von = s
            var art = SchrittArt.zusatz
            var ausgelassen = false
            if s >= 1 {
                let sim = sims[s - 1]
                let gewinn = sim > 0 ? sim : regeln.ersetzen
                let trifft = sim >= Normalisieren.passend
                for k in 0...regeln.hoechstensAuslassen where s - 1 - k >= 0 {
                    let q = punkte[s - 1 - k] + regeln.auslassen * Double(k) + gewinn
                    if q > p {
                        p = q
                        von = s - 1 - k
                        art = trifft ? .treffer : .ersetzt
                        ausgelassen = k > 0
                    }
                }
                if trifft {
                    let m = folge.marken[s - 1]
                    let strafe = (s - 1) - m.satzAnfang <= 1 ? regeln.sprungSatz : regeln.sprung
                    let q = bPunkte - strafe + sim
                    if q > p {
                        p = q
                        von = b
                        art = .sprung
                    }
                }
            }
            neu[s] = p
            herkunft[s] = Int32(von)
            arten[s] = art
            switch art {
            case .zusatz, .ersetzt:
                var sp = spuren[von]
                if sp.anfang(regeln) { sp.fruehFehler += 1 }
                neuSpuren[s] = sp
            case .treffer:
                var sp = spuren[von]
                if ausgelassen && sp.anfang(regeln) { sp.fruehFehler += 1 }
                sp.treffer += 1
                sp.letzterTrefferMs = h.bisMs
                neuSpuren[s] = sp
            case .sprung:
                neuSpuren[s] = Spur(lauf: lauf + s, startMarke: s - 1, startMs: h.vonMs, treffer: 1,
                                    vonZustand: von, gesprungen: true, letzterTrefferMs: h.bisMs)
            }
        }
        // Angleichen, damit die Zahlen klein bleiben; der beste Zustand (bei Gleichstand der nächste zum alten).
        var neuBester = 0
        var hoechste = -Double.infinity
        for s in 0...n {
            if neu[s] > hoechste + 1e-9 || (abs(neu[s] - hoechste) <= 1e-9 && abs(s - b) < abs(neuBester - b)) {
                hoechste = neu[s]
                neuBester = s
            }
        }
        for s in 0...n { neu[s] = max(neu[s] - hoechste, Abgleicher.unmoeglich) }
        punkte = neu
        spuren = neuSpuren
        bester = neuBester
        return (herkunft, arten)
    }

    /// Setzt die Stelle von Hand auf den Anfang des Zustands `ziel`.
    mutating func setzen(_ ziel: Int, zeitMs: Int) {
        let n = folge.anzahl
        let z = max(0, min(ziel, n))
        for s in 0...n { punkte[s] = s == z ? 0 : max(punkte[s] - regeln.sprungSatz, Abgleicher.unmoeglich) }
        spuren[z] = Spur(lauf: naechsterLauf, startMarke: z, startMs: zeitMs, treffer: 0, vonZustand: z,
                         gesprungen: false, letzterTrefferMs: zeitMs)
        naechsterLauf += 1
        bester = z
    }
}

/// Ein Schritt des Wegs im Nachhinein: zu welchem Zustand das gehörte Wort führte.
struct WegSchritt: Sendable {
    let gehoert: GehoerteMarke
    let zustand: Int
    let von: Int
    let art: SchrittArt

    /// Die Marke des Texts, der das Wort zugeordnet ist (nil bei Zusatz).
    var marke: Int? { art == .zusatz ? nil : zustand - 1 }
    var trifft: Bool { art == .treffer || art == .sprung }
}

/// Abgleich im Nachhinein: der beste Weg durch alle gehörten Wörter.
enum Nachhinein {
    static func weg(folge: TextFolge, woerter: [Wort], regeln: AbgleichRegeln = .standard) -> [WegSchritt] {
        guard folge.anzahl > 0 else { return [] }
        var a = Abgleicher(folge: folge, regeln: regeln)
        var gehoert: [GehoerteMarke] = []
        var herkuenfte: [[Int32]] = []
        var arten: [[SchrittArt]] = []
        for w in woerter {
            for h in folge.gehoert(w) {
                let r = a.schritt(h)
                gehoert.append(h)
                herkuenfte.append(r.herkunft)
                arten.append(r.art)
            }
        }
        guard !gehoert.isEmpty else { return [] }
        var schritte: [WegSchritt] = []
        schritte.reserveCapacity(gehoert.count)
        var s = a.bester
        for j in stride(from: gehoert.count - 1, through: 0, by: -1) {
            let von = Int(herkuenfte[j][s])
            schritte.append(WegSchritt(gehoert: gehoert[j], zustand: s, von: von, art: arten[j][s]))
            s = von
        }
        return schritte.reversed()
    }
}
