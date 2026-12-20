import Foundation
import Testing
@testable import DrehKern

/// Auftrag E02: endgültige Wörter, Pausen-Längen und die Wahl der Probe. Nur erfundene deutsche Wörter.
/// Erwartete Zahlen kommen aus den Eingaben (Lücken und Längen, mit denen die Wörter gebaut sind), nicht aus dem Kopf.
@Suite("Stimme: endgültige Wörter, Pausen, Probe (E02)")
struct StimmeE02Tests {
    /// Wörter hintereinander: je Wort seine Länge (ms) und die Lücke davor (ms). Das erste Wort beginnt bei 0 + Lücke.
    static func kette(_ teile: [(String, Int, Int)]) -> [Wort] {
        var jetzt = 0
        var aus: [Wort] = []
        for (text, laenge, luecke) in teile {
            jetzt += luecke
            aus.append(Wort(wort: text, vonMs: jetzt, bisMs: jetzt + laenge))
            jetzt += laenge
        }
        return aus
    }

    static let satz: [(String, Int, Int)] = [
        ("Heute", 400, 0), ("zeige", 350, 150), ("ich", 200, 100), ("dir", 200, 80),
        ("wie", 220, 1500), ("man", 220, 120), ("einen", 300, 90), ("Schnitt", 450, 3200),
        ("sauber", 400, 200), ("setzt", 380, 1250),
    ]

    // MARK: Pausen

    @Test("Pausen: alle Lücken ab 300 ms, in Reihenfolge")
    func pausenAusLuecken() {
        let woerter = Self.kette(Self.satz)
        let werte = Sprechauswertung.auswerten(woerter)
        let erwartet = Self.satz.dropFirst().map { $0.2 }.filter { $0 >= Sprechauswertung.pauseMindestMs }
        #expect(werte.pausenMs == erwartet)
        #expect(werte.woerter == Self.satz.count)
        #expect(werte.unplausibel == 0)
    }

    @Test("Pausen: Schwellen, längste und mittlere")
    func pausenSchwellen() {
        let werte = Sprechauswertung.auswerten(Self.kette(Self.satz))
        let luecken = Self.satz.dropFirst().map { $0.2 }
        #expect(werte.pausen(ab: Sprechauswertung.schwelleFreiMs) == luecken.filter { $0 >= 1200 }.count)
        #expect(werte.pausen(ab: Sprechauswertung.schwelleAblesenMs) == luecken.filter { $0 >= 3000 }.count)
        #expect(werte.laengstePauseMs == luecken.max())
        let pausen = luecken.filter { $0 >= Sprechauswertung.pauseMindestMs }.sorted()
        #expect(pausen.contains(werte.medianPauseMs))
    }

    @Test("Wörter je Minute: Wörter geteilt durch die Spanne")
    func woerterJeMinute() {
        let woerter = Self.kette(Self.satz)
        let werte = Sprechauswertung.auswerten(woerter)
        let spanne = (woerter.last?.bisMs ?? 0) - (woerter.first?.vonMs ?? 0)
        #expect(werte.spanneMs == spanne)
        let erwartet = Double(woerter.count) * 60_000 / Double(spanne)
        #expect(abs(werte.woerterProMinute - erwartet) < 0.0001)
    }

    @Test("Ohne Wörter: alles 0")
    func ohneWoerter() {
        let werte = Sprechauswertung.auswerten([])
        #expect(werte == Sprechwerte())
        #expect(werte.woerterProMinute == 0)
        #expect(werte.medianPauseMs == 0)
    }

    @Test("Unplausible Zeiten werden gezählt: Länge 0, zu lang, rückwärts, überlappend")
    func unplausibel() {
        let gut = Self.kette([("Das", 300, 0), ("geht", 300, 100)])
        #expect(Sprechauswertung.auswerten(gut).unplausibel == 0)
        let nullLang = gut + [Wort(wort: "hm", vonMs: 2000, bisMs: 2000)]
        #expect(Sprechauswertung.auswerten(nullLang).unplausibel == 1)
        let zuLang = gut + [Wort(wort: "Wurstbrot", vonMs: 1000, bisMs: 1000 + Sprechauswertung.wortMaxMs + 1)]
        #expect(Sprechauswertung.auswerten(zuLang).unplausibel == 1)
        let rueckwaerts = gut + [Wort(wort: "zurück", vonMs: 100, bisMs: 400)]
        #expect(Sprechauswertung.auswerten(rueckwaerts).unplausibel == 1)
        let ende = gut.last?.bisMs ?? 0
        let tief = gut + [Wort(wort: "drüber", vonMs: ende - Sprechauswertung.ueberlappungMaxMs - 10, bisMs: ende + 300)]
        #expect(Sprechauswertung.auswerten(tief).unplausibel == 1)
        let knapp = gut + [Wort(wort: "knapp", vonMs: ende - Sprechauswertung.ueberlappungMaxMs, bisMs: ende + 300)]
        #expect(Sprechauswertung.auswerten(knapp).unplausibel == 0)
    }

    @Test("Tabelle: eine Zeile je Durchgang, Zahlen aus der Rechnung, Komma statt Punkt")
    func tabelle() {
        let werte = Sprechauswertung.auswerten(Self.kette(Self.satz))
        let text = Sprechauswertung.tabelle([Sprechauswertung.Zeile(name: "frei_1", werte: werte)])
        let zeilen = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        #expect(zeilen.count > 3)
        #expect(zeilen[2].hasPrefix("| frei_1 | "))
        #expect(zeilen[2].contains("| \(werte.woerter) |"))
        #expect(zeilen[2].contains("3,2 s"))
        #expect(!zeilen[2].contains("3.2"))
        #expect(zeilen[0].contains("1,2 s"))
        #expect(zeilen[0].contains("3,0 s"))
    }

