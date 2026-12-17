import Foundation
import Testing
@testable import DrehKern

/// Auftrag D8, Punkte 4 und 6: die Mini-Timeline der Video-Seite (Namen mit Rückfall, Liedtext, Anteile, Zählung), die Beschreibung
/// des Posts und das Zeichen fürs Bildformat. Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert.
@Suite("D8 Video-Seite: Timeline, Post-Beschreibung, Bildformat")
struct D8VideoSeiteTests {
    // MARK: Hilfen

    /// Plan eines Videos: Kapitel 1 ohne Namen (eine lange, eine kurze Szene), Kapitel 2 „Schluss“ (eine B-Roll-Szene, eine kurze).
    static func plan(fuer video: Video) -> (plan: Plan, lang: Teil, kurz: Teil, bRoll: Teil, ende: Teil) {
        let lang = PlanBau.sprechen("", woerter: 40)
        let kurz = PlanBau.sprechen("Hook", woerter: 5)
        let bRoll = BestandHilfen.bRoll("Funken")
        let ende = PlanBau.sprechen("", woerter: 8)
        let plan = Plan(videoId: video.id, abschnitte: [
            PlanBau.abschnitt("", farbe: 2, ziel: 40, [lang, kurz]),
            PlanBau.abschnitt("Schluss", farbe: 4, ziel: 20, [bRoll, ende]),
        ])
        return (plan, lang, kurz, bRoll, ende)
    }

    static func bestand(_ video: Video, brauchbar: Set<Kennung> = []) -> VideoBestand {
        VideoBestand(video: video, stand: .geplant, bildStand: .geplant, teileMitBrauchbaremTake: brauchbar)
    }

    // MARK: Timeline

    @Test("Timeline: Namen der Kapitel und Szenen mit Rückfall, Farbe des Kapitels an jeder Szene")
    func timelineNamen() throws {
        let video = BestandHilfen.video("Guss")
        let bau = Self.plan(fuer: video)
        let timeline = try #require(VideoSeiteTimeline.bauen(plan: bau.plan, bestand: Self.bestand(video), tempo: 150))
        #expect(timeline.kapitel.count == 2)
        #expect(timeline.kapitel[0].name == PlanEbene.kapitel.wort + " 1")
        #expect(timeline.kapitel[1].name == "Schluss")
        let namen = timeline.szenen.map(\.name)
        #expect(namen[0] == PlanEbene.szene.wort + " 1")
        #expect(namen[1] == "Hook")
        #expect(namen[2] == "Funken")
        #expect(namen[3] == PlanEbene.szene.wort + " 4")
        #expect(timeline.szenen.map(\.nummer) == [1, 2, 3, 4])
        for eintrag in timeline.kapitel {
            #expect(eintrag.szenen.allSatisfy { $0.farbe == eintrag.farbe })
        }
    }

    @Test("Timeline: Die Anteile ergeben 1, die Zeiten schließen aneinander an, die Länge kommt aus dem Plan")
    func timelineAnteile() throws {
        let video = BestandHilfen.video("Guss")
        let bau = Self.plan(fuer: video)
        let timeline = try #require(VideoSeiteTimeline.bauen(plan: bau.plan, bestand: Self.bestand(video), tempo: 150))
        let summeSzenen = timeline.szenen.map(\.anteil).reduce(0, +)
        #expect(abs(summeSzenen - 1) < 0.000_001)
        let summeKapitel = timeline.kapitel.map(\.anteil).reduce(0, +)
        #expect(abs(summeKapitel - 1) < 0.000_001)
        let szenen = timeline.szenen
        #expect(szenen.first?.vonMs == 0)
        for index in 1..<szenen.count {
            #expect(szenen[index].vonMs == szenen[index - 1].bisMs)
        }
        #expect(szenen.last?.bisMs == timeline.gesamtMs)
        #expect(timeline.laengeText == DauerText.uhr(ms: timeline.gesamtMs))
    }

    @Test("Timeline: Der Liedtext ist der Satz der Szene, ab 90 Zeichen gekürzt mit „…“; ohne gesprochenen Text keiner")
    func timelineLiedtext() throws {
        let video = BestandHilfen.video("Guss")
        let bau = Self.plan(fuer: video)
        let timeline = try #require(VideoSeiteTimeline.bauen(plan: bau.plan, bestand: Self.bestand(video), tempo: 150))
        let lang = try #require(timeline.szenen[0].liedtext)
        #expect(lang.count == VideoSeiteTimeline.liedtextLaenge + 1)
        #expect(lang.hasSuffix("…"))
        #expect(lang.hasPrefix("w1 w2"))
        #expect(timeline.szenen[1].liedtext == PlanBau.woerter(5))
        #expect(timeline.szenen[2].liedtext == nil)
    }

