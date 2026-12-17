import Foundation
import Testing
@testable import DrehKern

// Auftrag VK8: „In einem durch“ im Kern (2): Vorschläge prüfen, ändern, bestätigen. Die Tests gehen über die Steuerung
// (`zuordnung()` und die Befehle) und über `Bestand`. Die Vorschläge kommen als fertige Zuordnung in den Ereignissen
// (so, wie `Zuordnen` sie nach dem Dreh schreibt); die Gründe stehen fest im Test. Erwartet wird, was der Auftrag nennt
// oder was der Code selbst liefert (Vorher/Nachher), nicht, was im Kopf gerechnet ist.

/// Ein fertiger Dreh „In einem durch“ mit vier Teilen (T1, T2 in Abschnitt A, T3, T4 in Abschnitt B), einem Clip von
/// 0 bis 2:00 und einer Zuordnung, die auf „Alles bestätigen“ wartet.
struct ZuordnungsBuehne {
    static let clipEndeMs = 120_000
    /// Ein Ereignis später als das Ende des Clips (die Zuordnung steht nach dem Dreh).
    static let zuordnungMs = 120_001

    let plan: Plan
    let dreh: Dreh
    let teile: [Teil]
    let start: [Ereignis]
    let uhr: HandUhr
    let sammler: Sammler
    let einstellungen: SteuerungsEinstellungen
    let transkripte: [Transkript]
    let steuerung: DrehSteuerung

    var t1: Teil { teile[0] }
    var t2: Teil { teile[1] }
    var t3: Teil { teile[2] }
    var t4: Teil { teile[3] }

    /// - Parameters:
    ///   - vorschlaege: baut die Zuordnung aus den vier Teilen; nil = es gibt keine (Dreh „Teil für Teil“).
    static func neu(art: DrehArt = .inEinemDurch, woerter: [Wort] = [], zuordnenAusStimme: Bool = true,
                    vorschlaege: (([Teil]) -> [TakeVorschlag])? = nil) -> ZuordnungsBuehne {
        let teile = (1...4).map { PlanBau.sprechen("T" + String($0), woerter: 20) }
        let plan = PlanBau.plan([
            PlanBau.abschnitt("A", farbe: 1, ziel: 60, [teile[0], teile[1]]),
            PlanBau.abschnitt("B", farbe: 2, ziel: 60, [teile[2], teile[3]]),
        ])
        let dreh = KleinerDreh.dreh(plan, art: art)
        func ereignis(_ zeitMs: Int, _ art: EreignisArt, _ daten: [String: JSONWert] = [:]) -> Ereignis {
            Ereignis(drehId: dreh.id, geraetId: KleinerDreh.geraet, zeitMs: zeitMs, art: art, daten: daten)
        }
        var start = [ereignis(0, .aufnahmeStart), ereignis(clipEndeMs, .aufnahmeEnde)]
        if let vorschlaege {
            let liste = vorschlaege(teile).map { $0.json }
            start.append(ereignis(zuordnungMs, .zuordnungGeaendert, [
                DatenSchluessel.nummer: .ganzzahl(1), DatenSchluessel.takes: .liste(liste),
            ]))
        }
        var transkripte: [Transkript] = []
        if !woerter.isEmpty { transkripte.append(Transkript(clipId: Kennung(), sprache: "en", woerter: woerter)) }
        let uhr = HandUhr(500_000)
        let sammler = Sammler()
        let einstellungen = SteuerungsEinstellungen(countdownMs: 0, zuordnenAusStimme: zuordnenAusStimme)
        let steuerung = DrehSteuerung.wiederaufnehmen(
            dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet, ereignisse: start,
            kamera: TestKamera(ordner: Buehne.ordner, uhrMs: uhr.uhr), zuhoerer: TestZuhoerer(woerter: []),
            einstellungen: einstellungen, uhrMs: uhr.uhr, senke: { neu in await sammler.dazu(neu) },
            transkripte: transkripte).steuerung
        return ZuordnungsBuehne(plan: plan, dreh: dreh, teile: teile, start: start, uhr: uhr, sammler: sammler,
                                einstellungen: einstellungen, transkripte: transkripte, steuerung: steuerung)
    }

