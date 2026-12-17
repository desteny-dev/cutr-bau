import Foundation
import Testing
@testable import DrehKern

@Suite("Takt, Verlauf, Ordner und Folge-Farben")
struct TaktTests {
    // MARK: Takt

    @Test("Am Mittwoch, 9.12., zeigt der Takt 60 Days 2/3, Wortlos 1/1, Einzeln 0/1")
    func taktAm9Dezember() throws {
        let day13 = try Day13.laden()
        let zeilen = Takt.zeilen(
            kanal: day13.kanal, formate: day13.formate, videos: day13.alleVideos,
            jetzt: Day13.jetzt, zeitzone: Day13.wien)
        #expect(zeilen.map(\.name) == ["60 Days", "Wortlos", "Einzeln"])
        #expect(zeilen.map(\.text) == ["2 / 3", "1 / 1", "0 / 1"])
        #expect(zeilen.last?.formatId == nil)
    }

    @Test("Die Woche läuft von Montag 00:00 bis Montag 00:00 in Wien")
    func wocheInWien() {
        let (von, bis) = Takt.zeitraum(.woche, um: Day13.jetzt, zeitzone: Day13.wien)
        #expect(von.text == "2026-12-06T23:00:00.000Z")
        #expect(bis.text == "2026-12-13T23:00:00.000Z")
        // Montag kurz nach Mitternacht gehört schon zur neuen Woche.
        let montag = Zeitpunkt(text: "2026-12-06T23:00:00.000Z")!
        #expect(Takt.zeitraum(.woche, um: montag, zeitzone: Day13.wien).von == montag)
        // Sonntag kurz vor Mitternacht noch zur alten.
        let sonntag = Zeitpunkt(text: "2026-12-06T22:59:59.999Z")!
        #expect(Takt.zeitraum(.woche, um: sonntag, zeitzone: Day13.wien).bis == montag)
    }

    @Test("Ein Post in der Nacht auf Montag zählt in Wien schon zur neuen Woche, in UTC noch nicht")
    func zeitzoneEntscheidet() throws {
        let day13 = try Day13.laden()
        // 6.12. 23:30 UTC = Montag, 7.12., 00:30 in Wien; in UTC ist es noch Sonntag.
        var einzeln2 = day13.video("einzeln2")
        einzeln2.posts = [Post(plattform: .youtube, zeit: Zeitpunkt(text: "2026-12-06T23:30:00.000Z")!)]
        let videos = [einzeln2]
        let wien = Takt.zeilen(kanal: day13.kanal, formate: [], videos: videos, jetzt: Day13.jetzt, zeitzone: Day13.wien)
        let utc = Takt.zeilen(kanal: day13.kanal, formate: [], videos: videos, jetzt: Day13.jetzt, zeitzone: Day13.utc)
        #expect(wien.map(\.erledigt) == [1])
        #expect(utc.map(\.erledigt) == [0])
    }

    @Test("Shorts zählen nicht zum Takt")
    func shortsZaehlenNicht() throws {
        let day13 = try Day13.laden()
        let nurShorts = day13.alleVideos.filter { $0.originalId != nil }
        #expect(nurShorts.count == 4)
        let zeilen = Takt.zeilen(
            kanal: day13.kanal, formate: day13.formate, videos: nurShorts,
            jetzt: Day13.jetzt, zeitzone: Day13.wien)
        #expect(zeilen.map(\.erledigt) == [0, 0, 0])
    }

    @Test("Ein Ziel je Monat zählt den Kalendermonat in Wien")
    func zielJeMonat() throws {
        let day13 = try Day13.laden()
        var monatlich = day13.format("W")
        monatlich.taktZiel = TaktZiel(anzahl: 2, zeitraum: .monat)
        let zeilen = Takt.zeilen(
            kanal: day13.kanal, formate: [monatlich], videos: day13.alleVideos,
            jetzt: Day13.jetzt, zeitzone: Day13.wien)
        let zeile = try #require(zeilen.first)
        #expect(zeile.von.text == "2026-11-30T23:00:00.000Z")
        #expect(zeile.bis.text == "2026-12-31T23:00:00.000Z")
        #expect(zeile.text == "1 / 2")
        // Dezember → Januar des nächsten Jahres.
        let silvester = Zeitpunkt(text: "2026-12-31T22:59:59.999Z")!
        #expect(Takt.zeitraum(.monat, um: silvester, zeitzone: Day13.wien).bis.text == "2026-12-31T23:00:00.000Z")
    }

    @Test("Ohne Ziel für Einzeln gibt es keine Zeile Einzeln, fremde Formate zählen nicht")
    func ohneZielEinzeln() throws {
        let day13 = try Day13.laden()
        var kanal = day13.kanal
        kanal.taktEinzeln = nil
        var fremd = day13.format("W")
        fremd.kanalId = Kennung()
        let zeilen = Takt.zeilen(
            kanal: kanal, formate: [day13.format("D"), fremd], videos: day13.alleVideos,
            jetzt: Day13.jetzt, zeitzone: Day13.wien)
        #expect(zeilen.map(\.name) == ["60 Days"])
    }

    // MARK: Verlauf

