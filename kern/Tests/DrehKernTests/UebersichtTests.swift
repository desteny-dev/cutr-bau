import Foundation
import Testing
@testable import DrehKern

@Suite("Übersicht auf Start: Aufrufe, Follower, Als Nächstes")
struct UebersichtTests {
    /// Donnerstag, 10.12.2026.
    static let heute = Kalendertag(jahr: 2026, monat: 12, tag: 10)

    /// Aufrufe je Tag bis heute, der älteste Tag zuerst (der letzte Wert ist heute).
    static func tage(_ werte: [Int]) -> [TagesAufrufe] {
        var tage: [TagesAufrufe] = []
        for (index, wert) in werte.enumerated() {
            let tag = heute.plus(tage: index - (werte.count - 1))
            tage.append(TagesAufrufe(tag: tag, aufrufe: wert))
        }
        return tage
    }

    // MARK: Aufrufe

    @Test("Die Karte zeigt immer 7 Säulen, die letzte ist heute, fehlende Tage zählen 0")
    func siebenSaeulen() {
        let woche = Uebersicht.aufrufe(Self.tage([100, 200, 300]), heute: Self.heute)
        #expect(woche.saeulen.count == Uebersicht.tage)
        #expect(woche.saeulen.first?.tag == Self.heute.plus(tage: -6))
        #expect(woche.saeulen.last?.tag == Self.heute)
        #expect(woche.saeulen.last?.istHeute == true)
        #expect(woche.saeulen.filter(\.istHeute).count == 1)
        #expect(woche.saeulen.map(\.aufrufe) == [0, 0, 0, 0, 100, 200, 300])
        #expect(woche.saeulen.last?.wochentag == KalenderText.wochentage[Self.heute.wochentag])
        #expect(woche.saeulen.last?.aufrufeText == ZahlenText.kurz(300))
    }

    @Test("Die Summe zählt nur die letzten 7 Tage, der höchste Tag hat die volle Höhe")
    func summeUndHoehe() {
        let werte = [50, 60, 70, 80, 90, 100, 110, 10, 20, 30, 40, 50, 60, 80]
        let woche = Uebersicht.aufrufe(Self.tage(werte), heute: Self.heute)
        let letzteSieben = Array(werte.suffix(7))
        let erwartet = letzteSieben.reduce(0, +)
        #expect(woche.summe == erwartet)
        #expect(woche.summeText == ZahlenText.genau(erwartet))
        #expect(woche.saeulen.map(\.aufrufe) == letzteSieben)
        #expect(woche.saeulen.last?.anteilPromille == 1000)
        #expect(woche.saeulen.first?.anteilPromille == 125)
        #expect(woche.saeulen.map(\.anteilPromille).max() == 1000)
    }

    @Test("Ohne Aufrufe sind alle Säulen 0 hoch, mehrere Einträge eines Tags werden addiert")
    func leerUndDoppelt() {
        let leer = Uebersicht.aufrufe([], heute: Self.heute)
        #expect(leer.summe == 0)
        #expect(leer.saeulen.count == Uebersicht.tage)
        #expect(leer.saeulen.map(\.anteilPromille).max() == 0)
        #expect(leer.veraenderungText == nil)
        let doppelt = [
            TagesAufrufe(tag: Self.heute, aufrufe: 40),
            TagesAufrufe(tag: Self.heute, aufrufe: 60),
        ]
        #expect(Uebersicht.aufrufe(doppelt, heute: Self.heute).saeulen.last?.aufrufe == 100)
    }

    @Test("Die Veränderung vergleicht mit den 7 Tagen davor")
    func veraenderung() {
        let zehn = Array(repeating: 10, count: 7)
        let zwanzig = Array(repeating: 20, count: 7)
        let nichts = Array(repeating: 0, count: 7)
        let doppelt = Uebersicht.aufrufe(Self.tage(zehn + zwanzig), heute: Self.heute)
        #expect(doppelt.veraenderungText == "+100 % zur Vorwoche")
        let gleich = Uebersicht.aufrufe(Self.tage(zehn + zehn), heute: Self.heute)
        #expect(gleich.veraenderungText == "±0 % zur Vorwoche")
        let halb = Uebersicht.aufrufe(Self.tage(zwanzig + zehn), heute: Self.heute)
        #expect(halb.veraenderungText == "−50 % zur Vorwoche")
        // Ohne Zahlen der Vorwoche (oder mit 0 dort) steht nichts da.
        let ohne = Uebersicht.aufrufe(Self.tage(zehn), heute: Self.heute)
        #expect(ohne.veraenderungText == nil)
        let ausNull = Uebersicht.aufrufe(Self.tage(nichts + zehn), heute: Self.heute)
        #expect(ausNull.veraenderungText == nil)
    }

