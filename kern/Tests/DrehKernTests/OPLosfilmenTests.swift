import Foundation
import Testing
@testable import DrehKern

// Auftrag OP: Einfach losfilmen. Jede Aufnahme wird ein Stück im Plan, der Plan wird gespeichert wie jeder andere.
// Erwartete Zahlen kommen aus dem Code (Aufnahme-Zeiten der Steuerung, Takes aus `TakeAbleitung`), nicht aus dem Kopf.

enum OPHilfe {
    static func video(_ titel: String = "Video 24.12. 14:05") -> Video {
        Video(kanalId: Kennung(), titel: titel, angelegtAm: Zeitpunkt(millisekunden: 1_798_000_000_000))
    }

    /// Wendet Schritte nacheinander auf das Plan-Dokument an (wie Gerät und Server es tun).
    static func anwenden(_ schritte: [Schritt], auf plan: Plan?) -> Plan? {
        var dokument: Dokument? = plan.map { .plan($0) }
        for s in schritte {
            if let neu = s.anwenden(auf: dokument).dokument { dokument = neu }
        }
        return dokument?.plan
    }

    /// Je Aufnahme ein Clip der Regie (das iPhone), genau so lang wie die Aufnahme.
    static func clips(_ ereignisse: [Ereignis], dreh: Dreh) -> [Clip] {
        let aufnahmen = TakeAbleitung.clips(TakeAbleitung.gueltig(ereignisse))
        return aufnahmen.map { a in
            Clip(drehId: dreh.id, geraetId: KleinerDreh.geraet, dateiname: Clipname(videoKuerzel: "D13", drehNummer: dreh.nummer, geraet: .d, nummer: a.nummer)?.text ?? "",
                 start: Zeitpunkt(millisekunden: dreh.start.millisekunden + a.startMs), dauerMs: a.endeMs - a.startMs,
                 startDrehMs: a.startMs, uhrGenauigkeitMs: 0)
        }
    }

    static func titel(_ plan: Plan?) -> [String] {
        (plan?.alleTeile ?? []).map { $0.titel }
    }

    static func ids(_ plan: Plan?) -> [Kennung] {
        (plan?.alleTeile ?? []).map { $0.id }
    }
}

@Suite("Auftrag OP: Losfilmen")
struct OPLosfilmenTests {
    // MARK: Das Beispiel aus dem Auftrag

    @Test("Losfilmen: Lampe, Schalter, Schalter nochmal → gespeichert, neu geladen, Rohschnitt mit beiden Stücken, letzter Take gilt")
    func beispielAusDemAuftrag() async throws {
        let video = OPHilfe.video()
        // „Losfilmen“: das erste Stück. Der Plan entsteht erst, wenn wirklich aufgenommen wird (die App speichert die Schritte dann).
        let erstes = Losfilmen.neuesStueck(plan: nil, video: video)
        #expect(erstes.teil.titel == Losfilmen.stueckName(1))
        #expect(erstes.teil.id == OhnePlanDrehen.ersatz(video: video).alleTeile[0].id)
        var gespeichert: [Schritt] = []

        let lauf = DA10Lauf(erkennung: false, plan: erstes.plan)
        await lauf.steuerung.spanneSetzen(SpannenStart(bereichId: erstes.teil.id))
        try await lauf.aufnahmeBeginnen()
        gespeichert += erstes.schritte
        await lauf.sagen("Heute zeige ich euch die Lampe")
        _ = await lauf.pauseMachen()
        try await lauf.steuerung.pause()

        // Zweite Aufnahme: ein neues Stück am Ende der Reihe.
        let zweites = Losfilmen.neuesStueck(plan: erstes.plan, video: video)
        #expect(zweites.teil.titel == Losfilmen.stueckName(2))
        #expect(await lauf.steuerung.planErsetzen(zweites.plan))
        await lauf.steuerung.spanneSetzen(SpannenStart(bereichId: zweites.teil.id))
        try await lauf.aufnahmeBeginnen()
        gespeichert += zweites.schritte
        await lauf.sagen("Hier ist der Schalter")
        _ = await lauf.pauseMachen()
        try await lauf.steuerung.pause()

        // „Nochmal“: dieselbe Spanne, also ein weiterer Take des zweiten Stücks.
        try await lauf.aufnahmeBeginnen()
        await lauf.sagen("Hier ist der Schalter")
        _ = await lauf.pauseMachen()
        try await lauf.steuerung.pause()

        // Speichern und neu laden (JSON hin und zurück): Plan-Dokument und Ereignis-Datei.
        let plan = try #require(OPHilfe.anwenden(gespeichert, auf: nil))
        #expect(plan == zweites.plan)
        let geladenerPlan = try Kodierung.lesen(Plan.self, aus: Kodierung.schreiben(plan))
        let ereignisse = try EreignisDatei.lesen(EreignisDatei.schreiben(await lauf.alle())).ereignisse
        let dreh = try Kodierung.lesen(Dreh.self, aus: Kodierung.schreiben(lauf.dreh))
        let drehs = [DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse)]
        #expect(OPHilfe.titel(geladenerPlan) == ["Stück 1", "Stück 2"])

