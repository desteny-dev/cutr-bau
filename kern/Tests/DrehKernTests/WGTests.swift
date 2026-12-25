import Foundation
import Testing
@testable import DrehKern

// Auftrag WG: was der Rundgang in Build 16 gefunden hat. Erwartete Werte kommen aus dem Code (vorher/nachher) oder stehen
// fest im Test, nicht aus dem Kopf.

/// Eine Test-Kamera, deren Start hängt, bis der Test ihn freigibt (so kommt ein Abbruch mitten im Starten an).
actor HaengenderStart: Kamera {
    let innen: TestKamera
    private var tor: CheckedContinuation<Void, Never>?
    private(set) var haengt = false

    init(innen: TestKamera) { self.innen = innen }

    func format() async -> KameraFormat { await innen.format() }
    func starten(dateiname: String) async throws {
        try await innen.starten(dateiname: dateiname)
        haengt = true
        await withCheckedContinuation { tor = $0 }
        haengt = false
    }
    func freigeben() {
        tor?.resume()
        tor = nil
    }
    func stoppen() async throws -> KameraClip { try await innen.stoppen() }
    func zustand() async -> KameraZustand { await innen.zustand() }
    func abbrueche() async -> AsyncStream<KameraAbbruch> { await innen.abbrueche() }
}

@Suite("WG: Abbruch während die Kamera startet")
struct WGAbbruchTests {
    @Test("Anruf oder Sperren, während die Kamera startet: Die Aufnahme endet danach, der Clip bleibt, ein Satz sagt warum")
    func abbruchBeimStarten() async throws {
        let uhr = HandUhr(Buehne.uhrAnfang)
        let plan = SteuerungBau.plan()
        let dreh = KleinerDreh.dreh(plan, art: .teilFuerTeil, teile: [SteuerungBau.t2.id])
        let kamera = HaengenderStart(innen: TestKamera(ordner: Buehne.ordner, uhrMs: uhr.uhr))
        let einstellungen = SteuerungsEinstellungen(countdownMs: 3000)
        let steuerung = DrehSteuerung.neu(
            dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet, kamera: kamera, zuhoerer: TestZuhoerer(woerter: []),
            einstellungen: einstellungen, uhrMs: uhr.uhr)
        _ = try await steuerung.teilStarten()
        uhr.weiter(einstellungen.countdownMs)
        let start = Task { await steuerung.tick() }
        let haengt = await SteuerungHilfe.warten { await kamera.haengt }
        #expect(haengt)
        // Der Anruf kommt, während die Kamera noch startet.
        _ = await steuerung.kameraAbbruch(.anruf)
        await kamera.freigeben()
        _ = await start.value
        let ansicht = await steuerung.ansicht()
        #expect(ansicht.aufnahmeLaeuft == false)
        #expect(ansicht.hinweis == SteuerungsSaetze.abbruch(.anruf))
        let clips = await steuerung.abgeschlosseneClips()
        #expect(clips.count == 1)
        let kameraNimmtAuf = await kamera.zustand().nimmtAuf
        #expect(kameraNimmtAuf == false)
    }
}