    // MARK: Texte

    @Test("Zahlen mit Vorzeichen: +120, −8, ±0, ohne Wert –")
    func vorzeichen() {
        #expect(Uebersicht.vorzeichenText(120) == "+120")
        #expect(Uebersicht.vorzeichenText(-8) == "−8")
        #expect(Uebersicht.vorzeichenText(0) == "±0")
        #expect(Uebersicht.vorzeichenText(nil) == ZahlenText.fehlt)
        #expect(Uebersicht.vorzeichenText(1200) == "+" + ZahlenText.kurz(1200))
    }

    @Test("Genaue Zahlen haben einen Tausender-Punkt")
    func genau() {
        #expect(ZahlenText.genau(0) == "0")
        #expect(ZahlenText.genau(999) == "999")
        #expect(ZahlenText.genau(1000) == "1.000")
        #expect(ZahlenText.genau(13_640) == "13.640")
        #expect(ZahlenText.genau(1_234_567) == "1.234.567")
        #expect(ZahlenText.genau(-1200) == "−1.200")
    }

    @Test("Follower stehen im Kurz-Format, der Zuwachs mit Vorzeichen")
    func follower() {
        let stand = FollowerStand(plattform: .youtube, follower: 12_400, zuwachs: 120)
        #expect(stand.followerText == ZahlenText.kurz(12_400))
        #expect(stand.zuwachsText == "+120")
        #expect(FollowerStand(plattform: .tiktok, follower: 5).zuwachsText == ZahlenText.fehlt)
    }

    @Test("Ein Tag von heute aus: Heute, Morgen, Wochentag, sonst mit Datum")
    func tagText() {
        let heute = Self.heute
        #expect(KalenderText.tag(heute, heute: heute) == "Heute")
        #expect(KalenderText.tag(heute.plus(tage: 1), heute: heute) == "Morgen")
        #expect(KalenderText.tag(heute.plus(tage: 2), heute: heute) == KalenderText.wochentage[5])
        #expect(KalenderText.tag(Kalendertag(jahr: 2026, monat: 12, tag: 24), heute: heute) == "Do 24.12.")
        #expect(KalenderText.tag(Kalendertag(jahr: 2026, monat: 12, tag: 9), heute: heute) == "Mi 9.12.")
    }

    @Test("Die Kalenderwoche heißt „KW 50“, der Kopf der Woche beginnt damit")
    func wocheText() {
        let heute = Self.heute
        let woche = heute.kalenderwoche.woche
        #expect(KalenderText.woche(50) == "KW 50")
        let kopf = KalenderText.wochenKopf(
            montag: heute.montag, sonntag: heute.montag.plus(tage: 6), kalenderwoche: woche)
        #expect(kopf.hasPrefix(KalenderText.woche(woche) + " · "))
    }

    @Test("Aufklapp-Zeile: „1 weiteres“, sonst „n weitere“")
    func weitere() {
        #expect(AlsNaechstes.weitereText(1) == "1 weiteres")
        #expect(AlsNaechstes.weitereText(3) == "3 weitere")
    }

    // MARK: Als Nächstes

