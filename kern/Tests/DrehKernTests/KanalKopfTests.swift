import Foundation
import Testing
@testable import DrehKern

/// Auftrag D6, Punkt 5: der Kopf des Tabs Kanal im Stil der Plattform.
@Suite("Kanal-Kopf: Aufbau je Plattform")
struct KanalKopfTests {
    @Test("YouTube ist breit mit Videos quer; Instagram, TikTok und Pinterest sind Profil mit Videos hoch")
    func aufbau() {
        #expect(KanalKopfBau.art(.youtube) == .breit)
        for art in [PlattformArt.instagram, .tiktok, .pinterest] {
            #expect(KanalKopfBau.art(art) == .profil)
            #expect(!KanalKopfBau.videosQuer(art))
        }
        #expect(KanalKopfBau.videosQuer(.youtube))
        // „Gesamt“ (nil) zeigt quer, wie bisher.
        #expect(KanalKopfBau.videosQuer(nil))
    }

    @Test("YouTube nennt zuerst die Abonnenten, dann die Videos; die anderen zuerst die Posts, dann die Follower")
    func zahlen() {
        let youtube = KanalKopfBau.kopf(
            plattform: .youtube, kanalName: "Nathan", kontoName: "destenycut", adresse: nil, followerText: "12k",
            videoAnzahl: 5, bio: nil)
        #expect(youtube.zahlen.map(\.beschriftung) == ["Abonnenten", "Videos"])
        #expect(youtube.zahlen.map(\.wert) == ["12k", "5"])
        let insta = KanalKopfBau.kopf(
            plattform: .instagram, kanalName: "Nathan", kontoName: nil, adresse: nil, followerText: "3,4k",
            videoAnzahl: 1, bio: nil)
        #expect(insta.zahlen.map(\.beschriftung) == ["Post", "Follower"])
        #expect(insta.zahlen.map(\.wert) == ["1", "3,4k"])
        let tiktok = KanalKopfBau.kopf(
            plattform: .tiktok, kanalName: "Nathan", kontoName: nil, adresse: nil, followerText: "–",
            videoAnzahl: 0, bio: nil)
        #expect(tiktok.zahlen.map(\.beschriftung) == ["Videos", "Follower"])
        // Keine Zahl wird geraten: „–“ bleibt „–“.
        #expect(tiktok.zahlen.last?.wert == ZahlenText.fehlt)
    }

    @Test("Handle: mit @, ohne Leerzeichen; ohne Namen keiner")
    func handle() {
        #expect(KanalKopfBau.handle(kontoName: "DESTENY CUT") == "@DESTENYCUT")
        #expect(KanalKopfBau.handle(kontoName: "@destenycut") == "@destenycut")
        #expect(KanalKopfBau.handle(kontoName: "  ") == nil)
        #expect(KanalKopfBau.handle(kontoName: nil) == nil)
    }

    @Test("Link-Text: ohne https, www und Schrägstrich am Ende; nur https-Adressen")
    func linkText() {
        #expect(KanalKopfBau.linkText(adresse: "https://www.youtube.com/@destenycut/") == "youtube.com/@destenycut")
        #expect(KanalKopfBau.linkText(adresse: "https://tiktok.com") == "tiktok.com")
        #expect(KanalKopfBau.linkText(adresse: "http://tiktok.com/@x") == nil)
        #expect(KanalKopfBau.linkText(adresse: nil) == nil)
    }

    @Test("Eine leere Bio zählt als keine; „Gesamt“ hat weder Handle noch Link")
    func bioUndGesamt() {
        let kopf = KanalKopfBau.gesamtKopf(kanalName: "Nathan", followerText: "20k", videoAnzahl: 7, bio: "  \n ")
        #expect(kopf.bio == nil)
        #expect(kopf.handle == nil)
        #expect(kopf.linkText == nil)
        #expect(kopf.art == .profil)
        #expect(kopf.videosQuer)
        let mit = KanalKopfBau.gesamtKopf(kanalName: "Nathan", followerText: "20k", videoAnzahl: 7, bio: " Bauen & Basteln ")
        #expect(mit.bio == "Bauen & Basteln")
    }
}
