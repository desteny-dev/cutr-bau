import Foundation
import Testing
@testable import DrehKern

// Auftrag AS: Aufnahmen sind sicher. Jede Aufnahme hat einen eigenen Namen (auch bei Videos ohne Folge-Nummer), eine Aufnahme
// startet immer, eine vorhandene Datei wird nie überschrieben, und was gedreht ist, findet der Schnitt auch nach dem Neustart.

/// Eine Kamera wie auf dem iPhone: Sie schreibt die Datei sofort und lehnt einen belegten Namen ab
/// (`EchteKamera`: „Die Datei … gibt es schon.“). Die Test-Kamera allein schreibt keine Datei.
actor DateiKamera: Kamera {
    private let innen: TestKamera
    private let ordner: URL
    private(set) var abgelehnt: [String] = []

    init(ordner: URL, uhrMs: @escaping @Sendable () -> Int) {
        self.ordner = ordner
        self.innen = TestKamera(ordner: ordner, uhrMs: uhrMs)
    }

    func format() async -> KameraFormat { await innen.format() }

    func starten(dateiname: String) async throws {
        let ziel = ordner.appendingPathComponent(dateiname)
        if FileManager.default.fileExists(atPath: ziel.path) {
            abgelehnt.append(dateiname)
            throw KameraFehlerMeldung.sonstiges("Die Datei \(dateiname) gibt es schon.")
        }
        try await innen.starten(dateiname: dateiname)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        try Data(dateiname.utf8).write(to: ziel, options: .withoutOverwriting)
    }

    func stoppen() async throws -> KameraClip { try await innen.stoppen() }
    func zustand() async -> KameraZustand { await innen.zustand() }
    func abbrueche() async -> AsyncStream<KameraAbbruch> { await innen.abbrueche() }
}

enum ASHilfe {
    struct Geraet {
        let ablage: AufnahmeAblage
        let abgleich: AbgleichDienst
        let dienst: AufnahmeDienst
        let kamera: DateiKamera
    }

    /// Was der Schnitt eines Videos zeigt: Takes, ihre Stellen in den Dateien und der Film.
    struct Schnitt {
        let takes: [Take]
        let stellen: [DateiStelle?]
        let film: Film
        /// Die Dateinamen der Clips dieses Videos.
        let eigene: Set<String>

        /// Die Stücke des Films, deren Teil gedreht ist.
        var gedrehteStuecke: [FilmStueck] {
            let teile = Set(takes.map { $0.teilId })
            return film.stuecke.filter { teile.contains($0.teilId) }
        }
    }

    /// Ein losgefilmtes Video (ohne Folge-Nummer, also ohne Kürzel).
    static let ohneKuerzel = SteuerungsEinstellungen(countdownMs: 0, videoKuerzel: "")

    static func geraet(ordner: URL, speicher: SpeicherImArbeitsspeicher, server: TestServer, uhr: HandUhr,
                       geraetId: Kennung) async throws -> Geraet {
        let ablage = try AufnahmeAblage(ordner: ordner)
        let netz = TestNetz(server: server)
        try await netz.schnellAnmelden(email: "nathan@beispiel.test")
        let abgleich = try AbgleichDienst(speicher: speicher, netz: netz, uhr: AbgleichHilfe.uhr)
        let kamera = DateiKamera(ordner: ablage.filmOrdner, uhrMs: uhr.uhr)
        let dienst = AufnahmeDienst(ablage: ablage, kamera: kamera, zuhoerer: TestZuhoerer(woerter: AufnahmeHilfe.woerter),
                                    abgleich: abgleich, geraetId: geraetId)
        return Geraet(ablage: ablage, abgleich: abgleich, dienst: dienst, kamera: kamera)
    }

    /// `aufnahmen` Aufnahmen hintereinander (dazwischen Pause), dann Fertig.
    static func drehen(_ steuerung: DrehSteuerung, uhr: HandUhr, aufnahmen: Int) async throws {
        for nr in 1...aufnahmen {
            let vorher = await steuerung.gehoerteWoerter()
            try await steuerung.teilStarten()
            _ = await steuerung.tick()
            let soll = vorher + AufnahmeHilfe.woerter.count
            let gehoert = await SteuerungHilfe.warten { await steuerung.gehoerteWoerter() >= soll }
            #expect(gehoert)
            uhr.weiter(8000)
            if nr < aufnahmen {
                try await steuerung.pause()
            }
        }
        try await steuerung.fertig()
    }

