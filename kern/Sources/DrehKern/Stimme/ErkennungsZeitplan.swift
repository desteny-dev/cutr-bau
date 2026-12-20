import Foundation

// Auftrag G1 (A3): Die Erkennung soll ein gesprochenes Wort in unter 1 s melden. Dafür steht hier,
// - wann welcher Schritt der Erkennung läuft (alles Langsame schon beim Öffnen der Seite, beim Start nur noch der Einlass),
// - wie die Zeit gemessen wird (wo sie bleibt: Strecken zwischen den Schritten, Verzug je Wort),
// - wie Wörter ihre Zeit bekommen, wenn die Erkennung für ein Stück keine Zeit meldet (sonst fielen sie weg).

/// Wann ein Schritt der Erkennung läuft.
public enum ErkennungsZeitpunkt: String, Codable, Hashable, Sendable {
    /// Beim Öffnen der Dreh-Seite (darf dauern; die Seite bleibt bedienbar).
    case seiteOffen = "seite_offen"
    /// Beim Tipp auf Start (muss sofort gehen).
    case start
    /// Während der Aufnahme (gemessen, nicht gewartet).
    case laufend
}

/// Die Schritte der Erkennung, in ihrer Reihenfolge.
public enum ErkennungsSchritt: String, Codable, Hashable, Sendable, CaseIterable {
    /// Erlaubnis für Spracherkennung (und Mikrofon).
    case erlaubnis
    /// Sprachpaket da (einmal laden, braucht Netz).
    case sprachpaket
    /// Erkenner gebaut und vorbereitet.
    case analysator
    /// Tipp auf Start.
    case startGetippt = "start_getippt"
    /// Der Ton fließt in die Erkennung.
    case einlass
    /// Der erste Ton kam an.
    case ersterTon = "erster_ton"
    /// Das erste vorläufige Ergebnis kam.
    case erstesVorlaeufig = "erstes_vorlaeufig"
    /// Das erste Wort ging an das Mitlesen.
    case erstesWort = "erstes_wort"

    public var wann: ErkennungsZeitpunkt {
        switch self {
        case .erlaubnis, .sprachpaket, .analysator: return .seiteOffen
        case .startGetippt, .einlass: return .start
        case .ersterTon, .erstesVorlaeufig, .erstesWort: return .laufend
        }
    }
}

/// Eine Strecke zwischen zwei gemessenen Schritten.
public struct ErkennungsStrecke: Hashable, Sendable {
    public var von: ErkennungsSchritt
    public var bis: ErkennungsSchritt
    public var ms: Int
}

/// Was die Erkennung beim Dreh gemessen hat (Uhr in ms, irgendeine fortlaufende Uhr).
public struct ErkennungsMessung: Codable, Hashable, Sendable {
    /// Ziel: ein Wort ist spätestens so lange nach seinem Ende gemeldet (ms).
    public static let zielMs = 1000

    /// Uhr je Schritt (nur der erste Zeitpunkt zählt).
    public private(set) var punkte: [String: Int] = [:]
    /// Verzug je gemeldetem Wort: Uhr beim Melden minus Uhr am Ende des Worts (ms, nie unter 0).
    public private(set) var verzuegeMs: [Int] = []

    public init() {}

    /// Merkt den Zeitpunkt eines Schritts; ein zweites Mal ändert nichts.
    public mutating func merken(_ schritt: ErkennungsSchritt, uhrMs: Int) {
        if punkte[schritt.rawValue] == nil { punkte[schritt.rawValue] = uhrMs }
    }

    public func zeit(_ schritt: ErkennungsSchritt) -> Int? { punkte[schritt.rawValue] }

    /// Ein Wort kam beim Mitlesen an. `tonAnfangUhrMs`: Uhr, zu der der Ton begann, den die Erkennung bekommt
    /// (die Zeiten des Worts zählen ab dort).
    public mutating func wortGemeldet(_ wort: Wort, uhrMs: Int, tonAnfangUhrMs: Int) {
        merken(.erstesWort, uhrMs: uhrMs)
        verzuegeMs.append(max(0, uhrMs - (tonAnfangUhrMs + wort.bisMs)))
    }

    /// Die Strecken zwischen zeitlich aufeinanderfolgenden gemessenen Schritten (gleiche Zeit: Reihenfolge wie
    /// `ErkennungsSchritt`). War beim Start noch nichts vorbereitet, liegen Erlaubnis, Sprachpaket und Erkenner nach dem
    /// Tipp auf Start; dann zeigen die Strecken, welcher dieser Schritte den Start aufhielt.
    public var strecken: [ErkennungsStrecke] {
        let ungeordnet = ErkennungsSchritt.allCases.compactMap { s in zeit(s).map { (s, $0) } }
        let gemessen = ungeordnet.enumerated().sorted { a, b in
            a.element.1 != b.element.1 ? a.element.1 < b.element.1 : a.offset < b.offset
        }.map { $0.element }
        guard gemessen.count > 1 else { return [] }
        var liste: [ErkennungsStrecke] = []
        for i in 1..<gemessen.count {
            liste.append(ErkennungsStrecke(von: gemessen[i - 1].0, bis: gemessen[i].0, ms: gemessen[i].1 - gemessen[i - 1].1))
        }
        return liste
    }

