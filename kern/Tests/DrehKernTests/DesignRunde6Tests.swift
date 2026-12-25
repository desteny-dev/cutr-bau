import Foundation
import Testing
@testable import DrehKern

/// Auftrag D5: der Tab Dreh als Arbeits-Dashboard (Raster der Formate, Wochenstreifen, Monat, Verzug, „Als Nächstes“ mit Grund),
/// der Rhythmus mit passendem Zeitraum und der Follower-Stand. Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert.
@Suite("Design Runde 6: Dreh-Übersicht, Verzug, Monat, Grund, Follower-Stand")
struct DesignRunde6Tests {
    /// Heute ist Donnerstag, 10.12.2026 (wie im Beispiel-Kanal).
    static let heute = K.tag("2026-12-10")

    static func format(_ name: String, _ kuerzel: String, _ farbe: FormatFarbe) -> Format {
        Format(
            kanalId: K.kanal, name: name, farbe: farbe, kuerzel: kuerzel,
            taktZiel: TaktZiel(anzahl: 1, zeitraum: .woche),
            vorlage: Vorlage(bildformat: .hoch, zielLaengeMs: 60_000))
    }

    static func eintraege(_ videos: [Video], staende: [Kennung: Stand] = [:], formate: [Format] = []) -> [DrehEintrag] {
        DrehUebersicht.eintraege(videos: videos, staende: staende, formate: formate, heute: heute)
    }

    // MARK: Raster