    /// Der Schnitt eines Videos, so wie die App ihn rechnet (`FilmQuelle`): Ereignisse, Clip-Einträge der Ablage, Dateien im Ordner.
    static func schnitt(_ g: Geraet, plan: Plan, drehs: [Dreh]) async throws -> Schnitt {
        var mit: [DrehMitEreignissen] = []
        var clips: [Clip] = []
        for dreh in drehs {
            let ereignisse = try await g.abgleich.ereignisse(dreh: dreh.id)
            mit.append(DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse))
            clips.append(contentsOf: try g.ablage.laden(dreh: dreh.id, sprache: "en").clips)
        }
        let dateien = Set(try FileManager.default.contentsOfDirectory(atPath: g.ablage.filmOrdner.path))
        let takes = TakeAbleitung.takes(mit)
        let stellen: [DateiStelle?] = takes.map { take in
            guard let dreh = mit.first(where: { $0.dreh.id == take.drehId }) else { return nil }
            return TakeWiedergabe.stelle(take: take, dreh: dreh, clips: clips, vorhandeneDateien: dateien)
        }
        let film = FilmBau.bauen(plan: plan, drehs: mit, clips: clips, vorhandeneDateien: dateien).film
        return Schnitt(takes: takes, stellen: stellen, film: film, eigene: Set(clips.map { $0.dateiname }))
    }

    /// Jeder Take hat seine Stelle in einer eigenen Datei, und der Film zeigt alle gedrehten Stücke nur aus eigenen Dateien.
    static func zeigtAlles(_ s: Schnitt, takes: Int) {
        #expect(s.takes.count == takes)
        #expect(s.stellen.allSatisfy { stelle in stelle != nil })
        let namen = s.stellen.compactMap { $0?.dateiname }
        #expect(namen.allSatisfy { name in s.eigene.contains(name) })
        let stuecke = s.gedrehteStuecke
        #expect(!stuecke.isEmpty)
        #expect(stuecke.allSatisfy { stueck in !stueck.fehlt })
        let bilder = stuecke.compactMap { $0.bild?.dateiname }
        #expect(bilder.allSatisfy { name in s.eigene.contains(name) })
    }

    static func inhalt(_ url: URL) -> Data? { FileManager.default.contents(atPath: url.path) }
}

@Suite("Auftrag AS: Aufnahmen sind sicher", .serialized)
struct ASTests {
    typealias H = ASHilfe

    @Test("Video A drehen, dann B, dann in A noch ein Stück; Neustart: beide zeigen alle Bilder, der Film hat alle Stücke")
    func abaMitNeustart() async throws {
        let ordner = AufnahmeHilfe.frischerOrdner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let speicher = SpeicherImArbeitsspeicher()
        let server = TestServer(uhr: AbgleichHilfe.uhr)
        let uhr = HandUhr(100_000)
        let geraetId = KleinerDreh.geraet
        let planA = SteuerungBau.plan()
        let planB = SteuerungBau.plan()
        #expect(planA.videoId != planB.videoId)
        let a1 = KleinerDreh.dreh(planA)
        let b1 = KleinerDreh.dreh(planB)
        let a2 = KleinerDreh.dreh(planA, nummer: 2)

        let g = try await H.geraet(ordner: ordner, speicher: speicher, server: server, uhr: uhr, geraetId: geraetId)
        for (dreh, plan) in [(a1, planA), (b1, planB), (a2, planA)] {
            let steuerung = await g.dienst.neuerDreh(dreh, plan: plan, einstellungen: H.ohneKuerzel, uhrMs: uhr.uhr)
            try await H.drehen(steuerung, uhr: uhr, aufnahmen: 1)
            // Direkt danach: die Aufnahme liegt da.
            let fertige = await steuerung.abgeschlosseneClips()
            #expect(fertige.count == 1)
            for clip in fertige {
                #expect(FileManager.default.fileExists(atPath: clip.datei.path))
            }
        }
        #expect(await g.kamera.abgelehnt.isEmpty)

        // Neustart: alles neu, nur Ordner und Speicher bleiben.
        let n = try await H.geraet(ordner: ordner, speicher: speicher, server: server, uhr: uhr, geraetId: geraetId)
        let schnittA = try await H.schnitt(n, plan: planA, drehs: [a1, a2])
        let schnittB = try await H.schnitt(n, plan: planB, drehs: [b1])
        H.zeigtAlles(schnittA, takes: 2)
        H.zeigtAlles(schnittB, takes: 1)
        #expect(schnittA.eigene.isDisjoint(with: schnittB.eigene))
        #expect(schnittA.eigene.count == 2)
        // Nach dem Abgleich (Ereignisse an den Server) bleibt es so.
        _ = await n.abgleich.ereignisseSenden()
        let nachAbgleich = try await H.schnitt(n, plan: planA, drehs: [a1, a2])
        #expect(nachAbgleich.stellen == schnittA.stellen)
    }

