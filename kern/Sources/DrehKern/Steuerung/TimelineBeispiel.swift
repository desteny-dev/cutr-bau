import Foundation

/// Auftrag TL: erfundene Reihen für die Timeline. Katalog-Bilder und App-Test nehmen dieselben, damit das Bild und die Messung zusammen
/// passen. Nichts davon kommt in der App selbst vor.
public struct TimelineBeispiel: Hashable, Sendable {
    /// Die Spanne, die gerade gilt; Tippen und Ziehen ändern sie wie in der App (Kern `AufnahmeSpanne`).
    public var spanne: AufnahmeSpanne?
    private let zeilen: [[FilmReiheStueck]]

    private struct Kapitel {
        var name: String
        var farbe: Int
        var szenen: [Szene]
    }

    private struct Szene {
        var name: String
        var abschnitte: [Stueck]
    }

    private struct Stueck {
        var sekunden: Int
        var stand: Stand = .offen
        /// So viele gleich lange Sätze hat der Abschnitt; dort rasten die Striche ein.
        var saetze = 3
    }

    private enum Stand {
        case offen, angefangen, gedreht
    }

    /// `auswahl` ist das Element, um das die Striche am Anfang stehen (Stelle in der Reihe der Abschnitte).
    private init(_ kapitel: [Kapitel], auswahl: Int) {
        var kennungen = KennungQuelle.folge(0x7131_0001)
        var kapitelZeile: [FilmReiheStueck] = []
        var szenenZeile: [FilmReiheStueck] = []
        var abschnittZeile: [FilmReiheStueck] = []
        var einheiten: [SpannenEinheit] = []
        var ms = 0
        for (k, kap) in kapitel.enumerated() {
            let kapitelId = kennungen.neu()
            let kapitelVon = ms
            for (s, szene) in kap.szenen.enumerated() {
                let szeneId = kennungen.neu()
                let szeneVon = ms
                for (a, teil) in szene.abschnitte.enumerated() {
                    let id = kennungen.neu()
                    let von = ms
                    ms += teil.sekunden * 1_000
                    for satz in 0..<teil.saetze {
                        einheiten.append(SpannenEinheit(
                            bereichId: id, szeneId: szeneId, kapitelId: kapitelId, satz: satz,
                            vonMs: von + (ms - von) * satz / teil.saetze, bisMs: von + (ms - von) * (satz + 1) / teil.saetze))
                    }
                    abschnittZeile.append(Self.stueck(id, .abschnitt, PlanNamen.buchstabe(a), PlanNamen.buchstabe(a), von..<ms,
                                                      kap.farbe, [teil]))
                }
                szenenZeile.append(Self.stueck(szeneId, .szene, szene.name, PlanNamen.kurzname(kapitel: k, szene: s), szeneVon..<ms,
                                               kap.farbe, szene.abschnitte))
            }
            kapitelZeile.append(Self.stueck(kapitelId, .kapitel, kap.name, PlanNamen.kurzname(kapitel: k), kapitelVon..<ms,
                                            kap.farbe, kap.szenen.flatMap { $0.abschnitte }))
        }
        let raster = SpannenRaster(einheiten: einheiten)
        // Wie beim Öffnen der Seite: Die App hat die Spanne gesetzt, der erste Tipp ersetzt sie.
        spanne = raster.stellen(von: abschnittZeile[auswahl].id).map {
            AufnahmeSpanne(raster: raster, von: $0.lowerBound, bis: $0.upperBound, vonSelbst: true)
        }
        zeilen = [kapitelZeile, szenenZeile, abschnittZeile]
    }

    private static func stueck(_ id: Kennung, _ ebene: PlanEbene, _ name: String, _ kurz: String, _ zeit: Range<Int>, _ farbe: Int,
                               _ teile: [Stueck]) -> FilmReiheStueck {
        let fertig = teile.allSatisfy { $0.stand == .gedreht }
        return FilmReiheStueck(id: id, ebene: ebene, name: name, kurz: kurz, vonMs: zeit.lowerBound, bisMs: zeit.upperBound,
                               farbe: farbe, gedreht: fertig, gewaehlt: false,
                               angefangen: !fertig && teile.contains { $0.stand != .offen })
    }

