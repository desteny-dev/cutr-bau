import Foundation
import Testing
@testable import DrehKern

/// Gesprochene Wörter mit festen Zeiten (je 300 ms, 100 ms Abstand) und die Proben in `beispiele/stimme/`.
enum Sprechen {
    static func woerter(_ text: String, ab: Int = 1000) -> [Wort] {
        var t = ab
        return text.split(separator: " ").map { w in
            defer { t += 400 }
            return Wort(wort: String(w), vonMs: t, bisMs: t + 300)
        }
    }

    /// Das Beispiel aus Auftrag 10.
    static let beispielTeil = TeilText(teilId: Kennung(), nummer: 4, saetze: [
        "The second pour went in at 1150 degrees.", "This time I preheated the mould.",
    ])
    static let beispielGehoert = "the second poor went in at eleven fifty degrees this time i the second pour went in at 1150 degrees this time I preheated the mold"
    static var beispiel: [Wort] { woerter(beispielGehoert) }

    /// Ein Teil mit vier Sätzen ohne gemeinsame Wörter am Satzanfang.
    static let vierSaetze = TeilText(teilId: Kennung(), nummer: 2, saetze: [
        "The sand was far too wet that morning.",
        "So the metal boiled when it hit the mould.",
        "Next time I will dry the sand overnight.",
        "Then the crucible goes back into the furnace.",
    ])

    static let ordner = Beispiele.ordner.deletingLastPathComponent().appendingPathComponent("stimme")

    static func probe(_ name: String) throws -> Probe {
        try Probe.lesen(Data(contentsOf: ordner.appendingPathComponent(name + ".probe")))
    }

    static func alleProben() throws -> [Probe] {
        try FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "probe" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .map { try Probe.lesen(Data(contentsOf: $0)) }
    }

    /// Mitlesen über alle Wörter; die Meldungen der Neustarts.
    static func meldungen(_ teile: [TeilText], _ woerter: [Wort]) -> [String] {
        var m = Mitlesen(teile: teile)
        return woerter.compactMap { m.gehoert($0).neustart?.meldung }
    }

    static func zuordnen(_ p: Probe) -> ZuordnungErgebnis {
        Zuordnen.vorschlaege(teile: p.teilTexte, woerter: p.woerter, ereignisse: p.ereignisse, sprache: p.sprache)
    }

    static func knopfZeiten(_ p: Probe) -> [Int] {
        p.ereignisse.filter { $0.art == .takeEnde && $0.daten["urteil"] == .text("gut") }.map { $0.zeitMs }
    }
}

@Suite("Text-Abgleich: Normalisieren")
struct NormalisierenTests {
    func woerter(_ text: String, _ sprache: String = "en") -> [String] {
        Normalisieren.marken(text, sprache: sprache).marken.map { $0.wort }
    }

    @Test func grossKleinUndSatzzeichenZaehlenNicht() {
        #expect(woerter("The SECOND, pour!") == ["the", "second", "pour"])
        #expect(woerter("\"Mould's\" well-done.") == ["moulds", "well", "done"])
    }

    @Test func zahlenAlsZifferOderWort() {
        #expect(woerter("1150") == ["eleven", "fifty"])
        #expect(woerter("47") == ["forty", "seven"])
        #expect(woerter("2026") == ["two", "thousand", "twenty", "six"])
        #expect(woerter("1,200") == ["twelve", "hundred"])
        #expect(woerter("3.5") == ["three", "point", "five"])
        #expect(woerter("1st") == ["first"])
        #expect(woerter("47", "de") == ["siebenundvierzig"])
    }

    @Test func wortNummernZaehlenWoerterDesTexts() {
        #expect(Normalisieren.marken("at 1150 degrees").wortNummern == [0, 1, 1, 2])
        #expect(PlanRechnung.woerter(in: "The second pour went in at 1150 degrees.") == 8)
    }

    @Test func aehnlicheWoerterPassen() {
        func a(_ x: String, _ y: String) -> Double { Normalisieren.aehnlichkeit(Marke(x), Marke(y)) }
        #expect(a("mould", "mould") == 1)
        #expect(a("mould", "mold") == Normalisieren.passend)
        #expect(a("pour", "poor") == Normalisieren.passend)
        #expect(a("crucible", "crucial") == Normalisieren.passend)
        #expect(a("in", "on") == 0)
        #expect(a("sand", "table") == 0)
    }

