import Foundation
import Testing
@testable import DrehKern

/// Auftrag PE: Der Plan ist zum Anfassen. Jede Bearbeitung ergibt Schritte für den Abgleich und ihre Rücknahme; Kennungen
/// bleiben, damit gedrehtes Material an seinem Stück bleibt. Erwartet wird, was aus den Eingaben folgt (Vorher/Nachher),
/// keine im Kopf gerechneten Zahlen.
@Suite("PE: Plan zum Anfassen")
struct PEPlanEditorTests {
    private let video = Kennung()

    /// Wendet die Schritte an (nil-Plan = es gibt noch keinen).
    private func nach(_ b: PlanBearbeitung, auf plan: Plan?) throws -> Plan {
        try #require(PlanEditor.angewandt(b.schritte, auf: plan))
    }

    /// Wendet die Schritte und dann ihre Rücknahme an.
    private func hinUndZurueck(_ b: PlanBearbeitung, auf plan: Plan) throws -> Plan {
        try #require(PlanEditor.angewandt(b.schritte + b.zurueck, auf: plan))
    }

    private func json(_ plan: Plan) throws -> String {
        let daten = try Kodierung.schreiben(plan)
        return String(decoding: daten, as: UTF8.self)
    }

    /// Ein Plan aus Zeilen, geschrieben wie in der App: erste Zeile, dann jeweils Enter und die nächste.
    private func geschrieben(_ zeilen: [String]) throws -> Plan {
        var plan: Plan?
        var stelle = PlanEinfuegeStelle.ende
        for zeile in zeilen {
            let b = PlanEditor.einfuegen(zeile + "\n", an: stelle, plan: plan, video: video)
            plan = try nach(b, auf: plan)
            guard case .neueZeile(let naechste) = b.fokus else { Issue.record("Kein Fokus auf neuer Zeile"); break }
            stelle = naechste
        }
        return try #require(plan)
    }

    private func texte(_ plan: Plan) -> [String] { plan.alleTeile.map { PlanEditor.zeile($0) } }

    // MARK: Schreiben

    @Test("Erste Zeile ohne Plan: Plan mit einem Kapitel und einem Stück entsteht, gültig")
    func ersteZeile() throws {
        let b = PlanEditor.einfuegen("Heute baue ich eine Lampe.", an: .ende, plan: nil, video: video)
        #expect(b.schritte.count == 1)
        let plan = try nach(b, auf: nil)
        #expect(plan.videoId == video)
        #expect(plan.abschnitte.count == 1)
        #expect(plan.alleTeile.map(\.text) == [["Heute baue ich eine Lampe."]])
        #expect(plan.alleTeile.first?.titel == PlanEditor.titel(aus: "Heute baue ich eine Lampe."))
        #expect(plan.maengel.isEmpty)
        #expect(b.fokus == .stueck(plan.alleTeile[0].id))
    }

    @Test("Leere Zeile ergibt nichts")
    func leereZeile() {
        #expect(PlanEditor.einfuegen("   ", an: .ende, plan: nil, video: video).aendertNichts)
        #expect(PlanEditor.einfuegen("\n", an: .ende, plan: nil, video: video).aendertNichts)
    }

    @Test("Drei Zeilen sind ein vollständiger Plan: ein Kapitel, drei Stücke, keine Kapitelzeile, drehbar")
    func dreiZeilen() throws {
        let plan = try geschrieben(["Das ist die Lampe.", "So baue ich sie.", "Und so leuchtet sie."])
        #expect(texte(plan) == ["Das ist die Lampe.", "So baue ich sie.", "Und so leuchtet sie."])
        #expect(plan.maengel.isEmpty)
        let tafel = PlanTafel.bauen(plan: plan, tempo: nil)
        #expect(!tafel.zeigtKapitel)
        #expect(tafel.anzahlStuecke == 3)
        #expect(tafel.eintraege.count == 3)
        let bereich = DrehBereich.berechnen(plan: plan, abschnittIds: plan.abschnitte.map(\.id), art: .teilFuerTeil)
        #expect(bereich.teilIds == plan.alleTeile.map(\.id))
    }

