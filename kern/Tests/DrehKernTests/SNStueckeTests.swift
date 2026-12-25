import Foundation
import Testing
@testable import DrehKern

/// Auftrag SN: Trennen, Entfernen, Lautstärke und Dauer des Übergangs – bis zum Plan der gesicherten Datei.
@Suite("Stücke im Schnitt (SN)")
struct SNStueckeTests {
    typealias B = SchnittBeispiel

    /// Immer dieselbe Folge „zufälliger“ Zahlen.
    struct Wuerfel {
        var stand: UInt64
        mutating func zahl(_ bis: Int) -> Int {
            stand = stand &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((stand >> 33) % UInt64(max(bis, 1)))
        }
    }

    static func laengen(_ stand: SchnittStand) -> [String: Int] {
        Dictionary(stand.clips.map { ($0.dateiname, $0.dauerMs) }, uniquingKeysWith: { a, _ in a })
    }

    /// Das Schnitt-Dokument einmal geschrieben und gelesen, alles neu gerechnet: der Stand nach einem Neustart.
    static func neustart(_ stand: SchnittStand) throws -> SchnittAnsicht {
        var neu = stand
        neu.dokument = try stand.dokument.map { try Kodierung.lesen(SchnittDokument.self, aus: Kodierung.schreiben($0)) }
        return SchnittAnsicht(neu)
    }

    /// Der Film ohne Kennungen: zum Vergleich über Wiederholen hinweg (dort entstehen neue Kennungen).
    static func bild(_ a: SchnittAnsicht) -> [String] {
        a.stuecke.map { s in
            let kopf = "\(s.teilId.text) T\(s.takeNummer) \(s.filmVonMs)-\(s.filmBisMs) \(s.roh.drehVonMs)-\(s.roh.drehBisMs)"
            let kameras = s.kameras.map { $0.buchstabe.rawValue + String($0.drehVonMs) }.joined(separator: ",")
            return kopf + " \(s.lautstaerke) \(s.stumm) \(s.uebergangText) \(s.uebergangMs ?? 0) " + kameras
        }
    }

    /// Was immer gelten muss: lückenlos, richtige Reihenfolge, jede Stelle aus der richtigen Datei, Bild und Ton gleich lang.
    static func pruefe(_ a: SchnittAnsicht, _ wo: String) {
        var stand = 0
        var ganz = true
        for f in a.film.stuecke {
            if f.filmVonMs != stand || f.filmBisMs <= f.filmVonMs { ganz = false }
            stand = f.filmBisMs
        }
        #expect(ganz && stand == a.film.dauerMs && stand == a.dauerMs, "Film lückenlos: \(wo)")

        let reihe = a.stand.plan.abschnitte.flatMap { $0.teile }.map { $0.id }
        let stellen = a.stuecke.map { s in reihe.firstIndex(of: s.teilId) ?? -1 }
        #expect(stellen == stellen.sorted() && !stellen.contains(-1), "Reihenfolge: \(wo)")
        for (v, n) in zip(a.stuecke, a.stuecke.dropFirst()) where v.teilId == n.teilId {
            #expect(v.roh.drehBisMs <= n.roh.drehVonMs, "Stücke eines Teils liegen nacheinander: \(wo)")
        }
        #expect(Set(a.stuecke.map { $0.id }).count == a.stuecke.count, "Kennungen einmalig: \(wo)")

        let nummern = Dictionary(uniqueKeysWithValues: a.stand.drehs.map { ($0.dreh.id, $0.dreh.nummer) })
        for f in a.film.stuecke {
            guard let s = a.stueck(teil: f.id), let bild = f.bild, let ton = f.ton, let nr = nummern[s.drehId] else {
                Issue.record("Stück ohne Bild, Ton oder Dreh: \(wo)")
                continue
            }
            // Im Beispiel beginnt jede Datei mit dem Dreh: Datei-Zeit = Dreh-Zeit.
            let imStueck = bild.vonMs >= s.roh.drehVonMs && bild.bisMs <= s.roh.drehBisMs
            let datei = bild.dateiname == "SC2_L0\(nr)_\(f.kamera.rawValue)_001.mov"
            #expect(imStueck && datei && bild.dauerMs == f.dauerMs, "Datei und Stelle: \(wo)")
            #expect(ton.dauerMs == f.dauerMs && ton.dateiname.hasPrefix("SC2_L0\(nr)_"), "Ton: \(wo)")
        }

        // Die Datei: beide Spuren so lang wie der Film, der Ton-Regler lückenlos.
        let laengen = laengen(a.stand)
        for art in [SpurArt.bild, .ton] {
            let summe = a.film.spurPlan(art, dateiMs: laengen).reduce(0) { $0 + $1.dauerMs }
            #expect(summe == a.film.dauerMs, "Spur so lang wie der Film: \(wo)")
        }
        let rampen = a.film.tonRampen
        if let erste = rampen.first, let letzte = rampen.last {
            let luecke = zip(rampen, rampen.dropFirst()).contains { v, n in v.bisMs != n.vonMs }
            #expect(!luecke && erste.vonMs == 0 && letzte.bisMs == a.film.dauerMs, "Ton-Regler: \(wo)")
            #expect(rampen.allSatisfy { r in (0...1).contains(r.vonWert) && (0...1).contains(r.bisWert) }, "Ton 0…1: \(wo)")
        }
        var spur = 0
        for t in a.film.blendSpur(dateiMs: laengen) {
            #expect(t.anMs == spur && t.dauerMs > 0, "Blend-Spur lückenlos: \(wo)")
            spur = t.anMs + t.dauerMs
        }
        #expect(spur <= a.film.dauerMs, "Blend-Spur im Film: \(wo)")
    }