        // Takes: Stück 1 hat einen, Stück 2 zwei; der letzte gilt.
        let teile = TakeAbleitung.teile(drehs, teilIds: OPHilfe.ids(geladenerPlan))
        #expect(teile.map { $0.takes.count } == [1, 2])
        let letzter = try #require(teile[1].takes.last)
        #expect(teile[1].besterTake?.takeId == letzter.takeId)
        #expect(letzter.clip == 3)

        // Die Video-Seite zeigt Schneiden und Takes (beide Stücke sind gedreht).
        let zaehlung = SzenenZaehlung.rechnen(zuDrehen: VideoVerlauf.zuDrehendeTeile(plan: geladenerPlan, video: video),
                                              mitTake: TakeAbleitung.teileMitBrauchbaremTake(drehs))
        #expect(zaehlung.gedreht == 2)
        #expect(SchneidenEinstieg.sichtbar(zaehlung: zaehlung))

        // Rohschnitt (Schneiden, Sichern in Fotos): beide Stücke, das zweite aus der dritten Aufnahme.
        let clips = OPHilfe.clips(ereignisse, dreh: dreh)
        #expect(clips.count == 3)
        let film = FilmBau.bauen(plan: geladenerPlan, drehs: drehs, clips: clips, geraete: [],
                                 vorhandeneDateien: Set(clips.map { $0.dateiname }))
        let stuecke = film.rohschnitt.stuecke
        #expect(stuecke.map { $0.teilId } == OPHilfe.ids(geladenerPlan))
        #expect(stuecke.count == 2)
        let dritte = try #require(stuecke.last)
        #expect(dritte.drehVonMs >= lauf.clipStarts[2])
        #expect(film.film.vollstaendig)

