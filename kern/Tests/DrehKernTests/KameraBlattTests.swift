import Foundation
import Testing
@testable import DrehKern

/// Auftrag KB: was das Kamera-Blatt zeigt (Karten, Zeilen, Regler), gerechnet aus nachgebauten Fähigkeiten-Listen.
@Suite("Kamera-Blatt (KB)")
struct KameraBlattTests {
    typealias B = KameraBeispiel

    private func blatt(_ a: KameraAnpassung, _ f: KameraFaehigkeiten, laeuft: Bool = false, rate: Int? = nil) -> KameraBlattAnsicht {
        KameraBlattAnsicht.bauen(a, f, aufnahmeLaeuft: laeuft, festeBildrate: rate)
    }

    private func zeile(_ feld: KameraFeld, _ b: KameraBlattAnsicht) throws -> KameraBlattZeile {
        try #require(b.zeilen.first { $0.feld == feld })
    }

    @Test func kartenWieImSollBild() throws {
        let a = KameraRegel.standard(B.verbundHinten)
        let b = blatt(a, B.verbundHinten)
        #expect(b.kurz == "4K · 25")
        #expect(b.hinweis == nil)
        #expect(b.allesAutomatisch)
        #expect(b.zeilen(.bild).map { $0.feld } == [.aufloesung, .bildrate])
        #expect(b.zeilen(.werte).map { $0.feld } == [.belichtung, .fokus, .weiss, .stabilisierung])
        #expect(b.zeilen(.mehr).map { $0.feld } == [.codec, .farbe])
        let aufloesung = try zeile(.aufloesung, b)
        #expect(aufloesung.angebote.map { $0.wort } == ["HD", "4K"])
        let rate = try zeile(.bildrate, b)
        #expect(rate.angebote[rate.gewaehltIndex].wort == "25")
        for feld in [KameraFeld.belichtung, .fokus, .weiss] {
            let z = try zeile(feld, b)
            #expect(z.wert == "Automatisch")
            #expect(z.automatisch?.gewaehlt == true)
        }
        #expect(try zeile(.belichtung, b).regler.map { $0.art } == [.korrektur, .iso, .verschluss])
        #expect(try zeile(.fokus, b).regler.map { $0.art } == [.fokusLage])
        #expect(try zeile(.weiss, b).regler.map { $0.art } == [.kelvin])
    }

    @Test func waehrendDerAufnahmeNurWasSieNichtBeendet() throws {
        let b = blatt(KameraRegel.standard(B.dreiHinten), B.dreiHinten, laeuft: true)
        for zeile in b.zeilen(.bild) + b.zeilen(.mehr) {
            #expect(!zeile.waehlbar)
            #expect(zeile.angebote.isEmpty)
            #expect(!zeile.wert.isEmpty)
        }
        let belichtung = try zeile(.belichtung, b)
        #expect(belichtung.waehlbar)
        #expect(belichtung.regler.count == 3)
        #expect(belichtung.festGrund == nil)
    }

    /// Läuft die Aufnahme über alle Linsen, geht von Hand nichts: Die Zeile sagt warum, statt tote Regler zu zeigen.
    @Test func aufnahmeUeberAlleLinsenNenntDenGrund() throws {
        let b = blatt(KameraRegel.standard(B.verbundHinten), B.verbundHinten, laeuft: true)
        #expect(try zeile(.belichtung, b).regler.map { $0.art } == [.korrektur])
        #expect(try zeile(.fokus, b).regler.isEmpty)
        for feld in [KameraFeld.belichtung, .fokus, .weiss] {
            #expect(try zeile(feld, b).festGrund != nil)
        }
    }

    @Test func vonHandZeigtIsoUndZeitInDenGrenzenDesFormats() throws {
        var e = KameraRegel.standard(B.dreiHinten).einstellung
        e.belichtung = .hand
        e.weiss = .hand
        e.fokus = .hand
        let b = blatt(KameraRegel.anpassen(e, an: B.dreiHinten), B.dreiHinten)
        let regler = try zeile(.belichtung, b).regler
        #expect(regler.map { $0.art } == [.iso, .verschluss])
        #expect(regler.allSatisfy { $0.gilt })
        #expect(regler[0].vonWort == KameraRegel.isoWort(32))
        #expect(regler[0].bisWort == KameraRegel.isoWort(3200))
        #expect(regler[1].bisWort == KameraRegel.verschlussWort(1.0 / 25))
        #expect(!b.allesAutomatisch)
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
    }

    @Test func allesAutomatischLaesstDasFormatStehen() {
        var e = KameraEinstellung(linse: .weit, aufloesung: 1920, bildrate: 50, stabilisierung: .standard)
        #expect(KameraRegel.istAutomatisch(e))
        e.korrektur = 0.7
        #expect(!KameraRegel.istAutomatisch(e))
        e.fokus = .hand
        e.weiss = .fest
        let neu = KameraRegel.allesAutomatisch(e)
        #expect(KameraRegel.istAutomatisch(neu))
        #expect(neu.aufloesung == 1920)
        #expect(neu.bildrate == 50)
        #expect(neu.stabilisierung == .standard)
    }

    @Test func festeBildrateZeigtGrundUndNurDieseRate() throws {
        let a = KameraRegel.anpassen(KameraRegel.standard(B.dreiHinten).einstellung, an: B.dreiHinten, festeBildrate: 50)
        let rate = try zeile(.bildrate, blatt(a, B.dreiHinten, rate: 50))
        #expect(rate.festGrund == KameraRegel.bildrateFestGrund(50))
        #expect(rate.angebote.map { $0.wort } == ["50"])
        #expect(!rate.waehlbar)
    }

    @Test func nachfuehrenAendertWerteOhneAngebote() throws {
        let f = B.dreiHinten
        let a = KameraRegel.standard(f)
        var b = blatt(a, f)
        let vorher = b.zeilen(.bild)
        var neu = a
        neu.einstellung = KameraRegel.regeln(.iso, anteil: 1, a, f)
        b.nachfuehren(neu, f)
        let belichtung = try zeile(.belichtung, b)
        #expect(belichtung.wert == KameraRegel.wort(.belichtung, neu.einstellung, f))
        #expect(belichtung.regler.map { $0.art } == [.iso, .verschluss])
        #expect(belichtung.automatisch?.gewaehlt == false)
        #expect(b.zeilen(.bild) == vorher)
        #expect(!b.allesAutomatisch)
    }

    @Test func waehrendCountdownAufnahmeUndNachlaufGiltDasBlattAlsAufnahme() {
        let laufend = SteuerungsPhase.allCases.filter { DrehSeite.kameraBlattAufnahme(phase: $0) }
        #expect(laufend == [.countdown, .aufnahme, .nachlauf])
        #expect(!DrehSeite.kameraBlattAufnahme(phase: nil))
    }

    /// Ein altes iPhone vorn: keine Regler, die es nicht kann.
    @Test func altesIphoneVornZeigtNurWasEsKann() throws {
        let b = blatt(KameraRegel.standard(B.altVorn), B.altVorn)
        #expect(try zeile(.belichtung, b).regler.map { $0.art } == [.korrektur])
        #expect(try zeile(.fokus, b).regler.isEmpty)
        #expect(try !zeile(.aufloesung, b).waehlbar)
    }
}
