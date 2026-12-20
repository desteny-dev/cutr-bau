import Foundation
import Testing
@testable import DrehKern

// Auftrag DA02: Belegung – „nichts doppelt“ als eine Regel im Kern (Konzept DA 2.7).
// Erwartete Grenzen kommen aus den Eingaben (die Regel sagt, wer seine Grenze behält), aus dem Kern selbst (`ziehGrenzen`)
// oder aus den Beispiel-Ereignissen, nicht aus Kopf-Rechnungen.

@Suite("Belegung: nichts doppelt (DA02)")
struct BelegungTests {
    static let drehId = Kennung()
    static let regie = Kennung()
    static let bereich = Kennung()
    static let bereich2 = Kennung()
    /// Aufnahme 1: 0–60 s, Aufnahme 2: 70–100 s.
    static let a1 = BelegungAufnahme(nummer: 1, startMs: 0, endeMs: 60_000)
    static let a2 = BelegungAufnahme(nummer: 2, startMs: 70_000, endeMs: 100_000)

    static func leer() -> Belegung { Belegung(aufnahmen: [a2, a1]) }

    static func take(_ id: Kennung, _ von: Int, _ bis: Int, bereich: Kennung = BelegungTests.bereich) -> ErkannterTake {
        ErkannterTake(takeId: id, bereichId: bereich, vonMs: von, bisMs: bis, saetze: [])
    }

    static func pruef(_ id: Kennung, _ von: Int, _ bis: Int) -> PruefStueck {
        PruefStueck(pruefId: id, vonMs: von, bisMs: bis, grund: .nichtImText)
    }

    @discardableResult
    static func einfuegen(_ b: inout Belegung, clip: Int = 1, takes: [ErkannterTake] = [],
                          pruefen: [PruefStueck] = []) -> BelegungsBericht {
        b.anwenden(.einfuegen(TakesErkannt(clip: clip, takes: takes, pruefen: pruefen)))
    }

    /// Die Grenzen, die gelten: [von, bis]; nil, wenn die Spanne nichts belegt.
    static func lage(_ b: Belegung, _ id: Kennung) -> [Int]? {
        b.spanne(id).map { s in [s.vonMs, s.bisMs] }
    }

    static func gruende(_ bericht: BelegungsBericht) -> [BelegungsGrund] {
        bericht.abgewiesen.map { a in a.grund }
    }

    static func ids(_ spannen: [BelegteSpanne]) -> [Kennung] {
        spannen.map { s in s.id }
    }

    /// Ein dynamischer Dreh mit einer Aufnahme (0–60 s) und danach den gegebenen Ereignissen.
    static func dreh(_ danach: [Ereignis]) -> DrehMitEreignissen {
        let start = Ereignis.aufnahmeStart(drehId: drehId, regieId: regie, zeitMs: 0, bereichId: bereich)
        let ende = Ereignis(drehId: drehId, geraetId: regie, zeitMs: 60_000, art: .aufnahmeEnde)
        let d = Dreh(id: drehId, videoId: nil, nummer: 1, art: .dynamisch, teilIds: [], start: Zeitpunkt(millisekunden: 0))
        return DrehMitEreignissen(dreh: d, ereignisse: [start, ende] + danach)
    }

    // MARK: Einfügen

    @Test("Überschneiden sich zwei gefundene Takes, behält der frühere sein Ende, der spätere wird gekürzt")
    func einfuegenFruehererBehaeltEnde() {
        let t1 = Kennung()
        let t2 = Kennung()
        var b = Self.leer()
        let bericht = Self.einfuegen(&b, takes: [Self.take(t2, 15_000, 25_000), Self.take(t1, 10_000, 20_000)])
        #expect(Self.lage(b, t1) == [10_000, 20_000])
        #expect(Self.lage(b, t2) == [20_000, 25_000])
        #expect(bericht.geaendert == [t1, t2])
        #expect(bericht.gekuerzt == [t2])
        #expect(b.maengel().isEmpty)
    }

    @Test("Liegt schon etwas mitten im Neuen, bleibt das größte freie Stück (bei gleicher Länge das frühere)")
    func einfuegenGroesstesFreiesStueck() {
        let alt = Kennung()
        let neu = Kennung()
        let alt2 = Kennung()
        let neu2 = Kennung()
        var b = Self.leer()
        Self.einfuegen(&b, takes: [Self.take(alt, 20_000, 30_000)])
        let bericht = Self.einfuegen(&b, takes: [Self.take(neu, 10_000, 34_000)])
        #expect(Self.lage(b, alt) == [20_000, 30_000])
        #expect(Self.lage(b, neu) == [10_000, 20_000])
        #expect(bericht.gekuerzt == [neu])
        Self.einfuegen(&b, clip: 2, takes: [Self.take(alt2, 80_000, 90_000)])
        Self.einfuegen(&b, clip: 2, takes: [Self.take(neu2, 75_000, 95_000)])
        #expect(Self.lage(b, neu2) == [75_000, 80_000])
        #expect(b.maengel().isEmpty)
    }

