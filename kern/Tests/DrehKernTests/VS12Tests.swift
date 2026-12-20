import Foundation
import Testing
@testable import DrehKern

// Auftrag VS12: Claude sieht den Dreh. Gehörte Wörter je Take gehen als `take_woerter` an den Server, Claudes Empfehlung kommt als
// `take_bewertet` (Quelle ki) zurück; die Bewertung des Nutzers bleibt unberührt und geht vor.
// Erwartete Werte kommen aus den Eingaben (Wörter, Takes) und aus dem Kern selbst, nicht aus Kopf-Rechnungen. Alle Daten sind erfunden.

enum VS12Bau {
    static let drehId = Kennung()
    static let regie = Kennung()
    static let bereich = Kennung()
    static let take1 = Kennung()
    static let take2 = Kennung()
    static let take3 = Kennung()
    static let start = Zeitpunkt(millisekunden: 1_000_000)

    static func dreh(extra: [Ereignis] = []) -> DrehMitEreignissen {
        let d = Dreh(id: drehId, videoId: nil, nummer: 1, art: .dynamisch, teilIds: [], start: start)
        let takes = [
            BelegungTests.take(take1, 1_000, 5_000, bereich: bereich),
            BelegungTests.take(take2, 10_000, 20_000, bereich: bereich),
            BelegungTests.take(take3, 30_000, 40_000, bereich: bereich),
        ]
        let erkannt = Ereignis.takesErkannt(drehId: drehId, regieId: regie, zeitMs: 61_000,
                                            inhalt: TakesErkannt(clip: 1, takes: takes, pruefen: []))
        let ereignisse: [Ereignis] = [
            Ereignis.aufnahmeStart(drehId: drehId, regieId: regie, zeitMs: 0, bereichId: bereich),
            Ereignis(drehId: drehId, geraetId: regie, zeitMs: 60_000, art: .aufnahmeEnde),
            erkannt,
        ]
        return DrehMitEreignissen(dreh: d, ereignisse: ereignisse + extra)
    }

    static func clip() throws -> Clip {
        let name = try #require(Clipname(videoKuerzel: "D13", drehNummer: 1, geraet: .d, nummer: 1))
        return Clip(drehId: drehId, geraetId: regie, dateiname: name.text, start: start, dauerMs: 60_000)
    }

    /// Wörter in Clip-Zeit; die Aufnahme beginnt bei 0, Clip-Zeit und Dreh-Zeit sind hier gleich.
    static let eins = Wort(wort: "eins", vonMs: 1_500, bisMs: 1_800)
    static let zwei = Wort(wort: "zwei", vonMs: 12_000, bisMs: 12_500)
    static let draussen = Wort(wort: "draussen", vonMs: 25_000, bisMs: 25_500)
    static let drei = Wort(wort: "drei", vonMs: 31_000, bisMs: 31_400)

    static func transkript(_ clip: Clip, _ woerter: [Wort]) -> Transkript {
        Transkript(clipId: clip.id, sprache: "de", woerter: woerter)
    }

    /// Alle Inhalte der `take_woerter` einer Liste von Ereignissen, nach Take.
    static func woerter(_ ereignisse: [Ereignis]) -> [Kennung: TakeWoerterInhalt] {
        var je: [Kennung: TakeWoerterInhalt] = [:]
        for e in ereignisse {
            if case .takeWoerter(let w)? = e.dynamisch { je[w.takeId] = w }
        }
        return je
    }

    static func mit(_ dreh: DrehMitEreignissen, _ neue: [Ereignis]) -> DrehMitEreignissen {
        DrehMitEreignissen(dreh: dreh.dreh, ereignisse: dreh.ereignisse + neue)
    }
}

@Suite("Claude sieht den Dreh (VS12)")
struct VS12Tests {
    typealias B = VS12Bau

    // MARK: Format

    @Test("take_woerter: kommt nach Schreiben und Lesen gleich zurück, auch ohne Wörter; die Art heißt take_woerter")
    func woerterHinUndZurueck() throws {
        let faelle: [TakeWoerterInhalt] = [
            TakeWoerterInhalt(takeId: B.take1, bereichId: B.bereich, vonMs: 1_000, bisMs: 5_000, woerter: [B.eins, B.zwei]),
            TakeWoerterInhalt(takeId: B.take2, bereichId: B.bereich, vonMs: 0, bisMs: 10, woerter: []),
        ]
        for inhalt in faelle {
            let e = Ereignis.takeWoerter(drehId: B.drehId, regieId: B.regie, zeitMs: 2_000, inhalt: inhalt)
            let daten = try JSONEncoder().encode(e)
            let zurueck = try JSONDecoder().decode(Ereignis.self, from: daten)
            #expect(zurueck == e)
            #expect(zurueck.dynamisch == DynamischesEreignis.takeWoerter(inhalt))
            #expect(zurueck.maengel.isEmpty, "\(zurueck.maengel)")
        }
        #expect(EreignisArt.takeWoerter.rawValue == "take_woerter")
    }

