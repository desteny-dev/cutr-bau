import Foundation
import Testing
@testable import DrehKern

/// Auftrag KE: Kamera-Einstellungen. Nachgebaute Fähigkeiten-Listen (erfunden, keinem Gerät abgeschrieben):
/// ein altes iPhone (eine Linse hinten, vorn nur Full HD), ein iPhone mit quadratischer Frontkamera, drei Linsen hinten.
enum KameraListen {
    static func rate(_ bis: Double) -> [BildrateBereich] { KameraBeispiel.rate(bis) }
    static let altHinten = KameraBeispiel.altHinten
    static let altVorn = KameraBeispiel.altVorn
    static let quadratVorn = KameraBeispiel.quadratVorn
    static let dreiHinten = KameraBeispiel.dreiHinten

    static func worte(_ angebot: [KameraAngebot]) -> [String] { angebot.map { $0.wort } }
    static func passend(_ angebot: [KameraAngebot]) -> [String] { angebot.filter { $0.passt }.map { $0.wort } }
}

@Suite("Kamera-Einstellungen (KE)")
struct KameraRegelTests {
    typealias L = KameraListen

    // MARK: Standard

    @Test func standardHintenIstWeitwinkel4K25() {
        let s = KameraRegel.standard(L.dreiHinten)
        #expect(s.einstellung.linse == .weit)
        #expect(s.einstellung.aufloesung == 3840)
        #expect(s.einstellung.bildrate == 25)
        #expect(s.einstellung.codec == .hevc)
        #expect(s.einstellung.farbe == .sdr)
        #expect(s.einstellung.belichtung == .auto)
        #expect(s.einstellung.weiss == .auto)
        #expect(s.einstellung.fokus == .auto)
        #expect(s.linsenIndex == 1)
        #expect(s.formatIndex == 0)
        #expect(s.angepasst.isEmpty)
    }

    @Test func standardAltesIphoneVornNimmtFullHD() {
        let s = KameraRegel.standard(L.altVorn)
        #expect(s.einstellung.linse == .vorn)
        #expect(s.einstellung.aufloesung == 1920)
        #expect(s.einstellung.bildrate == 25)
        #expect(s.formatIndex == 1)
    }

    /// Verhalten bleibt: Der Standard wählt dasselbe Format wie die alte Regel (`FormatWahl`), auch den wählbaren Ausschnitt.
    @Test(arguments: [L.altHinten, L.altVorn, L.quadratVorn, L.dreiHinten])
    func standardWieAlteFormatWahl(_ f: KameraFaehigkeiten) {
        let s = KameraRegel.standard(f)
        guard let li = s.linsenIndex else {
            Issue.record("keine Linse")
            return
        }
        let alt = FormatWahl.beste(f.linsen[li].formate.map { $0.kandidat })
        #expect(s.formatIndex == alt?.index)
        #expect(s.einstellung.bildrate == alt?.bildrate)
    }

    @Test func quadratischeFrontkameraNimmtAusschnitt() {
        let s = KameraRegel.standard(L.quadratVorn)
        #expect(s.formatIndex == 2)
        #expect(s.einstellung.aufloesung == 3840)
    }

    // MARK: Anpassen

    /// Das Beispiel aus dem Auftrag: hinten, 4K, 120 – dann Tele. Tele kann keine 120: die Bildrate passt sich an.
    @Test func teleKannKeine120DieBildrateGehtRunter() {
        var e = KameraEinstellung(linse: .weit, aufloesung: 3840, bildrate: 120)
        let vorher = KameraRegel.anpassen(e, an: L.dreiHinten, geaendert: .bildrate)
        #expect(vorher.angepasst.isEmpty)
        e.linse = .tele
        let a = KameraRegel.anpassen(e, an: L.dreiHinten, geaendert: .linse)
        #expect(a.einstellung.linse == .tele)
        #expect(a.einstellung.aufloesung == 3840)
        #expect(a.einstellung.bildrate == 60)
        #expect(a.angepasst == [.bildrate])
        #expect(a.linsenIndex == 2)
        #expect(a.formatIndex == 0)
        #expect(KameraRegel.hinweis(a, L.dreiHinten) == "Angepasst: 60 B/s")
    }

