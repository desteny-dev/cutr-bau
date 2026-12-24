import Foundation
import Testing
@testable import DrehKern

/// Auftrag KE: was das Kamera-Blatt zeigt (Gruppen, Zeilen, Regler), gerechnet aus nachgebauten Fähigkeiten-Listen.
@Suite("Kamera-Blatt (KE)")
struct KameraBlattTests {
    typealias B = KameraBeispiel

    @Test func standardHintenZeigtGruppenUndStufen() {
        let a = KameraRegel.standard(B.dreiHinten)
        let blatt = KameraBlattAnsicht.bauen(a, B.dreiHinten, aufnahmeLaeuft: false, festeBildrate: nil)
        #expect(blatt.kurz == KameraRegel.kurz(a.einstellung))
        #expect(blatt.hinweis == nil)
        let bild = blatt.zeilen(.bild)
        #expect(bild.map { $0.feld } == [.aufloesung, .bildrate, .codec, .farbe, .stabilisierung])
        let rate = bild[1]
        #expect(rate.alsStufen)
        #expect(rate.waehlbar)
        #expect(rate.angebote[rate.gewaehltIndex].wort == "25")
        #expect(bild[0].angebote.map { $0.wort } == ["4K", "HD"])
        #expect(!bild[0].alsStufen)
        #expect(blatt.zeilen(.objektiv).map { $0.feld } == [.linse, .zoom])
        #expect(blatt.zeilen(.hilfen).isEmpty)
        let belichtung = blatt.zeilen(.belichtung)
        #expect(belichtung.count == 1)
        #expect(belichtung[0].regler.map { $0.art } == [.korrektur])
        #expect(blatt.zeilen(.weissFokus).allSatisfy { $0.regler.isEmpty })
    }

    @Test func waehrendDerAufnahmeNurWasSieNichtBeendet() {
        let a = KameraRegel.standard(B.dreiHinten)
        let blatt = KameraBlattAnsicht.bauen(a, B.dreiHinten, aufnahmeLaeuft: true, festeBildrate: nil)
        #expect(blatt.aufnahmeLaeuft)
        for zeile in blatt.zeilen(.bild) {
            #expect(!zeile.aenderbar)
            #expect(!zeile.waehlbar)
            #expect(zeile.angebote.isEmpty)
            #expect(!zeile.wert.isEmpty)
        }
        let linse = blatt.zeilen(.objektiv)[0]
        #expect(!linse.waehlbar)
        let zoomZeile = blatt.zeilen(.objektiv)[1]
        #expect(zoomZeile.aenderbar)
        #expect(zoomZeile.regler.map { $0.art } == [.zoom])
        let belichtung = blatt.zeilen(.belichtung)[0]
        #expect(belichtung.waehlbar)
        #expect(belichtung.angebote.map { $0.wort } == ["Auto", "Fest", "Hand"])
    }

    @Test func vonHandZeigtVerschlussUndIsoInDenGrenzenDesFormats() {
        var e = KameraRegel.standard(B.dreiHinten).einstellung
        e.belichtung = .hand
        e.weiss = .hand
        e.fokus = .hand
        let a = KameraRegel.anpassen(e, an: B.dreiHinten)
        let blatt = KameraBlattAnsicht.bauen(a, B.dreiHinten, aufnahmeLaeuft: false, festeBildrate: nil)
        let regler = blatt.zeilen(.belichtung)[0].regler
        #expect(regler.map { $0.art } == [.verschluss, .iso])
        let iso = regler[1]
        #expect(iso.vonWort == KameraRegel.isoWort(32))
        #expect(iso.bisWort == KameraRegel.isoWort(3200))
        let verschluss = regler[0]
        #expect(verschluss.bisWort == KameraRegel.verschlussWort(1.0 / 25))
        #expect(blatt.zeilen(.weissFokus).map { $0.regler.map { $0.art } } == [[.kelvin], [.fokusLage]])
    }

    @Test func reglerZiehenSetztWertUndHandUndLiestSichZurueck() {
        let f = B.dreiHinten
        let a = KameraRegel.standard(f)
        let iso = KameraRegel.regeln(.iso, anteil: 0.5, a, f)
        #expect(iso.belichtung == .hand)
        #expect(abs(iso.iso - KameraRegel.wert(anteil: 0.5, von: 32, bis: 3200)) < 0.001)
        let zurueck = KameraAnpassung(einstellung: iso, angepasst: [], linsenIndex: a.linsenIndex, formatIndex: a.formatIndex)
        let gelesen = KameraRegel.regler(.iso, zurueck, f)
        #expect(abs((gelesen?.anteil ?? 0) - 0.5) < 0.001)

        let kelvin = KameraRegel.regeln(.kelvin, anteil: 1, a, f)
        #expect(kelvin.weiss == .hand)
        #expect(kelvin.kelvin == KameraRegel.kelvinBis)
        let fokus = KameraRegel.regeln(.fokusLage, anteil: 2, a, f)
        #expect(fokus.fokus == .hand)
        #expect(fokus.fokusLage == 1)
        let korrektur = KameraRegel.regeln(.korrektur, anteil: 0, a, f)
        #expect(korrektur.korrektur == KameraRegel.korrekturVon)
        #expect(korrektur.belichtung == .auto)
        let gezoomt = KameraRegel.regeln(.zoom, anteil: 1, a, f)
        let zoomBis = f.linse(.weit)?.zoomBis ?? 0
        #expect(abs(gezoomt.zoom - zoomBis) < 0.001)
    }

