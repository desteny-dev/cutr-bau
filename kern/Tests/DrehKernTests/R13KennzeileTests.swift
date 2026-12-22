import Foundation
import Testing
@testable import DrehKern

/// R13 (Konzept C9, Variante B): eine Video-Zeile, eine Stelle (`VideoKennzeile`).
/// Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert (keine im Kopf gerechneten Zahlen).
@Suite("R13: Kennzeile der Video-Zeile")
struct R13KennzeileTests {
    static let heute = K.tag("2026-12-10")

    static func format(_ name: String, _ kuerzel: String, _ farbe: FormatFarbe) -> Format {
        DesignRunde6Tests.format(name, kuerzel, farbe)
    }

    @Test("Format ausgeschrieben, Folge nur als Nummer, Bildformat des Videos")
    func formatFolgeBildformat() throws {
        let tage = Self.format("60 Days", "D", .violett)
        let video = K.video("Day 13", formatId: tage.id, art: .short, folgeNummer: 13)
        let zeile = VideoKennzeile.von(video: video, zeichen: .geplant, formate: [tage], videos: [video])
        #expect(zeile.titel == video.titel)
        #expect(zeile.formatName == tage.name)
        #expect(zeile.formatFarbe == tage.farbe)
        #expect(zeile.bildformat == video.art.bildformat)
        let folge = try #require(zeile.folge)
        #expect(folge.text == String(try #require(video.folgeNummer)))
        let voll = try #require(FolgeFarbe.plakette(von: video, formate: [tage], videos: [video]))
        #expect(folge.ton == voll.ton)
        #expect(voll.text.hasSuffix(folge.text))
        #expect(voll.text != folge.text)
    }

    @Test("Ohne Format und ohne Folge fehlen Name, Farbe und Nummer")
    func ohneFormatOhneFolge() {
        let video = K.video("Einfach so")
        let zeile = VideoKennzeile.von(video: video, zeichen: .geplant, formate: [], videos: [video])
        #expect(zeile.formatName == nil)
        #expect(zeile.formatFarbe == nil)
        #expect(zeile.folge == nil)
    }

    @Test("Ein Short trägt Nummer und Ton seines Originals")
    func shortErbtFolge() throws {
        let tage = Self.format("60 Days", "D", .violett)
        let original = K.video("Lang", formatId: tage.id, folgeNummer: 7)
        let kurz = K.video("Kurz", formatId: tage.id, art: .short, originalId: original.id)
        let videos = [original, kurz]
        let vomOriginal = try #require(VideoKennzeile.von(video: original, zeichen: .geplant, formate: [tage], videos: videos).folge)
        let vomShort = try #require(VideoKennzeile.von(video: kurz, zeichen: .geplant, formate: [tage], videos: videos).folge)
        #expect(vomShort == vomOriginal)
    }

    @Test("Der Dreh-Eintrag trägt dieselbe Kennzeile wie die Bau-Funktion")
    func drehEintragNutztDieStelle() throws {
        let tage = Self.format("60 Days", "D", .violett)
        let video = K.video("Day 13", formatId: tage.id, folgeNummer: 13, termin: "2026-12-12")
        let eintraege = DrehUebersicht.eintraege(videos: [video], staende: [:], formate: [tage], heute: Self.heute)
        let eintrag = try #require(eintraege.first)
        let erwartet = VideoKennzeile.von(video: video, zeichen: eintrag.zeichen, formate: [tage], videos: [video])
        #expect(eintrag.kennzeile == erwartet)
    }

    @Test("Der Ring im Verzug kommt vom Dreh-Eintrag")
    func verzugRing() throws {
        let video = K.video("Alt", termin: "2026-11-30")
        let eintraege = DrehUebersicht.eintraege(videos: [video], staende: [:], formate: [], heute: Self.heute)
        let eintrag = try #require(eintraege.first)
        #expect(eintrag.zeichen == .verzug)
        #expect(eintrag.kennzeile.zeichen == .verzug)
    }

    @Test("Stand des Bilds und Ring sagen dasselbe wie der Dreh")
    func ringWieDreh() {
        for stand in Stand.allCases {
            let bild = stand.sichtbar.bildStand
            let erwartet = DrehUebersicht.arbeitsZeichen(stand: stand, bildStand: nil)
            #expect(VideoKennzeile.zeichen(bildStand: bild) == erwartet)
        }
        for bild in [BildStand.fertig, .wartet, .online] {
            let erwartet = DrehUebersicht.arbeitsZeichen(stand: .gedreht, bildStand: bild)
            #expect(VideoKennzeile.zeichen(bildStand: bild) == erwartet)
        }
    }

    @Test("Das Vorschaubild behält das Seitenverhältnis des Videos und passt in die Fläche")
    func bildMass() {
        for bildformat in [Bildformat.quer, .hoch, .quadratisch] {
            let mass = VideoKennzeile.bildMass(bildformat, breite: 64, hoehe: 56)
            let verhaeltnis = BildformatForm.verhaeltnis(bildformat)
            #expect(abs(mass.breite / mass.hoehe - verhaeltnis) < 0.0001)
            #expect(mass.breite <= 64 + 0.0001)
            #expect(mass.hoehe <= 56 + 0.0001)
        }
        let quer = VideoKennzeile.bildMass(.quer, breite: 64, hoehe: 56)
        let hoch = VideoKennzeile.bildMass(.hoch, breite: 64, hoehe: 56)
        #expect(quer.breite > quer.hoehe)
        #expect(hoch.breite < hoch.hoehe)
        #expect(quer.breite > hoch.breite)
    }

    @Test("Eine Fläche ohne Größe gibt ein Bild ohne Größe")
    func bildMassLeer() {
        let mass = VideoKennzeile.bildMass(.quer, breite: 0, hoehe: 40)
        #expect(mass.breite == 0)
        #expect(mass.hoehe == 0)
    }

    @Test("Der Vorlesetext nennt Titel, Format, Folge, Bildformat und Stand")
    func vorlesetext() throws {
        let tage = Self.format("60 Days", "D", .violett)
        let video = K.video("Day 13", formatId: tage.id, art: .short, folgeNummer: 13)
        let zeile = VideoKennzeile.von(video: video, zeichen: .online, formate: [tage], videos: [video])
        let text = zeile.vorlesetext
        #expect(text.contains(video.titel))
        #expect(text.contains(tage.name))
        #expect(text.contains(try #require(zeile.folge).text))
        #expect(text.contains(BildformatForm.wort(video.art.bildformat)))
        #expect(text.contains(DrehZeichen.online.wort))
        let ohne = VideoKennzeile.von(video: K.video("Allein"), zeichen: .geplant, formate: [], videos: [])
        #expect(!ohne.vorlesetext.contains("Folge"))
    }
}