    /// Umgekehrt: auf Tele 120 wählen – die Bildrate gilt, die Linse wechselt zur nächsten, die 120 kann.
    @Test func hundertzwanzigAufTeleWechseltDieLinse() {
        let e = KameraEinstellung(linse: .tele, aufloesung: 3840, bildrate: 120)
        let a = KameraRegel.anpassen(e, an: L.dreiHinten, geaendert: .bildrate)
        #expect(a.einstellung.bildrate == 120)
        #expect(a.einstellung.linse == .weit)
        #expect(a.einstellung.aufloesung == 3840)
        #expect(a.angepasst == [.linse])
    }

    @Test func altesIphoneSechzigNimmtFullHD() {
        let e = KameraEinstellung(linse: .weit, aufloesung: 3840, bildrate: 60)
        let a = KameraRegel.anpassen(e, an: L.altHinten, geaendert: .bildrate)
        #expect(a.einstellung.bildrate == 60)
        #expect(a.einstellung.aufloesung == 1920)
        #expect(a.angepasst == [.aufloesung])
        #expect(a.formatIndex == 1)
        // 4K wählen: dann gilt die Auflösung, die Bildrate geht auf die nächste kleinere (30).
        var vierK = a.einstellung
        vierK.aufloesung = 3840
        let b = KameraRegel.anpassen(vierK, an: L.altHinten, geaendert: .aufloesung)
        #expect(b.einstellung.aufloesung == 3840)
        #expect(b.einstellung.bildrate == 30)
        #expect(b.angepasst == [.bildrate])
    }

    @Test func hdrMitH264StelltDenCodecUm() {
        let e = KameraEinstellung(linse: .weit, codec: .h264, farbe: .hdr)
        let a = KameraRegel.anpassen(e, an: L.dreiHinten, geaendert: .farbe)
        #expect(a.einstellung.farbe == .hdr)
        #expect(a.einstellung.codec == .hevc)
        #expect(a.angepasst == [.codec])
        // H.264 wählen, während HDR an ist: dann gilt der Codec, die Farbe geht auf SDR.
        var h264 = a.einstellung
        h264.codec = .h264
        let b = KameraRegel.anpassen(h264, an: L.dreiHinten, geaendert: .codec)
        #expect(b.einstellung.codec == .h264)
        #expect(b.einstellung.farbe == .sdr)
        #expect(b.angepasst == [.farbe])
    }

    @Test func logGibtEsNurAufDerWeitwinkelLinse() {
        let e = KameraEinstellung(linse: .tele, farbe: .log)
        let a = KameraRegel.anpassen(e, an: L.dreiHinten, geaendert: .farbe)
        #expect(a.einstellung.farbe == .log)
        #expect(a.einstellung.linse == .weit)
        let tele = KameraRegel.anpassen(e, an: L.dreiHinten, geaendert: .linse)
        #expect(tele.einstellung.linse == .tele)
        #expect(tele.einstellung.farbe == .hdr)
    }

    @Test func festeBildrateGiltVorAllem() {
        let e = KameraEinstellung(linse: .weit, bildrate: 120)
        let a = KameraRegel.anpassen(e, an: L.dreiHinten, geaendert: .bildrate, festeBildrate: 25)
        #expect(a.einstellung.bildrate == 25)
        let angebot = KameraRegel.angebot(.bildrate, a.einstellung, L.dreiHinten, festeBildrate: 25)
        #expect(L.worte(angebot) == ["25"])
    }

    @Test func handBelichtungBleibtInDenGrenzen() {
        var e = KameraEinstellung(linse: .weit, bildrate: 60, belichtung: .hand, verschlussS: 1.0 / 30, iso: 10_000)
        let a = KameraRegel.anpassen(e, an: L.dreiHinten, geaendert: .belichtung)
        let einBild = 1.0 / 60
        #expect(a.einstellung.verschlussS == einBild)
        #expect(a.einstellung.iso == 3200)
        // Ohne Belichtung von Hand (altes iPhone vorn) wird daraus Auto.
        e.linse = .vorn
        let vorn = KameraRegel.anpassen(e, an: L.altVorn)
        #expect(vorn.einstellung.belichtung == .auto)
        #expect(vorn.angepasst.contains(.belichtung))
    }