@Suite("WG: Dreh-Nummer und Dateien")
struct WGDrehNummerTests {
    @Test("Liegen Clips eines Drehs noch im Ordner, den die App nicht mehr kennt, nimmt der neue Dreh die nächste freie Nummer")
    func nummerUeberDateien() throws {
        let plan = SteuerungBau.plan()
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("wg-nummer-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let ablage = try AufnahmeAblage(ordner: ordner)
        // Der Dreh L01 ist der App beim Neustart verloren gegangen, seine Datei liegt noch da; dazu fremde Dateien.
        let alt = try #require(Clipname(videoKuerzel: "D13", drehNummer: 1, geraet: .d, nummer: 1))
        let fremd = try #require(Clipname(videoKuerzel: "D14", drehNummer: 7, geraet: .d, nummer: 1))
        for name in [alt.text, fremd.text, "notiz.txt"] {
            try Data().write(to: ablage.filmOrdner.appendingPathComponent(name))
        }
        let belegt = Clipname.belegteDrehNummern(dateinamen: ablage.filmDateien(), videoKuerzel: "D13")
        #expect(belegt == [1])
        let ohne = try #require(DrehSeite.drehAnlegen(
            videoId: plan.videoId, plan: plan, auswahl: .alles, bisherige: [], start: Zeitpunkt(millisekunden: 0), dynamisch: true))
        #expect(ohne.nummer == 1)
        let mit = try #require(DrehSeite.drehAnlegen(
            videoId: plan.videoId, plan: plan, auswahl: .alles, bisherige: [], start: Zeitpunkt(millisekunden: 0), dynamisch: true,
            belegt: belegt))
        #expect(mit.nummer == 2)
        let neuerName = try #require(Clipname(videoKuerzel: "D13", drehNummer: mit.nummer, geraet: .d, nummer: 1))
        #expect(FileManager.default.fileExists(atPath: ablage.filmOrdner.appendingPathComponent(neuerName.text).path) == false)
    }

    @Test("Kennt die App mehr Drehs als Dateien da sind, zählt die höchste bekannte Nummer")
    func nummerUeberBekannte() {
        let plan = SteuerungBau.plan()
        let dritter = KleinerDreh.dreh(plan, nummer: 3, art: .dynamisch, teile: [])
        #expect(DrehSeite.naechsteNummer(videoId: plan.videoId, bisherige: [dritter], belegt: [1]) == 4)
    }
}

@Suite("WG: Der Hinweis der Steuerung wird gezeigt")
struct WGHinweisTests {
    @Test("Ein neuer Hinweis wird ein Problem mit „Verstanden“; derselbe nicht noch einmal; keiner = nichts")
    func hinweisWirdProblem() {
        let satz = SteuerungsSaetze.abbruch(.anruf)
        let problem = FilmProblem.ausHinweis(satz, vorher: nil)
        #expect(problem == FilmProblem(satz: satz, loesung: .verstanden))
        #expect(FilmProblem.ausHinweis(satz, vorher: satz) == nil)
        #expect(FilmProblem.ausHinweis(nil, vorher: satz) == nil)
        let anders = SteuerungsSaetze.clipNichtBeendet
        #expect(FilmProblem.ausHinweis(anders, vorher: satz)?.satz == anders)
    }
}

@Suite("WG: App-Wechsel, Sperren, Anruf sichern das Gedrehte")
struct WGSichernTests {
    @Test("Läuft eine Aufnahme, wenn die App weggeht, endet sie ohne Takt; der Clip ist da, der Dreh bleibt offen")
    func aufnahmeGesichert() async throws {
        let lauf = DA10Lauf(erkennung: true)
        try await lauf.aufnahmeBeginnen()
        await lauf.sagen("hello there")
        let vorher = await lauf.steuerung.ansicht()
        #expect(vorher.aufnahmeLaeuft)
        await DrehSeite.sichern(lauf.steuerung)
        let nachher = await lauf.steuerung.ansicht()
        #expect(FilmLeiste.laeuft(nachher.phase) == false)
        #expect(nachher.phase != .fertig)
        let clips = await lauf.steuerung.abgeschlosseneClips()
        #expect(clips.count == 1)
        // Danach geht es weiter: der nächste Start nimmt wieder auf.
        try await lauf.aufnahmeBeginnen()
        let weiter = await lauf.steuerung.ansicht()
        #expect(weiter.aufnahmeLaeuft)
    }

    @Test("Läuft nur der Countdown, wird er abgebrochen; ohne Lauf ändert sich nichts")
    func countdownUndRuhe() async throws {
        let lauf = DA10Lauf(erkennung: true)
        try await lauf.steuerung.teilStarten()
        #expect(await lauf.steuerung.ansicht().phase == .countdown)
        await DrehSeite.sichern(lauf.steuerung)
        let phase = await lauf.steuerung.ansicht().phase
        #expect(FilmLeiste.laeuft(phase) == false)
        await DrehSeite.sichern(lauf.steuerung)
        #expect(await lauf.steuerung.ansicht().phase == phase)
        let clips = await lauf.steuerung.abgeschlosseneClips()
        #expect(clips.isEmpty)
    }
}

