import Foundation
import Testing
@testable import DrehKern

// Auftrag G1: Dreh am echten iPhone. Bild-Rechteck (A6), Ausrichtung (A2), Zeitplan der Erkennung (A3),
// Zebra und Schärfe (A7), Probe-Plan (A4/A5) und Knöpfe während der Zuhörer startet (A1).

/// Ein Zuhörer, dessen Start hängt, bis der Test ihn freigibt (wie die echte Erkennung, die beim ersten Mal lädt).
actor SperrZuhoerer: Zuhoerer {
    private var warte: CheckedContinuation<Void, Never>?
    private var frei = false
    private var fortsetzung: AsyncStream<Wort>.Continuation?
    private(set) var gestartet = 0
    private(set) var gestoppt = 0
    private(set) var vorbereitet: String?

    func vorbereiten(sprache: String) async { vorbereitet = sprache }

    func starten(sprache: String) async throws -> AsyncStream<Wort> {
        gestartet += 1
        if !frei {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in warte = c }
        }
        let paar = AsyncStream.makeStream(of: Wort.self)
        fortsetzung = paar.continuation
        return paar.stream
    }

    func freigeben() {
        frei = true
        warte?.resume()
        warte = nil
    }

    func stoppen() async {
        gestoppt += 1
        fortsetzung?.finish()
        fortsetzung = nil
    }
}

@Suite("G1: Dreh am echten iPhone")
struct G1Tests {

    // MARK: A6 Bild-Rechteck

    @Test("Bild-Rechteck: eingepasst, mittig, Seitenverhältnis bleibt, berührt zwei Ränder")
    func bildRechteckEingepasst() {
        let flaechen: [(Double, Double)] = [(390, 500), (430, 300), (300, 300), (1000, 120)]
        for lage in KameraLage.allCases {
            let groesse = AufnahmeVorgabe(lage: lage).bildgroesse(BildRechteck.standardFormat)
            let verhaeltnis = Double(groesse.breite) / Double(groesse.hoehe)
            for (fb, fh) in flaechen {
                let r = BildRechteck.einpassen(format: nil, lage: lage, flaecheBreite: fb, flaecheHoehe: fh)
                let eigenes = r.breite / r.hoehe
                #expect(abs(eigenes - verhaeltnis) < 0.000_001, "\(lage) \(fb)x\(fh)")
                #expect(r.breite <= fb + 0.000_001)
                #expect(r.hoehe <= fh + 0.000_001)
                let mitteX = r.x * 2 + r.breite
                let mitteY = r.y * 2 + r.hoehe
                #expect(abs(mitteX - fb) < 0.000_001)
                #expect(abs(mitteY - fh) < 0.000_001)
                let fuelltBreite = abs(r.breite - fb) < 0.000_001
                let fuelltHoehe = abs(r.hoehe - fh) < 0.000_001
                #expect(fuelltBreite || fuelltHoehe)
            }
        }
    }

    @Test("Bild-Rechteck: quadratisches Bild in breiter Fläche; Gitter liegt im Bild; ohne Fläche die ganze Fläche")
    func bildRechteckFest() {
        let r = BildRechteck.einpassen(bildBreite: 100, bildHoehe: 100, flaecheBreite: 200, flaecheHoehe: 100)
        #expect(r == BildRechteck(x: 50, y: 0, breite: 100, hoehe: 100))
        let linien = r.gitterLinien
        #expect(linien.senkrecht.count == 2)
        #expect(linien.waagrecht.count == 2)
        let senkrechtImBild = linien.senkrecht.allSatisfy { x in x > r.x && x < r.x + r.breite }
        let waagrechtImBild = linien.waagrecht.allSatisfy { y in y > r.y && y < r.y + r.hoehe }
        #expect(senkrechtImBild)
        #expect(waagrechtImBild)
        let leer = BildRechteck.einpassen(bildBreite: 0, bildHoehe: 0, flaecheBreite: 80, flaecheHoehe: 40)
        #expect(leer == BildRechteck(x: 0, y: 0, breite: 80, hoehe: 40))
        let zelle = r.zelle(spalte: 1, zeile: 0, spalten: 2, zeilen: 2)
        #expect(zelle == BildRechteck(x: 100, y: 0, breite: 50, hoehe: 50))
    }