    /// Die Zuordnung der meisten Tests: 5 Vorschläge, 3 sicher, 2 unsicher (Nummer 3 und 4).
    ///  1: T1 0:00–0:20 sicher · 2: T2 0:20–0:42 sicher · 3: T2 0:42–1:05 unsicher (Abdeckung) ·
    ///  4: T3 1:05–1:30 unsicher (Grenze) · 5: T4 1:30–1:55 sicher.
    static func standard(woerter: [Wort] = []) -> ZuordnungsBuehne {
        neu(woerter: woerter) { t in
            [
                TakeVorschlag(teilId: t[0].id, vonMs: 0, bisMs: 20_000, sicher: true, abdeckung: 95),
                TakeVorschlag(teilId: t[1].id, vonMs: 20_000, bisMs: 42_000, sicher: true, abdeckung: 90),
                TakeVorschlag(teilId: t[1].id, vonMs: 42_000, bisMs: 65_000, sicher: false, abdeckung: 55,
                              gruende: [.abdeckungNiedrig]),
                TakeVorschlag(teilId: t[2].id, vonMs: 65_000, bisMs: 90_000, sicher: false, abdeckung: 80,
                              gruende: [.grenzeUnklar]),
                TakeVorschlag(teilId: t[3].id, vonMs: 90_000, bisMs: 115_000, sicher: true, abdeckung: 92),
            ]
        }
    }

    /// Wie `standard`, aber T4 hat keinen Vorschlag und alle anderen sind sicher.
    static func ohneVorschlagFuerT4() -> ZuordnungsBuehne {
        neu { t in
            [
                TakeVorschlag(teilId: t[0].id, vonMs: 0, bisMs: 30_000, sicher: true, abdeckung: 95),
                TakeVorschlag(teilId: t[1].id, vonMs: 30_000, bisMs: 60_000, sicher: true, abdeckung: 90),
                TakeVorschlag(teilId: t[2].id, vonMs: 60_000, bisMs: 90_000, sicher: true, abdeckung: 92),
            ]
        }
    }

    /// Die Uhr geht eine Sekunde weiter, damit jede Änderung ihre eigene Zeit hat.
    func weiter() { uhr.weiter(1000) }

    func zuordnung() async -> ZuordnungsAnsicht { await steuerung.zuordnung() }

    /// Alle Vorschläge der Ansicht nach Nummer.
    static func alle(_ ansicht: ZuordnungsAnsicht) -> [VorschlagZeile] {
        ansicht.teile.flatMap { $0.vorschlaege }.sorted { $0.nummer < $1.nummer }
    }

    /// Die Vorschläge eines Teils, die kein Take werden (verworfen) nicht mitgezählt.
    static func zaehlen(_ ansicht: ZuordnungsAnsicht, teil: Kennung) -> Int {
        let zeilen = ansicht.teile.first { $0.teilId == teil }?.vorschlaege ?? []
        return zeilen.filter { $0.zustand != .verworfen }.count
    }

    /// Die Take-Nummern der Vorschläge eines Teils in der Ansicht (verworfene haben keine).
    static func nummern(_ ansicht: ZuordnungsAnsicht, teil: Kennung) -> [Int] {
        (ansicht.teile.first { $0.teilId == teil }?.vorschlaege ?? []).compactMap { $0.takeNummer }
    }

    /// Die Takes des Drehs, wie die Ableitung sie sieht (nach Beginn sortiert).
    func takes() async -> [Take] {
        let ablauf = await steuerung.ablaufStand()
        return TakeAbleitung.takes(ablauf.mitEreignissen).sorted { $0.vonMs < $1.vonMs }
    }

    /// Die App „wird beendet“ und startet neu: Der Stand kommt aus den Ereignissen und den Transkripten.
    func neuGestartet() async -> DrehSteuerung {
        let neue = await sammler.lesen()
        return DrehSteuerung.wiederaufnehmen(
            dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet, ereignisse: start + neue,
            kamera: TestKamera(ordner: Buehne.ordner, uhrMs: uhr.uhr), zuhoerer: TestZuhoerer(woerter: []),
            einstellungen: einstellungen, uhrMs: uhr.uhr, transkripte: transkripte).steuerung
    }