    @Test("NACHTRAG_1: zwei losgefilmte Videos mit je zwei Aufnahmen neben einer alten Clip_001.mov: alle starten, nichts ändert sich")
    func zweiLosgefilmteNebenAlterDatei() async throws {
        let ordner = AufnahmeHilfe.frischerOrdner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let speicher = SpeicherImArbeitsspeicher()
        let server = TestServer(uhr: AbgleichHilfe.uhr)
        let uhr = HandUhr(100_000)
        let geraetId = KleinerDreh.geraet
        let g = try await H.geraet(ordner: ordner, speicher: speicher, server: server, uhr: uhr, geraetId: geraetId)
        // Ein alter Build hat schon `Clip_001.mov` und `Clip_002.mov` geschrieben (erfundener Inhalt).
        let alt1 = g.ablage.filmOrdner.appendingPathComponent("Clip_001.mov")
        let alt2 = g.ablage.filmOrdner.appendingPathComponent("Clip_002.mov")
        try FileManager.default.createDirectory(at: g.ablage.filmOrdner, withIntermediateDirectories: true)
        try Data("alt eins".utf8).write(to: alt1)
        try Data("alt zwei".utf8).write(to: alt2)
        let planA = SteuerungBau.plan()
        let planB = SteuerungBau.plan()
        let a = KleinerDreh.dreh(planA)
        let b = KleinerDreh.dreh(planB)
        // Sogar der neue Name der ersten Aufnahme von B ist schon belegt: B nimmt den nächsten freien.
        let belegt = Clipname.fuerDreh(videoKuerzel: "", drehNummer: b.nummer, drehId: b.id, geraet: .d, nummer: 1)
        let belegtUrl = g.ablage.filmOrdner.appendingPathComponent(belegt)
        try Data("fremd".utf8).write(to: belegtUrl)

        for (dreh, plan) in [(a, planA), (b, planB)] {
            let steuerung = await g.dienst.neuerDreh(dreh, plan: plan, einstellungen: H.ohneKuerzel, uhrMs: uhr.uhr)
            try await H.drehen(steuerung, uhr: uhr, aufnahmen: 2)
            #expect(await steuerung.abgeschlosseneClips().count == 2)
        }
        #expect(await g.kamera.abgelehnt.isEmpty)
        #expect(H.inhalt(alt1) == Data("alt eins".utf8))
        #expect(H.inhalt(alt2) == Data("alt zwei".utf8))
        #expect(H.inhalt(belegtUrl) == Data("fremd".utf8))

        let schnittA = try await H.schnitt(g, plan: planA, drehs: [a])
        let schnittB = try await H.schnitt(g, plan: planB, drehs: [b])
        H.zeigtAlles(schnittA, takes: 2)
        H.zeigtAlles(schnittB, takes: 2)
        #expect(schnittA.eigene.isDisjoint(with: schnittB.eigene))
        #expect(!schnittA.eigene.contains("Clip_001.mov"))
        #expect(!schnittB.eigene.contains(belegt))
        let ausweich = Clipname.naechsterFreier(belegt) { name in name == belegt }
        #expect(schnittB.eigene.contains(ausweich))
    }

