import Foundation
import Testing
@testable import DrehKern

/// Zugriff auf `schema/plattform_grenzen.json` und `beispiele/posten/`.
enum Posten {
    /// kern/Tests/DrehKernTests/PostenTests.swift → Repo
    static let repo: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    static var grenzenDatei: URL {
        repo.appendingPathComponent("schema").appendingPathComponent("plattform_grenzen.json")
    }

    static func grenzen() throws -> PlattformGrenzen {
        try PlattformGrenzen.lesen(aus: Data(contentsOf: grenzenDatei))
    }

    static func url(_ ding: String, _ name: String) -> URL {
        repo.appendingPathComponent("beispiele").appendingPathComponent("posten")
            .appendingPathComponent(ding).appendingPathComponent(name + ".json")
    }

    static func lesen<T: Decodable>(_ typ: T.Type, _ ding: String, _ name: String) throws -> T {
        try Kodierung.lesen(typ, aus: Data(contentsOf: url(ding, name)))
    }

    static func namen(_ ding: String) throws -> [String] {
        let ordner = repo.appendingPathComponent("beispiele").appendingPathComponent("posten").appendingPathComponent(ding)
        return try FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted()
    }

    static func dateien() throws -> [Datei] {
        try namen("datei").map { try lesen(Datei.self, "datei", $0) }
    }

    static func verbunden(_ plattformen: [Plattform]) -> [Verbindung] {
        plattformen.map { Verbindung(plattform: $0, status: .verbunden) }
    }

    /// Eine Datei mit Maßen für Tests (hochkant, 25 Bilder je Sekunde, 58 s).
    static func datei(
        _ name: String = "D12_S1.mp4", bytes: Int = 96_000_000, ms: Int = 58_000,
        breite: Int = 1080, hoehe: Int = 1920, bildrate: Int = 25,
        geaendert: String = "2026-12-09T08:30:00.000Z", kanal: Kennung? = nil
    ) -> Datei {
        Datei(kanalId: kanal, name: name, groesseBytes: bytes, dauerMs: ms, breite: breite, hoehe: hoehe,
              bildrate: bildrate, geaendertAm: Zeitpunkt(text: geaendert)!)
    }

    /// Ein Blatt mit eingeschalteten Plattformen.
    static func blatt(_ an: [Plattform], titel: String = "The crack", beschreibung: String = "", datei: Datei? = nil) -> PostBlatt {
        PostBlatt(videoId: Kennung(), dateiId: datei?.id, titel: titel, beschreibung: beschreibung,
                  plattformen: an.map { PostPlattform(plattform: $0, an: true) })
    }

    static func z(_ text: String) -> Zeitpunkt { Zeitpunkt(text: text)! }
}

@Suite("Posten: Grenzen, Prüfen, Text, Datei, Vorwahl, Zeit, Freigeben, Zustände")
struct PostenTests {
    let jetzt = Day13.jetzt  // Mittwoch, 9.12.2026, 13:00 in Wien
    let wien = Day13.wien

    // MARK: Grenzen und Beispiele