        // Aus dem Gehörten: Name und Text der Stücke.
        let transkripte = zip(clips, lauf.gesprochen).map { Transkript(clipId: $0.0.id, sprache: "de", woerter: $0.1) }
        let woerter = TakeWoerterAbleitung.neue(dreh: drehs[0], clips: clips, transkripte: transkripte,
                                                jetzt: Zeitpunkt(millisekunden: dreh.start.millisekunden + 600_000))
        let mitWoertern = [DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse + woerter)]
        let benannt = try #require(OPHilfe.anwenden(Losfilmen.benennen(plan: geladenerPlan, drehs: mitWoertern), auf: geladenerPlan))
        #expect(OPHilfe.titel(benannt) == ["Heute zeige ich euch die", "Hier ist der Schalter"])
        #expect(benannt.alleTeile[0].text == ["Heute zeige ich euch die Lampe"])
        // Ein zweites Mal ändert nichts (der Text steht schon).
        #expect(Losfilmen.benennen(plan: benannt, drehs: mitWoertern).isEmpty)
    }

    @Test("Ein Stück mit Text: Aufnahme ohne Erkennung bleibt ein Take über die ganze Aufnahme")
    func stueckMitTextOhneErkennung() async throws {
        let video = OPHilfe.video()
        let erstes = Losfilmen.neuesStueck(plan: nil, video: video)
        var plan = erstes.plan
        plan.abschnitte[0].teile[0].text = ["Heute zeige ich euch die Lampe"]
        let lauf = DA10Lauf(erkennung: false, plan: plan)
        await lauf.steuerung.spanneSetzen(SpannenStart(bereichId: erstes.teil.id))
        try await lauf.aufnahmeBeginnen()
        await lauf.sagen("Und jetzt etwas ganz anderes")
        _ = await lauf.pauseMachen()
        try await lauf.steuerung.pause()
        let ergebnisse = DA10Hilfe.ergebnisse(await lauf.alle())
        #expect(ergebnisse.count == 1)
        #expect(ergebnisse.first?.takes.count == 1)
        #expect(ergebnisse.first?.pruefen.isEmpty == true)
        #expect(ergebnisse.first?.takes.first?.bereichId == erstes.teil.id)
    }

    @Test("planErsetzen geht nicht, während aufgenommen wird")
    func planErsetzenNurOhneAufnahme() async throws {
        let video = OPHilfe.video()
        let erstes = Losfilmen.neuesStueck(plan: nil, video: video)
        let lauf = DA10Lauf(erkennung: false, plan: erstes.plan)
        try await lauf.aufnahmeBeginnen()
        let zweites = Losfilmen.neuesStueck(plan: erstes.plan, video: video)
        #expect(await lauf.steuerung.planErsetzen(zweites.plan) == false)
        try await lauf.steuerung.pause()
        #expect(await lauf.steuerung.planErsetzen(zweites.plan))
    }

    @Test("Knöpfe beim Losfilmen: Start legt ein Stück an, Nochmal in der Pause filmt dasselbe Stück, sonst wie die Dreh-Seite")
    func knoepfe() {
        #expect(Losfilmen.befehl(knopf: .start, phase: nil) == LosfilmBefehl(befehl: .neuerDreh, neuesStueck: true))
        #expect(Losfilmen.befehl(knopf: .start, phase: .pause) == LosfilmBefehl(befehl: .starten, neuesStueck: true))
        #expect(Losfilmen.befehl(knopf: .start, phase: .fertig) == LosfilmBefehl(befehl: .neuerDreh, neuesStueck: true))
        #expect(Losfilmen.befehl(knopf: .nochmal, phase: .pause) == LosfilmBefehl(befehl: .starten, neuesStueck: false))
        #expect(Losfilmen.befehl(knopf: .nochmal, phase: .fertig) == LosfilmBefehl(befehl: .neuerDreh, neuesStueck: false))
        #expect(Losfilmen.befehl(knopf: .nochmal, phase: .aufnahme) == LosfilmBefehl(befehl: .nochmal, neuesStueck: false))
        #expect(Losfilmen.befehl(knopf: .stopp, phase: .aufnahme) == LosfilmBefehl(befehl: .pause, neuesStueck: false))
        #expect(Losfilmen.befehl(knopf: .stopp, phase: .countdown) == LosfilmBefehl(befehl: .countdownAbbrechen, neuesStueck: false))
    }

    // MARK: Titel und Namen

    @Test("Titel aus Tag und Uhrzeit, vorläufige Namen, Name aus Wörtern")
    func titelUndNamen() throws {
        let zone = try #require(TimeZone(identifier: "Europe/Berlin"))
        // 24.12.2026 13:05 UTC = 14:05 in Berlin.
        var kalender = Calendar(identifier: .gregorian)
        kalender.timeZone = try #require(TimeZone(identifier: "UTC"))
        let datum = try #require(kalender.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 13, minute: 5)))
        #expect(Losfilmen.titel(jetzt: Zeitpunkt(datum), zeitzone: zone) == "Video 24.12. 14:05")
        #expect(Losfilmen.istVorlaeufig("Stück 12"))
        #expect(!Losfilmen.istVorlaeufig("Stück"))
        #expect(!Losfilmen.istVorlaeufig("Stück 2b"))
        #expect(!Losfilmen.istVorlaeufig("Die Lampe"))
        #expect(Losfilmen.name(aus: ["hier", "ist", "der", "Schalter."]) == "Hier ist der Schalter")
        #expect(Losfilmen.name(aus: []) == nil)
        #expect(Losfilmen.name(aus: ["eins", "zwei", "drei", "vier", "fünf", "sechs"]) == "Eins zwei drei vier fünf")
        #expect(Losfilmen.istZeitTitel("Video 24.12. 14:05"))
        #expect(Losfilmen.istZeitTitel("Video 1.1. 00:00"))
        #expect(!Losfilmen.istZeitTitel("Video 24.12."))
        #expect(!Losfilmen.istZeitTitel("Video 24.12 14:05"))
        #expect(!Losfilmen.istZeitTitel("Meine Lampe"))
    }

    @Test("Titel-Vorschlag aus dem Gesprochenen, nur solange der Titel aus Tag und Uhrzeit ist; Dazufilmen nur mit Plan")
    func titelVorschlag() throws {
        let video = OPHilfe.video()
        let a = Losfilmen.neuesStueck(plan: nil, video: video)
        let b = Losfilmen.neuesStueck(plan: a.plan, video: video)
        #expect(Losfilmen.titelVorschlag(video: video, plan: nil) == nil)
        #expect(Losfilmen.titelVorschlag(video: video, plan: b.plan) == nil)
        let benannt = try #require(Losfilmen.umbenennen(plan: b.plan, teil: b.teil.id, titel: "Hier ist der Schalter"))
        #expect(Losfilmen.titelVorschlag(video: video, plan: benannt.plan) == "Hier ist der Schalter")
        let geaendert = OPHilfe.video("Meine Lampe")
        var fremd = benannt.plan
        fremd.videoId = geaendert.id
        #expect(Losfilmen.titelVorschlag(video: geaendert, plan: fremd) == nil)
        #expect(Losfilmen.filmtLos(plan: nil))
        #expect(Losfilmen.filmtLos(plan: b.plan))
        #expect(!Losfilmen.dazuMoeglich(plan: nil))
        #expect(!Losfilmen.dazuMoeglich(plan: b.plan))
        // Ein zweites Kapitel (z. B. von Claude geplant): Jetzt gilt der Plan, Dazufilmen geht.
        let kapitel = Abschnitt(titel: "Einstieg", farbe: 2, zielDauerMs: 0)
        let geplant = try #require(
            OPHilfe.anwenden([Schritt(.abschnittEinfuegen(video: video.id, abschnitt: kapitel, nach: nil))], auf: b.plan))
        #expect(!Losfilmen.filmtLos(plan: geplant))
        #expect(Losfilmen.dazuMoeglich(plan: geplant))
    }

    // MARK: Bearbeiten

    static func dreiStuecke() -> (video: Video, plan: Plan, ids: [Kennung]) {
        let video = OPHilfe.video()
        let a = Losfilmen.neuesStueck(plan: nil, video: video)
        let b = Losfilmen.neuesStueck(plan: a.plan, video: video)
        let c = Losfilmen.neuesStueck(plan: b.plan, video: video)
        return (video, c.plan, [a.teil.id, b.teil.id, c.teil.id])
    }

    @Test("Neues Stück hinter dem gewählten; der Name bleibt frei")
    func hinterDemGewaehlten() {
        let (video, plan, ids) = Self.dreiStuecke()
        let neu = Losfilmen.neuesStueck(plan: plan, video: video, nach: ids[0])
        #expect(OPHilfe.ids(neu.plan) == [ids[0], neu.teil.id, ids[1], ids[2]])
        #expect(neu.teil.titel == "Stück 4")
        // Die Schritte ergeben genau diesen Plan.
        #expect(OPHilfe.anwenden(neu.schritte, auf: plan) == neu.plan)
        // Ein Name, der schon vergeben ist, wird übersprungen.
        var umbenannt = plan
        umbenannt.abschnitte[0].teile[0].titel = "Stück 4"
        #expect(Losfilmen.neuesStueck(plan: umbenannt, video: video).teil.titel == "Stück 5")
    }

    @Test("Umbenennen, Verschieben, Löschen mit Rückgängig")
    func bearbeiten() throws {
        let (_, plan, ids) = Self.dreiStuecke()
        let umbenannt = try #require(Losfilmen.umbenennen(plan: plan, teil: ids[1], titel: "  Der Schalter "))
        #expect(OPHilfe.titel(umbenannt.plan) == ["Stück 1", "Der Schalter", "Stück 3"])
        #expect(OPHilfe.anwenden([umbenannt.schritt], auf: plan) == umbenannt.plan)
        #expect(Losfilmen.umbenennen(plan: plan, teil: ids[1], titel: "  ") == nil)
        #expect(Losfilmen.umbenennen(plan: plan, teil: Kennung(), titel: "X") == nil)

        let nachVorn = try #require(Losfilmen.verschieben(plan: plan, teil: ids[2], zuStelle: 0))
        #expect(OPHilfe.ids(nachVorn.plan) == [ids[2], ids[0], ids[1]])
        #expect(OPHilfe.anwenden([nachVorn.schritt], auf: plan) == nachVorn.plan)
        let nachHinten = try #require(Losfilmen.verschieben(plan: plan, teil: ids[0], zuStelle: 2))
        #expect(OPHilfe.ids(nachHinten.plan) == [ids[1], ids[2], ids[0]])
        let mitte = try #require(Losfilmen.verschieben(plan: plan, teil: ids[0], zuStelle: 1))
        #expect(OPHilfe.ids(mitte.plan) == [ids[1], ids[0], ids[2]])
        #expect(Losfilmen.verschieben(plan: plan, teil: ids[1], zuStelle: 1) == nil)

        let weg = try #require(Losfilmen.loeschen(plan: plan, teil: ids[1]))
        #expect(OPHilfe.ids(weg.plan) == [ids[0], ids[2]])
        let zurueck = try #require(OPHilfe.anwenden([weg.rueckgaengig], auf: weg.plan))
        #expect(zurueck == plan)
        #expect(Losfilmen.zurueckholen(plan: weg.plan, geloescht: weg)?.plan == plan)
        #expect(Losfilmen.zurueckholen(plan: plan, geloescht: weg) == nil)
        // Das erste Stück zurückholen: wieder an den Anfang.
        let wegErstes = try #require(Losfilmen.loeschen(plan: plan, teil: ids[0]))
        #expect(OPHilfe.anwenden([wegErstes.rueckgaengig], auf: wegErstes.plan) == plan)
        // Ist alles gelöscht, bekommt ein neues Stück nicht wieder die Ersatz-Kennung (sonst kämen alte Takes zurück).
        var leer = plan
        leer.abschnitte[0].teile = []
        let video = OPHilfe.video()
        var mitVideo = leer
        mitVideo.videoId = video.id
        #expect(Losfilmen.neuesStueck(plan: mitVideo, video: video).teil.id != OhnePlanDrehen.ersatz(video: video).alleTeile[0].id)
    }

    // MARK: Mischen

    @Test("Mischen: In ein Video mit Plan ein Stück dazufilmen; geplante Szenen bleiben, benennen lässt sie in Ruhe")
    func mischen() throws {
        let geplant = PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [PlanBau.sprechen("Intro", woerter: 10),
                                                                       PlanBau.sprechen("Ende", woerter: 10)])])
        let video = Video(id: geplant.videoId, kanalId: Kennung(), titel: "Geplant", angelegtAm: Zeitpunkt(millisekunden: 0))
        let ids = OPHilfe.ids(geplant)
        let dazu = Losfilmen.neuesStueck(plan: geplant, video: video, nach: ids[0])
        #expect(OPHilfe.ids(dazu.plan) == [ids[0], dazu.teil.id, ids[1]])
        #expect(dazu.teil.titel == "Stück 3")
        #expect(dazu.schritte.count == 1)
        #expect(dazu.plan.id == geplant.id)
        // Ein geplanter Plan ohne Kapitel bekommt das Kapitel „Frei“ dazu, Kennung und Version bleiben.
        let ohneKapitel = Plan(id: Kennung(), version: 4, videoId: video.id)
        let ersteDazu = Losfilmen.neuesStueck(plan: ohneKapitel, video: video)
        #expect(ersteDazu.schritte.count == 2)
        #expect(ersteDazu.plan.id == ohneKapitel.id)
        #expect(ersteDazu.plan.version == 4)
        #expect(OPHilfe.anwenden(ersteDazu.schritte, auf: ohneKapitel) == ersteDazu.plan)
        // Leere geplante Szenen (Text-Ansicht) benennt Losfilmen nicht.
        var leerGeplant = geplant
        leerGeplant.abschnitte[0].teile[0].text = []
        #expect(!Losfilmen.istLeeresStueck(leerGeplant.alleTeile[0]))
        #expect(Losfilmen.istLeeresStueck(dazu.teil))
    }

    // MARK: Alte Drehs ohne Plan

    /// Ein alter Dreh ohne Plan: drei Aufnahmen in der Ersatz-Szene (so hat die App vor OP gedreht).
    static func alterDreh(video: Video) async throws -> (lauf: DA10Lauf, ereignisse: [Ereignis]) {
        let ersatz = OhnePlanDrehen.ersatz(video: video)
        let lauf = DA10Lauf(erkennung: false, plan: ersatz)
        for text in ["Heute zeige ich euch die Lampe", "Hier ist der Schalter", "Und so geht sie an"] {
            try await lauf.aufnahmeBeginnen()
            await lauf.sagen(text)
            _ = await lauf.pauseMachen()
            try await lauf.steuerung.pause()
        }
        return (lauf, await lauf.alle())
    }

    @Test("Alter Dreh ohne Plan: jede Aufnahme ein Stück, Kennungen, Wörter und Bewertungen bleiben, ein zweiter Lauf ändert nichts")
    func alterDrehWirdUmgeformt() async throws {
        let video = OPHilfe.video("Alte Lampe")
        let (lauf, alt) = try await Self.alterDreh(video: video)
        let ersatzTeil = OhnePlanDrehen.ersatz(video: video).alleTeile[0].id
        let vorher = DrehMitEreignissen(dreh: lauf.dreh, ereignisse: alt)
        let takesVorher = Belegung.aus(vorher).takes.compactMap { $0.take }
        #expect(takesVorher.count == 3)
        #expect(takesVorher.allSatisfy { t in t.bereichId == ersatzTeil })
        // Eine Bewertung von Hand an einem Take der zweiten Aufnahme bleibt erhalten.
        let regie = try #require(TakeAbleitung.regieGeraet(vorher))
        let bewertet = takesVorher[1].takeId
        let bewertung = Ereignis.takeBewertet(drehId: lauf.dreh.id, regieId: regie, zeitMs: (alt.last?.zeitMs ?? 0) + 1,
                                              inhalt: TakeBewertet(takeId: bewertet, nutzer: .gut))
        let mitBewertung = DrehMitEreignissen(dreh: lauf.dreh, ereignisse: alt + [bewertung])
        let lagenVorher = TakeAbleitung.bewertungen(mitBewertung)

        let jetzt = Zeitpunkt(millisekunden: lauf.dreh.start.millisekunden + 3_600_000)
        let u = try #require(Losfilmen.umformen(video: video, plan: nil, drehs: [mitBewertung], jetzt: jetzt))
        #expect(u.plan.alleTeile.count == 3)
        #expect(u.plan.alleTeile[0].id == ersatzTeil)
        #expect(OPHilfe.titel(u.plan) == ["Stück 1", "Stück 2", "Stück 3"])
        let neu = u.ereignisse[lauf.dreh.id] ?? []
        #expect(neu.count == 2)
        let danach = DrehMitEreignissen(dreh: lauf.dreh, ereignisse: mitBewertung.ereignisse + neu)
        let takesDanach = Belegung.aus(danach).takes.compactMap { $0.take }
        // Dieselben Takes (Kennungen, Grenzen), jeder im Stück seiner Aufnahme.
        #expect(takesDanach.map { $0.takeId } == takesVorher.map { $0.takeId })
        #expect(takesDanach.map { $0.bereichId } == OPHilfe.ids(u.plan))
        #expect(TakeAbleitung.bewertungen(danach) == lagenVorher)
        let plan = try #require(OPHilfe.anwenden([u.schritt], auf: nil))
        #expect(plan == u.plan)
        let teile = TakeAbleitung.teile([danach], teilIds: OPHilfe.ids(plan))
        #expect(teile.map { $0.takes.count } == [1, 1, 1])
        // Ein zweiter Lauf: Der Plan steht, also nichts mehr zu tun.
        #expect(Losfilmen.umformen(video: video, plan: plan, drehs: [danach], jetzt: jetzt) == nil)
        // Abbruch nach den Ereignissen, vor dem Plan: Der zweite Lauf schreibt denselben Plan und keine neuen Umzüge.
        let nochmal = try #require(Losfilmen.umformen(video: video, plan: nil, drehs: [danach], jetzt: jetzt))
        #expect(nochmal.plan == u.plan)
        #expect(nochmal.ereignisse.isEmpty)
        // Rohschnitt: drei Stücke.
        let clips = OPHilfe.clips(alt, dreh: lauf.dreh)
        let film = FilmBau.bauen(plan: plan, drehs: [danach], clips: clips, geraete: [],
                                 vorhandeneDateien: Set(clips.map { $0.dateiname }))
        #expect(film.rohschnitt.stuecke.map { $0.teilId } == OPHilfe.ids(plan))
    }

    @Test("Alter Dreh: ein Take in einem Bereich, den kein Plan kennt, wird ein Stück; ohne Takes kein Plan")
    func unbekannterBereichUndOhneTakes() async throws {
        let video = OPHilfe.video()
        // Ohne jede Aufnahme: kein Plan.
        let leer = DA10Lauf(erkennung: false, plan: OhnePlanDrehen.ersatz(video: video))
        #expect(Losfilmen.umformen(video: video, plan: nil, drehs: [DrehMitEreignissen(dreh: leer.dreh, ereignisse: [])],
                                   jetzt: Zeitpunkt(millisekunden: 0)) == nil)
        // Ein Stück, das aufgenommen, aber nie gespeichert wurde (Absturz vor dem Speichern des Plans).
        let erstes = Losfilmen.neuesStueck(plan: nil, video: video)
        let zweites = Losfilmen.neuesStueck(plan: erstes.plan, video: video)
        let lauf = DA10Lauf(erkennung: false, plan: erstes.plan)
        await lauf.steuerung.spanneSetzen(SpannenStart(bereichId: erstes.teil.id))
        try await lauf.aufnahmeBeginnen()
        await lauf.sagen("Heute zeige ich euch die Lampe")
        try await lauf.steuerung.pause()
        #expect(await lauf.steuerung.planErsetzen(zweites.plan))
        await lauf.steuerung.spanneSetzen(SpannenStart(bereichId: zweites.teil.id))
        try await lauf.aufnahmeBeginnen()
        await lauf.sagen("Hier ist der Schalter")
        try await lauf.steuerung.pause()
        let d = DrehMitEreignissen(dreh: lauf.dreh, ereignisse: await lauf.alle())
        let u = try #require(Losfilmen.umformen(video: video, plan: nil, drehs: [d], jetzt: Zeitpunkt(millisekunden: 0)))
        #expect(OPHilfe.ids(u.plan) == [erstes.teil.id, zweites.teil.id])
        #expect(u.ereignisse.isEmpty)
    }

    @Test("Abgleich: Ein alter Dreh ohne Plan wird beim Pflegen umgeformt und benannt, ein zweiter Lauf tut nichts, der Plan geht zum Server")
    func abgleichPflegtLosfilmPlaene() async throws {
        let (server, g) = try await AbgleichHilfe.day13()
        var video = try AbgleichHilfe.video()
        video.id = Kennung()
        video.titel = "Alte Lampe"
        await server.einspielen([.video(video)])
        try await g.dienst.holen()
        let (lauf, alt) = try await Self.alterDreh(video: video)
        try await g.dienst.ausfuehren(Schritt(.drehSpeichern(lauf.dreh)))
        try await g.dienst.ereignisseAnhaengen(alt, dreh: lauf.dreh.id)
        #expect(await g.dienst.dokument(.plan(video: video.id)) == nil)
        let erste = try await g.dienst.losfilmPlaenePflegen()
        #expect(erste > 0)
        let plan = try #require(await g.dienst.dokument(.plan(video: video.id))?.plan)
        #expect(plan.alleTeile.count == 3)
        #expect(try await g.dienst.losfilmPlaenePflegen() == 0)
        // Der Plan von Day 13 (mit Kapiteln) bleibt, wie er war.
        let day13 = await g.dienst.dokument(AbgleichHilfe.planAdresse)?.plan
        #expect(day13?.alleTeile == (try AbgleichHilfe.plan()).alleTeile)
        let senden = await g.dienst.senden()
        guard case .fertig = senden else {
            Issue.record("Senden ging nicht: \(senden)")
            return
        }
        #expect(await server.dokument(.plan(video: video.id))?.dokument.plan == plan)
    }

    // MARK: Belegung

    @Test("Belegung: gleicher Take, andere Aufnahme oder gleicher Bereich bleibt „Kennung vergeben“; anderer Bereich zieht um")
    func belegungBereichWechsel() {
        let bereichA = Kennung()
        let bereichB = Kennung()
        let t1 = Kennung()
        var b = Belegung(aufnahmen: [BelegungAufnahme(nummer: 1, startMs: 0, endeMs: 10_000),
                                     BelegungAufnahme(nummer: 2, startMs: 20_000, endeMs: 30_000)])
        let take = ErkannterTake(takeId: t1, bereichId: bereichA, vonMs: 1_000, bisMs: 5_000, saetze: [], herkunft: .knopf)
        b.anwenden(.einfuegen(TakesErkannt(clip: 1, takes: [take], pruefen: [])))
        var gleich = take
        gleich.vonMs = 2_000
        let wiederholt = b.anwenden(.einfuegen(TakesErkannt(clip: 1, takes: [gleich], pruefen: [])))
        #expect(wiederholt.abgewiesen.map { $0.grund } == [.kennungVergeben])
        var umgezogen = take
        umgezogen.bereichId = bereichB
        umgezogen.vonMs = 2_000
        let fremd = b.anwenden(.einfuegen(TakesErkannt(clip: 2, takes: [umgezogen], pruefen: [])))
        #expect(fremd.abgewiesen.map { $0.grund } == [.kennungVergeben])
        let wechsel = b.anwenden(.einfuegen(TakesErkannt(clip: 1, takes: [umgezogen], pruefen: [])))
        #expect(wechsel.geaendert == [t1])
        #expect(b.spanne(t1)?.take?.bereichId == bereichB)
        // Die Grenzen bleiben, wie sie lagen.
        #expect(b.spanne(t1)?.vonMs == 1_000)
        #expect(b.maengel().isEmpty)
        // Auch ein verworfener Take zieht um (er kommt beim Zurückholen im neuen Bereich zurück).
        b.anwenden(.verwerfen(takeId: t1))
        b.anwenden(.einfuegen(TakesErkannt(clip: 1, takes: [take], pruefen: [])))
        b.anwenden(.zurueckholen(takeId: t1))
        #expect(b.spanne(t1)?.take?.bereichId == bereichA)
    }
}