    // MARK: Beispiel aus dem Auftrag

    @Test("Drei Stücke: das zweite in der Mitte trennen, hintere Hälfte entfernen, Blende 0,5 s; nach einem Neustart gleich")
    func beispielAusDemAuftrag() async throws {
        let b = B.bauen(einIPhone: true, kurz: true)
        let speicher = SpeicherImArbeitsspeicher()
        let dienst = try await SNTests.geraet(b, speicher: speicher)
        var arbeit = SchnittBearbeitung(b.stand)
        func tu(_ w: SchnittWirkung?) async throws {
            let w = try #require(w)
            let schritte = arbeit.ausfuehren(w)
            try await SNTests.speichern(dienst, w.ereignisse, schritte)
            Self.pruefe(arbeit.ansicht, w.text)
        }
        let vorher = arbeit.ansicht
        #expect(vorher.stuecke.count == 3)
        let zwei = vorher.stuecke[1]
        let mitte = (zwei.filmVonMs + zwei.filmBisMs) / 2
        try await tu(vorher.trennen(filmMs: mitte, jetzt: B.jetzt(1)))
        #expect(arbeit.ansicht.stuecke.count == 4)
        #expect(arbeit.ansicht.dauerMs == vorher.dauerMs)

        let hinten = arbeit.ansicht.stuecke[2]
        #expect(hinten.filmVonMs == mitte)
        #expect(hinten.teilId == zwei.teilId)
        try await tu(arbeit.ansicht.entfernen(teil: hinten.id, jetzt: B.jetzt(2)))
        #expect(arbeit.ansicht.stuecke.count == 3)
        #expect(arbeit.ansicht.dauerMs == vorher.dauerMs - hinten.dauerMs)

        let letztes = arbeit.ansicht.stuecke[2]
        try await tu(arbeit.ansicht.uebergang(teil: letztes.id, .blende, dauerMs: 500, jetzt: B.jetzt(3)))
        let film = arbeit.ansicht.film
        #expect(film.dauerMs == vorher.dauerMs - hinten.dauerMs)
        #expect(film.uebergaenge == [FilmUebergang(beiMs: letztes.filmVonMs, art: .blende, dauerMs: 500)])
        #expect(film.deckkraft(beiMs: letztes.filmVonMs) == 0.5)
        #expect(film.deckkraft(beiMs: letztes.filmVonMs - 251) == 1)

        // Die untere Spur: davor das neue Stück, danach das alte weiter. Zusammen genau die 0,5 s.
        let unten = film.blendSpur(dateiMs: Self.laengen(b.stand)).filter { t in if case .leer = t { false } else { true } }
        #expect(unten.first?.anMs == letztes.filmVonMs - 250)
        #expect(unten.reduce(0) { $0 + $1.dauerMs } == 500)

        let geladen = await SNTests.laden(try AbgleichDienst(speicher: speicher, netz: TestNetz(server: TestServer(uhr: AbgleichHilfe.uhr)),
                                                             uhr: AbgleichHilfe.uhr), wie: b.stand)
        #expect(SchnittAnsicht(geladen).rohschnitt == arbeit.ansicht.rohschnitt)
        #expect(SchnittAnsicht(geladen).film == film)

        for n in 0..<3 { arbeit.rueckgaengig(jetzt: B.jetzt(10 + n)) }
        #expect(arbeit.ansicht.rohschnitt == vorher.rohschnitt)
        #expect(!arbeit.kannRueckgaengig)
        for n in 0..<3 { arbeit.wiederholen(jetzt: B.jetzt(20 + n)) }
        #expect(arbeit.ansicht.film.dauerMs == film.dauerMs)
        #expect(arbeit.ansicht.film.uebergaenge == film.uebergaenge)
    }

