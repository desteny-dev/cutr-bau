import Foundation
import Testing
@testable import DrehKern

// Auftrag FK3B: Befunde H2, M1, M11, G1, G4 aus berichte/PRUEFUNG_FP3.md. Alles erfunden.
// Erwartete Werte kommen aus dem Code oder aus Vorher/Nachher, nicht aus Kopfrechnen.

/// Hilfen nur für diese Datei (KopplungSim bleibt, wie er ist).
enum FK3BHilfen {
    typealias T = KopplungAblaufEinzelTests
    typealias K = Kopplung

    static func von(_ id: Kennung, _ nr: Int, _ inhalt: NachrichtInhalt, zeitMs: Int = 0) -> RegieEingabe {
        .nachricht(Nachricht(von: id, nr: nr, zeitMs: zeitMs, inhalt: inhalt))
    }

    static func hinweise(_ a: [RegieAufgabe]) -> [String] {
        var h: [String] = []
        for x in a {
            if case .hinweis(let text) = x { h.append(text) }
        }
        return h
    }

    static func quittungenAnB(_ a: [RegieAufgabe]) -> [Quittung] {
        var q: [Quittung] = []
        for n in T.an(a) {
            if case .quittung(let x) = n.inhalt { q.append(x) }
        }
        return q
    }

    static func befehleAnB(_ a: [RegieAufgabe]) -> [Befehl] {
        T.befehle(a).compactMap { $0.inhalt.befehl }
    }

    /// Regie, B hat sich gemeldet (hallo), „Bereit“ ist offen und B hat `vorbereiten` ohne Fehler quittiert.
    static func vorbereiteteRegie(_ vorbereiten: DrehVorbereiten = KopplungSim.vorbereiten) -> RegieAblauf {
        var r = T.regie()
        _ = r.verarbeiten(T.vonB(5, .hallo(T.hallo), zeitMs: 100_000), jetztMs: 1000)
        _ = r.verarbeiten(.bedienung(.bereitOeffnen(vorbereiten)), jetztMs: 1100)
        let nr = r.kamera(K.b)?.vorbereitenFach?.nachricht.nr ?? -1
        _ = r.verarbeiten(T.vonB(6, .quittung(Quittung(zuNr: nr))), jetztMs: 1200)
        return r
    }

    /// Die Regie-App startet neu: alles aus dem Protokoll und dem, was die App sich merkt.
    /// `mitNullpunkt: false`: die App hat sich den Nullpunkt nicht gemerkt, er kommt nur aus dem Protokoll.
    static func neustart(_ alt: RegieAblauf, jetztMs: Int, mitNullpunkt: Bool = true) -> RegieAblauf {
        RegieAblauf(wiederherstellen: alt.protokoll, eigeneId: K.regie, name: "iPhone 16 Pro", drehId: K.dreh,
                    vorbereiten: alt.vorbereiten, zustandBefehl: alt.zustandBefehl, empfangeneClips: alt.empfangeneClips,
                    gedaechtnis: alt.gedaechtnis, regieNullMs: mitNullpunkt ? alt.regieNullMs : nil,
                    erstesBild: alt.erstesBild, kennungen: .folge(0x0E), jetztMs: jetztMs)
    }

    /// Das Platz-Wort eines Geräts, wie die Oberfläche es zeigt.
    static func platz(_ r: RegieAblauf, _ id: Kennung) -> String? {
        r.liste.first { $0.id == id }.map { GeraeteListe.platz($0) }
    }

    /// Kamera B nach hallo, willkommen (nr 1) und vorbereiten (nr 2).
    static func kameraMit(_ v: DrehVorbereiten) -> KameraAblauf {
        var k = T.kamera()
        _ = k.verarbeiten(.zeit, jetztMs: 0)
        _ = k.verarbeiten(T.vonRegie(1, T.willkommen), jetztMs: 100)
        _ = k.verarbeiten(T.befehl(2, .vorbereiten(v)), jetztMs: 200)
        return k
    }

    /// Je Teil die Zeit, zu der sein Take aus der Zuordnung entstand.
    static func takeZeiten(_ a: DrehAblauf) -> [Kennung: Int] {
        var zeiten: [Kennung: Int] = [:]
        let auswertung = TakeAbleitung.auswerten(a.mitEreignissen)
        for s in auswertung.schritte {
            if case .take(let t) = s.schritt { zeiten[t.teilId] = s.zeitMs }
        }
        return zeiten
    }
}

@Suite("FK3B H2: Neustart der Regie mitten im Dreh")
struct RegieNeustartTests {
    typealias T = KopplungAblaufEinzelTests
    typealias K = Kopplung

