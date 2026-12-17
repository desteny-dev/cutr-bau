import Foundation
import Testing
@testable import DrehKern

/// Auftrag D2: Plattform-Filter, Stand am Bild, Format-Kacheln. Alles erfunden.
@Suite("Design Runde 3: Filter, Bild-Stand, Format-Kacheln")
struct DesignRunde3Tests {
    static let heute = Kalendertag(jahr: 2026, monat: 12, tag: 10)

    static func tage(_ werte: [Int]) -> [TagesAufrufe] {
        var liste: [TagesAufrufe] = []
        for (index, wert) in werte.enumerated() {
            liste.append(TagesAufrufe(tag: heute.plus(tage: index - (werte.count - 1)), aufrufe: wert))
        }
        return liste
    }

    static var zahlen: UebersichtZahlen {
        UebersichtZahlen(
            follower: [
                FollowerStand(plattform: .youtube, follower: 12_400, zuwachs: 120),
                FollowerStand(plattform: .instagram, follower: 8_900, zuwachs: 64),
                FollowerStand(plattform: .tiktok, follower: 3_100, zuwachs: nil),
            ],
            tage: tage([100, 100, 100, 100, 100, 100, 700]),
            plattformTage: [
                PlattformAufrufe(plattform: .youtube, tage: tage([60, 60, 60, 60, 60, 60, 400])),
                PlattformAufrufe(plattform: .instagram, tage: tage([30, 30, 30, 30, 30, 30, 200])),
                PlattformAufrufe(plattform: .tiktok, tage: tage([10, 10, 10, 10, 10, 10, 100])),
            ])
    }

    // MARK: Auswahl

    @Test("Die Auswahl: Gesamt, dann nur Plattformen mit Zahlen in fester Reihenfolge")
    func optionen() {
        let liste = ZahlenAuswahl.optionen(verbunden: [.tiktok, .youtube, .tiktok])
        #expect(liste == [.gesamt, .plattform(.youtube), .plattform(.tiktok)])
        #expect(Self.zahlen.auswahlOptionen.count == 4)
        #expect(ZahlenAuswahl.optionen(verbunden: []) == [.gesamt])
    }

    @Test("Weiter springt durch die Reihe und beginnt nach der letzten wieder bei Gesamt")
    func naechste() {
        let liste = Self.zahlen.auswahlOptionen
        var stelle = ZahlenAuswahl.gesamt
        var besucht: [ZahlenAuswahl] = []
        for _ in 0..<liste.count {
            stelle = stelle.naechste(in: liste)
            besucht.append(stelle)
        }
        #expect(besucht.last == .gesamt)
        #expect(besucht.first == .plattform(.youtube))
        #expect(ZahlenAuswahl.plattform(.pinterest).naechste(in: liste) == .gesamt)
        #expect(ZahlenAuswahl.plattform(.pinterest).gueltig(in: liste) == .gesamt)
        #expect(ZahlenAuswahl.plattform(.tiktok).gueltig(in: liste) == .plattform(.tiktok))
    }

    @Test("Titel der Auswahl sind die Namen der Plattformen")
    func titel() {
        #expect(ZahlenAuswahl.gesamt.titel == "Gesamt")
        #expect(ZahlenAuswahl.plattform(.youtube).titel == Plattform.youtube.name)
        #expect(ZahlenAuswahl.plattform(.tiktok).einzelne == .tiktok)
        #expect(ZahlenAuswahl.gesamt.einzelne == nil)
    }

    // MARK: Sicht

    @Test("Gesamt: Summe aller Plattformen, Vergleich mit der stärksten zuerst, Durchschnitt am Tag")
    func sichtGesamt() {
        let sicht = Uebersicht.sicht(Self.zahlen, auswahl: .gesamt, heute: Self.heute)
        let erwartet = Uebersicht.aufrufe(Self.zahlen.tage, heute: Self.heute)
        #expect(sicht.woche == erwartet)
        #expect(sicht.followerText == ZahlenText.kurz(12_400 + 8_900 + 3_100))
        #expect(sicht.zuwachsText == Uebersicht.vorzeichenText(120 + 64))
        #expect(sicht.vergleich.map(\.plattform) == [.youtube, .instagram, .tiktok])
        #expect(sicht.vergleich.first?.anteilPromille == 1000)
        #expect(sicht.vergleich.first?.aufrufe == 760)
        #expect(sicht.vergleich.first?.aufrufeText == ZahlenText.kurz(760))
        #expect(sicht.vergleich.first?.followerText == ZahlenText.kurz(12_400))
        #expect(sicht.durchschnittText == "Ø " + ZahlenText.genau((erwartet.summe + 3) / 7) + " am Tag")
    }