    @Test("Eine Spanne wird auf ihre Aufnahme gekürzt")
    func einfuegenAufAufnahmeGekuerzt() {
        let t1 = Kennung()
        let t2 = Kennung()
        var b = Self.leer()
        Self.einfuegen(&b, clip: 1, takes: [Self.take(t1, 55_000, 65_000)])
        Self.einfuegen(&b, clip: 2, takes: [Self.take(t2, 68_000, 75_000)])
        #expect(Self.lage(b, t1) == [55_000, Self.a1.endeMs])
        #expect(Self.lage(b, t2) == [Self.a2.startMs, 75_000])
        #expect(b.maengel().isEmpty)
    }

    @Test("Bleibt weniger als eine Sekunde frei, wird die Spanne abgewiesen; genau eine Sekunde passt")
    func einfuegenZuKurz() {
        let t1 = Kennung()
        let t2 = Kennung()
        let t3 = Kennung()
        let p = Kennung()
        let rueckwaerts = Kennung()
        let sekunde = Belegung.kuerzesteSpanneMs
        let fastSekunde = sekunde - 1
        var b = Self.leer()
        Self.einfuegen(&b, takes: [Self.take(t1, 10_000, 20_000)])
        let bericht = Self.einfuegen(&b, takes: [Self.take(t2, 15_000, 20_000 + fastSekunde),
                                                Self.take(rueckwaerts, 50_000, 45_000)],
                                     pruefen: [Self.pruef(p, 30_000, 30_000 + fastSekunde)])
        #expect(Self.gruende(bericht) == [.zuKurz, .zuKurz, .zuKurz])
        #expect(b.spanne(t2) == nil)
        #expect(b.spanne(p) == nil)
        #expect(b.spanne(rueckwaerts) == nil)
        let genau = Self.einfuegen(&b, takes: [Self.take(t3, 40_000, 40_000 + sekunde)])
        #expect(genau.abgewiesen.isEmpty)
        #expect(b.spanne(t3)?.dauerMs == sekunde)
        #expect(b.maengel().isEmpty)
    }

    @Test("Unbekannte Aufnahme und schon vergebene Kennung werden abgewiesen")
    func einfuegenAbgewiesen() {
        let t1 = Kennung()
        let p = Kennung()
        var b = Self.leer()
        let fremd = Self.einfuegen(&b, clip: 9, takes: [Self.take(t1, 1_000, 5_000)], pruefen: [Self.pruef(p, 6_000, 9_000)])
        #expect(Self.gruende(fremd) == [.aufnahmeUnbekannt, .aufnahmeUnbekannt])
        #expect(b.alleSpannen.isEmpty)
        Self.einfuegen(&b, takes: [Self.take(t1, 1_000, 5_000)])
        b.anwenden(.verwerfen(takeId: t1))
        // Auch ein verworfener Take behält seine Kennung.
        let doppelt = Self.einfuegen(&b, takes: [Self.take(t1, 20_000, 25_000)], pruefen: [Self.pruef(t1, 30_000, 35_000)])
        #expect(Self.gruende(doppelt) == [.kennungVergeben, .kennungVergeben])
        #expect(b.alleSpannen.isEmpty)
    }

    // MARK: Ziehen

    @Test("Der Griff stoppt am Nachbar-Take und am Rand der Aufnahme")
    func ziehenStopptAmNachbarnUndRand() throws {
        let t1 = Kennung()
        let t2 = Kennung()
        var b = Self.leer()
        Self.einfuegen(&b, takes: [Self.take(t1, 10_000, 20_000), Self.take(t2, 30_000, 40_000)])
        let g1 = try #require(b.ziehGrenzen(takeId: t1))
        #expect(g1.vonMs == Self.a1.startMs)
        #expect(g1.bisMs == 30_000)
        let bericht = b.anwenden(.ziehen(takeId: t1, vonMs: 5_000, bisMs: 35_000))
        #expect(Self.lage(b, t1) == [5_000, 30_000])
        #expect(bericht.gekuerzt == [t1])
        let g2 = try #require(b.ziehGrenzen(takeId: t2))
        #expect(g2.vonMs == 30_000)
        #expect(g2.bisMs == Self.a1.endeMs)
        b.anwenden(.ziehen(takeId: t2, vonMs: 25_000, bisMs: 99_000))
        #expect(Self.lage(b, t2) == [30_000, Self.a1.endeMs])
        #expect(b.maengel().isEmpty)
    }

    @Test("Ziehen auf weniger als eine Sekunde, an einem verworfenen oder an einem unbekannten Take geht nicht")
    func ziehenAbgewiesen() {
        let t1 = Kennung()
        let t2 = Kennung()
        var b = Self.leer()
        Self.einfuegen(&b, takes: [Self.take(t1, 10_000, 20_000), Self.take(t2, 30_000, 40_000)])
        let vorher = b.alleSpannen
        let kurz = b.anwenden(.ziehen(takeId: t1, vonMs: 29_500, bisMs: 45_000))
        #expect(Self.gruende(kurz) == [.zuKurz])
        #expect(b.alleSpannen == vorher)
        b.anwenden(.verwerfen(takeId: t2))
        let verworfen = b.anwenden(.ziehen(takeId: t2, vonMs: 30_000, bisMs: 41_000))
        #expect(Self.gruende(verworfen) == [.verworfen])
        let fremd = b.anwenden(.ziehen(takeId: Kennung(), vonMs: 0, bisMs: 5_000))
        #expect(Self.gruende(fremd) == [.unbekannt])
    }