    @Test("Beispiel „Die Lampe“: drei Zeilen, dritte nach oben, erste bekommt eine Kamera → drei Stücke in dieser Reihenfolge")
    func dieLampe() throws {
        var plan = try geschrieben(["Erste Zeile.", "Zweite Zeile.", "Dritte Zeile."])
        plan = try nach(PlanEditor.verschieben(von: 2, nach: 0, plan: plan, video: video), auf: plan)
        #expect(texte(plan) == ["Dritte Zeile.", "Erste Zeile.", "Zweite Zeile."])
        let erste = plan.alleTeile[0].id
        plan = try nach(PlanEditor.setzen(.kameraWunsch(.b), teil: erste, plan: plan, video: video), auf: plan)
        #expect(plan.alleTeile[0].kameraWunsch == .b)
        let bereich = DrehBereich.berechnen(plan: plan, abschnittIds: plan.abschnitte.map(\.id), art: .teilFuerTeil)
        #expect(bereich.teilIds == plan.alleTeile.map(\.id))
        #expect(plan.maengel.isEmpty)
    }

    // MARK: Teilen und Zusammenlegen

    @Test("Enter in der Mitte teilt: erster Teil behält die Kennung, der zweite wird ein neues Stück dahinter")
    func teilen() throws {
        let plan = try geschrieben(["Satz eins. Satz zwei.", "Danach."])
        let id = plan.alleTeile[0].id
        let b = PlanEditor.textAendern(id, zu: "Satz eins.\nSatz zwei.", plan: plan, video: video)
        let neu = try nach(b, auf: plan)
        #expect(texte(neu) == ["Satz eins.", "Satz zwei.", "Danach."])
        #expect(neu.alleTeile[0].id == id)
        #expect(b.fokus == .stueck(neu.alleTeile[1].id))
        #expect(neu.alleTeile[1].art == plan.alleTeile[0].art)
    }

    @Test("Enter am Ende: kein neues Stück, die Schreibmarke geht in eine neue Zeile dahinter")
    func enterAmEnde() throws {
        let plan = try geschrieben(["Eins."])
        let id = plan.alleTeile[0].id
        let b = PlanEditor.textAendern(id, zu: "Eins.\n", plan: plan, video: video)
        #expect(b.aendertNichts)
        #expect(b.fokus == .neueZeile(.nach(id)))
    }

    @Test("Enter am Anfang: die neue Zeile kommt davor")
    func enterAmAnfang() throws {
        let plan = try geschrieben(["Eins."])
        let id = plan.alleTeile[0].id
        let b = PlanEditor.textAendern(id, zu: "\nEins.", plan: plan, video: video)
        #expect(b.aendertNichts)
        #expect(b.fokus == .neueZeile(.vor(id)))
        let davor = PlanEditor.einfuegen("Null.", an: .vor(id), plan: plan, video: video)
        #expect(texte(try nach(davor, auf: plan)) == ["Null.", "Eins."])
    }

    @Test("Rückschritt am Anfang legt zusammen: Text hängt am Stück davor, dessen Kennung bleibt")
    func zusammenlegen() throws {
        let plan = try geschrieben(["Eins.", "Zwei.", "Drei."])
        let ids = plan.alleTeile.map(\.id)
        let b = PlanEditor.zusammenlegen(ids[1], plan: plan, video: video)
        #expect(b.frage == nil)
        let neu = try nach(b, auf: plan)
        #expect(texte(neu) == ["Eins. Zwei.", "Drei."])
        #expect(neu.alleTeile.map(\.id) == [ids[0], ids[2]])
        #expect(b.fokus == .stueck(ids[0]))
        #expect(PlanEditor.zusammenlegen(ids[0], plan: plan, video: video).aendertNichts)
    }

    // MARK: Verschieben und Löschen

