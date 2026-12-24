import Foundation
import Testing
@testable import DrehKern

// Auftrag E04: die Dreh-Seite am echten Dreh. Ein ganzer Dreh mit dem Aufnahme-Dienst (Test-Kamera, Test-Zuhörer, nachgestellter
// Server, echte Dateien): Start, Weiter, Nochmal, Pause, Neustart der App, weiter. Erwartete Zahlen kommen aus dem Code selbst
// (vorher/nachher), nicht aus dem Kopf.

@Suite("Dreh-Seite am echten Dreh (E04)", .serialized)
struct E04DrehSeiteTests {
    typealias H = AufnahmeHilfe

    /// Takes eines Teils an der Pille: gespeicherte Drehs, der laufende an seiner Stelle, ohne den Take, der gerade läuft.
    static func takes(_ gespeichert: [DrehMitEreignissen], _ dreh: Dreh, _ steuerung: DrehSteuerung,
                      _ teil: Kennung) async -> [AufnahmeTakeEingabe] {
        let laufend = DrehMitEreignissen(dreh: dreh, ereignisse: await steuerung.ereignisse())
        let stand = DrehSeitenStand(await steuerung.ansicht())
        let alle = DrehSeite.takes(DrehSeite.mitLaufendem(gespeichert, laufend: laufend), laufend: stand)
        return alle[teil] ?? []
    }

    /// Ein Knopf, wie die Seite ihn ausführt.
    static func tippen(_ knopf: AufnahmeKnopf, _ steuerung: DrehSteuerung) async throws {
        let phase = await steuerung.ansicht().phase
        try await DrehSeite.ausfuehren(DrehSeite.befehl(knopf: knopf, phase: phase), an: steuerung)
    }

