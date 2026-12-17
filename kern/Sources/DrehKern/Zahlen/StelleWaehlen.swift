import Foundation

/// Was zu einer gewählten Stelle der Kurve gehört (für die Leiste „Skript“, Auftrag S33).
public struct GewaehlteStelle: Hashable, Sendable {
    public var filmMs: Int
    /// Der Teil an dieser Stelle; nil, wenn die Liste dort nichts hat.
    public var teilId: Kennung?
    public var titel: String?
    /// Anteil der Zuschauer dort; nil ohne Kurve.
    public var anteilPromille: Double?
    /// „61 %“
    public var anteilText: String?
    /// Der Satz, der dort ungefähr gesprochen wird; nil ohne Text.
    public var satz: String?
}

extension Zahlen {
    /// Zu einer Film-Zeit: der Teil, der Anteil dort und der Satz, der dort ungefähr gesprochen wird.
    /// Der Text des Teils wird nach Wörtern gleichmäßig über seine Dauer verteilt (über alle Stücke des Teils).
    /// An der Grenze zweier Stücke gilt das spätere; das Ende des letzten Stücks gehört noch dazu.
    public static func stelle(filmMs: Int, stellen: [FilmStelle], kurve: KurveImFilm?) -> GewaehlteStelle {
        var ergebnis = GewaehlteStelle(filmMs: filmMs)
        if let kurve {
            let anteil = kurve.anteil(beiMs: filmMs)
            ergebnis.anteilPromille = anteil
            ergebnis.anteilText = ZahlenText.prozent(promille: anteil)
        }
        let geordnet = geordnetNachZeit(stellen).filter { $0.dauerMs > 0 }
        var getroffen = geordnet.last { $0.vonMs <= filmMs && filmMs < $0.bisMs }
        if getroffen == nil, let letztes = geordnet.max(by: { $0.bisMs < $1.bisMs }), letztes.bisMs == filmMs {
            getroffen = letztes
        }
        guard let stelle = getroffen else { return ergebnis }
        ergebnis.teilId = stelle.teilId
        ergebnis.titel = stelle.titel

        // Stelle im Teil: Dauer der früheren Stücke desselben Teils plus Abstand vom Beginn dieses Stücks.
        let stuecke = geordnet.filter { $0.teilId == stelle.teilId }
        let gesamt = stuecke.reduce(0) { $0 + $1.dauerMs }
        let davor = stuecke.filter { $0.vonMs < stelle.vonMs }.reduce(0) { $0 + $1.dauerMs }
        let imTeil = davor + min(max(filmMs - stelle.vonMs, 0), stelle.dauerMs)
        ergebnis.satz = satz(saetze: stelle.saetze, anteil: gesamt > 0 ? Double(imTeil) / Double(gesamt) : 0)
        return ergebnis
    }

    /// Der Satz an einem Anteil 0…1 des Textes, nach Wörtern gezählt (`PlanRechnung.woerter(in:)`); nil ohne Wörter.
    static func satz(saetze: [String], anteil: Double) -> String? {
        let mitWoertern = saetze.map { satz in
            (satz: satz, woerter: PlanRechnung.woerter(in: satz))
        }.filter { $0.woerter > 0 }
        let summe = mitWoertern.reduce(0) { $0 + $1.woerter }
        guard summe > 0 else { return nil }
        let ziel = min(max(anteil, 0), 1) * Double(summe)
        var bisher = 0
        for eintrag in mitWoertern {
            bisher += eintrag.woerter
            if ziel < Double(bisher) { return eintrag.satz }
        }
        return mitWoertern.last?.satz
    }
}