    @Test("Über die Leitung: Regie-Neustart bei Minute 4: B bleibt B, „Ende“ stoppt B, B hat start_dreh_ms, nichts doppelt")
    func neustartInDerLeitung() {
        let sim = KopplungSim(kameras: 2, saat: 7)
        sim.ueblicherDreh(endeMs: 300_000)
        sim.laufen(bisMs: 240_000)
        let alt = sim.regie
        let buchstabeB = alt.buchstabe(sim.kameraIds[0])
        let buchstabeC = alt.buchstabe(sim.kameraIds[1])
        #expect(buchstabeB != nil)
        #expect(buchstabeC != nil)
        #expect(alt.regieNullMs != nil)
        let davor = alt.protokoll

        sim.regie = FK3BHilfen.neustart(alt, jetztMs: sim.regieUhr(sim.jetzt), mitNullpunkt: false)
        #expect(sim.regie.regieNullMs == alt.regieNullMs)
        sim.laufen(bisMs: 260_000)

        // Die Kameras haben die neue Regie bemerkt und sich neu gemeldet.
        for g in sim.regie.kameras {
            #expect(g.halloNr != Int.min)
        }
        #expect(sim.regie.buchstabe(sim.kameraIds[0]) == buchstabeB)
        #expect(sim.regie.buchstabe(sim.kameraIds[1]) == buchstabeC)
        // Was vor dem Neustart im Protokoll stand, steht noch am Anfang.
        #expect(Array(sim.regie.protokoll.prefix(davor.count)) == davor)

        sim.laufen(bisMs: 320_000)
        #expect(sim.grundpruefung() == [])
        let ids = sim.regie.protokoll.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(sim.regie.buchstabe(sim.kameraIds[0]) == buchstabeB)
        #expect(sim.regie.buchstabe(sim.kameraIds[1]) == buchstabeC)
        for i in sim.kameraIds.indices {
            let kamera = sim.kameras[i]
            #expect(kamera?.beendet == true)
            #expect(kamera?.aufnahme == KameraAufnahme.aus)
        }
        let clipsB = sim.clips(0)
        #expect(!clipsB.isEmpty)
        for c in clipsB {
            #expect(c.startDrehMs != nil)
        }
    }

    @Test("Ein hallo mit anderer nr oder Zeit als dem Merkzeichen der neuen Regie gilt als Neustart: vorbereiten und Dreh-Befehl noch einmal")
    func ersteshalloNachNeustart() {
        var r = FK3BHilfen.vorbereiteteRegie()
        _ = r.verarbeiten(.bedienung(.drehenStarten(countdownMs: 3000)), jetztMs: 2000)
        var neu = FK3BHilfen.neustart(r, jetztMs: 12_000)
        #expect(neu.kamera(K.b)?.halloNr == Int.min)
        #expect(neu.buchstabe(K.b) == .b)
        let a = neu.verarbeiten(T.vonB(9, .hallo(T.hallo), zeitMs: 11_000), jetztMs: 12_100)
        let befehle = FK3BHilfen.befehleAnB(a)
        let vorbereiten = Befehl.vorbereiten(KopplungSim.vorbereiten)
        #expect(befehle.contains(vorbereiten))
        #expect(neu.kamera(K.b)?.zustandFach?.befehl == Befehl.start)
        let arten = T.an(a).map(\.art)
        #expect(arten.contains(.willkommen))
    }

