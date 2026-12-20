import Foundation
import Testing
@testable import DrehKern

/// Auftrag DA03: Erkennung danach (Takes und Prüf-Stücke einer ganzen Aufnahme) und die Speichergrenze im Nachhinein.
@Suite("Erkennung danach: Speichergrenze")
struct WegSpeicherTests {
    static func kurz(_ weg: [WegSchritt]) -> [[Int]] {
        weg.map { [$0.zustand, $0.von, Int($0.art.rawValue), $0.gehoert.vonMs] }
    }

    @Test func bloeckeGebenDenselbenWeg() throws {
        let p = try Sprechen.probe("langer_durchlauf")
        let folge = TextFolge(teile: p.teilTexte, sprache: p.sprache)
        let woerter = p.woerter.sorted { $0.vonMs < $1.vonMs }
        var ohne = AbgleichRegeln.standard
        ohne.wegGrenzeBytes = nil
        let ganz = WegSpeicherTests.kurz(Nachhinein.weg(folge: folge, woerter: woerter, regeln: ohne))
        #expect(!ganz.isEmpty)
        for block in [1, 7, 100, 999] {
            let inBloecken = WegSpeicherTests.kurz(Nachhinein.weg(folge: folge, woerter: woerter, regeln: ohne,
                                                                   blockWoerter: block))
            #expect(inBloecken == ganz, "Block \(block)")
        }
    }

    @Test func blockGroesseAusDerGrenze() {
        let alle = Nachhinein.blockWoerter(woerter: 3000, zustaende: 3001, grenzeBytes: nil)
        #expect(alle == 3000)
        let passt = Nachhinein.blockWoerter(woerter: 100, zustaende: 101, grenzeBytes: 1_000_000)
        #expect(passt == 100)
        let grenze = 16 * 1024 * 1024
        let block = Nachhinein.blockWoerter(woerter: 3000, zustaende: 3001, grenzeBytes: grenze)
        let tabelle = block * 3001 * Nachhinein.bytesJeZelle
        #expect(block < 3000)
        #expect(tabelle <= grenze / 2)
    }
}

@Suite("Erkennung danach: Takes und Prüf-Stücke")
struct ErkennungTests {
    static func da03() throws -> [Probe] {
        try Sprechen.alleProben().filter { $0.name.hasPrefix("da03_") }
    }

    static func eingang(_ p: Probe, clip: Int = 1) -> ErkennungsEingang? {
        Erkennung.eingang(bereiche: p.teilTexte, woerter: p.woerter, ereignisse: p.ereignisse, clip: clip, sprache: p.sprache)
    }

    /// Bereich, Anfang und Ende je Take (ohne die zufällige Take-Kennung).
    static func spannen(_ t: TakesErkannt) -> [[String]] {
        t.takes.map { [$0.bereichId.text, String($0.vonMs), String($0.bisMs)] }
    }

    @Test func jedeProbeTrifftIhreWahrheit() throws {
        let proben = try Self.da03()
        #expect(!proben.isEmpty)
        var deutsch = 0
        var frei = 0
        for p in proben {
            if p.sprache == "de" { deutsch += 1 }
            if Self.eingang(p)?.art == .frei { frei += 1 }
            let m = Messung.messen(p)
            #expect(m.erkennung, "\(p.name)")
            #expect(m.trifft, "\(p.name): \(m.abweichungen.joined(separator: "; "))")
        }
        #expect(deutsch >= 5)
        #expect(frei >= 3)
    }

    @Test func beispielRaketeHatSatzZeitenImTake() throws {
        let p = try Sprechen.probe("da03_beispiel_rakete")
        let e = try #require(Self.eingang(p))
        let ergebnis = Erkennung.erkennen(e)
        #expect(!ergebnis.takes.isEmpty)
        for t in ergebnis.takes {
            #expect(!t.saetze.isEmpty)
            for s in t.saetze {
                #expect(s.vonMs >= t.vonMs)
                #expect(s.bisMs <= t.bisMs)
            }
        }
    }

    @Test func nichtsUeberlapptUndJedeSpanneInDerAufnahme() throws {
        for p in try Self.da03() {
            var clip = 1
            while let e = Self.eingang(p, clip: clip) {
                let ergebnis = Erkennung.erkennen(e)
                let spannen = (ergebnis.takes.map { ($0.vonMs, $0.bisMs) } + ergebnis.pruefen.map { ($0.vonMs, $0.bisMs) })
                    .sorted { $0.0 < $1.0 }
                for (von, bis) in spannen {
                    let laenge = bis - von
                    #expect(laenge >= Erkennung.kuerzesterMs, "\(p.name)")
                    #expect(von >= e.aufnahme.startMs, "\(p.name)")
                    #expect(bis <= e.aufnahme.endeMs, "\(p.name)")
                }
                for i in spannen.indices.dropFirst() {
                    let davorEnde = spannen[i - 1].1
                    #expect(davorEnde <= spannen[i].0, "\(p.name)")
                }
                clip += 1
            }
        }
    }