    /// Fängt den Fehler eines Befehls.
    static func fehler(_ block: () async throws -> Void) async -> SteuerungsFehler? {
        do {
            try await block()
            return nil
        } catch let f as SteuerungsFehler {
            return f
        } catch {
            return nil
        }
    }
}

@Suite("In einem durch: Zuordnung prüfen und bestätigen (VK8)")
struct ZuordnungsAnsichtTests {
    typealias Bau = ZuordnungsBuehne

    @Test("(a) Kopf, Teile, Vorschläge und was noch zu prüfen ist")
    func kopfUndPruefen() async {
        let b = Bau.standard()
        let a = await b.zuordnung()
        #expect(a.kopfSatz == "5 Takes für 4 Teile · 2 prüfen")
        #expect(a.bestaetigenMoeglich == false)
        #expect(a.bestaetigenSatz == "Noch 2 Vorschläge prüfen.")
        #expect(a.offene == 2)
        #expect(a.naechsterOffener == 3)
        #expect(a.teile.count == 4)
        #expect(a.teile.map { $0.nummer } == [1, 2, 3, 4])
        #expect(a.teile.map { $0.titel } == ["T1", "T2", "T3", "T4"])
        #expect(a.teile.map { $0.farbe } == [1, 1, 2, 2])
        let alle = Bau.alle(a)
        #expect(alle.map { $0.nummer } == [1, 2, 3, 4, 5])
        #expect(alle.filter { $0.zustand == .angenommen }.count == 3)
        #expect(alle.filter { $0.zustand == .offen }.map { $0.nummer } == [3, 4])
        // Ein sicherer Vorschlag hat keine Gründe, ein unsicherer seine.
        #expect(alle[0].gruendeSaetze.isEmpty)
        #expect(alle[2].gruende == [.abdeckungNiedrig])
        // Nummer, Zeit, Dauer, Abdeckung, Clip.
        let dritter = alle[2]
        #expect(dritter.teilId == b.t2.id)
        #expect(dritter.takeNummer == 2)
        #expect(dritter.zeitText == "0:42 – 1:05")
        #expect(dritter.dauerText == "23 s")
        #expect(dritter.abdeckungText == "55 %")
        #expect(dritter.clip == 1)
        #expect(dritter.clipZeitText == "0:42 – 1:05")
        #expect(a.teile[0].keinTakeSatz == nil)
    }

    @Test("(b) Beide unsicheren annehmen: alles sicher, Bestätigen macht 5 Takes, Phase fertig")
    func annehmenUndBestaetigen() async throws {
        let b = Bau.standard()
        b.weiter()
        let neu = try await b.steuerung.vorschlagAnnehmen(nummer: 3)
        #expect(neu.count == 1)
        #expect(neu.first?.art == .zuordnungGeaendert)
        #expect(neu.first?.daten[DatenSchluessel.aktion] == .text("annehmen"))
        // Noch ein Vorschlag offen: Bestätigen geht nicht, und es ändert sich nichts.
        let dazwischen = await b.zuordnung()
        #expect(dazwischen.bestaetigenSatz == "Noch 1 Vorschlag prüfen.")
        let fehler = await Bau.fehler { _ = try await b.steuerung.allesBestaetigen() }
        #expect(fehler == .nochOffen(1))
        #expect(fehler?.satz == "Noch 1 Vorschlag prüfen.")
        b.weiter()
        try await b.steuerung.vorschlagAnnehmen(nummer: 4)
        let a = await b.zuordnung()
        #expect(a.kopfSatz == "5 Takes für 4 Teile · alles sicher")
        #expect(a.bestaetigenMoeglich == true)
        #expect(a.bestaetigenSatz == nil)
        #expect(a.naechsterOffener == nil)
        #expect(Bau.alle(a).allSatisfy { $0.zustand == .angenommen })

        let vorher = await b.takes()
        #expect(vorher.isEmpty)
        b.weiter()
        let bestaetigt = try await b.steuerung.allesBestaetigen()
        #expect(bestaetigt.first?.art == .zuordnungBestaetigt)
        let takes = await b.takes()
        #expect(takes.count == 5)
        #expect(takes.allSatisfy { $0.sicher })
        let ansicht = await b.steuerung.ansicht()
        #expect(ansicht.phase == .fertig)
        // Danach gibt es nichts mehr zuzuordnen.
        let leer = await b.zuordnung()
        #expect(leer.istLeer)
        let nachher = await Bau.fehler { _ = try await b.steuerung.vorschlagAnnehmen(nummer: 1) }
        #expect(nachher == .keineZuordnung)
    }