    @Test("Der Nullpunkt steht im Protokoll (regie_null_ms) und kommt zurück; ohne Eintrag gilt der mitgegebene")
    func nullpunkt() {
        var r = FK3BHilfen.vorbereiteteRegie()
        #expect(r.regieNullMs == nil)
        let vorStart = FK3BHilfen.neustart(r, jetztMs: 3000)
        #expect(vorStart.regieNullMs == nil)
        _ = r.verarbeiten(.bedienung(.drehenStarten(countdownMs: 3000)), jetztMs: 2000)
        // B meldet sich neu: das geraet_da der Regie trägt jetzt den Nullpunkt.
        _ = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 500), jetztMs: 9000)
        let soll = r.regieNullMs
        #expect(soll != nil)
        let danach = FK3BHilfen.neustart(r, jetztMs: 12_000, mitNullpunkt: false)
        #expect(danach.regieNullMs == soll)
        #expect(danach.gestartet)
        #expect(danach.protokoll == r.protokoll)

        let ohneProtokoll = RegieAblauf(wiederherstellen: [], eigeneId: K.regie, name: "iPhone 16 Pro", drehId: K.dreh,
                                        vorbereiten: nil, zustandBefehl: nil, regieNullMs: 5000, jetztMs: 12_000)
        #expect(ohneProtokoll.regieNullMs == 5000)
        #expect(ohneProtokoll.gestartet)
    }

    @Test("Die Kamera erkennt eine neu gestartete Regie, meldet sich neu und führt Befehle mit alten Nummern noch einmal aus")
    func kameraErkenntNeueRegie() {
        var k = T.bereiteKamera()
        let start = k.verarbeiten(T.befehl(3, .start), jetztMs: 300)
        #expect(T.gestartet(start).count == 1)
        _ = k.verarbeiten(.eigeneKamera(.gestartet(erstesBildMs: 1000, uhrzeit: T.erstesBild)), jetztMs: 420)
        #expect(k.aufnahme != KameraAufnahme.aus)

        // Die neue Regie zählt wieder ab 1; Nummer 1 war vorher „willkommen“ mit Zeit 0.
        let frage = k.verarbeiten(T.vonRegie(1, .uhrFrage, zeitMs: 50_000), jetztMs: 50_100)
        let arten = T.gesendet(frage).map(\.art)
        #expect(arten.contains(.hallo))
        #expect(arten.contains(.uhrAntwort))
        #expect(k.willkommen == nil)
        #expect(k.nimmtAuf)

        _ = k.verarbeiten(T.vonRegie(2, T.willkommen, zeitMs: 50_150), jetztMs: 50_200)
        #expect(k.willkommen?.buchstabe == .b)
        // Nummer 3 war vorher „start“; jetzt ist es „pause“ und gilt.
        let pause = k.verarbeiten(T.befehl(3, .pause), jetztMs: 50_300)
        #expect(T.stoppt(pause))
        #expect(T.quittungen(pause) == [Quittung(zuNr: 3)])
    }

    @Test("Vertauschte oder doppelte Nachrichten derselben Regie sind kein Neustart")
    func keinNeustartBeiVertauschung() {
        var k = T.bereiteKamera()
        _ = k.verarbeiten(T.vonRegie(5, .uhrFrage, zeitMs: 5000), jetztMs: 5000)
        _ = k.verarbeiten(T.vonRegie(4, .uhrFrage, zeitMs: 4900), jetztMs: 5010)
        _ = k.verarbeiten(T.vonRegie(5, .uhrFrage, zeitMs: 5000), jetztMs: 5020)
        #expect(k.willkommen != nil)
    }

    @Test("Dreh-Ablauf: ein Aufnahme-Ende von Kamera B beendet den Dreh der Regie nicht; offene Aufnahme → Pause, nicht fertig")
    func wiederherstellenMitKameraEnde() throws {
        let plan = KleinerDreh.plan(3)
        let dreh = KleinerDreh.dreh(plan)
        var a = DrehAblauf(dreh: dreh, plan: plan, geraetId: KleinerDreh.geraet)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        let geraetB = Geraet(id: K.b, name: "iPhone 18 Pro Max", rolle: .kamera, buchstabe: .b, platz: "nah")
        let da = Ereignis.geraetDa(drehId: dreh.id, regieId: KleinerDreh.geraet, zeitMs: 0, geraet: geraetB)
        let bEnde = Ereignis(drehId: dreh.id, geraetId: K.b, zeitMs: 0, art: .aufnahmeEnde,
                             daten: [DatenSchluessel.geraetZeitMs: .ganzzahl(777_000)])
        var datei: [Ereignis] = [da]
        datei.append(contentsOf: a.ereignisse)
        datei.append(bEnde)

        var b = Wieder.wiederherstellen(dreh, plan, datei)
        let ohne = Wieder.wiederherstellen(dreh, plan, a.ereignisse)
        #expect(b.zustand == .laeuft)
        #expect(b.aufnahmeOffen)
        #expect(b.ereignisse == a.ereignisse)
        #expect(Wieder.Bild(b) == Wieder.Bild(ohne))
        _ = b.offeneAufnahmeBeenden()
        #expect(b.zustand == .pause)
        #expect(b.zustand != .fertig)
        #expect(b.aufnahmeOffen == false)
    }
}

@Suite("FK3B M1: Kamera ohne Clip-Namen sagt es")
struct KeinNameTests {
    typealias T = KopplungAblaufEinzelTests
    typealias K = Kopplung

    @Test("vorbereiten lässt sich nur mit gültigem Kürzel bauen")
    func kuerzelGeprueft() {
        let ungueltig = DrehVorbereiten(videoKuerzel: "d13", drehNummer: 1, drehId: K.dreh, videoArt: .langvideo)
        #expect(ungueltig == nil)
        let zuLang = DrehVorbereiten(videoKuerzel: "ABCD1", drehNummer: 1, drehId: K.dreh, videoArt: .langvideo)
        #expect(zuLang == nil)
        let gut = DrehVorbereiten(videoKuerzel: "D13", drehNummer: 1, drehId: K.dreh, videoArt: .langvideo)
        #expect(gut != nil)
    }

    @Test("Dreh-Nummer 100 oder ein Kürzel von einer fremden Regie: Quittung kein_name, kein Start, auch bei Wiederholung")
    func keinName() {
        let dreh100 = DrehVorbereiten(ungeprueft: "D13", drehNummer: 100, drehId: K.dreh, videoArt: .langvideo, freiTag: nil)
        let kuerzel = DrehVorbereiten(ungeprueft: "d13", drehNummer: 1, drehId: K.dreh, videoArt: .langvideo, freiTag: nil)
        for v in [dreh100, kuerzel] {
            var k = FK3BHilfen.kameraMit(v)
            let a = k.verarbeiten(T.befehl(3, .start), jetztMs: 300)
            let soll = [Quittung(zuNr: 3, fehler: Fehlerwort.keinName)]
            #expect(T.quittungen(a) == soll)
            #expect(T.gestartet(a).isEmpty)
            #expect(k.nimmtAuf == false)
            let nochmal = k.verarbeiten(T.befehl(3, .start), jetztMs: 400)
            #expect(T.quittungen(nochmal) == soll)
            #expect(T.gestartet(nochmal).isEmpty)
            let weiter = k.verarbeiten(T.befehl(4, .fortsetzen), jetztMs: 500)
            #expect(T.quittungen(weiter) == [Quittung(zuNr: 4, fehler: Fehlerwort.keinName)])
        }
    }

