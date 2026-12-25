import Foundation
import Testing
@testable import DrehKern

/// Auftrag D6 (Design-Runde 7): die Stand-Leiste und „Als Nächstes“ der Video-Seite kommen aus derselben Stufe.
/// Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert; keine im Kopf gerechneten Zahlen.
@Suite("Design Runde 7: Stand-Leiste und nächster Schritt, Punkte je Tag, geplante Länge, Timeline")
struct DesignRunde7Tests {
    static let jetzt = Zeitpunkt(millisekunden: 1_800_000_000_000)

    static func bestand(_ stand: Stand, _ bild: BildStand) -> VideoBestand {
        VideoBestand(
            video: BestandHilfen.video("Stand"), stand: stand, bildStand: bild, teileMitBrauchbaremTake: [])
    }

    /// Welcher Knopf zu der Stufe gehört, die in der Leiste „dran“ ist (Auftrag WG: planen, drehen, schneiden, ansehen).
    static func erwarteteHandlung(dran: VerlaufStufe?, bild: BildStand) -> VideoHandlung? {
        guard let dran else { return .ansehen }
        switch dran {
        case .geplant: return .planen
        case .gedreht: return .drehen
        case .imSchnitt, .fertig: return .schneiden
        case .online: return .ansehen
        }
    }