    // MARK: Trennen und Entfernen

    @Test("Trennen geht nicht am Rand; das letzte Stück lässt sich nicht entfernen")
    func grenzfaelle() throws {
        let b = B.bauen(einIPhone: true, kurz: true)
        var arbeit = SchnittBearbeitung(b.stand)
        let s = arbeit.ansicht.stuecke[1]
        #expect(!arbeit.ansicht.kannTrennen(filmMs: s.filmVonMs))
        #expect(!arbeit.ansicht.kannTrennen(filmMs: s.filmBisMs - 1))
        #expect(arbeit.ansicht.kannTrennen(filmMs: s.filmVonMs + 1_000))
        for n in 0..<2 {
            let erstes = arbeit.ansicht.stuecke[0].id
            #expect(!arbeit.ausfuehren(arbeit.ansicht.entfernen(teil: erstes, jetzt: B.jetzt(n + 1))).isEmpty)
        }
        #expect(arbeit.ansicht.stuecke.count == 1)
        #expect(arbeit.ansicht.entfernen(teil: arbeit.ansicht.stuecke[0].id, jetzt: B.jetzt(5)) == nil)
    }

    @Test("Trennung zurückgenommen, während „Entfernen“ noch steht: Das ganze Stück ist wieder da")
    func keinStueckVerschwindet() throws {
        let b = B.bauen(einIPhone: true, kurz: true)
        var arbeit = SchnittBearbeitung(b.stand)
        let vorher = arbeit.ansicht
        let s = vorher.stuecke[1]
        arbeit.ausfuehren(vorher.trennen(filmMs: s.filmVonMs + 1_200, jetzt: B.jetzt(1)))
        // Das vordere Stück behält die Kennung des Teils.
        #expect(arbeit.ansicht.stuecke[1].id == s.id)
        arbeit.ausfuehren(arbeit.ansicht.entfernen(teil: s.id, jetzt: B.jetzt(2)))
        #expect(arbeit.ansicht.stuecke.count == 3)
        // Ein anderes Gerät nimmt nur die Trennung zurück.
        var stand = arbeit.stand
        let trennung = try #require(stand.dokument?.korrekturen.first { $0.art == .trennen })
        stand.dokument = stand.dokument?.ohneKorrektur(trennung.id)
        #expect(SchnittAnsicht(stand).rohschnitt.dauerMs == vorher.dauerMs)
        #expect(SchnittAnsicht(stand).stuecke.count == 3)
    }