    @Test("Raster 1 bis 9: höchstens 3 je Reihe, Reihen unterscheiden sich um höchstens 1, nie eine einzelne Kachel (außer bei 1)")
    func rasterRegeln() {
        for anzahl in 1...9 {
            let reihen = FormateRaster.reihen(anzahl: anzahl)
            #expect(reihen.reduce(0, +) == anzahl)
            #expect(reihen.allSatisfy { $0 >= 1 && $0 <= FormateRaster.spaltenMax })
            #expect((reihen.max() ?? 0) - (reihen.min() ?? 0) <= 1)
            #expect(reihen == reihen.sorted(by: >))
            if anzahl > 1 { #expect(!reihen.contains(1)) }
        }
        #expect(FormateRaster.reihen(anzahl: 0).isEmpty)
    }

    @Test("Raster: 4 Formate stehen 2 × 2, 6 stehen 3 + 3, 5 stehen 3 + 2")
    func rasterBeschlossen() {
        #expect(FormateRaster.reihen(anzahl: 4) == [2, 2])
        #expect(FormateRaster.reihen(anzahl: 6) == [3, 3])
        #expect(FormateRaster.reihen(anzahl: 5) == [3, 2])
    }

    @Test("Aufteilen behält die Reihenfolge und verliert nichts")
    func rasterAufteilen() {
        for anzahl in 0...9 {
            let elemente = Array(0..<anzahl)
            let reihen = FormateRaster.aufteilen(elemente)
            #expect(reihen.flatMap { $0 } == elemente)
            #expect(reihen.map(\.count) == FormateRaster.reihen(anzahl: anzahl))
        }
    }

    // MARK: Zeichen und Verzug

    @Test("Zeichen (D9): online = online, begonnen = in Bearbeitung, sonst geplant; ein vorbeier Termin macht nur ein nicht begonnenes Video zum Verzug")
    func zeichen() {
        let gestern = Self.heute.plus(tage: -1)
        let morgen = Self.heute.plus(tage: 1)
        #expect(DrehUebersicht.zeichen(stand: .online, termin: gestern, heute: Self.heute) == .online)
        #expect(DrehUebersicht.zeichen(stand: .geplant, termin: gestern, heute: Self.heute) == .verzug)
        #expect(DrehUebersicht.zeichen(stand: .gedreht, termin: gestern, heute: Self.heute) == .inBearbeitung)
        #expect(DrehUebersicht.imVerzug(stand: .geplant, termin: gestern, heute: Self.heute))
        #expect(!DrehUebersicht.imVerzug(stand: .gedreht, termin: gestern, heute: Self.heute))
        #expect(!DrehUebersicht.imVerzug(stand: .online, termin: gestern, heute: Self.heute))
        #expect(!DrehUebersicht.imVerzug(stand: .geplant, termin: Self.heute, heute: Self.heute))
        #expect(!DrehUebersicht.imVerzug(stand: .geplant, termin: nil, heute: Self.heute))
        #expect(DrehUebersicht.zeichen(stand: .geplant, termin: Self.heute, heute: Self.heute) == .geplant)
        #expect(DrehUebersicht.zeichen(stand: .geplant, termin: morgen, heute: Self.heute) == .geplant)
        #expect(DrehUebersicht.zeichen(stand: .teilsGedreht, termin: morgen, heute: Self.heute) == .inBearbeitung)
        #expect(DrehUebersicht.zeichen(stand: .gedreht, termin: nil, heute: Self.heute) == .inBearbeitung)
        #expect(DrehUebersicht.zeichen(stand: .imSchnitt, termin: morgen, heute: Self.heute) == .inBearbeitung)
        #expect(DrehUebersicht.zeichen(stand: .idee, termin: nil, heute: Self.heute) == .geplant)
    }

    @Test("Verzug: Termin 30.11., heute 10.12. → „seit 10 Tagen im Verzug“, die Tage kommen aus den Kalendertagen")
    func verzug() throws {
        let video = K.video("Alt", termin: "2026-11-30")
        let eintrag = try #require(Self.eintraege([video]).first)
        #expect(eintrag.imVerzug)
        #expect(eintrag.zeichen == .verzug)
        #expect(eintrag.untertext == "Seit 10 Tagen im Verzug")
        #expect(eintrag.verzugTage == Self.heute.tagNummer - K.tag("2026-11-30").tagNummer)
        #expect(eintrag.verzugSatz == DrehUebersicht.verzugText(tage: eintrag.verzugTage))
        #expect(eintrag.verzugSatz == "seit 10 Tagen im Verzug")
        #expect(eintrag.sollTag == K.tag("2026-11-30"))
        #expect(DrehUebersicht.verzugText(tage: 1) == "seit 1 Tag im Verzug")
    }

    @Test("Ein Video ohne Verzug trägt keinen Satz; ein online gegangenes auch dann nicht, wenn sein Termin lange vorbei ist")
    func keinVerzug() throws {
        let offen = K.video("Offen", termin: "2026-12-12")
        let online = K.video("Online", termin: "2026-11-02", posts: [K.post(.youtube, "2026-11-03T10:00:00.000Z")])
        let liste = Self.eintraege([offen, online])
        #expect(liste.allSatisfy { $0.verzugSatz == nil && $0.verzugTage == 0 && !$0.imVerzug })
        let eintragOnline = try #require(liste.first { $0.video.id == online.id })
        #expect(eintragOnline.zeichen == .online)
    }

    @Test("Ohne Termin und ohne Post steht ein Video an keinem Tag; ein Video im Papierkorb auch nicht")
    func ohneTag() {
        let ohne = K.video("Ohne Tag")
        let weg = K.video("Weg", termin: "2026-12-11", geloeschtAm: Zeitpunkt(millisekunden: 5))
        #expect(Self.eintraege([ohne, weg]).isEmpty)
    }

    @Test("Die Einträge sind nach Tag und Titel geordnet")
    func ordnung() {
        let spaet = K.video("B", termin: "2026-12-12")
        let frueh = K.video("C", termin: "2026-12-11")
        let gleichB = K.video("B", termin: "2026-12-11")
        let liste = Self.eintraege([spaet, frueh, gleichB])
        #expect(liste.map(\.tag) == [K.tag("2026-12-11"), K.tag("2026-12-11"), K.tag("2026-12-12")])
        #expect(liste.map(\.video.titel) == ["B", "C", "B"])
    }

    // MARK: Woche

    @Test("Die Woche hat sieben Tage ab Montag; heute ist genau einmal markiert; die Videos stehen an ihrem Tag")
    func woche() {
        let dienstag = K.video("Dienstag", termin: "2026-12-08")
        let freitag = K.video("Freitag", termin: "2026-12-11")
        let liste = Self.eintraege([dienstag, freitag])
        let woche = DrehUebersicht.woche(mit: Self.heute, eintraege: liste, heute: Self.heute)
        #expect(woche.tage.count == 7)
        #expect(woche.tage.first?.tag == Self.heute.montag)
        #expect(woche.tage.filter(\.istHeute).count == 1)
        #expect(woche.tage.first { $0.istHeute }?.tag == Self.heute)
        #expect(woche.tage.flatMap(\.eintraege).count == 2)
        #expect(woche.tage.first { $0.tag == K.tag("2026-12-08") }?.eintraege.first?.video.id == dienstag.id)
        #expect(woche.kopf == KalenderText.wochenKopf(
            montag: Self.heute.montag, sonntag: Self.heute.montag.plus(tage: 6), kalenderwoche: Self.heute.kalenderwoche.woche))
    }

    @Test("Verzug in der Woche: der Tag mit dem Video trägt das Ausrufezeichen, heute trägt es für ältere Verzüge, der Sprung geht zum Soll-Tag")
    func wocheVerzug() throws {
        let diese = K.video("Diese Woche", termin: "2026-12-08")
        let alte = K.video("Vor Wochen", termin: "2026-11-30")
        let liste = Self.eintraege([diese, alte])
        let woche = DrehUebersicht.woche(mit: Self.heute, eintraege: liste, heute: Self.heute)
        let dienstag = try #require(woche.tage.first { $0.tag == K.tag("2026-12-08") })
        #expect(dienstag.hatVerzug)
        #expect(dienstag.verzugSprung == K.tag("2026-12-08"))
        let heuteFeld = try #require(woche.tage.first { $0.istHeute })
        #expect(heuteFeld.hatVerzug)
        #expect(heuteFeld.verzugSprung == K.tag("2026-11-30"))
        #expect(woche.tage.filter(\.hatVerzug).count == 2)

        // Die Woche des Soll-Tags zeigt das alte Video an seinem Tag.
        let alteWoche = DrehUebersicht.woche(mit: K.tag("2026-11-30"), eintraege: liste, heute: Self.heute)
        #expect(alteWoche.tage.first?.eintraege.first?.video.id == alte.id)
        #expect(alteWoche.tage.first?.hatVerzug == true)
        #expect(!alteWoche.tage.contains { $0.istHeute })
    }

    @Test("Ohne Verzug trägt kein Tag ein Ausrufezeichen")
    func wocheOhneVerzug() {
        let video = K.video("Bald", termin: "2026-12-11")
        let woche = DrehUebersicht.woche(
            mit: Self.heute, eintraege: Self.eintraege([video]), heute: Self.heute)
        #expect(!woche.tage.contains { $0.hatVerzug })
    }

    // MARK: Monat und verschobene Videos

    @Test("Ein verschobenes Video steht an dem Tag, an dem es gepostet wurde, und blass an seinem ursprünglichen Tag; eine Verbindung verknüpft beide")
    func verschoben() throws {
        let video = K.video("Verschoben", termin: "2026-12-03", posts: [K.post(.youtube, "2026-12-08T10:00:00.000Z")])
        let liste = Self.eintraege([video])
        let eintrag = try #require(liste.first)
        #expect(eintrag.tag == K.tag("2026-12-08"))
        #expect(eintrag.verschobenVon == K.tag("2026-12-03"))
        #expect(eintrag.sollTag == K.tag("2026-12-03"))

        let monat = DrehUebersicht.monat(mit: Self.heute, eintraege: liste, heute: Self.heute)
        let tage = monat.wochen.flatMap { $0 }
        let ursprung = try #require(tage.first { $0.tag == K.tag("2026-12-03") })
        let gepostet = try #require(tage.first { $0.tag == K.tag("2026-12-08") })
        #expect(ursprung.eintraege.isEmpty)
        #expect(ursprung.verschobene.map(\.video.id) == [video.id])
        #expect(gepostet.eintraege.map(\.video.id) == [video.id])
        #expect(gepostet.verschobene.isEmpty)
        #expect(monat.verbindungen == [DrehUebersicht.MonatsVerbindung(
            videoId: video.id, von: K.tag("2026-12-03"), nach: K.tag("2026-12-08"))])
    }

    @Test("Untertext: Verzug-Satz oder Wort des Zeichens; ein verschobenes Video trägt dazu „geplant für“ mit dem ursprünglichen Tag")
    func untertext() throws {
        let verzug = try #require(Self.eintraege([K.video("Alt", termin: "2026-11-30")]).first)
        // Seit D9 ist der Verzug ein eigenes Zeichen (nur ohne Beginn); die Zeile nennt nur den Satz: „Seit 10 Tagen im Verzug“.
        let satz = try #require(verzug.verzugSatz)
        #expect(verzug.zeichen == .verzug)
        #expect(verzug.untertext == "S" + satz.dropFirst())
        let geplant = try #require(Self.eintraege([K.video("Neu", termin: "2026-12-12")]).first)
        #expect(geplant.untertext == geplant.zeichen.wort)
        let verschoben = try #require(Self.eintraege([
            K.video("Spaet", termin: "2026-12-03", posts: [K.post(.youtube, "2026-12-08T10:00:00.000Z")])
        ]).first)
        let von = try #require(verschoben.verschobenVon)
        let erwartet = verschoben.zeichen.wort + " · geplant für " + KalenderText.tagMonat(von)
        #expect(verschoben.untertext == erwartet)
    }

    @Test("Ein Video, das an seinem Termin gepostet wurde, ist nicht verschoben")
    func nichtVerschoben() throws {
        let video = K.video("Pünktlich", termin: "2026-12-03", posts: [K.post(.youtube, "2026-12-03T10:00:00.000Z")])
        let eintrag = try #require(Self.eintraege([video]).first)
        #expect(eintrag.verschobenVon == nil)
        let monat = DrehUebersicht.monat(mit: Self.heute, eintraege: [eintrag], heute: Self.heute)
        #expect(monat.verbindungen.isEmpty)
    }

    @Test("Der Monat hat volle Wochen ab Montag, markiert heute und zählt die Videos je Tag")
    func monat() throws {
        let erledigt = K.video("Fertig", termin: "2026-12-04", posts: [K.post(.youtube, "2026-12-04T10:00:00.000Z")])
        let offen = K.video("Offen", termin: "2026-12-14")
        let verzug = K.video("Verzug", termin: "2026-12-04")
        let liste = Self.eintraege([erledigt, offen, verzug])
        let monat = DrehUebersicht.monat(mit: Self.heute, eintraege: liste, heute: Self.heute)
        #expect(monat.wochen.allSatisfy { $0.count == 7 })
        #expect(monat.wochen.count >= 4 && monat.wochen.count <= 6)
        #expect(monat.wochen.first?.first?.tag.wochentag == 0)
        #expect(monat.kopf == KalenderText.monatsKopf(jahr: 2026, monat: 12))
        let tage = monat.wochen.flatMap { $0 }
        #expect(tage.filter(\.istHeute).count == 1)
        let vierter = try #require(tage.first { $0.tag == K.tag("2026-12-04") })
        #expect(vierter.erledigt == 1)
        #expect(vierter.fehlt == 1)
        #expect(vierter.geplant == 0)
        let vierzehnter = try #require(tage.first { $0.tag == K.tag("2026-12-14") })
        #expect(vierzehnter.geplant == 1)
        #expect(tage.contains { $0.gehoertZuAnderemMonat })
        #expect(tage.filter { !$0.gehoertZuAnderemMonat }.count == Self.heute.tageImMonat)
    }

    // MARK: Als Nächstes mit Grund

    @Test("Grund: „Termin Donnerstag, noch nicht gedreht“")
    func grundTermin() {
        let video = K.video("Bald", termin: "2026-12-10")
        let montag = K.tag("2026-12-07")
        let satz = AlsNaechstes.grund(video: video, stand: .geplant, schritt: .drehen, heute: montag)
        #expect(satz == "Termin Donnerstag, noch nicht gedreht")
    }

    @Test("Grund: heute und morgen stehen als Wort, später als Datum; ohne Termin steht „Ohne Termin“")
    func grundTage() {
        let heute = Self.heute
        func satz(_ termin: Kalendertag?) -> String {
            let video = Video.mitTermin(termin)
            return AlsNaechstes.grund(video: video, stand: .geplant, schritt: .drehen, heute: heute)
        }
        #expect(satz(heute) == "Termin heute, noch nicht gedreht")
        #expect(satz(heute.plus(tage: 1)) == "Termin morgen, noch nicht gedreht")
        #expect(satz(heute.plus(tage: 20)) == "Termin " + KalenderText.tagMonat(heute.plus(tage: 20)) + ", noch nicht gedreht")
        #expect(satz(nil) == "Ohne Termin, noch nicht gedreht")
    }

    @Test("Grund: ein Video im Verzug beginnt mit dem Verzug-Satz; teils gedreht und übergeben haben eigene Worte")
    func grundVerzug() {
        let video = K.video("Alt", termin: "2026-11-30")
        let satz = AlsNaechstes.grund(video: video, stand: .geplant, schritt: .drehen, heute: Self.heute)
        #expect(satz == "Seit 10 Tagen im Verzug, noch nicht gedreht")
        #expect(AlsNaechstes.grund(video: video, stand: .teilsGedreht, schritt: .drehen, heute: Self.heute).hasSuffix("erst teilweise gedreht"))
        #expect(AlsNaechstes.grund(video: video, stand: .gedreht, schritt: .schneiden, heute: Self.heute).hasSuffix("gedreht, noch nicht geschnitten"))
        #expect(AlsNaechstes.grund(video: video, stand: .imSchnitt, schritt: .online, heute: Self.heute).hasSuffix("noch nicht online"))
    }

    @Test("Grund: wartet ein Dreh aufs Zuordnen, ist das der Grund")
    func grundZuordnen() {
        let video = K.video("Warten", termin: "2026-12-12")
        let satz = AlsNaechstes.grund(
            video: video, stand: .geplant, schritt: .zuordnen, heute: Self.heute, zuordnenSatz: "Dreh vom 9.12. wartet aufs Zuordnen.")
        #expect(satz == "Dreh vom 9.12. wartet aufs Zuordnen.")
    }

    @Test("Jeder Eintrag von „Als Nächstes“ trägt einen Grund, und der kommt aus derselben Regel")
    func grundImEintrag() throws {
        let video = K.video("Bald", termin: "2026-12-11")
        let liste = AlsNaechstes.eintraege(videos: [video], plaene: [], heute: Self.heute)
        let eintrag = try #require(liste.first)
        #expect(eintrag.grund == AlsNaechstes.grund(
            video: video, stand: eintrag.stand, schritt: eintrag.schritt, heute: Self.heute))
        #expect(!eintrag.grund.isEmpty)
    }

    // MARK: Rhythmus

    static func zeile(_ ziel: Int, _ zeitraum: Zeitraum) -> TaktZeile {
        TaktZeile(
            formatId: nil, name: "Z", erledigt: 0, ziel: ziel, zeitraum: zeitraum,
            von: Zeitpunkt(millisekunden: 0), bis: Zeitpunkt(millisekunden: 1))
    }

    @Test("Rhythmus: der Zeitraum passt sich an; gemischte Rhythmen werden zusammengezählt")
    func rhythmusZeitraum() {
        #expect(RhythmusAnsicht.passend(zeilen: []) == .woche)
        #expect(RhythmusAnsicht.passend(zeilen: [Self.zeile(0, .woche)]) == .woche)
        #expect(RhythmusAnsicht.passend(zeilen: [Self.zeile(3, .woche)]) == .woche)
        #expect(RhythmusAnsicht.passend(zeilen: [Self.zeile(1, .woche)]) == .monat)
        #expect(RhythmusAnsicht.passend(zeilen: [Self.zeile(4, .monat)]) == .monat)
        // 1 je Woche allein ergibt Monat, zwei Formate mit je 1 je Woche zusammen Woche.
        #expect(RhythmusAnsicht.passend(zeilen: [Self.zeile(1, .woche), Self.zeile(1, .woche)]) == .woche)
        // Gemischt: 1 je Woche und 4 je Monat zusammen ergeben mehr als 1 je Woche, aber weniger als 2 → Monat.
        #expect(RhythmusAnsicht.passend(zeilen: [Self.zeile(1, .woche), Self.zeile(4, .monat)]) == .monat)
        #expect(RhythmusAnsicht.passend(zeilen: [Self.zeile(2, .woche), Self.zeile(4, .monat)]) == .woche)
    }

    @Test("Rhythmus: Zeitraum, Kopf und Titel jeder Ansicht")
    func rhythmusKopf() {
        let woche = RhythmusAnsicht.zeitraum(ansicht: .woche, bezug: Self.heute)
        #expect(woche.von == Self.heute.montag)
        #expect(woche.bis == Self.heute.montag.plus(tage: 6))
        let monat = RhythmusAnsicht.zeitraum(ansicht: .monat, bezug: Self.heute)
        #expect(monat.von == K.tag("2026-12-01"))
        #expect(monat.bis == K.tag("2026-12-31"))
        let jahr = RhythmusAnsicht.zeitraum(ansicht: .jahr, bezug: Self.heute)
        #expect(jahr.von == K.tag("2026-01-01"))
        #expect(jahr.bis == K.tag("2026-12-31"))
        #expect(RhythmusAnsicht.kopf(ansicht: .jahr, bezug: Self.heute) == "2026")
        #expect(RhythmusAnsicht.kopf(ansicht: .monat, bezug: Self.heute) == KalenderText.monatsKopf(jahr: 2026, monat: 12))
        #expect(KalenderAnsicht.allCases.map { RhythmusAnsicht.titel($0) } == ["Woche", "Monat", "Jahr"])
    }

    @Test("Rhythmus: die Videos und die Monats-Zeilen des Jahres kommen aus derselben Liste")
    func rhythmusJahr() {
        let a = K.video("A", termin: "2026-12-04", posts: [K.post(.youtube, "2026-12-04T10:00:00.000Z")])
        let b = K.video("B", termin: "2026-12-20")
        let c = K.video("C", termin: "2026-03-05", posts: [K.post(.youtube, "2026-03-05T10:00:00.000Z")])
        let d = K.video("D", termin: "2025-12-20")
        let liste = Self.eintraege([a, b, c, d])
        #expect(RhythmusAnsicht.eintraege(ansicht: .jahr, bezug: Self.heute, liste: liste).count == 3)
        #expect(RhythmusAnsicht.eintraege(ansicht: .monat, bezug: Self.heute, liste: liste).count == 2)
        let zeilen = RhythmusAnsicht.monatsZeilen(bezug: Self.heute, liste: liste)
        #expect(zeilen.count == 12)
        let dezember = zeilen[11]
        #expect(dezember.erledigt == 1)
        #expect(dezember.offen == 1)
        #expect(dezember.text == "1 erledigt · 1 offen")
        #expect(zeilen[0].text == ZahlenText.fehlt)
        #expect(zeilen.reduce(0) { $0 + $1.erledigt + $1.offen + $1.fehlt } == 3)
    }

    // MARK: Aktivität der Formate

    @Test("Aktivität: zuletzt gedreht kommt aus den Drehs; genau ein Format ist „zuletzt dran“")
    func aktivitaet() throws {
        let d = Self.format("60 Days", "D", .violett)
        let s = Self.format("Shorts", "S", .pink)
        let n = Self.format("Neu", "N", .blau)
        let videoD = K.video("D1", formatId: d.id, folgeNummer: 1)
        let videoS = K.video("S1", formatId: s.id, folgeNummer: 1)
        let drehD = Dreh(
            videoId: videoD.id, nummer: 1, art: .teilFuerTeil, teilIds: [], start: K.zeit("2026-12-09T12:00:00.000Z"))
        let drehS = Dreh(
            videoId: videoS.id, nummer: 1, art: .teilFuerTeil, teilIds: [], start: K.zeit("2026-12-02T12:00:00.000Z"))
        let frei = Dreh(
            videoId: nil, nummer: 1, art: .frei, teilIds: [], start: K.zeit("2026-12-10T08:00:00.000Z"))
        let liste = DrehUebersicht.aktivitaeten(
            formate: [d, s, n], videos: [videoD, videoS], drehs: [drehD, drehS, frei], heute: Self.heute)
        #expect(liste.map(\.kuerzel) == ["D", "S", "N"])
        #expect(liste.filter(\.istZuletztDran).map(\.kuerzel) == ["D"])
        #expect(liste[0].zuletztText == "Zuletzt gedreht: gestern")
        #expect(liste[1].zuletztText == "Zuletzt gedreht: " + DrehUebersicht.vorText(K.tag("2026-12-02"), heute: Self.heute))
        #expect(liste[2].zuletztText == "Noch nicht gedreht")
        #expect(liste[2].zuletztGedreht == nil)
    }

    @Test("Aktivität: online in den letzten 30 Tagen; Videos ohne Format erscheinen als „Einzeln“ hinter den Formaten")
    func aktivitaetOnline() throws {
        let d = Self.format("60 Days", "D", .violett)
        let neu = K.video("Neu", formatId: d.id, folgeNummer: 1, posts: [K.post(.youtube, "2026-12-01T10:00:00.000Z")])
        let alt = K.video("Alt", formatId: d.id, folgeNummer: 2, posts: [K.post(.youtube, "2026-09-01T10:00:00.000Z")])
        let offen = K.video("Offen", formatId: d.id, folgeNummer: 3)
        let einzeln = K.video("Einzeln")
        let liste = DrehUebersicht.aktivitaeten(
            formate: [d], videos: [neu, alt, offen, einzeln], drehs: [], heute: Self.heute)
        #expect(liste.count == 2)
        #expect(liste[0].onlineLetzte30 == 1)
        #expect(liste[0].offen == 1)
        #expect(liste[0].aktivText == "1 online in 30 Tagen")
        #expect(liste[1].name == Formate.nameEinzeln)
        #expect(liste[1].kuerzel == FolgeFarbe.kuerzelEinzeln)
        #expect(liste[1].aktivText == "Nichts online in 30 Tagen")
        #expect(!liste.contains { $0.istZuletztDran })
    }

    @Test("Wie lange her: heute, gestern, Tage, Wochen, Monate")
    func vorText() {
        let heute = Self.heute
        #expect(DrehUebersicht.vorText(heute, heute: heute) == "heute")
        #expect(DrehUebersicht.vorText(heute.plus(tage: 3), heute: heute) == "heute")
        #expect(DrehUebersicht.vorText(heute.plus(tage: -1), heute: heute) == "gestern")
        #expect(DrehUebersicht.vorText(heute.plus(tage: -5), heute: heute) == "vor 5 Tagen")
        #expect(DrehUebersicht.vorText(heute.plus(tage: -14), heute: heute) == "vor 2 Wochen")
        #expect(DrehUebersicht.vorText(heute.plus(tage: -90), heute: heute) == "vor 3 Monaten")
    }

    // MARK: Follower als Tagesstand

    @Test("Follower: die Karte zeigt den Stand „erster → letzter“, nicht den Zuwachs; je Punkt der genaue Stand")
    func followerStand() throws {
        let reihe = PlattformFollower(plattform: .youtube, tage: [
            TagesFollower(tag: Self.heute.plus(tage: -2), follower: 1200),
            TagesFollower(tag: Self.heute.plus(tage: -1), follower: 1210),
            TagesFollower(tag: Self.heute, follower: 1230),
        ])
        let zahlen = UebersichtZahlen(followerTage: [reihe])
        let verlauf = Uebersicht.verlauf(zahlen, auswahl: .gesamt, zeitraum: .tage7, heute: Self.heute)
        let anfang = try #require(verlauf.followerAnfang)
        let ende = try #require(verlauf.followerEnde)
        #expect(verlauf.followerStandZeile == ZahlenText.genau(anfang) + " → " + ZahlenText.genau(ende))
        #expect(ende == 1230)
        #expect(!verlauf.followerStandZeile.contains("+"))
        let letzter = try #require(verlauf.punkte.last)
        #expect(letzter.followerStandText == ZahlenText.genau(1230))
    }

    @Test("Follower: ohne Angabe „–“, bei gleichem Stand nur eine Zahl")
    func followerOhne() {
        let leer = Uebersicht.verlauf(UebersichtZahlen(), auswahl: .gesamt, zeitraum: .tage7, heute: Self.heute)
        #expect(leer.followerStandZeile == ZahlenText.fehlt)
        #expect(leer.punkte.allSatisfy { $0.followerStandText == ZahlenText.fehlt })
        let gleich = PlattformFollower(plattform: .youtube, tage: [TagesFollower(tag: Self.heute.plus(tage: -3), follower: 500)])
        let verlauf = Uebersicht.verlauf(UebersichtZahlen(followerTage: [gleich]), auswahl: .gesamt, zeitraum: .tage7, heute: Self.heute)
        #expect(verlauf.followerStandZeile == ZahlenText.genau(500))
    }
}