    @Test("Für jeden Stand und jedes Bild passt die Leiste zum nächsten Schritt")
    func leisteGleichNaechsterSchritt() {
        for stand in Stand.allCases {
            for bild in BildStand.allCases {
                let eintrag = Self.bestand(stand, bild)
                let leiste = VideoVerlauf.schritte(bestand: eintrag, plan: nil, drehs: [], jetzt: Self.jetzt)
                let dran = leiste.first { $0.istDran }?.stufe
                #expect(dran == VideoVerlauf.draneStufe(bestand: eintrag))
                #expect(VideoVerlauf.handlung(bestand: eintrag)
                    == Self.erwarteteHandlung(dran: dran, bild: bild))
                // Die Häkchen stehen von links lückenlos: nach dem ersten offenen Schritt ist keiner mehr erreicht.
                let erreicht = leiste.map(\.erreicht)
                let ersteLuecke = erreicht.firstIndex(of: false) ?? erreicht.count
                #expect(erreicht.dropFirst(ersteLuecke).allSatisfy { !$0 })
            }
        }
    }

    @Test("Geplant: nichts ist abgehakt außer Geplant, auch wenn eine Datei da ist; der Knopf heißt Drehen")
    func geplantMitDateiIstNichtFertig() {
        for bild in [BildStand.geplant, .fertig, .wartet] {
            let eintrag = Self.bestand(.geplant, bild)
            let leiste = VideoVerlauf.schritte(bestand: eintrag, plan: nil, drehs: [], jetzt: Self.jetzt)
            #expect(leiste.filter(\.erreicht).map(\.stufe) == [.geplant])
            #expect(leiste.first { $0.stufe == .fertig }?.erreicht == false)
            #expect(VideoVerlauf.handlung(bestand: eintrag) == .drehen)
        }
    }

    @Test("Gedreht mit Datei: Fertig ist erreicht, der Knopf heißt Ansehen, auch wenn ein Post wartet")
    func gedrehtMitDatei() {
        let fertig = Self.bestand(.gedreht, .fertig)
        #expect(VideoVerlauf.erreichteStufe(bestand: fertig) == .fertig)
        #expect(VideoVerlauf.handlung(bestand: fertig) == .ansehen)
        let wartet = Self.bestand(.gedreht, .wartet)
        #expect(VideoVerlauf.handlung(bestand: wartet) == .ansehen)
    }

    @Test("Ein Short aus einem anderen Video mit Datei: Fertig, der Knopf heißt Ansehen (er wird nicht eigens gedreht)")
    func shortMitDatei() {
        let lang = BestandHilfen.video("Lang")
        let kurz = BestandHilfen.video("Kurz", art: .short, originalId: lang.id)
        let eintrag = VideoBestand(
            video: kurz, stand: .idee, bildStand: .fertig, teileMitBrauchbaremTake: [])
        #expect(VideoVerlauf.erreichteStufe(bestand: eintrag) == .fertig)
        #expect(VideoVerlauf.handlung(bestand: eintrag) == .ansehen)
    }

    // MARK: Geplant: Länge aus Text und Tempo

    static func inhalt(_ bestand: VideoBestand, plan: Plan?, tempo: Int?) -> VideoSeiteInhalt {
        VideoSeiteInhalt.von(
            bestand: bestand, plan: plan, drehs: [], formatName: "Einzeln", tempo: tempo,
            zahlen: nil, aufrufeGesamt: nil, heute: Kalendertag(text: "2026-12-10")!, jetzt: jetzt)
    }

    @Test("Die geplante Länge folgt dem Text und dem Tempo des Kanals; Kapitel und Szenen werden gezählt")
    func geplanteLaenge() throws {
        let video = BestandHilfen.video("Plan")
        let satz = Array(repeating: "Wort", count: 300).joined(separator: " ")
        let teil = Teil(titel: "Hook", art: .sprechen, text: [satz])
        let plan = Plan(videoId: video.id, abschnitte: [
            Abschnitt(titel: "SpaceX", farbe: 1, zielDauerMs: 60_000, teile: [teil]),
            Abschnitt(titel: "Tesla", farbe: 2, zielDauerMs: 60_000, teile: [BestandHilfen.sprechen("Ende")]),
        ])
        let bestand = VideoBestand(video: video, stand: .geplant, bildStand: .geplant, teileMitBrauchbaremTake: [])
        let langsam = Self.inhalt(bestand, plan: plan, tempo: 100)
        let schnell = Self.inhalt(bestand, plan: plan, tempo: 300)
        let langsamLaenge = try #require(langsam.fakten.first { $0.titel == "Länge" })
        let schnellLaenge = try #require(schnell.fakten.first { $0.titel == "Länge" })
        #expect(langsamLaenge.wert == DauerText.uhr(ms: PlanRechnung.dauerMs(plan: plan, tempo: 100)))
        #expect(schnellLaenge.wert == DauerText.uhr(ms: PlanRechnung.dauerMs(plan: plan, tempo: 300)))
        #expect(langsamLaenge.wert != schnellLaenge.wert)
        // Seit D8 zeigt die Karte wenige Zahlen (Länge, Termin, Format, Gedreht); Kapitel und Szenen zeigt die Mini-Timeline.
        #expect(langsam.fakten.allSatisfy { $0.titel != "Kapitel" && $0.titel != "Szenen" })
        let timeline = try #require(langsam.timeline)
        #expect(timeline.kapitel.count == plan.abschnitte.count)
        #expect(timeline.szenen.count == plan.alleTeile.count)
        #expect(timeline.zaehlung.anzahl == plan.alleTeile.count)
        #expect(langsam.fakten.allSatisfy { $0.titel != "Teile" })
    }

    @Test("Fehlt ein Wert der Plan-Karte, steht ein Satz dazu, was fehlt; ein vorhandener Wert hat keinen")
    func fehlendeWerteHabenEinenSatz() {
        let video = BestandHilfen.video("Idee")
        let bestand = VideoBestand(video: video, stand: .idee, bildStand: .geplant, teileMitBrauchbaremTake: [])
        let leer = Self.inhalt(bestand, plan: nil, tempo: nil)
        for fakt in leer.fakten {
            #expect(fakt.fehlt == (fakt.satz != nil))
        }
        #expect(leer.fakten.contains { $0.fehlt })
        let format = leer.fakten.first { $0.titel == "Format" }
        #expect(format?.fehlt == false)
    }
}

