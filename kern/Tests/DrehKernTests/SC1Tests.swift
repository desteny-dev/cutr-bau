import Foundation
import Testing
@testable import DrehKern

/// Auftrag SC1: die Schnitt-Ansicht im Kern. Erfundene Daten: ein dynamischer Dreh mit drei Teilen, Teil 2 hat drei Takes
/// und den Wunsch Kamera A; drei Geräte (D = Regie, A, B) laufen über den ganzen Dreh.
struct SC1Beispiel {
    let stand: SchnittStand
    let teile: [Kennung]
    let drehId: Kennung
    /// Die Takes von Teil 2 (1, 2, 3).
    let takes2: [Kennung]
    let regie: Kennung
    let kameraA: Kennung
    let kameraB: Kennung

    static let ende = 50_000

    /// Streng steigende Uhrzeiten nach dem Dreh (der Dreh beginnt bei 0).
    static func jetzt(_ n: Int) -> Zeitpunkt { Zeitpunkt(millisekunden: 100_000 + n * 1_000) }

    static func bauen(stille: Bool? = false, sprechstellen: [Sprechstelle] = [], mitBestem: Bool = true,
                      mitKameraA: Bool = true) -> SC1Beispiel {
        let t1 = Teil(titel: "Begrüßung", art: .sprechen, text: ["Hallo zusammen."])
        let t2 = Teil(titel: "Leim", art: .sprechen, text: ["Erst der Leim."], kameraWunsch: .a)
        let t3 = Teil(titel: "Schluss", art: .sprechen, text: ["Bis bald."])
        let videoId = Kennung()
        let plan = Plan(videoId: videoId, abschnitte: [Abschnitt(titel: "Tisch", farbe: 1, zielDauerMs: 60_000, teile: [t1, t2, t3])])
        let video = Video(id: videoId, kanalId: Kennung(), titel: "Der Tisch", zielLaengeMs: 30_000, stilleAuslassen: stille,
                          angelegtAm: Zeitpunkt(millisekunden: 0))
        let tk1 = Kennung()
        let tk2 = [Kennung(), Kennung(), Kennung()]
        let tk3 = Kennung()
        func ganz(_ id: Kennung, _ bereich: Kennung, _ von: Int, _ bis: Int) -> ErkannterTake {
            ErkannterTake(takeId: id, bereichId: bereich, vonMs: von, bisMs: bis,
                          saetze: [TakeSatz(satz: 0, vonMs: von + 500, bisMs: bis - 500, abdeckung: 95)], abdeckung: 95, ganz: true)
        }
        let erkannt = [
            ganz(tk1, t1.id, 1_000, 6_000),
            ganz(tk2[0], t2.id, 8_000, 14_000),
            ganz(tk2[1], t2.id, 16_000, 22_000),
            ganz(tk2[2], t2.id, 26_000, 33_000),
            ganz(tk3, t3.id, 36_000, 42_000),
        ]
        let regie = Kennung()
        let drehId = Kennung()
        var ereignisse = [
            Ereignis.aufnahmeStart(drehId: drehId, regieId: regie, zeitMs: 0, bereichId: t1.id),
            Ereignis(drehId: drehId, geraetId: regie, zeitMs: ende, art: .aufnahmeEnde),
            Ereignis.takesErkannt(drehId: drehId, regieId: regie, zeitMs: ende,
                                  inhalt: TakesErkannt(clip: 1, takes: erkannt, pruefen: [])),
        ]
        if mitBestem {
            ereignisse.append(Ereignis.besterTake(drehId: drehId, regieId: regie, zeitMs: ende, takeId: tk2[1], bereichId: t2.id))
        }
        let dreh = Dreh(id: drehId, videoId: videoId, nummer: 1, art: .dynamisch, teilIds: [], start: Zeitpunkt(millisekunden: 0))
        let gD = Geraet(id: regie, name: "Regie", rolle: .regie, buchstabe: .d)
        let gA = Geraet(name: "Kamera A", rolle: .kamera, buchstabe: .a)
        let gB = Geraet(name: "Kamera B", rolle: .kamera, buchstabe: .b)
        let clips = [(gD, "D"), (gA, "A"), (gB, "B")].map { paar in
            Clip(drehId: drehId, geraetId: paar.0.id, dateiname: "SC1_L01_" + paar.1 + "_001.mov",
                 start: Zeitpunkt(millisekunden: 0), dauerMs: ende, startDrehMs: 0)
        }
        // Stück 2 auf Kamera A: von Hand gewählt (A ist im Plan nur ein Wunsch, der nie von selbst genommen wird).
        let dokument = mitKameraA
            ? SchnittDokument.neu(video: videoId).mitKorrektur(.neueKamera(.a, teil: t2.id, am: Zeitpunkt(millisekunden: 90_000)))
            : nil
        let stand = SchnittStand(
            plan: plan, video: video, drehs: [DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse)], clips: clips,
            geraete: [gD, gA, gB], dokument: dokument, sprechstellen: sprechstellen)
        return SC1Beispiel(stand: stand, teile: [t1.id, t2.id, t3.id], drehId: drehId, takes2: tk2, regie: regie,
                           kameraA: gA.id, kameraB: gB.id)
    }
}