    @Test("Bild-Rechteck: ein gemeldetes Kamera-Format zählt, nicht das Standard-Format")
    func bildRechteckFormat() {
        let viereck = KameraFormat(breite: 1000, hoehe: 1000, bildrate: 25, codec: "hevc", istZiel: false)
        let r = BildRechteck.einpassen(format: viereck, lage: .hoch, flaecheBreite: 300, flaecheHoehe: 200)
        #expect(r == BildRechteck(x: 50, y: 0, breite: 200, hoehe: 200))
    }

    // MARK: A2 Ausrichtung

    @Test("Ausrichtung: Winkel einrasten und Lage")
    func ausrichtungEinrasten() {
        let faelle: [(Double, Int)] = [(0, 0), (44, 0), (46, 90), (90, 90), (179, 180), (269, 270), (359, 0), (-90, 270), (450, 90)]
        for (roh, erwartet) in faelle {
            #expect(KameraAusrichtung.einrasten(roh) == erwartet, "\(roh)")
        }
        #expect(KameraAusrichtung.lage(winkel: 90) == .hoch)
        #expect(KameraAusrichtung.lage(winkel: 270) == .hoch)
        #expect(KameraAusrichtung.lage(winkel: 0) == .quer)
        #expect(KameraAusrichtung.lage(winkel: 180) == .quer)
    }

    @Test("Ausrichtung: Das Format entscheidet die Aufnahme; die Haltung zählt, wenn sie passt")
    func ausrichtungAufnahme() {
        // ohne Winkel des Geräts: fester Winkel der Lage
        #expect(KameraAusrichtung.aufnahmeWinkel(lage: .hoch, geraetWinkel: nil) == AufnahmeVorgabe(lage: .hoch).drehungGrad)
        #expect(KameraAusrichtung.aufnahmeWinkel(lage: .quer, geraetWinkel: nil) == AufnahmeVorgabe(lage: .quer).drehungGrad)
        // Haltung passt: Winkel des Geräts (auch auf dem Kopf)
        #expect(KameraAusrichtung.aufnahmeWinkel(lage: .hoch, geraetWinkel: 270) == 270)
        #expect(KameraAusrichtung.aufnahmeWinkel(lage: .quer, geraetWinkel: 180) == 180)
        #expect(KameraAusrichtung.aufnahmeWinkel(lage: .quer, geraetWinkel: 0) == 0)
        // Haltung passt nicht: die Lage des Formats bleibt, ein Satz sagt es
        #expect(KameraAusrichtung.aufnahmeWinkel(lage: .quer, geraetWinkel: 90) == AufnahmeVorgabe(lage: .quer).drehungGrad)
        #expect(KameraAusrichtung.aufnahmeWinkel(lage: .hoch, geraetWinkel: 0) == AufnahmeVorgabe(lage: .hoch).drehungGrad)
        #expect(KameraAusrichtung.hinweis(lage: .quer, geraetWinkel: 90) == AusrichtungSaetze.querHalten)
        #expect(KameraAusrichtung.hinweis(lage: .hoch, geraetWinkel: 180) == AusrichtungSaetze.hochHalten)
        #expect(KameraAusrichtung.hinweis(lage: .hoch, geraetWinkel: 90) == nil)
        #expect(KameraAusrichtung.hinweis(lage: .quer, geraetWinkel: nil) == nil)
        // Lage aus dem Format des Videos (bestehende Regel)
        #expect(AufnahmeVorgabe.lage(.quer) == .quer)
        #expect(AufnahmeVorgabe.lage(.hoch) == .hoch)
    }

    // MARK: A3 Erkennung

    @Test("Zeitplan: alles Langsame beim Öffnen der Seite, beim Start nur Tipp und Einlass")
    func zeitplanSchritte() {
        let langsam: [ErkennungsSchritt] = [.erlaubnis, .sprachpaket, .analysator]
        let beimOeffnen = langsam.allSatisfy { s in s.wann == .seiteOffen }
        #expect(beimOeffnen)
        let beimStart = ErkennungsSchritt.allCases.filter { s in s.wann == .start }
        #expect(beimStart == [.startGetippt, .einlass])
        // Reihenfolge: erst Seite offen, dann Start, dann laufend
        let reihe = ErkennungsSchritt.allCases.map { s -> Int in
            switch s.wann {
            case .seiteOffen: return 0
            case .start: return 1
            case .laufend: return 2
            }
        }
        #expect(reihe == reihe.sorted())
    }