    @Test("take_woerter: fehlender Bereich, Wort ohne Zeit, leeres Wort, fremdes Feld und zu viele Wörter sind Mängel")
    func woerterMaengel() {
        let take: JSONWert = .text(B.take1.text)
        let bereich: JSONWert = .text(B.bereich.text)
        let gutesWort: JSONWert = .objekt([DatenSchluessel.wort: .text("eins"), DatenSchluessel.vonMs: .ganzzahl(1),
                                           DatenSchluessel.bisMs: .ganzzahl(2)])
        func rumpf(_ wortliste: [JSONWert]) -> [String: JSONWert] {
            [DatenSchluessel.takeId: take, DatenSchluessel.bereichId: bereich, DatenSchluessel.vonMs: .ganzzahl(0),
             DatenSchluessel.bisMs: .ganzzahl(10), DatenSchluessel.woerter: .liste(wortliste)]
        }
        var ohneBereich = rumpf([gutesWort])
        ohneBereich[DatenSchluessel.bereichId] = nil
        var fremd = rumpf([gutesWort])
        fremd["geheim"] = .text("x")
        let ohneZeit: JSONWert = .objekt([DatenSchluessel.wort: .text("eins"), DatenSchluessel.vonMs: .ganzzahl(1)])
        let leeresWort: JSONWert = .objekt([DatenSchluessel.wort: .text(""), DatenSchluessel.vonMs: .ganzzahl(1),
                                            DatenSchluessel.bisMs: .ganzzahl(2)])
        let zuViele = [JSONWert](repeating: gutesWort, count: TakeWoerterInhalt.hoechstWoerter + 1)
        let faelle: [[String: JSONWert]] = [ohneBereich, fremd, rumpf([ohneZeit]), rumpf([leeresWort]), rumpf(zuViele)]
        for daten in faelle {
            let e = Ereignis(drehId: B.drehId, geraetId: B.regie, zeitMs: 0, art: .takeWoerter, daten: daten)
            #expect(!e.maengel.isEmpty)
        }
        // Das Ganze mit einem guten Wort ist in Ordnung.
        let gut = Ereignis(drehId: B.drehId, geraetId: B.regie, zeitMs: 0, art: .takeWoerter, daten: rumpf([gutesWort]))
        #expect(gut.maengel.isEmpty, "\(gut.maengel)")
        #expect(gut.dynamisch != nil)
    }

    // MARK: Wörter je Take