    @Test func eingangLiestArtUndTipps() throws {
        let frei = try Sprechen.probe("da03_frei_weiter")
        let e = try #require(Self.eingang(frei))
        #expect(e.art == .frei)
        let grenzen = frei.ereignisse.filter { ereignis in
            if case .grenze? = ereignis.dynamisch { return true }
            return false
        }
        #expect(!grenzen.isEmpty)
        #expect(e.tipps.count == grenzen.count)

        let ohne = try #require(Self.eingang(try Sprechen.probe("da03_ohne_erkennung")))
        #expect(ohne.art == .ohneErkennung)
        let ablesen = try #require(Self.eingang(try Sprechen.probe("da03_beispiel_rakete")))
        #expect(ablesen.art == .ablesen)
    }

    @Test func freiNochmalSchneidetNicht() throws {
        let p = try Sprechen.probe("da03_frei_nochmal")
        let e = try #require(Self.eingang(p))
        #expect(e.art == .frei)
        #expect(e.tipps.contains { $0.grenze.tipp == .nochmal })
        var ohneNochmal = e
        ohneNochmal.tipps = e.tipps.filter { $0.grenze.tipp != .nochmal }
        let mit = Self.spannen(Erkennung.erkennen(e))
        let ohne = Self.spannen(Erkennung.erkennen(ohneNochmal))
        #expect(!mit.isEmpty)
        #expect(mit == ohne)
    }

    @Test func ohneErkennungOhneTippsEinTake() throws {
        let p = try Sprechen.probe("da03_ohne_erkennung")
        var e = try #require(Self.eingang(p))
        e.tipps = []
        let ergebnis = Erkennung.erkennen(e)
        #expect(ergebnis.takes.count == 1)
        let erstes = try #require(e.woerter.map { $0.vonMs }.min())
        let letztes = try #require(e.woerter.map { $0.bisMs }.max())
        let take = try #require(ergebnis.takes.first)
        #expect(take.vonMs <= erstes)
        #expect(take.bisMs >= letztes)
    }

    @Test func speichergrenzeAendertNichts() throws {
        let p = try Sprechen.probe("da03_zwanzig_minuten")
        let e = try #require(Self.eingang(p))
        var ohneGrenze = AbgleichRegeln.standard
        ohneGrenze.wegGrenzeBytes = nil
        let folge = TextFolge(teile: e.bereiche, sprache: e.sprache)
        let block = Nachhinein.blockWoerter(woerter: e.woerter.count, zustaende: folge.anzahl + 1,
                                            grenzeBytes: AbgleichRegeln.standard.wegGrenzeBytes)
        #expect(block < e.woerter.count)
        let mit = Self.spannen(Erkennung.erkennen(e))
        let ohne = Self.spannen(Erkennung.erkennen(e, regeln: ohneGrenze))
        #expect(!mit.isEmpty)
        #expect(mit == ohne)
    }

    @Test func bereicheAusDemPlan() {
        let abschnitte = [TeilAbschnitt(abSatz: 0), TeilAbschnitt(titel: "Zwei", abSatz: 1)]
        let geteilt = Teil(titel: "Rakete", art: .sprechen, text: ["Satz eins.", "Satz zwei.", "Satz drei."],
                           abschnitte: abschnitte)
        let handlung = Teil(titel: "Gießen", art: .handlung, text: ["Hier wird gegossen."])
        let schluss = Teil(titel: "Schluss", art: .sprechen, text: ["Danke fürs Zuschauen."])
        let kapitelA = Abschnitt(titel: "A", farbe: 1, zielDauerMs: 10_000, teile: [geteilt])
        let kapitelB = Abschnitt(titel: "B", farbe: 2, zielDauerMs: 10_000, teile: [handlung, schluss])
        let plan = Plan(videoId: Kennung(), abschnitte: [kapitelA, kapitelB])

        let alle = Erkennung.bereiche(plan: plan, schalter: .ablesen)
        let ids = alle.map { $0.teilId }
        let soll = [abschnitte[0].id, abschnitte[1].id, handlung.id, schluss.id]
        #expect(ids == soll)
        let nummern = alle.map { $0.nummer }
        #expect(nummern == [1, 2, 3, 4])
        #expect(alle[0].saetze == PlanGliederung.saetze(von: geteilt, abschnitt: 0))
        #expect(alle[1].saetze == PlanGliederung.saetze(von: geteilt, abschnitt: 1))
        #expect(alle[2].saetze.isEmpty)
        #expect(alle[3].saetze == PlanRechnung.abgleichText(schluss, schalter: .ablesen))

        let nurB = Erkennung.bereiche(plan: plan, auswahl: kapitelB.id, schalter: .ablesen)
        let nurBIds = nurB.map { $0.teilId }
        #expect(nurBIds == [handlung.id, schluss.id])
        let nurBNummern = nurB.map { $0.nummer }
        #expect(nurBNummern == [3, 4])

        let abHier = Erkennung.bereiche(plan: plan, auswahl: abschnitte[1].id, abHier: true, schalter: .ablesen)
        let abHierIds = abHier.map { $0.teilId }
        #expect(abHierIds == [abschnitte[1].id, handlung.id, schluss.id])

        let unbekannt = Erkennung.bereiche(plan: plan, auswahl: Kennung())
        #expect(unbekannt.isEmpty)

        let frei = Erkennung.bereiche(plan: plan, schalter: .frei)
        #expect(frei.allSatisfy { $0.saetze.isEmpty })
    }
}
