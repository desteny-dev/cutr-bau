import Foundation
import Testing
@testable import DrehKern

// Kein Test liest die Uhr: „heute“ wird immer hineingegeben.

@Suite("Kalender: das Beispiel aus dem Auftrag (heute Do 10.12.2026)")
struct KalenderBeispielTests {
    @Test("Day 11 steht Montag mit YT und Mittwoch mit IG, beide als volle Kachel")
    func day11ZweiTage() throws {
        let b = try KalenderBeispiel.laden()
        let woche = b.kalender().woche(mit: KalenderBeispiel.heute)
        let day11 = b.video("day11")
        #expect(woche.tage[0].tag == K.tag("2026-12-07"))
        let montag = try #require(woche.tage[0].kacheln.first { $0.video.id == day11.id })
        let mittwoch = try #require(woche.tage[2].kacheln.first { $0.video.id == day11.id })
        #expect(montag.plattformBuchstaben == ["YT"])
        #expect(mittwoch.plattformBuchstaben == ["IG"])
        for kachel in [montag, mittwoch] {
            #expect(kachel.stand == .online)
            #expect(kachel.art == .langvideo)
            #expect(kachel.formatFarbe == .violett)
            #expect(kachel.folge == Plakette(text: "D11", ton: 1))
            #expect(kachel.kurztitel == "D11")
        }
        // Dienstag: nur der Short von Day 11, nicht Day 11 selbst.
        #expect(woche.tage[1].kacheln.map { b.name($0.video) } == ["day11_short1"])
        #expect(Kalender.tage(von: day11) == [K.tag("2026-12-07"), K.tag("2026-12-09")])
    }

    @Test("Day 13 steht mit Termin Freitag und ohne Post gestrichelt da, Kurztitel D13")
    func day13Termin() throws {
        let b = try KalenderBeispiel.laden()
        let freitag = b.kalender().woche(mit: KalenderBeispiel.heute).tage[4]
        #expect(freitag.tag == K.tag("2026-12-11"))
        #expect(freitag.kacheln.count == 1)
        let kachel = try #require(freitag.kacheln.first)
        #expect(b.name(kachel.video) == "day13")
        #expect(kachel.stand == .geplant)
        #expect(kachel.kurztitel == "D13")
        #expect(kachel.plattformen.isEmpty)
        #expect(kachel.ersterPostDesTags == nil)
    }

    @Test("Samstag ist leer: Eingang „＋ Video für diesen Tag“ mit Vorgabe 12.12.2026")
    func samstagLeer() throws {
        let b = try KalenderBeispiel.laden()
        let kalender = b.kalender()
        let samstag = kalender.woche(mit: KalenderBeispiel.heute).tage[5]
        #expect(samstag.tag == K.tag("2026-12-12"))
        #expect(samstag.kacheln.isEmpty)
        #expect(kalender.liste(am: K.tag("2026-12-12")) == .neuesVideo(termin: K.tag("2026-12-12")))
        #expect(KalenderText.neuesVideo == "＋ Video für diesen Tag")
    }

    @Test("„How to pour a bronze ring“ ohne Kurztitel zeigt „pour“")
    func bronzeRing() throws {
        let b = try KalenderBeispiel.laden()
        #expect(b.kurztitel("einzeln_ring") == "pour")
        let kachel = try #require(b.kalender().kacheln(am: K.tag("2026-12-16")).first)
        #expect(kachel.kurztitel == "pour")
        #expect(kachel.formatFarbe == nil)
        #expect(kachel.folge == nil)
    }

    @Test("Kopf, heute und Vergangenheit der Woche 50")
    func wocheFuenfzig() throws {
        let woche = try KalenderBeispiel.laden().kalender().dieseWoche
        #expect(woche.kopf == "KW 50 · 7.–13. Dez.")
        #expect(woche.kalenderwoche == 50)
        #expect(woche.jahrDerWoche == 2026)
        #expect(woche.tage.count == 7)
        #expect(woche.tage.map(\.istHeute) == [false, false, false, true, false, false, false])
        #expect(woche.tage.map(\.inVergangenheit) == [true, true, true, false, false, false, false])
        #expect(woche.tage.map(\.wochentag) == ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"])
        #expect(woche.tage.map(\.zahl) == ["7", "8", "9", "10", "11", "12", "13"])
        #expect(woche.tage.allSatisfy { !$0.gehoertZuAnderemMonat })
        // Heute: Day 12 ist übergeben, noch ohne Post → Im Schnitt.
        #expect(woche.tage[3].kacheln.map(\.stand) == [.imSchnitt])
    }