    @Test("Ganzer Dreh: Start, Weiter, Nochmal, Pause, Neustart, weiter; Take-Zahl an den Pillen stimmt, Dreh beenden")
    func ganzerDreh() async throws {
        let ordner = H.frischerOrdner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let speicher = SpeicherImArbeitsspeicher()
        let server = TestServer(uhr: AbgleichHilfe.uhr)
        let uhr = HandUhr(100_000)
        let geraetId = KleinerDreh.geraet
        let plan = SteuerungBau.plan()
        let videoId = plan.videoId
        let einstellungen = SteuerungsEinstellungen(countdownMs: 3000)

        // 1. Erster Start der App. Kein Dreh offen: Start legt einen neuen an („Alles“ = Teil für Teil, Takes aus den Knöpfen).
        let a = try await H.geraet(ordner: ordner, speicher: speicher, server: server, uhr: uhr, geraetId: geraetId)
        let leer = await a.abgleich.drehsMitEreignissen()
        #expect(DrehSeite.offenerDreh(videoId: videoId, drehs: leer, plan: plan, geraetId: geraetId) == nil)
        #expect(DrehSeite.befehl(knopf: .start, phase: nil) == .neuerDreh)
        let dreh = try #require(DrehSeite.drehAnlegen(
            videoId: videoId, plan: plan, auswahl: .alles, bisherige: leer.map { $0.dreh }, start: Zeitpunkt(millisekunden: 0)))
        #expect(dreh.art == .teilFuerTeil)
        #expect(dreh.nummer == 1)
        #expect(DrehSeite.auswahl(dreh: dreh, plan: plan) == .alles)
        try await a.abgleich.ausfuehren(Schritt(.drehSpeichern(dreh)))
        let gespeichert = await a.abgleich.drehsMitEreignissen()
        #expect(gespeichert.map { $0.dreh.id } == [dreh.id])

        let s = try await DrehSeite.steuerungAnlegen(dienst: a.dienst, dreh: dreh, plan: plan, textModus: .frei,
                                                     drehs: gespeichert, einstellungen: einstellungen, uhrMs: uhr.uhr)
        #expect(await s.ansicht().textModus == .frei)

        // Start: Countdown, dann läuft die Kamera beim ersten Teil.
        try await Self.tippen(.start, s)
        #expect(await s.ansicht().phase == .countdown)
        uhr.weiter(3000)
        _ = await s.tick()
        let start = await s.ansicht()
        #expect(start.phase == .aufnahme)
        let erster = try #require(start.teilId)
        #expect(erster == plan.alleTeile.first?.id)

        // Weiter: ein guter Take für den ersten Teil, der zweite beginnt.
        let vorWeiter = await Self.takes(gespeichert, dreh, s, erster).count
        uhr.weiter(5000)
        try await Self.tippen(.weiter, s)
        let nachWeiter = await Self.takes(gespeichert, dreh, s, erster)
        #expect(nachWeiter.count == vorWeiter + 1)
        #expect(nachWeiter.last?.bewertung == AufnahmeBewertung.vorschlag(urteil: .gut))
        let a2 = await s.ansicht()
        let zweiter = try #require(a2.teilId)
        #expect(zweiter != erster)
        #expect(a2.phase == .aufnahme)
        // Die laufende Take-Nummer ist die nächste nach denen an der Pille.
        let vorNochmal = await Self.takes(gespeichert, dreh, s, zweiter).count
        #expect(a2.takeNummer == vorNochmal + 1)

        // Nochmal: derselbe Teil, ein Take mehr (schlecht), der nächste Take läuft.
        uhr.weiter(4000)
        try await Self.tippen(.nochmal, s)
        let nachNochmal = await Self.takes(gespeichert, dreh, s, zweiter)
        #expect(nachNochmal.count == vorNochmal + 1)
        #expect(nachNochmal.last?.bewertung == AufnahmeBewertung.vorschlag(urteil: .nochmal))
        let a3 = await s.ansicht()
        #expect(a3.teilId == zweiter)
        #expect(a3.takeNummer == nachNochmal.count + 1)

        // Pause: Kamera aus, derselbe Teil bleibt dran.
        uhr.weiter(3000)
        #expect(DrehSeite.befehl(knopf: .stopp, phase: .aufnahme) == .pause)
        try await Self.tippen(.stopp, s)
        let a4 = await s.ansicht()
        #expect(a4.phase == .pause)
        #expect(a4.teilId == zweiter)
        // Nachtrag 3 zu FP: Zwischen zwei Takes lässt sich die Kamera wechseln.
        #expect(DrehSeite.kameraWechselMoeglich(phase: a4.phase))
        let ereignisseVorher = await s.ereignisse()
        let takesVorher = DrehSeite.takes(DrehSeite.mitLaufendem(
            gespeichert, laufend: DrehMitEreignissen(dreh: dreh, ereignisse: ereignisseVorher)))
        let zweiterVorher = takesVorher[zweiter]?.count ?? 0

        // 2. Neustart der App: alles neu, nur Ordner und Speicher bleiben. Der Dreh ist offen und geht weiter.
        let b = try await H.geraet(ordner: ordner, speicher: speicher, server: server, uhr: uhr, geraetId: geraetId)
        let nachNeustart = await b.abgleich.drehsMitEreignissen()
        let offen = try #require(DrehSeite.offenerDreh(videoId: videoId, drehs: nachNeustart, plan: plan, geraetId: geraetId))
        #expect(offen.id == dreh.id)
        #expect(DrehSeite.auswahl(dreh: offen, plan: plan) == .alles)
        #expect(nachNeustart.first?.ereignisse == ereignisseVorher)
        #expect(DrehSeite.takes(nachNeustart) == takesVorher)

        let w = try await DrehSeite.steuerungWiederaufnehmen(dienst: b.dienst, dreh: offen, plan: plan, drehs: nachNeustart,
                                                            einstellungen: einstellungen, uhrMs: uhr.uhr)
        let b1 = await w.ansicht()
        #expect(b1.phase == .pause)
        #expect(b1.teilId == zweiter)
        #expect(b1.textModus == .frei)
        #expect(DrehSeite.takes(nachNeustart, laufend: DrehSeitenStand(b1)) == takesVorher)

        // Weiter nach dem Neustart: Start, Countdown, derselbe Teil; Weiter gibt ihm einen guten Take.
        #expect(DrehSeite.befehl(knopf: .start, phase: .pause) == .starten)
        try await Self.tippen(.start, w)
        uhr.weiter(3000)
        _ = await w.tick()
        let b2 = await w.ansicht()
        #expect(b2.phase == .aufnahme)
        #expect(b2.teilId == zweiter)
        #expect(b2.takeNummer == zweiterVorher + 1)
        #expect(await Self.takes(nachNeustart, offen, w, zweiter).count == zweiterVorher)
        uhr.weiter(4000)
        try await Self.tippen(.weiter, w)
        let nachNeustartWeiter = await Self.takes(nachNeustart, offen, w, zweiter)
        #expect(nachNeustartWeiter.count == zweiterVorher + 1)
        #expect(nachNeustartWeiter.last?.bewertung == AufnahmeBewertung.vorschlag(urteil: .gut))
        let b3 = await w.ansicht()
        #expect(b3.teilId != zweiter)
        #expect(b3.phase == .aufnahme)

        // 3. Dreh beenden: Take ab, Aufnahme zu, Dreh fertig; mit Ende gespeichert ist er nicht mehr offen.
        await DrehSeite.beenden(w)
        #expect(await w.ansicht().phase == .fertig)
        var beendet = offen
        beendet.ende = Zeitpunkt(millisekunden: 60_000)
        try await b.abgleich.ausfuehren(Schritt(.drehSpeichern(beendet)))
        let danach = await b.abgleich.drehsMitEreignissen()
        #expect(DrehSeite.offenerDreh(videoId: videoId, drehs: danach, plan: plan, geraetId: geraetId) == nil)
        #expect(DrehSeite.befehl(knopf: .start, phase: .fertig) == .neuerDreh)

        // 4. Ein neuer Dreh nur für den zweiten Teil: Nummer 2, und die Take-Nummer zählt über beide Drehs weiter.
        let zweiterDreh = try #require(DrehSeite.drehAnlegen(
            videoId: videoId, plan: plan, auswahl: .teil(zweiter), bisherige: danach.map { $0.dreh },
            start: Zeitpunkt(millisekunden: 3_600_000)))
        #expect(zweiterDreh.nummer == 2)
        #expect(zweiterDreh.art == .teilFuerTeil)
        try await b.abgleich.ausfuehren(Schritt(.drehSpeichern(zweiterDreh)))
        let mitZweitem = await b.abgleich.drehsMitEreignissen()
        let bisher = DrehSeite.takes(mitZweitem)[zweiter]?.count ?? 0
        let n = try await DrehSeite.steuerungAnlegen(dienst: b.dienst, dreh: zweiterDreh, plan: plan, textModus: .ablesen,
                                                     drehs: mitZweitem, einstellungen: einstellungen, uhrMs: uhr.uhr)
        try await Self.tippen(.start, n)
        uhr.weiter(3000)
        _ = await n.tick()
        let c1 = await n.ansicht()
        #expect(c1.teilId == zweiter)
        #expect(c1.takeNummer == bisher + 1)
        await DrehSeite.beenden(n)
    }

    @Test("Knöpfe je Phase: was ein Tipp tut")
    func befehle() {
        #expect(DrehSeite.befehl(knopf: .start, phase: nil) == .neuerDreh)
        #expect(DrehSeite.befehl(knopf: .weiter, phase: nil) == .keiner)
        #expect(DrehSeite.befehl(knopf: .start, phase: .bereit) == .starten)
        #expect(DrehSeite.befehl(knopf: .stopp, phase: .countdown) == .countdownAbbrechen)
        #expect(DrehSeite.befehl(knopf: .nochmal, phase: .nachlauf) == .nochmal)
        #expect(DrehSeite.befehl(knopf: .weiter, phase: .nachlauf) == .weiter)
        #expect(DrehSeite.befehl(knopf: .nochmal, phase: .fertig) == .neuerDreh)
        #expect(DrehSeite.befehl(knopf: .vonVorn, phase: .aufnahme) == .keiner)
        // Nach dem Durchlauf: Von vorn · Nochmal · Weiter – jeder Knopf tut etwas.
        let durchlauf: [AufnahmeKnopf] = [.vonVorn, .nochmal, .weiter]
        let befehle = durchlauf.map { DrehSeite.befehl(knopf: $0, phase: .fertig) }
        #expect(befehle == [.neuerDreh, .neuerDreh, .schliessen])
        #expect(DrehSeite.befehl(knopf: .vonVorn, phase: .nachlauf) == .neuerDreh)
        #expect(DrehSeite.kameraWechselMoeglich(phase: .fertig))
        #expect(DrehSeite.kameraWechselMoeglich(phase: .pause))
        #expect(DrehSeite.kameraWechselMoeglich(phase: .bereit))
        #expect(!DrehSeite.kameraWechselMoeglich(phase: .aufnahme))
        #expect(!DrehSeite.kameraWechselMoeglich(phase: .nachlauf))
        #expect(!DrehSeite.kameraWechselMoeglich(phase: .countdown))
        #expect(DrehSeite.kameraWechselMoeglich(phase: nil))
    }

    @Test("Optionen auf der Dreh-Seite: nur, was wirkt; Kamera vorn/hinten nur vor dem Start")
    func optionen() {
        let vorStart = AufnahmeMenueTeil.imDreh(hatWarnung: false, kameraWechsel: DrehSeite.kameraWechselMoeglich(phase: nil))
        #expect(vorStart == [.kameraSeite, .bildHilfen, .sprechArt, .beenden])
        let imDreh = AufnahmeMenueTeil.imDreh(hatWarnung: true, kameraWechsel: DrehSeite.kameraWechselMoeglich(phase: .aufnahme))
        #expect(imDreh == [.warnungen, .bildHilfen, .sprechArt, .beenden])
        // G1 (A7): Die Bildhilfen wirken auf dem Bild und stehen darum auch im Dreh.
        #expect(imDreh.contains(.bildHilfen))
        #expect(!AufnahmeMenueTeil.kameraSeite.zweck.isEmpty)
        #expect(DrehSeite.kameraWort(.vorn) != DrehSeite.kameraWort(.hinten))
        #expect(DrehSeite.schriftWorte.count == 3)
        // Ein Fehler hat Vorrang vor dem Hinweis der Steuerung; ohne beides kein Satz.
        let mitHinweis = DrehSeitenStand(phase: .pause, hinweis: "Neu gestartet")
        #expect(DrehSeite.meldung(fehler: "Kamera fehlt", stand: mitHinweis) == "Kamera fehlt")
        #expect(DrehSeite.meldung(fehler: nil, stand: mitHinweis) == "Neu gestartet")
        #expect(DrehSeite.meldung(fehler: nil, stand: nil) == nil)
    }

    @Test("Einstellungen je Video: Sprache des Kanals, Kürzel für die Clip-Namen")
    func einstellungen() throws {
        let day13 = try Day13.laden()
        let video = try #require(day13.videos["day13"])
        let alle = Array(day13.videos.values)
        let e = DrehSeite.einstellungen(video: video, kanaele: [day13.kanal], formate: day13.formate, videos: alle)
        #expect(e.sprache == day13.kanal.spracheVideos)
        let kuerzel = FolgeFarbe.dateiKuerzel(von: video, formate: day13.formate, videos: alle)
        #expect(e.videoKuerzel == kuerzel)
        #expect(e.geraet == DrehSeite.geraetBuchstabe)
    }

    @Test("Dreh anlegen: Art aus der Auswahl, nur B-Roll ergibt keinen Dreh; Auswahl kommt nach einem Neustart wieder")
    func anlegen() throws {
        let sprechen = Teil(titel: "Anfang", art: .sprechen, text: ["Hello there."])
        let mitte = Teil(titel: "Mitte", art: .sprechen, text: ["Today we cast a ring."])
        let bild = Teil(titel: "Bild", art: .bRoll, festeDauerMs: 4000)
        let ende = Teil(titel: "Ende", art: .sprechen, text: ["That is all."])
        let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [sprechen, mitte, bild, ende])])
        let jetzt = Zeitpunkt(millisekunden: 0)
        let nurBild = DrehSeite.drehAnlegen(videoId: plan.videoId, plan: plan, auswahl: .teil(bild.id), bisherige: [], start: jetzt)
        #expect(nurBild == nil)
        for auswahl in [AufnahmeAuswahl.alles, .abHier(mitte.id), .vonBis(von: sprechen.id, bis: mitte.id), .teil(ende.id)] {
            let dreh = try #require(DrehSeite.drehAnlegen(videoId: plan.videoId, plan: plan, auswahl: auswahl,
                                                          bisherige: [], start: jetzt))
            #expect(dreh.art == .teilFuerTeil)
            #expect(DrehSeite.auswahl(dreh: dreh, plan: plan) == auswahl)
        }
        let nach = try #require(DrehSeite.drehAnlegen(videoId: plan.videoId, plan: plan, auswahl: .nochmal([mitte.id]),
                                                      bisherige: [], start: jetzt))
        #expect(nach.art == .nachdrehen)
        let alt = Dreh(videoId: plan.videoId, nummer: 4, art: .teilFuerTeil, teilIds: [mitte.id], start: jetzt)
        let fremd = Dreh(videoId: Kennung(), nummer: 9, art: .teilFuerTeil, teilIds: [mitte.id], start: jetzt)
        #expect(DrehSeite.naechsteNummer(videoId: plan.videoId, bisherige: [alt, fremd]) == alt.nummer + 1)
    }

    @Test("Frei sprechen: Die Text-Zeilen zeigen die Stichworte; ohne Schalter bleiben es die Sätze (D10)")
    func freiStichworte() throws {
        let mitWorten = Teil(titel: "Anfang", art: .sprechen, text: ["Hello there my friend.", "Welcome to the shop."],
                             stichworte: ["Begrüßen", "Laden zeigen"])
        let ohneWorte = Teil(titel: "Ende", art: .sprechen, text: ["That is all for now."])
        let plan = PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [mitWorten, ohneWorte])])
        let ablesen = AufnahmeTimelineBau.bauen(plan: plan, tempo: nil, zeigerMs: 0, textModus: .ablesen)
        let frei = AufnahmeTimelineBau.bauen(plan: plan, tempo: nil, zeigerMs: 0, textModus: .frei)
        let ohne = AufnahmeTimelineBau.bauen(plan: plan, tempo: nil, zeigerMs: 0)
        let saetze = mitWorten.text + ohneWorte.text
        #expect(ablesen.textZeilen.map { $0.text } == saetze)
        #expect(ohne.textZeilen.map { $0.text } == saetze)
        let worte = mitWorten.stichworte + [ohneWorte.titel]
        #expect(frei.textZeilen.map { $0.text } == worte)
        #expect(frei.textZeilen.first?.rolle == .jetzt)
        #expect(frei.aktuellerSatz == mitWorten.stichworte.first)
        // Die Sätze der Timeline (Zeit) bleiben dieselben.
        let satzEbene = { (t: AufnahmeTimeline) in t.ebenen.first { $0.art == .satz }?.stuecke.count ?? 0 }
        #expect(satzEbene(frei) == satzEbene(ablesen))
    }

    @Test("Zeiger und Sätze der Seite: am Satz, der dran ist; Frei zeigt keine Sätze")
    func zeigerUndSaetze() throws {
        let plan = SteuerungBau.plan()
        let teil = SteuerungBau.t1
        let anfang = try #require(AufnahmeTimelineBau.anfangMs(teil: teil.id, plan: plan, tempo: nil))
        let ohneSatz = DrehSeitenStand(phase: .aufnahme, teilId: teil.id)
        #expect(DrehSeite.zeigerMs(stand: ohneSatz, plan: plan, tempo: nil) == anfang)
        let zweiterSatz = DrehSeitenStand(phase: .aufnahme, teilId: teil.id, satz: 1)
        let zeiger = try #require(DrehSeite.zeigerMs(stand: zweiterSatz, plan: plan, tempo: nil))
        #expect(zeiger > anfang)
        #expect(DrehSeite.saetze(stand: zweiterSatz, plan: plan) == teil.text)
        let frei = DrehSeitenStand(phase: .aufnahme, teilId: teil.id, textModus: .frei)
        #expect(DrehSeite.saetze(stand: frei, plan: plan).isEmpty)
        #expect(DrehSeite.zeigerMs(stand: DrehSeitenStand(phase: .bereit), plan: plan, tempo: nil) == nil)
        let ansicht = DrehSeite.aufnahmeAnsicht(stand: zweiterSatz, zustand: nil, saetze: teil.text)
        let vergleich = AufnahmeAnsicht.bauen(
            phase: .aufnahme, teilNummer: nil, takeNummer: nil, zeitText: "", countdownRestMs: nil, satz: nil, saetze: [],
            vonVornMoeglich: false, bilanzText: "", geraete: [])
        let erwartet = vergleich.knoepfe
        #expect(ansicht.knoepfe == erwartet)
    }
}
