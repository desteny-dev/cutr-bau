import Foundation
import Testing
@testable import DrehKern

@Suite("Plan-Rechnung: Dauer, Warnung, Kürzen-Vorschau")
struct PlanRechnungTests {
    // MARK: Wörter und Tempo

    @Test("Wörter sind Stücke mit mindestens einem Buchstaben oder einer Ziffer")
    func woerterZaehlen() {
        #expect(PlanRechnung.woerter(in: "Das ist — ein Test!") == 4)
        #expect(PlanRechnung.woerter(in: "  ...  -  – \n 3D ä 42 ") == 3)
        #expect(PlanRechnung.woerter(in: "") == 0)
        #expect(PlanRechnung.woerter(in: "eins\tzwei\ndrei") == 3)
    }

    @Test("Tempo fehlt, ist 0 oder negativ: es gilt 150")
    func tempoStandard() {
        #expect(PlanRechnung.tempo(nil) == 150)
        #expect(PlanRechnung.tempo(0) == 150)
        #expect(PlanRechnung.tempo(-20) == 150)
        #expect(PlanRechnung.tempo(152) == 152)
        let teil = PlanBau.sprechen("T", woerter: 75)
        #expect(PlanRechnung.dauerMs(teil: teil, tempo: nil) == 30_000)
        #expect(PlanRechnung.dauerMs(teil: teil, tempo: 0) == 30_000)
        #expect(PlanRechnung.dauerMs(teil: teil, tempo: 75) == 60_000)
    }

    // MARK: Dauer

    @Test("Sprechen: Wörter ÷ Tempo; 152 Wörter bei Tempo 152 sind eine Minute")
    func sprechenDauer() {
        let teil = PlanBau.sprechen("T", woerter: 152)
        #expect(PlanRechnung.dauerMs(teil: teil, tempo: 152) == 60_000)
        // 100 Wörter bei 152: 39 473,7 ms, gerundet auf 39 474.
        #expect(PlanRechnung.dauerMs(woerter: 100, tempo: 152) == 39_474)
    }

    @Test("Handlung, B-Roll, Bildschirm: feste Dauer, fehlt sie 10 s; Sprechen ohne Text ebenso")
    func festeDauer() {
        #expect(PlanRechnung.dauerMs(teil: PlanBau.handlung("H", sekunden: 8), tempo: 150) == 8_000)
        #expect(PlanRechnung.dauerMs(teil: PlanBau.handlung("H", sekunden: nil), tempo: 150) == 10_000)
        for art in [TeilArt.bRoll, .bildschirm] {
            #expect(PlanRechnung.dauerMs(teil: Teil(titel: "X", art: art), tempo: 150) == 10_000)
            #expect(PlanRechnung.dauerMs(teil: Teil(titel: "X", art: art, festeDauerMs: 4000), tempo: 150) == 4_000)
        }
        #expect(PlanRechnung.dauerMs(teil: PlanBau.sprechen("S", woerter: 0), tempo: 150) == 10_000)
        // Stichworte allein machen keine Sprechdauer.
        let stichworte = Teil(titel: "S", art: .sprechen, stichworte: ["a", "b"], festeDauerMs: 6000)
        #expect(PlanRechnung.dauerMs(teil: stichworte, tempo: 150) == 6_000)
    }

    @Test("Abschnitt ohne Teile hat seine Ziel-Dauer, sonst die Summe; Plan ohne Teile = Summe der Ziele")
    func abschnittUndPlan() {
        let leer = PlanBau.plan([
            PlanBau.abschnitt("A", ziel: 30), PlanBau.abschnitt("B", ziel: 150),
            PlanBau.abschnitt("C", ziel: 120), PlanBau.abschnitt("D", ziel: 60),
        ])
        #expect(PlanRechnung.dauerMs(plan: leer, tempo: nil) == 360_000)
        #expect(DauerText.uhr(ms: 360_000) == "6:00")
        let mitTeilen = PlanBau.abschnitt("E", ziel: 999, [PlanBau.handlung("H", sekunden: 20), PlanBau.handlung("H", sekunden: nil)])
        #expect(PlanRechnung.dauerMs(abschnitt: mitTeilen, tempo: nil) == 30_000)
        #expect(PlanRechnung.dauerMs(plan: PlanBau.plan([]), tempo: nil) == 0)
    }