    @Test("Eine Plattform: nur ihre Follower und Aufrufe, kein Vergleich")
    func sichtEinzeln() {
        let sicht = Uebersicht.sicht(Self.zahlen, auswahl: .plattform(.tiktok), heute: Self.heute)
        let erwartet = Uebersicht.aufrufe(Self.zahlen.plattformTage[2].tage, heute: Self.heute)
        #expect(sicht.auswahl == .plattform(.tiktok))
        #expect(sicht.woche == erwartet)
        #expect(sicht.followerText == ZahlenText.kurz(3_100))
        // Für TikTok gibt es keinen Zuwachs: „–“.
        #expect(sicht.zuwachsText == ZahlenText.fehlt)
        #expect(sicht.vergleich.isEmpty)
    }

    @Test("Eine Auswahl ohne Zahlen fällt auf Gesamt zurück")
    func sichtUnbekannt() {
        let sicht = Uebersicht.sicht(Self.zahlen, auswahl: .plattform(.pinterest), heute: Self.heute)
        #expect(sicht.auswahl == .gesamt)
        #expect(!sicht.vergleich.isEmpty)
    }

    @Test("Ohne Gesamt-Tage zählt die Summe der Plattformen; ohne alles ist die Sicht leer")
    func sichtOhneGesamt() {
        var zahlen = Self.zahlen
        zahlen.tage = []
        let sicht = Uebersicht.sicht(zahlen, auswahl: .gesamt, heute: Self.heute)
        let alle = zahlen.plattformTage.flatMap(\.tage)
        #expect(sicht.woche == Uebersicht.aufrufe(alle, heute: Self.heute))

        let leer = Uebersicht.sicht(UebersichtZahlen(), auswahl: .gesamt, heute: Self.heute)
        #expect(leer.woche.summe == 0)
        #expect(leer.followerText == ZahlenText.fehlt)
        #expect(leer.vergleich.isEmpty)
    }

    // MARK: Takt je Plattform