/// Auftrag D6, Punkt 2: die Zahl in einer Nebenzeile steht fett.
@Suite("Design Runde 7: Zahlen in Nebenzeilen fett")
struct ZahlenSatzTests {
    static func fett(_ zeile: String) -> [String] {
        ZahlenSatz.teile(zeile).filter(\.fett).map(\.text)
    }

    @Test("Die Zahl ist fett, der Rest nicht; aneinandergehängt ergeben die Stücke die Zeile")
    func zahlFett() {
        let zeilen = ["+429 in 7 Tagen", "+18 % zur Vorwoche", "Ø 1.949 am Tag", "1.200 → 1.230", "in 7 Tagen", ZahlenText.fehlt, "Ø " + ZahlenText.fehlt]
        for zeile in zeilen {
            #expect(ZahlenSatz.teile(zeile).map(\.text).joined() == zeile)
        }
        #expect(Self.fett("+429 in 7 Tagen").joined().contains("+429"))
        #expect(!Self.fett("+429 in 7 Tagen").joined().contains("7"))
        #expect(Self.fett("+18 % zur Vorwoche").joined().contains("%"))
        #expect(Self.fett("Ø 1.949 am Tag").joined().contains("1.949"))
        #expect(!Self.fett("Ø 1.949 am Tag").joined().contains("Ø"))
        #expect(Self.fett("1.200 → 1.230").count >= 1)
        #expect(!Self.fett("1.200 → 1.230").joined().contains("→"))
        #expect(Self.fett(ZahlenText.fehlt).isEmpty)
    }

    @Test("Die Zeilen des Dashboards und des Verlaufs enthalten ihre Zahl in einem fetten Stück")
    func zeilenDerSeiten() {
        let zeile = "+429 in 7 Tagen"
        let fettes = ZahlenSatz.teile(zeile).first { $0.fett }
        #expect(fettes != nil)
        #expect(zeile.hasPrefix(fettes?.text ?? "?"))
    }
}

/// Auftrag D6, Punkt 3: Achsen mit 3 bis 4 Hilfslinien, Zahl links, Datum unten.
@Suite("Design Runde 7: Achsen des Verlaufs")
struct VerlaufAchseTests {
    static let heute = Kalendertag(text: "2026-12-10")!

    @Test("Jede Spanne ab 2 bekommt 3 oder 4 Hilfslinien: aufsteigend, innerhalb der Grenzen")
    func dreiBisVierLinien() {
        var spannen: [(Int, Int)] = [(0, 2), (0, 3), (0, 87), (0, 1000), (0, 2910), (0, 30_000), (11_000, 12_400), (1190, 1230), (900, 1_000_000)]
        for niedrig in stride(from: 0, to: 400, by: 37) {
            for breite in stride(from: 2, to: 900, by: 53) { spannen.append((niedrig, niedrig + breite)) }
        }
        for (niedrig, hoch) in spannen {
            let werte = VerlaufAchse.werte(niedrigster: niedrig, hoechster: hoch)
            #expect((3...4).contains(werte.count))
            #expect(werte == werte.sorted())
            #expect(werte.allSatisfy { $0 >= niedrig && $0 <= hoch })
        }
        #expect(VerlaufAchse.werte(niedrigster: 500, hoechster: 500) == [500])
    }

    @Test("Aufrufe: die Achse beginnt bei 0, jede Linie liegt innerhalb des Diagramms und passt zur Balkenhöhe")
    func aufrufeAchse() throws {
        let tage = (0..<10).map { TagesAufrufe(tag: Self.heute.plus(tage: $0 - 9), aufrufe: 400 + ($0 * 977) % 2500) }
        let verlauf = Uebersicht.verlauf(UebersichtZahlen(tage: tage), auswahl: .gesamt, zeitraum: .tage30, heute: Self.heute)
        let achse = verlauf.aufrufeAchse
        #expect((3...4).contains(achse.count))
        let unterste = try #require(achse.first)
        #expect(unterste.promille == 0)
        #expect(achse.allSatisfy { $0.promille >= 0 && $0.promille <= 1000 })
        #expect(achse.map(\.promille) == achse.map(\.promille).sorted())
        let hoechster = try #require(verlauf.punkte.map(\.aufrufe).max())
        let oberste = try #require(achse.last)
        // Die oberste Linie liegt auf der Höhe des Balkens mit dem Wert der Linie (Rundung auf Promille).
        let linienWert = try #require(VerlaufAchse.werte(niedrigster: 0, hoechster: hoechster).last)
        #expect(oberste.promille == (linienWert * 1000 + hoechster / 2) / hoechster)
    }

