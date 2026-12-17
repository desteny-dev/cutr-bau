import Foundation
import Testing
@testable import DrehKern

@Suite("Vorschau unter „Diese Woche“")
struct VorschauTests {
    static let heute = Kalendertag(jahr: 2026, monat: 12, tag: 10)

    @Test("Erst die nächsten, dann die letzten; je Seite höchstens `jeSeite`")
    func reihenfolgeUndGrenze() {
        var videos: [Video] = []
        for stelle in 1...5 {
            videos.append(K.video("neu\(stelle)", posts: [K.post(.youtube, "2026-12-0\(stelle)T10:00:00.000Z")]))
        }
        for stelle in 1...5 {
            videos.append(K.video("offen\(stelle)", termin: "2026-12-1\(stelle)"))
        }
        let vorschau = Vorschau.eintraege(videos: videos, plaene: [], heute: Self.heute)
        let kommen = vorschau.filter(\.kommt)
        let online = vorschau.filter { !$0.kommt }
        #expect(kommen.count == Vorschau.jeSeite)
        #expect(online.count == Vorschau.jeSeite)
        let ersteOnline = vorschau.firstIndex { !$0.kommt } ?? vorschau.count
        #expect(ersteOnline == kommen.count)
        let erwartet = AlsNaechstes.eintraege(videos: videos, plaene: [], heute: Self.heute).prefix(Vorschau.jeSeite).map(\.video.id)
        #expect(kommen.map(\.video.id) == Array(erwartet))
        let erwartetOnline = Verlauf.eintraege(videos: videos).prefix(Vorschau.jeSeite).map(\.video.id)
        #expect(online.map(\.video.id) == Array(erwartetOnline))
    }

    @Test("Der Papierkorb zählt nicht, und ohne Videos ist die Vorschau leer")
    func papierkorbUndLeer() {
        #expect(Vorschau.eintraege(videos: [], plaene: [], heute: Self.heute).isEmpty)
        let korb = K.video("korb", posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")], geloeschtAm: Zeitpunkt(millisekunden: 3))
        #expect(Vorschau.eintraege(videos: [korb], plaene: [], heute: Self.heute).isEmpty)
    }

    @Test("Der Plattform-Filter gilt für die letzten Videos")
    func plattform() {
        let yt = K.video("yt", posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")])
        let ig = K.video("ig", art: .short, posts: [K.post(.instagram, "2026-12-02T10:00:00.000Z")])
        let nurIG = Vorschau.eintraege(videos: [yt, ig], plaene: [], heute: Self.heute, plattform: .instagram)
        #expect(nurIG.filter { !$0.kommt }.map(\.video.titel) == ["ig"])
    }

    @Test("Online-Videos tragen ihre Zeit, kommende ihren Termin-Text aus dem Kern")
    func zeitUndTermin() {
        let online = K.video("alt", posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")])
        let offen = K.video("offen", termin: "2026-12-11")
        let vorschau = Vorschau.eintraege(videos: [online, offen], plaene: [], heute: Self.heute)
        let kommt = vorschau.first { $0.kommt }
        let da = vorschau.first { !$0.kommt }
        let erwartetZeit = Verlauf.eintraege(videos: [online]).first?.zeit
        let erwartetText = AlsNaechstes.eintraege(videos: [online, offen], plaene: [], heute: Self.heute).first?.terminText
        #expect(da?.zeit == erwartetZeit)
        #expect(da?.terminText == nil)
        #expect(kommt?.zeit == nil)
        #expect(kommt?.terminText == erwartetText)
    }
}
