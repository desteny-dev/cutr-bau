import Foundation
import Testing
@testable import DrehKern

@Suite("DR: die Takes statt des Textes")
struct DrehTakesTests {
    /// Das erfundene Beispiel der Take-Seiten, der Zeiger auf Abschnitt b (drei Takes, der erste ohne erkannten Satz).
    static func beispiel() throws -> (b: TakeBeispiel, sitzung: FilmSitzung) {
        let b = TakeBeispiel.bauen()
        var sitzung = FilmSitzung(plan: b.lage.plan, tempo: nil, stand: FilmTakeStand())
        sitzung.antippen(b.abschnitte1[1])
        return (b, sitzung)
    }

    @Test("Der neueste Take steht oben, einer ist im Film, der unsichere sagt warum")
    func zeilen() throws {
        let (b, sitzung) = try Self.beispiel()
        let zeilen = DrehTakes.zeilen(sitzung, lage: b.lage)
        #expect(zeilen.map { $0.titel } == ["Take 3", "Take 2", "Take 1"])
        #expect(zeilen.map { $0.takeId } == [b.takes[2], b.takes[1], b.takes[0]])
        // Ohne Wahl gilt der neueste, der ganz ist.
        #expect(zeilen.map { $0.imFilm } == [true, false, false])
        #expect(zeilen.map { $0.hinweis } == [nil, nil, DrehTakes.nichtZuEnde])
        #expect(zeilen.map { $0.dauer } == ["0:06", "0:06", "0:03"])
        #expect(zeilen.allSatisfy { $0.waehlbar })
        #expect(Set(zeilen.map { $0.id }).count == 3)
    }

    @Test("Der Kreis wählt; nochmal tippen ändert nichts; Rückgängig stellt den alten Stand her")
    func kreisWaehlt() throws {
        let (b, sitzung) = try Self.beispiel()
        let vorher = DrehTakes.zeilen(sitzung, lage: b.lage)
        #expect(DrehTakes.waehlen(vorher[0], lage: b.lage, jetzt: TakeBeispiel.jetzt) == nil)
        let tipp = try #require(DrehTakes.waehlen(vorher[1], lage: b.lage, jetzt: TakeBeispiel.jetzt))
        let danach = b.lage.nach([tipp])
        #expect(DrehTakes.zeilen(sitzung, lage: danach).map { $0.imFilm } == [false, true, false])
        #expect(DrehTakes.imFilm(danach).contains(b.takes[1]))
        #expect(!DrehTakes.imFilm(danach).contains(b.takes[2]))
        let zurueck = try #require(danach.rueckgaengig(tipp, jetzt: TakeBeispiel.jetzt))
        #expect(DrehTakes.zeilen(sitzung, lage: danach.nach([zurueck])).map { $0.imFilm } == [true, false, false])
    }

    @Test("Löschen: Der Take ist weg, der nächste gilt; 5 s später gibt es kein Rückgängig mehr")
    func loeschen() throws {
        let (b, sitzung) = try Self.beispiel()
        let vorher = DrehTakes.zeilen(sitzung, lage: b.lage)
        let tipp = try #require(DrehTakes.loeschen(vorher[0], lage: b.lage, jetzt: TakeBeispiel.jetzt))
        let danach = b.lage.nach([tipp])
        let zeilen = DrehTakes.zeilen(sitzung, lage: danach)
        #expect(zeilen.map { $0.takeId } == [b.takes[1], b.takes[0]])
        #expect(zeilen.map { $0.imFilm } == [true, false])
        let zurueck = try #require(danach.rueckgaengig(tipp, jetzt: TakeBeispiel.jetzt))
        #expect(DrehTakes.zeilen(sitzung, lage: danach.nach([zurueck])) == vorher)
        let spaet = Zeitpunkt(millisekunden: TakeBeispiel.jetzt.millisekunden + TakeAbleitung.rueckgaengigFristMs + 1)
        #expect(danach.rueckgaengig(tipp, jetzt: spaet) == nil)
    }