    @Test("Die Regie zeigt „B nimmt nicht auf: kein Name“ und wiederholt den Befehl nicht")
    func regieZeigtKeinName() {
        var r = FK3BHilfen.vorbereiteteRegie()
        _ = r.verarbeiten(.bedienung(.drehenStarten(countdownMs: 3000)), jetztMs: 2000)
        let nr = r.kamera(K.b)?.zustandFach?.nachricht.nr ?? -1
        let a = r.verarbeiten(T.vonB(7, .quittung(Quittung(zuNr: nr, fehler: Fehlerwort.keinName))), jetztMs: 2100)
        #expect(FK3BHilfen.hinweise(a) == ["B nimmt nicht auf: kein Name"])
        #expect(r.letzterFehler(K.b) == Fehlerwort.keinName)
        #expect(r.kamera(K.b)?.zustandFach == nil)
    }

    @Test("Frei drehen: die Kamera bildet FREI_<Tag>_<Gerät>_<Nr>.mov; der Tag geht als frei_tag über die Leitung")
    func freiDrehen() throws {
        let tag = Kalendertag(jahr: 2026, monat: 12, tag: 10)
        let v = DrehVorbereiten(freiTag: tag, drehId: K.dreh)
        var k = FK3BHilfen.kameraMit(v)
        let a = k.verarbeiten(T.befehl(3, .start), jetztMs: 300)
        let erwartet = try #require(FreiClipname(tag: tag, geraet: .b, nummer: 1)).text
        #expect(T.gestartet(a) == [erwartet])
        #expect(T.quittungen(a) == [Quittung(zuNr: 3)])

        let n = Nachricht(von: K.regie, nr: 2, zeitMs: 9, inhalt: .befehl(.vorbereiten(v)))
        let kopf = try n.kopfJSON()
        let text = String(decoding: kopf, as: UTF8.self)
        #expect(text.contains("frei_tag"))
        let zurueck = try Nachricht.lesen(kopf: kopf)
        #expect(zurueck == n)
    }

    @Test("Frei drehen: die Nummer zählt auch nach einem Neustart der Kamera-App weiter")
    func freiNummerWeiter() throws {
        let tag = Kalendertag(jahr: 2026, monat: 12, tag: 10)
        let v = DrehVorbereiten(freiTag: tag, drehId: K.dreh)
        let erster = try #require(FreiClipname(tag: tag, geraet: .b, nummer: 1)).text
        var k = KameraAblauf(eigeneId: K.b, regieId: K.regie, hallo: T.hallo, kennungen: .folge(0xB0), naechsteClipNummer: 1,
                             vorhandeneDateinamen: [erster], werte: K.gut())
        _ = k.verarbeiten(.zeit, jetztMs: 0)
        _ = k.verarbeiten(T.vonRegie(1, T.willkommen), jetztMs: 100)
        _ = k.verarbeiten(T.befehl(2, .vorbereiten(v)), jetztMs: 200)
        let a = k.verarbeiten(T.befehl(3, .start), jetztMs: 300)
        let zweiter = try #require(FreiClipname(tag: tag, geraet: .b, nummer: 2)).text
        #expect(T.gestartet(a) == [zweiter])
    }
}

@Suite("FK3B M11: Buchstaben und Plätze bleiben über Drehs")
struct BuchstabenBleibenTests {
    typealias T = KopplungAblaufEinzelTests
    typealias K = Kopplung

    /// Dreh 1: B meldet sich vor C. In „Bereit“ tauscht der Nutzer die Buchstaben und gibt B ein eigenes Platz-Wort.
    static func ersterDreh() -> RegieAblauf {
        var r = T.regie()
        _ = r.verarbeiten(FK3BHilfen.von(K.b, 1, .hallo(T.hallo), zeitMs: 100), jetztMs: 100)
        _ = r.verarbeiten(FK3BHilfen.von(K.c, 1, .hallo(T.hallo), zeitMs: 200), jetztMs: 200)
        return r
    }

    @Test("Tauschen und Plätze in „Bereit“: beide Geräte bekommen ein neues willkommen; nach dem Start geht es nicht mehr")
    func tauschenInBereit() {
        var r = Self.ersterDreh()
        #expect(r.buchstabe(K.b) == .b)
        #expect(r.buchstabe(K.c) == .c)
        let a = r.verarbeiten(.bedienung(.buchstabeSetzen(K.b, .c)), jetztMs: 300)
        #expect(r.buchstabe(K.b) == .c)
        #expect(r.buchstabe(K.c) == .b)
        var willkommen: [KameraBuchstabe] = []
        for id in [K.b, K.c] {
            for n in T.an(a, id) {
                if case .willkommen(let w) = n.inhalt { willkommen.append(w.buchstabe) }
            }
        }
        #expect(willkommen.count == 2)
        #expect(willkommen.contains(.b))
        #expect(willkommen.contains(.c))
        _ = r.verarbeiten(.bedienung(.platzSetzen(K.b, "weit")), jetztMs: 400)
        #expect(FK3BHilfen.platz(r, K.b) == "weit")

        _ = r.verarbeiten(.bedienung(.bereitOeffnen(KopplungSim.vorbereiten)), jetztMs: 500)
        _ = r.verarbeiten(.bedienung(.drehenStarten(countdownMs: 3000)), jetztMs: 600)
        _ = r.verarbeiten(.bedienung(.buchstabeSetzen(K.b, .b)), jetztMs: 700)
        #expect(r.buchstabe(K.b) == .c)
        #expect(r.buchstabe(K.c) == .b)
    }

