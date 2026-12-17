import Foundation
import Testing
@testable import DrehKern

/// Hilfen für die Zahlen-Tests: Beispiele aus `beispiele/zahlen/`, Kurven und Stücke von Hand.
enum ZahlenBau {
    static let ordner: URL = Beispiele.ordner.deletingLastPathComponent().appendingPathComponent("zahlen")

    static func daten(_ name: String) throws -> Data {
        try Data(contentsOf: ordner.appendingPathComponent(name + ".json"))
    }

    static func beispiel(_ name: String) throws -> ZahlenAntwort {
        try Kodierung.lesen(ZahlenAntwort.self, aus: daten(name))
    }

    static func zeit(_ text: String) -> Zeitpunkt { Zeitpunkt(text: text)! }

    /// Kurve mit 100 Stellen: Stelle i (1…100) = i × Dauer ÷ 100, Wert je Stelle.
    static func kurve(dauerMs: Int, _ wert: (Int) -> Int) -> ZuschauerKurve {
        ZuschauerKurve(
            zeit: zeit("2026-12-12T06:00:00.000Z"), dauerMs: dauerMs,
            punkte: (1...100).map { KurvenPunkt(stelleMs: dauerMs * $0 / 100, anteilPromille: wert($0)) })
    }

    /// Wert, der von Stelle `von` bis Stelle `bis` gerade von `a` auf `b` fällt (davor a, danach b).
    static func rampe(_ i: Int, von: Int, bis: Int, _ a: Int, _ b: Int) -> Int {
        if i <= von { return a }
        if i >= bis { return b }
        return a + Int((Double((b - a) * (i - von)) / Double(bis - von)).rounded())
    }

    static func antwort(_ kurve: ZuschauerKurve?, posts: [PostZahlen] = []) -> ZahlenAntwort {
        ZahlenAntwort(videoId: Kennung(), stand: zeit("2026-12-12T17:00:00.000Z"), plattformen: posts, kurve: kurve)
    }

    static func stueck(
        _ id: Kennung, _ titel: String, _ vonS: Int, _ bisS: Int, _ kamera: KameraBuchstabe? = nil,
        saetze: [String] = []
    ) -> FilmStelle {
        FilmStelle(vonMs: vonS * 1000, bisMs: bisS * 1000, teilId: id, titel: titel, saetze: saetze, kamera: kamera)
    }

    /// Day 11 (6:28): die Stücke des Films, wie sie aus dem Rohschnitt kämen (erfunden).
    static let einstieg = Kennung(text: "11111111-1111-4111-8111-111111111111")!
    static let sand = Kennung(text: "22222222-2222-4222-8222-222222222222")!
    static let form = Kennung(text: "33333333-3333-4333-8333-333333333333")!
    static let giessen = Kennung(text: "44444444-4444-4444-8444-444444444444")!
    static let ausblick = Kennung(text: "55555555-5555-4555-8555-555555555555")!
    static let formSaetze = [
        "First I pack the sand around the pattern.",
        "Then I ram it down until it is hard.",
        "Now the top half goes on the bottom half.",
        "Finally I cut the channel for the metal.",
    ]
    static let day11Stellen: [FilmStelle] = [
        stueck(einstieg, "Einstieg", 0, 40, .a),
        stueck(sand, "Sand sieben", 40, 90, .a),
        stueck(sand, "Sand sieben", 90, 135, .b),
        stueck(form, "Form bauen", 135, 215, .c, saetze: formSaetze),
        stueck(giessen, "Gießen", 215, 300, .a),
        stueck(ausblick, "Ausblick", 300, 388, .b),
    ]