    @Test("Ein Take ohne feste Kennung ist da, aber man kann ihn nicht wählen oder löschen")
    func ohneKennung() throws {
        let (b, _) = try Self.beispiel()
        let zeile = DrehTakeZeile(id: "x", takeId: nil, bereichId: b.szene1, nummer: 1, titel: "Take 1", dauer: "0:02", imFilm: false)
        #expect(!zeile.waehlbar)
        #expect(DrehTakes.waehlen(zeile, lage: b.lage, jetzt: TakeBeispiel.jetzt) == nil)
        #expect(DrehTakes.loeschen(zeile, lage: b.lage, jetzt: TakeBeispiel.jetzt) == nil)
    }

    @Test("Tipps bleiben, wenn die Seite ihren Stand neu von der Steuerung holt, und zählen nie doppelt")
    func tippsBleiben() throws {
        let (b, sitzung) = try Self.beispiel()
        let zeilen = DrehTakes.zeilen(sitzung, lage: b.lage)
        let tipp = try #require(DrehTakes.loeschen(zeilen[0], lage: b.lage, jetzt: TakeBeispiel.jetzt))
        let von = b.lage.drehs[0].ereignisse
        let einmal = DrehTakes.mitTipps(von, tipps: [tipp])
        #expect(einmal.count == von.count + 1)
        #expect(DrehTakes.mitTipps(einmal, tipps: [tipp]) == einmal)
        #expect(DrehTakes.mitTipps(von, tipps: []) == von)
    }

    @Test("Was im Film ist, spielt am Zeiger und steht als Bild in der Timeline")
    func imFilmGiltUeberall() throws {
        let (b, sitzung) = try Self.beispiel()
        let zeilen = DrehTakes.zeilen(sitzung, lage: b.lage)
        let tipp = try #require(DrehTakes.waehlen(zeilen[1], lage: b.lage, jetzt: TakeBeispiel.jetzt))
        let lage = b.lage.nach([tipp])
        let film = DrehTakes.imFilm(lage)
        #expect(FilmSeite.spielTake(sitzung, takes: lage.takes)?.takeId == b.takes[2])
        #expect(FilmSeite.spielTake(sitzung, takes: lage.takes, imFilm: film)?.takeId == b.takes[1])
        for ohnePlan in [true, false] {
            let bilder = FilmSeite.bildTakes(lage.takes, ohnePlan: ohnePlan, imFilm: film)
            #expect(bilder[b.abschnitte1[1]]?.takeId == b.takes[1])
        }
        #expect(FilmSeite.stueckTake(b.abschnitte1[1], takes: lage.takes, imFilm: film)?.takeId == b.takes[1])
    }

    @Test("Ansehen: Der Zeiger bleibt im Bereich des Takes, sonst springt er an dessen Anfang")
    func ansehen() throws {
        let (b, anfang) = try Self.beispiel()
        var sitzung = anfang
        sitzung.takeAnsehen(bereich: b.abschnitte1[1])
        #expect(sitzung.siehtFilm)
        #expect(sitzung.zeigerMs == anfang.zeigerMs)
        sitzung.takeAnsehen(bereich: b.szene2)
        #expect(sitzung.zeigerMs > anfang.zeigerMs)
        // Die Info-Zone nennt den Take, der im Bild liegt.
        var stand = FilmTakeStand()
        stand = FilmSeite.takeStand(plan: b.lage.plan, tempo: nil, drehs: b.lage.drehs)
        var e = FilmSeitenEingabe(plan: b.lage.plan, video: try FS1Tests.beispiel().video, tempo: nil, stand: stand, sitzung: anfang)
        e.sitzung.takeAnsehen(bereich: b.abschnitte1[1])
        e.takeImBild = 1
        let seite = FilmSeite.bauen(e)
        #expect(seite.bild == .film)
        #expect(seite.info.take.nummer == 1)
        #expect(seite.info.take.imBild)
    }
}