    @Test func zoegerlaute() {
        #expect(Normalisieren.istZoegerlaut("uh", sprache: "en"))
        #expect(Normalisieren.istZoegerlaut("erm", sprache: "en"))
        #expect(!Normalisieren.istZoegerlaut("the", sprache: "en"))
    }

    @Test func saetzeTrennen() {
        #expect(Normalisieren.saetze("One two. Three four? Five!") == ["One two.", "Three four?", "Five!"])
    }
}

@Suite("Text-Abgleich: Stelle im Text")
struct MitlesenTests {
    @Test func beispielMeldetNeustartTake2() {
        var m = Mitlesen(teile: [Sprechen.beispielTeil])
        var meldungen: [String] = []
        for w in Sprechen.beispiel {
            if let n = m.gehoert(w).neustart { meldungen.append(n.meldung) }
        }
        #expect(meldungen == ["Neustart erkannt: Teil 4, Take 2 beginnt"])
        #expect(m.takes[Sprechen.beispielTeil.teilId] == 2)
        // Der Neustart beginnt beim zweiten „the“ (Wort 13).
        #expect(m.neustarts.first?.zeitMs == Sprechen.beispiel[12].vonMs)
    }

    @Test func beispielStelleNachJedemWort() {
        var m = Mitlesen(teile: [Sprechen.beispielTeil])
        let stellen = Sprechen.beispiel.map { m.gehoert($0).stelle.imText }
        // „degrees“ (Wort 9): Satz 1, Wort 8. „this time i“: Satz 2.
        #expect(stellen[8]?.satz == 0)
        #expect(stellen[8]?.wort == 7)
        #expect(stellen[11]?.satz == 1)
        #expect(stellen[11]?.wort == 2)
        // Nach „preheated the mold“ am Ende von Satz 2.
        #expect(stellen.last??.satz == 1)
        #expect(stellen.last??.wort == 5)
        #expect(stellen.allSatisfy { $0 != nil })
    }

    @Test func einWortSpringtNie() {
        var m = Mitlesen(teile: [Sprechen.vierSaetze])
        let text = "the sand was far too wet that morning so the metal crucible boiled when it hit the mould"
        var saetze: [Int] = []
        for w in Sprechen.woerter(text) { saetze.append(m.gehoert(w).stelle.imText?.satz ?? -1) }
        // „crucible“ steht in Satz 4, die Stelle bleibt in Satz 2.
        #expect(saetze[11] == 1)
        #expect(saetze.last == 1)
        #expect(m.neustarts.isEmpty)
    }

    @Test func einWortVonVornSpringtNichtZurueck() {
        var m = Mitlesen(teile: [Sprechen.vierSaetze])
        let text = "the sand was far too wet that morning so the metal boiled sand when it hit the mould next time"
        let stellen = Sprechen.woerter(text).map { m.gehoert($0).stelle.imText }
        #expect(stellen[12]?.satz == 1)
        #expect(stellen.last??.satz == 2)
        #expect(m.neustarts.isEmpty)
    }

    @Test func uebersprungenerSatzIstKeinNeustart() {
        var m = Mitlesen(teile: [Sprechen.vierSaetze])
        let text = "the sand was far too wet that morning next time I will dry the sand overnight"
        let stellen = Sprechen.woerter(text).map { m.gehoert($0).stelle.imText }
        #expect(stellen[11]?.satz == 2)
        #expect(stellen.last??.satz == 2)
        #expect(stellen.last??.wort == 7)
        #expect(m.neustarts.isEmpty)
    }

    @Test func zoegerlauteBewegenNichts() {
        var m = Mitlesen(teile: [Sprechen.vierSaetze])
        let text = "the sand uh was um far too erm wet that morning"
        let stellen = Sprechen.woerter(text).map { m.gehoert($0).stelle.imText }
        #expect(stellen[2]?.wort == 1)
        #expect(stellen.last??.satz == 0)
        #expect(stellen.last??.wort == 7)
    }