    @Test("Alte Namen bleiben benutzbar: D13_L01_D_001.mov aus zwei Videos und Clip_001.mov zeigen je ihre eigenen Bilder")
    func alteNamen() async throws {
        let ordner = AufnahmeHilfe.frischerOrdner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let speicher = SpeicherImArbeitsspeicher()
        let uhr = HandUhr(100_000)
        let g = try await H.geraet(ordner: ordner, speicher: speicher, server: TestServer(uhr: AbgleichHilfe.uhr), uhr: uhr,
                                   geraetId: KleinerDreh.geraet)
        let planA = SteuerungBau.plan()
        let planB = SteuerungBau.plan()
        let a = KleinerDreh.dreh(planA)
        let b = KleinerDreh.dreh(planB)
        for (dreh, plan) in [(a, planA), (b, planB)] {
            let steuerung = await g.dienst.neuerDreh(dreh, plan: plan, einstellungen: H.ohneKuerzel, uhrMs: uhr.uhr)
            try await H.drehen(steuerung, uhr: uhr, aufnahmen: 1)
        }
        // So hätte ein alter Build die Clips genannt: dieselben Ereignisse, Einträge mit alten Namen.
        let alteNamen = ["D13_L01_D_001.mov", "Clip_001.mov"]
        for alter in alteNamen {
            for (dreh, plan) in [(a, planA), (b, planB)] {
                let neu = try g.ablage.laden(dreh: dreh.id, sprache: "en").clips
                let mitEreignissen = DrehMitEreignissen(dreh: dreh, ereignisse: try await g.abgleich.ereignisse(dreh: dreh.id))
                let umbenannt = neu.map { clip in
                    var kopie = clip
                    kopie.dateiname = alter
                    return kopie
                }
                let takes = TakeAbleitung.takes(mitEreignissen)
                #expect(takes.count == 1)
                for take in takes {
                    let stelle = TakeWiedergabe.stelle(take: take, dreh: mitEreignissen, clips: umbenannt, vorhandeneDateien: [alter])
                    #expect(stelle?.dateiname == alter)
                }
                // Die Clips des anderen Videos tragen denselben alten Namen, gehören aber zu ihrem Dreh: Sie zählen hier nicht.
                let anderer = dreh.id == a.id ? b : a
                let fremde = try g.ablage.laden(dreh: anderer.id, sprache: "en").clips.map { clip in
                    var kopie = clip
                    kopie.dateiname = alter
                    return kopie
                }
                let zeit = DrehZeit(dreh: mitEreignissen, clips: fremde)
                #expect(zeit.regieClip(nummer: 1) == nil)
                let film = FilmBau.bauen(plan: plan, drehs: [mitEreignissen], clips: umbenannt + fremde,
                                         vorhandeneDateien: [alter]).film
                let gedreht = Set(takes.map { $0.teilId })
                let stuecke = film.stuecke.filter { gedreht.contains($0.teilId) }
                #expect(!stuecke.isEmpty)
                #expect(stuecke.allSatisfy { stueck in !stueck.fehlt })
            }
        }
    }

    @Test("Namensregel: Marke je Dreh, Ersatz-Kürzel, nächster freier Name, Nummer aus alten und neuen Namen")
    func namensregel() throws {
        let dreh = try #require(Kennung(text: "1ea6c11a-0000-4000-8000-000000000001"))
        let anderer = try #require(Kennung(text: "2bb7d22b-0000-4000-8000-000000000002"))
        let ohne = Clipname.fuerDreh(videoKuerzel: "", drehNummer: 1, drehId: dreh, geraet: .d, nummer: 1)
        #expect(ohne == "V0_L01_D_001_1EA6C11A.mov")
        let mit = Clipname.fuerDreh(videoKuerzel: "D13", drehNummer: 2, drehId: dreh, geraet: .d, nummer: 3)
        #expect(mit == "D13_L02_D_003_1EA6C11A.mov")
        #expect(Clipname.fuerDreh(videoKuerzel: "", drehNummer: 1, drehId: anderer, geraet: .d, nummer: 1) != ohne)
        let gelesen = try #require(Clipname(text: mit))
        #expect(gelesen.videoKuerzel == "D13")
        #expect(gelesen.marke == "1EA6C11A")
        #expect(gelesen.text == mit)

        let belegt: Set<String> = [ohne, "V0_L01_D_001_1EA6C11A-2.mov"]
        let frei = Clipname.naechsterFreier(ohne) { name in belegt.contains(name) }
        #expect(frei == "V0_L01_D_001_1EA6C11A-3.mov")
        #expect(Clipname.nummer(dateiname: frei) == 1)
        #expect(Clipname(text: frei)?.zusatz == 3)
        #expect(Clipname.naechsterFreier("D13_L01_D_001.mov") { _ in false } == "D13_L01_D_001.mov")

        #expect(Clipname.nummer(dateiname: "D13_L01_D_001.mov") == 1)
        #expect(Clipname.nummer(dateiname: "Clip_007.mov") == 7)
        #expect(Clipname.nummer(dateiname: "Clip_000.mov") == nil)
        #expect(Clipname.nummer(dateiname: "Foto.mov") == nil)
        // Alte und neue Namen zählen für die Dreh-Nummern (WG).
        let nummern = Clipname.belegteDrehNummern(dateinamen: ["D13_L03_D_001.mov", mit, "Clip_001.mov"], videoKuerzel: "D13")
        #expect(nummern == [2, 3])
    }