    @Test("(c) Einen Vorschlag in einen anderen Teil verschieben: beide Teile neu gezählt, Nummern lückenlos")
    func verschieben() async throws {
        let b = Bau.standard()
        let vorher = await b.zuordnung()
        let t2Vorher = Bau.zaehlen(vorher, teil: b.t2.id)
        let t4Vorher = Bau.zaehlen(vorher, teil: b.t4.id)
        b.weiter()
        let neu = try await b.steuerung.vorschlagVerschieben(nummer: 3, zuTeil: b.t4.id)
        #expect(neu.first?.daten[DatenSchluessel.aktion] == .text("verschieben"))
        let nachher = await b.zuordnung()
        #expect(Bau.zaehlen(nachher, teil: b.t2.id) == t2Vorher - 1)
        #expect(Bau.zaehlen(nachher, teil: b.t4.id) == t4Vorher + 1)
        // Der verschobene Vorschlag ist geprüft; die Abdeckung galt dem alten Text.
        let verschoben = Bau.alle(nachher)[2]
        #expect(verschoben.teilId == b.t4.id)
        #expect(verschoben.zustand == .angenommen)
        #expect(verschoben.abdeckungText == "–")
        // Ein Teil, der nicht zum Dreh gehört, geht nicht.
        let fremd = await Bau.fehler { _ = try await b.steuerung.vorschlagVerschieben(nummer: 1, zuTeil: Kennung()) }
        #expect(fremd == .teilNichtImBereich)
        // Nummern ab 1 ohne Lücke, in der Ansicht und nach dem Bestätigen in den Takes.
        for teil in b.teile {
            let nummern = Bau.nummern(nachher, teil: teil.id)
            let erwartet = (0..<nummern.count).map { $0 + 1 }
            #expect(nummern == erwartet)
        }
        b.weiter()
        try await b.steuerung.vorschlagAnnehmen(nummer: 4)
        b.weiter()
        try await b.steuerung.allesBestaetigen()
        let takes = await b.takes()
        for teil in b.teile {
            let nummern = takes.filter { $0.teilId == teil.id }.map { $0.nummer }.sorted()
            let erwartet = (0..<nummern.count).map { $0 + 1 }
            #expect(nummern == erwartet)
        }
        #expect(takes.filter { $0.teilId == b.t4.id }.count == t4Vorher + 1)
    }

    @Test("(d) Grenzen: unter einer Sekunde und außerhalb des Clips gehen nicht, sonst wird neu gesetzt")
    func grenzen() async throws {
        let b = Bau.standard()
        let vorher = await b.zuordnung()
        let ereignisseVorher = await b.steuerung.ereignisse()
        b.weiter()
        let zuKurz = await Bau.fehler { _ = try await b.steuerung.vorschlagGrenzen(nummer: 3, vonMs: 42_000, bisMs: 42_500) }
        #expect(zuKurz == .takeZuKurz)
        #expect(zuKurz?.satz == "Ein Take muss mindestens 1 Sekunde lang sein.")
        let ausserhalb = await Bau.fehler {
            _ = try await b.steuerung.vorschlagGrenzen(nummer: 3, vonMs: 100_000, bisMs: 130_000)
        }
        #expect(ausserhalb == .ausserhalbDesClips)
        let unbekannt = await Bau.fehler { _ = try await b.steuerung.vorschlagGrenzen(nummer: 99, vonMs: 0, bisMs: 5000) }
        #expect(unbekannt == .unbekannterVorschlag)
        let nachFehlern = await b.zuordnung()
        let ereignisseNach = await b.steuerung.ereignisse()
        #expect(nachFehlern == vorher)
        #expect(ereignisseNach.count == ereignisseVorher.count)

        let neu = try await b.steuerung.vorschlagGrenzen(nummer: 3, vonMs: 43_000, bisMs: 60_000)
        #expect(neu.first?.daten[DatenSchluessel.aktion] == .text("grenzen"))
        let a = await b.zuordnung()
        let dritter = Bau.alle(a)[2]
        #expect(dritter.zeitText == "0:43 – 1:00")
        #expect(dritter.dauerText == "17 s")
        #expect(dritter.abdeckungText == "–")
        #expect(dritter.zustand == .angenommen)
    }

