import Foundation
import Testing
@testable import DrehKern

// Auftrag DA09: Tests je Zeile der Tabellen in Konzept DA 4.4 bis 4.7 (Take-Bibliothek, Take-Vorschau, Kamera-Zeile, Bitte prüfen).
// Alles ist erfunden. Die Ansichten werden aus Ereignissen gerechnet: Ein Tipp baut ein Ereignis (Fabrik in `TakeLage`), das Ereignis
// kommt an den Dreh, danach wird die Lage neu gelesen (vorher/nachher; erwartete Zahlen kommen aus der Lage vor dem Tipp).

enum DA09Bau {
    typealias B = DA05Bau

    /// Eine Uhrzeit weit nach dem Ende der Aufnahme (ms ab Start des Drehs, der Dreh beginnt bei 0).
    static func jetzt(_ ms: Int = 300_000) -> Zeitpunkt { Zeitpunkt(millisekunden: ms) }

    /// Die Lage, nachdem das Ereignis des Tipps an seinen Dreh kam.
    static func mit(_ lage: TakeLage, _ ereignis: Ereignis?) -> TakeLage {
        guard let ereignis else { return lage }
        let neu = lage.drehs.map { d -> DrehMitEreignissen in
            d.dreh.id == ereignis.drehId ? DrehMitEreignissen(dreh: d.dreh, ereignisse: d.ereignisse + [ereignis]) : d
        }
        return TakeLage(plan: lage.plan, tempo: lage.tempo, drehs: neu, material: lage.material)
    }

    /// Summe der Streifen-Längen einer Vorschau.
    static func streifenSumme(_ v: TakeVorschau) -> Int {
        var summe = 0
        for s in v.streifen { summe += s.dauerMs }
        return summe
    }

    static func satz(_ nummer: Int, _ von: Int, _ bis: Int, _ abdeckung: Int = 90) -> TakeSatz {
        TakeSatz(satz: nummer, vonMs: von, bisMs: bis, abdeckung: abdeckung)
    }

    static func wort(_ text: String, _ von: Int, _ bis: Int) -> Wort {
        Wort(wort: text, vonMs: von, bisMs: bis)
    }

    static func regieGeraet() -> Geraet {
        Geraet(id: B.regie, name: "Regie", rolle: .regie, buchstabe: .d)
    }

    static func regieClip(drehId: Kennung, dauerMs: Int) -> Clip {
        Clip(drehId: drehId, geraetId: B.regie, dateiname: "D13_L01_D_001.mov", start: Zeitpunkt(millisekunden: 0), dauerMs: dauerMs,
             startDrehMs: 0)
    }
}

/// Ein Kapitel mit vier Szenen. Szene A (a, b, c) hat Takes und Prüf-Stücke, Szene B (a, b) zwei Halb-Takes und einen ganzen, Szene C
/// einen Take mit Lücke, Szene D keinen Take.
struct DA09Haupt {
    typealias B = DA05Bau

    let plan: Plan
    let kapitel: Kennung
    let szeneA: Teil
    let szeneB: Teil
    let szeneC: Teil
    let szeneD: Teil
    /// Die Abschnitte der Szene A (a, b, c) und der Szene B (a, b).
    let abA: [Kennung]
    let abB: [Kennung]
    /// Take 1 bis 3 in A.a, Take 1 in A.b.
    let t: [Kennung]
    /// Zwei Halb-Takes in B.a.
    let x: [Kennung]
    let y1: Kennung
    let z1: Kennung
    let pZwei: Kennung
    let pFremd: Kennung
    let pKurz: Kennung
    let dreh: DrehMitEreignissen
    let material: TakeMaterial
    let kameraB: Geraet

    var lage: TakeLage { TakeLage(plan: plan, tempo: nil, drehs: [dreh], material: material) }
    var lageOhneMaterial: TakeLage { TakeLage(plan: plan, tempo: nil, drehs: [dreh]) }

    static let ende = 150_000

    static func bauen(wunsch: KameraBuchstabe? = .b) -> DA09Haupt {
        let a = Teil(titel: "Begrüßung", art: .sprechen,
                     text: ["Heute bauen wir den Tisch.", "Dafür brauchst du nur Holz.", "Los geht's."],
                     kameraWunsch: wunsch,
                     abschnitte: [TeilAbschnitt(abSatz: 0), TeilAbschnitt(abSatz: 1), TeilAbschnitt(abSatz: 2)])
        let b = Teil(titel: "Holz", art: .sprechen,
                     text: ["Erstens das Brett.", "Zweitens die Schraube.", "Drittens der Leim.", "Viertens die Zeit."],
                     abschnitte: [TeilAbschnitt(abSatz: 0), TeilAbschnitt(abSatz: 2)])
        let c = Teil(titel: "Leim", art: .sprechen, text: ["Erst der Leim.", "Dann das Brett.", "Zuletzt die Zwinge."])
        let d = Teil(titel: "Schluss", art: .sprechen, text: ["Das war es."])
        let plan = B.plan([a, b, c, d])
        let abA = PlanGliederung.gueltigeAbschnitte(von: a).map { $0.id }
        let abB = PlanGliederung.gueltigeAbschnitte(von: b).map { $0.id }
        let t = (0..<4).map { _ in Kennung() }
        let x = (0..<2).map { _ in Kennung() }
        let y1 = Kennung()
        let z1 = Kennung()
        let pZwei = Kennung()
        let pFremd = Kennung()
        let pKurz = Kennung()
        let takes = [
            B.ganzerTake(t[0], abA[0], 1_000, 6_000),
            B.ganzerTake(t[1], abA[0], 8_000, 14_000),
            B.ganzerTake(t[2], abA[0], 16_000, 22_000),
            B.ganzerTake(t[3], abA[1], 24_000, 30_000),
            ErkannterTake(takeId: x[0], bereichId: abB[0], vonMs: 50_000, bisMs: 55_000,
                          saetze: [DA09Bau.satz(0, 50_500, 54_500)], abdeckung: 45, ganz: false),
            ErkannterTake(takeId: x[1], bereichId: abB[0], vonMs: 57_000, bisMs: 63_000,
                          saetze: [DA09Bau.satz(1, 57_500, 62_500)], abdeckung: 45, ganz: false),
            B.ganzerTake(y1, abB[1], 65_000, 70_000, saetze: 2),
            ErkannterTake(takeId: z1, bereichId: c.id, vonMs: 75_000, bisMs: 82_000,
                          saetze: [DA09Bau.satz(0, 75_500, 77_000), DA09Bau.satz(2, 79_000, 81_500)], abdeckung: 60, ganz: false),
        ]
        let pruefen = [
            PruefStueck(pruefId: pZwei, vonMs: 31_000, bisMs: 34_000, grund: .zweiStellen, vorschlag: [abA[1], abA[2]]),
            PruefStueck(pruefId: pFremd, vonMs: 36_000, bisMs: 38_000, grund: .nichtImText),
            PruefStueck(pruefId: pKurz, vonMs: 39_000, bisMs: 41_000, grund: .sehrKurz),
        ]
        let dreh = B.dreh(ende: ende, takes: takes, pruefen: pruefen)
        let drehId = dreh.dreh.id

        let regie = DA09Bau.regieGeraet()
        let kameraB = Geraet(name: "Kamera B", rolle: .kamera, buchstabe: .b)
        let regieClip = DA09Bau.regieClip(drehId: drehId, dauerMs: ende)
        let clipB = Clip(drehId: drehId, geraetId: kameraB.id, dateiname: "D13_L01_B_001.mov", start: Zeitpunkt(millisekunden: 0),
                         dauerMs: 18_000, startDrehMs: 0)
        let zehn = (0..<10).map { i in DA09Bau.wort("w" + String(i + 1), 39_000 + i * 200, 39_150 + i * 200) }
        let woerter = [
            DA09Bau.wort("nee", 500, 900),
            DA09Bau.wort("Heute", 8_200, 8_600), DA09Bau.wort("bauen", 9_000, 9_400),
            DA09Bau.wort("wir", 13_800, 14_400), DA09Bau.wort("den", 14_600, 14_900), DA09Bau.wort("Tisch", 17_000, 17_400),
            DA09Bau.wort("Moment", 36_200, 36_600), DA09Bau.wort("noch", 36_800, 37_200), DA09Bau.wort("mal", 37_400, 37_800),
        ] + zehn
        let transkript = Transkript(clipId: regieClip.id, sprache: "de", woerter: woerter)
        let material = TakeMaterial(geraete: [regie, kameraB], clips: [regieClip, clipB], hauptKamera: .d, tonGeraet: .d,
                                    transkripte: [transkript])
        return DA09Haupt(plan: plan, kapitel: plan.abschnitte[0].id, szeneA: a, szeneB: b, szeneC: c, szeneD: d, abA: abA, abB: abB,
                         t: t, x: x, y1: y1, z1: z1, pZwei: pZwei, pFremd: pFremd, pKurz: pKurz, dreh: dreh, material: material,
                         kameraB: kameraB)
    }
}