    @Test func verlorenNach8Sekunden() {
        var m = Mitlesen(teile: [Sprechen.vierSaetze])
        let woerter = Sprechen.woerter("the sand was far too wet that morning")
        for w in woerter { _ = m.gehoert(w) }
        let ende = woerter.last!.bisMs
        #expect(m.stelle(zeitMs: ende + 5000).imText?.satz == 0)
        #expect(m.stelle(zeitMs: ende + 9000).imText == nil)
        // Freies Reden mit Wörtern, die nicht im Text stehen, holt die Stelle nicht zurück.
        // Ein Wort je Sekunde, zusammen 11 s.
        let frei = "hang on my dog keeps barking give me one second okay".split(separator: " ")
        var letzte: Stelle?
        for (i, w) in frei.enumerated() {
            let t = ende + 1000 * (i + 1)
            letzte = m.gehoert(Wort(wort: String(w), vonMs: t, bisMs: t + 300)).stelle
        }
        if case .verloren = letzte {} else { Issue.record("Stelle sollte verloren sein: \(String(describing: letzte))") }
        // Weiterlesen bringt sie zurück.
        let weiter = Sprechen.woerter("so the metal boiled when", ab: ende + 13_000)
        var zurueck: Stelle?
        for w in weiter { zurueck = m.gehoert(w).stelle }
        #expect(zurueck?.imText?.satz == 1)
    }

    @Test func satzAngetippt() {
        var m = Mitlesen(teile: [Sprechen.vierSaetze])
        for w in Sprechen.woerter("the sand was far") { _ = m.gehoert(w) }
        let s = m.satzAngetippt(teil: 0, satz: 2, zeitMs: 3000)
        #expect(s.imText?.satz == 2)
        #expect(s.imText?.wort == 0)
        var letzte: Stelle?
        for w in Sprechen.woerter("next time I will", ab: 3500) { letzte = m.gehoert(w).stelle }
        #expect(letzte?.imText?.satz == 2)
        #expect(letzte?.imText?.wort == 3)
        #expect(m.neustarts.isEmpty)
    }

    @Test func zweiNeustartsHintereinander() throws {
        let p = try Sprechen.probe("zwei_neustarts")
        #expect(Sprechen.meldungen(p.teilTexte, p.woerter) == [
            "Neustart erkannt: Teil 7, Take 2 beginnt", "Neustart erkannt: Teil 7, Take 3 beginnt",
        ])
    }

    @Test func satzNeuBegonnen() throws {
        let p = try Sprechen.probe("neustart_mitten_im_satz")
        #expect(Sprechen.meldungen(p.teilTexte, p.woerter) == ["Neustart erkannt: Teil 11, Satz 3"])
    }

    @Test func satzZweimalGesagt() throws {
        let p = try Sprechen.probe("doppelter_satz")
        #expect(Sprechen.meldungen(p.teilTexte, p.woerter) == ["Neustart erkannt: Teil 9, Satz 4"])
    }

    @Test func falscheWoerterOhneFalschenNeustart() throws {
        let p = try Sprechen.probe("falsche_woerter")
        #expect(Sprechen.meldungen(p.teilTexte, p.woerter).isEmpty)
        // Etwa 10 % der Wörter sind falsch erkannt.
        let falsch = p.woerter.count - p.woerter.filter { w in
            p.teile.contains { $0.text.joined(separator: " ").lowercased().contains(w.wort.lowercased().trimmingCharacters(in: .punctuationCharacters)) }
        }.count
        #expect(Double(falsch) / Double(p.woerter.count) >= 0.07)
        #expect(Messung.messen(p).anteilRichtig >= Messung.zielRichtig)
    }
}

@Suite("Text-Abgleich: Abdeckung")
struct AbdeckungTests {
    @Test func beispielTake1EtwaSiebzigTake2Voll() {
        let saetze = Sprechen.beispielTeil.saetze
        let take1 = Array(Sprechen.beispiel[0..<12])
        let take2 = Array(Sprechen.beispiel[12...])
        let a1 = Abdeckung.prozent(saetze: saetze, woerter: take1)
        #expect(a1 >= 70 && a1 < 100)
        #expect(Abdeckung.prozent(saetze: saetze, woerter: take2) == 100)
    }

    @Test func halberTextUndNichts() {
        let saetze = Sprechen.vierSaetze.saetze
        let halb = Abdeckung.prozent(saetze: saetze, woerter: Sprechen.woerter(saetze[0] + " " + saetze[1]))
        #expect(halb >= 45 && halb <= 55)
        #expect(Abdeckung.prozent(saetze: saetze, woerter: []) == 0)
        #expect(Abdeckung.prozent(saetze: saetze, woerter: Sprechen.woerter(saetze.joined(separator: " "))) == 100)
    }

    @Test func zahlenZaehlenAlsEinWort() throws {
        let p = try Sprechen.probe("zahlen")
        let a = Abdeckung.prozent(saetze: p.teile[0].text, woerter: p.woerter)
        // „forty“ für 47 trifft nur die Hälfte von „forty seven“: zählt noch; „twelve hundred“ für 1,200 ganz.
        #expect(a >= 90)
    }
}