    @Test("Ziehen über ein Prüf-Stück kürzt es; bliebe weniger als eine Sekunde, entfällt es")
    func ziehenUeberPruefStueck() {
        let t1 = Kennung()
        let t2 = Kennung()
        let p = Kennung()
        var b = Self.leer()
        Self.einfuegen(&b, takes: [Self.take(t1, 10_000, 20_000), Self.take(t2, 40_000, 50_000)],
                       pruefen: [Self.pruef(p, 20_000, 30_000)])
        let kuerzer = b.anwenden(.ziehen(takeId: t1, vonMs: 10_000, bisMs: 25_000))
        #expect(Self.lage(b, t1) == [10_000, 25_000])
        #expect(Self.lage(b, p) == [25_000, 30_000])
        #expect(kuerzer.geaendert.contains(p))
        #expect(kuerzer.entfallen.isEmpty)
        let ganzWeg = b.anwenden(.ziehen(takeId: t1, vonMs: 10_000, bisMs: 29_500))
        #expect(b.spanne(p) == nil)
        #expect(ganzWeg.entfallen == [p])
        #expect(Self.ids(b.entfallen) == [p])
        #expect(b.maengel().isEmpty)
    }

    @Test("Landet der gezogene Take mitten im Prüf-Stück, bleibt dessen längeres Stück")
    func ziehenMittenInsPruefStueck() {
        let t1 = Kennung()
        let p = Kennung()
        var b = Self.leer()
        Self.einfuegen(&b, takes: [Self.take(t1, 0, 5_000)], pruefen: [Self.pruef(p, 10_000, 40_000)])
        b.anwenden(.ziehen(takeId: t1, vonMs: 20_000, bisMs: 25_000))
        #expect(Self.lage(b, t1) == [20_000, 25_000])
        #expect(Self.lage(b, p) == [25_000, 40_000])
        #expect(b.maengel().isEmpty)
    }

    // MARK: Verwerfen, Zurückholen, Prüf-Stück lösen

    @Test("Ein verworfener Take belegt nichts; Zurückholen kürzt auf das Freie oder geht nicht")
    func verwerfenUndZurueckholen() {
        let t1 = Kennung()
        let t2 = Kennung()
        let t3 = Kennung()
        var b = Self.leer()
        Self.einfuegen(&b, takes: [Self.take(t1, 10_000, 20_000)])
        let weg = b.anwenden(.verwerfen(takeId: t1))
        #expect(weg.geaendert == [t1])
        #expect(b.spanne(t1) == nil)
        #expect(Self.ids(b.verworfen) == [t1])
        let nochmalWeg = b.anwenden(.verwerfen(takeId: t1))
        #expect(nochmalWeg.unveraendert)
        // Der Platz ist frei: ein neuer Take passt ganz hinein.
        Self.einfuegen(&b, takes: [Self.take(t2, 15_000, 20_000)])
        #expect(Self.lage(b, t2) == [15_000, 20_000])
        let zurueck = b.anwenden(.zurueckholen(takeId: t1))
        #expect(Self.lage(b, t1) == [10_000, 15_000])
        #expect(zurueck.gekuerzt == [t1])
        #expect(b.verworfen.isEmpty)
        let nochmalZurueck = b.anwenden(.zurueckholen(takeId: t1))
        #expect(nochmalZurueck.unveraendert)
        #expect(nochmalZurueck.abgewiesen.isEmpty)
        // Ist der ganze alte Platz belegt, geht Zurückholen nicht; der Take bleibt verworfen.
        b.anwenden(.verwerfen(takeId: t2))
        Self.einfuegen(&b, takes: [Self.take(t3, 15_000, 20_000)])
        let nicht = b.anwenden(.zurueckholen(takeId: t2))
        #expect(Self.gruende(nicht) == [.zuKurz])
        #expect(Self.ids(b.verworfen) == [t2])
        let fremd = b.anwenden(.zurueckholen(takeId: Kennung()))
        #expect(Self.gruende(fremd) == [.unbekannt])
        #expect(b.maengel().isEmpty)
    }