    @Test("Verschieben nach oben und unten; über eine Kapitelzeile wechselt das Kapitel")
    func verschieben() throws {
        var plan = try geschrieben(["A.", "B.", "C.", "D."])
        let ids = plan.alleTeile.map(\.id)
        plan = try nach(PlanEditor.verschieben(ids[0], um: 1, plan: plan, video: video), auf: plan)
        #expect(texte(plan) == ["B.", "A.", "C.", "D."])
        plan = try nach(PlanEditor.verschieben(ids[3], um: -1, plan: plan, video: video), auf: plan)
        #expect(texte(plan) == ["B.", "A.", "D.", "C."])
        #expect(PlanEditor.verschieben(plan.alleTeile[0].id, um: -1, plan: plan, video: video).aendertNichts)

        // Kapitel ab „D.“: Reihe = [B, A, Kopf 2, D, C] mit Kopf 1 vorn.
        plan = try nach(PlanEditor.kapitelAbHier(ids[3], plan: plan, video: video), auf: plan)
        #expect(plan.abschnitte.count == 2)
        let reihe = PlanTafel.reihe(plan)
        let a = try #require(reihe.firstIndex(where: { $0.teilId == ids[0] }))
        let ende = reihe.count
        plan = try nach(PlanEditor.verschieben(von: a, nach: ende, plan: plan, video: video), auf: plan)
        #expect(plan.abschnitte[1].teile.map(\.id) == [ids[3], ids[2], ids[0]])
        #expect(plan.abschnitte[0].teile.map(\.id) == [ids[1]])
    }

    @Test("Löschen und Rückgängig: das Stück kommt mit derselben Kennung an dieselbe Stelle zurück")
    func loeschenUndZurueck() throws {
        let plan = try geschrieben(["Eins.", "Zwei.", "Drei."])
        let b = PlanEditor.loeschen(plan.alleTeile[1].id, plan: plan, video: video)
        #expect(b.frage == nil)
        #expect(b.hinweis == PlanEditor.geloeschtHinweis)
        #expect(texte(try nach(b, auf: plan)) == ["Eins.", "Drei."])
        #expect(try json(hinUndZurueck(b, auf: plan)) == json(plan))
    }

    @Test("Mit Aufnahmen: Löschen und Zusammenlegen fragen vorher; Verschieben, Teilen und Ändern behalten die Kennung")
    func mitAufnahmen() throws {
        let plan = try geschrieben(["Eins.", "Zwei.", "Drei."])
        let gedreht = plan.alleTeile[1].id
        let aufnahmen: Set<Kennung> = [gedreht]
        #expect(PlanEditor.loeschen(gedreht, plan: plan, video: video, mitAufnahmen: aufnahmen).frage != nil)
        #expect(PlanEditor.zusammenlegen(gedreht, plan: plan, video: video, mitAufnahmen: aufnahmen).frage != nil)
        // Das Stück davor zu verlängern entfernt nichts Gedrehtes: keine Frage.
        #expect(PlanEditor.zusammenlegen(plan.alleTeile[2].id, plan: plan, video: video, mitAufnahmen: aufnahmen).frage == nil)

        var neu = try nach(PlanEditor.verschieben(von: 1, nach: 0, plan: plan, video: video), auf: plan)
        neu = try nach(PlanEditor.textAendern(gedreht, zu: "Zwei, neu.\nZwei b.", plan: neu, video: video), auf: neu)
        neu = try nach(PlanEditor.kapitelAbHier(plan.alleTeile[2].id, plan: neu, video: video), auf: neu)
        #expect(neu.alleTeile.contains { $0.id == gedreht })
        let tafel = PlanTafel.bauen(plan: neu, tempo: nil, mitAufnahmen: aufnahmen)
        let stuecke = tafel.eintraege.compactMap { e -> PlanTafelStueck? in
            if case .stueck(let s) = e { return s }
            return nil
        }
        #expect(stuecke.filter { $0.hatAufnahmen }.map(\.id) == [gedreht])
    }

    // MARK: Einfügen aus einer anderen App