    @Test("Timeline: „Gedreht x von y“ und jede Szene kommen aus einer Zählung; B-Roll zählt nicht")
    func timelineZaehlung() throws {
        let video = BestandHilfen.video("Guss")
        let bau = Self.plan(fuer: video)
        let brauchbar: Set<Kennung> = [bau.kurz.id, bau.bRoll.id]
        let bestand = Self.bestand(video, brauchbar: brauchbar)
        let timeline = try #require(VideoSeiteTimeline.bauen(plan: bau.plan, bestand: bestand, tempo: 150))
        let zuDrehen = VideoVerlauf.zuDrehendeTeile(plan: bau.plan, video: video)
        #expect(timeline.zaehlung == SzenenZaehlung.rechnen(zuDrehen: zuDrehen, mitTake: brauchbar))
        #expect(timeline.zaehlung.anzahl == timeline.szenen.filter(\.zaehlt).count)
        #expect(timeline.zaehlung.gedreht == timeline.szenen.filter(\.gedreht).count)
        #expect(timeline.kapitel.map(\.zuDrehen).reduce(0, +) == timeline.zaehlung.anzahl)
        #expect(timeline.kapitel.map(\.gedreht).reduce(0, +) == timeline.zaehlung.gedreht)
        let bRollSzene = try #require(timeline.szenen.first { $0.id == bau.bRoll.id })
        #expect(!bRollSzene.zaehlt)
        #expect(!bRollSzene.gedreht)
        let kurzeSzene = try #require(timeline.szenen.first { $0.id == bau.kurz.id })
        #expect(kurzeSzene.zaehlt)
        #expect(kurzeSzene.gedreht)
        // Dieselbe Zahl steht auf der Video-Seite als Fakt „Gedreht“.
        let inhalt = VideoSeiteInhalt.von(
            bestand: bestand, plan: bau.plan, drehs: [], formatName: "Einzeln", tempo: 150, zahlen: nil,
            aufrufeGesamt: nil, heute: K.tag("2026-12-10"), jetzt: Zeitpunkt(millisekunden: 1_800_000_000_000))
        let fakt = inhalt.fakten.first { $0.titel == "Gedreht" }
        #expect(fakt?.wert == timeline.zaehlung.text)
    }

    @Test("Timeline: Szenen mit Abschnitten tragen sie mit Namen oder Rückfall; ohne Plan eines Videos keine Timeline")
    func timelineAbschnitteUndPlan() throws {
        let video = BestandHilfen.video("Guss")
        var szene = PlanBau.sprechen("Mitte", woerter: 0)
        szene.text = [PlanBau.woerter(10), PlanBau.woerter(20)]
        szene.abschnitte = [TeilAbschnitt(titel: nil, abSatz: 0), TeilAbschnitt(titel: "Frage", abSatz: 1)]
        let plan = Plan(videoId: video.id, abschnitte: [PlanBau.abschnitt("A", ziel: 30, [szene])])
        let timeline = try #require(VideoSeiteTimeline.bauen(plan: plan, bestand: Self.bestand(video), tempo: 150))
        #expect(timeline.hatAbschnitte)
        let eintrag = timeline.szenen[0]
        #expect(eintrag.abschnitte.map(\.name) == [PlanEbene.abschnitt.wort + " 1", "Frage"])
        #expect(eintrag.abschnittText == PlanEbene.abschnitt.wort + " 1 · Frage")
        let summe = eintrag.abschnitte.map(\.anteil).reduce(0, +)
        #expect(abs(summe - 1) < 0.000_001)
        // Plan eines anderen Videos oder ohne Szene: keine Timeline.
        let fremd = Plan(videoId: Kennung(), abschnitte: plan.abschnitte)
        #expect(VideoSeiteTimeline.bauen(plan: fremd, bestand: Self.bestand(video), tempo: 150) == nil)
        let leer = Plan(videoId: video.id, abschnitte: [PlanBau.abschnitt("A", ziel: 30, [])])
        #expect(VideoSeiteTimeline.bauen(plan: leer, bestand: Self.bestand(video), tempo: 150) == nil)
        #expect(VideoSeiteTimeline.bauen(plan: nil, bestand: Self.bestand(video), tempo: 150) == nil)
    }

    // MARK: Beschreibung des Posts

    @Test("Hashtags am Ende werden abgetrennt; Hashtags mitten im Text und ein einzelnes „#“ bleiben Text")
    func hashtagsTrennen() {
        let am = VideoPostBeschreibung.trenneHashtags("Gießen mit Funken. #casting #guss_2")
        #expect(am.text == "Gießen mit Funken.")
        #expect(am.hashtags == ["#casting", "#guss_2"])
        let mitten = VideoPostBeschreibung.trenneHashtags("Heute #Guss im Garten")
        #expect(mitten.text == "Heute #Guss im Garten")
        #expect(mitten.hashtags.isEmpty)
        let allein = VideoPostBeschreibung.trenneHashtags("Nummer # eins")
        #expect(allein.text == "Nummer # eins")
        #expect(allein.hashtags.isEmpty)
        let nurTags = VideoPostBeschreibung.trenneHashtags("#a #b")
        #expect(nurTags.text == nil)
        #expect(nurTags.hashtags == ["#a", "#b"])
        let leer = VideoPostBeschreibung.trenneHashtags("   ")
        #expect(leer.text == nil)
        #expect(leer.hashtags.isEmpty)
    }