    /// 400 s, je 4 s eine Stelle; von 1:40 bis 2:20 fällt der Anteil von 70 % auf 60 %.
    static let abfall100bis140 = kurve(dauerMs: 400_000) { rampe($0, von: 25, bis: 35, 700, 600) }
    static let a = Kennung(text: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa")!
    static let b = Kennung(text: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb")!
}

@Suite("Zahlen: Format, Kennzahlen, Kurve, Auffälligkeit, Post-Zeilen")
struct ZahlenTests {
    typealias Z = ZahlenBau

    // MARK: Kurz-Format

    @Test("Kurz-Format: 0–999 genau")
    func kurzKlein() {
        #expect(ZahlenText.kurz(0) == "0")
        #expect(ZahlenText.kurz(34) == "34")
        #expect(ZahlenText.kurz(999) == "999")
    }

    @Test("Kurz-Format: 1 000 bis 9 999 mit einer Stelle nach dem Komma, kaufmännisch")
    func kurzTausend() {
        #expect(ZahlenText.kurz(1000) == "1k")
        #expect(ZahlenText.kurz(1249) == "1,2k")
        #expect(ZahlenText.kurz(1250) == "1,3k")
        #expect(ZahlenText.kurz(4130) == "4,1k")
        // Gerundet 10,0k: rutscht in die nächste Stufe.
        #expect(ZahlenText.kurz(9949) == "9,9k")
        #expect(ZahlenText.kurz(9999) == "10k")
    }

    @Test("Kurz-Format: 10 000 bis 999 499 ganze k")
    func kurzZehntausend() {
        #expect(ZahlenText.kurz(10_000) == "10k")
        #expect(ZahlenText.kurz(15_174) == "15k")
        #expect(ZahlenText.kurz(15_500) == "16k")
        #expect(ZahlenText.kurz(999_499) == "999k")
    }

    @Test("Kurz-Format: ab 999 500 Mio, nie „1000k“")
    func kurzMio() {
        #expect(ZahlenText.kurz(999_500) == "1 Mio")
        #expect(ZahlenText.kurz(1_250_000) == "1,3 Mio")
        #expect(ZahlenText.kurz(1_249_999) == "1,2 Mio")
        #expect(ZahlenText.kurz(9_950_000) == "10 Mio")
        #expect(ZahlenText.kurz(12_345_678) == "12 Mio")
    }

    @Test("Fehlender Wert ist „–“, nie 0")
    func kurzFehlt() {
        #expect(ZahlenText.kurz(nil as Int?) == "–")
        #expect(ZahlenText.kurz(0 as Int?) == "0")
    }

    // MARK: Format

    @Test("Beispiel Day 11 lesen und unverändert wieder schreiben")
    func beispielDay11() throws {
        let daten = try Z.daten("day11")
        let antwort = try Kodierung.lesen(ZahlenAntwort.self, aus: daten)
        #expect(antwort.plattformen.map(\.plattform) == [.youtube, .instagram, .tiktok])
        #expect(antwort.kurve?.punkte.count == 100)
        #expect(antwort.kurve?.dauerMs == 388_000)
        // TikTok liefert keine Kommentare: fehlt, nicht 0.
        #expect(antwort.plattformen[2].letzter?.kommentare == nil)
        #expect(antwort.plattformen.allSatisfy { $0.verlauf.last == $0.letzter })
        let zurueck = try Kodierung.schreiben(antwort)
        #expect(try Beispiele.kanonisch(zurueck) == Beispiele.kanonisch(daten))
        #expect(!String(decoding: zurueck, as: UTF8.self).contains("null"))
    }

    // MARK: Kennzahlen

    @Test("Kennzahlen Day 11: 15k Aufrufe · 34 Kommentare · 210 Likes · Ø 3:18")
    func kennzahlenDay11() throws {
        let k = Zahlen.kennzahlen(try Z.beispiel("day11"))
        #expect(k.aufrufe == 15_174)
        #expect([k.aufrufeText, k.kommentareText, k.likesText, k.durchschnittDauerText] == ["15k", "34", "210", "3:18"])
    }

    @Test("Summen: fehlende Werte zählen nicht; fehlt ein Wert überall, steht „–“")
    func summenMitFehlendenWerten() {
        let t = Z.zeit("2026-12-10T10:00:00.000Z")
        let antwort = Z.antwort(nil, posts: [
            PostZahlen(plattform: .youtube, postZeit: t, letzter: Messpunkt(zeit: t, aufrufe: 100, kommentare: 4)),
            PostZahlen(plattform: .tiktok, postZeit: t, letzter: Messpunkt(zeit: t, aufrufe: 50)),
            // Noch kein Messpunkt: zählt nirgends.
            PostZahlen(plattform: .instagram, postZeit: t),
        ])
        let k = Zahlen.kennzahlen(antwort)
        #expect(k.aufrufe == 150)
        #expect(k.kommentare == 4)
        #expect(k.likes == nil)
        #expect(k.likesText == "–")
        #expect(k.durchschnittDauerMs == nil)
        #expect(k.durchschnittDauerText == "–")
    }

    @Test("Ø Dauer = mittlerer Anteil × Dauer, auf Sekunden gezeigt")
    func durchschnittDauer() {
        // Überall 50 %: die Hälfte von 3:20.
        let halb = Z.kurve(dauerMs: 200_000) { _ in 500 }
        #expect(Zahlen.durchschnittDauerMs(halb) == 100_000)
        #expect(Zahlen.kennzahlen(Z.antwort(halb)).durchschnittDauerText == "1:40")
        // Mittel 333,33 ‰ von 6:00 = 120 s.
        let drittel = Z.kurve(dauerMs: 360_000) { $0 <= 50 ? 333 : 334 }
        #expect(Zahlen.durchschnittDauerMs(drittel) == 120_060)
        #expect(Zahlen.kennzahlen(Z.antwort(drittel)).durchschnittDauerText == "2:00")
    }

    @Test("Anteil über 100 %: mehrfach angesehene Stellen")
    func anteilUeber100() {
        let kurve = Z.kurve(dauerMs: 100_000) { _ in 1_200 }
        #expect(Zahlen.durchschnittDauerMs(kurve) == 120_000)
        let film = Zahlen.kurveImFilm(kurve, stellen: [Z.stueck(Z.a, "Ganz", 0, 100)])!
        #expect(Zahlen.stelle(filmMs: 50_000, stellen: [], kurve: film).anteilText == "120 %")
        #expect(ZahlenText.prozent(promille: 1_125) == "113 %")
        // Abfall von 150 % auf 100 % wird gefunden wie jeder andere.
        let hoch = Z.kurve(dauerMs: 400_000) { Z.rampe($0, von: 25, bis: 35, 1_500, 1_000) }
        #expect(Zahlen.auffaelligkeit(Z.antwort(hoch), stellen: [], jetzt: Z.zeit("2026-12-12T17:00:00.000Z")).satz
            == "Größter Abfall bei 1:40–2:20 (−50 %).")
    }

    // MARK: Kurve auf dem Streifen

    @Test("Strecken bei 10 % Abweichung: die Kurve liegt auf der Film-Zeit")
    func streckenBei10Prozent() {
        // Video 7:20, Liste 6:40: die Kurve wird auf 6:40 gestaucht.
        let kurve = Z.kurve(dauerMs: 440_000) { Z.rampe($0, von: 25, bis: 35, 700, 600) }
        let stellen = [Z.stueck(Z.a, "Form bauen", 0, 400, .c)]
        let film = Zahlen.kurveImFilm(kurve, stellen: stellen)!
        #expect(film.gestreckt)
        #expect(film.laengeMs == 400_000)
        #expect(film.punkte.first?.filmMs == 4_000)
        #expect(film.punkte.last?.filmMs == 400_000)
        #expect(Zahlen.auffaelligkeit(film, stellen: stellen).satz
            == "Größter Abfall bei 1:40–2:20 (−10 %): Teil ‚Form bauen‘, nur Kamera C.")
    }