    // MARK: Endgültige Wörter

    @Test("HoerSammler: endgültige Wörter nur aus endgültigen Ergebnissen, jedes einmal")
    func sammlerEndgueltig() {
        let alle = Self.kette(Self.satz)
        var sammler = HoerSammler()
        // Zwei vorläufige Ergebnisse (das letzte Wort ist noch nicht sicher), dann das endgültige für die ersten fünf.
        let vorlaeufig1 = Array(alle[0..<2])
        let vorlaeufig2 = Array(alle[0..<4])
        let fertig1 = Array(alle[0..<5])
        let neu1 = sammler.neu(vorlaeufig1, endgueltig: false)
        let neu2 = sammler.neu(vorlaeufig2, endgueltig: false)
        #expect(sammler.endgueltigeWoerter.isEmpty)
        let neu3 = sammler.neu(fertig1, endgueltig: true)
        // Für die Anzeige kam jedes Wort genau einmal.
        #expect(neu1 + neu2 + neu3 == fertig1)
        #expect(sammler.endgueltigeWoerter == fertig1)
        // Zweites endgültiges Ergebnis: nur die neuen Wörter kommen dazu.
        let fertig2 = Array(alle[5...])
        _ = sammler.neu(fertig2, endgueltig: true)
        #expect(sammler.endgueltigeWoerter == alle)
        // Dasselbe noch einmal schickt nichts doppelt.
        _ = sammler.neu(fertig2, endgueltig: true)
        #expect(sammler.endgueltigeWoerter == alle)
    }

    @Test("HoerSammler: nur vorläufige Ergebnisse ergeben keine endgültigen Wörter")
    func sammlerNurVorlaeufig() {
        var sammler = HoerSammler()
        let alle = Self.kette(Self.satz)
        _ = sammler.neu(alle, endgueltig: false)
        #expect(sammler.endgueltigeWoerter.isEmpty)
    }

    @Test("Test-Zuhörer: endgültige Wörter sind alles, was er geliefert hat")
    func testZuhoererEndgueltig() async throws {
        let alle = Self.kette(Self.satz)
        let hoerer = TestZuhoerer(woerter: alle)
        let strom = try await hoerer.starten(sprache: "de")
        await hoerer.stoppen()
        var gehoert: [Wort] = []
        for await w in strom { gehoert.append(w) }
        #expect(gehoert == alle)
        let endgueltig = await hoerer.endgueltigeWoerter()
        #expect(endgueltig == alle)
        #expect(await hoerer.letzteSprache == "de")
    }

    // MARK: Probe

    @Test("Sprache: Codes wie de-DE und en_US werden erkannt, Fremdes nicht")
    func spracheAusCode() {
        #expect(ProbeSprache.aus(code: "de") == .deutsch)
        #expect(ProbeSprache.aus(code: "de-DE") == .deutsch)
        #expect(ProbeSprache.aus(code: "EN_us") == .englisch)
        #expect(ProbeSprache.aus(code: "fr") == nil)
        #expect(ProbeSprache.aus(code: "") == nil)
        #expect(ProbeSprache.kanal == .deutsch)
    }

    @Test("Probe-Art: Dauern, Text, Schwellen und Reihenfolge der Messung M0")
    func probeArt() {
        #expect(ProbeArt.ablesen.dauerMinuten == 5)
        #expect(ProbeArt.frei.dauerMinuten == 5)
        #expect(ProbeArt.lang.dauerMinuten == 12)
        #expect(ProbeArt.ablesen.mitText)
        #expect(!ProbeArt.frei.mitText)
        #expect(!ProbeArt.lang.mitText)
        #expect(ProbeArt.ablesen.pauseSchwelleMs == Sprechauswertung.schwelleAblesenMs)
        #expect(ProbeArt.frei.pauseSchwelleMs == Sprechauswertung.schwelleFreiMs)
        #expect(ProbeArt.ablesen.naechste == .frei)
        #expect(ProbeArt.frei.naechste == .lang)
        #expect(ProbeArt.lang.naechste == nil)
        for art in ProbeArt.allCases {
            #expect(art.anleitung.count == 3)
            #expect(art.anleitung.allSatisfy { !$0.isEmpty })
        }
        #expect(ProbeArt.lang.anleitung[1].contains("12"))
    }

    // MARK: Ohne Text

    @Test("Mitlesen ohne Text: kein Absturz, keine Stelle, keine Neustarts")
    func mitlesenOhneText() {
        let woerter = Self.kette(Self.satz)
        var leer = Mitlesen(teile: [], sprache: "de")
        var ohneSaetze = Mitlesen(teile: [TeilText(teilId: Kennung(), nummer: 1, saetze: [])], sprache: "de")
        for w in woerter {
            let a = leer.gehoert(w)
            let b = ohneSaetze.gehoert(w)
            #expect(a.neustart == nil)
            #expect(b.neustart == nil)
        }
        #expect(leer.neustarts.isEmpty)
        #expect(ohneSaetze.neustarts.isEmpty)
    }

    @Test("Aufnahme-Ansicht ohne Text: während der Aufnahme keine Zeilen, Stopp bleibt")
    func ansichtOhneText() {
        let ansicht = AufnahmeAnsicht.bauen(
            phase: .aufnahme, teilNummer: nil, takeNummer: nil, zeitText: "0:42", countdownRestMs: nil, satz: nil,
            saetze: [], vonVornMoeglich: false, bilanzText: "", geraete: [])
        #expect(ansicht.zustand == .waehrend)
        #expect(ansicht.zeilen.isEmpty)
        #expect(ansicht.zeitText == "0:42")
        #expect(ansicht.hauptKnopf == .stopp)
    }
}