@Suite("Text-Abgleich: Zuordnen")
struct ZuordnenTests {
    @Test func beispielZweiTakes() {
        let z = Zuordnen.vorschlaege(teile: [Sprechen.beispielTeil], woerter: Sprechen.beispiel, ereignisse: [])
        #expect(z.vorschlaege.count == 2)
        #expect(z.vorschlaege.allSatisfy { $0.teil == 0 })
        let a1 = z.vorschlaege[0].abdeckung ?? 0
        #expect(a1 >= 70 && a1 < 100)
        #expect(z.vorschlaege[1].abdeckung == 100)
        #expect(z.vorschlaege[1].sicher)
        #expect(z.vorschlaege[0].bisMs <= z.vorschlaege[1].vonMs)
        // Zwischen zwei Takes liegt die Grenze in der Mitte der Lücke (Rand 250 ms, an der Mitte gekappt).
        let mitte = (Sprechen.beispiel[11].bisMs + Sprechen.beispiel[12].vonMs) / 2
        #expect(z.vorschlaege[1].vonMs == mitte)
        #expect(z.vorschlaege[0].bisMs == mitte)
        #expect(z.neustarts.map { $0.meldung } == ["Neustart erkannt: Teil 4, Take 2 beginnt"])
        #expect(z.takeVorschlaege.map { $0.sicher } == z.vorschlaege.map { $0.sicher })
    }

    @Test func wenigerAlsSiebzigProzentIstUnsicher() {
        let t = Sprechen.vierSaetze
        let z = Zuordnen.vorschlaege(teile: [t], woerter: Sprechen.woerter(t.saetze[0] + " " + t.saetze[1]), ereignisse: [])
        #expect(z.vorschlaege.count == 1)
        #expect(z.vorschlaege[0].gruende.contains(.abdeckungNiedrig))
        #expect(!z.vorschlaege[0].sicher)
    }

    @Test func zehnProzentFalscheWoerterSicher() throws {
        let p = try Sprechen.probe("falsche_woerter")
        let z = Sprechen.zuordnen(p)
        #expect(z.vorschlaege.map { $0.teil } == [0, 1])
        #expect(z.vorschlaege.allSatisfy { $0.sicher })
        #expect(z.neustarts.isEmpty)
    }

    @Test func knopfHatVorrangAlsGrenze() throws {
        let p = try Sprechen.probe("ohne_text_knoepfe")
        let knoepfe = Sprechen.knopfZeiten(p)
        let z = Sprechen.zuordnen(p)
        #expect(z.vorschlaege.map { $0.teil } == [0, 1, 2])
        #expect(z.vorschlaege[0].bisMs == knoepfe[0])
        #expect(z.vorschlaege[2].vonMs == knoepfe[1])
        #expect(z.vorschlaege[2].bisMs == knoepfe[2])
        #expect(z.vorschlaege[0].sicher)
        #expect(z.vorschlaege[2].sicher)
    }

    @Test func teilOhneTextZwischenKnoepfenImmerUnsicher() throws {
        let p = try Sprechen.probe("ohne_text_knoepfe")
        let knoepfe = Sprechen.knopfZeiten(p)
        let v = Sprechen.zuordnen(p).vorschlaege[1]
        #expect(v.teilId == p.teile[1].teilId)
        #expect(v.vonMs == knoepfe[0])
        #expect(v.bisMs == knoepfe[1])
        #expect(v.gruende == [.ohneText])
        #expect(v.abdeckung == nil)
        #expect(!v.takeVorschlag.sicher)
    }

    @Test func teilOhneTextInDerLuecke() throws {
        let p = try Sprechen.probe("ohne_text_luecke")
        let z = Sprechen.zuordnen(p)
        #expect(z.vorschlaege.map { $0.teil } == [0, 1, 2])
        let (vor, mitte, nach) = (z.vorschlaege[0], z.vorschlaege[1], z.vorschlaege[2])
        #expect(mitte.gruende == [.ohneText])
        #expect(mitte.vonMs >= vor.bisMs && mitte.bisMs <= nach.vonMs)
        #expect(mitte.bisMs - mitte.vonMs >= 7000)
    }

    @Test func ohneKnopfUndOhneLueckeKeinVorschlagFuerTeilOhneText() {
        // Teil ohne Text am Ende, nichts begrenzt ihn: kein Vorschlag.
        let ohne = TeilText(teilId: Kennung(), nummer: 3, saetze: [], festeDauerMs: 8000)
        let t = Sprechen.vierSaetze
        let z = Zuordnen.vorschlaege(teile: [t, ohne], woerter: Sprechen.woerter(t.saetze.joined(separator: " ")), ereignisse: [])
        #expect(z.vorschlaege.map { $0.teil } == [0])
    }