/// Kurzform einer Ansicht für Vergleiche (ohne Kennungen): Dauer, je Stück Take, Lage und Kamera-Reihe, Stellen, Pausen.
func sc1Kurz(_ a: SchnittAnsicht) -> [String] {
    var aus = ["dauer \(a.dauerMs)", "stille \(a.stilleAn)"]
    for s in a.stuecke {
        let kameras = s.kameras.map { k in "\(k.buchstabe.rawValue)\(k.filmVonMs)-\(k.filmBisMs)" }.joined(separator: ",")
        aus.append("\(s.name) T\(s.takeNummer) \(s.filmVonMs)-\(s.filmBisMs) [\(kameras)] \(s.uebergangText)")
    }
    for st in a.stellen { aus.append("raus \(st.drehVonMs)-\(st.drehBisMs) \(st.herkunft.map { $0.rawValue })") }
    for p in a.pausen { aus.append("pause \(p.drehVonMs)-\(p.drehBisMs) \(p.raus)") }
    return aus
}

/// Sprechstellen: in jedem Take gesprochen, nur in Take 2 von Teil 2 eine Pause von 2,5 s (17,5–20 s).
func sc1Sprechstellen(_ drehId: Kennung) -> [Sprechstelle] {
    let stellen: [(Int, Int)] = [(1_000, 6_000), (8_000, 14_000), (16_000, 17_500), (20_000, 22_000), (26_000, 33_000), (36_000, 42_000)]
    return stellen.map { paar in Sprechstelle(drehId: drehId, vonMs: paar.0, bisMs: paar.1, quelle: .wort) }
}

@Suite("SC1 Schnitt-Ansicht")
struct SC1Tests {
    @Test("Probe: Rohschnitt und Takes-Seite sagen für Teil 2 dasselbe")
    func probe() {
        let b = SC1Beispiel.bauen()
        let a = SchnittAnsicht(b.stand)
        #expect(a.stuecke.count == 3)
        #expect(a.stuecke[1].takeNummer == 2)
        #expect(a.lage.wahl(b.teile[1])?.giltNummer == 2)
        #expect(a.stuecke[1].kameras.first?.buchstabe == .a)
        #expect(a.stuecke[1].kameras.count == 1)
        #expect(a.zielMs == 30_000)
    }