    @Test("Ein gelöstes Prüf-Stück wird ein Take von Hand an seinem Platz oder ist weg")
    func pruefStueckLoesen() throws {
        let t1 = Kennung()
        let p1 = Kennung()
        let p2 = Kennung()
        let p3 = Kennung()
        let neu = Kennung()
        var b = Self.leer()
        Self.einfuegen(&b, takes: [Self.take(t1, 0, 10_000)],
                       pruefen: [Self.pruef(p1, 20_000, 30_000), Self.pruef(p2, 40_000, 45_000), Self.pruef(p3, 50_000, 55_000)])
        let geloest = b.anwenden(.pruefLoesen(pruefId: p1, loesung: .gehoertZu(bereichId: Self.bereich2, takeId: neu)))
        #expect(geloest.geaendert == [neu])
        let spanne = try #require(b.spanne(neu))
        let take = try #require(spanne.take)
        #expect(take.herkunft == .hand)
        #expect(take.bereichId == Self.bereich2)
        #expect(Self.lage(b, neu) == [20_000, 30_000])
        #expect(b.spanne(p1) == nil)
        #expect(b.geloest[p1] == neu)
        // Der neue Take lässt sich ziehen wie jeder andere.
        b.anwenden(.ziehen(takeId: neu, vonMs: 15_000, bisMs: 30_000))
        #expect(Self.lage(b, neu) == [15_000, 30_000])
        let wegBericht = b.anwenden(.pruefLoesen(pruefId: p2, loesung: .weg))
        #expect(wegBericht.geaendert == [p2])
        #expect(Self.ids(b.weg) == [p2])
        #expect(Self.ids(b.pruefStuecke) == [p3])
        // Schon gelöst: geht nicht. Kennung des neuen Takes schon vergeben: geht nicht, das Prüf-Stück bleibt.
        let nochmal = b.anwenden(.pruefLoesen(pruefId: p2, loesung: .weg))
        #expect(Self.gruende(nochmal) == [.unbekannt])
        let vergeben = b.anwenden(.pruefLoesen(pruefId: p3, loesung: .gehoertZu(bereichId: Self.bereich, takeId: t1)))
        #expect(Self.gruende(vergeben) == [.kennungVergeben])
        #expect(Self.lage(b, p3) == [50_000, 55_000])
        #expect(b.maengel().isEmpty)
    }

    // MARK: Aus Ereignissen

    @Test("Jedes Ereignis, das Spannen berührt, wird genau eine Änderung; andere berühren die Belegung nicht")
    func aenderungAusEreignis() {
        let d = Self.drehId
        let r = Self.regie
        let t = Kennung()
        let p = Kennung()
        let neu = Kennung()
        let inhalt = TakesErkannt(clip: 1, takes: [Self.take(t, 0, 5_000)], pruefen: [Self.pruef(p, 6_000, 8_000)])
        let loesung = PruefLoesung.gehoertZu(bereichId: Self.bereich, takeId: neu)
        let erkannt = Ereignis.takesErkannt(drehId: d, regieId: r, zeitMs: 1_000, inhalt: inhalt)
        #expect(Belegung.aenderung(erkannt) == BelegungsAenderung.einfuegen(inhalt))
        let grenzen = Ereignis.takeGrenzen(drehId: d, regieId: r, zeitMs: 2_000, takeId: t, vonMs: 100, bisMs: 4_000)
        #expect(Belegung.aenderung(grenzen) == BelegungsAenderung.ziehen(takeId: t, vonMs: 100, bisMs: 4_000))
        let weg = Ereignis.takeVerworfen(drehId: d, regieId: r, zeitMs: 3_000, takeId: t, verworfen: true)
        #expect(Belegung.aenderung(weg) == BelegungsAenderung.verwerfen(takeId: t))
        let zurueck = Ereignis.takeVerworfen(drehId: d, regieId: r, zeitMs: 4_000, takeId: t, verworfen: false)
        #expect(Belegung.aenderung(zurueck) == BelegungsAenderung.zurueckholen(takeId: t))
        let geloest = Ereignis.pruefenGeloest(drehId: d, regieId: r, zeitMs: 5_000, pruefId: p, loesung: loesung)
        #expect(Belegung.aenderung(geloest) == BelegungsAenderung.pruefLoesen(pruefId: p, loesung: loesung))
        let bester = Ereignis.besterTake(drehId: d, regieId: r, zeitMs: 6_000, takeId: t, bereichId: Self.bereich)
        #expect(Belegung.aenderung(bester) == nil)
        let start = Ereignis.aufnahmeStart(drehId: d, regieId: r, zeitMs: 0, bereichId: Self.bereich)
        #expect(Belegung.aenderung(start) == nil)
    }

    @Test("Beim Lesen werden Überschneidungen abgeschnitten: was nach Zeit früher liegt, behält seine Grenzen")
    func ausEreignissenAbgeschnitten() {
        let t1 = Kennung()
        let t2 = Kennung()
        let p = Kennung()
        let erst = TakesErkannt(clip: 1, takes: [Self.take(t1, 10_000, 20_000)], pruefen: [])
        let dann = TakesErkannt(clip: 1, takes: [Self.take(t2, 5_000, 15_000)], pruefen: [Self.pruef(p, 18_000, 30_000)])
        // „dann“ steht in der Datei zuerst, gilt aber nach Zeit später (zusammengeführte Daten).
        let d = Self.dreh([
            Ereignis.takesErkannt(drehId: Self.drehId, regieId: Self.regie, zeitMs: 62_000, inhalt: dann),
            Ereignis.takesErkannt(drehId: Self.drehId, regieId: Self.regie, zeitMs: 61_000, inhalt: erst),
        ])
        let b = Belegung.aus(d)
        #expect(Self.lage(b, t1) == [10_000, 20_000])
        #expect(Self.lage(b, t2) == [5_000, 10_000])
        #expect(Self.lage(b, p) == [20_000, 30_000])
        #expect(b.maengel().isEmpty)
    }