    @Test("(e) Verwerfen: kein Take, Zurückholen vor dem Bestätigen macht ihn wieder zu einem")
    func verwerfenUndZurueckholen() async throws {
        let b = Bau.standard()
        b.weiter()
        try await b.steuerung.vorschlagAnnehmen(nummer: 3)
        b.weiter()
        try await b.steuerung.vorschlagAnnehmen(nummer: 4)
        let alle = await b.zuordnung()
        let zahl = Bau.alle(alle).count

        b.weiter()
        let neu = try await b.steuerung.vorschlagVerwerfen(nummer: 2)
        #expect(neu.first?.daten[DatenSchluessel.aktion] == .text("verwerfen"))
        let verworfen = await b.zuordnung()
        let zeile = Bau.alle(verworfen)[1]
        #expect(zeile.zustand == .verworfen)
        #expect(zeile.takeNummer == nil)
        #expect(verworfen.kopfSatz == "4 Takes für 4 Teile · alles sicher")
        // Der Vorschlag danach im selben Teil rückt in der Take-Zählung auf.
        #expect(Bau.alle(verworfen)[2].takeNummer == 1)

        // Zurückholen vor dem Bestätigen: wieder alle.
        b.weiter()
        try await b.steuerung.vorschlagZurueckholen(nummer: 2)
        let zurueck = await b.zuordnung()
        #expect(Bau.alle(zurueck).filter { $0.zustand != .verworfen }.count == zahl)
        #expect(zurueck == alle)
        b.weiter()
        try await b.steuerung.allesBestaetigen()
        let alleTakes = await b.takes()
        #expect(alleTakes.count == zahl)
    }

    @Test("(e) Verworfen bleibt verworfen: Bestätigen macht nur die übrigen zu Takes")
    func verwerfenUndBestaetigen() async throws {
        let b = Bau.standard()
        b.weiter()
        try await b.steuerung.vorschlagAnnehmen(nummer: 3)
        b.weiter()
        try await b.steuerung.vorschlagAnnehmen(nummer: 4)
        let vorher = await b.zuordnung()
        let zahl = Bau.alle(vorher).count
        b.weiter()
        try await b.steuerung.vorschlagVerwerfen(nummer: 2)
        b.weiter()
        try await b.steuerung.allesBestaetigen()
        let takes = await b.takes()
        #expect(takes.count == zahl - 1)
        // Der verworfene Vorschlag (0:20–0:42) ist kein Take.
        #expect(!takes.contains { $0.vonMs == 20_000 })
    }

    @Test("(f) Ein Teil ohne Vorschlag: „Kein Take gefunden.“, und er bleibt auch nach dem Bestätigen offen")
    func teilOhneVorschlag() async throws {
        let b = Bau.ohneVorschlagFuerT4()
        let a = await b.zuordnung()
        let t4 = a.teile.first { $0.teilId == b.t4.id }
        #expect(t4?.keinTakeSatz == "Kein Take gefunden.")
        #expect(t4?.vorschlaege.isEmpty == true)
        #expect(a.teile.first { $0.teilId == b.t1.id }?.keinTakeSatz == nil)
        // Ein Teil ohne Take hält das Bestätigen nicht auf.
        #expect(a.bestaetigenMoeglich)
        #expect(a.kopfSatz == "3 Takes für 4 Teile · alles sicher")
        b.weiter()
        try await b.steuerung.allesBestaetigen()
        let ablauf = await b.steuerung.ablaufStand()
        let brauchbar = TakeAbleitung.teileMitBrauchbaremTake([ablauf.mitEreignissen])
        #expect(brauchbar.contains(b.t1.id))
        #expect(brauchbar.contains(b.t3.id))
        #expect(!brauchbar.contains(b.t4.id))
    }

