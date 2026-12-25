import Foundation
import Testing
@testable import DrehKern

/// Auftrag D5, Punkt 9: der Inhalt der Seite eines Videos. Erwartet wird, was aus den Eingaben folgt oder was der Kern
/// an anderer Stelle selbst liefert (kein Wert im Kopf gerechnet).
@Suite("Video-Seite: Stand-Reihe, Karte je Stand, Zahlen mit „–“, Hook-Kurve")
struct VideoSeiteInhaltTests {
    static let heute = BestandHilfen.heute
    static let jetzt = Zeitpunkt(millisekunden: 1_800_000_000_000)

    static func bestand(
        _ video: Video, stand: Stand, bild: BildStand, brauchbar: Set<Kennung> = []
    ) -> VideoBestand {
        VideoBestand(video: video, stand: stand, bildStand: bild, teileMitBrauchbaremTake: brauchbar)
    }

    static func inhalt(
        _ bestand: VideoBestand, plan: Plan? = nil, zahlen: ZahlenAntwort? = nil, aufrufe: Int? = nil,
        tempo: Int? = nil, format: String = "Dreh-Tagebuch"
    ) -> VideoSeiteInhalt {
        VideoSeiteInhalt.von(
            bestand: bestand, plan: plan, drehs: [], formatName: format, tempo: tempo,
            zahlen: zahlen, aufrufeGesamt: aufrufe, heute: heute, jetzt: jetzt)
    }

    static func wert(_ inhalt: VideoSeiteInhalt, _ titel: String) -> String? {
        inhalt.fakten.first { $0.titel == titel }?.wert
    }

    static func kurve(punkte: Int, schrittMs: Int) -> ZuschauerKurve {
        var liste: [KurvenPunkt] = []
        for stelle in 0..<punkte {
            liste.append(KurvenPunkt(stelleMs: stelle * schrittMs, anteilPromille: 1000 - stelle * 5))
        }
        return ZuschauerKurve(zeit: jetzt, dauerMs: punkte * schrittMs, punkte: liste)
    }

    static func antwort(_ video: Video, aufrufe: Int?, likes: Int?, kommentare: Int?, kurve: ZuschauerKurve?) -> ZahlenAntwort {
        let punkt = Messpunkt(zeit: jetzt, aufrufe: aufrufe, likes: likes, kommentare: kommentare)
        let post = PostZahlen(plattform: .youtube, postZeit: jetzt, letzter: punkt, verlauf: [punkt])
        return ZahlenAntwort(videoId: video.id, stand: jetzt, plattformen: [post], kurve: kurve)
    }

    // MARK: Karte je Stand

    @Test("Online zeigt Zahlen, vor „gedreht“ den Plan, danach das Material")
    func karteJeStand() {
        for stand in Stand.allCases {
            let art = VideoSeiteInhalt.kartenArt(stand: stand)
            if stand == .online {
                #expect(art == .zahlen)
            } else if stand < .gedreht {
                #expect(art == .plan)
            } else {
                #expect(art == .material)
            }
        }
    }

    // MARK: Stand-Reihe

    @Test("Fünf Stufen in der Reihenfolge des Kerns; die erste offene ist „dran“, davor erledigt, danach offen")
    func stufenGeplant() {
        let video = BestandHilfen.video("Plan")
        let inhalt = Self.inhalt(Self.bestand(video, stand: .geplant, bild: .geplant))
        let erwartet = VerlaufStufe.allCases
        #expect(inhalt.stufen.map { $0.stufe } == erwartet)
        #expect(inhalt.stufen.map { $0.wort } == erwartet.map { $0.wort })
        #expect(inhalt.stufen[0].zeichen == .erledigt)
        #expect(inhalt.stufen[1].zeichen == .dran)
        #expect(inhalt.stufen[2].zeichen == .offen)
        #expect(inhalt.stufen[3].zeichen == .offen)
        #expect(inhalt.stufen[4].zeichen == .offen)
    }

    @Test("Online: alle fünf Stufen erledigt, keine ist dran")
    func stufenOnline() {
        let video = BestandHilfen.video("Online")
        let inhalt = Self.inhalt(Self.bestand(video, stand: .online, bild: .online))
        #expect(inhalt.stufen.allSatisfy { $0.zeichen == .erledigt })
        #expect(inhalt.karte == .zahlen)
    }

    @Test("Die Stufen stimmen mit den Schritten von VideoVerlauf überein")
    func stufenWieVerlauf() {
        let video = BestandHilfen.video("Schnitt")
        let bestand = Self.bestand(video, stand: .imSchnitt, bild: .imSchnitt)
        let schritte = VideoVerlauf.schritte(bestand: bestand, plan: nil, drehs: [], jetzt: Self.jetzt)
        let inhalt = Self.inhalt(bestand)
        #expect(inhalt.stufen.count == schritte.count)
        for (stufe, schritt) in zip(inhalt.stufen, schritte) {
            #expect(stufe.stufe == schritt.stufe)
            #expect(stufe.zeitText == schritt.zeitText)
            #expect((stufe.zeichen == .erledigt) == schritt.erreicht)
            #expect((stufe.zeichen == .dran) == schritt.istDran)
        }
    }