    @Test("Zweiter Dreh in jeder Reihenfolge der hallo: jedes Gerät hat denselben Buchstaben und Platz; der Geräte-Ordner geht")
    func zweiterDreh() throws {
        var erster = Self.ersterDreh()
        _ = erster.verarbeiten(.bedienung(.buchstabeSetzen(K.b, .c)), jetztMs: 300)
        _ = erster.verarbeiten(.bedienung(.platzSetzen(K.b, "weit")), jetztMs: 400)
        let gedaechtnis = erster.gemerkteGeraete
        let buchstabeB = try #require(erster.buchstabe(K.b))
        let buchstabeC = try #require(erster.buchstabe(K.c))
        #expect(buchstabeB != buchstabeC)

        // Ohne Gedächtnis (Gegenprobe): wer sich zuerst meldet, wird B.
        var ohne = T.regie()
        _ = ohne.verarbeiten(FK3BHilfen.von(K.b, 1, .hallo(T.hallo), zeitMs: 100), jetztMs: 100)
        _ = ohne.verarbeiten(FK3BHilfen.von(K.c, 1, .hallo(T.hallo), zeitMs: 200), jetztMs: 200)
        #expect(ohne.buchstabe(K.b) == .b)

        let plan = KleinerDreh.plan(1)
        let dreh1 = KleinerDreh.dreh(plan, nummer: 1)
        let dreh2 = KleinerDreh.dreh(plan, nummer: 2)
        let reihenfolgen: [[Kennung]] = [[K.b, K.c], [K.c, K.b]]
        for reihenfolge in reihenfolgen {
            var r = RegieAblauf(eigeneId: K.regie, name: "iPhone 16 Pro", drehId: K.dreh, kennungen: .folge(0x0D),
                                gedaechtnis: gedaechtnis)
            var zeit = 100
            for id in reihenfolge {
                _ = r.verarbeiten(FK3BHilfen.von(id, 1, .hallo(T.hallo), zeitMs: zeit), jetztMs: zeit)
                zeit += 100
            }
            #expect(r.buchstabe(K.b) == buchstabeB)
            #expect(r.buchstabe(K.c) == buchstabeC)
            #expect(FK3BHilfen.platz(r, K.b) == "weit")

            // Übergabe: jedes Gerät hat über beide Drehs genau einen Buchstaben, der Ordner entsteht je Buchstabe.
            let v1 = try #require(DrehVorbereiten(videoKuerzel: "D13", drehNummer: 1, drehId: dreh1.id, videoArt: .langvideo))
            let v2 = try #require(DrehVorbereiten(videoKuerzel: "D13", drehNummer: 2, drehId: dreh2.id, videoArt: .langvideo))
            var clips: [Clip] = []
            let start = Zeitpunkt(millisekunden: 1_796_835_600_000)
            for (id, buchstabe) in [(K.b, buchstabeB), (K.c, buchstabeC)] {
                for (v, dreh) in [(v1, dreh1), (v2, dreh2)] {
                    let name = try #require(v.clipDateiname(geraet: buchstabe, nummer: 1))
                    clips.append(Clip(drehId: dreh.id, geraetId: id, dateiname: name, start: start, dauerMs: 60_000))
                }
            }
            let ordnerB = try GeraeteOrdner.fuer(videoKuerzel: "D13", drehs: [dreh1, dreh2], clips: clips, geraetId: K.b)
            let ordnerC = try GeraeteOrdner.fuer(videoKuerzel: "D13", drehs: [dreh1, dreh2], clips: clips, geraetId: K.c)
            #expect(ordnerB.buchstabe == buchstabeB)
            #expect(ordnerC.buchstabe == buchstabeC)
            #expect(ordnerB.clips.count == 2)
            #expect(ordnerC.clips.count == 2)
        }
    }

