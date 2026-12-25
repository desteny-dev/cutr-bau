import Foundation
import Testing
@testable import DrehKern

/// Auftrag DN: In Ruhe steht die erste sichtbare Zeile ganz unter der Trennlinie, der weiche Rand liegt nie auf ihr.
@Suite struct DNTextTests {
    /// Eine Zeile, wie sie nach dem Rollen steht; 0 ist die Trennlinie.
    struct Zeile {
        let oben: Double, unten: Double
    }

    static func text(_ zeilen: Int, aktiv: Int?, linieNach: Int? = nil, stichworte: Bool = false) -> FilmText {
        FilmText(szeneId: Kennung(UUID()), zeilen: (0..<zeilen).map { "Satz \($0)" }, stichworte: stichworte, aktiv: aktiv, linieNach: linieNach)
    }

    /// Rollt wie die Seite: die Zeile `oben` samt ihrem Abstand an den oberen Rand, aber nie weiter, als Inhalt da ist.
    static func gerollt(_ text: FilmText, feld: Double, faktor: Double, laeuft: Bool) -> [Zeile] {
        let oben = DrehText.oben(text, davorPasst: DrehText.davorPasst(hoehe: feld, faktor: faktor))
        var y = 0.0
        var ziel = 0.0
        var zeilen: [Zeile] = []
        for stelle in text.zeilen.indices {
            if stelle == oben { ziel = y }
            y += DrehText.abstandDavor(stelle, in: text, oben: oben, faktor: faktor)
            var punkte = DrehAufteilung.textRuhig
            if text.stichworte {
                punkte = DrehAufteilung.textStichwort
            } else if stelle == text.aktiv {
                punkte = laeuft ? DrehAufteilung.textAufnahme : DrehAufteilung.textJetzt
            }
            let hoehe = punkte * faktor * 1.2
            zeilen.append(Zeile(oben: y, unten: y + hoehe))
            y += hoehe
            if stelle == text.linieNach { y += 10 }
        }
        y += DrehText.untenFrei(hoehe: feld)
        let weg = min(ziel, max(0, y - feld))
        return zeilen.map { Zeile(oben: $0.oben - weg, unten: $0.unten - weg) }
    }

    @Test(arguments: DrehAufteilungTests.alleGeraete)
    func ersteZeileStehtFreiUnterDerLinie(geraet: DrehAufteilungTests.Geraet) {
        for stufe in DrehAufteilungTests.stufen {
            for laeuft in [false, true] {
                var eingabe = DrehAufteilungTests.eingabe(geraet, stufe: stufe)
                eingabe.laeuft = laeuft
                let a = DrehAufteilung.rechnen(eingabe)
                for aktiv in [nil, 0, 1, 2, 3, 5] as [Int?] {
                    let text = Self.text(6, aktiv: aktiv, linieNach: 2)
                    let zeilen = Self.gerollt(text, feld: a.text.hoehe, faktor: a.textFaktor, laeuft: laeuft)
                    let erste = zeilen.first { $0.unten > 0.001 }
                    let frei = erste?.oben ?? -1
                    #expect(frei >= DrehText.kante, "\(geraet.name), Schrift \(stufe), Satz \(aktiv ?? -1), läuft \(laeuft): \(frei)")
                }
            }
        }
    }

    @Test func stichworteStehenFreiUnterDerLinie() {
        let zeilen = Self.gerollt(Self.text(4, aktiv: nil, stichworte: true), feld: 240, faktor: 1, laeuft: false)
        #expect(zeilen[0].oben >= DrehText.kante)
        let schritte = zip(zeilen, zeilen.dropFirst()).map { $1.oben - $0.oben }
        #expect(schritte.allSatisfy { abs($0 - schritte[0]) < 0.001 })
    }

    /// Der Satz davor bleibt nur stehen, wo Platz ist; sonst steht der Satz, der dran ist, selbst oben.
    @Test func welcheZeileObenSteht() {
        #expect(DrehText.oben(Self.text(4, aktiv: 2), davorPasst: true) == 1)
        #expect(DrehText.oben(Self.text(4, aktiv: 2), davorPasst: false) == 2)
        #expect(DrehText.oben(Self.text(4, aktiv: 0), davorPasst: true) == 0)
        #expect(DrehText.oben(Self.text(4, aktiv: nil), davorPasst: true) == 0)
    }

    // MARK: Nachtrag 2: kein Wort bricht mittendrin um

    /// Ungefähr so breit wie die fette Schrift des iPhones: je Zeichen gut die halbe Größe, zwischen 20 und 28 Punkten läuft sie weiter.
    static func breite(_ zeichen: Int, _ punkte: Double) -> Double {
        let lauf = min(max((punkte - 20) / 8, 0), 1) * 0.04 - 0.025
        return Double(zeichen) * punkte * (0.6 + lauf)
    }

