import Foundation
import Testing
@testable import DrehKern

/// Auftrag DA04: Erkennung laufend – Wort für Wort, feste und vorläufige Takes, End-Durchgang.
@Suite("Erkennung laufend")
struct LaufendeErkennungTests {
    /// Eine Aufnahme Eingabe für Eingabe nachspielen; `nachJeder` sieht den Stand nach jeder Eingabe.
    static func nachspielen(_ e: ErkennungsEingang, regeln: AbgleichRegeln = .standard,
                            nachJeder: (LaufendeErkennung) -> Void = { _ in }) -> LaufendeErkennung {
        var laufend = LaufendeErkennung(e, regeln: regeln)
        for x in LaufendeErkennung.eingaben(e) {
            laufend.anwenden(x)
            nachJeder(laufend)
        }
        return laufend
    }

    @Test func alleProbenOhneAbweichung() throws {
        let proben = try Sprechen.alleProben()
        #expect(proben.count >= 36)
        var fest = 0
        var woerter = 0
        var gesamt: Duration = .zero
        for p in proben {
            let m = Messung.messenLaufend(p)
            #expect(m.aufnahmen >= 1, "\(p.name)")
            #expect(m.abweichungen.isEmpty, "\(p.name): \(m.abweichungen)")
            #expect(m.endeAnders == 0, "\(p.name)")
            #expect(m.groessteVerschiebungMs <= LaufendeErkennung.gleichToleranzMs, "\(p.name)")
            fest += m.festeTakes
            woerter += m.woerter
            gesamt += m.zeitGesamt
        }
        #expect(fest > 0)
        let msJeWort = Messung.ms(gesamt) / Double(max(woerter, 1))
        print("Erkennung laufend: \(woerter) Wörter, \(fest) feste Takes, \(String(format: "%.2f", msJeWort)) ms je Wort (Debug-Bau)")
        // Nur eine lockere Grenze (Debug-Bau, Rechner unter Last); das Ziel (unter 5 ms, Release) misst `drehkern-messen --live`.
        #expect(msJeWort < 50)
    }

    @Test func raketeZweiFesteEinerVorlaeufigKennungBleibt() throws {
        let p = try Sprechen.probe("da03_beispiel_rakete")
        let e = try #require(ErkennungTests.eingang(p))
        let laufend = Self.nachspielen(e)
        let stand = laufend.stand
        let festMarken = stand.takes.map { $0.fest }
        #expect(festMarken == [true, true, false])
        let ende = laufend.ende(endeMs: e.aufnahme.endeMs)
        #expect(laufend.abweichungen(zu: ende).isEmpty)
        let ids = ende.takes.map { $0.takeId }
        for t in stand.takes where t.fest {
            #expect(ids.contains(t.take.takeId))
        }
        let vorlaeufig = try #require(stand.takes.last)
        #expect(!ids.contains(vorlaeufig.take.takeId))
        #expect(stand.festBisMs == stand.takes[1].take.bisMs)
    }

    @Test func festerTakeAendertSichNieMehr() throws {
        for name in ["da03_beispiel_rakete", "da03_ohne_erkennung", "da03_ohne_text_tipps", "langer_durchlauf", "t1_nachbau"] {
            let e = try #require(ErkennungTests.eingang(try Sprechen.probe(name)))
            var gesehen: [Kennung: ErkannterTake] = [:]
            var geaendert = 0
            var festBis = e.aufnahme.startMs
            var rueckwaerts = 0
            _ = Self.nachspielen(e) { l in
                let s = l.stand
                if s.festBisMs < festBis { rueckwaerts += 1 }
                festBis = s.festBisMs
                let feste = s.takes.filter { $0.fest }.map { $0.take }
                for t in feste {
                    if let alt = gesehen[t.takeId], alt != t { geaendert += 1 }
                    gesehen[t.takeId] = t
                }
                // jeder einmal feste Take bleibt fest und im Stand
                let jetzt = Set(feste.map { $0.takeId })
                if !Set(gesehen.keys).isSubset(of: jetzt) { geaendert += 1 }
            }
            #expect(geaendert == 0, "\(name)")
            #expect(rueckwaerts == 0, "\(name)")
            #expect(!gesehen.isEmpty, "\(name)")
        }
    }