    @Test("(g) Nach dem Beenden der App und dem Wiederaufnehmen zeigt die Seite dasselbe")
    func wiederaufnehmen() async throws {
        let woerter = Sprechen.woerter("alpha beta gamma", ab: 43_000)
        let b = Bau.standard(woerter: woerter)
        b.weiter()
        try await b.steuerung.vorschlagAnnehmen(nummer: 3)
        b.weiter()
        try await b.steuerung.vorschlagGrenzen(nummer: 4, vonMs: 66_000, bisMs: 88_000)
        b.weiter()
        try await b.steuerung.vorschlagVerwerfen(nummer: 2)
        let vorher = await b.zuordnung()
        #expect(!vorher.istLeer)

        let neu = await b.neuGestartet()
        let nachher = await neu.zuordnung()
        #expect(nachher == vorher)
        #expect(Bau.alle(nachher)[1].zustand == .verworfen)
        #expect(Bau.alle(nachher)[3].zeitText == "1:06 – 1:28")
        // Und es geht weiter: Zurückholen und Bestätigen nach dem Neustart.
        b.weiter()
        try await neu.vorschlagZurueckholen(nummer: 2)
        b.weiter()
        let bestaetigt = try await neu.allesBestaetigen()
        #expect(bestaetigt.first?.art == .zuordnungBestaetigt)
    }

    @Test("(h) Jeder Grund hat seinen festen Satz")
    func gruende() async {
        let b = Bau.neu { t in
            [
                TakeVorschlag(teilId: t[0].id, vonMs: 0, bisMs: 20_000, sicher: false, gruende: [.ohneText]),
                TakeVorschlag(teilId: t[1].id, vonMs: 20_000, bisMs: 40_000, sicher: false, abdeckung: 50,
                              gruende: [.abdeckungNiedrig]),
                TakeVorschlag(teilId: t[2].id, vonMs: 40_000, bisMs: 60_000, sicher: false, abdeckung: 75,
                              gruende: [.grenzeUnklar]),
                TakeVorschlag(teilId: t[3].id, vonMs: 60_000, bisMs: 80_000, sicher: false, abdeckung: 85,
                              gruende: [.widerspruchKnopf]),
                TakeVorschlag(teilId: t[0].id, vonMs: 80_000, bisMs: 100_000, sicher: false, gruende: [.ohneStimme]),
                TakeVorschlag(teilId: t[1].id, vonMs: 100_000, bisMs: 118_000, sicher: false, abdeckung: 60,
                              gruende: [.abdeckungNiedrig, .grenzeUnklar]),
            ]
        }
        let a = await b.zuordnung()
        let alle = Bau.alle(a)
        #expect(alle[0].gruendeSaetze == ["Dieser Teil hat keinen Text. Die Grenzen kommen von deinen Knöpfen."])
        #expect(alle[1].gruendeSaetze == ["Nur ein Teil des Textes wurde erkannt."])
        #expect(alle[2].gruendeSaetze == ["Anfang oder Ende ist nicht sicher."])
        #expect(alle[3].gruendeSaetze == ["Du hast hier „Weiter“ gedrückt, der Text passt aber zu einem anderen Teil."])
        #expect(alle[4].gruendeSaetze == ["Ohne Spracherkennung. Die Grenzen kommen von deinen Knöpfen."])
        // Mehrere Gründe: ein Satz je Grund, in der Reihenfolge der Gründe.
        #expect(alle[5].gruendeSaetze == ["Nur ein Teil des Textes wurde erkannt.", "Anfang oder Ende ist nicht sicher."])
        // Ohne Text gibt es keine Abdeckung.
        #expect(alle[0].abdeckungText == "–")
        #expect(a.kopfSatz == "6 Takes für 4 Teile · 6 prüfen")
        #expect(a.bestaetigenSatz == "Noch 6 Vorschläge prüfen.")
        // Die Sätze kommen aus dem Kern, jeder Grund hat einen (kein leerer Satz).
        for grund in UnsicherGrund.allCases {
            #expect(!SteuerungsSaetze.grund(grund).isEmpty)
        }
    }