    @Test("Mehr als 3 Videos an einem Tag: 3 Kacheln und „+2“, Langvideo vor Short vor Bild")
    func mehrAlsDrei() throws {
        let b = try KalenderBeispiel.laden()
        let montag = b.kalender().woche(mit: K.tag("2026-12-14")).tage[0]
        #expect(montag.kacheln.map { b.name($0.video) } == ["day14", "wortlos3", "day13_short1", "einzeln_regal", "fotos3"])
        #expect(montag.sichtbareKacheln.map { b.name($0.video) } == ["day14", "wortlos3", "day13_short1"])
        #expect(montag.mehrAlsDrei)
        #expect(montag.weitere == 2)
        #expect(montag.weitereText == "+2")
        // Ein Short trägt Kürzel und Folge-Ton seines Originals.
        #expect(montag.kacheln[2].kurztitel == "D13")
        #expect(montag.kacheln[2].folge == Plakette(text: "D13", ton: 3))
        let dienstag = b.kalender().woche(mit: K.tag("2026-12-14")).tage[1]
        #expect(!dienstag.mehrAlsDrei)
        #expect(dienstag.weitere == 0)
        #expect(dienstag.weitereText == nil)
    }

    @Test("Video im Papierkorb und Video ohne Tag stehen nirgends")
    func papierkorbUndOhneTag() throws {
        let b = try KalenderBeispiel.laden()
        #expect(Kalender.tage(von: b.video("papierkorb")).isEmpty)
        #expect(Kalender.tage(von: b.video("einzeln_idee")).isEmpty)
        let kalender = b.kalender()
        var alle: [Kachel] = []
        var tag = K.tag("2026-11-23")
        while tag <= K.tag("2027-01-03") {
            alle += kalender.kacheln(am: tag)
            tag = tag.plus(tage: 1)
        }
        let namen = Set(alle.map { b.name($0.video) })
        #expect(!namen.contains("papierkorb"))
        #expect(!namen.contains("einzeln_idee"))
        // 23 Videos mit Tag, Day 11 an zwei Tagen.
        #expect(namen.count == 23)
        #expect(alle.count == 24)
    }

    @Test("Ein Video mit Post steht nicht mehr an seinem Termin")
    func postVorTermin() throws {
        let b = try KalenderBeispiel.laden()
        let kalender = b.kalender()
        #expect(kalender.kacheln(am: K.tag("2026-11-29")).isEmpty)
        #expect(kalender.kacheln(am: K.tag("2026-11-30")).map { b.name($0.video) } == ["day10"])
        #expect(Kalender.tage(von: b.video("day10")) == [K.tag("2026-11-30")])
    }

    @Test("Plattform-Buchstaben aller Posts eines Tags, nach Zeit")
    func plattformBuchstaben() throws {
        let b = try KalenderBeispiel.laden()
        let kachel = try #require(b.kalender().kacheln(am: K.tag("2026-12-04")).first)
        #expect(kachel.plattformBuchstaben == ["IG", "PI"])
        #expect(kachel.art == .bild)
        #expect(kachel.formatFarbe == .grau)
        #expect(kachel.kurztitel == "Ring")
        #expect(kachel.ersterPostDesTags == K.zeit("2026-12-04T09:00:00.000Z"))
        #expect(Plattform.allCases.map(\.kuerzel) == ["YT", "IG", "TT", "PI"])
    }

    @Test("Die Beispiel-Videos überstehen Lesen und Schreiben unverändert (mit Kurztitel)")
    func rundlauf() throws {
        var mitKurztitel = 0
        for datei in try KalenderBeispiel.dateien("video") {
            let original = try Data(contentsOf: datei)
            let video = try Kodierung.lesen(Video.self, aus: original)
            if video.kurztitel != nil { mitKurztitel += 1 }
            let neu = try Kodierung.schreiben(video)
            #expect(try Beispiele.kanonisch(original) == Beispiele.kanonisch(neu), "\(datei.lastPathComponent)")
        }
        #expect(mitKurztitel == 3)
        let ohne = try Kodierung.schreiben(K.video("Ohne"))
        #expect(!String(decoding: ohne, as: UTF8.self).contains("kurztitel"))
        let mit = try Kodierung.schreiben(K.video("Mit", kurztitel: "Guss"))
        #expect(String(decoding: mit, as: UTF8.self).contains("\"kurztitel\" : \"Guss\""))
    }
}