    @Test("Das Beispiel ergibt eine Belegung ohne Mangel, die seinen Ereignissen folgt")
    func beispiel() throws {
        let d = try DrehBeispiele.mitEreignissen("dynamisch")
        let b = Belegung.aus(d)
        #expect(b.maengel().isEmpty)
        #expect(b.aufnahmen.count == TakeAbleitung.clips(TakeAbleitung.gueltig(d.ereignisse)).count)
        var gezogen: [Kennung: [Int]] = [:]
        var verworfen: [Kennung: Bool] = [:]
        var gesehen = 0
        for e in d.ereignisse {
            switch e.dynamisch {
            case .takeGrenzen(let takeId, let von, let bis)?:
                gezogen[takeId] = [von, bis]
            case .takeVerworfen(let takeId, let ja)?:
                verworfen[takeId] = ja
            case .pruefenGeloest(let pruefId, .weg)?:
                gesehen += 1
                #expect(Self.ids(b.weg).contains(pruefId))
                #expect(b.spanne(pruefId) == nil)
            case .pruefenGeloest(let pruefId, .gehoertZu(let bereichId, let takeId))?:
                gesehen += 1
                #expect(b.geloest[pruefId] == takeId)
                #expect(b.spanne(takeId)?.take?.bereichId == bereichId)
                #expect(b.spanne(takeId)?.take?.herkunft == .hand)
            default:
                break
            }
        }
        #expect(gesehen == 2)
        #expect(!gezogen.isEmpty)
        #expect(!verworfen.isEmpty)
        for (takeId, grenzen) in gezogen {
            #expect(Self.lage(b, takeId) == grenzen)
        }
        for (takeId, ja) in verworfen {
            #expect(Self.ids(b.verworfen).contains(takeId) == ja)
            #expect((b.spanne(takeId) != nil) != ja)
        }
    }

    // MARK: Takes eines dynamischen Drehs (TakeAbleitung)

    @Test("Die Takes eines dynamischen Drehs kommen aus der Belegung: ohne verworfene, nummeriert, mit fester Kennung")
    func ableitungDynamisch() {
        let t1 = Kennung()
        let t2 = Kennung()
        let t3 = Kennung()
        let inhalt = TakesErkannt(clip: 1, takes: [Self.take(t1, 1_000, 9_000), Self.take(t2, 10_000, 19_000),
                                                   Self.take(t3, 20_000, 29_000)], pruefen: [])
        let d = Self.dreh([
            Ereignis.takesErkannt(drehId: Self.drehId, regieId: Self.regie, zeitMs: 61_000, inhalt: inhalt),
            Ereignis.takeVerworfen(drehId: Self.drehId, regieId: Self.regie, zeitMs: 62_000, takeId: t2, verworfen: true),
        ])
        let takes = TakeAbleitung.takes(d)
        let belegung = Belegung.aus(d)
        #expect(takes.compactMap { t in t.takeId } == [t1, t3])
        #expect(takes.map { t in t.nummer } == [1, 2])
        #expect(takes.map { t in t.vonMs } == belegung.takes.map { s in s.vonMs })
        #expect(takes.map { t in t.bisMs } == belegung.takes.map { s in s.bisMs })
        #expect(takes.allSatisfy { t in t.teilId == Self.bereich && t.urteil == .gut && t.clip == 1 })
    }

    @Test("Das Beispiel: die Takes der Ableitung sind die Takes der Belegung, in derselben Reihenfolge")
    func ableitungBeispiel() throws {
        let d = try DrehBeispiele.mitEreignissen("dynamisch")
        let takes = TakeAbleitung.takes(d)
        let belegung = Belegung.aus(d)
        #expect(!takes.isEmpty)
        #expect(takes.compactMap { t in t.takeId } == belegung.takes.map { s in s.id })
        #expect(takes.map { t in t.vonMs } == belegung.takes.map { s in s.vonMs })
        #expect(takes.map { t in t.bisMs } == belegung.takes.map { s in s.bisMs })
        #expect(takes.map { t in t.clip } == belegung.takes.map { s in s.clip })
    }

