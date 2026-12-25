import Foundation
import Testing
@testable import DrehKern

/// Auftrag KB: der Zoom in der Anzeige (0,5 · 1 · 2 · 5) auf einer Linse und auf dem Verbund aller Linsen.
@Suite("Kamera-Zoom (KB)")
struct KameraZoomTests {
    let f = KameraBeispiel.verbundHinten

    private func gleich(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }

    // MARK: Verbund oder einzelne Linse

    @Test func standardIstDerVerbundBeiAnzeigeEins() throws {
        let a = KameraRegel.standard(f)
        let g = try #require(f.geraet(a))
        #expect(g.istVerbund)
        #expect(gleich(KameraRegel.anzeige(a.einstellung, f), 1))
        #expect(gleich(KameraRegel.geraeteZoom(anzeige: 1, g, f), 2))
        #expect(a.einstellung.linse == .weit)
    }

    /// Von Hand kann nur die einzelne Linse: Das Bild zeigt dabei dasselbe, und zurück auf Automatik gilt wieder der Verbund.
    @Test(arguments: [0.5, 0.8, 1, 2, 4.9, 5, 9])
    func vonHandWechseltDieLinseUndDasBildBleibt(anzeige: Double) throws {
        let start = KameraRegel.zoomen(KameraRegel.standard(f), auf: anzeige, f)
        for feld in [KameraFeld.belichtung, .fokus, .weiss] {
            var e = start.einstellung
            switch feld {
            case .belichtung: e.belichtung = .hand
            case .fokus: e.fokus = .hand
            default: e.weiss = .hand
            }
            let hand = KameraRegel.anpassen(e, an: f, geaendert: feld)
            #expect(try !#require(f.geraet(hand)).istVerbund)
            #expect(gleich(KameraRegel.anzeige(hand.einstellung, f), anzeige))
            #expect(hand.angepasst.isEmpty)
            #expect(KameraRegel.umstellung(von: start, zu: hand).linse)

            let zurueck = KameraRegel.anpassen(KameraRegel.allesAutomatisch(hand.einstellung), an: f)
            #expect(try #require(f.geraet(zurueck)).istVerbund)
            #expect(gleich(KameraRegel.anzeige(zurueck.einstellung, f), anzeige))
        }
    }

    /// 120 Bilder je Sekunde hat nur die Weitwinkel-Linse; danach mit 25 wieder der Verbund.
    @Test func formatDasDerVerbundNichtHatNimmtDieLinse() throws {
        var e = KameraRegel.zoomen(KameraRegel.standard(f), auf: 2, f).einstellung
        e.bildrate = 120
        let schnell = KameraRegel.anpassen(e, an: f, geaendert: .bildrate)
        #expect(schnell.einstellung.bildrate == 120)
        #expect(schnell.linsenIndex == 1)
        #expect(gleich(KameraRegel.anzeige(schnell.einstellung, f), 2))
        var ruhig = schnell.einstellung
        ruhig.bildrate = 25
        #expect(try #require(f.geraet(KameraRegel.anpassen(ruhig, an: f, geaendert: .bildrate))).istVerbund)
    }

    @Test func waehrendDerAufnahmeWechseltDasGeraetNie() {
        for halten in f.linsen.indices {
            var e = KameraRegel.standard(f).einstellung
            e.belichtung = .hand
            e.bildrate = 120
            let a = KameraRegel.anpassen(e, an: f, geaendert: .belichtung, halten: halten)
            #expect(a.linsenIndex == halten)
        }
    }

    @Test func imVerbundIstEineAndereLinseNurZoom() {
        let a = KameraRegel.standard(f)
        let b = KameraRegel.zoomen(a, auf: 5, f)
        #expect(b.einstellung.linse == .tele)
        let schritt = KameraRegel.umstellung(von: a, zu: b)
        #expect(!schritt.linse)
        #expect(!schritt.format)
        #expect(schritt.live == [.zoom])
        let erlaubt = KameraRegel.zulassen(b.einstellung, jetzt: a.einstellung, aufnahmeLaeuft: true, verbund: true)
        #expect(gleich(KameraRegel.anzeige(erlaubt, f), 5))
    }

    // MARK: Zahlen in der Kapsel

    @Test func zahlenNurWasDasGeraetKann() {
        func worte(_ f: KameraFaehigkeiten, laeuft: Bool = false) -> [String] {
            KameraRegel.zoomAnsicht(KameraRegel.standard(f), f, aufnahmeLaeuft: laeuft).stufen.map { $0.wort }
        }
        #expect(worte(f) == ["0,5", "1×", "2", "5"])
        #expect(worte(f, laeuft: true) == ["0,5", "1×", "2", "5"])
        #expect(worte(KameraBeispiel.altHinten) == ["1×", "2"])
        #expect(worte(KameraBeispiel.quadratVorn) == ["1×", "2"])
        // Ohne Verbund erreicht eine laufende Aufnahme nur, was ihre Linse kann.
        #expect(worte(KameraBeispiel.dreiHinten).first == "0,5")
        #expect(worte(KameraBeispiel.dreiHinten, laeuft: true).first == "1×")
    }