@Suite("Kalender: Tage, Woche, Zeitumstellung")
struct KalenderWocheTests {
    @Test("Woche über den Jahreswechsel 2026/27 ist KW 53")
    func jahreswechsel() throws {
        let b = try KalenderBeispiel.laden()
        let woche = b.kalender().woche(mit: K.tag("2026-12-31"))
        #expect(woche.kopf == "KW 53 · 28. Dez. – 3. Jan.")
        #expect(woche.kalenderwoche == 53)
        #expect(woche.jahrDerWoche == 2026)
        #expect(woche.tage.map(\.tag.text) == [
            "2026-12-28", "2026-12-29", "2026-12-30", "2026-12-31", "2027-01-01", "2027-01-02", "2027-01-03",
        ])
        #expect(woche.tage[0].kacheln.map { b.name($0.video) } == ["day17"])
        #expect(woche.tage[5].kacheln.map { b.name($0.video) } == ["day18"])
        // Die Woche danach ist KW 1 von 2027.
        let danach = b.kalender().woche(mit: Kalender.blaettern(.woche, von: K.tag("2026-12-31"), um: 1))
        #expect(danach.kopf == "KW 1 · 4.–10. Jan.")
        #expect(danach.jahrDerWoche == 2027)
    }

    @Test("Kalenderwoche nach ISO 8601", arguments: [
        ("2026-12-10", 50, 2026),
        ("2027-01-03", 53, 2026),
        ("2027-01-04", 1, 2027),
        ("2026-01-01", 1, 2026),
        ("2025-12-29", 1, 2026),
        ("2021-01-03", 53, 2020),
        ("2024-12-30", 1, 2025),
    ])
    func kalenderwoche(text: String, woche: Int, jahr: Int) {
        let kw = K.tag(text).kalenderwoche
        #expect(kw.woche == woche)
        #expect(kw.jahr == jahr)
    }

    @Test("Woche mit Zeitumstellung im März: 7 Tage, keiner doppelt oder fehlend")
    func zeitumstellungMaerz() {
        let kalender = Kalender(videos: [], formate: [], heute: K.tag("2026-03-01"), zeitzone: K.wien)
        let woche = kalender.woche(mit: K.tag("2026-03-29"))
        #expect(woche.tage.map(\.tag.text) == [
            "2026-03-23", "2026-03-24", "2026-03-25", "2026-03-26", "2026-03-27", "2026-03-28", "2026-03-29",
        ])
        #expect(Set(woche.tage.map(\.tag)).count == 7)
        // Der Umstellungstag hat in Wien nur 23 Stunden.
        let sonntag = K.tag("2026-03-29").beginn(in: K.wien)
        let montag = K.tag("2026-03-30").beginn(in: K.wien)
        #expect(montag.millisekunden - sonntag.millisekunden == 23 * 3_600_000)
        let naechste = kalender.woche(mit: Kalender.blaettern(.woche, von: K.tag("2026-03-29"), um: 1))
        #expect(naechste.montag == K.tag("2026-03-30"))
        #expect(naechste.kopf == "KW 14 · 30. März – 5. Apr.")
    }

    @Test("Woche mit Zeitumstellung im Oktober: 7 Tage, keiner doppelt oder fehlend")
    func zeitumstellungOktober() {
        let kalender = Kalender(videos: [], formate: [], heute: K.tag("2026-10-01"), zeitzone: K.wien)
        let woche = kalender.woche(mit: K.tag("2026-10-25"))
        #expect(woche.tage.map(\.tag.text) == [
            "2026-10-19", "2026-10-20", "2026-10-21", "2026-10-22", "2026-10-23", "2026-10-24", "2026-10-25",
        ])
        #expect(woche.kopf == "KW 43 · 19.–25. Okt.")
        // Der Umstellungstag hat in Wien 25 Stunden.
        let sonntag = K.tag("2026-10-25").beginn(in: K.wien)
        let montag = K.tag("2026-10-26").beginn(in: K.wien)
        #expect(montag.millisekunden - sonntag.millisekunden == 25 * 3_600_000)
    }

    @Test("Posts an den Umstellungstagen: 23:30 Wiener Zeit derselbe Tag, 00:10 der nächste")
    func postsAnUmstellungstagen() {
        let videos = [
            // 29.3.2026 gilt abends Sommerzeit (UTC+2): 23:30 = 21:30Z, 00:10 am 30.3. = 22:10Z.
            K.video("Spät im März", posts: [K.post(.youtube, "2026-03-29T21:30:00.000Z")]),
            K.video("Nachts im März", posts: [K.post(.youtube, "2026-03-29T22:10:00.000Z")]),
            // 25.10.2026 gilt abends Winterzeit (UTC+1): 23:30 = 22:30Z, 00:10 am 26.10. = 23:10Z.
            K.video("Spät im Oktober", posts: [K.post(.youtube, "2026-10-25T22:30:00.000Z")]),
            K.video("Nachts im Oktober", posts: [K.post(.youtube, "2026-10-25T23:10:00.000Z")]),
        ]
        let kalender = Kalender(videos: videos, formate: [], heute: K.tag("2026-12-10"), zeitzone: K.wien)
        #expect(kalender.kacheln(am: K.tag("2026-03-29")).map(\.video.titel) == ["Spät im März"])
        #expect(kalender.kacheln(am: K.tag("2026-03-30")).map(\.video.titel) == ["Nachts im März"])
        #expect(kalender.kacheln(am: K.tag("2026-10-25")).map(\.video.titel) == ["Spät im Oktober"])
        #expect(kalender.kacheln(am: K.tag("2026-10-26")).map(\.video.titel) == ["Nachts im Oktober"])
    }

    @Test("Post um 23:30 Wiener Zeit zählt zum selben Tag, um 00:10 zum nächsten")
    func mitternacht() {
        let spaet = K.video("Spät", posts: [K.post(.instagram, "2026-12-10T22:30:00.000Z")])
        let nachts = K.video("Nachts", posts: [K.post(.instagram, "2026-12-10T23:10:00.000Z")])
        #expect(Kalender.tage(von: spaet) == [K.tag("2026-12-10")])
        #expect(Kalender.tage(von: nachts) == [K.tag("2026-12-11")])
        // Mit UTC als Zeitzone wäre 23:10Z noch der 10.: Die Zeitzone zählt.
        #expect(Kalender.tage(von: nachts, zeitzone: K.utc) == [K.tag("2026-12-10")])
        let woche = Kalender(videos: [spaet, nachts], formate: [], heute: K.tag("2026-12-10")).dieseWoche
        #expect(woche.tage[3].kacheln.map(\.video.titel) == ["Spät"])
        #expect(woche.tage[4].kacheln.map(\.video.titel) == ["Nachts"])
    }

    @Test("Zwei Posts am selben Tag: eine Kachel mit beiden Buchstaben")
    func zweiPostsEinTag() {
        let video = K.video("Doppelt", posts: [
            K.post(.tiktok, "2026-12-10T16:00:00.000Z"),
            K.post(.youtube, "2026-12-10T08:00:00.000Z"),
            K.post(.tiktok, "2026-12-10T18:00:00.000Z"),
        ])
        let kacheln = Kalender(videos: [video], formate: [], heute: K.tag("2026-12-10")).kacheln(am: K.tag("2026-12-10"))
        #expect(kacheln.count == 1)
        #expect(kacheln.first?.plattformBuchstaben == ["YT", "TT"])
        #expect(kacheln.first?.ersterPostDesTags == K.zeit("2026-12-10T08:00:00.000Z"))
    }

    @Test("Reihenfolge: Langvideo vor Short vor Bild, dann frühester Post, dann Titel; nur Termin zuletzt")
    func reihenfolge() {
        let tag = "2026-12-15"
        let videos = [
            K.video("Bild früh", art: .bild, posts: [K.post(.instagram, "\(tag)T06:00:00.000Z")]),
            K.video("Short früh", art: .short, posts: [K.post(.tiktok, "\(tag)T07:00:00.000Z")]),
            K.video("Lang nur Termin", termin: tag),
            K.video("Lang Beta", posts: [K.post(.youtube, "\(tag)T12:00:00.000Z")]),
            K.video("Lang Alpha", posts: [K.post(.youtube, "\(tag)T12:00:00.000Z")]),
            K.video("Lang Zulu früh", posts: [K.post(.youtube, "\(tag)T09:00:00.000Z")]),
        ]
        let kalender = Kalender(videos: videos, formate: [], heute: K.tag("2026-12-10"))
        #expect(kalender.kacheln(am: K.tag(tag)).map(\.video.titel) == [
            "Lang Zulu früh", "Lang Alpha", "Lang Beta", "Lang nur Termin", "Short früh", "Bild früh",
        ])
    }

    @Test("Ein Video im Papierkorb steht nie im Kalender, auch mit Post")
    func papierkorbMitPost() {
        let geloescht = K.video(
            "Weg", termin: "2026-12-10", posts: [K.post(.youtube, "2026-12-09T10:00:00.000Z")],
            geloeschtAm: K.zeit("2026-12-09T12:00:00.000Z"))
        #expect(Kalender.tage(von: geloescht).isEmpty)
        let kalender = Kalender(videos: [geloescht], formate: [], heute: K.tag("2026-12-10"))
        #expect(kalender.kacheln(am: K.tag("2026-12-09")).isEmpty)
        #expect(kalender.kacheln(am: K.tag("2026-12-10")).isEmpty)
        #expect(kalender.jahr(mit: K.tag("2026-12-10")).monate[11].kaestchen[8].anzahl == 0)
    }

    @Test("Der Stand der Kachel kommt aus Stand.von mit Plan und Takes")
    func standMitPlan() {
        let video = K.video("Mit Plan", termin: "2026-12-12")
        let teil = Teil(titel: "Intro", art: .sprechen, text: ["Hallo"])
        let plan = Plan(videoId: video.id, abschnitte: [Abschnitt(titel: "A", farbe: 1, zielDauerMs: 10_000, teile: [teil])])
        let ohneTake = Kalender(videos: [video], formate: [], heute: K.tag("2026-12-10"), plaene: [plan])
        #expect(ohneTake.kacheln(am: K.tag("2026-12-12")).first?.stand == .geplant)
        let gedreht = Kalender(
            videos: [video], formate: [], heute: K.tag("2026-12-10"), plaene: [plan], teileMitBrauchbaremTake: [teil.id])
        #expect(gedreht.kacheln(am: K.tag("2026-12-12")).first?.stand == .imSchnitt)
    }
}