    // MARK: Online

    @Test("Online ohne Zahlen: Aufrufe aus dem Gesamtwert, alles andere „–“, keine Kurve")
    func onlineOhneZahlen() {
        let video = BestandHilfen.video("Online")
        let bestand = Self.bestand(video, stand: .online, bild: .online)
        let inhalt = Self.inhalt(bestand, aufrufe: 3200)
        #expect(Self.wert(inhalt, "Aufrufe") == ZahlenText.kurz(3200))
        #expect(Self.wert(inhalt, "Likes") == ZahlenText.fehlt)
        #expect(Self.wert(inhalt, "Kommentare") == ZahlenText.fehlt)
        #expect(Self.wert(inhalt, "Geteilt") == ZahlenText.fehlt)
        #expect(inhalt.kurve == nil)
        let ganzLeer = Self.inhalt(bestand)
        #expect(Self.wert(ganzLeer, "Aufrufe") == ZahlenText.fehlt)
        #expect(ganzLeer.fakten.first?.fehlt == true)
    }

    @Test("Online mit Zahlen: die Werte sind die Kennzahlen des Kerns; „Geteilt“ fehlt immer")
    func onlineMitZahlen() {
        let video = BestandHilfen.video("Online")
        let bestand = Self.bestand(video, stand: .online, bild: .online)
        let zahlen = Self.antwort(
            video, aufrufe: 12_400, likes: 830, kommentare: nil, kurve: Self.kurve(punkte: 100, schrittMs: 1000))
        let kennzahlen = Zahlen.kennzahlen(zahlen)
        let inhalt = Self.inhalt(bestand, zahlen: zahlen, aufrufe: 1)
        #expect(Self.wert(inhalt, "Aufrufe") == kennzahlen.aufrufeText)
        #expect(Self.wert(inhalt, "Likes") == kennzahlen.likesText)
        #expect(Self.wert(inhalt, "Kommentare") == ZahlenText.fehlt)
        #expect(Self.wert(inhalt, "Geteilt") == ZahlenText.fehlt)
        #expect(inhalt.kurve != nil)
        #expect(inhalt.fehlend.isEmpty)
    }

    // MARK: Hook-Kurve

    @Test("Hook-Kurve: nur die ersten Sekunden, Höhen zwischen 0 und 1, Text mit Prozent und Sekunden")
    func hook() {
        let kurve = Self.kurve(punkte: 100, schrittMs: 1000)
        let hook = VideoSeiteInhalt.hookKurve(kurve)
        let imFenster = kurve.punkte.filter { $0.stelleMs <= VideoSeiteInhalt.hookFensterMs }
        #expect(hook?.hoehen.count == imFenster.count)
        #expect(hook?.hoehen.allSatisfy { $0 >= 0 && $0 <= 1 } == true)
        let letzte = imFenster.last
        let prozent = ZahlenText.prozent(promille: Double(letzte?.anteilPromille ?? 0))
        #expect(hook?.text.hasPrefix(prozent) == true)
        #expect(hook?.text.contains(DauerText.sekunden(ms: letzte?.stelleMs ?? 0)) == true)
    }

    @Test("Hook-Kurve: ohne Kurve oder mit weniger als zwei Stellen im Fenster gibt es keine")
    func hookFehlt() {
        #expect(VideoSeiteInhalt.hookKurve(nil) == nil)
        // Eine Stelle alle 60 s: nur die erste liegt im Fenster.
        let grob = Self.kurve(punkte: 20, schrittMs: 60_000)
        #expect(VideoSeiteInhalt.hookKurve(grob) == nil)
    }

    @Test("Hook-Kurve: bei mehrfach angesehenen Videos wächst die Skala mit, nichts ragt über 1")
    func hookMehrfach() {
        let punkte = [
            KurvenPunkt(stelleMs: 0, anteilPromille: 2000),
            KurvenPunkt(stelleMs: 1000, anteilPromille: 1000),
        ]
        let kurve = ZuschauerKurve(zeit: Self.jetzt, dauerMs: 60_000, punkte: punkte)
        let hook = VideoSeiteInhalt.hookKurve(kurve)
        #expect(hook?.hoehen.max() == 1)
        #expect(hook?.hoehen.min() ?? 0 > 0)
    }

    // MARK: Plan