    @Test("plattform_grenzen.json: jede Plattform mit Langvideo und Short, jede Zeile mit Quelle, Lager 1 GB")
    func grenzenVollstaendig() throws {
        let grenzen = try Posten.grenzen()
        #expect(grenzen.fehlendeZeilen.isEmpty)
        #expect(Set(grenzen.grenzen.map(\.plattform)) == Set(Plattform.allCases))
        #expect(grenzen.lager.dateiBytes == 1_000_000_000)
        for zeile in grenzen.grenzen {
            #expect(!zeile.quellen.isEmpty, "Quelle fehlt: \(zeile.plattform) \(zeile.art)")
        }
        // Startwerte aus dem Auftrag.
        let youtube = try #require(grenzen.zeile(.youtube, .langvideo))
        #expect(youtube.sperrt.titelZeichen == 100)
        #expect(youtube.sperrt.beschreibungZeichen == 5000)
        let short = try #require(grenzen.zeile(.youtube, .short))
        #expect(short.warnt.dauerMaxMs == 180_000)
        #expect(short.warnt.bildformate == [.hoch, .quadratisch])
        let instagram = try #require(grenzen.zeile(.instagram, .short))
        #expect(instagram.sperrt == GrenzWerte(
            beschreibungZeichen: 2200, hashtags: 30, dauerMinMs: 3000, dauerMaxMs: 900_000,
            dateiBytes: 300_000_000, breiteMax: 1920, bildrateMin: 23, bildrateMax: 60))
        #expect(instagram.ueberLager)
        // Vorläufig bis P02/P03 steht in der Datei selbst.
        let roh = try Beispiele.woerterbuch(Data(contentsOf: Posten.grenzenDatei))
        #expect((roh["vorlaeufig"] as? String)?.contains("P02") == true)
    }

    @Test("Fehlt eine Plattform in der Tabelle, meldet der Kern sie")
    func grenzenLueckeErkannt() throws {
        var grenzen = try Posten.grenzen()
        grenzen.grenzen.removeAll { $0.plattform == .pinterest }
        #expect(grenzen.fehlendeZeilen.map { "\($0.0.rawValue) \($0.1.rawValue)" } == ["pinterest langvideo", "pinterest short"])
    }

    @Test("Alle Beispiele in beispiele/posten lesen sich und schreiben sich gleich zurück")
    func beispieleZurueck() throws {
        for name in try Posten.namen("datei") {
            let daten = try Data(contentsOf: Posten.url("datei", name))
            let wert = try Kodierung.lesen(Datei.self, aus: daten)
            #expect(try Beispiele.kanonisch(Kodierung.schreiben(wert)) == Beispiele.kanonisch(daten), "datei/\(name)")
        }
        for name in try Posten.namen("postblatt") {
            let daten = try Data(contentsOf: Posten.url("postblatt", name))
            let wert = try Kodierung.lesen(PostBlatt.self, aus: daten)
            #expect(try Beispiele.kanonisch(Kodierung.schreiben(wert)) == Beispiele.kanonisch(daten), "postblatt/\(name)")
        }
        for name in try Posten.namen("postlauf") {
            let daten = try Data(contentsOf: Posten.url("postlauf", name))
            let wert = try Kodierung.lesen(PostLauf.self, aus: daten)
            #expect(try Beispiele.kanonisch(Kodierung.schreiben(wert)) == Beispiele.kanonisch(daten), "postlauf/\(name)")
        }
        #expect(try Posten.namen("datei").count == 4)
    }

    @Test("Verbindung mit Name, Voreinstellungen und Status neu_verbinden")
    func verbindungNeueFelder() throws {
        let json = """
        {"plattform":"youtube","status":"neu_verbinden","name":"Nathan","link":"https://www.youtube.com/@nathan-beispiel",
         "voreinstellungen":{"sichtbarkeit":"nicht_gelistet","bezahlte_werbung":false,"playlist":"PLbeispiel"}}
        """
        let daten = Data(json.utf8)
        let verbindung = try Kodierung.lesen(Verbindung.self, aus: daten)
        #expect(verbindung.status == .neuVerbinden)
        #expect(verbindung.name == "Nathan")
        #expect(verbindung.voreinstellungen?.sichtbarkeit == .nichtGelistet)
        #expect(try Beispiele.kanonisch(Kodierung.schreiben(verbindung)) == Beispiele.kanonisch(daten))
        // Alte Form ohne neue Felder liest sich weiter.
        let alt = try Kodierung.lesen(Verbindung.self, aus: Data(#"{"plattform":"instagram","status":"offen"}"#.utf8))
        #expect(alt == Verbindung(plattform: .instagram, status: .offen))
    }

    // MARK: Punkt 3 – Prüfen

    @Test("Prüfen, gut: Short D12_S1 mit passender Datei auf YouTube, Instagram, TikTok – keine Hinweise")
    func pruefenGut() throws {
        let blatt = try Posten.lesen(PostBlatt.self, "postblatt", "day12_short1")
        let datei = try Posten.lesen(Datei.self, "datei", "d12_s1")
        let hinweise = PostPruefung.pruefen(
            blatt: blatt, art: .short, datei: datei, verbindungen: Posten.verbunden([.youtube, .instagram, .tiktok]),
            grenzen: try Posten.grenzen(), jetzt: jetzt, zeitzone: wien)
        #expect(hinweise.isEmpty)
    }

    @Test("Prüfen, schlecht (Beispiel aus dem Auftrag): 412 MB sperren Instagram mit Grenze und Ist-Wert")
    func pruefenZuGross() throws {
        let blatt = try Posten.lesen(PostBlatt.self, "postblatt", "day12_short2_zu_gross")
        let datei = try Posten.lesen(Datei.self, "datei", "d12_s2")
        let hinweise = PostPruefung.pruefen(
            blatt: blatt, art: .short, datei: datei, verbindungen: Posten.verbunden([.youtube, .instagram]),
            grenzen: try Posten.grenzen(), jetzt: jetzt, zeitzone: wien)
        #expect(hinweise == [Hinweis(plattform: .instagram, art: .sperrt, satz: "Instagram nimmt höchstens 300 MB, diese Datei hat 412 MB.")])
    }

    @Test("Prüfen: über das Lager gilt 1 GB, der Satz nennt dann das Lager")
    func pruefenLager() throws {
        let datei = Posten.datei(bytes: 2_900_000_000)
        let hinweise = PostPruefung.pruefen(
            blatt: Posten.blatt([.youtube, .instagram, .tiktok]), art: .short, datei: datei,
            verbindungen: Posten.verbunden([.youtube, .instagram, .tiktok]), grenzen: try Posten.grenzen(), jetzt: jetzt)
        #expect(hinweise == [
            Hinweis(plattform: .instagram, art: .sperrt, satz: "Instagram nimmt höchstens 300 MB, diese Datei hat 2,9 GB."),
            Hinweis(plattform: .tiktok, art: .sperrt, satz: "TikTok geht über das Lager, das höchstens 1 GB nimmt; diese Datei hat 2,9 GB."),
        ])
    }

    @Test("Prüfen: Dauer, Bildrate, Breite und Bildformat mit Grenze und Ist-Wert")
    func pruefenMasse() throws {
        let grenzen = try Posten.grenzen()
        let kurz = Posten.datei(ms: 2_500, breite: 2160, hoehe: 3840, bildrate: 120)
        let instagram = PostPruefung.pruefen(
            blatt: Posten.blatt([.instagram]), art: .short, datei: kurz,
            verbindungen: Posten.verbunden([.instagram]), grenzen: grenzen, jetzt: jetzt)
        #expect(instagram.map(\.satz) == [
            "Instagram nimmt mindestens 3 s, dieses Video dauert 2 s.",
            "Instagram nimmt höchstens 1920 Pixel Breite, diese Datei hat 2160.",
            "Instagram nimmt höchstens 60 Bilder je Sekunde, diese Datei hat 120.",
        ])
        #expect(instagram.allSatisfy { $0.art == .sperrt })

        // YouTube nimmt einen queren Short über 3 min, warnt aber (er wird dann kein Short).
        let quer = Posten.datei(ms: 220_000, breite: 1920, hoehe: 1080)
        let youtube = PostPruefung.pruefen(
            blatt: Posten.blatt([.youtube]), art: .short, datei: quer,
            verbindungen: Posten.verbunden([.youtube]), grenzen: grenzen, jetzt: jetzt)
        #expect(youtube == [
            Hinweis(plattform: .youtube, art: .warnt, satz: "YouTube empfiehlt höchstens 3 min, dieses Video dauert 3:40 min."),
            Hinweis(plattform: .youtube, art: .warnt, satz: "YouTube empfiehlt als Short nur hochkant oder quadratisch, diese Datei ist quer."),
        ])
    }

    @Test("Prüfen: Text je Plattform gegen Zeichen- und Hashtag-Grenzen (Zeichen = UTF-16, Emoji zählt 2)")
    func pruefenText() throws {
        let grenzen = try Posten.grenzen()
        let verbindungen = Posten.verbunden([.youtube, .instagram])
        let lang = PostPruefung.pruefen(
            blatt: Posten.blatt([.youtube, .instagram], beschreibung: String(repeating: "a", count: 2199) + "😀"),
            art: .short, datei: nil, verbindungen: verbindungen, grenzen: grenzen, jetzt: jetzt)
        #expect(lang == [Hinweis(plattform: .instagram, art: .sperrt, satz: "Instagram nimmt höchstens 2200 Zeichen in der Beschreibung, diese hat 2201.")])

        let tags = (1...61).map { "#t\($0)" }.joined(separator: " ")
        let viele = PostPruefung.pruefen(
            blatt: Posten.blatt([.youtube, .instagram], beschreibung: tags),
            art: .short, datei: nil, verbindungen: verbindungen, grenzen: grenzen, jetzt: jetzt)
        #expect(viele == [
            Hinweis(plattform: .youtube, art: .warnt, satz: "YouTube empfiehlt höchstens 60 Hashtags, der Text hat 61."),
            Hinweis(plattform: .instagram, art: .sperrt, satz: "Instagram nimmt höchstens 30 Hashtags, der Text hat 61."),
        ])

        let titel = PostPruefung.pruefen(
            blatt: Posten.blatt([.youtube], titel: String(repeating: "x", count: 101)),
            art: .langvideo, datei: nil, verbindungen: verbindungen, grenzen: grenzen, jetzt: jetzt)
        #expect(titel.map(\.satz) == ["YouTube nimmt höchstens 100 Zeichen im Titel, dieser hat 101."])
        #expect(PostTexte.hashtags(in: "#60days #casting, C# und # leer ##x #_y") == 4)
    }

    @Test("Prüfen: Verbindung neu verbinden, nicht verbunden, Pinnwand fehlt")
    func pruefenVerbindung() throws {
        let grenzen = try Posten.grenzen()
        let verbindungen = [
            Verbindung(plattform: .youtube, status: .neuVerbinden),
            Verbindung(plattform: .instagram, status: .verbunden),
        ]
        let hinweise = PostPruefung.pruefen(
            blatt: Posten.blatt([.youtube, .pinterest]), art: .short, datei: Posten.datei(),
            verbindungen: verbindungen, grenzen: grenzen, jetzt: jetzt)
        #expect(hinweise == [
            Hinweis(plattform: .youtube, art: .sperrt, satz: "YouTube muss neu verbunden werden."),
            Hinweis(plattform: .pinterest, art: .sperrt, satz: "Pinterest ist nicht verbunden."),
            Hinweis(plattform: .pinterest, art: .sperrt, satz: "Pinterest braucht eine Pinnwand, gewählt ist keine."),
        ])
        // Mit Verbindung und Pinnwand aus den Voreinstellungen: alles gut.
        let pinterest = Verbindung(plattform: .pinterest, status: .verbunden, voreinstellungen: PostEinstellungen(pinnwand: "1234567890"))
        let gut = PostPruefung.pruefen(
            blatt: Posten.blatt([.pinterest]), art: .short, datei: Posten.datei(),
            verbindungen: [pinterest], grenzen: grenzen, jetzt: jetzt)
        #expect(gut.isEmpty)
    }

    // MARK: Punkt 4 – Text je Plattform

    @Test("Text, gut: YouTube und Pinterest Titel und Beschreibung, Instagram und TikTok nur die Beschreibung")
    func textJePlattform() {
        let blatt = Posten.blatt([.youtube, .instagram, .tiktok, .pinterest], titel: "The crack", beschreibung: "Day 12 #60days")
        #expect(PostTexte.text(fuer: .youtube, blatt: blatt) == PostText(titel: "The crack", beschreibung: "Day 12 #60days"))
        #expect(PostTexte.text(fuer: .pinterest, blatt: blatt) == PostText(titel: "The crack", beschreibung: "Day 12 #60days"))
        #expect(PostTexte.text(fuer: .instagram, blatt: blatt) == PostText(titel: nil, beschreibung: "Day 12 #60days"))
        #expect(PostTexte.text(fuer: .tiktok, blatt: blatt) == PostText(titel: nil, beschreibung: "Day 12 #60days"))
    }

    @Test("Text: leere Beschreibung → Titel bei Instagram und TikTok; eigener Text geht vor")
    func textLeerUndAnpassen() {
        var blatt = Posten.blatt([.youtube, .instagram, .tiktok], titel: "The crack", beschreibung: "  \n")
        #expect(PostTexte.text(fuer: .instagram, blatt: blatt).beschreibung == "The crack")
        #expect(PostTexte.text(fuer: .tiktok, blatt: blatt).beschreibung == "The crack")
        #expect(PostTexte.text(fuer: .youtube, blatt: blatt) == PostText(titel: "The crack", beschreibung: "  \n"))
        blatt.plattformen[0].anpassen = PostAnpassen(titel: "The crack (Short)", beschreibung: "Nur YouTube")
        blatt.plattformen[1].anpassen = PostAnpassen(titel: "Wird ignoriert", beschreibung: "Nur Instagram #reel")
        #expect(PostTexte.text(fuer: .youtube, blatt: blatt) == PostText(titel: "The crack (Short)", beschreibung: "Nur YouTube"))
        #expect(PostTexte.text(fuer: .instagram, blatt: blatt) == PostText(titel: nil, beschreibung: "Nur Instagram #reel"))
        #expect(PostTexte.text(fuer: .tiktok, blatt: blatt).beschreibung == "The crack")
    }

    // MARK: Punkt 5 – Datei-Vorschlag

    @Test("Datei, gut: erwarteter Name aus der Plakette, genau eine passende Datei wird vorgeschlagen")
    func dateiVorschlagGut() throws {
        let day13 = try Day13.laden()
        let dateien = try Posten.dateien()
        let videos = day13.alleVideos
        #expect(DateiVorschlag.erwarteterName(video: day13.video("day13"), formate: day13.formate, videos: videos) == "D13")
        #expect(DateiVorschlag.erwarteterName(video: day13.video("day12_short1"), formate: day13.formate, videos: videos) == "D12_S1")
        #expect(DateiVorschlag.erwarteterName(video: day13.video("day12_short2"), formate: day13.formate, videos: videos) == "D12_S2")

        for (video, name) in [("day13", "D13.mp4"), ("day12", "D12.mp4"), ("day12_short1", "D12_S1.mp4"), ("day12_short2", "D12_S2.mp4")] {
            let auswahl = DateiVorschlag.vorschlagen(video: day13.video(video), dateien: dateien, formate: day13.formate, videos: videos)
            #expect(auswahl.vorschlag?.name == name, "\(video)")
            #expect(auswahl.alle.map(\.name) == ["D13.mp4", "D12_S2.mp4", "D12_S1.mp4", "D12.mp4"])
        }
    }

    @Test("Datei, schlecht: zwei passende oder keine → kein Vorschlag, alle neueste zuerst")
    func dateiVorschlagSchlecht() throws {
        let day13 = try Day13.laden()
        let videos = day13.alleVideos
        var dateien = try Posten.dateien()
        dateien.append(Posten.datei("D13_final.mp4", breite: 3840, hoehe: 2160, geaendert: "2026-12-10T10:00:00.000Z"))
        let zwei = DateiVorschlag.vorschlagen(video: day13.video("day13"), dateien: dateien, formate: day13.formate, videos: videos)
        #expect(zwei.vorschlag == nil)
        #expect(zwei.alle.map(\.name) == ["D13_final.mp4", "D13.mp4", "D12_S2.mp4", "D12_S1.mp4", "D12.mp4"])

        // Day 14 hat noch keine Datei.
        let keine = DateiVorschlag.vorschlagen(video: day13.video("day14"), dateien: dateien, formate: day13.formate, videos: videos)
        #expect(keine.erwarteterName == "D14")
        #expect(keine.vorschlag == nil)
        #expect(keine.alle.count == 5)

        // Ohne Folge-Nummer gibt es keinen erwarteten Namen.
        let ohne = Video(kanalId: day13.kanal.id, titel: "Ohne Folge", angelegtAm: jetzt)
        #expect(DateiVorschlag.erwarteterName(video: ohne, formate: day13.formate, videos: videos) == nil)
        // Dateien eines anderen Kanals stehen nicht in der Liste.
        let fremd = Posten.datei("D13.mp4", breite: 3840, hoehe: 2160, kanal: Kennung())
        #expect(DateiVorschlag.vorschlagen(video: day13.video("day13"), dateien: [fremd], formate: day13.formate, videos: videos).alle.isEmpty)
    }

    @Test("Datei: Name beginnt so (mit Trennzeichen), Bildformat stimmt, Groß/klein egal")
    func dateiPasst() {
        let quer = (breite: 3840, hoehe: 2160)
        func passt(_ name: String, _ erwartet: String, _ art: VideoArt, hoch: Bool = false) -> Bool {
            let datei = hoch ? Posten.datei(name) : Posten.datei(name, breite: quer.breite, hoehe: quer.hoehe)
            return DateiVorschlag.passt(datei, erwarteterName: erwartet, art: art)
        }
        #expect(passt("D13.mp4", "D13", .langvideo))
        #expect(passt("d13 final.MOV", "D13", .langvideo))
        #expect(passt("D13-v2.mp4", "D13", .langvideo))
        #expect(!passt("D130.mp4", "D13", .langvideo))
        #expect(!passt("D13_S1.mp4", "D13", .langvideo))
        #expect(!passt("D13.mp4", "D13", .langvideo, hoch: true))
        #expect(passt("D12_S1.mp4", "D12_S1", .short, hoch: true))
        #expect(passt("D12_S1-v2.mp4", "D12_S1", .short, hoch: true))
        #expect(!passt("D12_S10.mp4", "D12_S1", .short, hoch: true))
        #expect(!passt("D12_S1.mp4", "D12_S1", .short))
    }

    @Test("Datei: die laufende Nummer eines Shorts bleibt, auch wenn ein früherer im Papierkorb liegt")
    func shortNummerStabil() throws {
        let day13 = try Day13.laden()
        var erster = day13.video("day12_short1")
        erster.geloeschtAm = jetzt
        let videos = day13.alleVideos.map { $0.id == erster.id ? erster : $0 }
        #expect(DateiVorschlag.erwarteterName(video: day13.video("day12_short2"), formate: day13.formate, videos: videos) == "D12_S2")
    }

    // MARK: Punkt 6 – Vorwahl

    @Test("Vorwahl, gut: Langvideo → nur YouTube; Short → alle verbundenen; Voreinstellungen als Startwerte")
    func vorwahlGut() {
        let verbindungen = [
            Verbindung(plattform: .youtube, status: .verbunden, voreinstellungen: PostEinstellungen(sichtbarkeit: .oeffentlich)),
            Verbindung(plattform: .instagram, status: .verbunden),
            Verbindung(plattform: .tiktok, status: .verbunden),
            Verbindung(plattform: .pinterest, status: .offen),
        ]
        let lang = PostPruefung.vorwahl(art: .langvideo, verbindungen: verbindungen, hinweise: [])
        #expect(lang.map(\.plattform) == [.youtube, .instagram, .tiktok])
        #expect(lang.map(\.an) == [true, false, false])
        #expect(lang[0].anpassen?.einstellungen?.sichtbarkeit == .oeffentlich)
        let short = PostPruefung.vorwahl(art: .short, verbindungen: verbindungen, hinweise: [])
        #expect(short.map(\.an) == [true, true, true])
        let bild = PostPruefung.vorwahl(art: .bild, verbindungen: verbindungen, hinweise: [])
        #expect(bild.allSatisfy { !$0.an })
    }

    @Test("Vorwahl, schlecht: sperrender Hinweis oder neu zu verbinden → Zeile aus")
    func vorwahlGesperrt() {
        let verbindungen = [
            Verbindung(plattform: .youtube, status: .verbunden),
            Verbindung(plattform: .instagram, status: .verbunden),
            Verbindung(plattform: .pinterest, status: .neuVerbinden),
        ]
        let hinweise = [
            Hinweis(plattform: .instagram, art: .sperrt, satz: "Instagram nimmt höchstens 300 MB, diese Datei hat 412 MB."),
            Hinweis(plattform: .youtube, art: .warnt, satz: "YouTube empfiehlt höchstens 3 min, dieses Video dauert 3:40 min."),
        ]
        let zeilen = PostPruefung.vorwahl(art: .short, verbindungen: verbindungen, hinweise: hinweise)
        #expect(zeilen.map(\.plattform) == [.youtube, .instagram, .pinterest])
        #expect(zeilen.map(\.an) == [true, false, false])
        // Später gewählte Datei: gesperrte Plattformen gehen aus.
        let blatt = PostPruefung.gesperrteAus(Posten.blatt([.youtube, .instagram]), hinweise: hinweise)
        #expect(blatt.eingeschaltet == [.youtube])
    }

    @Test("Beispiel aus dem Auftrag: Short D12_S1 mit 412 MB → Instagram aus, YouTube bleibt, Freigeben geht")
    func beispielAusDemAuftrag() throws {
        let day13 = try Day13.laden()
        let video = day13.video("day12_short1")
        let datei = Posten.datei(bytes: 412_000_000)
        let grenzen = try Posten.grenzen()
        let verbindungen = Posten.verbunden([.youtube, .instagram])
        let blatt = PostPruefung.neuesBlatt(video: video, datei: datei, verbindungen: verbindungen, grenzen: grenzen, jetzt: jetzt, zeitzone: wien)
        #expect(blatt.titel == "The crack")
        #expect(blatt.eingeschaltet == [.youtube])
        let hinweise = PostPruefung.pruefen(blatt: blatt, art: .short, datei: datei, verbindungen: verbindungen, grenzen: grenzen, jetzt: jetzt, zeitzone: wien)
        #expect(hinweise == [Hinweis(plattform: .instagram, art: .sperrt, satz: "Instagram nimmt höchstens 300 MB, diese Datei hat 412 MB.")])
        let frei = try PostFreigabe.freigeben(
            blatt, art: .short, datei: datei, verbindungen: verbindungen, grenzen: grenzen,
            laeufe: [], jetzt: jetzt, zeitzone: wien).get()
        #expect(frei.freigegebenAm == jetzt)
    }

    // MARK: Punkt 7 – Zeit

    @Test("Zeit, gut: Eingabe und Anzeige in Wien, feste Uhr; Heute, Morgen, Wochentag, Datum")
    func zeitWien() {
        let freitag = PostZeit.zeitpunkt(tag: Kalendertag(jahr: 2026, monat: 12, tag: 11), stunde: 18, minute: 0, zeitzone: wien)
        #expect(freitag?.text == "2026-12-11T17:00:00.000Z")
        #expect(PostZeit.text(Posten.z("2026-12-11T17:00:00.000Z"), jetzt: jetzt, zeitzone: wien) == "Fr 18:00")
        #expect(PostZeit.text(Posten.z("2026-12-09T17:00:00.000Z"), jetzt: jetzt, zeitzone: wien) == "Heute 18:00")
        #expect(PostZeit.text(Posten.z("2026-12-10T08:05:00.000Z"), jetzt: jetzt, zeitzone: wien) == "Morgen 09:05")
        #expect(PostZeit.text(Posten.z("2026-12-15T17:00:00.000Z"), jetzt: jetzt, zeitzone: wien) == "Di 18:00")
        #expect(PostZeit.text(Posten.z("2026-12-16T17:00:00.000Z"), jetzt: jetzt, zeitzone: wien) == "Mi 16.12. 18:00")
        #expect(PostZeit.text(Posten.z("2026-12-25T17:00:00.000Z"), jetzt: jetzt, zeitzone: wien) == "Fr 25.12. 18:00")
        // 23:30 UTC ist in Wien schon der nächste Tag.
        #expect(PostZeit.text(Posten.z("2026-12-09T23:30:00.000Z"), jetzt: jetzt, zeitzone: wien) == "Morgen 00:30")
        // Sommerzeit: 18:00 in Wien = 16:00 UTC.
        #expect(PostZeit.zeitpunkt(tag: Kalendertag(jahr: 2027, monat: 7, tag: 1), stunde: 18, minute: 0, zeitzone: wien)?.text == "2027-07-01T16:00:00.000Z")
        #expect(PostZeit.zeitpunkt(tag: Kalendertag(jahr: 2027, monat: 7, tag: 1), stunde: 24, minute: 0, zeitzone: wien) == nil)
    }

    @Test("Zeit über die Zeitumstellung: 2:30 im März gibt es nicht (→ 3:30), 2:30 im Oktober zweimal (→ die erste)")
    func zeitUmstellung() {
        let maerz = Kalendertag(jahr: 2027, monat: 3, tag: 28)
        #expect(PostZeit.zeitpunkt(tag: maerz, stunde: 1, minute: 59, zeitzone: wien)?.text == "2027-03-28T00:59:00.000Z")
        #expect(PostZeit.zeitpunkt(tag: maerz, stunde: 2, minute: 30, zeitzone: wien)?.text == "2027-03-28T01:30:00.000Z")
        #expect(PostZeit.zeitpunkt(tag: maerz, stunde: 3, minute: 0, zeitzone: wien)?.text == "2027-03-28T01:00:00.000Z")
        #expect(PostZeit.ortszeit(Posten.z("2027-03-28T01:30:00.000Z"), zeitzone: wien).uhrzeit == "03:30")

        let oktober = Kalendertag(jahr: 2027, monat: 10, tag: 31)
        #expect(PostZeit.zeitpunkt(tag: oktober, stunde: 2, minute: 30, zeitzone: wien)?.text == "2027-10-31T00:30:00.000Z")
        #expect(PostZeit.zeitpunkt(tag: oktober, stunde: 3, minute: 30, zeitzone: wien)?.text == "2027-10-31T02:30:00.000Z")
        #expect(PostZeit.ortszeit(Posten.z("2027-10-31T01:30:00.000Z"), zeitzone: wien).uhrzeit == "02:30")

        // Samstag vor der Umstellung: Sonntag 18:00 Sommerzeit ist „Morgen 18:00“.
        let samstag = Posten.z("2027-03-27T11:00:00.000Z")
        #expect(PostZeit.text(Posten.z("2027-03-28T16:00:00.000Z"), jetzt: samstag, zeitzone: wien) == "Morgen 18:00")
    }

    @Test("Zeit, schlecht: weniger als 15 min voraus wird abgelehnt, auch über die Zeitumstellung")
    func zeitZuFrueh() throws {
        #expect(PostZeit.istErlaubt(nil, jetzt: jetzt))
        #expect(PostZeit.istErlaubt(Zeitpunkt(millisekunden: jetzt.millisekunden + 15 * 60_000), jetzt: jetzt))
        #expect(!PostZeit.istErlaubt(Zeitpunkt(millisekunden: jetzt.millisekunden + 15 * 60_000 - 1), jetzt: jetzt))

        // 1:50 Winterzeit; 15 min später ist es schon 3:05 Sommerzeit.
        let nacht = Posten.z("2027-03-28T00:50:00.000Z")
        let tag = Kalendertag(jahr: 2027, monat: 3, tag: 28)
        let dreiUhr = try #require(PostZeit.zeitpunkt(tag: tag, stunde: 3, minute: 0, zeitzone: wien))
        let dreiUhrFuenf = try #require(PostZeit.zeitpunkt(tag: tag, stunde: 3, minute: 5, zeitzone: wien))
        #expect(PostZeit.satzZuFrueh(dreiUhr, jetzt: nacht, zeitzone: wien)
            == "Geplant werden kann frühestens 15 min ab jetzt (Heute 03:05), gewählt ist Heute 03:00.")
        #expect(PostZeit.satzZuFrueh(dreiUhrFuenf, jetzt: nacht, zeitzone: wien) == nil)

        // Im Blatt: zu früh wird abgelehnt, je Plattform abweichbar.
        let blatt = Posten.blatt([.youtube, .instagram])
        let zuFrueh = Zeitpunkt(millisekunden: jetzt.millisekunden + 10 * 60_000)
        #expect(PostFreigabe.aendern(blatt, .zeitpunkt(zuFrueh), laeufe: [], jetzt: jetzt, zeitzone: wien)
            == .failure(.zeitZuFrueh("Geplant werden kann frühestens 15 min ab jetzt (Heute 13:15), gewählt ist Heute 13:10.")))
        let freitag = Posten.z("2026-12-11T17:00:00.000Z")
        let samstag = Posten.z("2026-12-12T09:00:00.000Z")
        var geplant = try PostFreigabe.aendern(blatt, .zeitpunkt(freitag), laeufe: [], jetzt: jetzt, zeitzone: wien).get()
        geplant = try PostFreigabe.aendern(geplant, .plattformZeitpunkt(.instagram, samstag), laeufe: [], jetzt: jetzt, zeitzone: wien).get()
        #expect(PostZeit.zeitpunkt(fuer: .youtube, blatt: geplant) == freitag)
        #expect(PostZeit.zeitpunkt(fuer: .instagram, blatt: geplant) == samstag)
        #expect(PostZeit.zeitpunkt(fuer: .youtube, blatt: blatt) == nil)  // „Jetzt“

        // Beim Prüfen: ein inzwischen zu naher Zeitpunkt sperrt nur eingeschaltete Plattformen.
        var knapp = Posten.blatt([.youtube])
        knapp.zeitpunkt = zuFrueh
        knapp.plattformen.append(PostPlattform(plattform: .instagram, an: false))
        let hinweise = PostPruefung.pruefen(
            blatt: knapp, art: .short, datei: nil, verbindungen: Posten.verbunden([.youtube, .instagram]),
            grenzen: try Posten.grenzen(), jetzt: jetzt, zeitzone: wien)
        #expect(hinweise.map(\.plattform) == [.youtube])
    }

    // MARK: Punkt 8 – Freigeben

    @Test("Freigeben, schlecht: ohne Datei, ohne Plattform, mit sperrendem Hinweis")
    func freigebenSchlecht() throws {
        let grenzen = try Posten.grenzen()
        let verbindungen = Posten.verbunden([.youtube, .instagram])
        let datei = Posten.datei(bytes: 412_000_000)
        func freigeben(_ blatt: PostBlatt, _ datei: Datei?) -> Result<PostBlatt, BlattFehler> {
            PostFreigabe.freigeben(blatt, art: .short, datei: datei, verbindungen: verbindungen, grenzen: grenzen, laeufe: [], jetzt: jetzt, zeitzone: wien)
        }
        #expect(freigeben(Posten.blatt([.youtube]), nil) == .failure(.keineDatei))
        #expect(freigeben(Posten.blatt([], datei: datei), datei) == .failure(.keinePlattform))
        let gesperrt = Hinweis(plattform: .instagram, art: .sperrt, satz: "Instagram nimmt höchstens 300 MB, diese Datei hat 412 MB.")
        #expect(freigeben(Posten.blatt([.youtube, .instagram], datei: datei), datei) == .failure(.gesperrt([gesperrt])))
        #expect(BlattFehler.gesperrt([gesperrt]).satz == gesperrt.satz)
        // Instagram aus: geht. Ein Hinweis bei einer ausgeschalteten Plattform hält nicht auf.
        var gut = Posten.blatt([.youtube], datei: datei)
        gut.plattformen.append(PostPlattform(plattform: .instagram, an: false))
        #expect(try freigeben(gut, datei).get().freigegebenAm == jetzt)
    }

    @Test("Nach der Freigabe ist das Blatt fest, bis alle nicht veröffentlichten Posts abgesagt sind")
    func freigegebenIstFest() throws {
        let blatt = try Posten.lesen(PostBlatt.self, "postblatt", "day13")
        let laedt = try Posten.lesen(PostLauf.self, "postlauf", "day13_youtube")
        // Lädt → fest.
        #expect(PostFreigabe.istFest(blatt, laeufe: [laedt]))
        #expect(PostFreigabe.aendern(blatt, .titel("Neu"), laeufe: [laedt], jetzt: jetzt) == .failure(.fest))
        // Noch kein Post-Lauf (die App war weg, bevor „Posten“ einen anlegte) → nicht fest (FS4): Zurücknehmen und Ändern gehen.
        #expect(!PostFreigabe.istFest(blatt, laeufe: []))
        #expect(try PostFreigabe.aendern(blatt, .titel("Neu"), laeufe: [], jetzt: jetzt).get().freigegebenAm == nil)
        #expect(try PostFreigabe.zuruecknehmen(blatt, laeufe: []).get().freigegebenAm == nil)
        #expect(PostFreigabe.zuruecknehmen(blatt, laeufe: [laedt]) == .failure(.fest))
        // Ein Fehler ist nicht abgesagt → fest.
        var fehler = laedt
        fehler.zustand = .fehler
        fehler.fehler = PostFehler(art: .abgelehnt, satz: "Titel enthält ungültige Zeichen.")
        #expect(PostFreigabe.istFest(blatt, laeufe: [fehler]))
        // Abgesagt → wieder ein Entwurf.
        var abgesagt = laedt
        abgesagt.zustand = .abgesagt
        abgesagt.geaendertAm = Posten.z("2026-12-10T10:00:00.000Z")
        #expect(!PostFreigabe.istFest(blatt, laeufe: [laedt, abgesagt]))
        let neu = try PostFreigabe.aendern(blatt, .titel("Day 13 · Second Cast"), laeufe: [laedt, abgesagt], jetzt: jetzt).get()
        #expect(neu.titel == "Day 13 · Second Cast")
        #expect(neu.freigegebenAm == nil)
        // Ein freigegebenes, festes Blatt lässt sich nicht noch einmal freigeben.
        let datei = try Posten.lesen(Datei.self, "datei", "d13")
        #expect(PostFreigabe.freigeben(
            blatt, art: .langvideo, datei: datei, verbindungen: Posten.verbunden([.youtube]),
            grenzen: try Posten.grenzen(), laeufe: [laedt], jetzt: jetzt) == .failure(.fest))
    }

    @Test("Was schon online ist, bleibt beim Ändern aus (kein zweiter Post)")
    func onlineBleibtAus() throws {
        let blatt = try Posten.lesen(PostBlatt.self, "postblatt", "day12_short1")
        let laeufe = try ["day12_short1_youtube", "day12_short1_instagram", "day12_short1_tiktok"].map {
            try Posten.lesen(PostLauf.self, "postlauf", $0)
        }
        // TikTok wartet noch aufs Fertigstellen → fest.
        #expect(PostFreigabe.istFest(blatt, laeufe: laeufe))
        var tiktok = laeufe[2]
        tiktok.zustand = .abgesagt
        tiktok.geaendertAm = Posten.z("2026-12-09T11:00:00.000Z")
        let neu = try PostFreigabe.aendern(blatt, .beschreibung("Neu"), laeufe: laeufe + [tiktok], jetzt: jetzt).get()
        #expect(neu.eingeschaltet == [.tiktok])
        #expect(neu.freigegebenAm == nil)
    }

    // MARK: Prüfung FP2 (Auftrag FPO)

    @Test("M11: fest hängt an der Version des Blatts im Post-Lauf, nicht an der Uhr (iPhone 2 min vor)")
    func festNachVersionNichtNachUhr() throws {
        let blatt = try Posten.lesen(PostBlatt.self, "postblatt", "day13")  // Version 3, freigegeben 09:30
        let laedt = try Posten.lesen(PostLauf.self, "postlauf", "day13_youtube")
        #expect(laedt.postblattVersion == 3)
        // Der Server sagt ab, seine Zeit liegt 2 min vor der Freigabe-Zeit des iPhones → trotzdem nicht mehr fest.
        var abgesagt = laedt
        abgesagt.zustand = .abgesagt
        abgesagt.geaendertAm = Posten.z("2026-12-10T09:28:00.000Z")
        #expect(abgesagt.geaendertAm < blatt.freigegebenAm!)
        #expect(!PostFreigabe.istFest(blatt, laeufe: [abgesagt]))
        #expect(try PostFreigabe.aendern(blatt, .titel("Neu"), laeufe: [abgesagt], jetzt: jetzt).get().titel == "Neu")
        // Ein Lauf einer früheren Freigabe (Version 2) oder ohne Version zählt nicht, auch wenn er später geändert ist.
        var frueher = laedt
        frueher.postblattVersion = 2
        frueher.geaendertAm = Posten.z("2026-12-10T11:00:00.000Z")
        var ohne = frueher
        ohne.postblattVersion = nil
        #expect(!PostFreigabe.istFest(blatt, laeufe: [abgesagt, frueher, ohne]))
        // Neu freigegeben und gespeichert (Version 4): die Läufe von Version 3 zählen nicht. Hat der Server noch keinen neuen Lauf
        // angelegt, hält nichts das Blatt fest (FS4); sobald einer läuft, ist es fest, und online löst es wieder.
        var neuFrei = blatt
        neuFrei.version = 4
        #expect(!PostFreigabe.istFest(neuFrei, laeufe: [abgesagt]))
        var neuerLauf = abgesagt
        neuerLauf.postblattVersion = 4
        neuerLauf.zustand = .laedt
        #expect(PostFreigabe.istFest(neuFrei, laeufe: [abgesagt, neuerLauf]))
        neuerLauf.zustand = .online
        #expect(!PostFreigabe.istFest(neuFrei, laeufe: [abgesagt, neuerLauf]))
    }

    @Test("H3: noch einmal Posten, wenn YouTube und Instagram schon online sind → abgelehnt")
    func schonOnlineNochmalPosten() throws {
        let blatt = try Posten.lesen(PostBlatt.self, "postblatt", "day12_short1")
        let datei = try Posten.lesen(Datei.self, "datei", "d12_s1")
        var laeufe = try ["day12_short1_youtube", "day12_short1_instagram", "day12_short1_tiktok"].map {
            try Posten.lesen(PostLauf.self, "postlauf", $0)
        }
        laeufe[2].zustand = .abgesagt
        laeufe[2].geaendertAm = Posten.z("2026-12-09T11:00:00.000Z")
        #expect(!PostFreigabe.istFest(blatt, laeufe: laeufe))
        let ergebnis = PostFreigabe.freigeben(
            blatt, art: .short, datei: datei, verbindungen: Posten.verbunden([.youtube, .instagram, .tiktok]),
            grenzen: try Posten.grenzen(), laeufe: laeufe, jetzt: jetzt, zeitzone: wien)
        #expect(ergebnis == .failure(.schonOnline([.youtube, .instagram])))
        #expect(BlattFehler.schonOnline([.youtube, .instagram]).satz
            == "Auf YouTube ist das Video schon online. Auf Instagram ist das Video schon online.")
    }

    @Test("H3: Titel ändern (YouTube geht aus), YouTube wieder einschalten, Posten → abgelehnt; ohne YouTube geht es")
    func schonOnlineWiederEingeschaltet() throws {
        let blatt = try Posten.lesen(PostBlatt.self, "postblatt", "day12_short1")
        let datei = try Posten.lesen(Datei.self, "datei", "d12_s1")
        var laeufe = try ["day12_short1_youtube", "day12_short1_instagram", "day12_short1_tiktok"].map {
            try Posten.lesen(PostLauf.self, "postlauf", $0)
        }
        laeufe[2].zustand = .abgesagt
        laeufe[2].geaendertAm = Posten.z("2026-12-09T11:00:00.000Z")
        let grenzen = try Posten.grenzen()
        let verbindungen = Posten.verbunden([.youtube, .instagram, .tiktok])
        func freigeben(_ blatt: PostBlatt) -> Result<PostBlatt, BlattFehler> {
            PostFreigabe.freigeben(blatt, art: .short, datei: datei, verbindungen: verbindungen, grenzen: grenzen, laeufe: laeufe, jetzt: jetzt, zeitzone: wien)
        }
        let geaendert = try PostFreigabe.aendern(blatt, .titel("The crack, again"), laeufe: laeufe, jetzt: jetzt).get()
        #expect(geaendert.eingeschaltet == [.tiktok])
        let wieder = try PostFreigabe.aendern(geaendert, .plattformAn(.youtube, true), laeufe: laeufe, jetzt: jetzt).get()
        #expect(wieder.eingeschaltet == [.youtube, .tiktok])
        #expect(freigeben(wieder) == .failure(.schonOnline([.youtube])))
        #expect(BlattFehler.schonOnline([.youtube]).satz == "Auf YouTube ist das Video schon online.")
        // Nur TikTok: geht.
        #expect(try freigeben(geaendert).get().freigegebenAm == jetzt)
    }

    @Test("G5: fehlende Grenz-Zeile, leerer Titel und doppelte Plattform sperren")
    func kleinesSperrt() throws {
        let grenzen = try Posten.grenzen()
        // Für Bilder gibt es keine Grenz-Zeilen → nicht ohne Prüfung posten.
        let alsBild = PostPruefung.pruefen(
            blatt: Posten.blatt([.youtube]), art: .bild, datei: nil, verbindungen: Posten.verbunden([.youtube]),
            grenzen: grenzen, jetzt: jetzt, zeitzone: wien)
        #expect(alsBild == [Hinweis(plattform: .youtube, art: .sperrt, satz: "Für YouTube als Bild sind keine Grenzen bekannt.")])

        // Leerer Titel (nur Leerzeichen): YouTube und Pinterest sperren, Instagram nicht (zeigt nur die Beschreibung).
        let pinterest = Verbindung(plattform: .pinterest, status: .verbunden, voreinstellungen: PostEinstellungen(pinnwand: "1234567890"))
        let verbindungen = Posten.verbunden([.youtube, .instagram]) + [pinterest]
        var leer = Posten.blatt([.youtube, .instagram, .pinterest], titel: "  ", beschreibung: "Day 12 of 60. #60days")
        let ohneTitel = PostPruefung.pruefen(
            blatt: leer, art: .short, datei: nil, verbindungen: verbindungen, grenzen: grenzen, jetzt: jetzt, zeitzone: wien)
        #expect(ohneTitel == [
            Hinweis(plattform: .youtube, art: .sperrt, satz: "YouTube braucht einen Titel."),
            Hinweis(plattform: .pinterest, art: .sperrt, satz: "Pinterest braucht einen Titel."),
        ])
        // Ein eigener Titel für YouTube reicht für YouTube.
        leer.plattformen[0].anpassen = PostAnpassen(titel: "The crack")
        let eigener = PostPruefung.pruefen(
            blatt: leer, art: .short, datei: nil, verbindungen: verbindungen, grenzen: grenzen, jetzt: jetzt, zeitzone: wien)
        #expect(eigener.map(\.plattform) == [.pinterest])

        // Zweimal YouTube im Blatt → gesperrt, Freigeben geht nicht.
        let datei = Posten.datei()
        var doppelt = Posten.blatt([.youtube], datei: datei)
        doppelt.plattformen.append(PostPlattform(plattform: .youtube, an: false))
        let zweimal = Hinweis(plattform: .youtube, art: .sperrt, satz: "YouTube steht zweimal im Post-Blatt.")
        #expect(PostPruefung.pruefen(
            blatt: doppelt, art: .short, datei: datei, verbindungen: Posten.verbunden([.youtube]),
            grenzen: grenzen, jetzt: jetzt, zeitzone: wien) == [zweimal])
        #expect(PostFreigabe.freigeben(
            doppelt, art: .short, datei: datei, verbindungen: Posten.verbunden([.youtube]),
            grenzen: grenzen, laeufe: [], jetzt: jetzt, zeitzone: wien) == .failure(.gesperrt([zweimal])))
    }

    @Test("G5: das Vorschaubild muss es zur Datei geben (nicht bei TikTok, das keines bekommt)")
    func vorschaubildZurDatei() throws {
        let datei = try Posten.lesen(Datei.self, "datei", "d12_s1")  // Bilder 1–5, kein Begleit-Bild
        let grenzen = try Posten.grenzen()
        let verbindungen = Posten.verbunden([.youtube, .tiktok])
        func freigeben(_ an: [Plattform], _ bild: Vorschaubild) -> Result<PostBlatt, BlattFehler> {
            var blatt = Posten.blatt(an, datei: datei)
            blatt.vorschaubild = bild
            return PostFreigabe.freigeben(blatt, art: .short, datei: datei, verbindungen: verbindungen, grenzen: grenzen, laeufe: [], jetzt: jetzt, zeitzone: wien)
        }
        #expect(try freigeben([.youtube], Vorschaubild(art: .bild, nummer: 2)).get().freigegebenAm == jetzt)
        let sechs = Vorschaubild(art: .bild, nummer: 6)
        #expect(freigeben([.youtube], sechs) == .failure(.vorschaubildFehlt(sechs)))
        #expect(BlattFehler.vorschaubildFehlt(sechs).satz == "Vorschaubild 6 gibt es zu dieser Datei nicht.")
        let begleit = Vorschaubild(art: .begleitbild)
        #expect(freigeben([.youtube, .tiktok], begleit) == .failure(.vorschaubildFehlt(begleit)))
        #expect(BlattFehler.vorschaubildFehlt(begleit).satz == "Neben dieser Datei liegt kein Begleit-Bild.")
        // Nur TikTok: das Vorschaubild wird nicht gebraucht.
        #expect(try freigeben([.tiktok], begleit).get().freigegebenAm == jetzt)
        // Mit Begleit-Bild neben der Datei: geht.
        var mitBegleit = datei
        mitBegleit.begleitbild = true
        var blatt = Posten.blatt([.youtube], datei: mitBegleit)
        blatt.vorschaubild = begleit
        #expect(try PostFreigabe.freigeben(
            blatt, art: .short, datei: mitBegleit, verbindungen: verbindungen, grenzen: grenzen,
            laeufe: [], jetzt: jetzt, zeitzone: wien).get().freigegebenAm == jetzt)
    }

    // MARK: Punkt 9 – Zustand → Satz und Ausweg

    @Test("Zustand, gut: Sätze und Schritte genau nach PLAN_POSTEN 3.3")
    func zustandSaetze() throws {
        let laedt = try Posten.lesen(PostLauf.self, "postlauf", "day13_youtube")
        #expect(PostZustandSatz.anzeige(laedt, jetzt: jetzt, zeitzone: wien) == PostAnzeige(satz: "Lädt 43 %", schritt: .absagen))

        func mit(_ zustand: PostZustand, _ aendern: (inout PostLauf) -> Void = { _ in }) -> PostAnzeige {
            var lauf = laedt
            lauf.zustand = zustand
            lauf.fortschrittProzent = nil
            aendern(&lauf)
            return PostZustandSatz.anzeige(lauf, jetzt: jetzt, zeitzone: wien)
        }
        #expect(mit(.freigegeben) == PostAnzeige(satz: "Wartet auf den PC", schritt: .absagen))
        #expect(mit(.wartetAufPC) == PostAnzeige(satz: "Wartet auf den PC", schritt: .absagen))
        #expect(mit(.bereit) == PostAnzeige(satz: "Geplant · Fr 18:00", schritt: .absagen))
        #expect(mit(.bereit) { $0.geplantFuer = nil } == PostAnzeige(satz: "Wird veröffentlicht", schritt: .absagen))
        #expect(mit(.wirdVeroeffentlicht) == PostAnzeige(satz: "Wird veröffentlicht"))
        #expect(mit(.abgesagt) == PostAnzeige(satz: "Abgesagt"))

        let online = try Posten.lesen(PostLauf.self, "postlauf", "day12_short1_youtube")
        #expect(PostZustandSatz.anzeige(online, jetzt: jetzt) == PostAnzeige(satz: "Online ↗", schritt: .linkOeffnen, link: "https://youtube.com/shorts/beispiel-d12s1"))
        let tiktok = try Posten.lesen(PostLauf.self, "postlauf", "day12_short1_tiktok")
        // Daneben „Absagen“ (Prüfung FP2 G5): ein TikTok-Entwurf lässt sich auch aufgeben.
        #expect(PostZustandSatz.anzeige(tiktok, jetzt: jetzt)
            == PostAnzeige(satz: "In TikTok fertigstellen", schritt: .tiktokOeffnen, weitererSchritt: .absagen))

        let abgelaufen = "Die Anmeldung bei YouTube ist abgelaufen."
        #expect(mit(.fehler) { $0.fehler = PostFehler(art: .neuVerbinden, satz: abgelaufen) }
            == PostAnzeige(satz: "Fehler · neu verbinden", zusatz: abgelaufen, schritt: .verbindungOeffnen))
        #expect(PostSchritt.verbindungOeffnen.text == "Verbindung öffnen")
        let zuGross = "Instagram nimmt höchstens 300 MB, diese Datei hat 412 MB."
        #expect(mit(.fehler) { $0.fehler = PostFehler(art: .dateiPasstNicht, satz: zuGross) }
            == PostAnzeige(satz: "Fehler · Datei passt nicht", zusatz: zuGross, schritt: .andereDatei))
        let grund = "The title contains invalid characters."
        #expect(mit(.fehler) { $0.fehler = PostFehler(art: .abgelehnt, satz: grund) }
            == PostAnzeige(satz: "Fehler · abgelehnt", zusatz: grund, schritt: .aendern))
        let weg = "YouTube ist nicht erreichbar."
        #expect(mit(.fehler) {
            $0.fehler = PostFehler(art: .voruebergehend, satz: weg)
            $0.naechsterVersuchAm = Posten.z("2026-12-09T12:05:00.000Z")
        // Solange ein neuer Versuch wartet, gibt es keinen Schritt: Absagen geht danach (VS1, VK4).
        } == PostAnzeige(satz: "Fehler · neuer Versuch um 13:05", zusatz: weg))
    }

    @Test("Zustand, schlecht: Werte außerhalb, fehlender Link, keine Versuche mehr")
    func zustandRaender() throws {
        let laedt = try Posten.lesen(PostLauf.self, "postlauf", "day13_youtube")
        var zuViel = laedt
        zuViel.fortschrittProzent = 140
        #expect(PostZustandSatz.anzeige(zuViel, jetzt: jetzt).satz == "Lädt 100 %")
        var ohneLink = try Posten.lesen(PostLauf.self, "postlauf", "day12_short1_youtube")
        ohneLink.link = nil
        #expect(PostZustandSatz.anzeige(ohneLink, jetzt: jetzt) == PostAnzeige(satz: "Online"))
        // Geplante Zeit schon vorbei → wird veröffentlicht.
        var vorbei = laedt
        vorbei.zustand = .bereit
        #expect(PostZustandSatz.anzeige(vorbei, jetzt: Posten.z("2026-12-11T17:00:00.000Z")).satz == "Wird veröffentlicht")
        // Vorübergehend ohne weiteren Versuch → von Hand erneut versuchen.
        var aufgegeben = laedt
        aufgegeben.zustand = .fehler
        aufgegeben.fehler = PostFehler(art: .voruebergehend, satz: "Instagram ist nicht erreichbar.")
        #expect(PostZustandSatz.anzeige(aufgegeben, jetzt: jetzt)
            == PostAnzeige(satz: "Fehler · nicht erreichbar", zusatz: "Instagram ist nicht erreichbar.", schritt: .erneutVersuchen,
                           weitererSchritt: .absagen))

        // Neue Versuche nach 1, 5, 15, 60 min, dann Fehler.
        let um = Posten.z("2026-12-09T12:00:00.000Z")
        #expect(PostWiederholung.naechsterVersuch(versuche: 1, fehlgeschlagenAm: um)?.text == "2026-12-09T12:01:00.000Z")
        #expect(PostWiederholung.naechsterVersuch(versuche: 4, fehlgeschlagenAm: um)?.text == "2026-12-09T13:00:00.000Z")
        #expect(PostWiederholung.naechsterVersuch(versuche: 5, fehlgeschlagenAm: um) == nil)
        #expect(PostWiederholung.naechsterVersuch(versuche: 0, fehlgeschlagenAm: um) == nil)
    }
}