    @Test("Anzeige m:ss, ab 1 h h:mm:ss, auf ganze Sekunden gerundet")
    func anzeigeForm() {
        #expect(DauerText.uhr(ms: 0) == "0:00")
        #expect(DauerText.uhr(ms: 499) == "0:00")
        #expect(DauerText.uhr(ms: 500) == "0:01")
        #expect(DauerText.uhr(ms: 59_500) == "1:00")
        #expect(DauerText.uhr(ms: 399_499) == "6:39")
        #expect(DauerText.uhr(ms: 399_500) == "6:40")
        #expect(DauerText.uhr(ms: 3_725_000) == "1:02:05")
    }

    @Test("Beispiel des Auftrags: Abschnitte 0:40 · 1:30 · 3:00 · 1:30, zusammen 6:40")
    func beispielDauern() {
        let plan = PlanBau.beispiel()
        let anzeigen = plan.abschnitte.map { DauerText.uhr(ms: PlanRechnung.dauerMs(abschnitt: $0, tempo: 152)) }
        #expect(anzeigen == ["0:40", "1:30", "3:00", "1:30"])
        #expect(PlanRechnung.woerter(abschnitt: plan.abschnitte[2]) == 456)
        #expect(PlanRechnung.dauerMs(abschnitt: plan.abschnitte[2], tempo: 152) == 180_000)
        #expect(DauerText.uhr(ms: PlanRechnung.dauerMs(plan: plan, tempo: 152)) == "6:40")
    }

    // MARK: Warnung

    @Test("Beispiel: „③ 3:00 statt 2:20 · ~100 Wörter kürzen · dein Tempo 152 W/min“")
    func warnungBeispiel() throws {
        let warnung = try #require(PlanRechnung.warnung(plan: PlanBau.beispiel(), zielLaengeMs: 360_000, tempo: 152))
        #expect(warnung.satz == "③ 3:00 statt 2:20 · ~100 Wörter kürzen · dein Tempo 152 W/min")
        #expect(warnung.abschnittNummer == 3)
        #expect(warnung.istMs == 180_000)
        #expect(warnung.sollMs == 140_000)
        #expect(warnung.zuKuerzendeWoerter == 100)
        #expect(warnung.tempo == 152)
    }

    @Test("Abschnitt-Warnung zuerst, danach die Video-Warnung")
    func warnungReihenfolge() {
        let alle = PlanRechnung.warnungen(plan: PlanBau.beispiel(), zielLaengeMs: 360_000, tempo: 152)
        #expect(alle.map(\.abschnittNummer) == [3, nil])
        #expect(alle[1].satz == "Video 6:40 statt 6:00 · ~100 Wörter kürzen · dein Tempo 152 W/min")
    }

    @Test("Ohne Ziel-Länge gibt es keine Video-Warnung")
    func ohneZielLaenge() {
        let alle = PlanRechnung.warnungen(plan: PlanBau.beispiel(), zielLaengeMs: nil, tempo: 152)
        #expect(alle.count == 1)
        #expect(alle[0].abschnittNummer == 3)
        // Nur das Video ist zu lang, aber ohne Ziel-Länge: nichts.
        let plan = PlanBau.plan([
            PlanBau.abschnitt("A", ziel: 100, [PlanBau.handlung("H", sekunden: 109)]),
            PlanBau.abschnitt("B", ziel: 100, [PlanBau.handlung("H", sekunden: 109)]),
        ])
        #expect(PlanRechnung.warnung(plan: plan, zielLaengeMs: nil, tempo: nil) == nil)
    }