    @Test func gewaehltIstDieGroessteZahlDarunter() {
        let z = KameraRegel.zoomAnsicht(KameraRegel.standard(f), f, aufnahmeLaeuft: false)
        func gewaehlt(_ x: Double) -> [String] { z.bei(x).stufen.filter { $0.gewaehlt }.map { $0.wort } }
        #expect(gewaehlt(0.5) == ["0,5×"])
        #expect(gewaehlt(0.8) == ["0,8×"])
        #expect(gewaehlt(1.3) == ["1,3×"])
        #expect(gewaehlt(2) == ["2×"])
        #expect(gewaehlt(12) == ["12×"])
    }

    @Test func ohneZoomKeineKapsel() {
        let fest = KameraFaehigkeiten(seite: .vorn, linsen: [
            LinsenFaehigkeit(linse: .vorn, sichtfeldGrad: 60, zoomBis: 1, formate: [
                FormatFaehigkeit(breite: 1920, hoehe: 1080, raten: KameraBeispiel.rate(30)),
            ]),
        ])
        #expect(!KameraRegel.zoomAnsicht(KameraRegel.standard(fest), fest, aufnahmeLaeuft: false).brauchbar)
        #expect(KameraRegel.zoomAnsicht(KameraRegel.standard(f), f, aufnahmeLaeuft: false).brauchbar)
    }

    // MARK: Bewegung

    @Test func zoomBleibtInDenGrenzen() {
        let a = KameraRegel.standard(f)
        #expect(gleich(KameraRegel.anzeige(KameraRegel.zoomen(a, auf: 0.1, f).einstellung, f), 0.5))
        #expect(gleich(KameraRegel.anzeige(KameraRegel.zoomen(a, auf: 99, f).einstellung, f), 15))
        #expect(KameraRegel.zoomHoechstens(engste: 5) == 15)
        #expect(KameraRegel.zoomHoechstens(engste: 1) == 10)
    }

    @Test func springenGleitetImVerbundUndWechseltSonstDieLinse() throws {
        #expect(KameraRegel.springen(auf: 5, KameraRegel.standard(f), f, aufnahmeLaeuft: false) == .gleiten(anzeige: 5))
        var e = KameraRegel.standard(f).einstellung
        e.belichtung = .hand
        let hand = KameraRegel.anpassen(e, an: f, geaendert: .belichtung)
        guard case .linse(let tele) = KameraRegel.springen(auf: 5, hand, f, aufnahmeLaeuft: false) else {
            Issue.record("kein Linsen-Wechsel")
            return
        }
        #expect(tele.linse == .tele)
        let fertig = KameraRegel.anpassen(tele, an: f)
        #expect(gleich(KameraRegel.anzeige(fertig.einstellung, f), 5))
        #expect(fertig.einstellung.belichtung == .hand)
        #expect(KameraRegel.springen(auf: 5, hand, f, aufnahmeLaeuft: true) == .gleiten(anzeige: 5))
        #expect(KameraRegel.springen(auf: 2, hand, f, aufnahmeLaeuft: false) == .gleiten(anzeige: 2))
    }

    @Test func ziehenIstFeinUndGleichmaessig() {
        let z = KameraRegel.zoomAnsicht(KameraRegel.standard(f), f, aufnahmeLaeuft: false)
        let weg = KameraRegel.ziehenJeVerdopplung
        #expect(gleich(KameraRegel.gezogen(von: 1, weg: -weg, z), 2))
        #expect(gleich(KameraRegel.gezogen(von: 2, weg: weg, z), 1))
        #expect(KameraRegel.gezogen(von: 1, weg: -5000, z) == z.bis)
        #expect(KameraRegel.gezogen(von: 1, weg: 5000, z) == z.von)
        #expect(KameraRegel.gezogen(von: 1, weg: -1, z) == 1)
        #expect(KameraRegel.gezogen(von: 1, weg: -10, z) > 1.05)
    }

    @Test func jederSprungDauertGleichLang() {
        for (von, nach) in [(1.0, 5.0), (5, 0.5), (0.5, 2)] {
            let dauer = abs(log2(nach / von)) / KameraRegel.sprungRate(von: von, nach: nach)
            #expect(gleich(dauer, KameraRegel.sprungDauerS))
        }
    }
}