    @Test("Auf jeden Stand folgt genau ein Schritt, nach Online keiner")
    func schritte() {
        #expect(NaechsterSchritt.nach(stand: .idee) == .planen)
        #expect(NaechsterSchritt.nach(stand: .geplant) == .drehen)
        #expect(NaechsterSchritt.nach(stand: .teilsGedreht) == .drehen)
        #expect(NaechsterSchritt.nach(stand: .gedreht) == .uebergabe)
        #expect(NaechsterSchritt.nach(stand: .imSchnitt) == .online)
        #expect(NaechsterSchritt.nach(stand: .online) == nil)
        // Ein Short stammt aus einem Langvideo: Er wird nur noch online eingetragen.
        #expect(NaechsterSchritt.nach(stand: .idee, stammtAusAnderemVideo: true) == .online)
        #expect(NaechsterSchritt.nach(stand: .online, stammtAusAnderemVideo: true) == nil)
        #expect(NaechsterSchritt.drehen.titel == "Drehen")
    }

    @Test("Day 13: als Nächstes stehen die vier Videos ohne Post, das mit dem frühesten Termin zuerst")
    func alsNaechstesDay13() throws {
        let day13 = try Day13.laden()
        let plaene = Array(day13.plaene.values)
        let eintraege = AlsNaechstes.eintraege(videos: day13.alleVideos, plaene: plaene, heute: Self.heute)
        #expect(eintraege.map { day13.name($0.video) } == ["day13", "day12_short2", "day14", "einzeln3"])
        let erster = try #require(eintraege.first)
        #expect(erster.stand == Stand.von(video: day13.video("day13"), plan: day13.plaene["day13"]))
        #expect(erster.schritt == NaechsterSchritt.nach(stand: erster.stand))
        #expect(erster.terminText == "Heute")
        // Der Short wird nur noch online eingetragen.
        #expect(eintraege[1].schritt == .online)
        #expect(eintraege[1].terminText == "Morgen")
        // Ohne Termin steht kein Tag da.
        #expect(eintraege.last?.terminText == nil)
        #expect(eintraege.last?.schritt == .planen)
        // Kein Eintrag ist online.
        #expect(eintraege.allSatisfy { $0.video.posts.isEmpty })
    }

    @Test("Videos im Papierkorb und Videos mit Post stehen nicht in Als Nächstes")
    func ohnePapierkorbUndOnline() throws {
        let day13 = try Day13.laden()
        let plaene = Array(day13.plaene.values)
        let vorher = AlsNaechstes.eintraege(videos: day13.alleVideos, plaene: plaene, heute: Self.heute)
        var geloescht = day13.video("day14")
        geloescht.geloeschtAm = Day13.jetzt
        var gepostet = day13.video("einzeln3")
        gepostet.posts = [Post(plattform: .youtube, zeit: Day13.jetzt)]
        let videos = day13.alleVideos.map { video -> Video in
            if video.id == geloescht.id { return geloescht }
            if video.id == gepostet.id { return gepostet }
            return video
        }
        let nachher = AlsNaechstes.eintraege(videos: videos, plaene: plaene, heute: Self.heute)
        #expect(nachher.count == vorher.count - 2)
        let nachherIds = nachher.map(\.video.id)
        #expect(!nachherIds.contains(geloescht.id))
        #expect(!nachherIds.contains(gepostet.id))
    }

    @Test("Ohne Termin kommt das zuletzt angelegte Video zuerst, mit Termin immer davor")
    func reihenfolge() {
        let kanal = Kennung()
        let alt = Video(kanalId: kanal, titel: "Alt", angelegtAm: Zeitpunkt(millisekunden: 1000))
        let neu = Video(kanalId: kanal, titel: "Neu", angelegtAm: Zeitpunkt(millisekunden: 2000))
        let mitTermin = Video(
            kanalId: kanal, titel: "Termin", termin: Self.heute.plus(tage: 30),
            angelegtAm: Zeitpunkt(millisekunden: 0))
        let ueberfaellig = Video(
            kanalId: kanal, titel: "Überfällig", termin: Self.heute.plus(tage: -1),
            angelegtAm: Zeitpunkt(millisekunden: 0))
        let eintraege = AlsNaechstes.eintraege(
            videos: [alt, neu, mitTermin, ueberfaellig], plaene: [], heute: Self.heute)
        #expect(eintraege.map(\.video.titel) == ["Überfällig", "Termin", "Neu", "Alt"])
        #expect(eintraege.map(\.schritt) == [.planen, .planen, .planen, .planen])
    }
}