    @Test("Plan-Karte: Teile, Dauer, Termin, Format und Gedreht kommen aus Plan und Kern")
    func planKarte() {
        var video = BestandHilfen.video("Plan")
        video.termin = Kalendertag(text: "2026-12-11")
        let a = BestandHilfen.sprechen("Hook")
        let b = BestandHilfen.sprechen("Mitte")
        let c = BestandHilfen.bRoll("Gießen")
        let plan = BestandHilfen.plan(video, [a, b, c])
        let bestand = Self.bestand(video, stand: .geplant, bild: .geplant, brauchbar: [a.id])
        let inhalt = Self.inhalt(bestand, plan: plan, tempo: 150, format: "Dreh-Tagebuch")
        #expect(inhalt.karte == .plan)
        #expect(inhalt.fakten.map { $0.titel } == ["Länge", "Termin", "Format", "Gedreht"])
        #expect(Self.wert(inhalt, "Länge") == DauerText.uhr(ms: PlanRechnung.dauerMs(plan: plan, tempo: 150)))
        #expect(Self.wert(inhalt, "Termin") == KalenderText.tag(Kalendertag(text: "2026-12-11")!, heute: Self.heute))
        #expect(Self.wert(inhalt, "Format") == "Dreh-Tagebuch")
        let zuDrehen = VideoVerlauf.zuDrehendeTeile(plan: plan, video: video)
        #expect(Self.wert(inhalt, "Gedreht") == "1 von \(zuDrehen.count)")
        #expect(inhalt.fehlend == ["Mitte"])
        // Die Zahl „Gedreht“ und die Szenen der Mini-Timeline kommen aus einer Zählung (D8).
        let timeline = inhalt.timeline
        #expect(timeline != nil)
        #expect(timeline?.szenen.count == plan.alleTeile.count)
        #expect(timeline?.zaehlung.anzahl == zuDrehen.count)
        #expect(timeline?.szenen.filter(\.zaehlt).count == zuDrehen.count)
        #expect(timeline?.szenen.filter(\.gedreht).count == 1)
    }

    @Test("Plan-Karte ohne Plan: Teile, Gedreht, Termin und Dauer fehlen als „–“, nichts fehlt im Plan")
    func planKarteOhnePlan() {
        let video = BestandHilfen.video("Idee")
        let inhalt = Self.inhalt(Self.bestand(video, stand: .idee, bild: .geplant))
        #expect(inhalt.karte == .plan)
        #expect(Self.wert(inhalt, "Länge") == ZahlenText.fehlt)
        #expect(Self.wert(inhalt, "Termin") == ZahlenText.fehlt)
        #expect(Self.wert(inhalt, "Gedreht") == ZahlenText.fehlt)
        #expect(inhalt.timeline == nil)
        #expect(inhalt.fehlend.isEmpty)
    }

    @Test("Ohne Teile gilt die Ziel-Länge des Videos als Dauer")
    func dauerAusZiel() {
        var video = BestandHilfen.video("Ziel")
        video.zielLaengeMs = 90_000
        let inhalt = Self.inhalt(Self.bestand(video, stand: .idee, bild: .geplant))
        #expect(Self.wert(inhalt, "Länge") == DauerText.uhr(ms: 90_000))
    }

    @Test("Der Plan eines anderen Videos zählt nicht")
    func fremderPlan() {
        let video = BestandHilfen.video("Eigen")
        let anderes = BestandHilfen.video("Fremd")
        let plan = BestandHilfen.plan(anderes, [BestandHilfen.sprechen("Hook")])
        let inhalt = Self.inhalt(Self.bestand(video, stand: .geplant, bild: .geplant), plan: plan)
        #expect(inhalt.timeline == nil)
        #expect(inhalt.fehlend.isEmpty)
    }

    // MARK: Material

    @Test("Material-Karte: Takes, Gewählt, Termin und Format; ohne Drehs „–“; keine Übergabe mehr (Auftrag WG)")
    func materialKarte() {
        var video = BestandHilfen.video("Schnitt")
        video.zumSchnittUebergebenAm = Self.jetzt
        let a = BestandHilfen.sprechen("Hook")
        let b = BestandHilfen.sprechen("Mitte")
        let plan = BestandHilfen.plan(video, [a, b])
        let bestand = Self.bestand(video, stand: .imSchnitt, bild: .imSchnitt, brauchbar: [a.id, b.id])
        let inhalt = Self.inhalt(bestand, plan: plan)
        #expect(inhalt.karte == .material)
        #expect(inhalt.fakten.map { $0.titel } == ["Takes", "Gewählt", "Termin", "Format"])
        #expect(Self.wert(inhalt, "Takes") == ZahlenText.fehlt)
        let anzahl = VideoVerlauf.zuDrehendeTeile(plan: plan, video: video).count
        #expect(Self.wert(inhalt, "Gewählt") == "\(anzahl) von \(anzahl)")
        #expect(Self.wert(inhalt, "Termin") == ZahlenText.fehlt)
        #expect(Self.wert(inhalt, "Format") == "Dreh-Tagebuch")
        #expect(inhalt.fehlend.isEmpty)
    }

    @Test("Material-Karte ohne Übergabe: keine Kachel, die nach einer Übergabe fragt")
    func materialOhneUebergabe() {
        let video = BestandHilfen.video("Gedreht")
        let inhalt = Self.inhalt(Self.bestand(video, stand: .gedreht, bild: .geplant))
        #expect(inhalt.karte == .material)
        #expect(Self.wert(inhalt, "Übergabe") == nil)
    }
}