    @Test func endeGleichtDerErkennungDanach() throws {
        let e = try #require(ErkennungTests.eingang(try Sprechen.probe("da03_gleicher_satz")))
        let laufend = Self.nachspielen(e)
        let danach = Messung.ohneKennungen(Erkennung.erkennen(e))
        let ende = Messung.ohneKennungen(laufend.ende(endeMs: e.aufnahme.endeMs))
        #expect(ende == danach)
        // mit den endgültigen Wörtern von außen: dasselbe
        let vonAussen = Messung.ohneKennungen(laufend.ende(woerter: e.woerter, endeMs: e.aufnahme.endeMs))
        #expect(vonAussen == danach)
    }

    @Test func vorwaertsWegGleichtDemWegImNachhinein() throws {
        let p = try Sprechen.probe("langer_durchlauf")
        let folge = TextFolge(teile: p.teilTexte, sprache: p.sprache)
        let woerter = p.woerter.sorted { $0.vonMs < $1.vonMs }
        var ohne = AbgleichRegeln.standard
        ohne.wegGrenzeBytes = nil
        let ganz = WegSpeicherTests.kurz(Nachhinein.weg(folge: folge, woerter: woerter, regeln: ohne))
        #expect(!ganz.isEmpty)
        for zeilen in [5, 7, 100] {
            var klein = AbgleichRegeln.standard
            klein.wegGrenzeBytes = zeilen * 2 * (folge.anzahl + 1) * Nachhinein.bytesJeZelle
            var v = VorwaertsWeg(folge: folge, regeln: klein)
            #expect(v.hoechstensZeilen == zeilen)
            for w in woerter { v.hinzu(folge.gehoert(w)) }
            #expect(v.zeilenImSpeicher <= zeilen)
            let vorwaerts = WegSpeicherTests.kurz(v.weg())
            #expect(vorwaerts == ganz, "Zeilen \(zeilen)")

            // Die ersten Wörter abschneiden: der Rückweg ist derselbe, nur ohne sie.
            let abgeschnitten = woerter.count / 3
            let marken = woerter.prefix(abgeschnitten).map { folge.gehoert($0).count }.reduce(0, +)
            v.abschneiden(woerter: abgeschnitten)
            let rest = WegSpeicherTests.kurz(v.weg())
            let erwartet = Array(ganz.dropFirst(marken))
            #expect(rest == erwartet, "Zeilen \(zeilen), abgeschnitten")
        }
    }

    @Test func pauseSpaetestensUndTippLoesenRechnungAus() {
        let bereich = TeilText(teilId: Kennung(), nummer: 1, saetze: ["One two three four five six seven eight nine ten."])
        var l = LaufendeErkennung(bereiche: [bereich], startMs: 0)
        l.wort(Wort(wort: "one", vonMs: 100, bisMs: 400))
        l.wort(Wort(wort: "two", vonMs: 500, bisMs: 800))
        let ohnePause = l.rechnungen
        #expect(ohnePause == 0)
        // 0,7 s Stille vor dem nächsten Wort: erst rechnen, dann das Wort
        l.wort(Wort(wort: "three", vonMs: 1500, bisMs: 1800))
        let nachPause = l.rechnungen
        #expect(nachPause == ohnePause + 1)
        // Wörter ohne Pause: spätestens 2 s nach der letzten Rechnung
        var zeit = 1900
        while zeit < 3600 {
            l.wort(Wort(wort: "four", vonMs: zeit, bisMs: zeit + 250))
            zeit += 300
        }
        let nachZweiSekunden = l.rechnungen
        #expect(nachZweiSekunden == nachPause + 1)
        // noch ein Wort ohne Pause (keine Rechnung), dann die Uhr in der Stille: Pause nach neuen Wörtern
        l.wort(Wort(wort: "five", vonMs: zeit, bisMs: zeit + 250))
        let nachWort = l.rechnungen
        #expect(nachWort == nachZweiSekunden)
        l.uhr(zeit + 250 + LaufendeErkennung.pauseMs - 100)
        let zuFrueh = l.rechnungen
        #expect(zuFrueh == nachWort)
        l.uhr(zeit + 250 + LaufendeErkennung.pauseMs)
        let nachUhr = l.rechnungen
        #expect(nachUhr == nachWort + 1)
        // Tipp: sofort
        l.tipp(ErkennungsTipp(zeitMs: zeit + 1000, grenze: Grenze(tipp: .weiter)))
        let nachTipp = l.rechnungen
        #expect(nachTipp == nachUhr + 1)
    }
}
