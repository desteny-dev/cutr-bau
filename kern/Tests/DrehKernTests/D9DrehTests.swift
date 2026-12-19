import Foundation
import Testing
@testable import DrehKern

/// Auftrag D9, Dreh: Die Ringe gehören zur Woche, die oben gewählt ist; der Titel der Liste des geöffneten Tags.
/// Erwartet wird, was der Kern selbst liefert (vorher/nachher), keine im Kopf gerechneten Zahlen.
@Suite("D9 Dreh: Ringe der gewählten Woche, Titel des Tags")
struct D9DrehTests {
    static let heute = K.tag("2026-12-10")
    /// Ein Tag zwei Wochen vor heute (eine andere Woche).
    static let frueher = K.tag("2026-11-26")

    @Test("Ring-Zeitpunkt: heute gilt jetzt; an einem anderen Tag dessen Beginn, der in diesem Tag liegt")
    func ringZeitpunkt() {
        let jetzt = K.zeit("2026-12-10T15:30:00.000Z")
        let amTag = DrehUebersicht.ringZeitpunkt(bezug: Self.heute, heute: Self.heute, jetzt: jetzt)
        #expect(amTag == jetzt)
        let anders = DrehUebersicht.ringZeitpunkt(bezug: Self.frueher, heute: Self.heute, jetzt: jetzt)
        let tag = Kalendertag(zeitpunkt: anders, zeitzone: Takt.standardZeitzone)
        #expect(tag == Self.frueher)
    }

    @Test("Ringe der gewählten Woche: die Zahl ohne Takt zählt die gewählte Woche, „zuletzt gedreht“ bleibt von heute aus")
    func ringeDerGewaehltenWoche() {
        let s = DesignRunde6Tests.format("Shorts", "S", .pink)
        // In der gewählten Woche (23.–29.11.) zwei Videos online, in der Woche von heute (7.–13.12.) eins.
        let damals = K.video("Damals", formatId: s.id, folgeNummer: 1, posts: [K.post(.youtube, "2026-11-25T10:00:00.000Z")])
        let damalsAuch = K.video("Damals 2", formatId: s.id, folgeNummer: 2, posts: [K.post(.youtube, "2026-11-27T10:00:00.000Z")])
        let jetztOnline = K.video("Jetzt", formatId: s.id, folgeNummer: 3, posts: [K.post(.youtube, "2026-12-08T10:00:00.000Z")])
        let dreh = Dreh(
            videoId: jetztOnline.id, nummer: 1, art: .teilFuerTeil, teilIds: [], start: K.zeit("2026-12-09T12:00:00.000Z"))
        let videos = [damals, damalsAuch, jetztOnline]
        let ohneBezug = DrehUebersicht.aktivitaeten(formate: [s], videos: videos, drehs: [dreh], heute: Self.heute)
        let mitBezugHeute = DrehUebersicht.aktivitaeten(
            formate: [s], videos: videos, drehs: [dreh], heute: Self.heute, bezug: Self.heute)
        let gewaehlt = DrehUebersicht.aktivitaeten(
            formate: [s], videos: videos, drehs: [dreh], heute: Self.heute, bezug: Self.frueher)
        let alsHeute = DrehUebersicht.aktivitaeten(formate: [s], videos: videos, drehs: [dreh], heute: Self.frueher)
        // Ohne gewählten Tag bleibt alles wie bisher.
        #expect(mitBezugHeute == ohneBezug)
        // Die Woche des gewählten Tags zählt, als wäre er heute …
        #expect(gewaehlt[0].dieseWoche == alsHeute[0].dieseWoche)
        #expect(gewaehlt[0].zahl == alsHeute[0].zahl)
        // … und ist eine andere Zahl als in der Woche von heute.
        #expect(gewaehlt[0].dieseWoche != ohneBezug[0].dieseWoche)
        #expect(gewaehlt[0].zahl != ohneBezug[0].zahl)
        // „Zuletzt gedreht“ und „online in 30 Tagen“ rechnen weiter von heute aus.
        #expect(gewaehlt[0].zuletztText == ohneBezug[0].zuletztText)
        #expect(gewaehlt[0].onlineLetzte30 == ohneBezug[0].onlineLetzte30)
    }

    @Test("Ringe der gewählten Woche mit Takt: die Takt-Zeilen für den Ring-Zeitpunkt zählen die Posts dieser Woche")
    func taktDerGewaehltenWoche() {
        let s = DesignRunde6Tests.format("Shorts", "S", .pink)
        let kanal = Kanal(id: K.kanal, name: "Nathan", spracheVideos: "de")
        let damals = K.video("Damals", formatId: s.id, folgeNummer: 1, posts: [K.post(.youtube, "2026-11-25T10:00:00.000Z")])
        let jetzt = K.zeit("2026-12-10T15:30:00.000Z")
        let zeitpunkt = DrehUebersicht.ringZeitpunkt(bezug: Self.frueher, heute: Self.heute, jetzt: jetzt)
        let gewaehlt = Takt.zeilen(kanal: kanal, formate: [s], videos: [damals], jetzt: zeitpunkt)
        let vonHeute = Takt.zeilen(kanal: kanal, formate: [s], videos: [damals], jetzt: jetzt)
        #expect(gewaehlt.first?.erledigt == 1)
        #expect(vonHeute.first?.erledigt == 0)
        let ringe = DrehUebersicht.aktivitaeten(
            formate: [s], videos: [damals], drehs: [], heute: Self.heute, takt: gewaehlt, bezug: Self.frueher)
        let ziel = gewaehlt.first?.ziel ?? 0
        let erwartet = FormatRing.fuellung(erledigt: 1, ziel: ziel)
        #expect(ringe[0].fuellung == erwartet)
    }

    @Test("Titel des geöffneten Tags: heute „Heute, …“, sonst der Wochentag ausgeschrieben, Tag und Monat")
    func tagesTitel() {
        let amHeute = DrehUebersicht.tagesTitel(Self.heute, heute: Self.heute)
        #expect(amHeute == "Heute, 10. Dezember")
        let frueher = DrehUebersicht.tagesTitel(Self.frueher, heute: Self.heute)
        let wochentag = KalenderText.wochentageLang[Self.frueher.wochentag]
        #expect(frueher.hasPrefix(wochentag))
        #expect(frueher.hasSuffix(", 26. November"))
    }
}
