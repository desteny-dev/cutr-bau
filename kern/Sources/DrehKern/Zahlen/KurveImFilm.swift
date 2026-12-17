import Foundation

/// Ein Stück des Films: welcher Teil von wann bis wann zu sehen ist (Film-Zeit in ms).
/// Die Liste kommt aus dem Rohschnitt, sonst aus den Plan-Dauern des Streifens. Ein Teil darf mehrere Stücke
/// haben (z. B. Schnitt zwischen zwei Kameras).
public struct FilmStelle: Hashable, Sendable {
    public var vonMs: Int
    public var bisMs: Int
    public var teilId: Kennung
    public var titel: String
    /// Der Text des Teils in Sätzen (wie `Teil.text`); für „Stelle wählen“.
    public var saetze: [String]
    /// Die Kamera, falls bekannt.
    public var kamera: KameraBuchstabe?

    public init(
        vonMs: Int, bisMs: Int, teilId: Kennung, titel: String, saetze: [String] = [],
        kamera: KameraBuchstabe? = nil
    ) {
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.teilId = teilId
        self.titel = titel
        self.saetze = saetze
        self.kamera = kamera
    }

    public var dauerMs: Int { max(0, bisMs - vonMs) }
}

/// Ein Punkt der Kurve zum Zeichnen.
public struct KurvenStelle: Hashable, Sendable {
    /// Film-Zeit (gestreckt) bzw. Zeit der Kurve (wenn die Länge abweicht).
    public var filmMs: Int
    public var anteilPromille: Int

    public init(filmMs: Int, anteilPromille: Int) {
        self.filmMs = filmMs
        self.anteilPromille = anteilPromille
    }
}

/// Anteil der Zuschauer am Anfang und am Ende eines Teils.
public struct TeilAnteil: Hashable, Sendable {
    public var teilId: Kennung
    public var titel: String
    /// Erstes und letztes Stück des Teils im Film.
    public var vonMs: Int
    public var bisMs: Int
    public var anfangPromille: Int
    public var endePromille: Int
}

/// Die Kurve auf der Zeit des Films.
public struct KurveImFilm: Hashable, Sendable {
    /// true: auf die Film-Zeit gestreckt. false: „Länge weicht ab“ (mehr als 15 %), die Kurve behält ihre Zeit.
    public var gestreckt: Bool
    /// Länge der Zeit-Achse: Film (gestreckt) bzw. Kurve.
    public var laengeMs: Int
    /// Nach Zeit geordnet.
    public var punkte: [KurvenStelle]
    /// Je Teil (in Film-Reihenfolge) der Anteil am Anfang und am Ende; leer, wenn die Länge abweicht.
    public var teile: [TeilAnteil]

    public var laengeWeichtAb: Bool { !gestreckt }

    /// Anteil (Promille) an einer Stelle, zwischen zwei Punkten gerade verbunden;
    /// vor dem ersten und nach dem letzten Punkt gilt dessen Wert.
    public func anteil(beiMs zeit: Double) -> Double {
        guard let erster = punkte.first else { return 0 }
        if zeit <= Double(erster.filmMs) { return Double(erster.anteilPromille) }
        for index in 1..<max(1, punkte.count) {
            let b = punkte[index]
            guard zeit <= Double(b.filmMs) else { continue }
            let a = punkte[index - 1]
            let breite = Double(b.filmMs - a.filmMs)
            guard breite > 0 else { return Double(b.anteilPromille) }
            let anteil = (zeit - Double(a.filmMs)) / breite
            return Double(a.anteilPromille) + anteil * Double(b.anteilPromille - a.anteilPromille)
        }
        return Double(punkte[punkte.count - 1].anteilPromille)
    }

    public func anteil(beiMs zeit: Int) -> Double { anteil(beiMs: Double(zeit)) }
}

extension Zahlen {
    /// Weicht die Länge des veröffentlichten Videos höchstens so viel (Anteil der Listen-Länge) ab, wird gestreckt.
    public static let streckenBis = 0.15

    /// Länge der Liste: Ende des letzten Stücks.
    public static func laengeMs(_ stellen: [FilmStelle]) -> Int {
        stellen.map(\.bisMs).max() ?? 0
    }

    /// Legt die Kurve auf die Film-Zeit. Weicht die Länge des Videos höchstens 15 % von der Länge der Liste ab,
    /// wird die Kurve gleichmäßig auf die Film-Zeit gestreckt; sonst behält sie ihre eigene Zeit.
    /// nil, wenn die Kurve keine Punkte hat.
    public static func kurveImFilm(_ kurve: ZuschauerKurve, stellen: [FilmStelle]) -> KurveImFilm? {
        guard !kurve.punkte.isEmpty else { return nil }
        let liste = laengeMs(stellen)
        let video = kurve.dauerMs
        // |video − liste| ≤ 15 % von liste, in ganzen Zahlen gerechnet.
        let gestreckt = liste > 0 && video > 0 && 100 * abs(video - liste) <= 15 * liste
        let geordnet = kurve.punkte.enumerated()
            .sorted { $0.element.stelleMs != $1.element.stelleMs ? $0.element.stelleMs < $1.element.stelleMs : $0.offset < $1.offset }
            .map(\.element)
        let punkte = geordnet.map { punkt -> KurvenStelle in
            let zeit = gestreckt ? (2 * punkt.stelleMs * liste + video) / (2 * video) : punkt.stelleMs
            return KurvenStelle(filmMs: zeit, anteilPromille: punkt.anteilPromille)
        }
        var ergebnis = KurveImFilm(
            gestreckt: gestreckt, laengeMs: gestreckt ? liste : max(0, video), punkte: punkte, teile: [])
        guard gestreckt else { return ergebnis }

        // Je Teil: erstes und letztes Stück, Reihenfolge nach dem ersten Auftreten im Film.
        var reihenfolge: [Kennung] = []
        var bereiche: [Kennung: (titel: String, von: Int, bis: Int)] = [:]
        for stelle in geordnetNachZeit(stellen) where stelle.dauerMs > 0 {
            if let alt = bereiche[stelle.teilId] {
                bereiche[stelle.teilId] = (alt.titel, min(alt.von, stelle.vonMs), max(alt.bis, stelle.bisMs))
            } else {
                reihenfolge.append(stelle.teilId)
                bereiche[stelle.teilId] = (stelle.titel, stelle.vonMs, stelle.bisMs)
            }
        }
        ergebnis.teile = reihenfolge.compactMap { id in
            guard let b = bereiche[id] else { return nil }
            return TeilAnteil(
                teilId: id, titel: b.titel, vonMs: b.von, bisMs: b.bis,
                anfangPromille: gerundet(ergebnis.anteil(beiMs: b.von)),
                endePromille: gerundet(ergebnis.anteil(beiMs: b.bis)))
        }
        return ergebnis
    }

    // MARK: Hilfen

    /// Stücke nach Beginn geordnet, bei gleichem Beginn in Listen-Reihenfolge.
    static func geordnetNachZeit(_ stellen: [FilmStelle]) -> [FilmStelle] {
        stellen.enumerated()
            .sorted { $0.element.vonMs != $1.element.vonMs ? $0.element.vonMs < $1.element.vonMs : $0.offset < $1.offset }
            .map(\.element)
    }

    /// Kaufmännisch auf eine ganze Zahl.
    static func gerundet(_ wert: Double) -> Int {
        guard wert.isFinite else { return 0 }
        return Int(wert.rounded(.toNearestOrAwayFromZero))
    }
}