    @Test("Das Gedächtnis: bekanntes Gerät bekommt seinen Buchstaben, ein neues nimmt keinen reservierten")
    func gedaechtnis() throws {
        var liste = try GeraeteListe.hinzufuegen([], id: K.regie, name: "iPhone 16 Pro", rolle: .regie)
        liste = try GeraeteListe.hinzufuegen(liste, id: K.b, name: "iPhone 18 Pro Max", rolle: .kamera)
        liste = try GeraeteListe.hinzufuegen(liste, id: K.c, name: "iPhone 13 Pro Max", rolle: .kamera)
        liste = try GeraeteListe.buchstabeSetzen(liste, geraet: K.b, auf: .c)
        liste = try GeraeteListe.platzSetzen(liste, geraet: K.b, platz: "weit")
        let gedaechtnis = GeraeteListe.merken([], nach: liste)
        #expect(gedaechtnis.count == liste.count)

        let regieNeu = try GeraeteListe.hinzufuegen([], id: K.regie, name: "iPhone 16 Pro", rolle: .regie, gedaechtnis: gedaechtnis)
        let neuB = try GeraeteListe.hinzufuegen(regieNeu, id: K.b, name: "iPhone 18 Pro Max", rolle: .kamera, gedaechtnis: gedaechtnis)
        let eintragB = try #require(neuB.first { $0.id == K.b })
        #expect(eintragB.buchstabe == .c)
        #expect(eintragB.platz == "weit")

        // Ein ganz neues Gerät nimmt nicht den Buchstaben, den ein noch nicht anwesendes bekanntes Gerät für sich hat.
        let fremdesIphone = K.fremdesIphone
        var klein = try GeraeteListe.hinzufuegen([], id: K.regie, name: "iPhone 16 Pro", rolle: .regie)
        klein = try GeraeteListe.hinzufuegen(klein, id: K.b, name: "iPhone 18 Pro Max", rolle: .kamera)
        let kleinesGedaechtnis = GeraeteListe.merken([], nach: klein)
        let regieNeu2 = try GeraeteListe.hinzufuegen([], id: K.regie, name: "iPhone 16 Pro", rolle: .regie,
                                                     gedaechtnis: kleinesGedaechtnis)
        let mitNeuem = try GeraeteListe.hinzufuegen(regieNeu2, id: fremdesIphone, name: "iPhone 15", rolle: .kamera,
                                                    gedaechtnis: kleinesGedaechtnis)
        let eintragNeu = try #require(mitNeuem.first { $0.id == fremdesIphone })
        #expect(eintragNeu.buchstabe == .c)
        // B kommt danach und bekommt trotzdem seinen Buchstaben B.
        let mitB = try GeraeteListe.hinzufuegen(mitNeuem, id: K.b, name: "iPhone 18 Pro Max", rolle: .kamera,
                                                gedaechtnis: kleinesGedaechtnis)
        let spaetB = try #require(mitB.first { $0.id == K.b })
        #expect(spaetB.buchstabe == .b)

        // Das Gedächtnis wächst: Geräte früherer Drehs bleiben, solange ihr Buchstabe frei ist.
        let spaeter = GeraeteListe.merken(gedaechtnis, nach: neuB)
        let ids = Set(spaeter.map(\.id))
        #expect(ids.contains(K.c))
        #expect(ids.contains(K.b))
        let buchstaben = spaeter.map(\.buchstabe)
        #expect(Set(buchstaben).count == buchstaben.count)
    }

    @Test("Nach einem Neustart der Regie gilt der letzte Buchstabe aus dem Protokoll (auch nach dem Tauschen)")
    func neustartNachTausch() {
        var r = Self.ersterDreh()
        _ = r.verarbeiten(.bedienung(.buchstabeSetzen(K.b, .c)), jetztMs: 300)
        let neu = FK3BHilfen.neustart(r, jetztMs: 5000)
        #expect(neu.buchstabe(K.b) == .c)
        #expect(neu.buchstabe(K.c) == .b)
        #expect(neu.kameraIds == r.kameraIds)
    }
}

@Suite("FK3B G1: Lücken, die die Tests nicht sahen")
struct LuckenTests {
    typealias T = KopplungAblaufEinzelTests
    typealias K = Kopplung