    @Test("Eingefügter Text: Zeilen werden Stücke; mit Leerzeilen Absätze; Aufzählungszeichen und Windows-Zeilenenden fallen weg")
    func einfuegenTeilt() {
        #expect(PlanEditor.stuecke(aus: "Eins\nZwei\nDrei") == ["Eins", "Zwei", "Drei"])
        #expect(PlanEditor.stuecke(aus: "Zeile a\nZeile b\n\nAbsatz zwei") == ["Zeile a Zeile b", "Absatz zwei"])
        #expect(PlanEditor.stuecke(aus: "- Eins\n- Zwei") == ["Eins", "Zwei"])
        #expect(PlanEditor.stuecke(aus: "1. Eins\n2) Zwei") == ["Eins", "Zwei"])
        #expect(PlanEditor.stuecke(aus: "Eins\r\nZwei\r\n") == ["Eins", "Zwei"])
        // Eine einzelne Zeile behält ihren Anfang (auch wenn sie mit einer Zahl beginnt).
        #expect(PlanEditor.stuecke(aus: "3. Advent ist heute") == ["3. Advent ist heute"])
        #expect(PlanEditor.stuecke(aus: "  \n \n") == [])
    }

    @Test("Einfügen mitten in den Plan: alle Stücke an der Stelle, in der Reihenfolge des Texts")
    func einfuegenInPlan() throws {
        let plan = try geschrieben(["Anfang.", "Ende."])
        let b = PlanEditor.einfuegen("Mitte eins.\nMitte zwei.", an: .nach(plan.alleTeile[0].id), plan: plan, video: video)
        let neu = try nach(b, auf: plan)
        #expect(texte(neu) == ["Anfang.", "Mitte eins.", "Mitte zwei.", "Ende."])
        #expect(neu.maengel.isEmpty)
        // Einfügen in ein Stück: der erste Teil ersetzt dessen Text, der Rest kommt dahinter.
        let ins = PlanEditor.textAendern(plan.alleTeile[1].id, zu: "Ende a.\n\nEnde b.", plan: plan, video: video)
        #expect(texte(try nach(ins, auf: plan)) == ["Anfang.", "Ende a.", "Ende b."])
    }

    // MARK: Rückgängig

    @Test("Rückgängig für jede Bearbeitung ergibt genau den Plan von vorher")
    func rueckgaengigUeberall() throws {
        var plan = try geschrieben(["Eins. Noch was.", "Zwei.", "Drei.", "Vier."])
        plan = try nach(PlanEditor.kapitelAbHier(plan.alleTeile[2].id, plan: plan, video: video), auf: plan)
        let ids = plan.alleTeile.map(\.id)
        let bearbeitungen: [PlanBearbeitung] = [
            PlanEditor.einfuegen("Neu a.\nNeu b.", an: .nach(ids[1]), plan: plan, video: video),
            PlanEditor.textAendern(ids[0], zu: "Eins.\nNoch was.", plan: plan, video: video),
            PlanEditor.textAendern(ids[1], zu: "Zwei, anders.", plan: plan, video: video),
            PlanEditor.zusammenlegen(ids[2], plan: plan, video: video),
            PlanEditor.loeschen(ids[3], plan: plan, video: video),
            PlanEditor.verschieben(von: 1, nach: 5, plan: plan, video: video),
            PlanEditor.setzen(.art(.bRoll), teil: ids[0], plan: plan, video: video),
            PlanEditor.setzen(.ortId(Kennung()), teil: ids[0], plan: plan, video: video),
            PlanEditor.dauerAendern(ids[1], um: 1, plan: plan, video: video, tempo: nil),
            PlanEditor.kapitelAbHier(ids[1], plan: plan, video: video),
            PlanEditor.kapitelAufloesen(plan.abschnitte[1].id, plan: plan, video: video),
            PlanEditor.kapitelAufloesen(plan.abschnitte[0].id, plan: plan, video: video),
            PlanEditor.kapitelUmbenennen(plan.abschnitte[0].id, zu: "Bauen", plan: plan, video: video),
        ]
        let vorher = try json(plan)
        for (i, b) in bearbeitungen.enumerated() {
            #expect(!b.aendertNichts, "Bearbeitung \(i) tut nichts")
            #expect(try json(hinUndZurueck(b, auf: plan)) == vorher, "Bearbeitung \(i)")
            #expect(try nach(b, auf: plan).maengel.isEmpty, "Bearbeitung \(i)")
        }
    }