    @Test("Follower: Linien zwischen niedrigstem und höchstem Stand; ohne Stand keine Achse")
    func followerAchse() throws {
        let reihe = PlattformFollower(plattform: .youtube, tage: (0..<10).map {
            TagesFollower(tag: Self.heute.plus(tage: $0 - 9), follower: 11_000 + $0 * 140)
        })
        let verlauf = Uebersicht.verlauf(UebersichtZahlen(followerTage: [reihe]), auswahl: .gesamt, zeitraum: .tage30, heute: Self.heute)
        let achse = verlauf.followerAchse
        #expect((3...4).contains(achse.count))
        #expect(achse.allSatisfy { $0.promille >= 0 && $0.promille <= 1000 })
        let leer = Uebersicht.verlauf(UebersichtZahlen(), auswahl: .gesamt, zeitraum: .tage30, heute: Self.heute)
        #expect(leer.followerAchse.isEmpty)
        #expect(leer.aufrufeAchse.isEmpty)
    }

    @Test("Das Datum unten: erster, mittlerer und letzter Punkt; der erste trägt den Anfang, der letzte heute")
    func datumMarken() throws {
        let tage = (0..<10).map { TagesAufrufe(tag: Self.heute.plus(tage: $0 - 9), aufrufe: 1000 + $0) }
        let verlauf = Uebersicht.verlauf(UebersichtZahlen(tage: tage), auswahl: .gesamt, zeitraum: .tage30, heute: Self.heute)
        let marken = verlauf.datumMarken
        #expect(marken.count == 3)
        #expect(marken.first?.stelle == 0)
        #expect(marken.first?.text == verlauf.vonText)
        #expect(marken.last?.stelle == verlauf.punkte.count - 1)
        #expect(marken.last?.text == verlauf.bisText)
        #expect(marken.map(\.stelle) == marken.map(\.stelle).sorted())
    }
}


/// Auftrag D6, Punkt 6: der Tab Dreh. Punkte je Tag, die sechs Stände, der Wochenkopf in zwei Zeilen und die Zahl je Format.
@Suite("Design Runde 7: Tab Dreh – Punkte je Tag, sechs Stände, Wochenkopf, Format-Zahl")
struct DrehTabRunde7Tests {
    static let heute = K.tag("2026-12-10")

    // MARK: Punkte je Tag

    // Die Regel „Punkte je Tag“ (Version 7: bis 3 in einer Reihe, ab 7 fünf und „+N“) ist durch D8 abgelöst:
    // 2 × 2 normal, 3 × 3 am gewählten Tag. Ihre Tests stehen in `D8DrehTests`.