    @Test("Messung: Strecken, längste Strecke, Verzug je Wort, Ziel unter 1 s")
    func zeitplanMessung() {
        var m = ErkennungsMessung()
        #expect(m.imZiel == nil)
        m.merken(.startGetippt, uhrMs: 10_000)
        m.merken(.einlass, uhrMs: 10_040)
        m.merken(.einlass, uhrMs: 99_999) // zweites Mal zählt nicht
        m.merken(.ersterTon, uhrMs: 10_060)
        m.merken(.erstesVorlaeufig, uhrMs: 10_900)
        // Ton beginnt bei Uhr 10 040; Wort endet bei Ton-Zeit 600 → Ende bei Uhr 10 640, gemeldet bei 11 000
        m.wortGemeldet(Wort(wort: "hello", vonMs: 100, bisMs: 600), uhrMs: 11_000, tonAnfangUhrMs: 10_040)
        m.wortGemeldet(Wort(wort: "there", vonMs: 600, bisMs: 900), uhrMs: 11_200, tonAnfangUhrMs: 10_040)
        #expect(m.zeit(.einlass) == 10_040)
        #expect(m.startBisEinlassMs == 40)
        #expect(m.strecken.count == 4)
        #expect(m.groessteStrecke?.von == .ersterTon)
        #expect(m.groessteStrecke?.bis == .erstesVorlaeufig)
        #expect(m.verzuegeMs == [360, 260])
        #expect(m.verzugHoechstMs == 360)
        #expect(m.imZiel == true)
        #expect(m.zeile.contains("Start → Ton 40 ms"))

        var spaet = ErkennungsMessung()
        spaet.wortGemeldet(Wort(wort: "a", vonMs: 0, bisMs: 500), uhrMs: 30_000, tonAnfangUhrMs: 0)
        #expect(spaet.imZiel == false)

        // Nicht vorbereitet: Der Erkenner wird erst nach dem Tipp auf Start gebaut; die Strecken folgen der Zeit.
        var kalt = ErkennungsMessung()
        kalt.merken(.startGetippt, uhrMs: 1_000)
        kalt.merken(.erlaubnis, uhrMs: 1_010)
        kalt.merken(.sprachpaket, uhrMs: 1_020)
        kalt.merken(.analysator, uhrMs: 3_000)
        kalt.merken(.einlass, uhrMs: 3_010)
        let reihe = kalt.strecken.map { $0.von }
        #expect(reihe == [.startGetippt, .erlaubnis, .sprachpaket, .analysator])
        #expect(kalt.groessteStrecke?.bis == .analysator)
        #expect(kalt.strecken.allSatisfy { s in s.ms >= 0 })
    }

    @Test("Wort-Zeiten: Stücke ohne Zeit bekommen die Lücke, statt wegzufallen")
    func wortZeitenOhneZeit() {
        let stuecke = [
            WortZeiten.Stueck(text: "Hello ", vonMs: 0, bisMs: 400),
            WortZeiten.Stueck(text: "there my "),
            WortZeiten.Stueck(text: "friend", vonMs: 1000, bisMs: 1400),
            WortZeiten.Stueck(text: " again"),
        ]
        let w = WortZeiten.woerter(stuecke: stuecke, ergebnisVonMs: 0, ergebnisBisMs: 2000)
        #expect(w.map { $0.wort } == ["Hello", "there", "my", "friend", "again"])
        #expect(w[1].vonMs == 400)
        #expect(w[2].bisMs == 1000)
        #expect(w[4].vonMs == 1400)
        #expect(w[4].bisMs == 2000)
        let zeitenSteigen = zip(w, w.dropFirst()).allSatisfy { paar in paar.0.vonMs <= paar.1.vonMs }
        #expect(zeitenSteigen)
        // ganz ohne Zeiten: das ganze Ergebnis
        let ohne = WortZeiten.woerter(stuecke: [WortZeiten.Stueck(text: "one two")], ergebnisVonMs: 200, ergebnisBisMs: 600)
        #expect(ohne == [Wort(wort: "one", vonMs: 200, bisMs: 400), Wort(wort: "two", vonMs: 400, bisMs: 600)])
    }