    @Test func knopfWidersprichtDerStimme() throws {
        let p = try Sprechen.probe("knopf_widerspricht")
        let knoepfe = Sprechen.knopfZeiten(p)
        let z = Sprechen.zuordnen(p)
        let teil6 = z.vorschlaege.filter { $0.teil == 0 }
        #expect(teil6.count == 2)
        #expect(teil6.allSatisfy { $0.gruende.contains(.widerspruchKnopf) })
        #expect(teil6.first?.bisMs == knoepfe[0])
        #expect(teil6.last?.vonMs == knoepfe[0])
        let teil7 = z.vorschlaege.filter { $0.teil == 1 }
        #expect(teil7.count == 1)
        #expect(teil7.first?.vonMs == knoepfe[1])
    }

    @Test func endeZuEndeMitDrehAblauf() throws {
        let plan = try DrehBeispiele.plan()
        var a = try DrehBeispiele.ablauf("in_einem_durch")
        let teile = TeilText.ausPlan(plan, teilIds: a.dreh.teilIds)
        #expect(teile.count == 6)
        #expect(teile[1].saetze.isEmpty)
        let dreiFehler = try #require(teile.first { $0.teilId == TeilId.dreiFehler })
        let woerter = Sprechen.woerter(dreiFehler.saetze.joined(separator: " "), ab: 2000)
        let ende = woerter.last!.bisMs / 1000 + 3
        try DrehBeispiele.spielen(&a, [(0, .starten), (ende, .fertig)])
        let z = Zuordnen.vorschlaege(plan: plan, dreh: a.mitEreignissen, woerter: woerter)
        #expect(z.vorschlaege.count == 1)
        try a.vorschlaegeSetzen(z.takeVorschlaege)
        _ = try a.zuordnungBestaetigen(zeitMs: (ende + 5) * 1000)
        let takes = TakeAbleitung.takes(a.mitEreignissen)
        #expect(takes.count == 1)
        #expect(takes.first?.teilId == TeilId.dreiFehler)
        #expect(takes.first?.urteil == .gut)
        #expect(takes.first?.sicher == true)
    }
}

@Suite("Text-Abgleich: Proben und Messung")
struct MessungTests {
    @Test func alleProbenLesbarUndBeschrieben() throws {
        let alle = try Sprechen.alleProben()
        #expect(alle.count >= 15)
        #expect(Set(alle.map { $0.name }).count == alle.count)
        for p in alle {
            #expect(!p.prueft.isEmpty)
            #expect(p.wahrheit != nil)
            #expect(!p.woerter.isEmpty)
            #expect(p.woerter == p.woerter.sorted { $0.vonMs < $1.vonMs })
        }
    }

    @Test func jedeProbeHaeltDieStelle() throws {
        for p in try Sprechen.alleProben() where p.art != .dynamisch {
            let e = Messung.messen(p)
            #expect(e.anteilRichtig >= 0.9, "\(p.name): \(e.anteilRichtig)")
        }
    }

    @Test func beispielAlsProbe() throws {
        let p = try Sprechen.probe("beispiel_teil4")
        let e = Messung.messen(p)
        #expect(e.neustartsSoll == 1)
        #expect(e.neustartsErkannt == 1)
        #expect(e.neustartsFalsch == 0)
        #expect(e.takesRichtig == e.takesSoll)
    }

    @Test func langerDurchlaufWenigFalscheNeustarts() throws {
        let p = try Sprechen.probe("langer_durchlauf")
        let e = Messung.messen(p)
        #expect(e.dauerMs >= 6 * 60_000)
        #expect(e.falscheJe10Min <= Messung.zielFalscheJe10Min)
        #expect(e.neustartsErkannt == e.neustartsSoll)
    }

    @Test func nochmalKnopfUndStimme() throws {
        let p = try Sprechen.probe("t1_nachbau")
        let e = Messung.messen(p)
        #expect(e.knopfNochmal == 1)
        #expect(e.knopfNochmalErkannt == 1)
    }