    @Test("Ein Video im Verzug steht immer unter den sichtbaren Punkten, auch an einem vollen Tag; das „!“ an der Zahl bleibt dem älteren Verzug")
    func verzugZuerst() throws {
        var videos = (0..<8).map { K.video("V" + String($0), termin: "2026-12-11") }
        videos.append(K.video("Spät", termin: "2026-12-11"))
        let liste = DrehUebersicht.eintraege(videos: videos, staende: [:], formate: [], heute: Self.heute)
        var verzug = try #require(liste.last)
        verzug.verzugTage = 3
        let gemischt = Array(liste.dropLast()) + [verzug]
        let punkte = DrehUebersicht.TagesPunkte(gemischt)
        #expect(punkte.sichtbar.first?.video.id == verzug.video.id)
        #expect(punkte.sichtbar.count == DrehUebersicht.TagesPunkte.sichtbarMax(gewaehlt: false))
        let alt = K.video("Alt", termin: "2026-11-30")
        let altListe = DrehUebersicht.eintraege(videos: [alt], staende: [:], formate: [], heute: Self.heute)
        let woche = DrehUebersicht.woche(mit: Self.heute, eintraege: altListe, heute: Self.heute)
        let heuteFeld = try #require(woche.tage.first { $0.istHeute })
        #expect(heuteFeld.hatVerzug)
        #expect(heuteFeld.verzugAnDerZahl)
        let alteWoche = DrehUebersicht.woche(mit: K.tag("2026-11-30"), eintraege: altListe, heute: Self.heute)
        let amTag = try #require(alteWoche.tage.first { $0.tag == K.tag("2026-11-30") })
        #expect(amTag.hatVerzug)
        #expect(!amTag.verzugAnDerZahl)
    }

    // MARK: Sechs Stände

    @Test("D9: Fünf Zeichen: geplant, in Bearbeitung (Dreh + Schnitt), fertig, online, Verzug (nur ohne Beginn)")
    func sechsStaende() {
        let gestern = Self.heute.plus(tage: -1)
        let morgen = Self.heute.plus(tage: 1)
        #expect(DrehUebersicht.zeichen(stand: .geplant, termin: morgen, heute: Self.heute) == .geplant)
        #expect(DrehUebersicht.zeichen(stand: .teilsGedreht, termin: morgen, heute: Self.heute) == .inBearbeitung)
        #expect(DrehUebersicht.zeichen(stand: .gedreht, termin: morgen, heute: Self.heute) == .inBearbeitung)
        #expect(DrehUebersicht.zeichen(stand: .imSchnitt, termin: morgen, heute: Self.heute) == .inBearbeitung)
        #expect(DrehUebersicht.zeichen(stand: .imSchnitt, termin: morgen, heute: Self.heute, bildStand: .fertig) == .fertig)
        #expect(DrehUebersicht.zeichen(stand: .imSchnitt, termin: morgen, heute: Self.heute, bildStand: .wartet) == .fertig)
        #expect(DrehUebersicht.zeichen(stand: .online, termin: morgen, heute: Self.heute, bildStand: .online) == .online)
        #expect(DrehUebersicht.zeichen(stand: .geplant, termin: gestern, heute: Self.heute) == .verzug)
        #expect(DrehUebersicht.zeichen(stand: .imSchnitt, termin: gestern, heute: Self.heute, bildStand: .fertig) == .fertig)
        #expect(!DrehUebersicht.imVerzug(stand: .imSchnitt, termin: gestern, heute: Self.heute, bildStand: .fertig))
        #expect(!DrehUebersicht.imVerzug(stand: .online, termin: gestern, heute: Self.heute, bildStand: .online))
        #expect(DrehZeichen.allCases.count == 5)
        #expect(Set(DrehZeichen.allCases.map(\.wort)).count == DrehZeichen.allCases.count)
        #expect(DrehUebersicht.legende == DrehZeichen.allCases)
    }

    @Test("Das Bild „fertig“ aus dem Bestand macht den Eintrag im Tab Dreh zu „fertig“")
    func fertigAusDemBestand() throws {
        let video = K.video("Fertig", termin: "2026-12-12")
        let ohne = DrehUebersicht.eintraege(videos: [video], staende: [video.id: .imSchnitt], formate: [], heute: Self.heute)
        #expect(ohne.first?.zeichen == .inBearbeitung)
        let mit = DrehUebersicht.eintraege(
            videos: [video], staende: [video.id: .imSchnitt], bildStaende: [video.id: .fertig], formate: [], heute: Self.heute)
        #expect(mit.first?.zeichen == .fertig)
    }

    // MARK: Wochenkopf