@Suite("Kalender: Liste eines Tags")
struct KalenderListeTests {
    @Test("Die Liste hat dieselben Zeilen wie der Ordner")
    func zeilenWieOrdner() throws {
        let b = try KalenderBeispiel.laden()
        let kalender = b.kalender()
        guard case .eintraege(let montag) = kalender.liste(am: K.tag("2026-12-07")) else {
            Issue.record("Montag sollte Zeilen haben")
            return
        }
        #expect(montag.map { b.name($0.video) } == ["day11"])
        #expect(montag.first?.verweis == .shorts(1))
        #expect(montag.first?.bezugszeit == Ordner.bezugszeit(von: b.video("day11")))
        guard case .eintraege(let dienstag) = kalender.liste(am: K.tag("2026-12-08")) else {
            Issue.record("Dienstag sollte Zeilen haben")
            return
        }
        #expect(dienstag.first?.verweis == .original(b.video("day11").id))
        guard case .eintraege(let vierzehnter) = kalender.liste(am: K.tag("2026-12-14")) else {
            Issue.record("14.12. sollte Zeilen haben")
            return
        }
        // Alle 5 Videos, in der Reihenfolge der Kacheln.
        #expect(vierzehnter.map { b.name($0.video) } == ["day14", "wortlos3", "day13_short1", "einzeln_regal", "fotos3"])
    }