    @Test("Bester Take in der neuen Form wählt den Take nach Kennung, auch nach gezogenen Grenzen")
    func besterTakeNachKennung() throws {
        let t1 = Kennung()
        let t2 = Kennung()
        let inhalt = TakesErkannt(clip: 1, takes: [Self.take(t1, 1_000, 9_000), Self.take(t2, 10_000, 19_000)], pruefen: [])
        let erkannt = Ereignis.takesErkannt(drehId: Self.drehId, regieId: Self.regie, zeitMs: 61_000, inhalt: inhalt)
        let ohneWahl = try #require(TakeAbleitung.teile([Self.dreh([erkannt])]).first)
        // Ohne Wahl gilt die alte Regel: der spätere brauchbare Take.
        #expect(ohneWahl.besterTake?.takeId == t2)
        let d = Self.dreh([
            erkannt,
            Ereignis.takeGrenzen(drehId: Self.drehId, regieId: Self.regie, zeitMs: 62_000, takeId: t1, vonMs: 500, bisMs: 9_500),
            Ereignis.besterTake(drehId: Self.drehId, regieId: Self.regie, zeitMs: 63_000, takeId: t1, bereichId: Self.bereich),
        ])
        let teil = try #require(TakeAbleitung.teile([d]).first)
        let bester = try #require(teil.besterTake)
        #expect(bester.takeId == t1)
        #expect(bester.vonMs == 500)
        #expect(bester.bisMs == 9_500)
        #expect(teil.zeichen == .gut)
    }

    @Test("Vorläufig (bis DA05/DA19): ein Take mit „ganz“ nein zählt wie abgebrochen")
    func nichtGanzZaehltWieAbgebrochen() throws {
        let t1 = Kennung()
        let halb = ErkannterTake(takeId: t1, bereichId: Self.bereich, vonMs: 1_000, bisMs: 9_000, saetze: [], abdeckung: 40, ganz: false)
        let d = Self.dreh([
            Ereignis.takesErkannt(drehId: Self.drehId, regieId: Self.regie, zeitMs: 61_000,
                                  inhalt: TakesErkannt(clip: 1, takes: [halb], pruefen: [])),
        ])
        let take = try #require(TakeAbleitung.takes(d).first)
        #expect(take.urteil == .abgebrochen)
        #expect(take.abdeckung == 40)
        let teil = try #require(TakeAbleitung.teile([d]).first)
        #expect(teil.besterTake == nil)
    }

    // MARK: Zufall

    @Test("Zufall: 1000 Ereignis-Folgen, nach jedem Schritt nichts doppelt, jede Spanne ≥ 1 s und in ihrer Aufnahme")
    func zufallsFolgen() {
        var fehler: [String] = []
        var gesehen: Set<String> = []
        var schritte = 0
        for folge in 0..<1000 {
            var z = BelegungZufall(UInt64(folge + 1) &* 0x9E37_79B9_7F4A_7C15)
            // Aufnahmen hintereinander, auch kürzer als eine Sekunde und ohne Abstand.
            var aufnahmen: [BelegungAufnahme] = []
            var ende = z.zahl(0...3_000)
            for nummer in 1...z.zahl(1...3) {
                let start = ende + z.zahl(0...5_000)
                ende = start + z.zahl(300...30_000)
                aufnahmen.append(BelegungAufnahme(nummer: nummer, startMs: start, endeMs: ende))
            }
            var b = Belegung(aufnahmen: aufnahmen)
            var takeIds: [Kennung] = []
            var pruefIds: [Kennung] = []
            var aenderungen: [BelegungsAenderung] = []
            for _ in 0..<z.zahl(1...30) {
                let a = Self.zufallsAenderung(&z, b, takeIds: &takeIds, pruefIds: &pruefIds)
                aenderungen.append(a)
                let bericht = b.anwenden(a)
                schritte += 1
                Self.merke(bericht, a, in: &gesehen)
                let maengel = b.maengel() + Self.unabhaengigPruefen(b)
                if !maengel.isEmpty && fehler.count < 5 {
                    fehler.append("Folge \(folge), Schritt \(aenderungen.count): \(maengel)")
                }
            }
            // Dieselbe Folge als Ereignisse geschrieben und gelesen ergibt dieselbe Belegung.
            let gelesen = Belegung.aus(Self.alsDreh(aufnahmen, aenderungen))
            if !Self.gleich(gelesen, b) && fehler.count < 5 {
                fehler.append("Folge \(folge): aus Ereignissen anders als Schritt für Schritt")
            }
        }
        #expect(fehler.isEmpty, "\(fehler)")
        #expect(schritte >= 1000)
        // Der Zufall trifft jeden Fall: jeden Grund zum Abweisen, Kürzen, Entfallen, Zurückholen, Lösen.
        var erwartet = Set(BelegungsGrund.allCases.map { g in g.rawValue })
        erwartet.formUnion(["gekuerzt", "entfallen", "zurueckgeholt", "geloest", "weg", "verworfen_ok", "gezogen"])
        let fehlt = erwartet.subtracting(gesehen)
        #expect(fehlt.isEmpty, "\(fehlt.sorted())")
    }

    static func merke(_ bericht: BelegungsBericht, _ a: BelegungsAenderung, in gesehen: inout Set<String>) {
        for x in bericht.abgewiesen { gesehen.insert(x.grund.rawValue) }
        if !bericht.gekuerzt.isEmpty { gesehen.insert("gekuerzt") }
        if !bericht.entfallen.isEmpty { gesehen.insert("entfallen") }
        guard !bericht.geaendert.isEmpty else { return }
        switch a {
        case .einfuegen: break
        case .ziehen: gesehen.insert("gezogen")
        case .verwerfen: gesehen.insert("verworfen_ok")
        case .zurueckholen: gesehen.insert("zurueckgeholt")
        case .pruefLoesen(_, .weg): gesehen.insert("weg")
        case .pruefLoesen(_, .gehoertZu): gesehen.insert("geloest")
        }
    }