    @Test func messTabelleUndZiele() throws {
        let ergebnisse = try Sprechen.alleProben().map { Messung.messen($0) }
        let tabelle = Messung.tabelle(ergebnisse)
        print("MESSUNG-ANFANG\n" + tabelle + "\nMESSUNG-ENDE")
        let g = MessErgebnis.gesamt(ergebnisse)
        #expect(g.anteilRichtig >= Messung.zielRichtig)
        #expect(g.neustartsErkannt == g.neustartsSoll)
        #expect(g.falscheJe10Min <= Messung.zielFalscheJe10Min)
        #expect(tabelle.contains("| **Gesamt**"))
    }

    @Test func durchgangOhneWahrheitMisstImNachhinein() throws {
        let text = "The sand was far too wet. So the metal boiled.\n\nNext time I will dry the sand. Then it goes back in."
        let woerter = Sprechen.woerter("the sand was far too wet so the metal boiled next time I will dry the sand then it goes back in", ab: 500)
        let transkript = Transkript(clipId: Kennung(), sprache: "en", woerter: woerter)
        let start = Ereignis(drehId: Kennung(), geraetId: Kennung(), zeitMs: 4000, art: .aufnahmeStart)
        let p = Messung.durchgang(name: "d1", text: text, transkript: transkript, ereignisse: [start])
        #expect(p.teile.map { $0.text.count } == [2, 2])
        #expect(p.woerter.first?.vonMs == 4500)
        #expect(p.wahrheit == nil)
        let e = Messung.messen(p)
        #expect(e.nachhinein)
        #expect(e.anteilRichtig >= 0.95)
        #expect(Messung.tabelle([e]).contains("Nachhinein"))
    }

    /// Das Programm drehkern-messen auf einem Ordner wie T1 (Durchgang mit transkript.json, ereignisse.jsonl,
    /// Probetext im Ordner darüber) und auf den Proben.
    @Test func programmMisstDurchgaengeUndProben() throws {
        let kern = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let programm = kern.appendingPathComponent(".build/debug/drehkern-messen")
        guard FileManager.default.isExecutableFile(atPath: programm.path) else {
            Issue.record("drehkern-messen nicht gebaut: \(programm.path)")
            return
        }
        func ausfuehren(_ argumente: [String]) throws -> (code: Int32, text: String) {
            let p = Process()
            p.executableURL = programm
            p.arguments = argumente
            let rohr = Pipe()
            p.standardOutput = rohr
            try p.run()
            let daten = rohr.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            return (p.terminationStatus, String(decoding: daten, as: UTF8.self))
        }
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("t1-\(UUID().uuidString)")
        let durchgang = ordner.appendingPathComponent("durchgang_1")
        try FileManager.default.createDirectory(at: durchgang, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let text = "The sand was far too wet. So the metal boiled.\n\nNext time I will dry the sand. Then it goes back in.\n"
        try Data(text.utf8).write(to: ordner.appendingPathComponent("probetext_en.txt"))
        let woerter = Sprechen.woerter("the sand was far too wet so the metal boiled next time I will dry the sand then it goes back in")
        let kodierer = JSONEncoder()
        try kodierer.encode(Transkript(clipId: Kennung(), sprache: "en", woerter: woerter))
            .write(to: durchgang.appendingPathComponent("transkript.json"))
        let start = Ereignis(drehId: Kennung(), geraetId: Kennung(), zeitMs: 0, art: .aufnahmeStart)
        try EreignisDatei.schreiben([start]).write(to: durchgang.appendingPathComponent("ereignisse.jsonl"))
        let aus = ordner.appendingPathComponent("tabelle.md")

        let t1 = try ausfuehren([ordner.path, "--aus", aus.path])
        #expect(t1.code == 0)
        #expect(t1.text.contains("| durchgang_1 |"))
        #expect(t1.text.contains("Nachhinein"))
        #expect(FileManager.default.fileExists(atPath: aus.path))

        // Aufruf über eine Verknüpfung (wie /var → /private/var unter macOS): derselbe Ordner muss gleich gemessen werden.
        let verweis = FileManager.default.temporaryDirectory.appendingPathComponent("t1v-\(UUID().uuidString)")
        try FileManager.default.createSymbolicLink(at: verweis, withDestinationURL: ordner)
        defer { try? FileManager.default.removeItem(at: verweis) }
        let ueberVerweis = try ausfuehren([verweis.path])
        #expect(ueberVerweis.code == 0)
        #expect(ueberVerweis.text.contains("| durchgang_1 |"))

        let proben = try ausfuehren([Sprechen.ordner.path])
        #expect(proben.code == 0)
        #expect(proben.text.contains("| **Gesamt**"))
        #expect(proben.text.contains("| langer_durchlauf |"))
    }
}