@Suite("WG: Der große Knopf der Video-Seite ist der nächste Schritt")
struct WGVideoKnoepfeTests {
    typealias H = BestandHilfen
    static let jetzt = Zeitpunkt(millisekunden: 1_800_000_000_000)

    static func inhalt(_ video: Video, plan: Plan?, drehs: [DrehMitEreignissen]) throws -> VideoSeiteInhalt {
        let bestand = try #require(Bestand(videos: [video], plaene: plan.map { [$0] } ?? [], drehs: drehs)[video.id])
        return VideoSeiteInhalt.von(
            bestand: bestand, plan: plan, drehs: drehs, formatName: "Einzeln", tempo: nil, zahlen: nil,
            aufrufeGesamt: nil, heute: H.heute, jetzt: Self.jetzt)
    }

    @Test("Das Beispiel: losgefilmt, drei Aufnahmen – groß steht „Schneiden“, Drehen und Plan bleiben, keine Übergabe")
    func dreiAufnahmenSchneiden() throws {
        let video = H.video("Video 25.12. 06:11")
        let stuecke = [H.sprechen("Stück 1"), H.sprechen("Stück 2"), H.sprechen("Stück 3")]
        let plan = H.plan(video, stuecke)
        let dreh = H.dreh(video, aufnahmen: stuecke.map { ($0, TakeUrteil.gut) })
        let inhalt = try Self.inhalt(video, plan: plan, drehs: [dreh])
        #expect(inhalt.knoepfe.haupt == .schneiden)
        #expect(inhalt.knoepfe.haupt?.titel == "Schneiden")
        #expect(inhalt.knoepfe.neben == [.drehen, .plan])
        #expect(inhalt.fakten.contains { $0.titel == "Übergabe" } == false)
    }

    @Test("Ohne Plan: groß „Planen“; mit Plan ohne Takes: groß „Drehen“; online: „Ansehen“")
    func jeStand() throws {
        let leer = H.video("Idee")
        let idee = try Self.inhalt(leer, plan: nil, drehs: [])
        #expect(idee.knoepfe.haupt == .planErstellen)
        #expect(idee.knoepfe.neben == [.drehen])

        let geplantVideo = H.video("Geplant")
        let teil = H.sprechen("Hook")
        let geplant = try Self.inhalt(geplantVideo, plan: H.plan(geplantVideo, [teil]), drehs: [])
        #expect(geplant.knoepfe.haupt == .drehen)
        #expect(geplant.knoepfe.neben.contains(.schneiden) == false)

        var online = H.video("Online")
        online.posts = [Post(plattform: .youtube, zeit: Self.jetzt, link: "https://example.com/v")]
        let inhaltOnline = try Self.inhalt(online, plan: nil, drehs: [])
        #expect(inhaltOnline.knoepfe.haupt == .ansehen)
        #expect(inhaltOnline.knoepfe.adresse == "https://example.com/v")
    }

    @Test("Jede Lage: Drehen und Plan sind immer erreichbar, Schneiden genau mit Takes, kein Knopf doppelt")
    func immerErreichbar() {
        let handlungen: [VideoHandlung?] = VideoHandlung.allCases.map { Optional($0) } + [nil]
        for handlung in handlungen {
            for planHatTeile in [false, true] {
                for planKarte in [false, true] where !(planKarte && !planHatTeile) {
                    for takes in [0, 3] {
                        for adresse in [nil, "https://example.com/v"] as [String?] {
                            let k = VideoKnoepfe.von(
                                handlung: handlung, planHatTeile: planHatTeile, planKarte: planKarte, takes: takes,
                                adresse: adresse)
                            let alle = (k.haupt.map { [$0] } ?? []) + k.neben
                            let fall = "\(String(describing: handlung)) Plan \(planHatTeile) Karte \(planKarte) Takes \(takes)"
                            #expect(Set(alle).count == alle.count, "\(fall)")
                            #expect(alle.contains(.drehen), "\(fall)")
                            let planDa = planKarte || alle.contains(.plan) || alle.contains(.planErstellen)
                            #expect(planDa, "\(fall)")
                            #expect(alle.contains(.schneiden) == (takes > 0), "\(fall)")
                        }
                    }
                }
            }
        }
    }

