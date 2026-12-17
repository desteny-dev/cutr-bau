import Foundation
import Testing
@testable import DrehKern

/// Auftrag D3: Plattform-Liste, Format-Farben, Verlauf der Zahlen, Titelbild, Kanal-Raster, nächste Folge. Alles erfunden.
/// Erwartete Zahlen kommen aus den Eingaben dieser Tests, nicht aus dem Kopf.
@Suite("Design Runde 4: Plattformen, Verlauf, Titelbild, Kanal")
struct DesignRunde4Tests {
    static let heute = Kalendertag(jahr: 2026, monat: 12, tag: 10)

    // MARK: Plattform-Liste

    @Test("Jede Plattform der Liste hat Namen und Kürzel, alle verschieden")
    func plattformListe() {
        #expect(PlattformArt.allCases.count == 9)
        #expect(Set(PlattformArt.allCases.map(\.name)).count == PlattformArt.allCases.count)
        #expect(Set(PlattformArt.allCases.map(\.kuerzel)).count == PlattformArt.allCases.count)
        for plattform in Plattform.allCases {
            #expect(plattform.art.plattform == plattform)
            #expect(plattform.art.name == plattform.name)
            #expect(plattform.art.kuerzel == plattform.kuerzel)
        }
    }

    @Test("Angeboten wird, was der Kanal verbunden hat oder wo ein Video einen Post hat")
    func angeboten() {
        let kanal = Kanal(
            id: K.kanal, name: "Test", spracheVideos: "en",
            verbindungen: [
                Verbindung(plattform: .instagram, status: .verbunden),
                Verbindung(plattform: .tiktok, status: .getrennt),
            ])
        #expect(PlattformArt.angeboten(kanal: kanal, videos: []) == [.instagram])
        let mitPost = K.video("A", posts: [K.post(.pinterest, "2026-12-01T10:00:00.000Z")])
        #expect(PlattformArt.angeboten(kanal: kanal, videos: [mitPost]) == [.instagram, .pinterest])
        let imKorb = K.video("B", posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")], geloeschtAm: Zeitpunkt(millisekunden: 5))
        #expect(PlattformArt.angeboten(kanal: kanal, videos: [imKorb]) == [.instagram])
        let ohne = Kanal(id: K.kanal, name: "Leer", spracheVideos: "en")
        #expect(PlattformArt.angeboten(kanal: ohne, videos: []).isEmpty)
    }

    // MARK: Format-Farben

    @Test("Die Format-Farben sind eine Reihe, alle mit eigenem Namen im Daten-Format")
    func formatFarben() {
        #expect(FormatFarbe.allCases.count == 7)
        #expect(Set(FormatFarbe.allCases.map(\.rawValue)).count == FormatFarbe.allCases.count)
        #expect(FormatFarbe(rawValue: "tuerkis") == .tuerkis)
        #expect(FormatFarbe(rawValue: "gruen") == .gruen)
        #expect(FormatFarbe(rawValue: "sand") == .sand)
    }

    // MARK: Verlauf

    static func aufrufeTage(_ anzahl: Int, wert: (Int) -> Int) -> [TagesAufrufe] {
        (0..<anzahl).map { TagesAufrufe(tag: heute.plus(tage: $0 - (anzahl - 1)), aufrufe: wert($0)) }
    }

    static func followerTage(_ plattform: Plattform, _ anzahl: Int, start: Int, jeTag: Int) -> PlattformFollower {
        let tage = (0..<anzahl).map { TagesFollower(tag: heute.plus(tage: $0 - (anzahl - 1)), follower: start + $0 * jeTag) }
        return PlattformFollower(plattform: plattform, tage: tage)
    }

    static var zahlen: UebersichtZahlen {
        UebersichtZahlen(
            follower: [FollowerStand(plattform: .youtube, follower: 1000), FollowerStand(plattform: .instagram, follower: 500)],
            tage: aufrufeTage(400) { 100 + $0 },
            plattformTage: [
                PlattformAufrufe(plattform: .youtube, tage: aufrufeTage(400) { 60 + $0 }),
                PlattformAufrufe(plattform: .instagram, tage: aufrufeTage(400) { _ in 40 }),
            ],
            followerTage: [
                followerTage(.youtube, 400, start: 600, jeTag: 1),
                followerTage(.instagram, 400, start: 300, jeTag: 2),
            ])
    }

    @Test("7 und 30 Tage: ein Punkt je Tag, der letzte ist heute")
    func kurzeZeitraeume() {
        for zeitraum in [VerlaufZeitraum.tage7, .tage30] {
            let verlauf = Uebersicht.verlauf(Self.zahlen, auswahl: .gesamt, zeitraum: zeitraum, heute: Self.heute)
            #expect(verlauf.einTagJePunkt)
            #expect(verlauf.punkte.count == zeitraum.tage)
            #expect(verlauf.punkte.last?.bis == Self.heute)
            #expect(verlauf.punkte.last?.von == Self.heute)
        }
    }

    @Test("Die Summe der Punkte ist die Summe der Eingabe im Zeitraum")
    func summeStimmt() {
        let tage = Self.zahlen.tage
        for zeitraum in VerlaufZeitraum.allCases {
            let verlauf = Uebersicht.verlauf(Self.zahlen, auswahl: .gesamt, zeitraum: zeitraum, heute: Self.heute)
            let von = verlauf.punkte.first!.von.tagNummer
            let erwartet = tage.filter { $0.tag.tagNummer >= von }.reduce(0) { $0 + $1.aufrufe }
            let ausPunkten = verlauf.punkte.reduce(0) { $0 + $1.aufrufe }
            #expect(ausPunkten == erwartet)
            #expect(verlauf.punkte.count <= Uebersicht.verlaufPunkte + 1)
            #expect(verlauf.aufrufeSummeText == ZahlenText.genau(ausPunkten))
        }
    }

    @Test("Lange Zeiträume werden gleich große Stücke, das letzte endet heute, die Stücke schließen aneinander an")
    func stuecke() {
        let verlauf = Uebersicht.verlauf(Self.zahlen, auswahl: .gesamt, zeitraum: .jahr, heute: Self.heute)
        #expect(!verlauf.einTagJePunkt)
        #expect(verlauf.punkte.last?.bis == Self.heute)
        for (links, rechts) in zip(verlauf.punkte, verlauf.punkte.dropFirst()) {
            #expect(links.bis.plus(tage: 1) == rechts.von)
        }
        let laengen = Set(verlauf.punkte.map { $0.bis.tagNummer - $0.von.tagNummer })
        #expect(laengen.count == 1)
    }

    @Test("Alles beginnt am ersten Tag mit Zahlen")
    func alles() {
        let verlauf = Uebersicht.verlauf(Self.zahlen, auswahl: .gesamt, zeitraum: .alles, heute: Self.heute)
        let erster = Self.zahlen.tage.map(\.tag.tagNummer).min()!
        #expect(verlauf.punkte.first!.von.tagNummer <= erster)
        #expect(verlauf.punkte.last?.bis == Self.heute)
        let summe = verlauf.punkte.reduce(0) { $0 + $1.aufrufe }
        #expect(summe == Self.zahlen.tage.reduce(0) { $0 + $1.aufrufe })
    }

    @Test("Der höchste Balken hat 1000, die Linie läuft von 0 bis 1000")
    func hoehen() {
        let verlauf = Uebersicht.verlauf(Self.zahlen, auswahl: .gesamt, zeitraum: .tage30, heute: Self.heute)
        #expect(verlauf.punkte.map(\.aufrufePromille).max() == 1000)
        #expect(verlauf.punkte.map(\.followerPromille).max() == 1000)
        #expect(verlauf.punkte.map(\.followerPromille).min() == 0)
        #expect(verlauf.punkte.allSatisfy { (0...1000).contains($0.aufrufePromille) && (0...1000).contains($0.followerPromille) })
    }

    @Test("Eine Plattform nimmt nur ihre Zahlen; ohne Plattform in den Zahlen gilt Gesamt")
    func filter() {
        let gesamt = Uebersicht.verlauf(Self.zahlen, auswahl: .gesamt, zeitraum: .tage7, heute: Self.heute)
        let youtube = Uebersicht.verlauf(Self.zahlen, auswahl: .plattform(.youtube), zeitraum: .tage7, heute: Self.heute)
        let instagram = Uebersicht.verlauf(Self.zahlen, auswahl: .plattform(.instagram), zeitraum: .tage7, heute: Self.heute)
        let youtubeSumme = youtube.punkte.reduce(0) { $0 + $1.aufrufe }
        let instagramSumme = instagram.punkte.reduce(0) { $0 + $1.aufrufe }
        let gesamtSumme = gesamt.punkte.reduce(0) { $0 + $1.aufrufe }
        #expect(youtubeSumme + instagramSumme == gesamtSumme)
        #expect(youtube.followerEndeText != gesamt.followerEndeText)
        let pinterest = Uebersicht.verlauf(Self.zahlen, auswahl: .plattform(.pinterest), zeitraum: .tage7, heute: Self.heute)
        #expect(pinterest.auswahl == .gesamt)
        #expect(pinterest.punkte == gesamt.punkte)
    }

    @Test("Follower: Ende, Zuwachs und Zeile kommen aus den Ständen")
    func followerZuwachs() {
        let verlauf = Uebersicht.verlauf(Self.zahlen, auswahl: .plattform(.youtube), zeitraum: .tage7, heute: Self.heute)
        let reihe = Self.zahlen.followerTage[0].tage
        let ende = reihe.last!.follower
        let vorher = reihe[reihe.count - 8].follower
        #expect(verlauf.hatFollower)
        #expect(verlauf.followerEndeText == ZahlenText.kurz(ende))
        #expect(verlauf.followerZuwachsText == Uebersicht.vorzeichenText(ende - vorher))
        #expect(verlauf.followerZuwachsZeile == Uebersicht.vorzeichenText(ende - vorher) + " in 7 Tagen")
        let alles = Uebersicht.verlauf(Self.zahlen, auswahl: .plattform(.youtube), zeitraum: .alles, heute: Self.heute)
        #expect(alles.followerZuwachsZeile.hasSuffix(" insgesamt"))
    }

    @Test("Ohne Zahlen: leere, aber gültige Leiste")
    func leer() {
        let verlauf = Uebersicht.verlauf(UebersichtZahlen(), auswahl: .gesamt, zeitraum: .tage30, heute: Self.heute)
        #expect(verlauf.punkte.count == 30)
        #expect(!verlauf.hatAufrufe)
        #expect(!verlauf.hatFollower)
        #expect(verlauf.followerEndeText == ZahlenText.fehlt)
        #expect(verlauf.followerZuwachsZeile == ZahlenText.fehlt)
        #expect(verlauf.punkte.allSatisfy { $0.aufrufePromille == 0 })
        let alles = Uebersicht.verlauf(UebersichtZahlen(), auswahl: .gesamt, zeitraum: .alles, heute: Self.heute)
        #expect(alles.punkte.count == Uebersicht.tage)
    }

    @Test("Die Sicht auf Start hat die kleinen Zeilen für die beiden Hälften")
    func sichtZeilen() {
        let sicht = Uebersicht.sicht(Self.zahlen, auswahl: .gesamt, heute: Self.heute)
        #expect(sicht.aufrufeKurzText == ZahlenText.kurz(sicht.woche.summe))
        #expect(sicht.aufrufeZeile == sicht.woche.veraenderungText)
        #expect(sicht.followerZeile == ZahlenText.fehlt)
        let mitZuwachs = UebersichtZahlen(follower: [FollowerStand(plattform: .youtube, follower: 900, zuwachs: 40)])
        let zweite = Uebersicht.sicht(mitZuwachs, auswahl: .gesamt, heute: Self.heute)
        #expect(zweite.followerZeile == zweite.zuwachsText + " in 7 Tagen")
        #expect(zweite.aufrufeZeile == "in 7 Tagen")
    }

    // MARK: Titelbild

    @Test("Titelbild: das zuletzt online gegangene Video, sonst das zuletzt angelegte")
    func titelVideo() {
        let format = Kennung()
        let alt = K.video("alt", formatId: format, posts: [K.post(.youtube, "2026-11-01T10:00:00.000Z")])
        let neu = K.video("neu", formatId: format, posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")])
        let offen = K.video("offen", formatId: format)
        let lagen = [
            VideoLage(video: alt, bildStand: .online),
            VideoLage(video: offen, bildStand: .geplant),
            VideoLage(video: neu, bildStand: .online),
        ]
        #expect(Formate.titelVideo(lagen)?.video.id == neu.id)
        let nurOffen = [VideoLage(video: offen, bildStand: .geplant)]
        #expect(Formate.titelVideo(nurOffen)?.video.id == offen.id)
        #expect(Formate.titelVideo([]) == nil)
        let korb = K.video("korb", formatId: format, geloeschtAm: Zeitpunkt(millisekunden: 9))
        #expect(Formate.titelVideo([VideoLage(video: korb, bildStand: .geplant)]) == nil)
        let kachel = Formate.kachel(formatId: format, name: "F", lagen: lagen)
        #expect(kachel.titelVideoId == neu.id)
        #expect(Formate.kachel(formatId: format, name: "F", lagen: []).titelVideoId == nil)
    }

    // MARK: Nächste Folge

    @Test("Die nächste Folge ist die höchste vergebene plus 1, der Papierkorb zählt mit")
    func naechsteFolge() {
        let format = Kennung()
        #expect(Formate.naechsteFolge(formatId: format, videos: []) == 1)
        let videos = [
            K.video("a", formatId: format, folgeNummer: 3),
            K.video("b", formatId: format, folgeNummer: 7, geloeschtAm: Zeitpunkt(millisekunden: 4)),
            K.video("c", formatId: Kennung(), folgeNummer: 40),
            K.video("d", formatId: nil, folgeNummer: 2),
            K.video("short", formatId: format, art: .short),
        ]
        #expect(Formate.naechsteFolge(formatId: format, videos: videos) == 8)
        #expect(Formate.naechsteFolge(formatId: nil, videos: videos) == 3)
    }

    // MARK: Kanal-Raster

    static func lage(_ video: Video, _ stand: BildStand) -> VideoLage { VideoLage(video: video, bildStand: stand) }

    @Test("Kanal-Raster: Kommendes zuerst (Fernes vorn), dann Online, das neueste zuerst")
    func kanalReihenfolge() {
        let on1 = K.video("on1", posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")])
        let on2 = K.video("on2", posts: [K.post(.youtube, "2026-12-05T10:00:00.000Z")])
        let fertig = K.video("fertig")
        let plan = K.video("plan", termin: "2026-12-20")
        let wartend = K.video("wartend")
        let lauf = PostLauf(
            videoId: wartend.id, plattform: .youtube, zustand: .bereit,
            geplantFuer: K.zeit("2026-12-12T16:00:00.000Z"), geaendertAm: Zeitpunkt(millisekunden: 1))
        let lagen = [
            Self.lage(on1, .online), Self.lage(on2, .online), Self.lage(fertig, .fertig),
            Self.lage(plan, .geplant), Self.lage(wartend, .wartet),
        ]
        let feed = KanalFeed.eintraege(plattform: .youtube, lagen: lagen, laeufe: [lauf], heute: Self.heute, zeitzone: K.utc)
        #expect(feed.map(\.video.titel) == ["plan", "wartend", "fertig", "on2", "on1"])
        #expect(feed.map(\.bildStand) == [.geplant, .wartet, .fertig, .online, .online])
        #expect(feed[2].tag == Self.heute)
        #expect(feed[3].istOnline)
    }

    @Test("Kanal-Raster: nur Videos dieser Plattform; Geplantes ohne Termin und der Papierkorb fehlen")
    func kanalFilter() {
        let nurIG = K.video("ig", art: .short, posts: [K.post(.instagram, "2026-12-01T10:00:00.000Z")])
        let beide = K.video("beide", art: .short, posts: [
            K.post(.youtube, "2026-12-02T10:00:00.000Z"), K.post(.instagram, "2026-12-03T10:00:00.000Z"),
        ])
        let ohneTermin = K.video("ohne")
        let korb = K.video("korb", posts: [K.post(.youtube, "2026-12-04T10:00:00.000Z")], geloeschtAm: Zeitpunkt(millisekunden: 3))
        let lagen = [Self.lage(nurIG, .online), Self.lage(beide, .online), Self.lage(ohneTermin, .geplant), Self.lage(korb, .online)]
        let youtube = KanalFeed.eintraege(plattform: .youtube, lagen: lagen, laeufe: [], heute: Self.heute, zeitzone: K.utc)
        #expect(youtube.map(\.video.titel) == ["beide"])
        let instagram = KanalFeed.eintraege(plattform: .instagram, lagen: lagen, laeufe: [], heute: Self.heute, zeitzone: K.utc)
        #expect(instagram.map(\.video.titel) == ["beide", "ig"])
    }

    @Test("Kanal-Raster: ein fertiges Querformat-Video kommt nicht in das Raster von TikTok, wohl in das von YouTube")
    func kanalBildformat() {
        let quer = K.video("quer", art: .langvideo)
        let hoch = K.video("hoch", art: .short)
        let lagen = [Self.lage(quer, .fertig), Self.lage(hoch, .fertig)]
        let tiktok = KanalFeed.eintraege(plattform: .tiktok, lagen: lagen, laeufe: [], heute: Self.heute, zeitzone: K.utc)
        #expect(tiktok.map(\.video.titel) == ["hoch"])
        let youtube = KanalFeed.eintraege(plattform: .youtube, lagen: lagen, laeufe: [], heute: Self.heute, zeitzone: K.utc)
        #expect(Set(youtube.map(\.video.titel)) == ["quer", "hoch"])
    }

    @Test("Ein abgesagter Post macht aus einem Video nichts Wartendes")
    func kanalAbgesagt() {
        let video = K.video("v")
        let lauf = PostLauf(videoId: video.id, plattform: .youtube, zustand: .abgesagt, geaendertAm: Zeitpunkt(millisekunden: 1))
        let feed = KanalFeed.eintraege(
            plattform: .youtube, lagen: [Self.lage(video, .fertig)], laeufe: [lauf], heute: Self.heute, zeitzone: K.utc)
        #expect(feed.map(\.bildStand) == [.fertig])
    }
}