    @Test("Genau 15 % wird noch gestreckt, 20 % nicht: „Länge weicht ab“, nur die Zeit")
    func nichtStreckenBei20Prozent() {
        let stellen = [Z.stueck(Z.a, "Form bauen", 0, 400, .c)]
        let grenze = Z.kurve(dauerMs: 460_000) { _ in 500 }
        #expect(Zahlen.kurveImFilm(grenze, stellen: stellen)!.gestreckt)

        // Video 8:00 zu Liste 6:40: Kurve behält ihre Zeit; Abfall bei 2:00–2:48 (100 ‰ über 48 s).
        let kurve = Z.kurve(dauerMs: 480_000) { Z.rampe($0, von: 25, bis: 35, 700, 600) }
        let film = Zahlen.kurveImFilm(kurve, stellen: stellen)!
        #expect(film.laengeWeichtAb)
        #expect(film.laengeMs == 480_000)
        #expect(film.punkte.last?.filmMs == 480_000)
        #expect(film.teile.isEmpty)
        let auffaellig = Zahlen.auffaelligkeit(film, stellen: stellen)
        #expect(auffaellig.satz == "Größter Abfall bei 2:00–2:40 (−8 %).")
        #expect(auffaellig.bereich == ZeitBereich(vonMs: 120_000, bisMs: 160_000))
    }