@Suite("Design Runde 6: Blättern im Zeitraum")
struct ZeitraumBlaetternTests {
    @Test("Woche, Monat und Jahr: vor und zurück ergibt den Ausgangstag, die Woche bleibt eine Woche")
    func blaettern() {
        let heute = DesignRunde6Tests.heute
        for ansicht in [KalenderAnsicht.woche, .monat, .jahr] {
            let vor = RhythmusAnsicht.geblaettert(heute, ansicht: ansicht, richtung: 1)
            #expect(vor > heute)
            #expect(RhythmusAnsicht.geblaettert(vor, ansicht: ansicht, richtung: -1) == heute)
        }
        let naechste = RhythmusAnsicht.geblaettert(heute, ansicht: .woche, richtung: 1)
        let abstand = naechste.montag.tagNummer - heute.montag.tagNummer
        #expect(abstand == 7)
        let monatsende = K.tag("2026-01-31")
        let februar = RhythmusAnsicht.geblaettert(monatsende, ansicht: .monat, richtung: 1)
        #expect(februar.monat == 2)
        let letzter = februar.tageImMonat
        #expect(februar.tag == letzter)
    }
}

private extension Video {
    /// Ein erfundenes Video mit einem Termin (oder ohne).
    static func mitTermin(_ termin: Kalendertag?) -> Video {
        var video = K.video("Test")
        video.termin = termin
        return video
    }
}