    @Test("Leerer Tag in der Vergangenheit: „Nichts an diesem Tag“; heute leer: Eingang mit heute als Termin")
    func leereTage() throws {
        let b = try KalenderBeispiel.laden()
        #expect(b.kalender().liste(am: K.tag("2026-12-06")) == .nichts)
        #expect(KalenderText.nichts == "Nichts an diesem Tag")
        let leer = Kalender(videos: [], formate: [], heute: K.tag("2026-12-10"))
        #expect(leer.liste(am: K.tag("2026-12-10")) == .neuesVideo(termin: K.tag("2026-12-10")))
        #expect(leer.liste(am: K.tag("2026-12-09")) == .nichts)
        #expect(leer.liste(am: K.tag("2027-03-01")) == .neuesVideo(termin: K.tag("2027-03-01")))
    }
}

@Suite("Kalender: Monat und Jahr")
struct KalenderMonatJahrTests {
    let leer = Kalender(videos: [], formate: [], heute: K.tag("2026-12-10"))

    @Test("Dezember 2026 hat 5 Wochen; Tage anderer Monate sind gekennzeichnet")
    func dezember() throws {
        let b = try KalenderBeispiel.laden()
        let monat = b.kalender().monat(mit: K.tag("2026-12-10"))
        #expect(monat.kopf == "Dezember 2026")
        #expect(monat.wochen.count == 5)
        #expect(monat.wochen.first?.montag == K.tag("2026-11-30"))
        #expect(monat.wochen.last?.sonntag == K.tag("2027-01-03"))
        let tage = monat.wochen.flatMap(\.tage)
        #expect(tage.count == 35)
        #expect(tage.filter { !$0.gehoertZuAnderemMonat }.count == 31)
        #expect(tage[0].gehoertZuAnderemMonat)
        #expect(!tage[1].gehoertZuAnderemMonat)
        #expect(tage[34].gehoertZuAnderemMonat)
        // Kacheln wie in der Woche, auch an Tagen anderer Monate.
        #expect(tage[0].kacheln.map { b.name($0.video) } == ["day10"])
        #expect(tage[14].kacheln.count == 5)
        #expect(tage[14].weitereText == "+2")
        #expect(tage.filter(\.istHeute).map(\.tag) == [K.tag("2026-12-10")])
    }