    @Test("Nur das Video ist zu lang: eine Video-Warnung")
    func nurVideo() throws {
        let plan = PlanBau.plan([
            PlanBau.abschnitt("A", ziel: 100, [PlanBau.handlung("H", sekunden: 109)]),
            PlanBau.abschnitt("B", ziel: 100, [PlanBau.handlung("H", sekunden: 109)]),
            PlanBau.abschnitt("C", ziel: 100, [PlanBau.handlung("H", sekunden: 109)]),
        ])
        // 327 s bei Ziel 290 s: 37 s zu viel = 92,5 Wörter bei Tempo 150 → ~90.
        let warnung = try #require(PlanRechnung.warnung(plan: plan, zielLaengeMs: 290_000, tempo: nil))
        #expect(warnung.abschnittNummer == nil)
        #expect(warnung.zuKuerzendeWoerter == 90)
        #expect(warnung.tempo == 150)
        #expect(warnung.satz == "Video 5:27 statt 4:50 · ~90 Wörter kürzen · dein Tempo 150 W/min")
    }

    @Test("Schwellen: mehr als 10 % UND mehr als 5 s")
    func schwellen() {
        func warnt(ist: Int, soll: Int) -> Bool {
            let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: soll, [PlanBau.handlung("H", sekunden: ist)])])
            return !PlanRechnung.warnungen(plan: plan, zielLaengeMs: nil, tempo: nil).isEmpty
        }
        #expect(!warnt(ist: 110, soll: 100))   // genau 10 %: nein
        #expect(warnt(ist: 111, soll: 100))    // über 10 % und über 5 s
        #expect(!warnt(ist: 24, soll: 20))     // 20 %, aber nur 4 s
        #expect(!warnt(ist: 25, soll: 20))     // 25 %, genau 5 s: nein
        #expect(warnt(ist: 26, soll: 20))      // 30 % und 6 s
        #expect(!warnt(ist: 90, soll: 100))    // kürzer: nie
    }

    @Test("Nichts zu lang: keine Warnung; Plan ohne Teile warnt nie")
    func keineWarnung() {
        let ok = PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [PlanBau.handlung("H", sekunden: 60)])])
        #expect(PlanRechnung.warnung(plan: ok, zielLaengeMs: 60_000, tempo: nil) == nil)
        let ohneTeile = PlanBau.plan([PlanBau.abschnitt("A", ziel: 60), PlanBau.abschnitt("B", ziel: 90)])
        #expect(PlanRechnung.warnung(plan: ohneTeile, zielLaengeMs: 150_000, tempo: nil) == nil)
        #expect(PlanRechnung.warnungen(plan: PlanBau.plan([]), zielLaengeMs: 0, tempo: nil).isEmpty)
    }

    @Test("Mehrere zu lange Abschnitte: der mit dem größten Überhang steht vorn")
    func wichtigsteZuerst() {
        let plan = PlanBau.plan([
            PlanBau.abschnitt("A", ziel: 60, [PlanBau.handlung("H", sekunden: 80)]),
            PlanBau.abschnitt("B", ziel: 60, [PlanBau.handlung("H", sekunden: 120)]),
        ])
        let alle = PlanRechnung.warnungen(plan: plan, zielLaengeMs: nil, tempo: nil)
        #expect(alle.map(\.abschnittNummer) == [2, 1])
        #expect(alle[0].satz.hasPrefix("② 2:00 statt 1:00"))
    }

    @Test("Day-13-Dateien (Tempo 152 aus dem Kanal): Dauern und Warnung nach den Regeln")
    func day13Dateien() throws {
        let day13 = try Day13.laden()
        let plan = try #require(day13.plaene["day13"])
        let tempo = day13.kanal.tempoWoerterProMinute
        #expect(tempo == 152)
        let anzeigen = plan.abschnitte.map { DauerText.uhr(ms: PlanRechnung.dauerMs(abschnitt: $0, tempo: tempo)) }
        #expect(anzeigen == ["0:43", "1:37", "3:21", "1:32"])
        #expect(PlanRechnung.woerter(abschnitt: plan.abschnitte[2]) == 458)
        let alle = PlanRechnung.warnungen(plan: plan, zielLaengeMs: day13.video("day13").zielLaengeMs, tempo: tempo)
        #expect(alle.map(\.abschnittNummer) == [3, nil])
        #expect(alle[0].satz == "③ 3:21 statt 2:20 · ~150 Wörter kürzen · dein Tempo 152 W/min")
        // Day 14 hat nur Abschnitte ohne Teile: genau 6:00, keine Warnung.
        let day14 = try #require(day13.plaene["day14"])
        #expect(PlanRechnung.dauerMs(plan: day14, tempo: tempo) == 360_000)
        #expect(PlanRechnung.warnung(plan: day14, zielLaengeMs: 360_000, tempo: tempo) == nil)
    }

    // MARK: Kürzen-Vorschau

    @Test("Beispiel: Abschnitt 3 vorher 3:00, nachher 2:20, fällt weg 102 Wörter")
    func vorschauBeispiel() {
        let jetzt = PlanBau.beispiel()
        let vorschlag = PlanBau.beispielVorschlag(von: jetzt)
        #expect(PlanRechnung.woerter(abschnitt: vorschlag.abschnitte[2]) == 354)
        let vorschau = PlanRechnung.kuerzenVorschau(jetzt: jetzt, vorschlag: vorschlag, tempo: 152)
        let drei = vorschau.zeilen[2]
        #expect(drei.nummer == 3)
        #expect(DauerText.uhr(ms: drei.vorherMs) == "3:00")
        #expect(DauerText.uhr(ms: drei.nachherMs) == "2:20")
        #expect(drei.woerterWeg == 102)
        #expect(vorschau.zeilen.map(\.woerterWeg) == [0, 0, 102, 0])
        #expect(vorschau.woerterWeg == 102)
        #expect(DauerText.uhr(ms: vorschau.vorherMs) == "6:40")
        #expect(DauerText.uhr(ms: vorschau.nachherMs) == "6:00")
    }

    @Test("Vorschau: ein Vorschlag, der nicht kürzer ist, lässt keine Wörter wegfallen")
    func vorschauLaenger() {
        let jetzt = PlanBau.beispiel()
        var laenger = jetzt
        laenger.abschnitte[2].teile[2].text = [PlanBau.woerter(300)]
        let vorschau = PlanRechnung.kuerzenVorschau(jetzt: jetzt, vorschlag: laenger, tempo: 152)
        #expect(vorschau.zeilen[2].woerterWeg == 0)
        #expect(vorschau.zeilen[2].nachherMs > vorschau.zeilen[2].vorherMs)
    }

    @Test("Vorschau: Zuordnung über die Kennung, sonst über die Stelle; fehlender Abschnitt fällt ganz weg")
    func vorschauZuordnung() {
        let jetzt = PlanBau.beispiel()
        // Abschnitte vertauscht: die Kennung entscheidet.
        var vertauscht = jetzt
        vertauscht.abschnitte.swapAt(0, 3)
        let a = PlanRechnung.kuerzenVorschau(jetzt: jetzt, vorschlag: vertauscht, tempo: 152)
        #expect(a.zeilen.map(\.nachherMs) == a.zeilen.map(\.vorherMs))
        // Neue Kennungen: gleiche Stelle gilt als gleicher Abschnitt.
        var neueIds = jetzt
        for i in neueIds.abschnitte.indices { neueIds.abschnitte[i].id = Kennung() }
        neueIds.abschnitte[2].teile[2].text = [PlanBau.woerter(50)]
        let b = PlanRechnung.kuerzenVorschau(jetzt: jetzt, vorschlag: neueIds, tempo: 152)
        #expect(b.zeilen[2].woerterWeg == 102)
        // Vorschlag ohne den letzten Abschnitt.
        var kuerzer = jetzt
        kuerzer.abschnitte.removeLast()
        let c = PlanRechnung.kuerzenVorschau(jetzt: jetzt, vorschlag: kuerzer, tempo: 152)
        #expect(c.zeilen[3].nachherMs == 0)
        #expect(c.zeilen[3].vorherMs == 90_000)
    }
}