    @Test("Übergeben, aber nichts gedreht: groß „Drehen“; fertig ohne Takes und ohne Link: kein großer Knopf")
    func randfaelle() {
        let uebergeben = VideoKnoepfe.von(handlung: .schneiden, planHatTeile: true, planKarte: false, takes: 0, adresse: nil)
        #expect(uebergeben.haupt == .drehen)
        #expect(uebergeben.neben == [.plan])
        let nichts = VideoKnoepfe.von(handlung: .ansehen, planHatTeile: false, planKarte: false, takes: 0, adresse: nil)
        #expect(nichts.haupt == nil)
        #expect(nichts.neben == [.drehen, .planErstellen])
    }

    @Test("„Ansehen“ führt zum Link des frühesten Posts, der einen hat")
    func adresseErsterPost() {
        var video = H.video("Posts")
        let frueh = Post(plattform: .tiktok, zeit: Zeitpunkt(millisekunden: 1000))
        let mitte = Post(plattform: .youtube, zeit: Zeitpunkt(millisekunden: 2000), link: "https://example.com/a")
        let spaet = Post(plattform: .instagram, zeit: Zeitpunkt(millisekunden: 3000), link: "https://example.com/b")
        video.posts = [spaet, frueh, mitte]
        #expect(VideoKnoepfe.adresse(video: video) == "https://example.com/a")
        video.posts = [frueh]
        #expect(VideoKnoepfe.adresse(video: video) == nil)
    }

    @Test("Die Kennungen der Knöpfe sind verschieden und bleiben die alten")
    func kennungen() {
        let teile = VideoKnopf.allCases.map { $0.kennungTeil }
        #expect(Set(teile).count == teile.count)
        #expect(VideoKnopf.drehen.kennungTeil == "drehen")
        #expect(VideoKnopf.schneiden.kennungTeil == "schneiden")
        #expect(VideoKnopf.planErstellen.kennungTeil == "plan_erstellen")
    }
}

@Suite("WG: Kurze Stücke trifft man")
struct WGSchnittTrefferTests {
    let breite = 440.0
    let rand = 42.0
    /// Der Film aus dem Beispiel: 6 s, drei Stücke (0,3 s, 3 s, 2,7 s), der Maßstab ist von einem langen Film gemerkt.
    let grenzen = [0, 300, 3_300, 6_000]
    let gemerkt = SchnittMassstab(punkteJeSekunde: 12)

    private func treffer(_ a: SchnittAusschnitt, gewaehlt: Int?) -> SchnittTreffer {
        let stuecke = zip(grenzen, grenzen.dropFirst()).map { a.x($0, breite: breite)...a.x($1, breite: breite) }
        let naehte = grenzen.dropFirst().dropLast().map { a.x($0, breite: breite) }
        return SchnittTreffer(stuecke: stuecke, naehte: Array(naehte), gewaehlt: gewaehlt)
    }

    private func mitte(_ stelle: Int, _ a: SchnittAusschnitt) -> Double {
        let von = a.x(grenzen[stelle], breite: breite)
        let bis = a.x(grenzen[stelle + 1], breite: breite)
        return (von + bis) / 2
    }

    private func ueberlappungsfrei(_ t: SchnittTreffer) -> Bool {
        zip(t.zonen, t.zonen.dropFirst()).allSatisfy { a, b in a.bis <= b.von && a.von < a.bis }
    }