    @Test("Monat mit 4 Wochen: Februar 2027")
    func vierWochen() {
        let monat = leer.monat(mit: K.tag("2027-02-14"))
        #expect(monat.kopf == "Februar 2027")
        #expect(monat.wochen.count == 4)
        #expect(monat.wochen.first?.montag == K.tag("2027-02-01"))
        #expect(monat.wochen.last?.sonntag == K.tag("2027-02-28"))
        #expect(monat.wochen.flatMap(\.tage).allSatisfy { !$0.gehoertZuAnderemMonat })
    }

    @Test("Monat mit 6 Wochen: November 2026")
    func sechsWochen() {
        let monat = leer.monat(mit: K.tag("2026-11-01"))
        #expect(monat.kopf == "November 2026")
        #expect(monat.wochen.count == 6)
        #expect(monat.wochen.first?.montag == K.tag("2026-10-26"))
        #expect(monat.wochen.last?.sonntag == K.tag("2026-12-06"))
        #expect(monat.wochen.flatMap(\.tage).filter { !$0.gehoertZuAnderemMonat }.count == 30)
    }

    @Test("Februar im Schaltjahr 2028: 29 Tage, 5 Wochen")
    func schaltjahr() {
        let monat = leer.monat(mit: K.tag("2028-02-29"))
        #expect(monat.kopf == "Februar 2028")
        #expect(monat.wochen.count == 5)
        #expect(monat.wochen.first?.montag == K.tag("2028-01-31"))
        #expect(monat.wochen.last?.sonntag == K.tag("2028-03-05"))
        let imFebruar = monat.wochen.flatMap(\.tage).filter { !$0.gehoertZuAnderemMonat }
        #expect(imFebruar.count == 29)
        #expect(imFebruar.last?.tag == K.tag("2028-02-29"))
        let jahr = leer.jahr(mit: K.tag("2028-06-01"))
        #expect(jahr.monate[1].kaestchen.count == 29)
        #expect(jahr.monate[1].ersterWochentag == 1)
        let tageSchaltjahr: Int = jahr.monate.map(\.kaestchen.count).reduce(0, +)
        #expect(tageSchaltjahr == 366)
        let tageNormal: Int = leer.jahr(mit: K.tag("2026-06-01")).monate.map(\.kaestchen.count).reduce(0, +)
        #expect(tageNormal == 365)
    }

    @Test("Jahr: 12 Monate, je Tag Farbe und Stand des wichtigsten Videos und die Zahl; leere Tage ohne Farbe")
    func jahr() throws {
        let b = try KalenderBeispiel.laden()
        let jahr = b.kalender().jahr(mit: K.tag("2026-12-10"))
        #expect(jahr.kopf == "2026")
        #expect(jahr.monate.count == 12)
        #expect(jahr.monate.map(\.name).first == "Januar")
        let dezember = jahr.monate[11]
        #expect(dezember.name == "Dezember")
        #expect(dezember.kurzname == "Dez.")
        #expect(dezember.ersterWochentag == 1)
        #expect(dezember.kaestchen.count == 31)
        let k = { (tag: Int) in dezember.kaestchen[tag - 1] }
        #expect(k(7).anzahl == 1)
        #expect(k(7).formatFarbe == .violett)
        #expect(k(7).stand == .online)
        #expect(k(4).formatFarbe == .grau)
        #expect(k(14).anzahl == 5)
        #expect(k(14).formatFarbe == .violett)
        #expect(k(14).stand == .geplant)
        #expect(k(10).istHeute)
        #expect(k(10).stand == .imSchnitt)
        #expect(k(9).inVergangenheit)
        // Leerer Tag und Video ohne Format.
        #expect(k(12).istLeer)
        #expect(k(12).formatFarbe == nil)
        #expect(k(12).stand == nil)
        #expect(k(16).anzahl == 1)
        #expect(k(16).formatFarbe == nil)
        #expect(k(16).stand == .geplant)
        // Alle Videos mit Tag in 2026 (Day 18 liegt im Jahr 2027).
        let anzahl2026: Int = jahr.monate.flatMap(\.kaestchen).map(\.anzahl).reduce(0, +)
        #expect(anzahl2026 == 23)
        #expect(jahr.monate[0].kaestchen.allSatisfy { $0.istLeer })
    }