    @Test("Anderer Take: Er kommt ganz, die Trennungen des alten warten auf ihn")
    func andererTake() throws {
        let b = B.bauen()
        var arbeit = SchnittBearbeitung(b.stand)
        let vorher = arbeit.ansicht
        let s = vorher.stuecke[1]
        arbeit.ausfuehren(vorher.trennen(filmMs: s.filmVonMs + 2_000, jetzt: B.jetzt(1)))
        let hinten = arbeit.ansicht.stuecke[2].id
        arbeit.ausfuehren(arbeit.ansicht.entfernen(teil: hinten, jetzt: B.jetzt(2)))
        #expect(arbeit.ansicht.takes(teil: s.id).count == 3)
        arbeit.ausfuehren(arbeit.ansicht.tausche(teil: s.id, drehId: s.drehId, nummer: 1, jetzt: B.jetzt(3)))
        let ganz = try #require(arbeit.ansicht.stueck(teil: s.id))
        #expect(ganz.takeNummer == 1)
        #expect(!ganz.roh.eigenes.getrennt)
        #expect(arbeit.ansicht.stuecke.count == vorher.stuecke.count)
        arbeit.ausfuehren(arbeit.ansicht.tausche(teil: s.id, drehId: s.drehId, nummer: s.takeNummer, jetzt: B.jetzt(4)))
        #expect(arbeit.ansicht.stueck(teil: s.id)?.dauerMs == 2_000)
    }

    @Test("Getrenntes Stück: Die Kante geht bis an den Nachbarn und nicht weiter")
    func kanteAmNachbarn() throws {
        let b = B.bauen(einIPhone: true, kurz: true)
        var arbeit = SchnittBearbeitung(b.stand)
        let s = arbeit.ansicht.stuecke[1]
        arbeit.ausfuehren(arbeit.ansicht.trennen(filmMs: s.filmVonMs + 1_500, jetzt: B.jetzt(1)))
        let hinten = arbeit.ansicht.stuecke[2]
        // Direkt am Nachbarn ist kein Platz.
        #expect(arbeit.ansicht.kantenZiel(teil: hinten.id, seite: .anfang, umMs: 500)?.umMs == 0)
        arbeit.ausfuehren(arbeit.ansicht.kante(teil: hinten.id, seite: .anfang, umMs: -400, jetzt: B.jetzt(2)))
        #expect(arbeit.ansicht.stueck(teil: hinten.id)?.dauerMs == hinten.dauerMs - 400)
        #expect(arbeit.ansicht.kantenZiel(teil: hinten.id, seite: .anfang, umMs: 900)?.umMs == 400)
        Self.pruefe(arbeit.ansicht, "Rand gezogen")
    }

    // MARK: Ton und Übergang

    @Test("Lautstärke und stumm gehen bis in den Ton-Regler; Trennen gibt sie an beide Hälften")
    func ton() throws {
        let b = B.bauen(einIPhone: true, kurz: true)
        var arbeit = SchnittBearbeitung(b.stand)
        #expect(arbeit.ansicht.film.tonRampen.isEmpty)
        let s = arbeit.ansicht.stuecke[1]
        arbeit.ausfuehren(arbeit.ansicht.ton(teil: s.id, lautstaerke: 40, stumm: false, jetzt: B.jetzt(1)))
        func wert(_ ms: Int) -> Double? { arbeit.ansicht.film.tonRampen.first { ms >= $0.vonMs && ms < $0.bisMs }?.wert(beiMs: ms) }
        #expect(wert(s.filmVonMs) == 0.4)
        #expect(wert(s.filmVonMs - 1) == 1)
        #expect(wert(s.filmBisMs) == 1)
        arbeit.ausfuehren(arbeit.ansicht.trennen(filmMs: s.filmVonMs + 1_000, jetzt: B.jetzt(2)))
        #expect(arbeit.ansicht.stuecke[2].lautstaerke == 40)
        arbeit.ausfuehren(arbeit.ansicht.ton(teil: arbeit.ansicht.stuecke[2].id, lautstaerke: 40, stumm: true, jetzt: B.jetzt(3)))
        #expect(wert(s.filmVonMs + 999) == 0.4)
        #expect(wert(s.filmVonMs + 1_000) == 0)
        #expect(arbeit.ansicht.stuecke[2].lautstaerke == 40)
        #expect(arbeit.ansicht.ton(teil: s.id, lautstaerke: 40, stumm: false, jetzt: B.jetzt(4)) == nil)
    }