    @Test("Rückgängig der ersten Zeile: Plan bleibt, aber leer")
    func rueckgaengigErsteZeile() throws {
        let b = PlanEditor.einfuegen("Eins.", an: .ende, plan: nil, video: video)
        let plan = try nach(b, auf: nil)
        let zurueck = try #require(PlanEditor.angewandt(b.zurueck, auf: plan))
        #expect(zurueck.alleTeile.isEmpty)
        #expect(PlanTafel.bauen(plan: zurueck, tempo: nil).istLeer)
    }

    // MARK: Titel und Angaben

    @Test("Titel: kommt er aus der Zeile, wandert er mit; ein eigener Titel bleibt")
    func titel() throws {
        var plan = try geschrieben(["Erste Fassung."])
        let id = plan.alleTeile[0].id
        plan = try nach(PlanEditor.textAendern(id, zu: "Zweite Fassung.", plan: plan, video: video), auf: plan)
        #expect(plan.alleTeile[0].titel == PlanEditor.titel(aus: "Zweite Fassung."))
        plan = try nach(PlanEditor.setzen(.titel("Intro"), teil: id, plan: plan, video: video), auf: plan)
        plan = try nach(PlanEditor.textAendern(id, zu: "Dritte Fassung.", plan: plan, video: video), auf: plan)
        #expect(plan.alleTeile[0].titel == "Intro")
        let tafel = PlanTafel.bauen(plan: plan, tempo: nil)
        guard case .stueck(let s) = tafel.eintraege.first else { Issue.record("Kein Stück"); return }
        #expect(s.titel == "Intro")
        #expect(PlanEditor.titel(aus: "") == PlanEditor.titelOhneText)
        #expect(PlanEditor.titel(aus: String(repeating: "x", count: 80)).count == PlanEditor.titelZeichen)
    }

    @Test("Angaben: Art, Kamera, Ort und Dauer; gleicher Wert tut nichts; der Ort erscheint mit Namen")
    func angaben() throws {
        var plan = try geschrieben(["Schau her."])
        let id = plan.alleTeile[0].id
        let ort = Ort(name: "Werkbank")
        #expect(PlanEditor.setzen(.art(.sprechen), teil: id, plan: plan, video: video).aendertNichts)
        plan = try nach(PlanEditor.setzen(.art(.handlung), teil: id, plan: plan, video: video), auf: plan)
        plan = try nach(PlanEditor.setzen(.ortId(ort.id), teil: id, plan: plan, video: video), auf: plan)
        plan = try nach(PlanEditor.dauerAendern(id, um: 1, plan: plan, video: video, tempo: nil), auf: plan)
        let teil = plan.alleTeile[0]
        #expect(teil.art == .handlung)
        #expect(teil.ortId == ort.id)
        #expect(teil.festeDauerMs == PlanRechnung.standardTeilDauerMs + PlanEditor.dauerSchrittMs)
        let tafel = PlanTafel.bauen(plan: plan, tempo: nil, orte: [ort])
        guard case .stueck(let s) = tafel.eintraege.first else { Issue.record("Kein Stück"); return }
        #expect(s.ortName == "Werkbank")
        #expect(!s.dauerAusText)
        #expect(s.artSymbol == PlanTafel.artSymbol(.handlung))
        #expect(tafel.orte.map(\.name) == ["Werkbank"])
        // Die Dauer fällt nie unter einen Schritt.
        let kurz = try nach(PlanEditor.dauerAendern(id, um: -100, plan: plan, video: video, tempo: nil), auf: plan)
        #expect(kurz.alleTeile[0].festeDauerMs == PlanEditor.dauerSchrittMs)
    }

    @Test("Der neue Feld-Fall Ort übersteht Speichern und Lesen der Schlange")
    func ortFeldKodierung() throws {
        let schritt = Schritt(.teilAendern(video: video, teil: Kennung(), feld: .ortId(Kennung())))
        let daten = try Kodierung.schreiben(schritt)
        #expect(try Kodierung.lesen(Schritt.self, aus: daten) == schritt)
    }

    // MARK: Kapitel