    @Test("Beispiel: Take 3, Kamera bleibt A, teilen bei 0:04 auf B, zweimal Rückgängig")
    func beispiel() throws {
        let b = SC1Beispiel.bauen()
        var arbeit = SchnittBearbeitung(b.stand)
        let vorher = arbeit.ansicht
        let take2 = try #require(vorher.takes(teil: b.teile[1]).first { z in z.wahl.nummer == 2 })
        let take3 = try #require(vorher.takes(teil: b.teile[1]).first { z in z.wahl.nummer == 3 })
        #expect(take2.wahl.gewaehlt)

        let tausch = try #require(vorher.tausche(teil: b.teile[1], drehId: b.drehId, nummer: 3, jetzt: SC1Beispiel.jetzt(1)))
        #expect(tausch.text == "Take 3 gewählt")
        arbeit.ausfuehren(tausch)
        let getauscht = arbeit.ansicht
        #expect(getauscht.stuecke[1].takeNummer == 3)
        #expect(getauscht.stuecke[1].kameras.map { k in k.buchstabe } == [.a])
        // Länge und Folgestücke rücken nach, um genau den Unterschied der Takes.
        let mehr = take3.wahl.dauerMs - take2.wahl.dauerMs
        let stueckMehr = getauscht.stuecke[1].dauerMs - vorher.stuecke[1].dauerMs
        let gerueckt = getauscht.stuecke[2].filmVonMs - vorher.stuecke[2].filmVonMs
        let filmMehr = getauscht.dauerMs - vorher.dauerMs
        #expect(stueckMehr == mehr)
        #expect(gerueckt == mehr)
        #expect(filmMehr == mehr)
        #expect(getauscht.stuecke[2].filmVonMs == getauscht.stuecke[1].filmBisMs)

        let stelle = getauscht.stuecke[1].filmVonMs + 4_000
        #expect(getauscht.kannTeilen(filmMs: stelle))
        let teilung = try #require(getauscht.teilen(filmMs: stelle, jetzt: SC1Beispiel.jetzt(2)))
        let teilText = SchnittTexte.geteilt(filmMs: stelle, kamera: .b)
        #expect(teilung.text == teilText)
        arbeit.ausfuehren(teilung)
        let geteilt = arbeit.ansicht
        let kameras = geteilt.stuecke[1].kameras
        #expect(kameras.map { k in k.buchstabe } == [.a, .b])
        #expect(kameras.last?.filmVonMs == stelle)
        #expect(kameras.last?.mitten == true)
        #expect(kameras.last?.filmBisMs == geteilt.stuecke[1].filmBisMs)
        // Die Teilung ändert die Länge nicht.
        #expect(geteilt.dauerMs == getauscht.dauerMs)

        arbeit.rueckgaengig(jetzt: SC1Beispiel.jetzt(3))
        arbeit.rueckgaengig(jetzt: SC1Beispiel.jetzt(4))
        let zurueck = arbeit.ansicht
        #expect(zurueck.stuecke[1].takeNummer == 2)
        #expect(zurueck.stuecke[1].kameras.map { k in k.buchstabe } == [.a])
        #expect(zurueck.rohschnitt == vorher.rohschnitt)
        #expect(!arbeit.kannRueckgaengig)

        // Wiederholen bringt beides zurück.
        arbeit.wiederholen(jetzt: SC1Beispiel.jetzt(5))
        arbeit.wiederholen(jetzt: SC1Beispiel.jetzt(6))
        #expect(sc1Kurz(arbeit.ansicht) == sc1Kurz(geteilt))
        #expect(!arbeit.kannWiederholen)
    }

    @Test("Kamera-Spur: Teilen gibt zwei Bau-Stücke; ohne Teilung bleibt der Rohschnitt ohne Spur")
    func kameraSpurBau() throws {
        let b = SC1Beispiel.bauen()
        let vorher = SchnittAnsicht(b.stand)
        #expect(vorher.rohschnitt.stuecke.allSatisfy { s in s.kameraSpur.isEmpty })
        let json = try #require(String(data: try Kodierung.schreiben(vorher.rohschnitt), encoding: .utf8))
        #expect(!json.contains("kamera_spur"))
        func bauStuecke(_ a: SchnittAnsicht) -> [BauStueck] {
            a.ergebnis.bauPlan.abschnitte.flatMap { ab in ab.stuecke }.filter { s in s.teilId == b.teile[1] }
        }
        let w = try #require(vorher.teilen(filmMs: vorher.stuecke[1].filmVonMs + 3_000, jetzt: SC1Beispiel.jetzt(1)))
        let nachher = SchnittAnsicht(b.stand.mit(w))
        let einsMehr = bauStuecke(vorher).count + 1
        #expect(bauStuecke(nachher).count == einsMehr)
        #expect(bauStuecke(nachher).map { s in s.kamera } == [.a, .b])
        #expect(nachher.ergebnis.bauPlan.dauerMs == vorher.ergebnis.bauPlan.dauerMs)
    }

    @Test("Kante ziehen: an der Take-Grenze geklemmt, nie kürzer als 1 s")
    func kanten() throws {
        let b = SC1Beispiel.bauen()
        var arbeit = SchnittBearbeitung(b.stand)
        let a0 = arbeit.ansicht
        let t1 = try #require(a0.lage.take(b.takes2[0]))
        let t2vorher = try #require(a0.lage.take(b.takes2[1]))
        // Anfang von Take 2 weit nach vorn: höchstens bis ans Ende von Take 1.
        arbeit.ausfuehren(a0.kante(teil: b.teile[1], seite: .anfang, umMs: 6_000, jetzt: SC1Beispiel.jetzt(1)))
        let a1 = arbeit.ansicht
        let t2 = try #require(a1.lage.take(b.takes2[1]))
        #expect(t2.vonMs < t2vorher.vonMs)
        #expect(t2.vonMs >= t1.bisMs)
        #expect(a1.stuecke[1].dauerMs > a0.stuecke[1].dauerMs)
        #expect(a1.stuecke[2].filmVonMs == a1.stuecke[1].filmBisMs)
        // Ende weit nach vorn: der Take bleibt mindestens 1 s lang.
        arbeit.ausfuehren(a1.kante(teil: b.teile[1], seite: .ende, umMs: -60_000, jetzt: SC1Beispiel.jetzt(2)))
        let t2kurz = try #require(arbeit.ansicht.lage.take(b.takes2[1]))
        #expect(t2kurz.dauerMs >= SchnittAnsicht.kuerzesterTeilMs)
        #expect(t2kurz.dauerMs < t2.dauerMs)
        // Nichts zu ziehen: nil.
        #expect(arbeit.ansicht.kante(teil: b.teile[1], seite: .ende, umMs: 0, jetzt: SC1Beispiel.jetzt(3)) == nil)
        arbeit.rueckgaengig(jetzt: SC1Beispiel.jetzt(4))
        arbeit.rueckgaengig(jetzt: SC1Beispiel.jetzt(5))
        #expect(arbeit.ansicht.rohschnitt == a0.rohschnitt)
    }