    @Test("Der Verlauf zeigt alle Videos mit Post, neueste zuerst")
    func verlaufReihenfolge() throws {
        let day13 = try Day13.laden()
        let eintraege = Verlauf.eintraege(videos: day13.alleVideos)
        #expect(eintraege.map { day13.name($0.video) } == [
            "day12_short1", "day12", "wortlos4", "day11_short2", "day11_short1", "day11", "einzeln2",
        ])
    }

    @Test("Gefiltert nach YouTube zählt der erste Post auf YouTube")
    func verlaufYouTube() throws {
        let day13 = try Day13.laden()
        let eintraege = Verlauf.eintraege(videos: day13.alleVideos, plattform: .youtube)
        #expect(eintraege.map { day13.name($0.video) } == ["day12", "wortlos4", "day11_short2", "day11", "einzeln2"])
        let short2 = try #require(eintraege.first { day13.name($0.video) == "day11_short2" })
        #expect(short2.zeit.text == "2026-12-08T16:45:00.000Z")
    }

    @Test("Gefiltert nach Bildformat trennt der Verlauf hoch und quer")
    func verlaufBildformat() throws {
        let day13 = try Day13.laden()
        #expect(Verlauf.eintraege(videos: day13.alleVideos, bildformat: .hoch).count == 3)
        #expect(Verlauf.eintraege(videos: day13.alleVideos, bildformat: .quer).count == 4)
        #expect(Verlauf.eintraege(videos: day13.alleVideos, bildformat: .quadratisch).isEmpty)
    }

    // MARK: Ordner

    @Test("Der Ordner 60 Days steht wie ein Profil: Zukunft oben, dann neueste zuerst")
    func ordner60Days() throws {
        let day13 = try Day13.laden()
        let eintraege = Ordner.eintraege(formatId: day13.format("D").id, videos: day13.alleVideos, zeitzone: Day13.wien)
        #expect(eintraege.map { day13.name($0.video) } == [
            "day14", "day12_short2", "day13", "day12_short1", "day12", "day11_short2", "day11_short1", "day11",
        ])
    }

    @Test("Der Ordner Einzeln enthält die Videos ohne Format")
    func ordnerEinzeln() throws {
        let day13 = try Day13.laden()
        let eintraege = Ordner.eintraege(formatId: nil, videos: day13.alleVideos, zeitzone: Day13.wien)
        #expect(eintraege.map { day13.name($0.video) } == ["einzeln3", "einzeln2"])
        #expect(eintraege.first?.bezugszeit.text == "2026-12-09T11:00:00.000Z")
    }

    @Test("Ein Video mit Shorts zeigt deren Zahl, ein Short zeigt auf sein Original")
    func ordnerVerweise() throws {
        let day13 = try Day13.laden()
        let alle = day13.alleVideos
        #expect(Ordner.verweis(von: day13.video("day11"), videos: alle) == .shorts(2))
        #expect(Ordner.verweis(von: day13.video("day12"), videos: alle) == .shorts(2))
        #expect(Ordner.verweis(von: day13.video("day12_short1"), videos: alle) == .original(day13.video("day12").id))
        #expect(Ordner.verweis(von: day13.video("day13"), videos: alle) == .keiner)
    }

    // MARK: Folge-Farben

    @Test("Day 12 hat Ton 2 und die Plakette D12, seine Shorts auch")
    func plaketteDay12() throws {
        let day13 = try Day13.laden()
        let alle = day13.alleVideos
        for name in ["day12", "day12_short1", "day12_short2"] {
            let plakette = FolgeFarbe.plakette(von: day13.video(name), formate: day13.formate, videos: alle)
            #expect(plakette == Plakette(text: "D12", ton: 2), "\(name)")
        }
        #expect(FolgeFarbe.plakette(von: day13.video("day13"), formate: day13.formate, videos: alle) == Plakette(text: "D13", ton: 3))
        #expect(FolgeFarbe.plakette(von: day13.video("wortlos4"), formate: day13.formate, videos: alle) == Plakette(text: "W4", ton: 4))
    }

    @Test("Nach fünf Folgen wiederholen sich die Töne, Nachbarn sind nie gleich")
    func toeneWiederholen() {
        #expect((1...11).map { FolgeFarbe.ton(folgeNummer: $0) } == [1, 2, 3, 4, 5, 1, 2, 3, 4, 5, 1])
        #expect(FolgeFarbe.ton(folgeNummer: 0) == 5)
        #expect(FolgeFarbe.ton(folgeNummer: -1) == 4)
        for nummer in 1...100 {
            #expect(FolgeFarbe.ton(folgeNummer: nummer) != FolgeFarbe.ton(folgeNummer: nummer + 1))
        }
    }

    @Test("Ein Video ohne Format bekommt E und seine laufende Nummer")
    func kuerzelEinzeln() throws {
        let day13 = try Day13.laden()
        #expect(FolgeFarbe.kuerzel(von: day13.video("einzeln3"), formate: day13.formate, videos: day13.alleVideos) == "E3")
    }

    @Test("Ohne Folge-Nummer gibt es keine Plakette")
    func ohneFolgeNummer() {
        let video = Video(kanalId: Kennung(), titel: "Ohne Nummer", angelegtAm: Zeitpunkt(millisekunden: 0))
        #expect(FolgeFarbe.plakette(von: video, formate: [], videos: [video]) == nil)
    }
}