    @Test func gewaehlteLinseBeginntBeiZoomEins() {
        let e = KameraEinstellung(linse: .weit, zoom: 7)
        let w = KameraRegel.anpassen(e, an: L.dreiHinten, geaendert: .linse)
        #expect(w.einstellung.zoom == 1)
        #expect(w.angepasst.isEmpty)
    }

    // MARK: Angebot

    @Test func angebotNurWasDieKameraKann() {
        let standard = KameraRegel.standard(L.altHinten).einstellung
        #expect(L.worte(KameraRegel.angebot(.bildrate, standard, L.altHinten)) == ["24", "25", "30", "50", "60"])
        #expect(L.passend(KameraRegel.angebot(.bildrate, standard, L.altHinten)) == ["24", "25", "30"])
        #expect(L.worte(KameraRegel.angebot(.aufloesung, standard, L.altHinten)) == ["HD", "4K"])
        #expect(L.worte(KameraRegel.angebot(.farbe, standard, L.altHinten)) == ["SDR"])
        #expect(L.worte(KameraRegel.angebot(.linse, standard, L.altHinten)) == ["1×"])
        #expect(L.worte(KameraRegel.angebot(.weiss, standard, L.altHinten)) == ["Auto", "Fest"])
        #expect(L.worte(KameraRegel.angebot(.belichtung, standard, L.altHinten)) == ["Auto", "Fest", "Hand"])
    }

    @Test func angebotDreiLinsenAufTele() {
        let tele = KameraRegel.anpassen(KameraEinstellung(linse: .tele), an: L.dreiHinten).einstellung
        let raten = KameraRegel.angebot(.bildrate, tele, L.dreiHinten)
        #expect(L.worte(raten) == ["24", "25", "30", "50", "60", "100", "120"])
        #expect(L.passend(raten) == ["24", "25", "30", "50", "60"])
        let linsen = KameraRegel.angebot(.linse, tele, L.dreiHinten)
        #expect(linsen.count == 3)
        #expect(linsen.filter { $0.gewaehlt }.count == 1)
        #expect(L.worte(KameraRegel.angebot(.codec, tele, L.dreiHinten)) == ["HEVC", "H.264", "ProRes"])
        #expect(L.passend(KameraRegel.angebot(.farbe, tele, L.dreiHinten)) == ["SDR", "HDR"])
        // Ein Tipp auf 120 ergibt genau das, was anpassen sagt.
        let hundertzwanzig = raten.first { $0.wort == "120" }
        #expect(hundertzwanzig?.ergebnis.einstellung.linse == .weit)
    }

    @Test func linsenFaktorenAusDemSichtfeld() {
        let f = L.dreiHinten
        #expect(KameraRegel.linsenFaktor(.weit, f) == 1)
        #expect(KameraRegel.linsenFaktor(.ultraweit, f) < 1)
        #expect(KameraRegel.linsenFaktor(.tele, f) > 3)
        #expect(KameraRegel.faktorWort(0.5) == "0,5×")
        #expect(KameraRegel.faktorWort(2.96) == "3×")
        #expect(KameraRegel.faktorWort(1) == "1×")
        let halb = Double.pi / 360
        let erwartet = tan(70 * halb) / tan(16 * halb)
        #expect(abs(KameraRegel.linsenFaktor(.tele, f) - erwartet) < 0.000_1)
    }

    // MARK: Aufnahme, Gesten, Merken

    @Test func waehrendDerAufnahmeNurWasSieNichtBeendet() {
        let live = KameraFeld.allCases.filter { KameraRegel.aenderbar($0, aufnahmeLaeuft: true) }
        #expect(live == [.zoom, .belichtung, .weiss, .fokus])
        let ohne = KameraFeld.allCases.filter { KameraRegel.aenderbar($0, aufnahmeLaeuft: false) }
        #expect(ohne == KameraFeld.allCases)
    }