    @Test("Stelle raus über eine Stück-Grenze: je Stück eine Auslassung, der Film wird genau so viel kürzer")
    func rausUeberGrenze() throws {
        let b = SC1Beispiel.bauen()
        var arbeit = SchnittBearbeitung(b.stand)
        let a0 = arbeit.ansicht
        let von = a0.stuecke[0].filmBisMs - 1_000
        let bis = a0.stuecke[1].filmVonMs + 1_500
        let w = try #require(a0.raus(vonMs: von, bisMs: bis, jetzt: SC1Beispiel.jetzt(1)))
        #expect(w.neueKorrekturen.count == 2)
        #expect(w.neueKorrekturen.allSatisfy { k in k.teilId == nil && k.zustand == .gilt && k.quelle == .hand })
        let laenge = bis - von
        let rausText = SchnittTexte.herausgenommen(laenge)
        #expect(w.text == rausText)
        arbeit.ausfuehren(w)
        let a1 = arbeit.ansicht
        let kuerzer = a0.dauerMs - a1.dauerMs
        #expect(kuerzer == laenge)
        #expect(a1.stellen.count == 2)
        #expect(a1.stellen.allSatisfy { st in st.herkunft == [.hand] && !st.gestrichelt })
        #expect(arbeit.stand.dokument?.maengel.isEmpty == true)
        // Zu kurz: nil.
        #expect(a1.raus(vonMs: 100, bisMs: 250, jetzt: SC1Beispiel.jetzt(2)) == nil)
        // Eine Stelle zurückholen: der Film wird um ihre Länge länger.
        let erste = a1.stellen[0]
        arbeit.ausfuehren(a1.zurueckholen(erste, jetzt: SC1Beispiel.jetzt(3)))
        let laenger = arbeit.ansicht.dauerMs - a1.dauerMs
        #expect(laenger == erste.dauerMs)
        #expect(arbeit.ansicht.stellen.count == 1)
        #expect(arbeit.stand.dokument?.maengel.isEmpty == true)
        arbeit.rueckgaengig(jetzt: SC1Beispiel.jetzt(4))
        #expect(arbeit.ansicht.rohschnitt == a1.rohschnitt)
        arbeit.rueckgaengig(jetzt: SC1Beispiel.jetzt(5))
        #expect(arbeit.ansicht.rohschnitt == a0.rohschnitt)
    }