    @Test(arguments: DrehAufteilungTests.alleGeraete)
    func dasLaengstePasstImmerInEineZeile(geraet: DrehAufteilungTests.Geraet) {
        var fehler: Set<String> = []
        for stufe in DrehAufteilungTests.stufen {
            for eigener in [FilmMerker.textKleinst, 1, 1.5, FilmMerker.textGroesst] {
                for lage in 0..<8 {
                    let laeuft = lage & 1 != 0, dran = lage & 2 != 0, stichworte = lage & 4 != 0
                    var eingabe = DrehAufteilungTests.eingabe(geraet, stufe: stufe)
                    eingabe.laeuft = laeuft
                    eingabe.mitPlan = !stichworte
                    let a = DrehAufteilung.rechnen(eingabe)
                    let soll = DrehText.sollSchrift(stichworte: stichworte, dran: dran, laeuft: laeuft)
                    let gewuenscht = soll * a.textFaktor * eigener
                    for zeichen in [1, 5, 10, 18, 30, 38] {
                        let punkte = DrehText.passend(gewuenscht, breite: a.text.breite, stichworte: stichworte) { Self.breite(zeichen, $0) }
                        func braucht(_ p: Double) -> Double {
                            Self.breite(zeichen, p) + (stichworte ? DrehText.einzugStichwort * p / DrehAufteilung.textStichwort : 0)
                        }
                        let wer = "Schrift \(stufe) mal \(eigener), \(zeichen) Zeichen: \(punkte) statt \(gewuenscht)"
                        if braucht(punkte) > a.text.breite { fehler.insert(wer + " passt nicht") }
                        if punkte > gewuenscht { fehler.insert(wer + " ist zu groß") }
                        // Nur so viel kleiner wie nötig.
                        if punkte < gewuenscht, punkte > DrehText.schriftKleinst, braucht(punkte * 1.08) < a.text.breite {
                            fehler.insert(wer + " ist zu klein")
                        }
                    }
                }
            }
        }
        #expect(fehler.isEmpty, "\(geraet.name)")
    }

    /// Foto 068: „Willkommen“ bei der größten Schrift während der Aufnahme.
    @Test func willkommenBleibtGanz() {
        var eingabe = DrehAufteilungTests.eingabe(DrehAufteilungTests.klein, stufe: DrehAufteilung.groessteSchriftStufe)
        eingabe.laeuft = true
        let a = DrehAufteilung.rechnen(eingabe)
        let gewuenscht = DrehAufteilung.textAufnahme * 1.9 * FilmMerker.textGroesst
        let punkte = DrehText.passend(gewuenscht, breite: a.text.breite, stichworte: false) { Self.breite(10, $0) }
        #expect(Self.breite(10, gewuenscht) > a.text.breite)
        #expect(Self.breite(10, punkte) <= a.text.breite)
        // Eine Internet-Adresse macht den Text nicht unlesbar klein.
        let endlos = DrehText.passend(gewuenscht, breite: a.text.breite, stichworte: false) { Self.breite(200, $0) }
        #expect(endlos == DrehText.schriftKleinst)
        // Passt alles, bleibt die Größe genau, wie sie eingestellt ist.
        #expect(DrehText.passend(33, breite: 400, stichworte: false) { Self.breite(5, $0) } == 33)
        #expect(DrehText.passend(10, breite: 5, stichworte: false) { Self.breite(5, $0) } == 10)
    }

    @Test func woerterEinesTexts() {
        #expect(DrehText.woerter(["Hallo Welt,", " hallo"]) == ["Hallo", "Welt,", "hallo"])
        // Hinter einem Bindestrich im Wort darf die Zeile wechseln, vor einer Zahl nicht.
        #expect(DrehText.woerter(["Donau-Fahrt um -5 Grad, 3-4 – a-"]) == ["Donau-", "Fahrt", "um", "-5", "Grad,", "3-4", "–", "a-"])
        // Ein geschütztes Leerzeichen hält zusammen.
        #expect(DrehText.woerter(["10\u{00A0}Euro"]) == ["10\u{00A0}Euro"])
        #expect(DrehText.woerter([""]).isEmpty)
    }

    // MARK: Nachtrag 2: Stichworte schreiben