    @Test("Ein kurzer Film nutzt zu Beginn die Breite; ein sehr langer zeigt so viel wie möglich, ab dem Anfang (Auftrag AS)")
    func startFuellt() {
        let filmMs = grenzen[grenzen.count - 1]
        let a = SchnittAusschnitt.start(gemerkt: gemerkt, zeigerMs: 0, filmMs: filmMs, breite: breite, rand: rand)
        #expect(abs(a.x(0, breite: breite) - rand) < 0.5)
        #expect(abs(a.x(filmMs, breite: breite) - (breite - rand)) < 0.5)
        let lang = SchnittAusschnitt.start(gemerkt: gemerkt, zeigerMs: 1_234, filmMs: 120_000, breite: breite, rand: rand)
        #expect(lang.massstab == SchnittMassstab(punkteJeSekunde: SchnittMassstab.kleinst))
        #expect(abs(lang.x(0, breite: breite) - rand) < 0.5)
        let leer = SchnittAusschnitt.start(gemerkt: gemerkt, zeigerMs: 0, filmMs: 0, breite: breite, rand: rand)
        #expect(leer == SchnittAusschnitt(massstab: gemerkt, zeigerMs: 0))
    }

    @Test("Beispiel: das kürzeste Stück neben dem gewählten antippen trifft genau dieses Stück")
    func kurzesNebenGewaehltem() {
        let a = SchnittAusschnitt.start(gemerkt: gemerkt, zeigerMs: 0, filmMs: 6_000, breite: breite, rand: rand)
        let t = treffer(a, gewaehlt: 1)
        #expect(t.ziel(bei: mitte(0, a)) == .stueck(0))
        #expect(t.ziel(bei: mitte(2, a)) == .stueck(2))
        #expect(ueberlappungsfrei(t))
        // Die Griffe des gewählten Stücks bleiben greifbar.
        let anfang = t.zone(.griff(.anfang))
        let ende = t.zone(.griff(.ende))
        #expect(anfang != nil)
        #expect(ende != nil)
    }

    @Test("Beispiel mit echtem Film: kurzer Film füllt die Breite, das kürzeste Stück neben dem gewählten ist antippbar")
    func beispielFilm() throws {
        let ansicht = SchnittAnsicht(SchnittBeispiel.bauen(kurz: true).stand)
        let s = ansicht.stuecke
        #expect(s.count == 3)
        #expect(ansicht.film.dauerMs > 0)
        #expect(ansicht.film.dauerMs < 10_000)
        let kuerzestes = try #require(s.indices.min { s[$0].dauerMs < s[$1].dauerMs })
        let a = SchnittAusschnitt.start(gemerkt: gemerkt, zeigerMs: 0, filmMs: ansicht.film.dauerMs, breite: breite, rand: rand)
        let zuerst = a.x(s[0].filmVonMs, breite: breite)
        let zuletzt = a.x(s[s.count - 1].filmBisMs, breite: breite)
        #expect(zuerst >= rand - 0.5)
        #expect(zuletzt <= breite - rand + 0.5)
        #expect(zuletzt - zuerst >= (breite - 2 * rand) * 0.9)
        let bereiche = s.map { a.x($0.filmVonMs, breite: breite)...a.x($0.filmBisMs, breite: breite) }
        let naehte = ansicht.naehte.map { a.x($0.filmMs, breite: breite) }
        for gewaehlt in s.indices where gewaehlt != kuerzestes {
            let t = SchnittTreffer(stuecke: bereiche, naehte: naehte, gewaehlt: gewaehlt)
            let m = (bereiche[kuerzestes].lowerBound + bereiche[kuerzestes].upperBound) / 2
            #expect(t.ziel(bei: m) == .stueck(kuerzestes))
            #expect(ueberlappungsfrei(t))
        }
    }