    @Test("Pausen: einzeln behalten und wieder raus, alle auf einmal aus und an")
    func pausen() throws {
        let b = SC1Beispiel.bauen(stille: nil)
        var stand = b.stand
        stand.sprechstellen = sc1Sprechstellen(b.drehId)
        var arbeit = SchnittBearbeitung(stand)
        let a0 = arbeit.ansicht
        #expect(a0.stilleAn)
        let pause = try #require(a0.pausen.first { p in p.raus && p.teilId == b.teile[1] })
        #expect(a0.stilleAnzahl >= 1)
        #expect(a0.stellen.contains { st in st.herkunft == [.stille] && st.gestrichelt })

        let bleibt = try #require(a0.pauseUmschalten(pause, jetzt: SC1Beispiel.jetzt(1)))
        #expect(bleibt.text == "Pause bleibt")
        arbeit.ausfuehren(bleibt)
        let a1 = arbeit.ansicht
        let pauseMehr = a1.dauerMs - a0.dauerMs
        #expect(pauseMehr == pause.dauerMs)
        let behalten = try #require(a1.pausen.first { p in !p.raus })
        #expect(behalten.korrekturId != nil)
        #expect(arbeit.stand.dokument?.maengel.isEmpty == true)

        let wiederRaus = try #require(a1.pauseUmschalten(behalten, jetzt: SC1Beispiel.jetzt(2)))
        #expect(wiederRaus.text == "Pause raus")
        arbeit.ausfuehren(wiederRaus)
        #expect(arbeit.ansicht.rohschnitt == a0.rohschnitt)

        let aus = try #require(arbeit.ansicht.stille(raus: false))
        #expect(aus.text == "Stille bleibt im Film")
        let schritte = arbeit.ausfuehren(aus)
        let erwartet = Aenderung.videoAendern(video: b.stand.video.id, feld: .stilleAuslassen(false))
        #expect(schritte.count == 1)
        #expect(schritte.first?.aenderung == erwartet)
        #expect(!arbeit.ansicht.stilleAn)
        // Stille aus (SN): die Pausen bleiben sichtbar, alle „bleibt“, damit man sie wieder herausnehmen kann.
        #expect(!arbeit.ansicht.pausen.isEmpty)
        #expect(arbeit.ansicht.pausen.allSatisfy { p in !p.raus && p.korrekturId == nil })
        #expect(arbeit.ansicht.stilleAnzahl == 0)
        #expect(arbeit.ansicht.dauerMs > a0.dauerMs)
        #expect(arbeit.ansicht.stille(raus: false) == nil)

        // Rückgängig über alle drei: wieder wie am Anfang (Stille-Angabe wieder nil).
        arbeit.rueckgaengig(jetzt: SC1Beispiel.jetzt(3))
        #expect(arbeit.stand.video.stilleAuslassen == nil)
        arbeit.rueckgaengig(jetzt: SC1Beispiel.jetzt(4))
        #expect(sc1Kurz(arbeit.ansicht) == sc1Kurz(a1))
        arbeit.rueckgaengig(jetzt: SC1Beispiel.jetzt(5))
        #expect(arbeit.ansicht.rohschnitt == a0.rohschnitt)
        #expect(arbeit.stand.dokument?.maengel.isEmpty == true)
    }

    @Test("Übergang: Blende und harter Schnitt, fremde Namen bleiben lesbar")
    func uebergang() throws {
        let b = SC1Beispiel.bauen()
        var arbeit = SchnittBearbeitung(b.stand)
        #expect(arbeit.ansicht.stuecke[1].uebergang == .schnitt)
        #expect(arbeit.ansicht.uebergang(teil: b.teile[1], .schnitt, jetzt: SC1Beispiel.jetzt(1)) == nil)
        let w = try #require(arbeit.ansicht.uebergang(teil: b.teile[1], .blende, jetzt: SC1Beispiel.jetzt(2)))
        #expect(w.text == "Übergang: Blende")
        arbeit.ausfuehren(w)
        #expect(arbeit.ansicht.stuecke[1].uebergang == .blende)
        #expect(arbeit.ansicht.rohschnitt.marker.contains { m in m.art == .uebergang && m.text == "Blende" })
        arbeit.ausfuehren(arbeit.ansicht.uebergang(teil: b.teile[1], .schnitt, jetzt: SC1Beispiel.jetzt(3)))
        #expect(arbeit.ansicht.stuecke[1].uebergang == .schnitt)
        #expect(arbeit.ansicht.stuecke[1].uebergangText == "Harter Schnitt")
        // Ein fremder Name (z. B. von Claude): bleibt als Text stehen.
        var stand = b.stand
        stand.dokument = stand.dokument?.mitKorrektur(.neuerUebergang("Wischen", teil: b.teile[2], am: SC1Beispiel.jetzt(4)))
        let fremd = SchnittAnsicht(stand)
        #expect(fremd.stuecke[2].uebergangText == "Wischen")
        #expect(fremd.stuecke[2].uebergang == .schnitt)
    }

    @Test("Empfehlung und deine Bewertung bleiben je Take getrennt")
    func bewertung() throws {
        let b = SC1Beispiel.bauen()
        var arbeit = SchnittBearbeitung(b.stand)
        let zeile = try #require(arbeit.ansicht.takes(teil: b.teile[1]).first { z in z.wahl.nummer == 2 })
        let empfehlung = zeile.blick?.empfehlung
        #expect(empfehlung != nil)
        #expect(zeile.blick?.nutzer == nil)
        #expect(zeile.inhalt != nil)
        arbeit.ausfuehren(arbeit.ansicht.bewerte(takeId: b.takes2[1], wert: .schlecht, jetzt: SC1Beispiel.jetzt(1)))
        let danach = try #require(arbeit.ansicht.takes(teil: b.teile[1]).first { z in z.wahl.nummer == 2 })
        #expect(danach.blick?.nutzer?.wert == .schlecht)
        #expect(danach.blick?.empfehlung == empfehlung)
        arbeit.rueckgaengig(jetzt: SC1Beispiel.jetzt(2))
        let zurueck = try #require(arbeit.ansicht.takes(teil: b.teile[1]).first { z in z.wahl.nummer == 2 })
        #expect(zurueck.blick?.nutzer == nil)
    }