    @Test("(i) Der gehörte Text: nur die Wörter des Zeitraums, zu langer Text endet mit „…“")
    func gehoerterText() async {
        // Wörter davor, darin und danach (Zeit ab Anfang des Clips, der bei 0 beginnt).
        var woerter = Sprechen.woerter("eins zwei", ab: 10_000)
        woerter += Sprechen.woerter("alpha beta gamma", ab: 43_000)
        woerter += Sprechen.woerter("drei vier", ab: 70_000)
        let b = Bau.standard(woerter: woerter)
        let a = await b.zuordnung()
        let alle = Bau.alle(a)
        #expect(alle[2].gehoertText == "alpha beta gamma")
        #expect(alle[1].gehoertText == "")
        #expect(alle[0].gehoertText == "eins zwei")

        // Zu lang: abgeschnitten, mit „…“, nie länger als 200 Zeichen.
        let lang = Sprechen.woerter(Array(repeating: "abcdefghi", count: 40).joined(separator: " "), ab: 43_000)
        let c = Bau.standard(woerter: lang)
        let ansicht = await c.zuordnung()
        let text = Bau.alle(ansicht)[2].gehoertText
        #expect(text.hasSuffix("…"))
        #expect(text.hasPrefix("abcdefghi abcdefghi"))
        #expect(text.count <= ZuordnungsAnsicht.gehoertMaxZeichen)

        // Ohne Stimme (Schalter aus) gibt es keinen gehörten Text.
        let stumm = Bau.neu(woerter: woerter, zuordnenAusStimme: false) { t in
            [TakeVorschlag(teilId: t[0].id, vonMs: 40_000, bisMs: 65_000, sicher: false, gruende: [.ohneStimme])]
        }
        let stummeAnsicht = await stumm.zuordnung()
        #expect(Bau.alle(stummeAnsicht)[0].gehoertText == "")
    }

    @Test("(j) „Teil für Teil“ hat nichts zuzuordnen: leere Ansicht, die Befehle werfen den Fehler")
    func teilFuerTeil() async {
        let b = Bau.neu(art: .teilFuerTeil)
        let a = await b.zuordnung()
        #expect(a.istLeer)
        #expect(a == ZuordnungsAnsicht.leer)
        #expect(a.kopfSatz == "")
        let satz = "Zuordnen gibt es nur nach „In einem durch“, wenn der Dreh fertig ist."
        let t1 = b.t1.id
        let befehle: [() async throws -> Void] = [
            { _ = try await b.steuerung.vorschlagAnnehmen(nummer: 1) },
            { _ = try await b.steuerung.vorschlagVerschieben(nummer: 1, zuTeil: t1) },
            { _ = try await b.steuerung.vorschlagGrenzen(nummer: 1, vonMs: 0, bisMs: 5000) },
            { _ = try await b.steuerung.vorschlagVerwerfen(nummer: 1) },
            { _ = try await b.steuerung.vorschlagZurueckholen(nummer: 1) },
            { _ = try await b.steuerung.allesBestaetigen() },
        ]
        for befehl in befehle {
            let fehler = await Bau.fehler(befehl)
            #expect(fehler == .keineZuordnung)
            #expect(fehler?.satz == satz)
        }
    }
}

@Suite("In einem durch: Zuordnen im Bestand und in „Als Nächstes“ (VK8)")
struct ZuordnungsBestandTests {
    typealias H = BestandHilfen

    static let utc = TimeZone(identifier: "UTC")!