    @Test("Auch ohne Heranzoomen (12 pt/s, das erste Stück keine 4 pt breit) trifft jeder Tipp auf eine Stück-Mitte sein Stück")
    func ohneZoom() {
        let a = SchnittAusschnitt(massstab: gemerkt, zeigerMs: 3_000)
        for gewaehlt in [nil, 0, 1, 2] {
            let t = treffer(a, gewaehlt: gewaehlt)
            #expect(ueberlappungsfrei(t))
            for stelle in 0..<3 where stelle != gewaehlt {
                #expect(t.ziel(bei: mitte(stelle, a)) == .stueck(stelle), "gewählt \(String(describing: gewaehlt)), Stück \(stelle)")
            }
        }
    }

    @Test("Ein schmales Stück bekommt eine volle Tippfläche, solange kein Nachbar zu nah ist")
    func schmalVolleFlaeche() {
        let a = SchnittAusschnitt(massstab: gemerkt, zeigerMs: 3_000)
        let t = treffer(a, gewaehlt: nil)
        let zone = t.zone(.stueck(0))
        #expect(zone != nil)
        #expect((zone?.breite ?? 0) >= SchnittTreffer.mindest / 2)
    }

    @Test("Mehrere winzige Stücke nebeneinander: jedes bleibt antippbar")
    func winzigeNebeneinander() {
        let stuecke: [ClosedRange<Double>] = [0...100, 100...103, 103...106, 106...109, 109...300]
        for gewaehlt in [nil, 0, 4] {
            let t = SchnittTreffer(stuecke: stuecke, naehte: [100, 103, 106, 109], gewaehlt: gewaehlt)
            #expect(ueberlappungsfrei(t))
            for stelle in 1...3 {
                let m = (stuecke[stelle].lowerBound + stuecke[stelle].upperBound) / 2
                #expect(t.ziel(bei: m) == .stueck(stelle))
            }
        }
    }

    @Test("Neben einem breiten Nachbarn ragt der Griff nach außen und die Naht bleibt antippbar")
    func griffUndNaht() {
        let stuecke: [ClosedRange<Double>] = [0...200, 200...400, 400...600]
        let t = SchnittTreffer(stuecke: stuecke, naehte: [200, 400], gewaehlt: nil)
        #expect(t.ziel(bei: 200) == .naht(0))
        #expect(t.ziel(bei: 400) == .naht(1))
        let mitWahl = SchnittTreffer(stuecke: stuecke, naehte: [200, 400], gewaehlt: 1)
        #expect(mitWahl.ziel(bei: 200 - SchnittTreffer.griff / 2) == .griff(.anfang))
        #expect(mitWahl.ziel(bei: 400 + SchnittTreffer.griff / 2) == .griff(.ende))
        #expect((mitWahl.zone(.griff(.anfang))?.breite ?? 0) >= SchnittTreffer.mindest - 0.001)
        #expect(mitWahl.ziel(bei: 300) == .stueck(1))
        #expect(mitWahl.ziel(bei: 100) == .stueck(0))
    }

    @Test("Ein gewähltes kurzes Stück wird gut sichtbar: herangezoomt, beide Kanten mit Griff im Bild")
    func gewaehltGutZuSehen() {
        let a = SchnittAusschnitt(massstab: gemerkt, zeigerMs: 3_000)
        let neu = a.passend(vonMs: grenzen[0], bisMs: grenzen[1], breite: breite, rand: rand, filmMs: 6_000)
        let von = neu.x(grenzen[0], breite: breite)
        let bis = neu.x(grenzen[1], breite: breite)
        #expect(bis - von >= SchnittAusschnitt.gutBreite - 0.5)
        #expect(von >= rand)
        #expect(bis <= breite - rand)
        // Danach greift man beide Griffe auf voller Breite.
        let t = treffer(neu, gewaehlt: 0)
        #expect((t.zone(.griff(.anfang))?.breite ?? 0) >= SchnittTreffer.mindest - 0.001)
        #expect((t.zone(.griff(.ende))?.breite ?? 0) >= SchnittTreffer.mindest - 0.001)
        // Ein Stück, das schon gut zu sehen ist, bleibt, wie es ist.
        let breit = SchnittAusschnitt(massstab: SchnittMassstab(punkteJeSekunde: 100), zeigerMs: 1_800)
        #expect(breit.passend(vonMs: grenzen[1], bisMs: grenzen[2], breite: breite, rand: rand, filmMs: 6_000) == breit)
    }