    @Test func tippenRegeltLangesDrueckenHaeltFest() {
        let e = KameraEinstellung(linse: .weit, belichtung: .fest, fokus: .hand)
        let tipp = KameraRegel.tippen(e, halten: false)
        #expect(tipp.fokus == .auto)
        #expect(tipp.belichtung == .auto)
        let halten = KameraRegel.tippen(e, halten: true)
        #expect(halten.fokus == .fest)
        #expect(halten.belichtung == .fest)
        let hand = KameraRegel.tippen(KameraEinstellung(linse: .weit, belichtung: .hand), halten: true)
        #expect(hand.belichtung == .hand)
    }

    @Test func merkenUndLesen() {
        let e = KameraEinstellung(linse: .tele, aufloesung: 1920, bildrate: 50, farbe: .hdr, zoom: 2.5, weiss: .hand, kelvin: 3200)
        #expect(KameraRegel.lesen(KameraRegel.daten(e)) == e)
        #expect(KameraRegel.lesen(Data("kaputt".utf8)) == nil)
        #expect(KameraRegel.speicherSchluessel(.vorn) != KameraRegel.speicherSchluessel(.hinten))
        // Beim nächsten Öffnen: Zoom 1×, Festgehaltenes wieder Auto, Hand bleibt.
        let fest = KameraEinstellung(linse: .weit, zoom: 3, belichtung: .fest, weiss: .hand, kelvin: 3200, fokus: .fest)
        let wieder = KameraRegel.gemerkt(fest)
        #expect(wieder.zoom == 1)
        #expect(wieder.belichtung == .auto)
        #expect(wieder.fokus == .auto)
        #expect(wieder.weiss == .hand)
        #expect(wieder.kelvin == 3200)
        #expect(KameraRegel.losgelassen(fest).zoom == 3)
        #expect(KameraRegel.losgelassen(fest).fokus == .auto)
    }

    /// Bei 6× geschlossen: Beim nächsten Öffnen zeigt das Bild wieder 1×, nicht den Faktor der Tele-Linse.
    @Test func wiederGeoeffnetZeigtEins() {
        let f = KameraBeispiel.verbundHinten
        let nah = KameraRegel.zoomen(KameraRegel.standard(f), auf: 6, f)
        #expect(nah.einstellung.linse == .tele)
        let auf = KameraRegel.anpassen(KameraRegel.gemerkt(nah.einstellung), an: f)
        #expect(abs(KameraRegel.anzeige(auf.einstellung, f) - 1) < 0.001)
    }

    @Test func texte() {
        #expect(KameraRegel.verschlussWort(1.0 / 50) == "1/50")
        #expect(KameraRegel.korrekturWort(0) == "±0")
        #expect(KameraRegel.korrekturWort(0.7) == "+0,7")
        #expect(KameraRegel.korrekturWort(-1.3) == "−1,3")
        #expect(KameraRegel.kelvinWort(5600) == "5600 K")
        #expect(KameraRegel.kurz(KameraEinstellung(linse: .weit)) == "4K · 25")
        let zeile = KameraRegel.protokoll(KameraEinstellung(linse: .tele, bildrate: 60), seite: .hinten)
        #expect(zeile.hasPrefix("hinten · tele · 3840 · 60 B/s · hevc · sdr"))
    }

    /// Die Bildrate der Kamera kommt am Clip der Kopplung an (vorher stand dort immer 25).
    @Test func clipDerKopplungHatDieBildrateDerKamera() {
        typealias T = KopplungAblaufEinzelTests
        var k = T.bereiteKamera()
        _ = k.verarbeiten(T.befehl(3, .start), jetztMs: 300)
        _ = k.verarbeiten(.eigeneKamera(.gestartet(erstesBildMs: 420, uhrzeit: T.erstesBild)), jetztMs: 420)
        _ = k.verarbeiten(T.befehl(4, .pause), jetztMs: 1000)
        _ = k.verarbeiten(.eigeneKamera(.gestoppt(dauerMs: 600, bildrate: 50)), jetztMs: 1100)
        #expect(k.fertigeClips.count == 1)
        #expect(k.fertigeClips.first?.bildrate == 50)
    }