    /// Eine zufällige Änderung: Kennungen meist bekannt, manchmal fremd oder doppelt; Zeiten auch außerhalb der Aufnahmen.
    static func zufallsAenderung(_ z: inout BelegungZufall, _ b: Belegung, takeIds: inout [Kennung],
                                 pruefIds: inout [Kennung]) -> BelegungsAenderung {
        let aufnahmen = b.aufnahmen
        let letzte = aufnahmen[aufnahmen.count - 1].endeMs
        let wurf = z.zahl(1...100)
        if wurf <= 30 {
            let clip = z.zahl(1...(aufnahmen.count + 1))  // die letzte Nummer gibt es nicht
            let start = clip <= aufnahmen.count ? aufnahmen[clip - 1].startMs : z.zahl(0...letzte)
            let dauer = clip <= aufnahmen.count ? aufnahmen[clip - 1].endeMs - aufnahmen[clip - 1].startMs : 10_000
            var takes: [ErkannterTake] = []
            var pruefen: [PruefStueck] = []
            for _ in 0..<z.zahl(0...4) {
                let von = max(0, start + z.zahl(-3_000...(dauer + 1_000)))
                let bis = max(0, von + z.zahl(-500...12_000))
                let id = Self.neueOderDoppelte(&z, takeIds + pruefIds)
                takeIds.append(id)
                takes.append(Self.take(id, von, bis, bereich: z.ja(50) ? bereich : bereich2))
            }
            for _ in 0..<z.zahl(0...3) {
                let von = max(0, start + z.zahl(-3_000...(dauer + 1_000)))
                let bis = max(0, von + z.zahl(-500...8_000))
                let id = Self.neueOderDoppelte(&z, takeIds + pruefIds)
                pruefIds.append(id)
                pruefen.append(Self.pruef(id, von, bis))
            }
            return .einfuegen(TakesErkannt(clip: clip, takes: takes, pruefen: pruefen))
        }
        if wurf <= 55 {
            let id = Self.bekannteOderFremde(&z, takeIds)
            // Meist nah an der Spanne (damit über Nachbarn und Prüf-Stücke gezogen wird), sonst irgendwo.
            if let s = b.spanne(id), z.ja(70) {
                let von = max(0, s.vonMs + z.zahl(-8_000...4_000))
                let bis = max(0, s.bisMs + z.zahl(-4_000...8_000))
                return .ziehen(takeId: id, vonMs: von, bisMs: bis)
            }
            let von = z.zahl(0...(letzte + 2_000))
            let bis = max(0, von + z.zahl(-1_000...20_000))
            return .ziehen(takeId: id, vonMs: von, bisMs: bis)
        }
        if wurf <= 70 {
            return .verwerfen(takeId: Self.bekannteOderFremde(&z, takeIds))
        }
        if wurf <= 85 {
            return .zurueckholen(takeId: Self.bekannteOderFremde(&z, takeIds))
        }
        let pruefId = Self.bekannteOderFremde(&z, pruefIds)
        if z.ja(50) {
            return .pruefLoesen(pruefId: pruefId, loesung: .weg)
        }
        let neu = Self.neueOderDoppelte(&z, takeIds + pruefIds)
        takeIds.append(neu)
        return .pruefLoesen(pruefId: pruefId, loesung: .gehoertZu(bereichId: bereich2, takeId: neu))
    }

    /// Meist eine neue Kennung, manchmal eine schon benutzte.
    static func neueOderDoppelte(_ z: inout BelegungZufall, _ benutzt: [Kennung]) -> Kennung {
        if !benutzt.isEmpty && z.ja(10) { return benutzt[z.zahl(0...(benutzt.count - 1))] }
        return z.kennung()
    }

    /// Meist eine bekannte Kennung, manchmal eine fremde.
    static func bekannteOderFremde(_ z: inout BelegungZufall, _ bekannt: [Kennung]) -> Kennung {
        if bekannt.isEmpty || z.ja(10) { return z.kennung() }
        return bekannt[z.zahl(0...(bekannt.count - 1))]
    }