    @Test("Der Griff über der Timeline ragt nur nach oben und deckt die Kapitel-Zeile nicht zu")
    func griffUeberTimeline() {
        let tipp = 44.0
        let luecke = 12.0
        let mehr = tipp - luecke
        let ueber = FilmZonen.tippUeberstand(.textTimeline, mitText: true, tipp: tipp, luecke: luecke)
        #expect(ueber.oben == mehr)
        #expect(ueber.unten == 0)
        let ohneText = FilmZonen.tippUeberstand(.bildText, mitText: false, tipp: tipp, luecke: luecke)
        #expect(ohneText.unten == 0)
        let mitte = FilmZonen.tippUeberstand(.bildText, mitText: true, tipp: tipp, luecke: luecke)
        #expect(mitte.oben == mehr / 2)
        #expect(mitte.unten == mehr / 2)
        let gross = FilmZonen.tippUeberstand(.textTimeline, mitText: true, tipp: 10, luecke: luecke)
        #expect(gross.oben == 0)
    }
}

@Suite("WG: Die App öffnet mit dem zuletzt gewählten Kanal")
struct WGKanalWahlTests {
    let erster = Kanal(name: "Rundgang Kanal", spracheVideos: "de")
    let zweiter = Kanal(name: "Vorbereiteter Kanal", spracheVideos: "de")
    let weg = Kanal(name: "Alt", spracheVideos: "de", geloeschtAm: Zeitpunkt(millisekunden: 1))

    @Test("Nach dem Neustart (noch nichts gewählt) kommt der gemerkte Kanal, nicht der erste")
    func gemerkterNachNeustart() {
        let kanaele = [erster, zweiter]
        #expect(KanalWahl.waehle(kanaele: kanaele, jetzt: nil, gemerkt: zweiter.id) == zweiter.id)
    }

    @Test("Der jetzt gewählte Kanal bleibt, solange es ihn gibt")
    func jetzigerBleibt() {
        #expect(KanalWahl.waehle(kanaele: [erster, zweiter], jetzt: erster.id, gemerkt: zweiter.id) == erster.id)
    }

    @Test("Gibt es den gemerkten nicht mehr (gelöscht oder fremd), kommt der erste; ohne Kanäle keiner")
    func ohneGemerkten() {
        #expect(KanalWahl.waehle(kanaele: [weg, erster, zweiter], jetzt: nil, gemerkt: weg.id) == erster.id)
        #expect(KanalWahl.waehle(kanaele: [erster, zweiter], jetzt: Kennung(), gemerkt: Kennung()) == erster.id)
        #expect(KanalWahl.waehle(kanaele: [erster], jetzt: nil, gemerkt: nil) == erster.id)
        #expect(KanalWahl.waehle(kanaele: [weg], jetzt: nil, gemerkt: weg.id) == nil)
    }

    @Test("Der gemerkte Text wird zur Kennung; Unlesbares gilt als nichts")
    func lesen() {
        #expect(KanalWahl.lesen(zweiter.id.text) == zweiter.id)
        #expect(KanalWahl.lesen("kein kanal") == nil)
        #expect(KanalWahl.lesen(nil) == nil)
    }
}

/// Punkt 6: Die Zeile zu einem Stillstand nennt Seite und letzte Bedienung; Zeit ohne aktive App zählt nicht als Stillstand.
@Suite("WG: Stillstand im Protokoll")
struct WGStillstandTests {
    let umstand = StillstandUmstand(
        seite: "dreh › video › Film schnitt", bedienung: "Tipp bei 120,640", bedienungVorMs: 35, arbeiten: ["Bestand rechnen"])