    /// Ein fertiger Dreh „In einem durch“ mit zwei Teilen und einer Zuordnung; mit `bestaetigt` ist sie bestätigt.
    static func aufbau(bestaetigt: Bool) -> (video: Video, plan: Plan, dreh: DrehMitEreignissen) {
        let video = H.video("Mit Zuordnung")
        let hook = H.sprechen("Hook")
        let mitte = H.sprechen("Mitte")
        let plan = H.plan(video, [hook, mitte])
        let dreh = Dreh(
            videoId: video.id, nummer: 1, art: .inEinemDurch, teilIds: [hook.id, mitte.id],
            start: Zeitpunkt(text: "2026-12-11T12:00:00Z")!)
        let liste = [
            TakeVorschlag(teilId: hook.id, vonMs: 0, bisMs: 20_000, sicher: true),
            TakeVorschlag(teilId: mitte.id, vonMs: 20_000, bisMs: 40_000, sicher: true),
        ].map { $0.json }
        let daten: [String: JSONWert] = [DatenSchluessel.nummer: .ganzzahl(1), DatenSchluessel.takes: .liste(liste)]
        var ereignisse = [
            H.ereignis(dreh, 0, .aufnahmeStart),
            H.ereignis(dreh, 60_000, .aufnahmeEnde),
            H.ereignis(dreh, 60_001, .zuordnungGeaendert, daten),
        ]
        if bestaetigt { ereignisse.append(H.ereignis(dreh, 70_000, .zuordnungBestaetigt, daten)) }
        return (video, plan, DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse))
    }

    @Test("(k) Ein beendeter, nicht bestätigter Dreh wartet aufs Zuordnen; nach dem Bestätigen nicht mehr")
    func wartetAufsZuordnen() {
        let wartet = Self.aufbau(bestaetigt: false)
        let vorher = Bestand(videos: [wartet.video], plaene: [wartet.plan], drehs: [wartet.dreh])
        let eintrag = vorher[wartet.video.id]
        #expect(eintrag?.zuordnenWartet == true)
        #expect(eintrag?.wartendeDrehs.count == 1)
        let satz = eintrag?.wartendeDrehs.first?.satz(zeitzone: Self.utc)
        #expect(satz == "Dreh vom 11.12. wartet aufs Zuordnen.")

        // „Als Nächstes“: Zuordnen steht vor Drehen.
        let ohne = AlsNaechstes.eintraege(
            videos: [wartet.video], plaene: [wartet.plan], heute: H.heute,
            teileMitBrauchbaremTake: eintrag?.teileMitBrauchbaremTake ?? [])
        #expect(ohne.first?.schritt == .drehen)
        let mit = AlsNaechstes.eintraege(
            videos: [wartet.video], plaene: [wartet.plan], heute: H.heute,
            teileMitBrauchbaremTake: eintrag?.teileMitBrauchbaremTake ?? [],
            wartendeDrehs: vorher.wartendeDrehs, zeitzone: Self.utc)
        #expect(mit.first?.schritt == .zuordnen)
        #expect(mit.first?.schritt.titel == "Zuordnen")
        #expect(mit.first?.zuordnenSatz == "Dreh vom 11.12. wartet aufs Zuordnen.")

        // Nach dem Bestätigen wartet nichts mehr.
        let fertig = Self.aufbau(bestaetigt: true)
        let nachher = Bestand(videos: [fertig.video], plaene: [fertig.plan], drehs: [fertig.dreh])
        let danach = nachher[fertig.video.id]
        #expect(danach?.zuordnenWartet == false)
        #expect(danach?.wartendeDrehs.isEmpty == true)
        #expect(nachher.wartendeDrehs.isEmpty)
        let weiter = AlsNaechstes.eintraege(
            videos: [fertig.video], plaene: [fertig.plan], heute: H.heute,
            teileMitBrauchbaremTake: danach?.teileMitBrauchbaremTake ?? [],
            wartendeDrehs: nachher.wartendeDrehs, zeitzone: Self.utc)
        #expect(weiter.first?.schritt != .zuordnen)
        #expect(weiter.first?.zuordnenSatz == nil)
    }

    @Test("(k) Ein Dreh „Teil für Teil“ wartet nie aufs Zuordnen")
    func teilFuerTeilWartetNie() {
        let video = H.video("Teil für Teil")
        let hook = H.sprechen("Hook")
        let plan = H.plan(video, [hook])
        let dreh = H.dreh(video, aufnahmen: [(hook, .gut)])
        let bestand = Bestand(videos: [video], plaene: [plan], drehs: [dreh])
        #expect(bestand[video.id]?.zuordnenWartet == false)
    }
}