@Suite("DA09: Take-Bibliothek, Take-Vorschau, Kamera-Zeile, Bitte prüfen")
struct DA09Tests {
    typealias B = DA05Bau
    typealias Bau = DA09Bau

    // MARK: 4.4 Kopf und Knopf „Bitte prüfen“

    @Test("4.4 Kopf: Name der Ebene, „0:17 gedreht · Ziel … · Abweichung“, Stand")
    func kopf() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let bib = try #require(lage.bibliothek(h.szeneA.id))
        #expect(bib.name == "Szene 1.1 \u{00B7} Begrüßung")
        #expect(bib.ebene == .szene)
        let k = try #require(lage.uebersicht.knoten(h.szeneA.id))
        let erwartet = "\(DauerText.uhr(ms: k.gedrehtMs)) gedreht \u{00B7} Ziel \(DauerText.uhr(ms: k.sollMs)) \u{00B7} \(k.abweichungText)"
        #expect(bib.kopfText == erwartet)
        #expect(bib.stand == k.stand)
        let kap = try #require(lage.bibliothek(h.kapitel))
        #expect(kap.name == "Kapitel 1 \u{00B7} Kapitel")
        let abschnitt = try #require(lage.bibliothek(h.abA[0]))
        #expect(abschnitt.name == "Abschnitt 1.1 a")
        #expect(lage.bibliothek(Kennung()) == nil)
    }

    @Test("4.4 [ Bitte prüfen (n) ] zählt nur „Unklar“ und steht nur, wenn etwas unklar ist")
    func pruefenKnopf() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let a = try #require(lage.bibliothek(h.szeneA.id))
        #expect(a.pruefenAnzahl == 1)
        #expect(a.pruefenKnopf == "Bitte prüfen (1)")
        let kap = try #require(lage.bibliothek(h.kapitel))
        #expect(kap.pruefenKnopf == "Bitte prüfen (1)")
        let b = try #require(lage.bibliothek(h.szeneB.id))
        #expect(b.pruefenAnzahl == 0)
        #expect(b.pruefenKnopf == nil)
        // Nach der Antwort verschwindet der Knopf.
        let nach = Bau.mit(lage, lage.pruefWeg(pruefId: h.pZwei, jetzt: Bau.jetzt()))
        #expect(nach.bibliothek(h.szeneA.id)?.pruefenKnopf == nil)
    }

    // MARK: 4.4 Zeilen

    @Test("4.4 Zeile je Abschnitt: Überschrift mit Textanfang, „3 Takes“, Titel „Take 1“, Dauer")
    func zeilen() throws {
        let h = DA09Haupt.bauen()
        let bib = try #require(h.lage.bibliothek(h.szeneA.id))
        #expect(bib.kinder.count == 3)
        let a = bib.kinder[0]
        #expect(a.titel == "Abschnitt a \u{00B7} \u{201E}Heute bauen wir den \u{2026}\u{201C}")
        #expect(a.takesText == "3 Takes")
        #expect(a.zeilen.map { $0.titel } == ["Take 1", "Take 2", "Take 3"])
        #expect(a.zeilen.map { $0.dauerText } == ["0:05", "0:06", "0:06"])
        #expect(a.zeilen.map { $0.nummer } == [1, 2, 3])
        let b = bib.kinder[1]
        #expect(b.takesText == "1 Take")
        let c = bib.kinder[2]
        #expect(c.titel == "Abschnitt c \u{00B7} \u{201E}Los geht's.\u{201C}")
        #expect(c.takesText == nil)
        // Ein Name, den der Nutzer eingegeben hat, ersetzt den Textanfang (Kapitel- und Szenen-Name stehen im Kopf).
        var knoten = try #require(h.lage.knoten(h.abA[0]))
        knoten.titel = "Gruß"
        #expect(knoten.zeilenTitel(unterSzene: true) == "Abschnitt a \u{00B7} Gruß")
        #expect(knoten.zeilenTitel(unterSzene: false) == "Abschnitt 1.1 a \u{00B7} Gruß")
        #expect(knoten.knopfText == "1.1 a Gruß")
    }

    @Test("4.4 Kapitel: je Szene eine Zeile mit Kurzname; Szene ohne Abschnitte hat Take-Zeilen")
    func kapitelZeilen() throws {
        let h = DA09Haupt.bauen()
        let kap = try #require(h.lage.bibliothek(h.kapitel))
        #expect(kap.kinder.count == 4)
        #expect(kap.kinder.map { $0.knotenId } == [h.szeneA.id, h.szeneB.id, h.szeneC.id, h.szeneD.id])
        #expect(kap.kinder[0].titel == "Szene 1.1 \u{00B7} Begrüßung")
        let c = kap.kinder[2]
        #expect(c.zeilen.count == 1)
        #expect(c.takesText == "1 Take")
        #expect(c.zeilen.first?.titel == "Take 1")
    }

    @Test("4.4 Inhalt: ganz · Satz 1, bricht ab · Satz 2 · Satz 2 fehlt")
    func inhalt() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let a = try #require(lage.bibliothek(h.szeneA.id)).kinder[0]
        #expect(a.zeilen.map { $0.inhalt } == ["ganz", "ganz", "ganz"])
        let b = try #require(lage.bibliothek(h.szeneB.id))
        #expect(b.kinder[0].zeilen.map { $0.inhalt } == ["Satz 1, bricht ab", "Satz 2"])
        #expect(b.kinder[1].zeilen.map { $0.inhalt } == ["ganz"])
        let c = try #require(lage.bibliothek(h.szeneC.id))
        #expect(c.selbst.zeilen.map { $0.inhalt } == ["Satz 2 fehlt"])
        // Sätze 2 und 3 am Stück: „Satz 2–3“ (ein Lauf), mehrere Läufe: „Sätze 1, 3“.
        #expect(TakeLage.satzText([1, 2]) == "Satz 2\u{2013}3")
        #expect(TakeLage.satzText([0, 2]) == "Sätze 1, 3")
        #expect(TakeLage.satzText([1]) == "Satz 2")
    }

    @Test("4.4 „Gilt: …“ steht nur, wenn zusammengesetzt wird: „Satz 1 aus Take 1, Rest aus Take 2“")
    func giltZusammengesetzt() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let b = try #require(lage.bibliothek(h.szeneB.id)).kinder[0]
        #expect(b.giltText == "Gilt: Satz 1 aus Take 1, Rest aus Take 2")
        #expect(b.zeilen.map { $0.gilt } == [true, true])
        // Ein ganzer Take gilt allein und braucht keinen Satz.
        let a = try #require(lage.bibliothek(h.szeneA.id)).kinder[0]
        #expect(a.giltText == nil)
        #expect(a.zeilen.filter { $0.gilt }.count == 1)
    }

    @Test("4.4 Kreis: ein Tipp wählt den Take; vorher/nachher")
    func kreis() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let zeilen = try #require(lage.bibliothek(h.szeneA.id)).kinder[0].zeilen
        let heute = try #require(zeilen.first { $0.gilt })
        let anderer = try #require(zeilen.first { !$0.gilt })
        let e = lage.besterTakeWaehlen(takeId: try #require(anderer.takeId), bereichId: anderer.bereichId, jetzt: Bau.jetzt())
        #expect(e != nil)
        #expect(e?.art == .besterTake)
        let nachher = Bau.mit(lage, e)
        let neu = try #require(nachher.bibliothek(h.szeneA.id)).kinder[0].zeilen
        #expect(neu.filter { $0.gilt }.map { $0.takeId } == [anderer.takeId])
        #expect(neu.first { $0.takeId == heute.takeId }?.gilt == false)
        // Einen Take, den es nicht gibt, kann man nicht wählen.
        #expect(lage.besterTakeWaehlen(takeId: Kennung(), bereichId: h.abA[0], jetzt: Bau.jetzt()) == nil)
    }

    @Test("4.4 Bewertung: ◇ Empfehlung, ◆ deine Bewertung geht vor; Zeichen und Herkunft")
    func bewertung() throws {
        let h = DA09Haupt.bauen()
        let drehId = h.dreh.dreh.id
        let e1 = B.bewertet(drehId, 160_000, take: h.t[0], empfehlung: .gut)
        let e2 = B.bewertet(drehId, 161_000, take: h.t[1], nutzer: .schlecht, empfehlung: .gut)
        let lage = Bau.mit(Bau.mit(h.lage, e1), e2)
        let zeilen = try #require(lage.bibliothek(h.szeneA.id)).kinder[0].zeilen
        let eins = try #require(zeilen[0].bewertung)
        #expect(eins.vomNutzer == false)
        #expect(eins.zeichen == "\u{25C7}")
        #expect(eins.text == "\u{25C7} gut (Empfehlung)")
        #expect(eins.herkunftText == "Empfehlung von Claude")
        let zwei = try #require(zeilen[1].bewertung)
        #expect(zwei.vomNutzer)
        #expect(zwei.zeichen == "\u{25C6}")
        #expect(zwei.wert == .schlecht)
        #expect(zwei.herkunftText == "Deine Bewertung")
        // Ohne gespeicherte Bewertung zeigt die Zeile höchstens die Empfehlung der Regel der App (DA19), nie ◆ und nie „von Claude“.
        #expect(zeilen[2].bewertung?.vomNutzer != true)
        #expect(zeilen[2].bewertung?.quelle != .ki)
        // Dein Tipp auf die Bewertung baut `take_bewertet` mit deinem Wert; nachher geht er vor.
        let tipp = lage.bewerten(takeId: h.t[2], wert: .teilsGut, jetzt: Bau.jetzt())
        #expect(tipp?.art == .takeBewertet)
        let nachher = Bau.mit(lage, tipp)
        let dritte = try #require(nachher.bibliothek(h.szeneA.id)).kinder[0].zeilen[2]
        #expect(dritte.bewertung?.vomNutzer == true)
        #expect(dritte.bewertung?.wert == .teilsGut)
    }

    @Test("4.4 drehen >: ein Bereich ohne Take bietet „Abschnitt c drehen“")
    func drehen() throws {
        let h = DA09Haupt.bauen()
        let bib = try #require(h.lage.bibliothek(h.szeneA.id))
        let c = bib.kinder[2]
        #expect(c.drehen)
        #expect(c.drehenKnopfText == "Abschnitt c drehen")
        #expect(bib.kinder[0].drehen == false)
        #expect(bib.kinder[0].drehenKnopfText == nil)
        let d = try #require(h.lage.bibliothek(h.szeneD.id))
        #expect(d.selbst.drehen)
        #expect(d.selbst.drehenKnopfText == "Szene 1.4 drehen")
        let kap = try #require(h.lage.bibliothek(h.kapitel))
        #expect(kap.kinder[3].drehenKnopfText == "Szene 1.4 drehen")
    }

    @Test("4.4 Verwerfen: der Take zählt nicht mehr, „Verworfen · 0:06“, zurückholen")
    func verwerfen() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let vorher = try #require(lage.bibliothek(h.szeneA.id))
        #expect(vorher.kinder[0].zeilen.count == 3)
        #expect(vorher.verworfene.isEmpty)
        let e = lage.verwerfen(takeId: h.t[2], jetzt: Bau.jetzt())
        #expect(e?.art == .takeVerworfen)
        let nachher = Bau.mit(lage, e)
        let bib = try #require(nachher.bibliothek(h.szeneA.id))
        #expect(bib.kinder[0].zeilen.count == 2)
        #expect(bib.verworfene.map { $0.takeId } == [h.t[2]])
        #expect(bib.verworfene.first?.text == "Verworfen \u{00B7} 0:06")
        #expect(bib.verworfene.first?.bereichId == h.abA[0])
        #expect(nachher.take(h.t[2]) == nil)
        // Zurückholen: wieder drei, nichts verworfen.
        let zurueck = nachher.zurueckholen(takeId: h.t[2], jetzt: Bau.jetzt(310_000))
        #expect(zurueck != nil)
        let wieder = try #require(Bau.mit(nachher, zurueck).bibliothek(h.szeneA.id))
        #expect(wieder.kinder[0].zeilen.count == 3)
        #expect(wieder.verworfene.isEmpty)
        // Was nicht verworfen ist, lässt sich nicht zurückholen; die Verworfenen anderer Szenen stehen nicht hier.
        #expect(lage.zurueckholen(takeId: h.t[0], jetzt: Bau.jetzt()) == nil)
        #expect(nachher.bibliothek(h.szeneB.id)?.verworfene.isEmpty == true)
        #expect(nachher.bibliothek(h.kapitel)?.verworfene.count == 1)
    }

    @Test("4.4 Anläufe bei Szene und Kapitel: „ganz (a, b, c)“, „nur a“, Kreis wählt für alle Abschnitte")
    func anlaeufe() throws {
        let b = DA05Tests.beispiel24()
        let ohne = B.dreh(id: b.dreh, ende: 65_000, takes: b.ereignisse)
        let lage = TakeLage(plan: b.plan, tempo: nil, drehs: [ohne])
        let bib = try #require(lage.bibliothek(b.szene.id))
        let zeilen = bib.selbst.anlaeufe
        #expect(zeilen.map { $0.titel } == ["Take 1", "Take 2", "Take 3"])
        #expect(zeilen.map { $0.inhalt } == ["ganz (a, b, c)", "nur a", "nur a"])
        #expect(bib.selbst.takesText == "3 Takes")
        #expect(zeilen[0].takeIds.count == 3)
        #expect(zeilen[0].dauerMs == 30_000)
        #expect(zeilen[0].dauerText == "0:30")
        #expect(zeilen[0].gilt == false)
        #expect(zeilen[2].gilt)
        // Im Kapitel hat die Szene dieselben Anläufe wie in der Szene selbst.
        let kapitel = try #require(lage.bibliothek(b.plan.abschnitte[0].id))
        let imKapitel = kapitel.kinder.first { $0.knotenId == b.szene.id }
        let titelKapitel = imKapitel?.anlaeufe.map { $0.titel }
        let titelSzene = zeilen.map { $0.titel }
        #expect(titelKapitel == titelSzene)
        // Kreis auf Take 1: a, b und c nehmen je ihren Take 1.
        let wahl = zeilen[0]
        let e = lage.besterTakeWaehlen(takeId: try #require(wahl.waehlenTakeId), bereichId: wahl.knotenId, jetzt: Bau.jetzt())
        let nachher = Bau.mit(lage, e)
        let neu = try #require(nachher.bibliothek(b.szene.id)).selbst.anlaeufe
        #expect(neu[0].gilt)
        #expect(neu[2].gilt == false)
        let kinder = try #require(nachher.bibliothek(b.szene.id)).kinder
        let geltende: [Int] = kinder.map { kind in kind.zeilen.filter { $0.gilt }.count }
        #expect(geltende == [1, 1, 1])
    }

    // MARK: 4.5 Take-Vorschau

    @Test("4.5 Titel „1.1 a · Take 2 von 3“, Stelle, voriger und nächster Take")
    func vorschauTitel() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let v2 = try #require(lage.vorschau(h.t[1]))
        #expect(v2.titel == "1.1 a \u{00B7} Take 2 von 3")
        #expect(v2.nummer == 2)
        #expect(v2.anzahl == 3)
        #expect(v2.voriger == h.t[0])
        #expect(v2.naechster == h.t[2])
        #expect(v2.bereichId == h.abA[0])
        #expect(v2.dauerText == "0:06")
        let v1 = try #require(lage.vorschau(h.t[0]))
        #expect(v1.voriger == nil)
        #expect(v1.titel == "1.1 a \u{00B7} Take 1 von 3")
        let v3 = try #require(lage.vorschau(h.t[2]))
        #expect(v3.naechster == nil)
        #expect(v3.titel == "1.1 a \u{00B7} Take 3 von 3")
        // Ein Take einer Szene ohne Abschnitte heißt nach der Szene.
        let z = try #require(lage.vorschau(h.z1))
        #expect(z.titel == "1.3 \u{00B7} Take 1 von 1")
        #expect(lage.vorschau(Kennung()) == nil)
    }

    @Test("4.5 [ Bester Take ]: gilt der Take schon, steht das in der Vorschau; die Wahl baut `bester_take`")
    func vorschauBesterTake() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let v = try #require(lage.vorschau(h.t[0]))
        let heute = v.gilt
        let e = lage.besterTakeWaehlen(takeId: h.t[0], bereichId: v.bereichId, jetzt: Bau.jetzt())
        let nachher = Bau.mit(lage, e)
        #expect(nachher.vorschau(h.t[0])?.gilt == true)
        #expect(nachher.vorschau(h.t[1])?.gilt == false)
        #expect(nachher.vorschau(h.t[2])?.gilt == false)
        // Vorher gilt höchstens einer der drei.
        let vorher = [h.t[0], h.t[1], h.t[2]].filter { lage.vorschau($0)?.gilt == true }
        #expect(vorher.count == 1)
        _ = heute
    }

    @Test("DA09 + DA19: Bibliothek und Vorschau zeigen die Empfehlung der Regel, dieselbe wie `TakeAbleitung.bewertungen`")
    func bewertungAusDerRegel() throws {
        let h = DA09Haupt.bauen()
        let regel = TakeAbleitung.bewertungen(h.dreh)
        let lagen = TakeBewertungen.lagen(h.dreh)
        for id in h.t {
            let gezeigt = h.lage.bewertung(id)
            #expect(gezeigt?.wert == regel[id])
            #expect(gezeigt?.wert == lagen[id]?.wirksam)
            if let gezeigt { #expect(gezeigt.vomNutzer == false); #expect(gezeigt.quelle == .regel) }
        }
    }

    @Test("4.5 Bewertung in der Vorschau: ◇ und ◆; [ Verwerfen ] baut `take_verworfen`")
    func vorschauBewertungVerwerfen() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        // Vorher gibt es nur die Empfehlung der Regel der App (DA19), nie ◆ und nie „von Claude“.
        #expect(lage.vorschau(h.t[0])?.bewertung?.vomNutzer != true)
        #expect(lage.vorschau(h.t[0])?.bewertung?.quelle != .ki)
        let e = B.bewertet(h.dreh.dreh.id, 160_000, take: h.t[0], empfehlung: .gut)
        let mit = Bau.mit(lage, e)
        #expect(mit.vorschau(h.t[0])?.bewertung?.text == "\u{25C7} gut (Empfehlung)")
        let weg = Bau.mit(lage, lage.verwerfen(takeId: h.t[1], jetzt: Bau.jetzt()))
        #expect(weg.vorschau(h.t[1]) == nil)
        #expect(weg.vorschau(h.t[2])?.titel == "1.1 a \u{00B7} Take 2 von 2")
    }

    // MARK: 4.5 Griffe

    @Test("4.5 Griffe: Stopp am Nachbarn, mindestens eine Sekunde, Ende der Aufnahme")
    func griffeStopp() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let g = try #require(lage.vorschau(h.t[1])).griffe
        #expect(g.vonMs == 8_000)
        #expect(g.bisMs == 14_000)
        // Der Take davor endet bei 6000, der Take danach beginnt bei 16000.
        #expect(g.freiVonMs == 6_000)
        #expect(g.freiBisMs == 16_000)
        #expect(g.linkerGriff(7_000) == 7_000)
        #expect(g.linkerGriff(2_000) == 6_000)
        #expect(g.linkerGriff(13_500) == 13_000)
        #expect(g.rechterGriff(15_000) == 15_000)
        #expect(g.rechterGriff(30_000) == 16_000)
        #expect(g.rechterGriff(8_300) == 9_000)
        // Der erste Take stößt links an den Anfang der Aufnahme, der letzte rechts an ihr Ende.
        let erster = try #require(lage.vorschau(h.t[0])).griffe
        #expect(erster.freiVonMs == 0)
        #expect(erster.linkerGriff(-500) == 0)
        let letzter = try #require(lage.vorschau(h.z1)).griffe
        #expect(letzter.freiBisMs == DA09Haupt.ende)
        #expect(letzter.rechterGriff(999_999) == DA09Haupt.ende)
        #expect(VorschauGriffe.kuerzesteMs == 1_000)
    }

    @Test("4.5 Prüf-Stücke halten den Griff nicht auf: Take 4 darf bis zum Take davor, das Prüf-Stück dahinter liegt frei")
    func griffeUeberPruefStueck() throws {
        let h = DA09Haupt.bauen()
        let g = try #require(h.lage.vorschau(h.t[3])).griffe
        #expect(g.freiVonMs == 22_000)
        // Rechts folgt das Prüf-Stück (31–34 s), dann das Prüf-Stück 36–38, dann 39–41 und B.a: der nächste Take beginnt bei 50 s.
        #expect(g.freiBisMs == 50_000)
    }

    @Test("4.5 Ziehen baut `take_grenzen`; „Zurück auf erkannt“ erscheint erst nach dem Ziehen")
    func ziehen() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let vor = try #require(lage.vorschau(h.t[1]))
        #expect(vor.zurueckAufErkanntSichtbar == false)
        #expect(vor.griffe.geaendert == false)
        #expect(vor.griffe.erkanntVonMs == 8_000)
        #expect(vor.griffe.erkanntBisMs == 14_000)
        let e = lage.ziehen(takeId: h.t[1], vonMs: 7_000, bisMs: 15_000, jetzt: Bau.jetzt())
        #expect(e?.art == .takeGrenzen)
        let nach = Bau.mit(lage, e)
        let v = try #require(nach.vorschau(h.t[1]))
        #expect(v.vonMs == 7_000)
        #expect(v.bisMs == 15_000)
        #expect(v.dauerText == "0:08")
        #expect(v.zurueckAufErkanntSichtbar)
        // Zu weit gezogen: die Belegung klemmt am Nachbarn.
        let zuWeit = Bau.mit(lage, lage.ziehen(takeId: h.t[1], vonMs: 1_000, bisMs: 99_000, jetzt: Bau.jetzt()))
        let geklemmt = try #require(zuWeit.vorschau(h.t[1]))
        #expect(geklemmt.vonMs == 6_000)
        #expect(geklemmt.bisMs == 16_000)
        // Zurück auf erkannt.
        let zurueck = Bau.mit(nach, nach.zurueckAufErkannt(takeId: h.t[1], jetzt: Bau.jetzt(310_000)))
        let w = try #require(zurueck.vorschau(h.t[1]))
        #expect(w.vonMs == 8_000)
        #expect(w.bisMs == 14_000)
        #expect(w.zurueckAufErkanntSichtbar == false)
        #expect(lage.zurueckAufErkannt(takeId: Kennung(), jetzt: Bau.jetzt()) == nil)
        #expect(lage.ziehen(takeId: Kennung(), vonMs: 0, bisMs: 5_000, jetzt: Bau.jetzt()) == nil)
    }

    // MARK: 4.5 Timeline

    @Test("4.5 Mini-Timeline: Fenster um den Take, Streifen dieser · frei · Nachbar, ohne Lücke")
    func streifen() throws {
        let h = DA09Haupt.bauen()
        let v = try #require(h.lage.vorschau(h.t[1]))
        #expect(v.fenster == VorschauFenster(vonMs: 4_000, bisMs: 18_000))
        #expect(v.fenster.dauerMs == 14_000)
        #expect(v.streifen.map { $0.art } == [.nachbar, .frei, .dieser, .frei, .nachbar])
        let texte: [String?] = v.streifen.map { $0.text }
        let erwarteteTexte: [String?] = ["Take 1", nil, nil, nil, "Take 3"]
        #expect(texte == erwarteteTexte)
        #expect(v.streifen.map { $0.vonMs } == [4_000, 6_000, 8_000, 14_000, 16_000])
        #expect(v.streifen.map { $0.bisMs } == [6_000, 8_000, 14_000, 16_000, 18_000])
        let dieser = v.streifen.first { $0.art == .dieser }
        #expect(dieser?.takeId == h.t[1])
        // Die Streifen füllen das Fenster ohne Lücke.
        #expect(Bau.streifenSumme(v) == v.fenster.dauerMs)
    }

    @Test("4.5 Nachbar in einem anderen Bereich trägt den Kurznamen; ein Prüf-Stück erscheint als „Bitte prüfen“")
    func streifenNachbarUndPruefen() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        // Take 3 von A.a (16–22 s) hat rechts den Take von A.b (24–30 s).
        let v3 = try #require(lage.vorschau(h.t[2]))
        let nachbar = v3.streifen.filter { $0.art == .nachbar }
        #expect(nachbar.map { $0.text }.contains("1.1 b"))
        // Der Take von A.b hat rechts ein Prüf-Stück.
        let v4 = try #require(lage.vorschau(h.t[3]))
        let pruefStreifen = v4.streifen.filter { $0.art == .pruefen }
        #expect(pruefStreifen.map { $0.vonMs }.contains(31_000))
        #expect(pruefStreifen.map { $0.bisMs }.contains(34_000))
        #expect(Bau.streifenSumme(v4) == v4.fenster.dauerMs)
        // Nach dem Ziehen wächst das Fenster mit (der Griff reicht bis zum Nachbarn) und bleibt lückenlos.
        let weiter = Bau.mit(lage, lage.ziehen(takeId: h.t[1], vonMs: 6_500, bisMs: 15_500, jetzt: Bau.jetzt()))
        let w = try #require(weiter.vorschau(h.t[1]))
        #expect(Bau.streifenSumme(w) == w.fenster.dauerMs)
        let gezogen = w.streifen.first { $0.art == .dieser }
        #expect(gezogen?.vonMs == 6_500)
    }

    @Test("4.5 Fenster: höchstens 20 s je Seite, nie über die Aufnahme hinaus")
    func fensterGrenzen() throws {
        let h = DA09Haupt.bauen()
        let erster = try #require(h.lage.vorschau(h.t[0]))
        #expect(erster.fenster.vonMs == 0)
        let z = try #require(h.lage.vorschau(h.z1))
        let erwartetBis: Int = z.bisMs + TakeLage.fensterSeiteMs
        #expect(z.fenster.bisMs == erwartetBis)
        #expect(z.fenster.bisMs <= DA09Haupt.ende)
        let lang = TakeLage.fenster(take: BelegteSpanne(inhalt: .take(B.ganzerTake(Kennung(), Kennung(), 100_000, 110_000)), clip: 1,
                                                        vonMs: 100_000, bisMs: 110_000),
                                    frei: (vonMs: 0, bisMs: 500_000), aufnahme: nil)
        #expect(lang.vonMs == 80_000)
        #expect(lang.bisMs == 130_000)
    }

    // MARK: 4.5 Gehörte Wörter

    @Test("4.5 Gehörte Wörter an der Zeit: im Fenster, nach Zeit, „drin“ nach der Mitte des Wortes")
    func woerterImFenster() throws {
        let h = DA09Haupt.bauen()
        let v = try #require(h.lage.vorschau(h.t[1]))
        #expect(v.woerter.map { $0.text } == ["Heute", "bauen", "wir", "den", "Tisch"])
        // „nee“ (bei 0,5 s) liegt vor dem Fenster.
        #expect(v.woerter.contains { $0.text == "nee" } == false)
        #expect(v.woerter.map { $0.drin } == [true, true, false, false, false])
        #expect(v.woerter.first?.vonMs == 8_200)
        #expect(v.woerter.first?.mitteMs == 8_400)
        // Zieht der Nutzer den rechten Griff über „wir“ (Mitte 14,1 s) hinaus, ist es drin.
        let nach = Bau.mit(h.lage, h.lage.ziehen(takeId: h.t[1], vonMs: 8_000, bisMs: 15_000, jetzt: Bau.jetzt()))
        let w = try #require(nach.vorschau(h.t[1]))
        #expect(w.woerter.map { $0.drin } == [true, true, true, true, false])
    }

    @Test("4.5 Ohne Transkript keine Wörter")
    func woerterOhneMaterial() throws {
        let h = DA09Haupt.bauen()
        let v = try #require(h.lageOhneMaterial.vorschau(h.t[1]))
        #expect(v.woerter.isEmpty)
        #expect(v.kamera == .leer)
        #expect(v.kamera.wahl == nil)
        #expect(v.kamera.gilt == nil)
        let bib = try #require(h.lageOhneMaterial.bibliothek(h.szeneA.id))
        #expect(bib.kinder[0].zeilen.allSatisfy { $0.kamera == nil })
    }

    // MARK: 4.6 Kamera-Zeile

    @Test("4.6 Kamera-Zeile: gilt (Doppelrand) · Plan (Punkt) · fehlt (Strich)")
    func kameraZeile() throws {
        let h = DA09Haupt.bauen()
        // Take 1 (1–6 s): Kamera B hat ihn ganz und ist im Plan gewünscht.
        let eins = try #require(h.lage.vorschau(h.t[0])).kamera
        #expect(eins.eintraege.map { $0.buchstabe } == [.b, .d])
        let b = try #require(eins.eintrag(.b))
        #expect(b.gilt)
        #expect(b.plan)
        #expect(b.fehlt == false)
        #expect(b.geraetId == h.kameraB.id)
        let d = try #require(eins.eintrag(.d))
        #expect(d.gilt == false)
        #expect(d.plan == false)
        #expect(d.fehlt == false)
        #expect(eins.gilt == .b)
        #expect(eins.wahl?.grund == .plan)
        #expect(eins.eintrag(.c) == nil)
        // Take 3 (16–22 s): Kamera B hört bei 18 s auf: sie fehlt, es gilt die Haupt-Kamera D (Ersatz).
        let drei = try #require(h.lage.vorschau(h.t[2])).kamera
        let b3 = try #require(drei.eintrag(.b))
        #expect(b3.fehlt)
        #expect(b3.gilt == false)
        #expect(b3.plan)
        #expect(b3.geraetId == nil)
        #expect(drei.eintrag(.d)?.gilt == true)
        #expect(drei.gilt == .d)
        #expect(drei.wahl?.grund == .ersatz)
    }

    @Test("4.6 Ohne Wunsch im Plan gilt die Haupt-Kamera; kein Punkt")
    func kameraOhnePlan() throws {
        let h = DA09Haupt.bauen(wunsch: nil)
        let k = try #require(h.lage.vorschau(h.t[0])).kamera
        #expect(k.gilt == .d)
        #expect(k.eintraege.allSatisfy { !$0.plan })
        #expect(k.wahl?.grund == .vorgabe)
    }

    @Test("4.6 Kamera im Take-Streifen der Bibliothek: „Kam. B“ gilt, bei Ersatz „Kam. D“")
    func kameraKuerzel() throws {
        let h = DA09Haupt.bauen()
        let zeilen = try #require(h.lage.bibliothek(h.szeneA.id)).kinder[0].zeilen
        #expect(zeilen.map { $0.kamera } == ["Kam. B", "Kam. B", "Kam. D"])
    }

    @Test("4.6 Tipp auf eine Kamera: nur wenn sie den Take ganz hat; das Ereignis macht sie zur Wahl von Hand")
    func kameraWaehlen() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let regie = try #require(lage.vorschau(h.t[0])?.kamera.eintrag(.d)?.geraetId)
        let e = lage.kameraWaehlen(takeId: h.t[0], buchstabe: .d, jetzt: Bau.jetzt())
        #expect(e?.art == .takeKamera)
        if case .takeKamera(let k)? = e?.dynamisch {
            #expect(k.takeId == h.t[0])
            #expect(k.geraetId == regie)
            #expect(k.vonMs == nil)
            #expect(k.bisMs == nil)
        } else {
            Issue.record("kein Ereignis take_kamera")
        }
        let nach = Bau.mit(lage, e)
        let k = try #require(nach.vorschau(h.t[0])).kamera
        #expect(k.gilt == .d)
        #expect(k.wahl?.grund == .korrektur)
        #expect(k.eintrag(.d)?.gilt == true)
        #expect(k.eintrag(.b)?.gilt == false)
        #expect(k.eintrag(.b)?.plan == true)
        // Kamera B hat Take 3 nicht ganz: kein Tipp, kein Ereignis. Ein Take, den es nicht gibt, auch nicht.
        #expect(lage.kameraWaehlen(takeId: h.t[2], buchstabe: .b, jetzt: Bau.jetzt()) == nil)
        #expect(lage.kameraWaehlen(takeId: Kennung(), buchstabe: .d, jetzt: Bau.jetzt()) == nil)
        // Eine Kamera, die es nicht gibt (C), lässt sich nicht wählen.
        #expect(lage.kameraWaehlen(takeId: h.t[0], buchstabe: .c, jetzt: Bau.jetzt()) == nil)
    }

    @Test("4.6 Keine Kamera hat den Take: „kein Bild“")
    func keinBild() throws {
        let h = DA09Haupt.bauen()
        // Take z1 liegt bei 75–82 s; der Clip der Regie reicht nur bis 60 s.
        let kurzerClip = Clip(drehId: h.dreh.dreh.id, geraetId: B.regie, dateiname: "D13_L01_D_001.mov",
                              start: Zeitpunkt(millisekunden: 0), dauerMs: 60_000, startDrehMs: 0)
        let material = TakeMaterial(geraete: h.material.geraete, clips: [kurzerClip], hauptKamera: .d, tonGeraet: .d)
        let lage = TakeLage(plan: h.plan, tempo: nil, drehs: [h.dreh], material: material)
        let k = try #require(lage.vorschau(h.z1)).kamera
        #expect(k.wahl?.keinBild == true)
        #expect(k.gilt == nil)
        #expect(k.eintraege.allSatisfy { !$0.gilt && $0.fehlt })
        let bib = try #require(lage.bibliothek(h.szeneC.id))
        #expect(bib.selbst.zeilen.first?.kamera == "kein Bild")
    }

    // MARK: 4.7 Bitte prüfen

    @Test("4.7 Liste: Titel, Zahl nur „Unklar“, Zeile mit Zeit, Grund und Knöpfen")
    func pruefListeUnklar() throws {
        let h = DA09Haupt.bauen()
        let liste = try #require(h.lage.pruefListe(knoten: h.szeneA.id))
        #expect(liste.titel == "Bitte prüfen \u{00B7} Szene 1.1 \u{00B7} Begrüßung")
        #expect(liste.anzahl == 1)
        #expect(liste.zeilen.count == 1)
        let z = try #require(liste.zeilen.first)
        #expect(z.pruefId == h.pZwei)
        #expect(z.grund == .zweiStellen)
        #expect(z.grundText == "passt zu zwei Stellen")
        #expect(z.zeitText == "0:31\u{2013}0:34")
        #expect(z.zeitText == TakeLage.spannenText(von: 31_000, bis: 34_000))
        #expect(z.vonMs == 31_000)
        #expect(z.bisMs == 34_000)
        #expect(z.clip == 1)
        #expect(z.drehText == nil)
        #expect(z.gehoertText == "ohne Text")
        #expect(z.woerter.isEmpty)
        #expect(z.knoepfe.map { $0.text } == ["1.1 b", "1.1 c"])
        #expect(z.knoepfe.map { $0.bereichId } == [h.abA[1], h.abA[2]])
        #expect(z.griffe == nil)
    }

    @Test("4.7 Die Zeile zeigt die gehörten Wörter, höchstens acht, dann „ …“")
    func pruefListeWoerter() throws {
        let h = DA09Haupt.bauen()
        let liste = try #require(h.lage.pruefListe(knoten: h.szeneA.id))
        let fremd = try #require(liste.sonstGesagt.first { $0.pruefId == h.pFremd })
        #expect(fremd.woerter.map { $0.text } == ["Moment", "noch", "mal"])
        #expect(fremd.gehoertText == "\u{201E}Moment noch mal\u{201C}")
        let kurz = try #require(liste.sonstGesagt.first { $0.pruefId == h.pKurz })
        #expect(kurz.woerter.count == 10)
        #expect(kurz.gehoertText == "\u{201E}w1 w2 w3 w4 w5 w6 w7 w8 \u{2026}\u{201C}")
        #expect(PruefListe.woerterHoechstens == 8)
    }

    @Test("4.7 „Sonst gesagt“ steht eingeklappt, mit Zahl; [ Alle weg ] nur wenn es etwas wegzuräumen gibt")
    func sonstGesagt() throws {
        let h = DA09Haupt.bauen()
        let liste = try #require(h.lage.pruefListe(knoten: h.szeneA.id))
        #expect(liste.sonstGesagt.map { $0.grund } == [.nichtImText, .sehrKurz])
        #expect(liste.sonstGesagtText == "Sonst gesagt (2)")
        #expect(liste.sonstGesagtEingeklappt)
        #expect(liste.alleWegSichtbar)
        #expect(liste.sonstGesagt.allSatisfy { $0.knoepfe.isEmpty })
        // Szene D hat in dieser Aufnahme keinen Take: dort gibt es nichts zu sehen.
        let leer = try #require(h.lage.pruefListe(knoten: h.szeneD.id))
        #expect(leer.zeilen.isEmpty)
        #expect(leer.sonstGesagt.isEmpty)
        #expect(leer.sonstGesagtText == nil)
        #expect(leer.alleWegSichtbar == false)
        #expect(leer.anzahl == 0)
        #expect(leer.titel == "Bitte prüfen \u{00B7} Szene 1.4 \u{00B7} Schluss")
    }

    @Test("4.7 Je Knoten: nur was zu ihm gehört; am Video alles; unbekannter Knoten: keine Liste")
    func pruefListeKnoten() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let video = try #require(lage.pruefListe())
        #expect(video.titel == "Bitte prüfen")
        #expect(video.knotenId == nil)
        #expect(video.anzahl == 1)
        #expect(video.sonstGesagt.count == 2)
        let kapitel = try #require(lage.pruefListe(knoten: h.kapitel))
        #expect(kapitel.anzahl == 1)
        #expect(kapitel.titel == "Bitte prüfen \u{00B7} Kapitel 1 \u{00B7} Kapitel")
        let b = try #require(lage.pruefListe(knoten: h.szeneB.id))
        #expect(b.zeilen.isEmpty)
        #expect(b.anzahl == 0)
        // Ein Abschnitt, den der Vorschlag nennt, bekommt die Zeile ebenfalls.
        let abschnittC = try #require(lage.pruefListe(knoten: h.abA[2]))
        #expect(abschnittC.zeilen.map { $0.pruefId } == [h.pZwei])
        #expect(lage.pruefListe(knoten: h.abA[0])?.zeilen.isEmpty == true)
        #expect(lage.pruefListe(knoten: Kennung()) == nil)
        #expect(lage.pruefAnzahl(knoten: nil) == 1)
    }

    @Test("4.7 „gehört hierher“: das Stück wird ein Take im Bereich; vorher/nachher")
    func pruefZuordnen() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let vorherTakes = lage.takes.count
        let vorherB = try #require(lage.bibliothek(h.szeneA.id)).kinder[1].zeilen.count
        let neu = Kennung()
        let e = lage.pruefZuordnen(pruefId: h.pZwei, bereichId: h.abA[1], neueTakeId: neu, jetzt: Bau.jetzt())
        #expect(e?.art == .pruefenGeloest)
        let nachher = Bau.mit(lage, e)
        #expect(nachher.pruefListe(knoten: h.szeneA.id)?.zeilen.isEmpty == true)
        #expect(nachher.pruefListe(knoten: h.szeneA.id)?.anzahl == 0)
        let erwartetTakes: Int = vorherTakes + 1
        #expect(nachher.takes.count == erwartetTakes)
        let take = try #require(nachher.take(neu))
        #expect(take.teilId == h.abA[1])
        let bib = try #require(nachher.bibliothek(h.szeneA.id))
        let erwartetB: Int = vorherB + 1
        #expect(bib.kinder[1].zeilen.count == erwartetB)
        #expect(bib.pruefenKnopf == nil)
        // Ein Stück, das es nicht gibt, lässt sich nicht zuordnen.
        #expect(lage.pruefZuordnen(pruefId: Kennung(), bereichId: h.abA[1], jetzt: Bau.jetzt()) == nil)
    }

    @Test("4.7 [ Weg ]: das Stück verschwindet aus der Liste, es entsteht kein Take; [ Alle weg ] räumt „Sonst gesagt“ auf")
    func pruefWeg() throws {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let e = lage.pruefWeg(pruefId: h.pZwei, jetzt: Bau.jetzt())
        #expect(e?.art == .pruefenGeloest)
        let nachher = Bau.mit(lage, e)
        #expect(nachher.pruefListe(knoten: h.szeneA.id)?.zeilen.isEmpty == true)
        #expect(nachher.takes.count == lage.takes.count)
        #expect(nachher.pruefListe(knoten: h.szeneA.id)?.sonstGesagt.count == 2)
        // Alle weg: je Stück von „Sonst gesagt“ ein Ereignis; danach ist die Liste leer.
        let alle = lage.alleWeg(knoten: h.szeneA.id, jetzt: Bau.jetzt())
        #expect(alle.count == 2)
        var leer = lage
        for ereignis in alle { leer = Bau.mit(leer, ereignis) }
        let danach = try #require(leer.pruefListe(knoten: h.szeneA.id))
        #expect(danach.sonstGesagt.isEmpty)
        #expect(danach.sonstGesagtText == nil)
        #expect(danach.zeilen.count == 1)
        #expect(leer.alleWeg(knoten: h.szeneA.id, jetzt: Bau.jetzt()).isEmpty)
        // „Alle weg“ in Szene D (nichts zu sehen) tut nichts; ein unbekannter Knoten auch nicht.
        #expect(lage.alleWeg(knoten: h.szeneD.id, jetzt: Bau.jetzt()).isEmpty)
        #expect(lage.alleWeg(knoten: Kennung(), jetzt: Bau.jetzt()).isEmpty)
        #expect(lage.pruefWeg(pruefId: Kennung(), jetzt: Bau.jetzt()) == nil)
    }

    @Test("4.7 „Grenze fehlt“: zwei Griffe auf dem alten, ungeteilten Take; Stopp im Rahmen des Takes")
    func grenzeFehlt() throws {
        let szene = B.szene(saetze: 3, abschnitte: true)
        let plan = B.plan([szene])
        let ids = PlanGliederung.gueltigeAbschnitte(von: szene).map { $0.id }
        let alt = Kennung()
        let pruef = Kennung()
        let stueck = PruefStueck(pruefId: pruef, vonMs: 22_000, bisMs: 26_000, grund: .grenzeFehlt, vorschlag: [ids[0]])
        let d = B.dreh(ende: 30_000, takes: [B.ungeteilterTake(alt, szene.id, 2_000, 20_000)], pruefen: [stueck])
        let lage = TakeLage(plan: plan, tempo: nil, drehs: [d])
        let liste = try #require(lage.pruefListe(knoten: szene.id))
        #expect(liste.anzahl == 1)
        let z = try #require(liste.zeilen.first)
        #expect(z.grund == .grenzeFehlt)
        #expect(z.grundText == "Grenze fehlt")
        let g = try #require(z.griffe)
        #expect(g.takeId == alt)
        #expect(g.rahmenVonMs == 2_000)
        #expect(g.rahmenBisMs == 20_000)
        #expect(g.vonMs == 2_000)
        #expect(g.bisMs == 20_000)
        #expect(g.linkerGriff(500, rechts: 20_000) == 2_000)
        #expect(g.linkerGriff(30_000, rechts: 20_000) == 19_000)
        #expect(g.linkerGriff(8_000, rechts: 20_000) == 8_000)
        #expect(g.rechterGriff(30_000, links: 2_000) == 20_000)
        #expect(g.rechterGriff(2_500, links: 2_000) == 3_000)
        #expect(PruefGriffe.kuerzesteMs == 1_000)
        // Andere Gründe haben keine Griffe.
        let h = DA09Haupt.bauen()
        #expect(h.lage.pruefListe(knoten: h.szeneA.id)?.zeilen.first?.griffe == nil)
    }

    @Test("4.7 Alle Gründe haben ein Wort und eine Gruppe")
    func gruende() {
        #expect(PruefGrund.allCases.map { $0.wort } == [
            "passt zu zwei Stellen", "zu wenig erkannt", "Bereich ohne Text", "nicht im Text", "sehr kurz", "Grenze fehlt",
        ])
        let unklar = PruefGrund.allCases.filter { $0.gruppe == .unklar }
        let sonst = PruefGrund.allCases.filter { $0.gruppe == .sonstGesagt }
        #expect(unklar.count == 4)
        #expect(sonst.count == 2)
    }

    @Test("Zeit eines neuen Ereignisses: jetzt im Dreh, nie vor dem letzten Ereignis")
    func neueZeit() {
        let h = DA09Haupt.bauen()
        let lage = h.lage
        let letztes = h.dreh.ereignisse.map { $0.zeitMs }.max() ?? 0
        #expect(lage.neueZeitMs(drehId: h.dreh.dreh.id, jetzt: Bau.jetzt(400_000)) == 400_000)
        #expect(lage.neueZeitMs(drehId: h.dreh.dreh.id, jetzt: Bau.jetzt(10)) == letztes)
        #expect(lage.neueZeitMs(drehId: Kennung(), jetzt: Bau.jetzt()) == 0)
    }
}