    @Test func zoomReglerNurWennDieLinseZoomenKann() {
        let fest = KameraFaehigkeiten(seite: .vorn, linsen: [
            LinsenFaehigkeit(linse: .vorn, sichtfeldGrad: 60, zoomBis: 1, formate: [
                FormatFaehigkeit(breite: 1920, hoehe: 1080, raten: B.rate(30)),
            ]),
        ])
        let a = KameraRegel.standard(fest)
        #expect(KameraRegel.regler(.zoom, a, fest) == nil)
        let blatt = KameraBlattAnsicht.bauen(a, fest, aufnahmeLaeuft: false, festeBildrate: nil)
        #expect(blatt.zeilen(.objektiv)[1].regler.isEmpty)
        #expect(!blatt.zeilen(.objektiv)[0].waehlbar)

        var e = KameraRegel.standard(B.dreiHinten).einstellung
        e.linse = .ultraweit
        let ultra = KameraRegel.anpassen(e, an: B.dreiHinten)
        let ultraZoom = KameraRegel.regler(.zoom, ultra, B.dreiHinten)
        let faktor = KameraRegel.linsenFaktor(.ultraweit, B.dreiHinten)
        #expect(ultraZoom?.vonWort == KameraRegel.faktorWort(faktor))
        #expect(ultraZoom?.bisWort == KameraRegel.faktorWort(faktor * 2))
    }

    @Test func festeBildrateZeigtGrundUndNurDieseRate() {
        let a = KameraRegel.anpassen(KameraRegel.standard(B.dreiHinten).einstellung, an: B.dreiHinten, festeBildrate: 50)
        let blatt = KameraBlattAnsicht.bauen(a, B.dreiHinten, aufnahmeLaeuft: false, festeBildrate: 50)
        let rate = blatt.zeilen(.bild)[1]
        #expect(rate.festGrund == KameraRegel.bildrateFestGrund(50))
        #expect(rate.angebote.map { $0.wort } == ["50"])
        #expect(!rate.waehlbar)
    }

    @Test func nachfuehrenAendertWerteOhneAngebote() {
        let f = B.dreiHinten
        let a = KameraRegel.standard(f)
        var blatt = KameraBlattAnsicht.bauen(a, f, aufnahmeLaeuft: false, festeBildrate: nil)
        let vorher = blatt.zeilen(.bild)
        var neu = a
        neu.einstellung = KameraRegel.regeln(.iso, anteil: 1, a, f)
        blatt.nachfuehren(neu, f)
        let belichtung = blatt.zeilen(.belichtung)[0]
        #expect(belichtung.wert == KameraRegel.wort(.belichtung, neu.einstellung, f))
        #expect(belichtung.regler.map { $0.art } == [.verschluss, .iso])
        #expect(belichtung.angebote[belichtung.gewaehltIndex].wort == "Hand")
        #expect(blatt.zeilen(.bild) == vorher)

        var schneller = a
        schneller.einstellung.bildrate = 50
        blatt.nachfuehren(schneller, f)
        let rate = blatt.zeilen(.bild)[1]
        #expect(rate.angebote[rate.gewaehltIndex].wort == "50")
        #expect(rate.angebote.filter { $0.gewaehlt }.count == 1)
    }

    @Test func waehrendCountdownAufnahmeUndNachlaufGiltDasBlattAlsAufnahme() {
        let laufend = SteuerungsPhase.allCases.filter { DrehSeite.kameraBlattAufnahme(phase: $0) }
        #expect(laufend == [.countdown, .aufnahme, .nachlauf])
        #expect(!DrehSeite.kameraBlattAufnahme(phase: nil))
    }

    @Test func altesIphoneVornHatWenigZuWaehlen() {
        let f = B.altVorn
        let blatt = KameraBlattAnsicht.bauen(KameraRegel.standard(f), f, aufnahmeLaeuft: false, festeBildrate: nil)
        let belichtung = blatt.zeilen(.belichtung)[0]
        #expect(!belichtung.angebote.map { $0.wort }.contains("Hand"))
        #expect(!blatt.zeilen(.objektiv)[0].waehlbar)
    }
}
