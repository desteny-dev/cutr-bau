import Foundation

// Auftrag DR: die Takes der Dreh-Seite (`plan/soll_dreh/soll_5`). Ein Tipp auf das Take-Feld zeigt statt des Textes die Takes am Zeiger:
// der neueste oben, der Kreis sagt „im Film“, unsichere Takes haben einen Punkt und Worte. Was gilt, sagt überall dieselbe Regel
// (`TakeLage`, `GeltendeTakes`); hier steht nur, was die Seite davon zeigt.

/// Eine Zeile der Take-Liste.
public struct DrehTakeZeile: Hashable, Sendable, Identifiable {
    /// Dreh, Clip und Anfang: Jeder Take hat eine, auch ohne eigene Kennung.
    public var id: String
    /// Die feste Kennung des Takes; nil bei einem Take ohne (Dreh mit Kameras): Dann kann man ihn ansehen, aber nicht wählen oder löschen.
    public var takeId: Kennung?
    /// Der Bereich, zu dem der Take gehört (ein Abschnitt, eine ganze Szene oder ohne Plan das Stück).
    public var bereichId: Kennung
    public var nummer: Int
    /// „Take 2“.
    public var titel: String
    /// „0:09“.
    public var dauer: String
    /// Dieser Take ist im Film.
    public var imFilm: Bool
    /// Warum man ihn sich ansehen sollte („Satz nicht zu Ende“); nil, wenn nichts auffällt.
    public var hinweis: String?

    public var waehlbar: Bool { takeId != nil }

    public init(id: String, takeId: Kennung?, bereichId: Kennung, nummer: Int, titel: String, dauer: String, imFilm: Bool,
                hinweis: String? = nil) {
        self.id = id
        self.takeId = takeId
        self.bereichId = bereichId
        self.nummer = nummer
        self.titel = titel
        self.dauer = dauer
        self.imFilm = imFilm
        self.hinweis = hinweis
    }
}

public enum DrehTakes {
    /// Hinter der Dauer eines Takes, der im Film ist.
    public static let imFilmWort = "im Film"
    /// Der Take hört vor dem Ende des Textes auf.
    public static let nichtZuEnde = "Satz nicht zu Ende"
    /// Der Take wurde abgebrochen (App beendet, Anruf).
    public static let abgebrochen = "abgebrochen"

    /// Die Kennung einer Zeile.
    public static func zeilenId(_ take: Take) -> String {
        take.drehId.description + "-" + String(take.clip) + "-" + String(take.vonMs)
    }

    /// Alle Takes, die gerade im Film sind (gewählt oder nach der Regel); ihre Kennungen.
    public static func imFilm(_ lage: TakeLage) -> Set<Kennung> {
        Set(lage.uebersicht.bereiche.flatMap { bereich in bereich.stuecke.compactMap { $0.take.takeId } })
    }

    /// Die Zeilen am Zeiger (ohne Plan: des gewählten Stücks), der neueste Take zuerst.
    public static func zeilen(_ sitzung: FilmSitzung, lage: TakeLage) -> [DrehTakeZeile] {
        let film = imFilm(lage)
        return FilmSeite.takesAmZeiger(sitzung, takes: lage.takes).reversed().map { take in
            DrehTakeZeile(id: zeilenId(take), takeId: take.takeId, bereichId: take.teilId, nummer: take.nummer,
                          titel: FilmSeite.takeTitel(take), dauer: FilmSeite.takeDauer(take),
                          imFilm: take.takeId.map { film.contains($0) } ?? false, hinweis: hinweis(take, lage: lage))
        }
    }

    /// Die Worte neben dem Punkt; nil, wenn der Take ganz ist.
    static func hinweis(_ take: Take, lage: TakeLage) -> String? {
        let zahl = lage.saetzeAnzahl(take)
        let gedeckt = lage.gedeckteSaetze(take)
        let fehlend = (0..<zahl).filter { !gedeckt.contains($0) }
        guard let ersterFehlender = fehlend.first else { return take.urteil == .abgebrochen ? abgebrochen : nil }
        // Hört er einfach zu früh auf (nur am Ende fehlt etwas), sagt das der eine Satz; sonst, welche Sätze fehlen.
        if gedeckt.allSatisfy({ $0 < ersterFehlender }) { return nichtZuEnde }
        return GeltendeTakes.fehltText(fehlend)
    }

    // MARK: Tippen und Wischen

    /// Der Kreis: Dieser Take kommt in den Film. nil, wenn er schon drin ist oder man ihn nicht wählen kann.
    public static func waehlen(_ zeile: DrehTakeZeile, lage: TakeLage, jetzt: Zeitpunkt) -> Ereignis? {
        guard let take = zeile.takeId, !zeile.imFilm else { return nil }
        return lage.besterTakeWaehlen(takeId: take, bereichId: zeile.bereichId, jetzt: jetzt)
    }

    /// Zur Seite wischen: Der Take zählt nicht mehr (5 s lang mit `TakeLage.rueckgaengig` zurück). Die Aufnahme bleibt.
    public static func loeschen(_ zeile: DrehTakeZeile, lage: TakeLage, jetzt: Zeitpunkt) -> Ereignis? {
        guard let take = zeile.takeId else { return nil }
        return lage.verwerfen(takeId: take, jetzt: jetzt)
    }

    /// Die Ereignisse des laufenden Drehs samt den Tipps, die an der Steuerung vorbei gespeichert wurden (Kreis, Löschen,
    /// Rückgängig): Die Steuerung kennt sie nicht, sie dürfen aber nicht verschwinden, wenn die Seite ihren Stand neu holt.
    public static func mitTipps(_ ereignisse: [Ereignis], tipps: [Ereignis]) -> [Ereignis] {
        guard !tipps.isEmpty else { return ereignisse }
        let da = Set(ereignisse.map { $0.id })
        return ereignisse + tipps.filter { !da.contains($0.id) }
    }
}