    @Test("Die Zeile nennt Dauer, Seite, letzte Bedienung mit Abstand und die laufende Arbeit")
    func zeileMitUmstand() {
        let zeile = Stillstand.zeile(dauerMs: 6181, umstand: umstand)
        #expect(zeile == "stand 6181 ms · Seite dreh › video › Film schnitt · zuletzt Tipp bei 120,640 vor 35 ms · dabei Bestand rechnen")
    }

    @Test("Kam die Bedienung erst während der Messung an, steht „im Stillstand“ statt eines Abstands")
    func bedienungImStillstand() {
        var spaet = umstand
        spaet.bedienungVorMs = -120
        spaet.arbeiten = []
        #expect(Stillstand.zeile(dauerMs: 900, umstand: spaet) == "stand 900 ms · Seite dreh › video › Film schnitt · zuletzt Tipp bei 120,640 (im Stillstand)")
    }

    @Test("Der Rundgang liest die Zahl weiter hinter „stand “")
    func zahlLesbar() throws {
        let zeile = try #require(Stillstand.zeile(dauerMs: 812, umstand: umstand))
        #expect(zeile.hasPrefix("stand 812 ms · "))
    }

    @Test("Unter der Grenze und über einer Minute: keine Zeile")
    func grenzen() {
        #expect(Stillstand.zeile(dauerMs: Stillstand.grenzeMs, umstand: umstand) == nil)
        #expect(Stillstand.zeile(dauerMs: Stillstand.grenzeMs + 1, umstand: umstand) != nil)
        #expect(Stillstand.zeile(dauerMs: Stillstand.hoechstensMs, umstand: umstand) == nil)
    }

    @Test("Ohne Seite und Bedienung steht das so da")
    func ohneAlles() {
        let zeile = Stillstand.zeile(dauerMs: 10591, umstand: StillstandUmstand())
        #expect(zeile == "stand 10591 ms · Seite ? · noch keine Bedienung")
    }

    @Test("War die App nicht aktiv, heißt die Zeile „nicht aktiv“ und beginnt nicht mit „stand“")
    func nichtAktiv() throws {
        var aus = umstand
        aus.nichtAktiv = true
        let zeile = try #require(Stillstand.zeile(dauerMs: 6181, umstand: aus))
        #expect(zeile.hasPrefix("nicht aktiv 6181 ms · Seite dreh"))
        #expect(!zeile.hasPrefix("stand"))
    }

    @Test("Nicht aktiv: bei der Frage, bei der Antwort oder dazwischen verlassen")
    func aktivRegel() {
        #expect(!Stillstand.nichtAktiv(aktivBeiFrage: true, aktivBeiAntwort: true, verlassenBeiFrage: 2, verlassenBeiAntwort: 2))
        #expect(Stillstand.nichtAktiv(aktivBeiFrage: false, aktivBeiAntwort: true, verlassenBeiFrage: 2, verlassenBeiAntwort: 2))
        #expect(Stillstand.nichtAktiv(aktivBeiFrage: true, aktivBeiAntwort: false, verlassenBeiFrage: 2, verlassenBeiAntwort: 2))
        #expect(Stillstand.nichtAktiv(aktivBeiFrage: true, aktivBeiAntwort: true, verlassenBeiFrage: 2, verlassenBeiAntwort: 3))
    }

    @Test("Der Seiten-Name lässt Werte in Klammern weg (keine Kennungen, keine Namen im Protokoll)")
    func seitenName() {
        let kennung = Kennung()
        let tiefe = ["video(\(kennung))", "Ziel.plan(Kennung(text: \"geheim\"))"]
        #expect(Stillstand.seite(ort: "dreh", tiefe: tiefe, film: "schnitt") == "dreh › video › plan › Film schnitt")
        #expect(Stillstand.seite(ort: "anmelden") == "anmelden")
    }

    @Test("Gesehene Arbeiten: jede einmal, in der Reihenfolge des ersten Sehens")
    func gesehen() {
        #expect(Stillstand.gesehen(["Bestand", "Abgleich", "Bestand"]) == ["Bestand", "Abgleich"])
    }
}