    @Test("Kapitel erscheinen erst, wenn es zwei gibt; Namen nach Stelle; Umbenennen; Auflösen")
    func kapitel() throws {
        var plan = try geschrieben(["Eins.", "Zwei.", "Drei."])
        #expect(PlanEditor.kapitelAbHier(plan.alleTeile[0].id, plan: plan, video: video).aendertNichts)
        plan = try nach(PlanEditor.kapitelAbHier(plan.alleTeile[1].id, plan: plan, video: video), auf: plan)
        var tafel = PlanTafel.bauen(plan: plan, tempo: nil)
        #expect(tafel.zeigtKapitel)
        let koepfe = tafel.eintraege.compactMap { e -> PlanTafelKapitel? in
            if case .kopf(let k) = e { return k }
            return nil
        }
        #expect(koepfe.map(\.name) == [PlanEditor.kapitelName(nummer: 1), PlanEditor.kapitelName(nummer: 2)])
        #expect(koepfe.map(\.eigenerName) == ["", ""])
        plan = try nach(PlanEditor.kapitelUmbenennen(koepfe[1].id, zu: "Bauen", plan: plan, video: video), auf: plan)
        tafel = PlanTafel.bauen(plan: plan, tempo: nil)
        guard case .kopf(let zweites) = tafel.eintraege[2] else { Issue.record("Keine Kapitelzeile"); return }
        #expect(zweites.name == "Bauen")
        plan = try nach(PlanEditor.kapitelAufloesen(koepfe[1].id, plan: plan, video: video), auf: plan)
        #expect(plan.abschnitte.count == 1)
        #expect(texte(plan) == ["Eins.", "Zwei.", "Drei."])
        #expect(PlanEditor.kapitelAufloesen(plan.abschnitte[0].id, plan: plan, video: video).aendertNichts)
    }

    // MARK: Vorschlag von Claude

    @Test("Vorschlag lesbar wie ein Plan: neu, geändert, weg an alter Stelle; Stücke mit Aufnahmen fragen")
    func vorschlagVergleich() throws {
        let plan = try geschrieben(["Eins.", "Zwei.", "Drei."])
        let ids = plan.alleTeile.map(\.id)
        var vorschlag = plan
        vorschlag.abschnitte[0].teile[0].text = ["Eins, besser."]
        vorschlag.abschnitte[0].teile.remove(at: 1)
        vorschlag.abschnitte[0].teile.append(Teil(titel: "Schluss", art: .sprechen, text: ["Tschüss."]))
        let v = PlanVergleich.bauen(plan: plan, vorschlag: vorschlag)
        #expect(v.neu == 1)
        #expect(v.geaendert == 1)
        #expect(v.entfernt == 1)
        #expect(v.zeilen.map(\.art) == [.geaendert, .entfernt, .gleich, .neu])
        #expect(v.zeilen[1].zeile == "Zwei.")
        #expect(v.frage == nil)
        #expect(v.zahlenText == "1 neu · 1 geändert · 1 weg")
        let mit = PlanVergleich.bauen(plan: plan, vorschlag: vorschlag, mitAufnahmen: [ids[1]])
        #expect(mit.frage != nil)
        #expect(mit.zeilen[1].hatAufnahmen)
        #expect(PlanVergleich.bauen(plan: plan, vorschlag: plan).aendertNichts)
        #expect(PlanVergleich.bauen(plan: nil, vorschlag: plan).neu == 3)
    }
}

/// Auftrag PE: Alles geht über den Abgleich, und Claude kann danach weiterarbeiten.
@Suite("PE: Plan zum Anfassen im Abgleich")
struct PEPlanAbgleichTests {
    private typealias H = AbgleichHilfe

    private func ausfuehren(_ b: PlanBearbeitung, _ g: H.Geraet) async throws {
        for schritt in b.schritte {
            let ergebnis = try await g.dienst.ausfuehren(schritt)
            guard case .angewendet = ergebnis else { Issue.record("Schritt nicht angewendet: \(ergebnis)"); return }
        }
    }

    private func lokalerPlan(_ g: H.Geraet, _ video: Kennung) async -> Plan? {
        await g.dienst.dokument(.plan(video: video))?.plan
    }

