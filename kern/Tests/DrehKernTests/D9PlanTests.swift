import Foundation
import Testing
@testable import DrehKern

/// Auftrag D9, Video-Seite: Der Plan zeigt je Szene Zeit, Länge im Vergleich und wo man steht (gedreht · dran · offen · ohne Dreh).
/// Plan aus `D8VideoSeiteTests.plan`: Szene 1 lang, Szene 2 „Hook“, Szene 3 B-Roll „Funken“, Szene 4 kurz.
/// Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert.
@Suite("D9 Video-Seite: Plan auf einen Blick")
struct D9PlanTests {
    @Test("Stand: gedreht, die erste offene Szene ist dran, die übrigen offen, B-Roll ohne Dreh")
    func standJeSzene() throws {
        let video = BestandHilfen.video("Guss")
        let bau = D8VideoSeiteTests.plan(fuer: video)
        let bestand = D8VideoSeiteTests.bestand(video, brauchbar: [bau.lang.id])
        let timeline = try #require(VideoSeiteTimeline.bauen(plan: bau.plan, bestand: bestand, tempo: 150))
        let staende = timeline.szenen.map(\.stand)
        #expect(staende == [.gedreht, .dran, .ohneDreh, .offen])
        #expect(timeline.naechste?.id == bau.kurz.id)
        #expect(timeline.szenen.filter { $0.stand == .dran }.count == 1)
    }

    @Test("Stand: Ohne gedrehte Szene ist die erste dran; ist alles gedreht, ist keine dran")
    func standRaender() throws {
        let video = BestandHilfen.video("Guss")
        let bau = D8VideoSeiteTests.plan(fuer: video)
        let leer = try #require(VideoSeiteTimeline.bauen(
            plan: bau.plan, bestand: D8VideoSeiteTests.bestand(video), tempo: 150))
        #expect(leer.naechste?.id == bau.lang.id)
        #expect(leer.szenen.first?.stand == .dran)

        let alle: Set<Kennung> = [bau.lang.id, bau.kurz.id, bau.ende.id]
        let fertig = try #require(VideoSeiteTimeline.bauen(
            plan: bau.plan, bestand: D8VideoSeiteTests.bestand(video, brauchbar: alle), tempo: 150))
        #expect(fertig.naechste == nil)
        #expect(!fertig.szenen.contains { $0.stand == .dran || $0.stand == .offen })
        #expect(fertig.zaehlung.gedreht == fertig.zaehlung.anzahl)
    }

    @Test("Stand passt zur Zählung: gedreht genau bei den gezählten Szenen mit Take, ohne Dreh genau bei denen, die nicht zählen")
    func standPasstZurZaehlung() throws {
        let video = BestandHilfen.video("Guss")
        let bau = D8VideoSeiteTests.plan(fuer: video)
        let bestand = D8VideoSeiteTests.bestand(video, brauchbar: [bau.kurz.id])
        let timeline = try #require(VideoSeiteTimeline.bauen(plan: bau.plan, bestand: bestand, tempo: 150))
        for szene in timeline.szenen {
            #expect((szene.stand == .gedreht) == szene.gedreht)
            #expect((szene.stand == .ohneDreh) == !szene.zaehlt)
        }
        #expect(timeline.szenen.filter { $0.stand == .gedreht }.count == timeline.zaehlung.gedreht)
    }

    @Test("Zeit: „von–bis“ jeder Szene aus ihren Grenzen; die Szenen schließen aneinander an")
    func zeitText() throws {
        let video = BestandHilfen.video("Guss")
        let bau = D8VideoSeiteTests.plan(fuer: video)
        let timeline = try #require(VideoSeiteTimeline.bauen(
            plan: bau.plan, bestand: D8VideoSeiteTests.bestand(video), tempo: 150))
        for szene in timeline.szenen {
            let erwartet = DauerText.uhr(ms: szene.vonMs) + "–" + DauerText.uhr(ms: szene.bisMs)
            #expect(szene.zeitText == erwartet)
        }
        let erste = try #require(timeline.szenen.first)
        #expect(erste.zeitText.hasPrefix(DauerText.uhr(ms: 0)))
    }

    @Test("Länge: Die längste Szene hat 1, die anderen ihren Teil davon, alle zwischen 0 und 1")
    func laengenAnteil() throws {
        let video = BestandHilfen.video("Guss")
        let bau = D8VideoSeiteTests.plan(fuer: video)
        let timeline = try #require(VideoSeiteTimeline.bauen(
            plan: bau.plan, bestand: D8VideoSeiteTests.bestand(video), tempo: 150))
        let dauern = timeline.szenen.map { $0.bisMs - $0.vonMs }
        let laengste = try #require(dauern.max())
        #expect(laengste > 0)
        for (index, szene) in timeline.szenen.enumerated() {
            let erwartet = Double(dauern[index]) / Double(laengste)
            #expect(abs(szene.laengenAnteil - erwartet) < 0.000_001)
            #expect(szene.laengenAnteil >= 0)
            #expect(szene.laengenAnteil <= 1)
        }
        let anteile = timeline.szenen.map(\.laengenAnteil)
        #expect(anteile.max() == 1)
        // Szene 1 hat 40 Wörter, Szene 2 nur 5: die lange ist länger.
        #expect(anteile[0] > anteile[1])
    }

    @Test("Wörter des Stands sind verschieden und nicht leer")
    func woerter() {
        let woerter = VideoSeiteSzenenStand.allCases.map(\.wort)
        #expect(Set(woerter).count == woerter.count)
        #expect(woerter.allSatisfy { !$0.isEmpty })
    }
}