    @Test("Wörter je Take: jeder Take, der steht, bekommt seine Wörter; ein Wort außerhalb aller Takes kommt nirgends vor")
    func woerterJeTake() throws {
        let clip = try B.clip()
        let t = B.transkript(clip, [B.eins, B.zwei, B.draussen, B.drei])
        let dreh = B.dreh()
        let neue = TakeWoerterAbleitung.neue(dreh: dreh, clips: [clip], transkripte: [t], jetzt: B.start)
        #expect(neue.count == 3)
        let je = B.woerter(neue)
        #expect(je[B.take1]?.woerter == [B.eins])
        #expect(je[B.take2]?.woerter == [B.zwei])
        #expect(je[B.take3]?.woerter == [B.drei])
        #expect(je[B.take1]?.bereichId == B.bereich)
        let spanne = try #require(Belegung.aus(dreh).spanne(B.take2))
        #expect(je[B.take2]?.vonMs == spanne.vonMs)
        #expect(je[B.take2]?.bisMs == spanne.bisMs)
        // Von der Regie, nie vor dem letzten Ereignis des Drehs.
        let letztes = dreh.ereignisse.map { $0.zeitMs }.max() ?? 0
        let alleVonRegie = neue.allSatisfy { $0.geraetId == B.regie && $0.art == .takeWoerter }
        let keinesFrueher = neue.allSatisfy { $0.zeitMs >= letztes }
        #expect(alleVonRegie)
        #expect(keinesFrueher)
        for e in neue { #expect(e.maengel.isEmpty, "\(e.maengel)") }
    }

    @Test("Wörter je Take: was der Server schon hat, kommt nicht noch einmal; neue Wörter ersetzen die alten und liegen nie früher")
    func woerterEinmalUndErsetzen() throws {
        let clip = try B.clip()
        let dreh = B.dreh()
        let t = B.transkript(clip, [B.eins, B.zwei, B.drei])
        let erste = TakeWoerterAbleitung.neue(dreh: dreh, clips: [clip], transkripte: [t], jetzt: B.start)
        let danach = B.mit(dreh, erste)
        let nochmal = TakeWoerterAbleitung.neue(dreh: danach, clips: [clip], transkripte: [t], jetzt: B.start)
        #expect(nochmal.isEmpty)

        // Ein Wort kommt hinzu: nur Take 2 ändert sich.
        let mehr = Wort(wort: "noch", vonMs: 14_000, bisMs: 14_300)
        let t2 = B.transkript(clip, [B.eins, B.zwei, mehr, B.drei])
        let spaeter = Zeitpunkt(millisekunden: B.start.millisekunden + 500_000)
        let ersatz = TakeWoerterAbleitung.neue(dreh: danach, clips: [clip], transkripte: [t2], jetzt: spaeter)
        #expect(ersatz.count == 1)
        #expect(B.woerter(ersatz)[B.take2]?.woerter == [B.zwei, mehr])
        let frueherstes = erste.map { $0.zeitMs }.max() ?? 0
        let ersatzZeit = ersatz.first?.zeitMs ?? -1
        let spaeterOk = ersatzZeit >= frueherstes
        #expect(spaeterOk)
        // Nach dem Ersetzen gilt das Neue: wieder nichts zu senden.
        let wieder = TakeWoerterAbleitung.neue(dreh: B.mit(danach, ersatz), clips: [clip], transkripte: [t2], jetzt: spaeter)
        #expect(wieder.isEmpty)
    }

    @Test("Wörter je Take: ohne Transkript des Clips (noch nicht fertig) nichts; ein Transkript ohne Wörter schickt leere Listen")
    func woerterOhneTranskript() throws {
        let clip = try B.clip()
        let dreh = B.dreh()
        #expect(TakeWoerterAbleitung.neue(dreh: dreh, clips: [clip], transkripte: [], jetzt: B.start).isEmpty)
        #expect(TakeWoerterAbleitung.neue(dreh: dreh, clips: [], transkripte: [B.transkript(clip, [])], jetzt: B.start).isEmpty)
        let leer = TakeWoerterAbleitung.neue(dreh: dreh, clips: [clip], transkripte: [B.transkript(clip, [])], jetzt: B.start)
        #expect(leer.count == 3)
        let alleLeer = B.woerter(leer).values.allSatisfy { $0.woerter.isEmpty }
        #expect(alleLeer)
    }

    @Test("Wörter je Take: ein Dreh Teil für Teil schickt nichts; zu lange Wörter werden gekürzt, leere fallen weg")
    func woerterRaender() throws {
        let clip = try B.clip()
        var alt = B.dreh()
        alt.dreh.art = .teilFuerTeil
        #expect(TakeWoerterAbleitung.neue(dreh: alt, clips: [clip], transkripte: [B.transkript(clip, [B.eins])], jetzt: B.start).isEmpty)

        let lang = Wort(wort: String(repeating: "a", count: TakeWoerterInhalt.hoechstWortLaenge + 20), vonMs: 2_000, bisMs: 2_100)
        let leer = Wort(wort: "  ", vonMs: 2_200, bisMs: 2_300)
        let neue = TakeWoerterAbleitung.neue(dreh: B.dreh(), clips: [clip], transkripte: [B.transkript(clip, [lang, leer, B.eins])],
                                             jetzt: B.start)
        let inhalt = try #require(B.woerter(neue)[B.take1])
        #expect(inhalt.woerter.count == 2)
        let laengen = inhalt.woerter.map { $0.wort.count }
        let hoechstens = laengen.allSatisfy { $0 <= TakeWoerterInhalt.hoechstWortLaenge }
        #expect(hoechstens)
        for e in neue { #expect(e.maengel.isEmpty, "\(e.maengel)") }
    }

    // MARK: Claudes Empfehlung

    @Test("Der Auftrag als Beispiel: Take 3 empfiehlt Claude, Take 1 warnt er; die Wahl des Nutzers (Take 2) bleibt seine")
    func empfehlungBeispiel() throws {
        // Der Nutzer hat Take 2 „gut“ bewertet.
        let eigene = Ereignis.takeBewertet(drehId: B.drehId, regieId: B.regie, zeitMs: 70_000,
                                           inhalt: TakeBewertet(takeId: B.take2, nutzer: .gut))
        let dreh = B.mit(B.dreh(), [eigene])
        let vorher = TakeBewertungen.lagen(dreh)
        #expect(vorher[B.take2]?.nutzer == .gut)

        let liste = [
            ClaudeEmpfehlung(takeId: B.take3, wert: .gut),
            ClaudeEmpfehlung(takeId: B.take1, wert: .schlecht),
            ClaudeEmpfehlung(takeId: B.take2, wert: .teilsGut),
        ]
        let jetzt = Zeitpunkt(millisekunden: B.start.millisekunden + 100_000)
        let neue = ClaudeEmpfehlungen.ereignisse(liste, dreh: dreh, jetzt: jetzt)
        #expect(neue.count == 3)
        for e in neue { #expect(e.maengel.isEmpty, "\(e.maengel)") }
        let nurKi = neue.allSatisfy { e in
            if case .takeBewertet(let b)? = e.dynamisch { return b.nutzer == nil && b.empfehlung?.quelle == .ki }
            return false
        }
        #expect(nurKi, "Claude schreibt nur Empfehlungen, nie die Bewertung des Nutzers")

        let danach = B.mit(dreh, neue)
        let lagen = TakeBewertungen.lagen(danach)
        // Take 2: die Bewertung des Nutzers gilt, die Empfehlung von Claude steht daneben.
        #expect(lagen[B.take2]?.nutzer == .gut)
        #expect(lagen[B.take2]?.wirksam == .gut)
        #expect(lagen[B.take2]?.herkunftText == "Deine Bewertung")
        #expect(lagen[B.take2]?.empfehlung?.wert == .teilsGut)
        // Take 3: „Claude empfiehlt“.
        #expect(lagen[B.take3]?.nutzer == nil)
        #expect(lagen[B.take3]?.empfehlung?.wert == .gut)
        #expect(lagen[B.take3]?.empfehlung?.quelle == .ki)
        #expect(lagen[B.take3]?.herkunftText == "Empfehlung von Claude")
        // Take 1: die Warnung.
        #expect(lagen[B.take1]?.empfehlung?.wert == .schlecht)
        #expect(lagen[B.take1]?.empfehlung?.quelle == .ki)
        // In der Anzeige der Seiten (Bibliothek, Vorschau): dieselbe Quelle.
        let anzeige = TakeAbleitung.bewertungsLage(danach)
        #expect(anzeige[B.take3]?.quelle == .ki)
        #expect(anzeige[B.take2]?.vomNutzer == true)
        // Die Zeile sagt es: Claudes Empfehlung ist als Claude gekennzeichnet, die Bewertung des Nutzers und die der Regel nicht.
        let claudeText = try #require(anzeige[B.take3]).kurzText
        #expect(claudeText.contains("Claude"))
        let eigenText = try #require(anzeige[B.take2]).kurzText
        #expect(!eigenText.contains("Claude"))
        let warnText = try #require(anzeige[B.take1]).kurzText
        #expect(warnText.contains("Claude"))
        #expect(!warnText.contains("empfiehlt"))
        let regelText = TakeBewertung(wert: .gut, vomNutzer: false, quelle: .regel).kurzText
        #expect(!regelText.contains("Claude"))
    }

    @Test("Claudes Empfehlung: nur was neu oder anders ist; unbekannte Takes und Drehs ohne Regie ergeben nichts")
    func empfehlungEinmal() {
        let dreh = B.dreh()
        let jetzt = Zeitpunkt(millisekunden: B.start.millisekunden + 1_000)
        let liste = [ClaudeEmpfehlung(takeId: B.take1, wert: .gut)]
        let erste = ClaudeEmpfehlungen.ereignisse(liste, dreh: dreh, jetzt: jetzt)
        #expect(erste.count == 1)
        let danach = B.mit(dreh, erste)
        #expect(ClaudeEmpfehlungen.ereignisse(liste, dreh: danach, jetzt: jetzt).isEmpty)
        // Claude ändert seine Meinung: ein neues Ereignis.
        let anders = [ClaudeEmpfehlung(takeId: B.take1, wert: .schlecht)]
        let zweite = ClaudeEmpfehlungen.ereignisse(anders, dreh: danach, jetzt: jetzt)
        #expect(zweite.count == 1)
        let lage = TakeBewertungen.lagen(B.mit(danach, zweite))[B.take1]
        #expect(lage?.empfehlung?.wert == .schlecht)
        // Ein Take, den dieser Dreh nicht kennt.
        let fremd = [ClaudeEmpfehlung(takeId: Kennung(), wert: .gut)]
        #expect(ClaudeEmpfehlungen.ereignisse(fremd, dreh: dreh, jetzt: jetzt).isEmpty)
        // Ein Dreh ohne Ereignisse hat keine Regie.
        let leer = DrehMitEreignissen(dreh: dreh.dreh, ereignisse: [])
        #expect(ClaudeEmpfehlungen.ereignisse(liste, dreh: leer, jetzt: jetzt).isEmpty)
    }

    // MARK: Der Weg über den Abgleich

    /// Ein Gerät mit einem dynamischen Dreh, dessen Ereignisse in der Ereignis-Datei stehen.
    private func geraetMitDreh() async throws -> (TestServer, AbgleichHilfe.Geraet, Dreh, Clip) {
        let (server, g) = try await AbgleichHilfe.day13()
        let plan = try AbgleichHilfe.plan()
        let dreh = Dreh(id: B.drehId, videoId: plan.videoId, nummer: 1, art: .dynamisch, teilIds: [], start: AbgleichHilfe.jetzt)
        try await g.dienst.ausfuehren(Schritt(.drehSpeichern(dreh)))
        try await g.dienst.ereignisseAnhaengen(B.dreh().ereignisse, dreh: dreh.id)
        return (server, g, dreh, try B.clip())
    }

    @Test("Abgleich: Wörter werden leise angehängt, nur einmal, und gehen mit den anderen Ereignissen zum Server")
    func abgleichWoerter() async throws {
        let (_, g, dreh, clip) = try await geraetMitDreh()
        let t = B.transkript(clip, [B.eins, B.zwei, B.drei])
        let vorher = try await g.dienst.ereignisse(dreh: dreh.id).count
        let angehaengt = try await g.dienst.woerterAnhaengen(clips: [clip], transkripte: [t])
        #expect(angehaengt == 3)
        let nachher = try await g.dienst.ereignisse(dreh: dreh.id).count
        #expect(nachher == vorher + angehaengt)
        let nochmal = try await g.dienst.woerterAnhaengen(clips: [clip], transkripte: [t])
        #expect(nochmal == 0)
        let senden = await g.dienst.ereignisseSenden()
        guard case .fertig = senden else {
            Issue.record("Senden ging nicht: \(senden)")
            return
        }
        let gesendet = await g.dienst.ereignisseGesendet(dreh: dreh.id)
        #expect(gesendet == nachher)
        let abgelehnt = await g.dienst.ereignisseAbgelehnt(dreh: dreh.id)
        #expect(abgelehnt == 0)
    }

    @Test("Abgleich: Claudes Empfehlung kommt als Ereignis ins Gerät; ohne Wörter beim Server oder ohne Claude ändert sich nichts")
    func abgleichEmpfehlung() async throws {
        let (server, g, dreh, clip) = try await geraetMitDreh()
        let liste = [ClaudeEmpfehlung(takeId: B.take3, wert: .gut)]
        await server.claudeEmpfehlungenEinspielen(dreh: dreh.id, liste)
        // Noch keine Wörter angehängt: der Dreh wird nicht gefragt.
        let ohne = await g.dienst.claudeEmpfehlungenAbholen()
        #expect(ohne == 0)
        try await g.dienst.woerterAnhaengen(clips: [clip], transkripte: [B.transkript(clip, [B.eins])])
        // Der Abgleich holt die Empfehlung und sendet alles.
        let ende = await g.dienst.abgleichen()
        guard case .fertig = ende else {
            Issue.record("Abgleich ging nicht: \(ende)")
            return
        }
        let ereignisse = try await g.dienst.ereignisse(dreh: dreh.id)
        let mitKi = TakeBewertungen.lagen(DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse))
        #expect(mitKi[B.take3]?.empfehlung?.quelle == .ki)
        #expect(mitKi[B.take3]?.herkunftText == "Empfehlung von Claude")
        // Ein zweiter Abgleich ändert nichts mehr.
        let vorher = ereignisse.count
        _ = await g.dienst.abgleichen()
        let nachher = try await g.dienst.ereignisse(dreh: dreh.id).count
        #expect(nachher == vorher)
        let abgelehnt = await g.dienst.ereignisseAbgelehnt(dreh: dreh.id)
        #expect(abgelehnt == 0)
    }

    @Test("Abgleich: ohne verbundenes Claude (leere Liste) bleibt alles, wie es war")
    func abgleichOhneClaude() async throws {
        let (_, g, dreh, clip) = try await geraetMitDreh()
        try await g.dienst.woerterAnhaengen(clips: [clip], transkripte: [B.transkript(clip, [B.eins])])
        let vorher = try await g.dienst.ereignisse(dreh: dreh.id)
        let neu = await g.dienst.claudeEmpfehlungenAbholen()
        #expect(neu == 0)
        let nachher = try await g.dienst.ereignisse(dreh: dreh.id)
        #expect(nachher == vorher)
    }
}