    /// Die Reihe, wie die Seite sie der Timeline gibt. Ohne `zeigerMs` steht der Zeiger am Anfang der Spanne.
    public func reihe(zeigerMs: Int? = nil) -> FilmReihe {
        let gefuellt = zeilen.map { zeile in
            zeile.map { stueck in
                var neu = stueck
                neu.gewaehlt = spanne?.enthaelt(stueck.id) ?? false
                return neu
            }
        }
        return FilmReihe(zeilen: gefuellt, gesamtMs: spanne?.raster.einheiten.last?.bisMs ?? 0, spanneVonMs: spanne?.vonMs,
                         spanneBisMs: spanne?.bisMs, spanne: spanne, zeigerMs: zeigerMs ?? spanne?.vonMs ?? 0)
    }

    // MARK: Die Beispiele

    /// Der Plan aus `soll_1` und `soll_2`: Zwei Szenen sind gedreht, die Striche stehen um 2.1 b (0:37 bis 0:46).
    public static var soll: TimelineBeispiel {
        let g = Stand.gedreht
        return TimelineBeispiel([
            Kapitel(name: "Einstieg", farbe: 1, szenen: [
                Szene(name: "Haken", abschnitte: [Stueck(sekunden: 12, stand: g)]),
                Szene(name: "Worum es geht", abschnitte: [Stueck(sekunden: 8, stand: g), Stueck(sekunden: 10, stand: g)]),
            ]),
            Kapitel(name: "Der Stand", farbe: 2, szenen: [
                Szene(name: "Wo stehen wir",
                      abschnitte: [Stueck(sekunden: 7, stand: g), Stueck(sekunden: 9, stand: .angefangen), Stueck(sekunden: 12)]),
                Szene(name: "Der Riss", abschnitte: [Stueck(sekunden: 20)]),
                Szene(name: "Was jetzt", abschnitte: [Stueck(sekunden: 14), Stueck(sekunden: 18)]),
            ]),
            Kapitel(name: "Der zweite Guss", farbe: 3, szenen: [
                Szene(name: "Die Form", abschnitte: [Stueck(sekunden: 15), Stueck(sekunden: 20)]),
                Szene(name: "Gießen", abschnitte: [Stueck(sekunden: 45)]),
                Szene(name: "Ergebnis", abschnitte: [Stueck(sekunden: 20), Stueck(sekunden: 30)]),
            ]),
            Kapitel(name: "Die Frage", farbe: 4, szenen: [
                Szene(name: "Ausblick", abschnitte: [Stueck(sekunden: 25)]),
                Szene(name: "Frage an euch", abschnitte: [Stueck(sekunden: 15)]),
            ]),
        ], auswahl: 4)
    }

    /// Ein langer Plan: 4 Kapitel, 12 Szenen, 40 Abschnitte. Damit misst der App-Test, ob etwas ruckelt.
    public static var vierzig: TimelineBeispiel {
        let laengen = [7, 9, 12, 5]
        let namen = ["Einstieg", "Der Stand", "Der zweite Guss", "Die Frage"]
        let szenen: [(name: String, abschnitte: Int)] = [("Haken", 3), ("Wo stehen wir", 4), ("Der Riss", 3)]
        var kapitel: [Kapitel] = []
        for (k, name) in namen.enumerated() {
            var neu = Kapitel(name: name, farbe: k + 1, szenen: [])
            for (s, szene) in szenen.enumerated() {
                let abschnitte = (0..<szene.abschnitte).map { a in
                    Stueck(sekunden: laengen[(k + s + a) % laengen.count], stand: k == 0 ? .gedreht : .offen)
                }
                neu.szenen.append(Szene(name: szene.name, abschnitte: abschnitte))
            }
            kapitel.append(neu)
        }
        return TimelineBeispiel(kapitel, auswahl: 10)
    }

    /// Ohne Plan (`soll_3`): drei Stücke, der Zeiger am Ende, das nächste Stück ist gewählt. `gewaehlt` = dieses Stück wird angesehen.
    public static func ohnePlan(gewaehlt: Int? = nil) -> FilmReihe {
        var kennungen = KennungQuelle.folge(0x7131_0002)
        var von = 0
        let laengen = [4_100, 7_300, 5_100]
        let zeile = laengen.indices.map { i in
            defer { von += laengen[i] }
            return FilmReiheStueck(id: kennungen.neu(), ebene: .szene, name: Losfilmen.stueckName(i + 1), kurz: String(i + 1),
                                   vonMs: von, bisMs: von + laengen[i], farbe: 1, gedreht: true, gewaehlt: gewaehlt == i)
        }
        let ende = gewaehlt.map { zeile[$0].bisMs } ?? von
        return FilmReihe(zeilen: [zeile], gesamtMs: von, zeigerMs: ende, neu: true, neuGewaehlt: gewaehlt == nil)
    }
}