    @Test("Vorläufige Ergebnisse geben ihre sicheren Wörter sofort weiter (nicht erst beim endgültigen)")
    func vorlaeufigSofort() {
        var sammler = HoerSammler()
        let erst = WortZeiten.woerter(stuecke: [WortZeiten.Stueck(text: "hello there my")], ergebnisVonMs: 0, ergebnisBisMs: 900)
        let frisch = sammler.neu(erst, endgueltig: false)
        #expect(frisch.map { $0.wort } == ["hello", "there"])
        #expect(sammler.endgueltigeWoerter.isEmpty)
    }

    // MARK: A7 Zebra und Schärfe

    @Test("Testbild: Zebra nur rechts oben, Schärfe nur im Schachbrett in der Mitte, Verlauf links bleibt frei")
    func testbildHilfen() {
        let bild = BildHilfenAnalyse.testbild()
        let zebra = BildHilfenAnalyse.zebra(bild.hell)
        let schaerfe = BildHilfenAnalyse.schaerfe(bild)
        #expect(zebra.anzahl > 0)
        #expect(schaerfe.anzahl > 0)
        let b = bild.hell.breite
        let h = bild.hell.hoehe
        for y in 0..<h {
            for x in 0..<b {
                let drittel = x * 3 / b
                if zebra.an(x, y) {
                    #expect(drittel == 2 && y < h / 2, "Zebra bei \(x),\(y)")
                }
                if schaerfe.an(x, y) {
                    #expect(drittel == 1, "Schärfe bei \(x),\(y)")
                }
            }
        }
    }

    @Test("Abtast-Stellen: eine je Zelle, Nachbarn rechts und unten liegen noch im Bild")
    func abtastStellen() {
        let breite = 3840
        let hoehe = 2160
        let zeilenBytes = 3904
        let stellen = BildHilfenAnalyse.abtastStellen(quelleBreite: breite, quelleHoehe: hoehe, zeilenBytes: zeilenBytes)
        #expect(stellen.count == BildHilfenAnalyse.spalten * BildHilfenAnalyse.zeilen)
        let groesste = stellen.max() ?? 0
        let ende = zeilenBytes * hoehe
        #expect(groesste + zeilenBytes + 1 < ende)
        let steigend = zip(stellen, stellen.dropFirst()).allSatisfy { paar in paar.0 < paar.1 }
        #expect(steigend)
        #expect(BildHilfenAnalyse.abtastStellen(quelleBreite: 0, quelleHoehe: 0, zeilenBytes: 0).isEmpty)
    }

    @Test("Maske drehen und spiegeln wie die Vorschau")
    func maskeDrehen() {
        // 3 breit, 2 hoch, nur oben links an
        let m = BildHilfenMaske(breite: 3, hoehe: 2, zellen: [true, false, false, false, false, false])
        let d = m.gedreht(grad: 90)
        #expect(d.breite == 2)
        #expect(d.hoehe == 3)
        #expect(d.an(1, 0)) // oben links wandert im Uhrzeigersinn nach oben rechts
        #expect(d.anzahl == 1)
        #expect(m.gedreht(grad: 360) == m)
        let rund = m.gedreht(grad: 90).gedreht(grad: 90).gedreht(grad: 90).gedreht(grad: 90)
        #expect(rund == m)
        #expect(m.gedreht(grad: 180).an(2, 1))
        #expect(m.gespiegelt().an(2, 0))
        #expect(m.gespiegelt().gespiegelt() == m)
    }