    @Test("Fehlen Bilder im Schnitt, sagt der Befund, welche Clip-Einträge und Dateien da sind; sonst gibt es keinen")
    func befundFehlendeBilder() throws {
        let b = SC1Beispiel.bauen()
        var stand = b.stand
        stand.vorhandeneDateien = Set(stand.clips.map { $0.dateiname })
        let ganz = FilmBau.bauen(plan: stand.plan, drehs: stand.drehs, clips: stand.clips, vorhandeneDateien: stand.vorhandeneDateien)
        #expect(ganz.film.fehlende.isEmpty)
        #expect(SchnittLader.befund(stand, film: ganz.film, rohschnitt: ganz.rohschnitt) == nil)
        stand.vorhandeneDateien = []
        let leer = FilmBau.bauen(plan: stand.plan, drehs: stand.drehs, clips: stand.clips, vorhandeneDateien: [])
        #expect(!leer.film.fehlende.isEmpty)
        let befund = try #require(SchnittLader.befund(stand, film: leer.film, rohschnitt: leer.rohschnitt))
        let erster = try #require(stand.clips.first)
        #expect(befund.contains(erster.dateiname))
        #expect(befund.contains("Datei fehlt"))
        #expect(befund.contains("Regie"))
        #expect(befund.contains("Stück 1: Take "))
        #expect(befund.contains("Datei nicht da (" + erster.dateiname + ")"))
    }
}

@Suite("Auftrag AS: Ein Tipp im Dreh wählt genau ein Stück")
struct ASDrehTrefferTests {
    /// Die Szenen-Zeile aus dem Rundgang (Build 17, Foto 012, Rahmen aus dem Baum): drei Szenen, die Spanne über alle drei.
    let szenen: [ClosedRange<Double>] = [220...246, 246...365, 365...396]
    let griff = 22.0

    private func mitte(_ r: ClosedRange<Double>) -> Double { (r.lowerBound + r.upperBound) / 2 }

    @Test("Spanne über drei Szenen: Ein Tipp auf die Mitte des schmalen ersten oder letzten Stücks trifft das Stück, nicht den Griff")
    func randStueckeTreffen() throws {
        let spanne = szenen[0].lowerBound...szenen[2].upperBound
        let t = SchnittTreffer(stuecke: szenen, naehte: [], gewaehlt: nil, spanne: spanne, mindest: 44, griff: griff)
        #expect(t.ziel(bei: mitte(szenen[0])) == .stueck(0))
        #expect(t.ziel(bei: mitte(szenen[1])) == .stueck(1))
        #expect(t.ziel(bei: mitte(szenen[2])) == .stueck(2))
        // Die Griffe bleiben greifbar: außen an jeder Kante.
        #expect(t.ziel(bei: spanne.lowerBound - griff / 2) == .griff(.anfang))
        #expect(t.ziel(bei: spanne.upperBound + griff / 2) == .griff(.ende))
        #expect((t.zone(.griff(.anfang))?.breite ?? 0) >= griff - 0.001)
        // Vorher: ein Griff von 44 pt um die Kante; die Mitte des ersten Stücks lag darin (darum blieb die Spanne 1 bis 3).
        let vorher = (spanne.lowerBound - 22)...(spanne.lowerBound + 22)
        #expect(vorher.contains(mitte(szenen[0])))
    }