    @Test("Rückgängig und Wiederholen über alle Arten von Änderungen")
    func rueckgaengigAlleArten() throws {
        let b = SC1Beispiel.bauen(stille: nil)
        var stand = b.stand
        stand.sprechstellen = sc1Sprechstellen(b.drehId)
        var arbeit = SchnittBearbeitung(stand)
        var n = 0
        func jetzt() -> Zeitpunkt { n += 1; return SC1Beispiel.jetzt(n) }
        var staende: [SchnittAnsicht] = [arbeit.ansicht]
        var texte: [String] = []
        func tu(_ w: SchnittWirkung?) throws {
            let wirkung = try #require(w)
            texte.append(wirkung.text)
            arbeit.ausfuehren(wirkung)
            staende.append(arbeit.ansicht)
        }
        try tu(arbeit.ansicht.tausche(teil: b.teile[1], drehId: b.drehId, nummer: 3, jetzt: jetzt()))
        try tu(arbeit.ansicht.kamera(teil: b.teile[0], buchstabe: .b, jetzt: jetzt()))
        try tu(arbeit.ansicht.teilen(filmMs: arbeit.ansicht.stuecke[1].filmVonMs + 3_000, jetzt: jetzt()))
        let geteilt = arbeit.ansicht.stuecke[1]
        let zweiteHaelfte = try #require(geteilt.kameras.last).filmVonMs + 500
        try tu(arbeit.ansicht.kamera(teil: b.teile[1], buchstabe: .d, filmMs: zweiteHaelfte, jetzt: jetzt()))
        try tu(arbeit.ansicht.kante(teil: b.teile[2], seite: .ende, umMs: 1_000, jetzt: jetzt()))
        try tu(arbeit.ansicht.raus(vonMs: arbeit.ansicht.stuecke[0].filmBisMs - 800, bisMs: arbeit.ansicht.stuecke[1].filmVonMs + 800,
                                   jetzt: jetzt()))
        let handStelle = try #require(arbeit.ansicht.stellen.first { st in st.herkunft.contains(.hand) })
        try tu(arbeit.ansicht.zurueckholen(handStelle, jetzt: jetzt()))
        let pause = try #require(arbeit.ansicht.pausen.first { p in p.raus })
        try tu(arbeit.ansicht.pauseUmschalten(pause, jetzt: jetzt()))
        let behalten = try #require(arbeit.ansicht.pausen.first { p in !p.raus })
        try tu(arbeit.ansicht.pauseUmschalten(behalten, jetzt: jetzt()))
        try tu(arbeit.ansicht.stille(raus: false))
        try tu(arbeit.ansicht.uebergang(teil: b.teile[2], .blende, jetzt: jetzt()))
        try tu(arbeit.ansicht.bewerte(takeId: b.takes2[2], wert: .teilsGut, jetzt: jetzt()))
        #expect(arbeit.stand.dokument?.maengel.isEmpty == true)
        // Jeder Schritt hat etwas geändert (außer der Bewertung, die den Film nicht ändert).
        for i in 1..<(staende.count - 1) {
            let davor = sc1Kurz(staende[i - 1])
            let text = texte[i - 1]
            #expect(sc1Kurz(staende[i]) != davor, "Schritt \(i): \(text)")
        }
        #expect(arbeit.letzteAenderung == texte.last)

        // Alles zurück, Schritt für Schritt: jedes Mal genau der Stand davor.
        for i in stride(from: staende.count - 2, through: 0, by: -1) {
            let zurueckErgebnis = arbeit.rueckgaengig(jetzt: jetzt())
            let r = try #require(zurueckErgebnis)
            let zurueckText = SchnittTexte.rueckgaengigVorsatz + texte[i]
            #expect(r.wirkung.text == zurueckText)
            #expect(arbeit.ansicht.rohschnitt == staende[i].rohschnitt, "zurück vor: \(texte[i])")
            #expect(arbeit.stand.video == staende[i].stand.video)
        }
        #expect(arbeit.ansicht.takes(teil: b.teile[1]).allSatisfy { z in z.blick?.nutzer == nil })
        #expect(arbeit.rueckgaengig(jetzt: jetzt()) == nil)
        #expect(arbeit.stand.dokument?.maengel.isEmpty == true)

        // Alles wieder vor: jedes Mal derselbe Film wie beim ersten Mal.
        for i in 1..<staende.count {
            let vorErgebnis = arbeit.wiederholen(jetzt: jetzt())
            let r = try #require(vorErgebnis)
            let vorText = texte[i - 1]
            #expect(r.wirkung.text == vorText)
            #expect(sc1Kurz(arbeit.ansicht) == sc1Kurz(staende[i]), "wieder: \(vorText)")
        }
        #expect(arbeit.wiederholen(jetzt: jetzt()) == nil)
        #expect(arbeit.stand.dokument?.maengel.isEmpty == true)
        let letzte = try #require(arbeit.ansicht.takes(teil: b.teile[1]).first { z in z.wahl.nummer == 3 })
        #expect(letzte.blick?.nutzer?.wert == .teilsGut)
    }