    @Test("Vorschau-Winkel: folgt dem Gerät, wenn die Haltung passt; sonst liegt sie wie die Datei")
    func vorschauWinkel() {
        let hochFest = AufnahmeVorgabe(lage: .hoch).drehungGrad
        let querFest = AufnahmeVorgabe(lage: .quer).drehungGrad
        #expect(KameraAusrichtung.vorschauWinkel(lage: .hoch, geraetWinkel: nil, vorschauGeraetWinkel: nil) == hochFest)
        #expect(KameraAusrichtung.vorschauWinkel(lage: .quer, geraetWinkel: 0, vorschauGeraetWinkel: nil) == querFest)
        #expect(KameraAusrichtung.vorschauWinkel(lage: .hoch, geraetWinkel: 270, vorschauGeraetWinkel: 270) == 270)
        #expect(KameraAusrichtung.vorschauWinkel(lage: .quer, geraetWinkel: 180, vorschauGeraetWinkel: 180) == 180)
        // Haltung passt nicht: wie die Datei
        #expect(KameraAusrichtung.vorschauWinkel(lage: .quer, geraetWinkel: 90, vorschauGeraetWinkel: 90) == querFest)
        #expect(KameraAusrichtung.vorschauWinkel(lage: .hoch, geraetWinkel: 0, vorschauGeraetWinkel: 0) == hochFest)
        // Vorschau und Aufnahme stimmen überein, wenn beide Winkel gleich sind
        for winkel in [0.0, 90, 180, 270] {
            for lage in KameraLage.allCases {
                let v = KameraAusrichtung.vorschauWinkel(lage: lage, geraetWinkel: winkel, vorschauGeraetWinkel: winkel)
                let a = KameraAusrichtung.aufnahmeWinkel(lage: lage, geraetWinkel: winkel)
                #expect(v == a)
            }
        }
    }

    @Test("Bildhilfen-Stand: Masken in der Lage der Vorschau, Zellen im Bild-Rechteck")
    func bildHilfenStand() {
        let roh = BildHilfenMaske(breite: 3, hoehe: 2, zellen: [true, false, false, false, false, false])
        let vorn = BildHilfenStand.vorschau(format: nil, vorschauWinkel: 90, spiegeln: true, zebraRoh: roh,
                                            schaerfeRoh: .leer, hinweis: nil)
        #expect(vorn.lage == .hoch)
        #expect(vorn.zebra == roh.gedreht(grad: 90).gespiegelt())
        #expect(vorn.schaerfe == BildHilfenMaske.leer)
        let hinten = BildHilfenStand.vorschau(format: nil, vorschauWinkel: 0, spiegeln: false, zebraRoh: roh,
                                              schaerfeRoh: roh, hinweis: AusrichtungSaetze.querHalten)
        #expect(hinten.lage == .quer)
        #expect(hinten.zebra == roh)
        #expect(hinten.hinweis == AusrichtungSaetze.querHalten)
        // Zellen liegen im Bild-Rechteck, nicht auf der ganzen Fläche
        let bild = vorn.bildRechteck(flaecheBreite: 400, flaecheHoehe: 400)
        #expect(bild == BildRechteck.einpassen(format: nil, lage: .hoch, flaecheBreite: 400, flaecheHoehe: 400))
        let zellen = BildHilfenStand.zellen(vorn.zebra, in: bild)
        #expect(zellen.count == vorn.zebra.anzahl)
        for z in zellen {
            #expect(z.x >= bild.x)
            #expect(z.y >= bild.y)
            #expect(z.x + z.breite <= bild.x + bild.breite + 0.001)
            #expect(z.y + z.hoehe <= bild.y + bild.hoehe + 0.001)
        }
        // Testbild für den Katalog: beide Hilfen zeigen etwas, Lage hoch
        let test = BildHilfenStand.testbild()
        #expect(test.lage == .hoch)
        #expect(test.zebra.anzahl > 0)
        #expect(test.schaerfe.anzahl > 0)
        #expect(test.zebra.breite == BildHilfenAnalyse.zeilen)
    }

    @Test("Probe aus dem Helligkeits-Speicher: Stelle, rechts daneben, darunter")
    func probeAusSpeicher() {
        let breite = 96
        let hoehe = 54
        let zeilenBytes = 100
        var speicher = [UInt8](repeating: 10, count: zeilenBytes * hoehe)
        let stellen = BildHilfenAnalyse.abtastStellen(quelleBreite: breite, quelleHoehe: hoehe, zeilenBytes: zeilenBytes)
        let erste = stellen[0]
        speicher[erste] = 250
        speicher[erste + 1] = 20
        speicher[erste + zeilenBytes] = 30
        let probe = BildHilfenAnalyse.probe(stellen: stellen, zeilenBytes: zeilenBytes) { speicher[$0] }
        #expect(probe.hell.breite == BildHilfenAnalyse.spalten)
        #expect(probe.hell.hoehe == BildHilfenAnalyse.zeilen)
        #expect(probe.hell.werte[0] == 250)
        #expect(probe.rechts.werte[0] == 20)
        #expect(probe.unten.werte[0] == 30)
        #expect(BildHilfenAnalyse.zebra(probe.hell).an(0, 0))
        #expect(BildHilfenAnalyse.schaerfe(probe).an(0, 0))
        #expect(BildHilfenAnalyse.zebra(probe.hell).anzahl == 1)
    }