    @Test("Ein hallo mit kleinerer Zeit ist ein Neustart des Geräts: vorbereiten geht noch einmal")
    func halloKleinereZeit() {
        var r = FK3BHilfen.vorbereiteteRegie()
        #expect(r.kamera(K.b)?.vorbereitet == true)
        let a = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 500), jetztMs: 5000)
        #expect(r.kamera(K.b)?.vorbereitet == false)
        #expect(r.kamera(K.b)?.vorbereitenFach != nil)
        let befehle = FK3BHilfen.befehleAnB(a)
        let vorbereiten = Befehl.vorbereiten(KopplungSim.vorbereiten)
        #expect(befehle.contains(vorbereiten))
        #expect(r.buchstabe(K.b) == .b)
        // Dasselbe hallo noch einmal ist nur eine Wiederholung: das offene vorbereiten bleibt dasselbe (gleiche nr).
        let nrVorher = r.kamera(K.b)?.vorbereitenFach?.nachricht.nr
        #expect(nrVorher != nil)
        _ = r.verarbeiten(T.vonB(1, .hallo(T.hallo), zeitMs: 500), jetztMs: 5100)
        #expect(r.kamera(K.b)?.vorbereitenFach?.nachricht.nr == nrVorher)
        #expect(r.kamera(K.b)?.halloZeitMs == 500)
    }

    @Test("Eine Fehler-Quittung räumt das Fach ab, ohne Wiederholung; nur nicht_vorbereitet probiert es noch einmal")
    func fehlerQuittung() {
        var r = FK3BHilfen.vorbereiteteRegie()
        _ = r.verarbeiten(.bedienung(.drehenStarten(countdownMs: 3000)), jetztMs: 2000)
        let nr = r.kamera(K.b)?.zustandFach?.nachricht.nr ?? -1
        #expect(nr > 0)
        let a = r.verarbeiten(T.vonB(7, .quittung(Quittung(zuNr: nr, fehler: Fehlerwort.keinName))), jetztMs: 2100)
        #expect(r.kamera(K.b)?.zustandFach == nil)
        #expect(FK3BHilfen.hinweise(a) == ["B nimmt nicht auf: kein Name"])
        #expect(r.letzterFehler(K.b) == Fehlerwort.keinName)
        // B bleibt erreichbar (Zustand jede Sekunde), und es kommt kein Dreh-Befehl mehr.
        var spaeter: [Befehl] = []
        var t = 3000
        var nummer = 100
        while t <= 30_000 {
            let x = r.verarbeiten(T.vonB(nummer, T.zustand(nimmtAuf: false)), jetztMs: t)
            spaeter.append(contentsOf: FK3BHilfen.befehleAnB(x))
            t += 1000
            nummer += 1
        }
        #expect(spaeter.isEmpty)
        #expect(r.istDa(K.b) == true)
    }

    @Test("nicht_vorbereitet: vorbereiten und der Dreh-Befehl gehen noch einmal, ohne Hinweis")
    func nichtVorbereitet() {
        var r = FK3BHilfen.vorbereiteteRegie()
        _ = r.verarbeiten(.bedienung(.drehenStarten(countdownMs: 3000)), jetztMs: 2000)
        let nr = r.kamera(K.b)?.zustandFach?.nachricht.nr ?? -1
        let a = r.verarbeiten(T.vonB(7, .quittung(Quittung(zuNr: nr, fehler: Fehlerwort.nichtVorbereitet))), jetztMs: 2100)
        #expect(FK3BHilfen.hinweise(a).isEmpty)
        #expect(r.kamera(K.b)?.vorbereitet == false)
        #expect(r.kamera(K.b)?.vorbereitenFach != nil)
        #expect(r.kamera(K.b)?.zustandFach?.befehl == Befehl.start)
        let befehle = FK3BHilfen.befehleAnB(a)
        let vorbereiten = Befehl.vorbereiten(KopplungSim.vorbereiten)
        #expect(befehle.contains(vorbereiten))
        #expect(!befehle.contains(Befehl.start))
    }

    @Test("Ein Fehler bei vorbereiten: nicht als vorbereitet merken, nicht wiederholen, melden")
    func vorbereitenFehler() {
        var r = T.regie()
        _ = r.verarbeiten(T.vonB(5, .hallo(T.hallo), zeitMs: 100_000), jetztMs: 1000)
        _ = r.verarbeiten(.bedienung(.bereitOeffnen(KopplungSim.vorbereiten)), jetztMs: 1100)
        let nr = r.kamera(K.b)?.vorbereitenFach?.nachricht.nr ?? -1
        let a = r.verarbeiten(T.vonB(6, .quittung(Quittung(zuNr: nr, fehler: Fehlerwort.keinName))), jetztMs: 1200)
        #expect(r.kamera(K.b)?.vorbereitet == false)
        #expect(r.kamera(K.b)?.vorbereitenFach == nil)
        #expect(FK3BHilfen.hinweise(a) == ["B nimmt nicht auf: kein Name"])
    }

    @Test("Ereignisse eines fremden Drehs oder eines anderen Absenders kommen nicht ins Protokoll, werden aber quittiert")
    func fremdeEreignisse() {
        var r = FK3BHilfen.vorbereiteteRegie()
        let vorher = r.protokoll.count
        let fremderDreh = Ereignis(drehId: K.k(77), geraetId: K.b, zeitMs: 0, art: .aufnahmeStart)
        let fremderAbsender = Ereignis(drehId: K.dreh, geraetId: K.c, zeitMs: 0, art: .aufnahmeStart)
        var nr = 10
        for e in [fremderDreh, fremderAbsender] {
            nr += 1
            let a = r.verarbeiten(T.vonB(nr, .ereignis(e)), jetztMs: 3000 + nr)
            let quittiert = FK3BHilfen.quittungenAnB(a).map(\.zuNr)
            #expect(quittiert == [nr])
            #expect(r.protokoll.count == vorher)
        }
        let gut = Ereignis(drehId: K.dreh, geraetId: K.b, zeitMs: 0, art: .aufnahmeStart)
        nr += 1
        let erster = r.verarbeiten(T.vonB(nr, .ereignis(gut)), jetztMs: 4000)
        #expect(FK3BHilfen.quittungenAnB(erster).map(\.zuNr) == [nr])
        #expect(r.protokoll.count == vorher + 1)
        nr += 1
        let nochmal = r.verarbeiten(T.vonB(nr, .ereignis(gut)), jetztMs: 4100)
        #expect(FK3BHilfen.quittungenAnB(nochmal).map(\.zuNr) == [nr])
        #expect(r.protokoll.count == vorher + 1)
    }

    @Test("Nach einem Neustart der Kamera-App zählt die Clip-Nummer weiter; Namen anderer Drehs, Geräte und Videos zählen nicht")
    func clipNummerNachNeustart() {
        let vorhanden = ["D13_L01_B_001.mov", "D13_L01_B_002.mov", "D13_L02_B_007.mov", "D13_L01_C_009.mov", "D14_L01_B_008.mov"]
        var k = KameraAblauf(eigeneId: K.b, regieId: K.regie, hallo: T.hallo, kennungen: .folge(0xB0), naechsteClipNummer: 1,
                             vorhandeneDateinamen: vorhanden, werte: K.gut())
        _ = k.verarbeiten(.zeit, jetztMs: 0)
        _ = k.verarbeiten(T.vonRegie(1, T.willkommen), jetztMs: 100)
        _ = k.verarbeiten(T.befehl(2, .vorbereiten(KopplungSim.vorbereiten)), jetztMs: 200)
        let a = k.verarbeiten(T.befehl(3, .start), jetztMs: 300)
        let erwartet = KopplungSim.vorbereiten.clipDateiname(geraet: .b, nummer: 3)
        #expect(erwartet != nil)
        #expect(T.gestartet(a) == [erwartet ?? ""])
    }
}