    @Test("Wichtigstes Video im Jahr: Langvideo vor Short vor Bild, bei Gleichstand der frühere Post")
    func wichtigstes() {
        let formatA = Format(
            kanalId: K.kanal, name: "A", farbe: .violett, kuerzel: "A",
            taktZiel: TaktZiel(anzahl: 1, zeitraum: .woche), vorlage: Vorlage(bildformat: .quer, zielLaengeMs: 1))
        let formatB = Format(
            kanalId: K.kanal, name: "B", farbe: .blau, kuerzel: "B",
            taktZiel: TaktZiel(anzahl: 1, zeitraum: .woche), vorlage: Vorlage(bildformat: .quer, zielLaengeMs: 1))
        let formatC = Format(
            kanalId: K.kanal, name: "C", farbe: .pink, kuerzel: "C",
            taktZiel: TaktZiel(anzahl: 1, zeitraum: .woche), vorlage: Vorlage(bildformat: .hoch, zielLaengeMs: 1))
        let videos = [
            // 1.6.: Short früher, Langvideo später → das Langvideo zählt.
            K.video("Short", formatId: formatC.id, art: .short, posts: [K.post(.tiktok, "2026-06-01T06:00:00.000Z")]),
            K.video("Lang", formatId: formatB.id, termin: "2026-06-01"),
            // 2.6.: zwei Langvideos → das mit dem früheren Post.
            K.video("Spät", formatId: formatA.id, posts: [K.post(.youtube, "2026-06-02T15:00:00.000Z")]),
            K.video("Früh", formatId: formatB.id, posts: [K.post(.youtube, "2026-06-02T08:00:00.000Z")]),
        ]
        let juni = Kalender(videos: videos, formate: [formatA, formatB, formatC], heute: K.tag("2026-12-10"))
            .jahr(mit: K.tag("2026-06-01")).monate[5]
        #expect(juni.kaestchen[0].anzahl == 2)
        #expect(juni.kaestchen[0].formatFarbe == .blau)
        #expect(juni.kaestchen[0].stand == .geplant)
        #expect(juni.kaestchen[1].anzahl == 2)
        #expect(juni.kaestchen[1].formatFarbe == .blau)
        #expect(juni.kaestchen[1].stand == .online)
    }
}

@Suite("Kalender: Blättern")
struct KalenderBlaetternTests {
    @Test("Vorige und nächste Woche, Monat, Jahr")
    func blaettern() {
        let heute = K.tag("2026-12-10")
        #expect(Kalender.blaettern(.woche, von: heute, um: 1) == K.tag("2026-12-17"))
        #expect(Kalender.blaettern(.woche, von: heute, um: -1) == K.tag("2026-12-03"))
        #expect(Kalender.blaettern(.monat, von: heute, um: 1) == K.tag("2027-01-10"))
        #expect(Kalender.blaettern(.monat, von: heute, um: -12) == K.tag("2025-12-10"))
        #expect(Kalender.blaettern(.monat, von: K.tag("2027-01-31"), um: 1) == K.tag("2027-02-28"))
        #expect(Kalender.blaettern(.monat, von: K.tag("2026-12-31"), um: 2) == K.tag("2027-02-28"))
        #expect(Kalender.blaettern(.monat, von: K.tag("2027-01-15"), um: -1) == K.tag("2026-12-15"))
        #expect(Kalender.blaettern(.jahr, von: heute, um: 1) == K.tag("2027-12-10"))
        #expect(Kalender.blaettern(.jahr, von: K.tag("2028-02-29"), um: 1) == K.tag("2029-02-28"))
        #expect(Kalender.blaettern(.jahr, von: K.tag("2028-02-29"), um: -1) == K.tag("2027-02-28"))
        let kalender = Kalender(videos: [], formate: [], heute: heute)
        #expect(kalender.monat(mit: Kalender.blaettern(.monat, von: heute, um: -1)).kopf == "November 2026")
        #expect(kalender.jahr(mit: Kalender.blaettern(.jahr, von: heute, um: 1)).kopf == "2027")
    }