    @Test("Neues Video ohne Plan: drei Zeilen schreiben geht zum Server; Claude schreibt dazu; ich schreibe weiter")
    func neuesVideoUeberAbgleich() async throws {
        let server = TestServer(uhr: H.uhr)
        var lampe = try H.video()
        lampe.id = Kennung()
        lampe.titel = "Die Lampe"
        await server.einspielen([.video(lampe)])
        let g = try await H.geraet(server)
        try await g.dienst.holen()

        var stelle = PlanEinfuegeStelle.ende
        for zeile in ["Das ist die Lampe.", "So baue ich sie.", "So leuchtet sie."] {
            let b = PlanEditor.einfuegen(zeile + "\n", an: stelle, plan: await lokalerPlan(g, lampe.id), video: lampe.id)
            try await ausfuehren(b, g)
            if case .neueZeile(let naechste) = b.fokus { stelle = naechste }
        }
        #expect(await g.dienst.senden() == .fertig(3))
        let amServer = try #require(await server.dokument(.plan(video: lampe.id))?.dokument.plan)
        #expect(amServer.alleTeile.map(\.text) == [["Das ist die Lampe."], ["So baue ich sie."], ["So leuchtet sie."]])

        // Claude ergänzt (behält die Kennungen, plan_schreiben).
        var vonClaude = amServer
        vonClaude.abschnitte[0].teile.append(Teil(titel: "Abspann", art: .bRoll))
        await server.schreibenOhnePruefung(.plan(vonClaude))
        try await g.dienst.holen()
        let geholt = try #require(await lokalerPlan(g, lampe.id))
        #expect(geholt.alleTeile.count == 4)

        // Ich schreibe weiter: die letzte Zeile wandert nach oben.
        let b = PlanEditor.verschieben(von: 3, nach: 0, plan: geholt, video: lampe.id)
        try await ausfuehren(b, g)
        #expect(await g.dienst.senden() == .fertig(1))
        let danach = try #require(await server.dokument(.plan(video: lampe.id))?.dokument.plan)
        #expect(danach.alleTeile.first?.titel == "Abspann")
        #expect(danach.alleTeile.count == 4)
    }

    @Test("Von Hand bearbeitet, dann Vorschlag von Claude annehmen: kommt beim Server an, danach normal weiter bearbeitbar")
    func vorschlagAnnehmenUndWeiter() async throws {
        let (server, g) = try await H.day13()
        let plan = try #require(await lokalerPlan(g, H.videoId))
        let erstes = plan.alleTeile[0].id
        try await ausfuehren(PlanEditor.textAendern(erstes, zu: "Von Hand geändert.", plan: plan, video: H.videoId), g)
        #expect(await g.dienst.senden() == .fertig(1))

        let a = try await g.dienst.auftragAnlegen(video: H.videoId, art: .planErstellen, angaben: "Worum geht's: Lampe")
        var vorschlag = try #require(await server.dokument(H.planAdresse)?.dokument.plan)
        vorschlag.abschnitte[0].teile.append(Teil(titel: "Neu von Claude", art: .sprechen, text: ["Neu von Claude."]))
        await server.claudeErledigt(a.auftrag.id, antwort: "Ein Stück dazu.", vorschlag: vorschlag)
        try await g.dienst.holen()

        let auftrag = try #require(await g.dienst.auftraege.first { $0.auftrag.id == a.auftrag.id }?.auftrag)
        let vergleich = PlanVergleich.bauen(plan: await lokalerPlan(g, H.videoId), vorschlag: try #require(auftrag.vorschlag))
        #expect(vergleich.neu == 1)
        #expect(vergleich.entfernt == 0)

        guard case .angewendet = try await g.dienst.vorschlagUebernehmen(a.auftrag.id) else {
            Issue.record("Vorschlag nicht angenommen"); return
        }
        #expect(await g.dienst.senden() == .fertig(1))
        #expect(await server.auftrag(a.auftrag.id)?.auftrag.vorschlagEntscheidung == .uebernommen)
        let angenommen = try #require(await lokalerPlan(g, H.videoId))
        #expect(angenommen.alleTeile.contains { $0.titel == "Neu von Claude" })
        #expect(angenommen.alleTeile[0].text == ["Von Hand geändert."])

        // Danach normal bearbeitbar.
        let neuesStueck = try #require(angenommen.alleTeile.first { $0.titel == "Neu von Claude" }?.id)
        try await ausfuehren(PlanEditor.loeschen(neuesStueck, plan: angenommen, video: H.videoId), g)
        #expect(await g.dienst.senden() == .fertig(1))
        let amServer = try #require(await server.dokument(H.planAdresse)?.dokument.plan)
        #expect(!amServer.alleTeile.contains { $0.id == neuesStueck })
    }

    @Test("Vorschlag verwerfen: der Plan bleibt, wie er ist; die Entscheidung kommt beim Server an")
    func vorschlagVerwerfen() async throws {
        let (server, g) = try await H.day13()
        let vorher = try #require(await lokalerPlan(g, H.videoId))
        let a = try await g.dienst.auftragAnlegen(video: H.videoId, art: .planErstellen, angaben: "")
        var vorschlag = vorher
        vorschlag.abschnitte.removeLast()
        await server.claudeErledigt(a.auftrag.id, antwort: "Kürzer.", vorschlag: vorschlag)
        try await g.dienst.holen()
        _ = try await g.dienst.vorschlagVerwerfen(a.auftrag.id)
        #expect(await server.auftrag(a.auftrag.id)?.auftrag.vorschlagEntscheidung == .verworfen)
        #expect(await lokalerPlan(g, H.videoId) == vorher)
    }
}

/// Auftrag PE: Sackgassen außerhalb von Dreh-Seite und Schnitt.
@Suite("PE: Sackgassen")
struct PESackgassenTests {
    @Test("Drehen ohne Konto oder ohne Video sagt, was fehlt, und hat einen Knopf")
    func drehHindernis() {
        #expect(DrehEinstieg.hindernis(angemeldet: true, videoDa: true) == nil)
        #expect(DrehEinstieg.hindernis(angemeldet: false, videoDa: true) == .ohneKonto)
        #expect(DrehEinstieg.hindernis(angemeldet: true, videoDa: false) == .videoFehlt)
        #expect(DrehEinstieg.hindernis(angemeldet: false, videoDa: false) == .videoFehlt)
        for h in [DrehHindernis.ohneKonto, .videoFehlt] {
            #expect(!h.satz.isEmpty)
            #expect(!h.knopf.isEmpty)
        }
    }

