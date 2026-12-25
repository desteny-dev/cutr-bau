import Foundation
import Testing
@testable import DrehKern

@Suite("TL: Beispiel-Reihen für Katalog und App-Test")
struct TLBeispielTests {
    /// Das Fenster aus `soll_1`: 440 breit, 146 hoch.
    private func lage(_ hoehe: Double = 146, mitPlan: Bool = true) -> TimelineLage {
        TimelineLage(breite: 440, hoehe: hoehe, reihen: mitPlan ? 3 : 1, mitPlan: mitPlan)
    }

    private func anfang(_ reihe: FilmReihe, _ lage: TimelineLage) -> TimelineAusschnitt {
        lage.anfang(gesamtMs: reihe.gesamtMs, gemerkt: SchnittMassstab(), vonMs: reihe.spanneVonMs ?? reihe.gesamtMs,
                    bisMs: reihe.spanneBisMs ?? reihe.gesamtMs)
    }

    @Test("soll_1: Zeiten, Namen, Haken und Punkt wie im Bild; der Zeiger steht am linken Strich")
    func soll1() throws {
        let reihe = TimelineBeispiel.soll.reihe()
        #expect(reihe.spanneVonMs == 37_000)
        #expect(reihe.spanneBisMs == 46_000)
        #expect(reihe.zeigerMs == 37_000)
        let szenen = reihe.zeilen[1]
        #expect(szenen.map { $0.kurz } == ["1.1", "1.2", "2.1", "2.2", "2.3", "3.1", "3.2", "3.3", "4.1", "4.2"])
        #expect(szenen[2].vonMs == 30_000 && szenen[2].bisMs == 58_000)
        #expect(szenen[2].angefangen && !szenen[2].gedreht)
        #expect(szenen[1].gedreht)
        let b = reihe.zeilen[2][4]
        #expect(b.kurz == "b" && b.angefangen && b.gewaehlt)
        #expect(reihe.zeilen[2].filter { $0.gewaehlt }.count == 1)
        // Im Bild steht links 0:24.
        let a = anfang(reihe, lage())
        #expect(a.x(ms: 37_000) > 80 && a.x(ms: 37_000) < 110)
        #expect(a.x(ms: 78_000) < 440)
    }

    @Test("40 Abschnitte: lückenlos, die Striche rasten an Sätzen ein, ein Tipp auf die Szene macht die Spanne groß")
    func vierzig() throws {
        var beispiel = TimelineBeispiel.vierzig
        let reihe = beispiel.reihe()
        #expect(reihe.zeilen.map { $0.count } == [4, 12, 40])
        for zeile in reihe.zeilen {
            #expect(zeile.first?.vonMs == 0)
            #expect(zeile.last?.bisMs == reihe.gesamtMs)
            for (links, rechts) in zip(zeile, zeile.dropFirst()) { #expect(links.bisMs == rechts.vonMs) }
        }
        let szene = reihe.zeilen[1][4]
        beispiel.spanne?.antippen(szene.id)
        #expect(beispiel.spanne?.vonMs == szene.vonMs)
        #expect(beispiel.spanne?.bisMs == szene.bisMs)
        let abschnitt = try #require(reihe.zeilen[2].first { $0.vonMs == szene.vonMs })
        beispiel.spanne?.antippen(abschnitt.id)
        #expect(beispiel.spanne?.bisMs == abschnitt.bisMs)
        beispiel.spanne?.strichZiehen(.bis, zuMs: abschnitt.bisMs + 2_000)
        let bis = try #require(beispiel.spanne?.bisMs)
        #expect(bis > abschnitt.bisMs && bis < szene.bisMs)
    }

    @Test("soll_3: drei Stücke, 0:17, das nächste steht leer dahinter und passt ins Bild")
    func soll3() throws {
        let reihe = TimelineBeispiel.ohnePlan()
        #expect(DauerText.uhr(ms: reihe.zeigerMs) == "0:17")
        #expect(reihe.neu && reihe.neuGewaehlt)
        let l = lage(116, mitPlan: false)
        let a = anfang(reihe, l)
        let neu = try #require(l.neu(a))
        #expect(neu.x > a.x(ms: Double(reihe.gesamtMs)))
        #expect(neu.x + neu.breite <= 440)
        #expect(TimelineBeispiel.ohnePlan(gewaehlt: 1).zeilen[0][1].gewaehlt)
    }
}