    /// Auf jedem iPhone, mit offener Tastatur: Die Zeile mit der Schreibmarke ist ganz zu sehen, die oberste nicht angeschnitten.
    @Test(arguments: DrehAufteilungTests.alleGeraete)
    func beimSchreibenIstDieZeileGanzZuSehen(geraet: DrehAufteilungTests.Geraet) {
        var fehler: Set<String> = []
        for stufe in DrehAufteilungTests.stufen {
            for eigener in [FilmMerker.textKleinst, 1, FilmMerker.textGroesst] {
                var e = DrehAufteilungTests.eingabe(geraet, stufe: stufe)
                e.mitPlan = false
                e.tastatur = geraet.tastatur
                let a = DrehAufteilung.rechnen(e)
                let punkte = DrehText.passend(DrehAufteilung.textStichwort * a.textFaktor * eigener, breite: a.text.breite,
                                              stichworte: true) { Self.breite(9, $0) }
                let f = punkte / DrehAufteilung.textStichwort
                let hoehen = [punkte * 1.2, punkte * 2.4, punkte * 1.2, punkte * 1.2, punkte * 1.2]
                for stelle in [0, 2, 3, 4] {
                    let wer = "Schrift \(stufe) mal \(eigener), Zeile \(stelle)"
                    guard let oben = DrehText.obenBeimSchreiben(stelle: stelle, hoehen: hoehen, feld: a.text.hoehe, faktor: f) else {
                        fehler.insert(wer + ": kein Platz (\(a.text.hoehe))")
                        continue
                    }
                    var y = 0.0
                    for nummer in oben...stelle {
                        y += DrehText.abstandStichwort(nummer, oben: oben, faktor: f) + hoehen[nummer]
                    }
                    if y > a.text.hoehe { fehler.insert(wer + " ist unten abgeschnitten") }
                    if DrehText.abstandStichwort(oben, oben: oben, faktor: f) < DrehText.kante { fehler.insert(wer + " oben im Rand") }
                }
            }
        }
        #expect(fehler.isEmpty, "\(geraet.name)")
    }

    @Test func soVielWiePasstBleibtDavorStehen() {
        let hoehen = [26.0, 26, 26, 26]
        #expect(DrehText.obenBeimSchreiben(stelle: 3, hoehen: hoehen, feld: 400, faktor: 1) == 0)
        #expect(DrehText.obenBeimSchreiben(stelle: 3, hoehen: hoehen, feld: 100, faktor: 1) == 2)
        #expect(DrehText.obenBeimSchreiben(stelle: 3, hoehen: hoehen, feld: 50, faktor: 1) == 3)
        #expect(DrehText.obenBeimSchreiben(stelle: 3, hoehen: hoehen, feld: 40, faktor: 1) == nil)
        #expect(DrehText.obenBeimSchreiben(stelle: 9, hoehen: hoehen, feld: 100, faktor: 1) == 0)
    }

    /// Foto 052: Das zweite Return kam an, bevor die Schreibmarke umgezogen war; da standen zwei leere Zeilen.
    @Test func hoechstensEineLeereZeile() {
        let erstes = StichwortTippen.getippt(["Begrüßung", "Werkstatt zeigen"], stelle: 1, text: "Werkstatt zeigen\n")
        #expect(erstes.zeilen == ["Begrüßung", "Werkstatt zeigen", ""])
        #expect(erstes.stelle == 2)
        #expect(StichwortTippen.gezeigt(erstes.zeilen) == 3)
        let zweites = StichwortTippen.getippt(erstes.zeilen, stelle: 1, text: "Werkstatt zeigen\n")
        #expect(zweites.zeilen == erstes.zeilen)
        #expect(zweites.stelle == 2)
        #expect(StichwortTippen.gezeigt(["Begrüßung"]) == 2)
        #expect(StichwortTippen.gezeigt([]) == 1)
        // Return ganz vorn: Darüber entsteht eine leere Zeile, dort wird geschrieben.
        let davor = StichwortTippen.getippt(["Eins", "Zwei"], stelle: 1, text: "\nZwei")
        #expect(davor.zeilen == ["Eins", "", "Zwei"])
        #expect(davor.stelle == 1)
        // Eingefügt mit Leerzeilen.
        let ein = StichwortTippen.getippt(["Eins", ""], stelle: 1, text: "Zwei\n\nDrei\n")
        #expect(ein.zeilen == ["Eins", "Zwei", "Drei", ""])
        #expect(ein.stelle == 3)
        // Eine leer gemachte Zeile verschwindet, sobald man woanders schreibt.
        let weg = StichwortTippen.ohneLeere(["Eins", "", "Drei"], stelle: 2)
        #expect(weg.zeilen == ["Eins", "Drei"])
        #expect(weg.stelle == 1)
        let neue = StichwortTippen.ohneLeere(["Eins", ""], stelle: 2)
        #expect(neue.zeilen == ["Eins"])
        #expect(neue.stelle == 1)
    }
}