    @Test("Takt mit Plattform zählt nur Videos, deren erster Post auf dieser Plattform liegt")
    func taktJePlattform() throws {
        let day13 = try Day13.laden()
        var einzeln2 = day13.video("einzeln2")
        einzeln2.posts = [Post(plattform: .youtube, zeit: Zeitpunkt(text: "2026-12-08T10:00:00.000Z")!)]
        let videos = [einzeln2]
        func erledigt(_ plattform: Plattform?) -> [Int] {
            Takt.zeilen(
                kanal: day13.kanal, formate: [], videos: videos, jetzt: Day13.jetzt,
                zeitzone: Day13.wien, plattform: plattform).map(\.erledigt)
        }
        let alle = erledigt(nil)
        #expect(alle == Takt.zeilen(
            kanal: day13.kanal, formate: [], videos: videos, jetzt: Day13.jetzt, zeitzone: Day13.wien).map(\.erledigt))
        #expect(erledigt(.youtube) == alle)
        #expect(erledigt(.tiktok) == [0])
        #expect(einzeln2.ersterPost(auf: .youtube) == einzeln2.ersterPost)
        #expect(einzeln2.ersterPost(auf: .tiktok) == nil)
        #expect(einzeln2.ersterPost(auf: nil) == einzeln2.ersterPost)
    }

    // MARK: Bild-Stand

    @Test("Der Bild-Stand ergibt sich aus dem Stand, der Datei und dem Post; nie von Hand")
    func bildStand() {
        #expect(BildStand.von(stand: .idee, hatDatei: false, postGeplant: false) == .geplant)
        #expect(BildStand.von(stand: .geplant, hatDatei: false, postGeplant: false) == .geplant)
        #expect(BildStand.von(stand: .teilsGedreht, hatDatei: false, postGeplant: false) == .imSchnitt)
        #expect(BildStand.von(stand: .gedreht, hatDatei: false, postGeplant: false) == .imSchnitt)
        #expect(BildStand.von(stand: .imSchnitt, hatDatei: false, postGeplant: false) == .imSchnitt)
        #expect(BildStand.von(stand: .imSchnitt, hatDatei: true, postGeplant: false) == .fertig)
        #expect(BildStand.von(stand: .imSchnitt, hatDatei: true, postGeplant: true) == .wartet)
        #expect(BildStand.von(stand: .imSchnitt, hatDatei: false, postGeplant: true) == .wartet)
        #expect(BildStand.von(stand: .online, hatDatei: true, postGeplant: true) == .online)
        #expect(BildStand.von(stand: .online, hatDatei: false, postGeplant: false) == .online)
    }

    @Test("Aus Post-Blättern und Post-Läufen: nur die des Videos, keine im Papierkorb, nur aktive Läufe")
    func bildStandAusPosten() {
        let video = K.video("A")
        let anderes = K.video("B")
        let datei = Kennung()
        let blatt = PostBlatt(videoId: video.id, dateiId: datei, titel: "A")
        let blattOhneDatei = PostBlatt(videoId: video.id, dateiId: nil, titel: "A")
        let blattImKorb = PostBlatt(videoId: video.id, dateiId: datei, titel: "A", geloeschtAm: Zeitpunkt(millisekunden: 5))
        let aktiv = PostLauf(videoId: video.id, plattform: .youtube, zustand: .bereit, geaendertAm: Zeitpunkt(millisekunden: 1))
        let abgesagt = PostLauf(videoId: video.id, plattform: .youtube, zustand: .abgesagt, geaendertAm: Zeitpunkt(millisekunden: 1))
        let fremd = PostLauf(videoId: anderes.id, plattform: .youtube, zustand: .bereit, geaendertAm: Zeitpunkt(millisekunden: 1))

        func stand(_ blaetter: [PostBlatt], _ laeufe: [PostLauf]) -> BildStand {
            BildStand.von(video: video, stand: .imSchnitt, blaetter: blaetter, laeufe: laeufe)
        }
        #expect(stand([], []) == .imSchnitt)
        #expect(stand([blatt], []) == .fertig)
        #expect(stand([blattOhneDatei], []) == .imSchnitt)
        #expect(stand([blattImKorb], []) == .imSchnitt)
        #expect(stand([blatt], [aktiv]) == .wartet)
        #expect(stand([blatt], [abgesagt]) == .fertig)
        #expect(stand([blatt], [fremd]) == .fertig)
    }

    @Test("Jeder Bild-Stand hat ein Wort und eine eigene Stufe")
    func bildStandWorte() {
        #expect(Set(BildStand.allCases.map(\.stufe)).count == BildStand.allCases.count)
        #expect(Set(BildStand.allCases.map(\.wort)).count == BildStand.allCases.count)
        #expect(Set(BildStand.allCases.map(\.kurzWort)).count == BildStand.allCases.count)
    }

    // MARK: Format-Kacheln

    static func lage(_ titel: String, _ format: Kennung?, _ stand: BildStand, _ aufrufe: Int?) -> VideoLage {
        VideoLage(video: K.video(titel, formatId: format), bildStand: stand, aufrufe: aufrufe)
    }

    @Test("Kachel: Anzahl, Stände, Leistung kommen aus den Videos des Formats")
    func kachel() {
        let format = Kennung()
        let lagen = [
            Self.lage("A", format, .online, 1000),
            Self.lage("B", format, .online, 2000),
            Self.lage("C", format, .geplant, nil),
            Self.lage("D", format, .wartet, nil),
            Self.lage("fremd", Kennung(), .online, 9999),
        ]
        let kachel = Formate.kachel(formatId: format, name: "60 Days", lagen: lagen)
        #expect(kachel.anzahl == 4)
        #expect(kachel.anzahlText == "4 Videos")
        #expect(kachel.standText == "2 online · 2 offen")
        #expect(kachel.staende.map(\.bildStand) == [.geplant, .wartet, .online])
        #expect(kachel.staende.map(\.anzahl) == [1, 1, 2])
        #expect(kachel.leistung.summeText == ZahlenText.genau(3000))
        #expect(kachel.leistung.durchschnittText == ZahlenText.kurz(1500))
        #expect(kachel.leistungText == "Ø " + ZahlenText.kurz(1500) + " Aufrufe")
        #expect(kachel.leistung.besteTitel == "B")
        #expect(kachel.leistung.besteText == ZahlenText.kurz(2000))
    }

    @Test("Kachel ohne Videos oder ohne Zahlen sagt das ruhig")
    func kachelLeer() {
        let format = Kennung()
        let leer = Formate.kachel(formatId: format, name: "Neu", lagen: [])
        #expect(leer.anzahlText == "Noch kein Video")
        #expect(leer.standText.isEmpty)
        #expect(leer.leistungText == "Noch keine Aufrufe")
        #expect(leer.leistung.hatZahlen == false)

        let alleOnline = Formate.kachel(formatId: format, name: "N", lagen: [Self.lage("A", format, .online, nil)])
        #expect(alleOnline.standText == "alle online")
        #expect(alleOnline.anzahlText == "1 Video")
        let nurOffen = Formate.kachel(formatId: format, name: "N", lagen: [Self.lage("A", format, .fertig, nil)])
        #expect(nurOffen.standText == "1 offen")
    }

    @Test("Einzeln: Videos ohne Format, Papierkorb zählt nicht")
    func kachelEinzeln() {
        var weg = Self.lage("weg", nil, .online, 5)
        weg.video.geloeschtAm = Zeitpunkt(millisekunden: 9)
        let lagen = [Self.lage("A", nil, .geplant, nil), weg, Self.lage("B", Kennung(), .online, nil)]
        let kachel = Formate.kachel(formatId: nil, name: Formate.nameEinzeln, lagen: lagen)
        #expect(kachel.anzahl == 1)
        #expect(kachel.name == "Einzeln")
    }
}