    @Test("„Heute“ und Wahl eines Tags im Monat oder Jahr liefern die Woche dieses Tags")
    func tagWaehlen() {
        let kalender = Kalender(videos: [], formate: [], heute: K.tag("2026-12-10"))
        #expect(kalender.dieseWoche == kalender.woche(mit: kalender.heute))
        #expect(kalender.dieseWoche.montag == K.tag("2026-12-07"))
        let gewaehlt = kalender.monat(mit: K.tag("2027-01-01")).wochen[2].tage[4].tag
        #expect(gewaehlt == K.tag("2027-01-15"))
        let woche = kalender.woche(mit: gewaehlt)
        #expect(woche.montag == K.tag("2027-01-11"))
        #expect(woche.tage.contains { $0.tag == gewaehlt })
        let ausJahr = kalender.jahr(mit: K.tag("2026-01-01")).monate[2].kaestchen[28].tag
        #expect(ausJahr == K.tag("2026-03-29"))
        #expect(kalender.woche(mit: ausJahr).kopf == "KW 13 · 23.–29. März")
    }
}

@Suite("Kurztitel")
struct KurztitelTests {
    @Test("Gesetzter gültiger Kurztitel geht vor dem Folge-Kürzel")
    func gesetzt() throws {
        let b = try KalenderBeispiel.laden()
        #expect(b.kurztitel("day09") == "Gips")
        #expect(b.kurztitel("day15") == "Patina")
        #expect(Kurztitel.anzeige(von: K.video("Langer Titel hier", kurztitel: "Löffel"), formate: [], videos: []) == "Löffel")
    }

    @Test("Ohne Kurztitel: das Folge-Kürzel, auch für Shorts und Einzeln")
    func folgeKuerzel() throws {
        let b = try KalenderBeispiel.laden()
        #expect(b.kurztitel("day13") == "D13")
        #expect(b.kurztitel("day13_short1") == "D13")
        #expect(b.kurztitel("wortlos3") == "W3")
        #expect(b.kurztitel("fotos2") == "F2")
        #expect(Kurztitel.anzeige(von: K.video("How to pour", folgeNummer: 3), formate: [], videos: []) == "E3")
    }

    @Test("Ohne Folge: erstes Wort mit 3 bis 6 Buchstaben, das kein Füllwort ist", arguments: [
        ("How to pour a bronze ring", "pour"),
        ("The Engraving of a Stamp", "Stamp"),
        ("Mould, cracked!", "Mould"),
        ("Die Größe zählt", "Größe"),
        ("Löffel gießen", "Löffel"),
        ("A day · at the forge", "day"),
        ("Tool rack tour", "Tool"),
    ])
    func erstesWort(titel: String, erwartet: String) {
        #expect(Kurztitel.anzeige(von: K.video(titel), formate: [], videos: []) == erwartet)
    }

    @Test("Sonst die ersten 5 Zeichen des ersten Wortes und ein Punkt", arguments: [
        ("Kupferschmelze 2026", "Kupfe."),
        ("4K-Test im Atelier", "4K-Te."),
        ("Bronzeguss", "Bronz."),
        ("How to", "How"),
        ("Ab", "Ab"),
    ])
    func ersteZeichen(titel: String, erwartet: String) {
        #expect(Kurztitel.anzeige(von: K.video(titel), formate: [], videos: []) == erwartet)
    }

    @Test("Ungültiger Kurztitel wird übergangen (7 Zeichen, zwei Wörter, leer)", arguments: [
        "Zweiter", "Cast 2", "", " Guss", "Guss\n",
    ])
    func ungueltig(kurztitel: String) throws {
        #expect(!Kurztitel.istGueltig(kurztitel))
        let b = try KalenderBeispiel.laden()
        var day13 = b.video("day13")
        day13.kurztitel = kurztitel
        #expect(Kurztitel.anzeige(von: day13, formate: b.formate, videos: b.alleVideos) == "D13")
        #expect(Kurztitel.anzeige(von: K.video("How to pour a bronze ring", kurztitel: kurztitel), formate: [], videos: []) == "pour")
    }

    @Test("Gültig heißt: 1 bis 6 Zeichen, kein Leerraum; ein Umlaut ist ein Zeichen")
    func gueltig() {
        #expect(Kurztitel.istGueltig("D13"))
        #expect(Kurztitel.istGueltig("Löffel"))
        #expect(!Kurztitel.istGueltig("Löffels"))
        #expect(Kurztitel.istGueltig("a"))
        #expect(!Kurztitel.istGueltig("ab\tcd"))
    }
}