    @Test("Ein breites Randstück gibt dem Griff höchstens ein Viertel; seine Mitte bleibt antippbar")
    func breitesRandstueck() {
        let stuecke: [ClosedRange<Double>] = [100...150, 150...300, 300...352]
        let spanne = stuecke[0].lowerBound...stuecke[2].upperBound
        let t = SchnittTreffer(stuecke: stuecke, naehte: [], gewaehlt: nil, spanne: spanne, mindest: 44, griff: griff)
        #expect(t.ziel(bei: mitte(stuecke[0])) == .stueck(0))
        #expect(t.ziel(bei: mitte(stuecke[2])) == .stueck(2))
        let viertel = (stuecke[0].upperBound - stuecke[0].lowerBound) / 4
        #expect(t.ziel(bei: stuecke[0].lowerBound + viertel / 2) == .griff(.anfang))
    }

    @Test("Ist ein Stück genau die Spanne, gilt die Regel des Schnitts unverändert")
    func einStueckWieImSchnitt() {
        for gewaehlt in [0, 1, 2] {
            let alt = SchnittTreffer(stuecke: szenen, naehte: [], gewaehlt: gewaehlt, mindest: 44, griff: griff)
            let neu = SchnittTreffer(
                stuecke: szenen, naehte: [], gewaehlt: gewaehlt, spanne: szenen[gewaehlt], mindest: 44, griff: griff)
            #expect(alt == neu)
        }
    }

    @Test("Schmal innen und schmal außen: Der Griff behält eine kleine Fläche um die Kante")
    func griffNieOhneFlaeche() {
        let stuecke: [ClosedRange<Double>] = [0...100, 100...120, 120...140, 140...300]
        let t = SchnittTreffer(stuecke: stuecke, naehte: [], gewaehlt: nil, spanne: 120...300, mindest: 44, griff: griff)
        let zone = t.zone(.griff(.anfang))
        #expect(zone != nil)
        #expect((zone?.breite ?? 0) > 0)
        #expect(t.ziel(bei: mitte(stuecke[1])) == .stueck(1))
        #expect(t.ziel(bei: mitte(stuecke[2])) == .stueck(2))
    }
}

@Suite("Auftrag AS: Der Schnitt öffnet mit dem ganzen Film")
struct ASSchnittStartTests {
    /// Wie im Rundgang (Build 17, Foto 029, Rahmen aus dem Baum): Timeline 408 pt breit, ein Film von 15 s, gemerkt sind 44,5 pt/s
    /// (Stück 1 mit 5 s war 222,7 pt breit).
    let breite = 408.0
    let rand = 42.0
    let filmMs = 15_000
    let gemerkt = SchnittMassstab(punkteJeSekunde: 222.7 / 5)

    @Test("Ein Film, der im gemerkten Maßstab breiter ist als die Timeline, steht beim Öffnen ganz zwischen den Rändern")
    func ganzerFilm() {
        let vorher = SchnittAusschnitt(massstab: gemerkt, zeigerMs: 0)
        #expect(vorher.x(filmMs, breite: breite) > breite)
        let a = SchnittAusschnitt.start(gemerkt: gemerkt, zeigerMs: 0, filmMs: filmMs, breite: breite, rand: rand)
        #expect(abs(a.x(0, breite: breite) - rand) < 0.5)
        #expect(abs(a.x(filmMs, breite: breite) - (breite - rand)) < 0.5)
    }

    @Test("Wo der Zeiger stand, ändert nichts: Der ganze Film ist zu sehen")
    func zeigerEgal() {
        for zeiger in [0, 7_000, 15_000] {
            let a = SchnittAusschnitt.start(gemerkt: gemerkt, zeigerMs: zeiger, filmMs: filmMs, breite: breite, rand: rand)
            #expect(a.x(0, breite: breite) >= rand - 0.5)
            #expect(a.x(filmMs, breite: breite) <= breite - rand + 0.5)
        }
    }
}