    @Test("Je Teil der Anteil am Anfang und am Ende (Day 11)")
    func teilAnteile() throws {
        let film = Zahlen.kurveImFilm(try Z.beispiel("day11").kurve!, stellen: Z.day11Stellen)!
        #expect(film.gestreckt)
        #expect(film.teile.map(\.titel) == ["Einstieg", "Sand sieben", "Form bauen", "Gießen", "Ausblick"])
        #expect(film.teile.map(\.anfangPromille) == [970, 746, 603, 435, 350])
        #expect(film.teile.map(\.endePromille) == [746, 603, 435, 350, 262])
        // „Sand sieben“ hat zwei Stücke (Kamera A, dann B): ein Eintrag von 0:40 bis 2:15.
        #expect(film.teile[1].vonMs == 40_000)
        #expect(film.teile[1].bisMs == 135_000)
    }

    // MARK: Auffälligkeit

    @Test("Day 11: Größter Abfall bei 2:30–3:10 (−12 %) im Teil „Form bauen“, nur Kamera C")
    func auffaelligkeitDay11() throws {
        let antwort = try Z.beispiel("day11")
        let a = Zahlen.auffaelligkeit(antwort, stellen: Z.day11Stellen, jetzt: antwort.stand)
        #expect(a.art == .abfall)
        #expect(a.satz == "Größter Abfall bei 2:30–3:10 (−12 %): Teil ‚Form bauen‘, nur Kamera C.")
        #expect(a.bereich == ZeitBereich(vonMs: 150_000, bisMs: 190_000))
        #expect(ZahlenText.prozent(promille: a.anfangPromille!) == "58 %")
        #expect(ZahlenText.prozent(promille: a.endePromille!) == "46 %")
    }

    @Test("Abfall nur am Anfang zählt nicht")
    func abfallNurAmAnfang() {
        // 100 % → 60 % in den ersten 28 s, danach flach.
        let kurve = Z.kurve(dauerMs: 400_000) { Z.rampe($0, von: 0, bis: 7, 1_000, 600) }
        let a = Zahlen.auffaelligkeit(Z.antwort(kurve), stellen: [], jetzt: Z.zeit("2026-12-12T17:00:00.000Z"))
        #expect(a.art == .keinAbfall)
        #expect(a.satz == "Kein auffälliger Abfall.")
        #expect(a.bereich == nil)
    }