    @Test("Zebra hat ein gestreiftes Symbol")
    func zebraSymbol() {
        #expect(AufnahmeBildHilfe.zebra.symbol.contains("striped"))
        #expect(Set(AufnahmeBildHilfe.allCases.map { $0.symbol }).count == AufnahmeBildHilfe.allCases.count)
        #expect(AufnahmeBildHilfe.brauchtBilder([.zebra]))
        #expect(AufnahmeBildHilfe.brauchtBilder([.schaerfe, .gitter]))
        #expect(!AufnahmeBildHilfe.brauchtBilder([.gitter]))
        #expect(!AufnahmeBildHilfe.brauchtBilder([]))
        #expect(AufnahmeBildHilfe.marke([.gitter, .zebra, .schaerfe]) == [.schaerfe, .zebra])
        #expect(AufnahmeBildHilfe.marke([.gitter]).isEmpty)
    }

    // MARK: A4/A5 Probe-Plan

    @Test("Probe-Plan: Sätze in Teilen, durchgehender Satz ↔ Teil und Satz")
    func probePlan() {
        let saetze = (1...7).map { "Satz \($0)." }
        let plan = ProbePlan.plan(saetze: saetze, jeTeil: 3)
        let teile = plan.alleTeile
        #expect(teile.map { $0.text.count } == [3, 3, 1])
        #expect(teile.map { $0.titel } == ["Teil 1", "Teil 2", "Teil 3"])
        let alleText = teile.flatMap { $0.text }
        #expect(alleText == saetze)
        #expect(ProbePlan.stelle(satzIndex: 0, plan: plan)?.teilIndex == 0)
        #expect(ProbePlan.stelle(satzIndex: 4, plan: plan)?.teilIndex == 1)
        #expect(ProbePlan.stelle(satzIndex: 4, plan: plan)?.satz == 1)
        #expect(ProbePlan.stelle(satzIndex: 6, plan: plan)?.teilIndex == 2)
        #expect(ProbePlan.stelle(satzIndex: 7, plan: plan) == nil)
        #expect(ProbePlan.stelle(satzIndex: -1, plan: plan) == nil)
        for i in saetze.indices {
            if let s = ProbePlan.stelle(satzIndex: i, plan: plan) {
                #expect(ProbePlan.satzIndex(teilIndex: s.teilIndex, satz: s.satz, plan: plan) == i)
            }
        }
        // Der Plan geht durch die Dreh-Seite wie jeder andere: Sätze des ersten Teils sichtbar
        let stand = DrehSeitenStand(phase: .aufnahme, teilId: teile[0].id, teilNummer: 1, satz: 0, takeNummer: 1,
                                    zeitText: "0:00", textModus: .ablesen)
        #expect(DrehSeite.saetze(stand: stand, plan: plan) == Array(saetze.prefix(3)))
    }

    @Test("Probe-Stand: Teil und Satz für die Dreh-Seite; Art aus Ablesen/Frei und Dauer; Menü der Probe")
    func probeStand() {
        let saetze = (1...7).map { "Satz \($0)." }
        let plan = ProbePlan.plan(saetze: saetze, jeTeil: 3)
        let teile = plan.alleTeile
        let laeuft = ProbePlan.stand(phase: .aufnahme, satzIndex: 4, plan: plan, textModus: .ablesen, zeitText: "0:10")
        #expect(laeuft.teilId == teile[1].id)
        #expect(laeuft.teilNummer == 2)
        #expect(laeuft.satz == 1)
        #expect(DrehSeite.saetze(stand: laeuft, plan: plan) == teile[1].text)
        let vorher = ProbePlan.stand(phase: .bereit, satzIndex: nil, plan: plan, textModus: .ablesen, zeitText: "0:00")
        #expect(vorher.teilId == teile[0].id)
        #expect(vorher.satz == nil)
        let frei = ProbePlan.stand(phase: .bereit, satzIndex: nil, plan: plan, textModus: .frei, zeitText: "0:00")
        #expect(DrehSeite.saetze(stand: frei, plan: plan).isEmpty)
        for art in ProbeArt.allCases {
            #expect(ProbeArt.aus(textModus: art.textModus, amStueck: art.amStueck) == art)
        }
        #expect(ProbeArt.aus(textModus: .ablesen, amStueck: true) == .ablesen)
        #expect(!ProbeArt.lang.titel.contains("12 Minuten"))
        let menue = AufnahmeMenueTeil.imDreh(hatWarnung: false, kameraWechsel: false, probe: true)
        #expect(menue == [.bildHilfen, .sprechArt, .probe, .beenden])
        #expect(!AufnahmeMenueTeil.probe.zweck.isEmpty)
    }