    /// Während der Aufnahme kommt vom Wunsch nur an, was sie nicht beendet; die Kamera stellt dann nur live um.
    @Test func waehrendDerAufnahmeGiltNurDasLebendige() {
        let jetzt = KameraRegel.standard(L.dreiHinten).einstellung
        var wunsch = jetzt
        wunsch.linse = .tele
        wunsch.bildrate = 60
        wunsch.zoom = 2
        wunsch.belichtung = .hand
        wunsch.iso = 400
        wunsch.weiss = .fest
        let zugelassen = KameraRegel.zulassen(wunsch, jetzt: jetzt, aufnahmeLaeuft: true)
        #expect(zugelassen.linse == jetzt.linse)
        #expect(zugelassen.bildrate == jetzt.bildrate)
        #expect(zugelassen.zoom == 2)
        #expect(zugelassen.belichtung == .hand)
        #expect(zugelassen.iso == 400)
        #expect(zugelassen.weiss == .fest)
        let u = KameraRegel.umstellung(von: jetzt, zu: zugelassen)
        #expect(!u.linse)
        #expect(!u.format)
        #expect(u.live == [.zoom, .belichtung, .weiss])

        #expect(KameraRegel.zulassen(wunsch, jetzt: jetzt, aufnahmeLaeuft: false) == wunsch)
        let ohne = KameraRegel.umstellung(von: jetzt, zu: wunsch)
        #expect(ohne.linse)
        #expect(ohne.format)
        #expect(KameraRegel.umstellung(von: jetzt, zu: jetzt).nichts)
    }

    /// Die Bildrate eines Videos kommt aus seinen Clips (Material zählt nicht); ohne Clips ist sie frei.
    @Test func festeBildrateAusDenClipsDesVideos() throws {
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("cutr-ke-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let ablage = try AufnahmeAblage(ordner: ordner)
        let ohne = Kennung()
        let mit = Kennung()
        let geraet = Kennung()
        let start = Zeitpunkt(millisekunden: 0)
        try ablage.clipEintragen(Clip(drehId: ohne, geraetId: geraet, dateiname: "D13_L01_D_001.mov", start: start,
                                      dauerMs: 1000, bildrate: 30, ziel: .material))
        try ablage.clipEintragen(Clip(drehId: mit, geraetId: geraet, dateiname: "D13_L02_D_001.mov", start: start,
                                      dauerMs: 1000, bildrate: 50))
        #expect(ablage.festeBildrate(drehs: []) == nil)
        #expect(ablage.festeBildrate(drehs: [ohne]) == nil)
        #expect(ablage.festeBildrate(drehs: [ohne, mit]) == 50)
        #expect(ablage.festeBildrate(drehs: [Kennung()]) == nil)
    }

    /// Mit dem Kamera-Blatt stehen Kamera vorn/hinten und Bildhilfen nicht mehr im Menü „Optionen“.
    @Test func blattNimmtKameraUndBildhilfenAusDemMenue() {
        let ohne = AufnahmeMenueTeil.imDreh(hatWarnung: false, kameraWechsel: true)
        #expect(ohne.contains(.kameraSeite))
        #expect(ohne.contains(.bildHilfen))
        let mit = AufnahmeMenueTeil.imDreh(hatWarnung: false, kameraWechsel: true, kameraBlatt: true)
        #expect(!mit.contains(.kameraSeite))
        #expect(!mit.contains(.bildHilfen))
        #expect(mit.contains(.sprechArt))
        #expect(mit.contains(.beenden))
    }

    @Test func ohneFilmFormatNimmtDieAlteRegel() {
        let foto = KameraFaehigkeiten(seite: .vorn, linsen: [
            LinsenFaehigkeit(linse: .vorn, sichtfeldGrad: 60, zoomBis: 1, formate: [
                FormatFaehigkeit(breite: 640, hoehe: 480, raten: L.rate(30)),
                FormatFaehigkeit(breite: 4032, hoehe: 3024, raten: L.rate(30)),
            ]),
        ])
        let s = KameraRegel.standard(foto)
        #expect(s.formatIndex == 1)
        #expect(s.einstellung.bildrate == 25)
        let leer = KameraRegel.standard(KameraFaehigkeiten(seite: .hinten, linsen: []))
        #expect(leer.formatIndex == nil)
    }
}