    /// Die drei Zusagen, unabhängig von `maengel` nachgerechnet (jedes Paar, nicht nur Nachbarn).
    static func unabhaengigPruefen(_ b: Belegung) -> [String] {
        var liste: [String] = []
        let sekunde = Belegung.kuerzesteSpanneMs
        for a in b.aufnahmen {
            let spannen = b.spannen(clip: a.nummer)
            for s in spannen {
                let dauer = s.bisMs - s.vonMs
                if s.clip != a.nummer { liste.append("\(s.id.text): falsche Aufnahme") }
                if dauer < sekunde { liste.append("\(s.id.text): \(dauer) ms") }
                if s.vonMs < a.startMs || s.bisMs > a.endeMs { liste.append("\(s.id.text): außerhalb der Aufnahme") }
            }
            for i in spannen.indices {
                for j in spannen.indices where j > i {
                    let x = spannen[i]
                    let y = spannen[j]
                    if x.vonMs < y.bisMs && y.vonMs < x.bisMs { liste.append("\(x.id.text) und \(y.id.text) überschneiden sich") }
                }
            }
        }
        let belegt = b.alleSpannen.map { s in s.id }
        if Set(belegt).count != belegt.count { liste.append("Eine Kennung belegt zweimal") }
        let ruhend = b.verworfen + b.weg + b.entfallen
        let ruhendIds = Set(ruhend.map { s in s.id })
        if !ruhendIds.isDisjoint(with: belegt) { liste.append("Verworfen, weg oder entfallen und zugleich belegt") }
        if ruhend.contains(where: { s in !s.istTake && b.verworfen.contains(s) }) { liste.append("Ein Prüf-Stück ist verworfen") }
        return liste
    }

    /// Die Änderungen als Ereignisse eines dynamischen Drehs: erst die Aufnahmen, dann je Änderung ein Ereignis.
    static func alsDreh(_ aufnahmen: [BelegungAufnahme], _ aenderungen: [BelegungsAenderung]) -> DrehMitEreignissen {
        var ereignisse: [Ereignis] = []
        for a in aufnahmen {
            ereignisse.append(Ereignis.aufnahmeStart(drehId: drehId, regieId: regie, zeitMs: a.startMs, bereichId: bereich))
            ereignisse.append(Ereignis(drehId: drehId, geraetId: regie, zeitMs: a.endeMs, art: .aufnahmeEnde))
        }
        var zeit = aufnahmen[aufnahmen.count - 1].endeMs
        for a in aenderungen {
            zeit += 10
            ereignisse.append(Self.ereignis(a, zeitMs: zeit))
        }
        let d = Dreh(id: drehId, videoId: nil, nummer: 1, art: .dynamisch, teilIds: [], start: Zeitpunkt(millisekunden: 0))
        return DrehMitEreignissen(dreh: d, ereignisse: ereignisse)
    }

    static func ereignis(_ a: BelegungsAenderung, zeitMs: Int) -> Ereignis {
        switch a {
        case .einfuegen(let inhalt):
            return Ereignis.takesErkannt(drehId: drehId, regieId: regie, zeitMs: zeitMs, inhalt: inhalt)
        case .ziehen(let takeId, let vonMs, let bisMs):
            return Ereignis.takeGrenzen(drehId: drehId, regieId: regie, zeitMs: zeitMs, takeId: takeId, vonMs: vonMs, bisMs: bisMs)
        case .verwerfen(let takeId):
            return Ereignis.takeVerworfen(drehId: drehId, regieId: regie, zeitMs: zeitMs, takeId: takeId, verworfen: true)
        case .zurueckholen(let takeId):
            return Ereignis.takeVerworfen(drehId: drehId, regieId: regie, zeitMs: zeitMs, takeId: takeId, verworfen: false)
        case .pruefLoesen(let pruefId, let loesung):
            return Ereignis.pruefenGeloest(drehId: drehId, regieId: regie, zeitMs: zeitMs, pruefId: pruefId, loesung: loesung)
        }
    }

    /// Gleich in allem, was man lesen kann.
    static func gleich(_ x: Belegung, _ y: Belegung) -> Bool {
        x.aufnahmen == y.aufnahmen && x.alleSpannen == y.alleSpannen && x.verworfen == y.verworfen
            && x.weg == y.weg && x.geloest == y.geloest && x.entfallen == y.entfallen
    }
}

/// Zufallszahlen mit festem Anfang (xorshift64*): jeder Lauf prüft dieselben Folgen, ein Fehler lässt sich nachstellen.
struct BelegungZufall: RandomNumberGenerator {
    var zustand: UInt64

    init(_ saat: UInt64) {
        zustand = saat == 0 ? 0x9E37_79B9_7F4A_7C15 : saat
    }

    mutating func next() -> UInt64 {
        zustand ^= zustand >> 12
        zustand ^= zustand << 25
        zustand ^= zustand >> 27
        return zustand &* 0x2545_F491_4F6C_DD1D
    }

    mutating func zahl(_ bereich: ClosedRange<Int>) -> Int {
        Int.random(in: bereich, using: &self)
    }

    mutating func ja(_ prozent: Int) -> Bool {
        zahl(1...100) <= prozent
    }

    /// Eine Kennung aus dem Zufall (nicht aus dem System), damit die Folgen gleich bleiben.
    mutating func kennung() -> Kennung {
        let a = String(next(), radix: 16)
        let b = String(next(), radix: 16)
        let links = String(repeating: "0", count: 16 - a.count) + a
        let rechts = String(repeating: "0", count: 16 - b.count) + b
        let hex = Array(links + rechts)
        let teile = [hex[0..<8], hex[8..<12], hex[12..<16], hex[16..<20], hex[20..<32]].map { s in String(s) }
        return Kennung(UUID(uuidString: teile.joined(separator: "-")) ?? UUID())
    }
}