    @Test("4,9 Prozentpunkte sind kein Abfall, 5 schon")
    func grenzeFuenfPunkte() {
        let jetzt = Z.zeit("2026-12-12T17:00:00.000Z")
        let knapp = Z.kurve(dauerMs: 400_000) { Z.rampe($0, von: 25, bis: 35, 700, 651) }
        #expect(Zahlen.auffaelligkeit(Z.antwort(knapp), stellen: [], jetzt: jetzt).satz == "Kein auffälliger Abfall.")
        let genau = Z.kurve(dauerMs: 400_000) { Z.rampe($0, von: 25, bis: 35, 700, 650) }
        #expect(Zahlen.auffaelligkeit(Z.antwort(genau), stellen: [], jetzt: jetzt).satz
            == "Größter Abfall bei 1:40–2:20 (−5 %).")
    }

    @Test("Gleichstand: das frühere Fenster")
    func gleichstand() {
        // Zweimal −8 %: 1:40–2:20 und 4:08–4:48.
        let kurve = Z.kurve(dauerMs: 400_000) { i in
            i <= 40 ? Z.rampe(i, von: 25, bis: 35, 700, 620) : Z.rampe(i, von: 62, bis: 72, 620, 540)
        }
        let a = Zahlen.auffaelligkeit(Z.antwort(kurve), stellen: [], jetzt: Z.zeit("2026-12-12T17:00:00.000Z"))
        #expect(a.satz == "Größter Abfall bei 1:40–2:20 (−8 %).")
        #expect(a.bereich?.vonMs == 100_000)
    }

    @Test("Video mit 42 s: Fenster 5 s, die ersten 8,4 s zählen nicht")
    func kurzesVideo() {
        let (fenster, anfang) = Zahlen.fensterUndAnfang(laengeMs: 42_000)
        #expect(fenster == 5_000)
        #expect(anfang == 8_400)
        // Stelle i liegt bei i × 420 ms. Bis 8,4 s fällt es stark (zählt nicht), von 18,06 s bis 23,1 s um 12 %.
        let kurve = Z.kurve(dauerMs: 42_000) { i in
            i <= 20 ? 1_000 - 15 * i : Z.rampe(i, von: 43, bis: 55, 700, 580)
        }
        let stellen = [Z.stueck(Z.a, "Gießen", 0, 42, .b)]
        let a = Zahlen.auffaelligkeit(Z.antwort(kurve), stellen: stellen, jetzt: Z.zeit("2026-12-12T17:00:00.000Z"))
        #expect(a.satz == "Größter Abfall bei 0:18–0:23 (−12 %): Teil ‚Gießen‘, nur Kamera B.")
        #expect(a.bereich == ZeitBereich(vonMs: 18_000, bisMs: 23_000))
        // Unter 4 Minuten: 10 % der Dauer (3:00 → 18 s); ab 4 Minuten 40 s und 30 s Anfang.
        let dreiMinuten = Zahlen.fensterUndAnfang(laengeMs: 180_000)
        #expect(dreiMinuten.fenster == 18_000)
        #expect(dreiMinuten.anfang == 30_000)
        let vierMinuten = Zahlen.fensterUndAnfang(laengeMs: 240_000)
        #expect(vierMinuten.fenster == 40_000)
        #expect(vierMinuten.anfang == 30_000)
    }

    @Test("Fenster über zwei Teile: beide je mindestens 40 % → „Teile ‚…‘ und ‚…‘“")
    func fensterUeberZweiTeile() {
        let zwei = [Z.stueck(Z.a, "Form bauen", 0, 120, .c), Z.stueck(Z.b, "Gießen", 120, 400, .c)]
        #expect(Zahlen.auffaelligkeit(Z.abfall100bis140, stellen: zwei).satzText
            == "Größter Abfall bei 1:40–2:20 (−10 %): Teile ‚Form bauen‘ und ‚Gießen‘, nur Kamera C.")
        // 12 s zu 28 s: nur der größere Teil.
        let einer = [Z.stueck(Z.a, "Form bauen", 0, 112, .c), Z.stueck(Z.b, "Gießen", 112, 400, .c)]
        #expect(Zahlen.auffaelligkeit(Z.abfall100bis140, stellen: einer).satzText
            == "Größter Abfall bei 1:40–2:20 (−10 %): Teil ‚Gießen‘, nur Kamera C.")
    }

    @Test("Mehrere Kameras im Fenster: der Halbsatz zur Kamera entfällt")
    func mehrereKameras() {
        let stellen = [Z.stueck(Z.a, "Form bauen", 0, 125, .a), Z.stueck(Z.a, "Form bauen", 125, 400, .c)]
        #expect(Zahlen.auffaelligkeit(Z.abfall100bis140, stellen: stellen).satzText
            == "Größter Abfall bei 1:40–2:20 (−10 %): Teil ‚Form bauen‘.")
    }

    @Test("Ohne Kamera-Angabe: der Halbsatz zur Kamera entfällt")
    func ohneKamera() {
        let stellen = [Z.stueck(Z.a, "Form bauen", 0, 400)]
        #expect(Zahlen.auffaelligkeit(Z.abfall100bis140, stellen: stellen).satzText
            == "Größter Abfall bei 1:40–2:20 (−10 %): Teil ‚Form bauen‘.")
    }

    @Test("Ohne Kurve: drei Sätze je nach Post")
    func ohneKurve() throws {
        let short = try Z.beispiel("day12_short")
        let a = Zahlen.auffaelligkeit(short, stellen: [], jetzt: short.stand)
        #expect(a.art == .keineKurve)
        #expect(a.satz == "Kurve kommt ab Tag 3")
        // YouTube-Post am 9.12. 10:00 UTC: bis 12.12. 09:59:59,999 jünger als 3 Tage.
        #expect(Zahlen.satzOhneKurve(short.plattformen, jetzt: Z.zeit("2026-12-12T09:59:59.999Z"))
            == "Kurve kommt ab Tag 3")
        #expect(Zahlen.satzOhneKurve(short.plattformen, jetzt: Z.zeit("2026-12-12T10:00:00.000Z"))
            == "Noch keine Kurve")
        let ohneYouTube = short.plattformen.filter { $0.plattform != .youtube }
        #expect(Zahlen.satzOhneKurve(ohneYouTube, jetzt: short.stand) == "Kurve gibt es nur für YouTube")
        // Kurve ohne Punkte zählt wie keine Kurve; ohne Kurve keine Ø Dauer.
        var leer = short
        leer.kurve = ZuschauerKurve(zeit: short.stand, dauerMs: 42_000, punkte: [])
        #expect(Zahlen.auffaelligkeit(leer, stellen: [], jetzt: short.stand).art == .keineKurve)
        #expect(Zahlen.kennzahlen(short).durchschnittDauerText == "–")
    }

    // MARK: Post-Zeilen

    @Test("Post-Zeilen Day 11: früheste zuerst, Kürzel, Wochentag in Wien, Aufrufe kurz, Link")
    func postZeilenDay11() throws {
        let antwort = try Z.beispiel("day11")
        var vertauscht = antwort
        vertauscht.plattformen.reverse()
        let zeilen = Zahlen.postZeilen(vertauscht, name: "Day 11", art: .langvideo, jetzt: antwort.stand)
        #expect(zeilen.map(\.kuerzel) == ["YT", "IG", "TT"])
        #expect(zeilen.map(\.zeitText) == ["Mo 18:00", "Di 12:30", "Mi 18:00"])
        #expect(zeilen.map(\.aufrufeText) == ["1,2k", "4,1k", "9,8k"])
        #expect(zeilen[0].bezeichnung == "Day 11 · Langvideo")
        #expect(zeilen[0].link == "https://youtu.be/beispiel-d11")
        #expect(Plattform.pinterest.kuerzel == "PI")
        #expect(VideoArt.short.name == "Short")
    }

    @Test("Post älter als 6 Tage: Datum statt Wochentag")
    func postAelterAls6Tage() {
        let post = Z.zeit("2026-12-07T17:00:00.000Z")  // Mo 7.12. 18:00 in Wien
        #expect(Zahlen.zeitText(post, jetzt: Z.zeit("2026-12-13T22:59:59.999Z")) == "Mo 18:00")  // So 23:59
        #expect(Zahlen.zeitText(post, jetzt: Z.zeit("2026-12-13T23:00:00.000Z")) == "7.12.")  // Mo 14.12. 00:00
        #expect(Zahlen.zeitText(Z.zeit("2026-12-03T08:00:00.000Z"), jetzt: Z.zeit("2026-12-12T17:00:00.000Z")) == "3.12.")
        // Am selben Tag: Wochentag.
        #expect(Zahlen.zeitText(post, jetzt: Z.zeit("2026-12-07T17:30:00.000Z")) == "Mo 18:00")
    }

    @Test("Zeitumstellung: Uhrzeit und Tage in Wien stimmen")
    func zeitumstellung() {
        // 25.10.2026: um 03:00 Sommerzeit wird es 02:00 Winterzeit.
        let vorher = Z.zeit("2026-10-25T00:30:00.000Z")  // 02:30 MESZ
        let nachher = Z.zeit("2026-10-25T01:30:00.000Z")  // 02:30 MEZ
        let jetzt = Z.zeit("2026-10-31T22:59:00.000Z")  // Sa 31.10. 23:59 MEZ
        #expect(Zahlen.zeitText(vorher, jetzt: jetzt) == "So 02:30")
        #expect(Zahlen.zeitText(nachher, jetzt: jetzt) == "So 02:30")
        #expect(Zahlen.zeitText(Z.zeit("2026-10-24T22:30:00.000Z"), jetzt: jetzt) == "So 00:30")
        #expect(Zahlen.zeitText(vorher, jetzt: Z.zeit("2026-10-31T23:00:00.000Z")) == "25.10.")  // So 1.11. 00:00
        // 29.3.2026: 02:00 MEZ wird 03:00 MESZ.
        #expect(Zahlen.zeitText(Z.zeit("2026-03-29T01:30:00.000Z"), jetzt: Z.zeit("2026-03-29T12:00:00.000Z")) == "So 03:30")
        #expect(Zahlen.zeitText(Z.zeit("2026-03-29T00:30:00.000Z"), jetzt: Z.zeit("2026-03-29T12:00:00.000Z")) == "So 01:30")
    }

    // MARK: Stelle wählen

    @Test("Stelle wählen: Teil, Anteil und Satz an einer Film-Zeit (Day 11)")
    func stelleWaehlenDay11() throws {
        let film = Zahlen.kurveImFilm(try Z.beispiel("day11").kurve!, stellen: Z.day11Stellen)!
        // 2:55 = Mitte von „Form bauen“ (2:15–3:35): Wort 17 von 34 → dritter Satz (8 + 9 + 9 + 8 Wörter).
        let mitte = Zahlen.stelle(filmMs: 175_000, stellen: Z.day11Stellen, kurve: film)
        #expect(mitte.titel == "Form bauen")
        #expect(mitte.teilId == Z.form)
        #expect(mitte.anteilText == "51 %")
        #expect(mitte.satz == "Now the top half goes on the bottom half.")
        #expect(Zahlen.stelle(filmMs: 135_000, stellen: Z.day11Stellen, kurve: film).satz == Z.formSaetze[0])
        #expect(Zahlen.stelle(filmMs: 214_999, stellen: Z.day11Stellen, kurve: film).satz == Z.formSaetze[3])
        // Grenze: das spätere Stück; Ende des Films gehört zum letzten.
        #expect(Zahlen.stelle(filmMs: 215_000, stellen: Z.day11Stellen, kurve: film).titel == "Gießen")
        #expect(Zahlen.stelle(filmMs: 388_000, stellen: Z.day11Stellen, kurve: film).titel == "Ausblick")
        // Teil ohne Text: kein Satz. Ohne Kurve: kein Anteil.
        let ohne = Zahlen.stelle(filmMs: 20_000, stellen: Z.day11Stellen, kurve: nil)
        #expect(ohne.titel == "Einstieg")
        #expect(ohne.satz == nil)
        #expect(ohne.anteilText == nil)
    }

    @Test("Stelle wählen: der Text verteilt sich über alle Stücke eines Teils, nach Wörtern")
    func stelleUeberZweiStuecke() {
        let saetze = ["Eins zwei drei.", "Vier fünf sechs.", "Sieben.", "Acht neun zehn elf zwölf."]
        let stellen = [
            Z.stueck(Z.a, "Form bauen", 0, 10, .a, saetze: saetze),
            Z.stueck(Z.b, "Zwischenbild", 10, 14, .d),
            Z.stueck(Z.a, "Form bauen", 14, 26, .b, saetze: saetze),
        ]
        // 22 s Dauer, 12 Wörter. 21 s im Film = 17 s im Teil = Wort 9,3 → Satz 4.
        #expect(Zahlen.stelle(filmMs: 21_000, stellen: stellen, kurve: nil).satz == saetze[3])
        // 5 s = Wort 2,7 → Satz 1; 11 s = Zwischenbild.
        #expect(Zahlen.stelle(filmMs: 5_000, stellen: stellen, kurve: nil).satz == saetze[0])
        #expect(Zahlen.stelle(filmMs: 11_000, stellen: stellen, kurve: nil).titel == "Zwischenbild")
        // 14 s = 10 s im Teil = Wort 5,5 → Satz 2; 15,5 s = 11,5 s = Wort 6,3 → Satz 3.
        #expect(Zahlen.stelle(filmMs: 14_000, stellen: stellen, kurve: nil).satz == saetze[1])
        #expect(Zahlen.stelle(filmMs: 15_500, stellen: stellen, kurve: nil).satz == saetze[2])
        // Außerhalb der Liste: kein Teil.
        #expect(Zahlen.stelle(filmMs: 30_000, stellen: stellen, kurve: nil).teilId == nil)
    }

    @Test("Kein Test liest die Uhr: gleiche Eingabe, gleiches Ergebnis")
    func ohneUhr() throws {
        let antwort = try Z.beispiel("day11")
        let jetzt = Z.zeit("2027-06-01T12:00:00.000Z")
        #expect(Zahlen.postZeilen(antwort, name: "Day 11", art: .langvideo, jetzt: jetzt).map(\.zeitText)
            == ["7.12.", "8.12.", "9.12."])
        #expect(Zahlen.auffaelligkeit(antwort, stellen: Z.day11Stellen, jetzt: jetzt)
            == Zahlen.auffaelligkeit(antwort, stellen: Z.day11Stellen, jetzt: antwort.stand))
    }
}

extension Auffaelligkeit {
    /// Kurzer Zugriff für die Tests.
    var satzText: String { satz }
}

extension Zahlen {
    /// Für die Tests: Auffälligkeit einer Kurve, die schon auf den Stücken liegt.
    static func auffaelligkeit(_ kurve: ZuschauerKurve, stellen: [FilmStelle]) -> Auffaelligkeit {
        auffaelligkeit(kurveImFilm(kurve, stellen: stellen)!, stellen: stellen)
    }
}