    @Test("Beschreibung: Titel, Text, Hashtags und Link aus dem neuesten Post-Blatt und den Posts; nichts erfunden")
    func beschreibungAusBlatt() throws {
        var video = BestandHilfen.video("Guss")
        video.posts = [Post(plattform: .youtube, zeit: Zeitpunkt(millisekunden: 5), link: "https://youtu.be/abc")]
        let alt = PostBlatt(
            version: 1, videoId: video.id, titel: "Alter Titel", beschreibung: "Alt #alt",
            plattformen: [PostPlattform(plattform: .youtube, an: true)])
        let neu = PostBlatt(
            version: 2, videoId: video.id, titel: "Guss im Garten", beschreibung: "Gießen mit Funken. #casting #guss",
            plattformen: [PostPlattform(plattform: .youtube, an: true)])
        let geloescht = PostBlatt(
            version: 3, videoId: video.id, titel: "Gelöscht", beschreibung: "weg",
            plattformen: [PostPlattform(plattform: .youtube, an: true)], geloeschtAm: Zeitpunkt(millisekunden: 9))
        let fremd = PostBlatt(
            version: 4, videoId: Kennung(), titel: "Fremd", beschreibung: "fremd",
            plattformen: [PostPlattform(plattform: .youtube, an: true)])
        let beschreibung = try #require(VideoPostBeschreibung.von(video: video, blaetter: [alt, neu, geloescht, fremd]))
        #expect(beschreibung.titel == "Guss im Garten")
        #expect(beschreibung.text == "Gießen mit Funken.")
        #expect(beschreibung.hashtags == ["#casting", "#guss"])
        #expect(beschreibung.links.count == 1)
        #expect(beschreibung.links.first?.adresse == "https://youtu.be/abc")
        #expect(beschreibung.links.first?.name == PlattformArt.youtube.name)
    }

    @Test("Beschreibung: ohne Post-Blatt und ohne Link gibt es nichts zu zeigen; ein Link allein reicht")
    func beschreibungLeer() throws {
        var video = BestandHilfen.video("Guss")
        #expect(VideoPostBeschreibung.von(video: video, blaetter: []) == nil)
        video.posts = [Post(plattform: .instagram, zeit: Zeitpunkt(millisekunden: 5), link: nil)]
        #expect(VideoPostBeschreibung.von(video: video, blaetter: []) == nil)
        video.posts = [Post(plattform: .instagram, zeit: Zeitpunkt(millisekunden: 5), link: "https://instagram.com/p/x")]
        let nurLink = try #require(VideoPostBeschreibung.von(video: video, blaetter: []))
        #expect(nurLink.titel == nil)
        #expect(nurLink.text == nil)
        #expect(nurLink.hashtags.isEmpty)
        #expect(nurLink.links.count == 1)
    }

    // MARK: Bildformat

    @Test("Bildformat-Zeichen: hoch ist schmal, quer ist breit, quadratisch ist 1; jedes Format hat sein eigenes Wort")
    func bildformatForm() {
        #expect(BildformatForm.verhaeltnis(.hoch) < 1)
        #expect(BildformatForm.verhaeltnis(.quer) > 1)
        #expect(BildformatForm.verhaeltnis(.quadratisch) == 1)
        let woerter = Bildformat.allCases.map { BildformatForm.wort($0) }
        #expect(Set(woerter).count == Bildformat.allCases.count)
    }
}

/// Auftrag D8, Punkt 3: wie die Videos im Tab Kanal stehen.
@Suite("D8 Kanal: Ansicht der Videos je Plattform")
struct D8KanalAnsichtTests {
    @Test("YouTube ist eine Liste, Instagram und TikTok ein Raster mit 3 Spalten, Gesamt ein Raster quer")
    func ansichtJePlattform() {
        #expect(KanalKopfBau.videoAnsicht(.youtube) == .liste)
        #expect(KanalKopfBau.videoAnsicht(.instagram) == .rasterHoch)
        #expect(KanalKopfBau.videoAnsicht(.tiktok) == .rasterHoch)
        #expect(KanalKopfBau.videoAnsicht(nil) == .rasterQuer)
        #expect(KanalVideoAnsicht.rasterHoch.spalten == 3)
        #expect(KanalVideoAnsicht.liste.spalten == 1)
    }

    @Test("Die Ansicht passt zum Aufbau des Kopfs: breit = Liste, Hochformat nur bei Profil-Plattformen")
    func ansichtPasstZumKopf() {
        for plattform in PlattformArt.allCases {
            let ansicht = KanalKopfBau.videoAnsicht(plattform)
            #expect((KanalKopfBau.art(plattform) == .breit) == (ansicht == .liste))
            #expect(KanalKopfBau.videosQuer(plattform) == (ansicht == .liste))
        }
    }
}