    /// Wo die meiste Zeit bleibt.
    public var groessteStrecke: ErkennungsStrecke? {
        strecken.max { $0.ms < $1.ms }
    }

    /// Mittlerer Verzug je Wort (Median, ms); nil ohne Wörter.
    public var verzugMitteMs: Int? {
        guard !verzuegeMs.isEmpty else { return nil }
        let sortiert = verzuegeMs.sorted()
        return sortiert[sortiert.count / 2]
    }

    public var verzugHoechstMs: Int? { verzuegeMs.max() }

    /// Vom Tipp auf Start bis der Ton in die Erkennung fließt (ms).
    public var startBisEinlassMs: Int? {
        guard let a = zeit(.startGetippt), let b = zeit(.einlass) else { return nil }
        return b - a
    }

    /// Im Ziel: Der Start wartet nicht auf die Erkennung (unter `zielMs`) und der mittlere Verzug je Wort ist unter `zielMs`.
    /// nil, solange es noch kein Wort gibt.
    public var imZiel: Bool? {
        guard let mitte = verzugMitteMs else { return nil }
        let startOk = (startBisEinlassMs ?? 0) < Self.zielMs
        return startOk && mitte < Self.zielMs
    }

    /// Eine Zeile für die Probe und das Protokoll, z. B. „Wort nach 420 ms (höchstens 900) · Start → Ton 30 ms · längste Strecke …“.
    public var zeile: String {
        var teile: [String] = []
        if let mitte = verzugMitteMs, let hoechst = verzugHoechstMs {
            teile.append("Wort nach \(mitte) ms (höchstens \(hoechst))")
        } else {
            teile.append("noch kein Wort")
        }
        if let s = startBisEinlassMs { teile.append("Start → Ton \(s) ms") }
        if let g = groessteStrecke { teile.append("längste Strecke \(g.von.rawValue) → \(g.bis.rawValue) \(g.ms) ms") }
        return teile.joined(separator: " · ")
    }
}

/// Wörter mit Zeit aus den Stücken eines Erkennungs-Ergebnisses.
public enum WortZeiten {
    /// Ein Stück Text der Erkennung; ohne Zeit, wenn die Erkennung für dieses Stück keine meldet.
    public struct Stueck: Hashable, Sendable {
        public var text: String
        public var vonMs: Int?
        public var bisMs: Int?

        public init(text: String, vonMs: Int? = nil, bisMs: Int? = nil) {
            self.text = text
            self.vonMs = vonMs
            self.bisMs = bisMs
        }

        var hatZeit: Bool { vonMs != nil && bisMs != nil }
    }

    /// Teilt ein Stück Text in Wörter; die Zeit `vonMs` … `bisMs` wird gleichmäßig verteilt. Leere Stücke ergeben nichts.
    public static func verteilen(text: String, vonMs: Int, bisMs: Int) -> [Wort] {
        let teile = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !teile.isEmpty else { return [] }
        let bis = max(bisMs, vonMs)
        let gesamt = bis - vonMs
        var liste: [Wort] = []
        for (i, teil) in teile.enumerated() {
            let a = vonMs + gesamt * i / teile.count
            let b = vonMs + gesamt * (i + 1) / teile.count
            liste.append(Wort(wort: teil, vonMs: a, bisMs: b))
        }
        return liste
    }

    /// Alle Wörter eines Ergebnisses. Stücke mit Zeit behalten sie. Stücke ohne Zeit bekommen die Lücke zwischen dem
    /// Ende des Stücks davor und dem Anfang des Stücks danach (am Rand: Anfang bzw. Ende des ganzen Ergebnisses).
    public static func woerter(stuecke: [Stueck], ergebnisVonMs: Int, ergebnisBisMs: Int) -> [Wort] {
        var liste: [Wort] = []
        var i = 0
        var letztesEnde = ergebnisVonMs
        while i < stuecke.count {
            let s = stuecke[i]
            if let von = s.vonMs, let bis = s.bisMs {
                liste += verteilen(text: s.text, vonMs: von, bisMs: bis)
                letztesEnde = max(letztesEnde, bis)
                i += 1
                continue
            }
            // Die Folge der Stücke ohne Zeit sammeln.
            var text = ""
            var j = i
            while j < stuecke.count, !stuecke[j].hatZeit {
                text += stuecke[j].text
                j += 1
            }
            let naechsterAnfang = j < stuecke.count ? (stuecke[j].vonMs ?? ergebnisBisMs) : ergebnisBisMs
            liste += verteilen(text: text, vonMs: letztesEnde, bisMs: max(letztesEnde, naechsterAnfang))
            i = j
        }
        return liste
    }
}