    @Test("Probe-Timeline: alle Teile als Pillen; läuft die Probe, steht der Zeiger im laufenden Teil und wandert mit")
    func probeTimeline() {
        let saetze = (1...7).map { "Satz \($0) mit ein paar Wörtern." }
        let plan = ProbePlan.plan(saetze: saetze, jeTeil: 3)
        let teile = plan.alleTeile
        let ruhig = ProbePlan.timeline(plan: plan, teilIndex: nil, msImTeil: 0)
        #expect(ruhig.zeigerMs == nil)
        for teil in teile {
            #expect(ruhig.timeline.pille(teil.id) != nil)
        }
        let frueh = ProbePlan.timeline(plan: plan, teilIndex: 1, msImTeil: 500)
        let spaeter = ProbePlan.timeline(plan: plan, teilIndex: 1, msImTeil: 1500)
        let pille = frueh.timeline.pille(teile[1].id)
        #expect(pille != nil)
        let von = pille?.vonMs ?? -1
        let zeigerFrueh = frueh.zeigerMs ?? -1
        let zeigerSpaeter = spaeter.zeigerMs ?? -1
        #expect(zeigerFrueh == von + 500)
        #expect(zeigerSpaeter > zeigerFrueh)
        #expect(ProbePlan.timeline(plan: plan, teilIndex: 9, msImTeil: 500).zeigerMs == nil)
    }

    // MARK: A1 Knöpfe während der Zuhörer startet

    @Test("Während der Zuhörer startet, ist die Aufnahme offen und die Knöpfe gehen (kein „beschäftigt“)")
    func knoepfeWaehrendZuhoererStartet() async throws {
        let ohren = SperrZuhoerer()
        let b = Buehne.neu(countdownMs: 0, zuhoerer: ohren)
        let steuerung = b.steuerung
        let start = Task { try await steuerung.teilStarten() }
        let haengt = await SteuerungHilfe.warten { await ohren.gestartet == 1 }
        #expect(haengt)
        let a = await b.ansicht()
        #expect(a.phase == .aufnahme)
        #expect(a.aufnahmeLaeuft)
        let fehler = await SteuerungHilfe.wurf { _ = try await steuerung.merken() }
        #expect((fehler as? SteuerungsFehler) != .beschaeftigt)
        await ohren.freigeben()
        let neu = try await start.value
        #expect(!neu.isEmpty)
        let gestoppt = await ohren.gestoppt
        #expect(gestoppt == 0)
    }

    @Test("Endet die Aufnahme, während der Zuhörer noch startet, hört er danach gleich wieder auf")
    func stoppWaehrendZuhoererStartet() async throws {
        let ohren = SperrZuhoerer()
        let b = Buehne.neu(countdownMs: 0, zuhoerer: ohren)
        let steuerung = b.steuerung
        let start = Task { try await steuerung.teilStarten() }
        let haengt = await SteuerungHilfe.warten { await ohren.gestartet == 1 }
        #expect(haengt)
        await b.zeit(2000)
        _ = try await steuerung.pause()
        let vorher = await ohren.gestoppt
        await ohren.freigeben()
        _ = try await start.value
        let nachher = await ohren.gestoppt
        #expect(nachher == vorher + 1)
        let a = await b.ansicht()
        #expect(!a.aufnahmeLaeuft)
    }

    @Test("Vorbereiten geht mit der Sprache der Einstellungen an den Zuhörer")
    func vorbereiten() async {
        let ohren = SperrZuhoerer()
        let b = Buehne.neu(countdownMs: 0, zuhoerer: ohren)
        await b.steuerung.zuhoererVorbereiten()
        let sprache = await ohren.vorbereitet
        #expect(sprache == b.einstellungen.sprache)
    }
}