    @Test("Speichern und Laden: die Schritte ergeben dasselbe Dokument, JSON hin und zurück, derselbe Film")
    func speichernLaden() throws {
        let b = SC1Beispiel.bauen(mitKameraA: false)
        #expect(b.stand.dokument == nil)
        var arbeit = SchnittBearbeitung(b.stand)
        var schnitt: Dokument?
        var video: Dokument? = .video(b.stand.video)
        var n = 0
        func jetzt() -> Zeitpunkt { n += 1; return SC1Beispiel.jetzt(n) }
        func speichern(_ schritte: [Schritt]) {
            for s in schritte {
                if case .videoAendern = s.aenderung {
                    video = s.anwenden(auf: video).dokument
                } else {
                    schnitt = s.anwenden(auf: schnitt).dokument
                }
            }
        }
        let erste = arbeit.ausfuehren(arbeit.ansicht.kamera(teil: b.teile[1], buchstabe: .a, jetzt: jetzt()))
        if case .schnittAnlegen(let d) = erste.first?.aenderung {
            #expect(d.id == arbeit.stand.dokument?.id)
        } else {
            Issue.record("Der erste Schritt legt das Schnitt-Dokument an.")
        }
        speichern(erste)
        speichern(arbeit.ausfuehren(arbeit.ansicht.uebergang(teil: b.teile[2], .blende, jetzt: jetzt())))
        speichern(arbeit.ausfuehren(arbeit.ansicht.raus(vonMs: 2_000, bisMs: 3_000, jetzt: jetzt())))
        speichern(arbeit.ausfuehren(arbeit.ansicht.stille(raus: true)))
        // Änderungen, die als Ereignis des Drehs gespeichert werden.
        let tausch = try #require(arbeit.ansicht.tausche(teil: b.teile[1], drehId: b.drehId, nummer: 3, jetzt: jetzt()))
        #expect(!tausch.ereignisse.isEmpty)
        speichern(arbeit.ausfuehren(tausch))
        let teilStelle = arbeit.ansicht.stuecke[1].filmVonMs + 3_000
        speichern(arbeit.ausfuehren(try #require(arbeit.ansicht.teilen(filmMs: teilStelle, jetzt: jetzt()))))
        speichern(arbeit.ausfuehren(try #require(arbeit.ansicht.kante(teil: b.teile[0], seite: .ende, umMs: 500, jetzt: jetzt()))))
        speichern(arbeit.ausfuehren(try #require(arbeit.ansicht.bewerte(takeId: b.takes2[2], wert: .gut, jetzt: jetzt()))))
        speichern(arbeit.rueckgaengig(jetzt: jetzt())?.schritte ?? [])
        speichern(arbeit.rueckgaengig(jetzt: jetzt())?.schritte ?? [])
        speichern(arbeit.rueckgaengig(jetzt: jetzt())?.schritte ?? [])
        speichern(arbeit.wiederholen(jetzt: jetzt())?.schritte ?? [])
        // Noch einmal: das Teilen aufgehoben und neu.
        let mitStille = arbeit.ansicht.rohschnitt
        speichern(arbeit.rueckgaengig(jetzt: jetzt())?.schritte ?? [])
        speichern(arbeit.wiederholen(jetzt: jetzt())?.schritte ?? [])
        #expect(arbeit.ansicht.rohschnitt == mitStille)
        #expect(arbeit.ansicht.stuecke[1].takeNummer == 3)
        #expect(arbeit.ansicht.stuecke[1].kameras.count == 2)
        #expect(schnitt?.schnitt == arbeit.stand.dokument)
        #expect(video?.video == arbeit.stand.video)

        let gespeichert = try #require(arbeit.stand.dokument)
        let gelesen = try Kodierung.lesen(SchnittDokument.self, aus: try Kodierung.schreiben(gespeichert))
        #expect(gelesen == gespeichert)
        #expect(gelesen.maengel.isEmpty)
        var geladen = b.stand
        geladen.dokument = gelesen
        geladen.video = arbeit.stand.video
        // Die Ereignisse (Tausch, Teilen, Kanten, Bewertung, ihr Rückgängig) über die Ereignis-Datei des Drehs.
        geladen.drehs = try arbeit.stand.drehs.map { d in
            let datei = try EreignisDatei.lesen(try EreignisDatei.schreiben(d.ereignisse))
            #expect(datei.uebersprungen == 0)
            #expect(datei.ereignisse == d.ereignisse)
            return DrehMitEreignissen(dreh: d.dreh, ereignisse: datei.ereignisse)
        }
        #expect(SchnittAnsicht(geladen).rohschnitt == arbeit.ansicht.rohschnitt)
    }

    @Test("Altes Video ohne Schnitt-Daten lädt")
    func altesVideo() throws {
        let b = SC1Beispiel.bauen(stille: nil, mitBestem: false, mitKameraA: false)
        let a = SchnittAnsicht(b.stand)
        #expect(a.stuecke.count == 3)
        #expect(a.stuecke.allSatisfy { s in s.kameras.count == 1 && s.uebergang == .schnitt })
        #expect(a.pausen.isEmpty)
        #expect(a.stellen.isEmpty)
        // Ein Video aus der Zeit vor der Stille-Angabe: JSON ohne „stille_auslassen“.
        let json = try #require(String(data: try Kodierung.schreiben(b.stand.video), encoding: .utf8))
        #expect(!json.contains("stille_auslassen"))
        let video = try Kodierung.lesen(Video.self, aus: Data(json.utf8))
        #expect(video.stilleAuslassen == nil)
        // Die erste Änderung legt das Dokument an.
        var arbeit = SchnittBearbeitung(b.stand)
        let schritte = arbeit.ausfuehren(a.uebergang(teil: b.teile[1], .blende, jetzt: SC1Beispiel.jetzt(1)))
        #expect(schritte.count == 1)
        #expect(arbeit.stand.dokument?.korrekturen.count == 1)
    }

    @Test("Abschnitte über der Reihe und die Griffe von „Stelle raus“")
    func abschnitteUndGriffe() throws {
        let b = SC1Beispiel.bauen()
        let a = SchnittAnsicht(b.stand)
        let lagen = a.abschnittLagen
        #expect(lagen.count == 1)
        #expect(lagen.first?.titel == "Tisch")
        #expect(lagen.first?.filmVonMs == 0)
        #expect(lagen.first?.filmBisMs == a.dauerMs)
        #expect(lagen.first?.erstesTeil == b.teile[0])
        let s = a.stuecke[1]
        let mitte = s.filmVonMs + s.dauerMs / 2
        let griffe = try #require(a.rausAnfang(teil: s.teilId, zeigerMs: mitte))
        let griffVon = mitte - SchnittAnsicht.griffeAnfangMs
        let griffBis = mitte + SchnittAnsicht.griffeAnfangMs
        #expect(griffe.vonMs == griffVon)
        #expect(griffe.bisMs == griffBis)
        // Am Anfang des Stücks: nie davor.
        let vorn = try #require(a.rausAnfang(teil: s.teilId, zeigerMs: 0))
        #expect(vorn.vonMs == s.filmVonMs)
        let vornBis = s.filmVonMs + SchnittAnsicht.griffeAnfangMs
        #expect(vorn.bisMs == vornBis)
        // Die Griffe ergeben eine Stelle, die „raus“ annimmt.
        #expect(a.raus(vonMs: griffe.vonMs, bisMs: griffe.bisMs, jetzt: SC1Beispiel.jetzt(1)) != nil)
    }

    @Test("Alte Drehs: Take tauschen und Kanten als Korrektur, kein Teilen")
    func alteDrehs() throws {
        // Derselbe Dreh, aber eine Take-Korrektur gilt schon: Tauschen wird wieder eine Korrektur.
        let b = SC1Beispiel.bauen()
        var stand = b.stand
        stand.dokument = stand.dokument?.mitKorrektur(.neuerTake(dreh: b.drehId, nummer: 1, teil: b.teile[1], am: SC1Beispiel.jetzt(0)))
        var arbeit = SchnittBearbeitung(stand)
        #expect(arbeit.ansicht.stuecke[1].takeNummer == 1)
        let w = try #require(arbeit.ansicht.tausche(teil: b.teile[1], drehId: b.drehId, nummer: 3, jetzt: SC1Beispiel.jetzt(1)))
        #expect(w.ereignisse.isEmpty)
        #expect(w.neueKorrekturen.first?.art == .take)
        arbeit.ausfuehren(w)
        #expect(arbeit.ansicht.stuecke[1].takeNummer == 3)
        #expect(arbeit.ansicht.tausche(teil: b.teile[1], drehId: b.drehId, nummer: 3, jetzt: SC1Beispiel.jetzt(2)) == nil)
    }
}