    @Test("Übergang: Dauer höchstens 2 s, je Seite höchstens das halbe Stück; ohne Dauer die Vorgabe der Art")
    func uebergangsDauer() throws {
        let b = B.bauen(einIPhone: true, kurz: true)
        var arbeit = SchnittBearbeitung(b.stand)
        let erstes = arbeit.ansicht.stuecke[0]
        let s = arbeit.ansicht.stuecke[1]
        arbeit.ausfuehren(arbeit.ansicht.uebergang(teil: s.id, .schwarz, jetzt: B.jetzt(1)))
        #expect(arbeit.ansicht.film.uebergaenge.first?.dauerMs == UebergangArt.schwarz.vorgabeMs)
        #expect(arbeit.ansicht.uebergang(teil: s.id, .schwarz, jetzt: B.jetzt(2)) == nil)
        arbeit.ausfuehren(arbeit.ansicht.uebergang(teil: s.id, .schwarz, dauerMs: 9_000, jetzt: B.jetzt(3)))
        let film = arbeit.ansicht.film
        #expect(film.uebergaenge.first?.dauerMs == SchnittDokument.uebergangMaxMs)
        let ab = try #require(film.blenden.first)
        #expect(ab.bisMs - ab.vonMs == min(SchnittDokument.uebergangMaxMs / 2, erstes.dauerMs / 2))
        #expect(film.deckkraft(beiMs: s.filmVonMs) == 0)
        #expect(film.blendSpur(dateiMs: Self.laengen(b.stand)).isEmpty)
        arbeit.ausfuehren(arbeit.ansicht.uebergang(teil: s.id, .schnitt, jetzt: B.jetzt(4)))
        #expect(arbeit.ansicht.film.uebergaenge.isEmpty)
        #expect(arbeit.ansicht.film.blenden.isEmpty)
    }