    @Test("Wochenkopf in zwei Zeilen: „KW 50“ und „7.–13. Dez.“; zusammen ergeben sie den alten Kopf")
    func wochenKopf() {
        let woche = DrehUebersicht.woche(mit: Self.heute, eintraege: [], heute: Self.heute)
        #expect(woche.kwText == KalenderText.woche(Self.heute.kalenderwoche.woche))
        #expect(woche.spanneText == KalenderText.wochenSpanne(montag: Self.heute.montag, sonntag: Self.heute.montag.plus(tage: 6)))
        #expect(woche.kopf == woche.kwText + " · " + woche.spanneText)
        let zeilen = RhythmusAnsicht.kopfZeilen(ansicht: .woche, bezug: Self.heute)
        #expect(zeilen.gross == woche.kwText)
        #expect(zeilen.klein == woche.spanneText)
        let monat = RhythmusAnsicht.kopfZeilen(ansicht: .monat, bezug: Self.heute)
        #expect(monat.gross == KalenderText.monatsKopf(jahr: Self.heute.jahr, monat: Self.heute.monat))
        #expect(monat.klein == nil)
    }

    // MARK: Zahl je Format

    @Test("Zahl je Format: mit Takt „erledigt/Ziel“, sonst die Videos dieser Woche; „Zuletzt dran“ nur beim jüngsten Dreh")
    func formatZahl() throws {
        let d = DesignRunde6Tests.format("60 Days", "D", .violett)
        let s = DesignRunde6Tests.format("Shorts", "S", .pink)
        let dieseWoche = K.video("Diese", formatId: s.id, folgeNummer: 1, posts: [K.post(.youtube, "2026-12-08T10:00:00.000Z")])
        let vorher = K.video("Vorher", formatId: s.id, folgeNummer: 2, posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")])
        let drehD = Dreh(
            videoId: dieseWoche.id, nummer: 1, art: .teilFuerTeil, teilIds: [], start: K.zeit("2026-12-09T12:00:00.000Z"))
        let ohneTakt = DrehUebersicht.aktivitaeten(
            formate: [d, s], videos: [dieseWoche, vorher], drehs: [drehD], heute: Self.heute)
        #expect(ohneTakt[0].zahl == "0")
        #expect(ohneTakt[1].zahl == String(ohneTakt[1].dieseWoche))
        #expect(ohneTakt[1].dieseWoche == 1)
        #expect(ohneTakt[1].zahlEinheit == DrehUebersicht.zahlEinheitWoche)
        let zeile = TaktZeile(
            formatId: d.id, name: d.name, erledigt: 2, ziel: 3, zeitraum: .woche,
            von: Zeitpunkt(millisekunden: 0), bis: Zeitpunkt(millisekunden: 1))
        let monatsZeile = TaktZeile(
            formatId: s.id, name: s.name, erledigt: 1, ziel: 4, zeitraum: .monat,
            von: Zeitpunkt(millisekunden: 0), bis: Zeitpunkt(millisekunden: 1))
        let mitTakt = DrehUebersicht.aktivitaeten(
            formate: [d, s], videos: [dieseWoche, vorher], drehs: [drehD], heute: Self.heute, takt: [zeile, monatsZeile])
        #expect(mitTakt[0].zahl == zeile.erledigt.description + "/" + zeile.ziel.description)
        #expect(mitTakt[0].zahlEinheit == DrehUebersicht.zahlEinheitWoche)
        #expect(mitTakt[1].zahl == monatsZeile.erledigt.description + "/" + monatsZeile.ziel.description)
        #expect(mitTakt[1].zahlEinheit == DrehUebersicht.zahlEinheitMonat)
        // Der Dreh gehört zu einem Video des Formats „Shorts“: Nur dieses Format ist zuletzt dran.
        #expect(mitTakt.filter(\.istZuletztDran).map(\.kuerzel) == ["S"])
        #expect(mitTakt[1].zuletztMarke == DrehUebersicht.zuletztMarke)
        #expect(mitTakt[0].zuletztMarke == nil)
        #expect(mitTakt[0].vorlesetext.contains(d.name))
    }
}