@Suite("FK3B G4: Doppeltipp, Pause-Lücke, Zuordnung")
struct LueckenG4Tests {
    typealias T = KopplungAblaufEinzelTests

    @Test("Doppeltipp: Weiter, Merken, Weiter innerhalb von 500 ms wirkt; Weiter, Weiter wird weiter verschluckt")
    func doppeltippNurNachWeiter() throws {
        let plan = KleinerDreh.plan(4)
        let t = plan.alleTeile.map { $0.id }
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        _ = try a.eingabe(.merken, zeitMs: 10_100)
        let zweites = try a.eingabe(.weiter, zeitMs: 10_300)
        #expect(KleinerDreh.arten(zweites) == [.takeEnde, .takeStart])
        #expect(a.aktuellerTeil == t[2])

        let verschluckt = try a.eingabe(.weiter, zeitMs: 10_500)
        #expect(verschluckt.isEmpty)
        #expect(a.aktuellerTeil == t[2])
    }

    @Test("Doppeltipp gilt auch nach dem Wiederherstellen: Weiter, Neustart der App, Weiter binnen 500 ms wird verschluckt")
    func doppeltippNachWiederherstellen() throws {
        let plan = KleinerDreh.plan(3)
        var a = KleinerDreh.ablauf(plan)
        try DrehBeispiele.spielen(&a, [(0, .starten), (10, .weiter)])
        var b = Wieder.wiederherstellen(a.dreh, plan, a.ereignisse)
        let verschluckt = try b.eingabe(.weiter, zeitMs: 10_300)
        #expect(verschluckt.isEmpty)
        #expect(b.ereignisse == a.ereignisse)
        // Eine andere Eingabe dazwischen löscht die Sperre, auch nach dem Wiederherstellen.
        _ = try a.eingabe(.merken, zeitMs: 10_100)
        var c = Wieder.wiederherstellen(a.dreh, plan, a.ereignisse)
        let wirkt = try c.eingabe(.weiter, zeitMs: 10_300)
        #expect(KleinerDreh.arten(wirkt) == [.takeEnde, .takeStart])
    }

    @Test("Ein Take ganz in der Pause-Lücke bekommt keinen Take; die anderen bleiben")
    func takeInDerPauseLuecke() throws {
        let plan = KleinerDreh.plan(3)
        let t = plan.alleTeile.map { $0.id }
        var a = KleinerDreh.ablauf(plan, art: .inEinemDurch)
        try DrehBeispiele.spielen(&a, [(0, .starten), (20, .pause), (40, .fortsetzen), (60, .fertig)])
        try a.vorschlaegeSetzen([
            TakeVorschlag(teilId: t[0], vonMs: 1000, bisMs: 9000, sicher: true, abdeckung: 90),
            TakeVorschlag(teilId: t[1], vonMs: 25_000, bisMs: 35_000, sicher: true, abdeckung: 80),
            TakeVorschlag(teilId: t[2], vonMs: 42_000, bisMs: 55_000, sicher: true, abdeckung: 70),
        ])
        try a.zuordnungBestaetigen(zeitMs: 70_000)
        let takes = TakeAbleitung.takes(a.mitEreignissen)
        let teile = Set(takes.map(\.teilId))
        #expect(teile.contains(t[0]))
        #expect(teile.contains(t[2]))
        #expect(!teile.contains(t[1]))
    }

    @Test("„Zuordnung geändert“: nur der geänderte Eintrag bekommt die Zeit der Änderung, die anderen behalten die der Bestätigung")
    func zuordnungBehaeltBestaetigung() throws {
        let plan = KleinerDreh.plan(2)
        let t = plan.alleTeile.map { $0.id }
        var a = KleinerDreh.ablauf(plan, art: .inEinemDurch)
        try DrehBeispiele.spielen(&a, [(0, .starten), (30, .fertig)])
        try a.vorschlaegeSetzen([
            TakeVorschlag(teilId: t[0], vonMs: 1000, bisMs: 9000, sicher: true, abdeckung: 90),
            TakeVorschlag(teilId: t[1], vonMs: 12_000, bisMs: 20_000, sicher: true, abdeckung: 80),
        ])
        try a.zuordnungBestaetigen(zeitMs: 40_000)
        try a.zuordnungAendern(nummer: 2, teilId: t[1], vonMs: 12_500, bisMs: 21_000, zeitMs: 50_000)
        let bestaetigung = try #require(a.ereignisse.first { $0.art == .zuordnungBestaetigt })
        let aenderung = try #require(a.ereignisse.first { $0.art == .zuordnungGeaendert })
        let zeiten = FK3BHilfen.takeZeiten(a)
        #expect(zeiten[t[0]] == bestaetigung.zeitMs)
        #expect(zeiten[t[1]] == aenderung.zeitMs)
        #expect(bestaetigung.zeitMs < aenderung.zeitMs)
    }
}