    @Test("Blende, wo die Datei zu Ende ist: ihr letztes Bild steht")
    func standbild() {
        let teil = Kennung()
        let abschnitt = Kennung()
        func stueck(_ name: String, film: Int, datei: Int) -> FilmStueck {
            let stelle = DateiStelle(dateiname: name, vonMs: datei, bisMs: datei + 2_000)
            return FilmStueck(teilId: name == "a" ? teil : Kennung(), abschnittId: abschnitt, kamera: .d, filmVonMs: film,
                              filmBisMs: film + 2_000, bild: stelle, ton: stelle)
        }
        // „a“ endet 100 ms nach dem Schnitt, „b“ beginnt genau am Schnitt.
        let film = Film(dauerMs: 4_000, stuecke: [stueck("a", film: 0, datei: 0), stueck("b", film: 2_000, datei: 0)],
                        uebergaenge: [FilmUebergang(beiMs: 2_000, art: .blende, dauerMs: 600)])
        #expect(film.blendSpur(dateiMs: ["a": 2_100, "b": 5_000]) == [
            .leer(anMs: 0, dauerMs: 1_700),
            .standbild(DateiStelle(dateiname: "b", vonMs: 0, bisMs: 40), anMs: 1_700, dauerMs: 300),
            .datei(DateiStelle(dateiname: "a", vonMs: 2_000, bisMs: 2_100), anMs: 2_000),
            .standbild(DateiStelle(dateiname: "a", vonMs: 2_060, bisMs: 2_100), anMs: 2_100, dauerMs: 200),
        ])
    }

    // MARK: Beliebige Folgen

    @Test("Beliebige Folgen mit Rückgängig und Wiederholen: Länge, Reihenfolge und Dateien stimmen nach jedem Schritt",
          arguments: 0..<12)
    func folgen(_ lauf: Int) throws {
        var w = Wuerfel(stand: UInt64(lauf) &* 7_919 &+ 17)
        let b = B.bauen(einIPhone: lauf % 3 == 0, kurz: lauf % 4 == 1)
        var arbeit = SchnittBearbeitung(b.stand)
        // Bilder der Ansicht je Tiefe des Verlaufs: Rückgängig muss genau dorthin zurück.
        var verlauf = [Self.bild(arbeit.ansicht)]
        var tiefe = 0
        var gemacht = Set<String>()
        for n in 1...45 {
            let a = arbeit.ansicht
            let s = a.stuecke[w.zahl(a.stuecke.count)]
            let filmMs = s.filmVonMs + w.zahl(s.dauerMs)
            let jetzt = B.jetzt(n)
            let vorher = Set(a.stuecke.map { $0.id })
            var erwartet: Int? = a.stuecke.count
            var name = ""
            var wirkung: SchnittWirkung?
            switch w.zahl(13) {
            case 0, 1, 2:
                name = "trennen"
                wirkung = a.trennen(filmMs: filmMs, jetzt: jetzt)
                erwartet = a.stuecke.count + 1
            case 3, 4:
                name = "entfernen"
                wirkung = a.entfernen(teil: s.id, jetzt: jetzt)
                erwartet = a.stuecke.count - 1
            case 5:
                name = "ton"
                wirkung = a.ton(teil: s.id, lautstaerke: w.zahl(101), stumm: w.zahl(2) == 0, jetzt: jetzt)
            case 6:
                name = "uebergang"
                let art = UebergangArt.angeboten[w.zahl(UebergangArt.angeboten.count)]
                wirkung = a.uebergang(teil: s.id, art, dauerMs: w.zahl(2_500), jetzt: jetzt)
            case 7:
                name = "kante"
                wirkung = a.kante(teil: s.id, seite: w.zahl(2) == 0 ? .anfang : .ende, umMs: w.zahl(3_000) - 1_500, jetzt: jetzt)
            case 8:
                name = "take"
                let takes = a.stand.drehs.first { $0.dreh.id == s.drehId } == nil ? [] : a.takes(teil: s.id)
                wirkung = takes.isEmpty ? nil : a.tausche(teil: s.id, drehId: s.drehId, nummer: 1 + w.zahl(takes.count), jetzt: jetzt)
                erwartet = nil
            case 9, 10, 11:
                if tiefe > 0 {
                    arbeit.rueckgaengig(jetzt: jetzt)
                    tiefe -= 1
                    gemacht.insert("rueckgaengig")
                    #expect(Self.bild(arbeit.ansicht) == verlauf[tiefe], "Rückgängig, Lauf \(lauf), Schritt \(n)")
                }
            default:
                if tiefe + 1 < verlauf.count {
                    arbeit.wiederholen(jetzt: jetzt)
                    tiefe += 1
                    gemacht.insert("wiederholen")
                    #expect(Self.bild(arbeit.ansicht) == verlauf[tiefe], "Wiederholen, Lauf \(lauf), Schritt \(n)")
                }
            }
            if let wirkung {
                gemacht.insert(name)
                arbeit.ausfuehren(wirkung)
                tiefe += 1
                verlauf = Array(verlauf[..<tiefe]) + [Self.bild(arbeit.ansicht)]
                if let erwartet {
                    #expect(arbeit.ansicht.stuecke.count == erwartet, "\(name): Zahl der Stücke, Lauf \(lauf), Schritt \(n)")
                    let danach = Set(arbeit.ansicht.stuecke.map { $0.id })
                    let fort = vorher.subtracting(danach)
                    #expect(fort == (name == "entfernen" ? [s.id] : []), "\(name): Nichts verschwindet von selbst, Lauf \(lauf)")
                }
            }
            Self.pruefe(arbeit.ansicht, "Lauf \(lauf), Schritt \(n) \(name)")
            #expect(try Self.neustart(arbeit.stand).rohschnitt == arbeit.ansicht.rohschnitt, "Neustart, Lauf \(lauf), Schritt \(n)")
        }
        #expect(gemacht.contains("trennen") && gemacht.contains("rueckgaengig"))
    }

    // MARK: Geplanter Dreh

    @Test("Mit Plan: Trennen, Entfernen und Rückgängig genauso")
    func geplant() throws {
        let plan = RohBau.plan([[RohBau.teil(1), RohBau.teil(2)]])
        let dreh = RohBau.dreh(RohBau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 7_000, .gut), .take(2, 10_000, 15_000, .gut),
                                              .aufnahmeEnde(20_000)])
        let video = Video(id: RohBau.video, kanalId: Kennung(), titel: "Probe", zielLaengeMs: 60_000, angelegtAm: Zeitpunkt(millisekunden: 0))
        let clips = RohBau.ganz([RohBau.d], dauer: 20_000)
        let stand = SchnittStand(plan: plan, video: video, drehs: [dreh], clips: clips, geraete: [RohBau.d], dokument: nil,
                                 vorhandeneDateien: Set(clips.map { $0.dateiname }))
        var arbeit = SchnittBearbeitung(stand)
        let vorher = arbeit.ansicht
        #expect(vorher.stuecke.count == 2)
        arbeit.ausfuehren(vorher.trennen(filmMs: 2_500, jetzt: B.jetzt(1)))
        #expect(arbeit.ansicht.stuecke.count == 3)
        #expect(arbeit.ansicht.dauerMs == vorher.dauerMs)
        let vorn = arbeit.ansicht.stuecke[0]
        #expect(vorn.dauerMs == 2_500)
        arbeit.ausfuehren(arbeit.ansicht.entfernen(teil: vorn.id, jetzt: B.jetzt(2)))
        #expect(arbeit.ansicht.dauerMs == vorher.dauerMs - 2_500)
        #expect(try Self.neustart(arbeit.stand).rohschnitt == arbeit.ansicht.rohschnitt)
        arbeit.rueckgaengig(jetzt: B.jetzt(3))
        arbeit.rueckgaengig(jetzt: B.jetzt(4))
        #expect(arbeit.ansicht.rohschnitt == vorher.rohschnitt)
    }

    // MARK: Dokument

    @Test("Dokument: Neues liegt in der eigenen Liste, Altes bleibt wie es war, Unbekanntes geht nicht verloren")
    func dokument() throws {
        let teil = Kennung()
        let alt = SchnittDokument.neu(video: Kennung()).mitKorrektur(.neuerUebergang("Blende", teil: teil, am: B.jetzt(1)))
        let altText = String(decoding: try Kodierung.schreiben(alt), as: UTF8.self)
        #expect(!altText.contains("stueck_korrekturen"))

        let neu = alt.mitKorrektur(.neuerTon(lautstaerke: 30, stumm: false, teil: teil, stueck: nil, am: B.jetzt(2)))
        let json = try #require(try JSONSerialization.jsonObject(with: Kodierung.schreiben(neu)) as? [String: Any])
        #expect((json["korrekturen"] as? [Any])?.count == 1)
        #expect((json["stueck_korrekturen"] as? [Any])?.count == 1)

        var mitFremdem = json
        let fremd: [String: Any] = ["id": Kennung().text, "teil_id": teil.text, "art": "tempo", "angelegt_am": "2026-12-25T10:00:00.000Z"]
        mitFremdem["stueck_korrekturen"] = (json["stueck_korrekturen"] as? [Any] ?? []) + [fremd]
        let gelesen = try Kodierung.lesen(SchnittDokument.self, aus: JSONSerialization.data(withJSONObject: mitFremdem))
        #expect(gelesen.korrekturen.count == 2)
        #expect(String(decoding: try Kodierung.schreiben(gelesen), as: UTF8.self).contains("tempo"))
    }

    @Test("Rohschnitt als JSON: Eigenes mit Unterstrich-Namen, ohne Eigenes wie bisher")
    func rohschnittJson() throws {
        let b = B.bauen(einIPhone: true, kurz: true)
        var arbeit = SchnittBearbeitung(b.stand)
        #expect(!String(decoding: try Kodierung.schreiben(arbeit.ansicht.rohschnitt), as: UTF8.self).contains("eigenes"))
        arbeit.ausfuehren(arbeit.ansicht.trennen(filmMs: arbeit.ansicht.stuecke[1].filmVonMs + 1_000, jetzt: B.jetzt(1)))
        let daten = try Kodierung.schreiben(arbeit.ansicht.rohschnitt)
        let text = String(decoding: daten, as: UTF8.self)
        #expect(text.contains("grenzen"))
        #expect(!text.contains("vonMs"))
        #expect(try Kodierung.lesen(Rohschnitt.self, aus: daten) == arbeit.ansicht.rohschnitt)
    }
}