    @Test("Archiv: Clips und Sounds stehen nur zur Wahl, wenn etwas darin liegt; ohne sie fehlt die Wahl")
    func archivArten() {
        let leer = Archiv.sichtbareArten(mitInhalt: [])
        #expect(leer == [.videos])
        #expect(!Archiv.zeigtArtWahl(leer))
        #expect(Archiv.gezeigteArt(.clips, sichtbar: leer) == .videos)
        #expect(Archiv.gezeigteArt(.sounds, sichtbar: leer) == .videos)

        let mitSounds = Archiv.sichtbareArten(mitInhalt: [.sounds])
        #expect(mitSounds == [.videos, .sounds])
        #expect(Archiv.zeigtArtWahl(mitSounds))
        #expect(Archiv.gezeigteArt(.sounds, sichtbar: mitSounds) == .sounds)
        #expect(Archiv.gezeigteArt(.clips, sichtbar: mitSounds) == .videos)

        #expect(Archiv.sichtbareArten(mitInhalt: [.videos, .clips, .sounds]) == ArchivArt.allCases)
    }

    @Test("Verlauf: ohne eine einzige Zahl gibt es keinen Verlauf (der Knopf fehlt)")
    func verlaufOhneZahlen() {
        let tag = Kalendertag(jahr: 2026, monat: 12, tag: 10)
        #expect(!UebersichtZahlen().hatVerlauf)
        #expect(!UebersichtZahlen(plattformTage: [PlattformAufrufe(plattform: .youtube, tage: [])]).hatVerlauf)
        #expect(UebersichtZahlen(follower: [FollowerStand(plattform: .youtube, follower: 900, zuwachs: 40)]).hatVerlauf)
        #expect(UebersichtZahlen(tage: [TagesAufrufe(tag: tag, aufrufe: 5)]).hatVerlauf)
        let reihe = PlattformAufrufe(plattform: .youtube, tage: [TagesAufrufe(tag: tag, aufrufe: 5)])
        #expect(UebersichtZahlen(plattformTage: [reihe]).hatVerlauf)
    }
}
