import Foundation
import Testing
@testable import DrehKern

/// Regie und Kameras über die nachgestellte Leitung (`KopplungSim`): die Fälle aus Auftrag S03.
@Suite("Kopplung im Ablauf: Regie und Kameras über eine nachgestellte Leitung")
struct KopplungAblaufSimTests {
    typealias K = Kopplung

    // MARK: Hilfen

    /// Kamera-Ereignisse einer Art im Protokoll der Regie.
    static func anzahl(_ sim: KopplungSim, _ i: Int, _ art: EreignisArt) -> Int {
        sim.beiDerRegie(i).filter { $0.art == art }.count
    }

    /// Kopplungs-Ereignisse der Regie über ein Gerät.
    static func ueber(_ sim: KopplungSim, _ id: Kennung, _ art: EreignisArt) -> [Ereignis] {
        sim.regie.protokoll.filter { $0.art == art && $0.betroffenesGeraet == id }
    }

    /// Größter Fehler von `start_dreh_ms` gegen die wahre Dreh-Zeit des ersten Bilds (nur Kameras).
    static func groessterUhrFehler(_ sim: KopplungSim) -> Double {
        var fehler = 0.0
        let clips = sim.regie.clips
        for s in sim.starts {
            guard let clipId = s.clipId, let wahr = sim.wahreDrehZeit(s),
                  let clip = clips.first(where: { $0.id == clipId }), let berechnet = clip.startDrehMs else { continue }
            fehler = max(fehler, abs(Double(berechnet) - wahr))
        }
        return fehler
    }

    // MARK: Beispiel aus dem Auftrag

    @Test("Beispiel: Leitung zu C 30 s weg, dazwischen Pause und Weiterdrehen → B 2 Clips, C 1 Clip, Abriss 30 s im Protokoll")
    func beispiel() {
        var leitung = LeitungsEinstellung()
        // Dreh-Zeit 0 = 13 000; Abriss 40 s nach dem Start für 30 s.
        leitung.abrisse = [SimAbriss(geraet: K.c, vonMs: 53_000, bisMs: 83_000)]
        let sim = KopplungSim(kameras: 2, saat: 7, leitung: leitung)
        sim.ueblicherDreh(pauseMs: 63_000, weiterMs: 73_000, endeMs: 100_000)

        sim.laufen(bisMs: 68_000)
        #expect(sim.regie.anzeige(K.c) == "C nicht erreichbar · nimmt weiter auf")
        #expect(sim.regie.anzeige(K.b) == nil)
        #expect(sim.kameras[1]?.nimmtAuf == true)

        sim.laufen(bisMs: 130_000)
        #expect(sim.nullMs == 13_000)
        let clipsB = sim.clips(0)
        let clipsC = sim.clips(1)
        #expect(clipsB.map(\.dateiname) == ["D13_L01_B_001.mov", "D13_L01_B_002.mov"])
        #expect(clipsC.map(\.dateiname) == ["D13_L01_C_001.mov"])
        #expect((clipsB + clipsC).allSatisfy { $0.startDrehMs != nil })
        // C hat nur den jetzigen Stand bekommen: einmal gestartet, nie gestoppt bis „ende“.
        #expect(sim.kameraStarts == [2, 1])
        #expect(sim.grundpruefung() == [])

        let z = KopplungsProtokoll.zusammenfassung(sim.regie.protokoll, endeMs: sim.regie.drehJetztMs)
        #expect(z.map(\.geraetId) == [K.b, K.c])
        #expect(z.first?.abrisse == 0)
        let zc = z.first { $0.geraetId == K.c }
        #expect(zc?.abrisse == 1)
        // Von der letzten Nachricht (höchstens 2 s vor dem Abriss) bis zum ersten Zustand danach (höchstens 2 s).
        #expect((29_000...34_100).contains(zc?.laengsterAbrissMs ?? 0))
        if let zc {
            let zeile = KopplungsProtokoll.zeile(zc, name: "C")
            #expect(zeile.contains("1 Abriss"))
            print("Beispiel:", zeile)
        }
        let fehler = KopplungAblaufSimTests.groessterUhrFehler(sim)
        #expect(fehler < 20)
        print("Beispiel: größter Fehler von start_dreh_ms", fehler, "ms")
    }

    // MARK: Verlust, Abriss, Neustart

    @Test("20 % Verlust in beide Richtungen: jeder Befehl wirkt genau einmal, nichts fehlt, nichts doppelt")
    func verlust() {
        var leitung = LeitungsEinstellung()
        leitung.verlust = 0.2
        let sim = KopplungSim(kameras: 2, saat: 3, leitung: leitung)
        sim.ueblicherDreh(pauseMs: 50_000, weiterMs: 60_000, endeMs: 100_000)
        sim.bedienen(30_000, .tonMarke)
        sim.laufen(bisMs: 160_000)

        #expect(sim.verloren > 0)
        #expect(sim.grundpruefung() == [])
        for (i, id) in sim.kameraIds.enumerated() {
            #expect(sim.kameraStarts[i] == 2, "\(id)")
            #expect(KopplungAblaufSimTests.anzahl(sim, i, .aufnahmeStart) == 2, "\(id)")
            #expect(sim.clips(i).count == 2, "\(id)")
            let marken = KopplungAblaufSimTests.anzahl(sim, i, .tonMarke)
            #expect(marken <= 1, "\(id)")
            // Ohne Abriss kommt die Ton-Marke genau einmal an (bei einem Abriss verfällt sie, das ist gewollt).
            if KopplungAblaufSimTests.ueber(sim, id, .geraetWeg).isEmpty { #expect(marken == 1, "\(id)") }
        }
        print("Verlust: gesendet", sim.gesendet, "verloren", sim.verloren)
    }

    @Test("Abriss genau während „ende“: B bekommt „ende“ später, liefert alles nach, nichts doppelt")
    func abrissBeiEnde() {
        var leitung = LeitungsEinstellung()
        leitung.abrisse = [SimAbriss(geraet: K.b, vonMs: 99_000, bisMs: 120_000)]
        let sim = KopplungSim(kameras: 2, saat: 11, leitung: leitung)
        sim.ueblicherDreh(endeMs: 100_000)
        sim.laufen(bisMs: 110_000)
        #expect(sim.kameras[0]?.nimmtAuf == true)
        #expect(sim.kameras[1]?.beendet == true)
        sim.laufen(bisMs: 160_000)
        #expect(sim.grundpruefung() == [])
        #expect(sim.clips(0).count == 1)
        #expect(KopplungAblaufSimTests.ueber(sim, K.b, .geraetWeg).count == 1)
    }

    @Test("App-Neustart mit derselben Kennung: Buchstabe bleibt, neuer Clip 002, „ende“ kommt an")
    func neustart() {
        let sim = KopplungSim(kameras: 2, saat: 5)
        sim.ueblicherDreh(endeMs: 100_000)
        sim.planen(30_000, .appBeenden(0))
        sim.planen(33_000, .appStarten(0, naechsteClipNummer: 2))
        sim.laufen(bisMs: 140_000)

        #expect(sim.regie.kameraIds == [K.b, K.c])
        #expect(sim.regie.buchstabe(K.b) == .b)
        #expect(sim.regie.liste.count == 3)
        #expect(sim.clips(0).map(\.dateiname) == ["D13_L01_B_002.mov"])
        #expect(sim.clips(0).allSatisfy { $0.startDrehMs != nil })
        let b = sim.kameras[0]
        #expect(b?.beendet == true)
        #expect(b?.aufnahme == .aus)
        #expect(b?.ausgang.isEmpty == true)
        #expect(KopplungAblaufSimTests.ueber(sim, K.b, .geraetDa).count == 2)
        #expect(sim.kameraStarts[0] == 2)
        // Clip 001 der abgestürzten App kommt nicht (das bringt S05); alles andere stimmt.
        #expect(sim.grundpruefung(ende: false) == [])
        #expect(KopplungAblaufSimTests.anzahl(sim, 0, .aufnahmeStart) == 2)
        #expect(sim.kameras[1]?.beendet == true)
        #expect(sim.clips(1).count == 1)
    }

    // MARK: Ausfälle

    @Test("Regie 15 min weg: die Kameras nehmen weiter auf und liefern danach alles")
    func regieFuenfzehnMinutenWeg() {
        var leitung = LeitungsEinstellung()
        leitung.abrisse = [SimAbriss(geraet: nil, vonMs: 20_000, bisMs: 920_000)]
        let sim = KopplungSim(kameras: 2, saat: 9, leitung: leitung)
        sim.ueblicherDreh(endeMs: 900_000)
        sim.kamera(880_000, K.c, .knopfStopp)

        sim.laufen(bisMs: 620_000)
        #expect(sim.kameras[0]?.nimmtAuf == true)
        #expect(sim.kameras[1]?.nimmtAuf == true)
        #expect(sim.regie.anzeige(K.b) == "B nicht erreichbar · nimmt weiter auf")

        sim.laufen(bisMs: 960_000)
        #expect(sim.grundpruefung() == [])
        for id in sim.kameraIds {
            let weg = KopplungAblaufSimTests.ueber(sim, id, .geraetWeg)
            let da = KopplungAblaufSimTests.ueber(sim, id, .geraetDa)
            #expect(weg.count == 1, "\(id)")
            #expect(da.count == 2, "\(id)")
            if let w = weg.first, let wieder = da.last { #expect(wieder.zeitMs > w.zeitMs, "\(id)") }
        }
        #expect(sim.clips(0).count == 1)
        #expect(sim.clips(1).count == 1)
    }

    @Test("Speicher voll bei B: B hört auf, C dreht weiter, die Regie kennt das Fehler-Wort")
    func speicherVoll() {
        let sim = KopplungSim(kameras: 2, saat: 4)
        sim.ueblicherDreh(pauseMs: 50_000, weiterMs: 60_000, endeMs: 100_000)
        sim.kamera(30_000, K.b, .eigeneKamera(.fehler(.speicherVoll)))
        sim.laufen(bisMs: 40_000)
        #expect(sim.kameras[0]?.nimmtAuf == false)
        #expect(sim.kameras[1]?.nimmtAuf == true)
        #expect(sim.regie.zustand(K.b)?.fehler == "speicher_voll")

        sim.laufen(bisMs: 130_000)
        #expect(sim.clips(0).count == 1)
        #expect(sim.clips(1).count == 2)
        #expect(sim.regie.letzterFehler(K.b) == "speicher_voll")
        #expect(sim.regie.letzterFehler(K.c) == nil)
        #expect(sim.grundpruefung() == [])
    }

    @Test("Live-Bild-Wechsel B → C: B geht aus, bevor C angeht; zwei Ereignisse „kamera_gewaehlt“")
    func liveWechsel() {
        let sim = KopplungSim(kameras: 2, saat: 6)
        sim.ueblicherDreh(endeMs: 100_000)
        sim.bedienen(20_000, .liveWaehlen(K.b))
        sim.bedienen(30_000, .liveWaehlen(K.c))
        sim.laufen(bisMs: 130_000)

        let ausB = sim.liveBild.first { $0.kamera == 0 && !$0.an }
        let anC = sim.liveBild.first { $0.kamera == 1 && $0.an }
        #expect(sim.liveBild.first?.kamera == 0)
        #expect(sim.liveBild.first?.an == true)
        if let ausB, let anC { #expect(ausB.zeit < anC.zeit) } else { Issue.record("Live-Bild fehlt") }
        #expect(sim.liveBild.last { $0.kamera == 0 }?.an == false)
        #expect(sim.liveBild.last { $0.kamera == 1 }?.an == true)
        let gewaehlt = sim.regie.protokoll.filter { $0.art == .kameraGewaehlt }
        #expect(gewaehlt.count == 2)
        #expect(gewaehlt.compactMap(\.betroffenesGeraet) == [K.b, K.c])
        #expect(sim.grundpruefung() == [])
    }

    @Test("Vorschau: 3 Stücke verloren, nachgefordert, Befehle haben Vorrang")
    func vorschauNachfordern() {
        let sim = KopplungSim(kameras: 2, saat: 8)
        sim.vorschauVerwerfen = 3
        sim.ueblicherDreh(endeMs: 100_000)
        sim.laufen(bisMs: 140_000)

        #expect(sim.vorschauVerwerfen == 0)
        #expect(sim.regie.vorschauText(K.b) == "Vorschau von B vollständig")
        #expect(sim.regie.vorschauText(K.c) == "Vorschau von C vollständig")
        #expect(sim.nachforderungen >= 1)
        #expect(sim.nachforderungNichtRuhig == 0)
        #expect(sim.vorschauNebenAnderem == 0)
        #expect(sim.grundpruefung() == [])
        print("Vorschau: nachgefordert", sim.nachforderungen, "mal,", sim.vorschauGespeichert, "Stücke gespeichert")
    }

    @Test("Zwei Geräte wollen dieselbe Rolle: die dritte Kamera bekommt keinen Platz und ist still")
    func dritteKamera() {
        let sim = KopplungSim(kameras: 3, saat: 2)
        sim.ueblicherDreh(endeMs: 60_000)
        sim.laufen(bisMs: 90_000)

        #expect(sim.kameras[2]?.abgewiesen == true)
        #expect(sim.kameras[2]?.willkommen == nil)
        #expect(sim.regieHinweise.contains("iPhone 15: kein Platz frei"))
        #expect(sim.regie.liste.count == 3)
        #expect(sim.regie.kameraIds == [K.b, K.c])
        #expect(sim.kameraStarts[2] == 0)
        #expect(sim.grundpruefung() == [])
    }

    // MARK: Dauer und Uhr

    @Test("Dauer-Test: 200 Läufe mit festem Zufall (Verlust, Schwankung, Doppelte, Überholer, Abrisse)")
    func dauer() {
        var z = FesterZufall(2026)
        var schlecht: [String] = []
        var nachrichten = 0
        var clips = 0
        for lauf in 0..<200 {
            var leitung = LeitungsEinstellung()
            for id in [K.b, K.c] {
                guard z.zahl() < 0.5 else { continue }
                let von = 10_000 + Int(z.zahl() * 100_000)
                leitung.abrisse.append(SimAbriss(geraet: id, vonMs: von, bisMs: von + Int(z.zahl() * 25_000)))
            }
            leitung.verlust = z.zahl() * 0.3
            leitung.schwankungMs = z.zahl() * 60
            leitung.doppelt = z.zahl() * 0.1
            leitung.vertauscht = z.zahl() * 0.1
            let sim = KopplungSim(kameras: 2, saat: UInt64(1000 + lauf), leitung: leitung)
            let pause = z.zahl() < 0.6 ? 20_000 + Int(z.zahl() * 40_000) : 0
            let weiter = pause > 0 ? pause + 3000 + Int(z.zahl() * 15_000) : 0
            sim.ueblicherDreh(pauseMs: pause, weiterMs: weiter, endeMs: 110_000)
            if z.zahl() < 0.5 { sim.bedienen(40_000, .tonMarke) }
            if z.zahl() < 0.5 {
                sim.bedienen(15_000, .liveWaehlen(K.b))
                sim.bedienen(35_000, .liveWaehlen(K.c))
            }
            sim.laufen(bisMs: 180_000)
            schlecht += sim.grundpruefung().map { "Lauf \(lauf): \($0)" }
            // Jede Kamera hat so viele Clips, wie sie gestartet hat.
            for i in sim.kameraIds.indices where sim.kameraStarts[i] != sim.clips(i).count {
                schlecht.append("Lauf \(lauf): Kamera \(i) \(sim.kameraStarts[i]) Starts, \(sim.clips(i).count) Clips")
            }
            nachrichten += sim.gesendet
            clips += sim.regie.clips.count
        }
        #expect(schlecht == [])
        print("Dauer-Test: 200 Läufe,", nachrichten, "Nachrichten,", clips, "Clips")
    }

    @Test("Uhr mit 40 ms Schwankung: start_dreh_ms der Kamera-Clips bleibt unter 20 ms Fehler")
    func uhrMitSchwankung() {
        var groesster = 0.0
        var gemeldet = 0
        for saat in 1...20 {
            var leitung = LeitungsEinstellung()
            leitung.schwankungMs = 40
            let sim = KopplungSim(kameras: 2, saat: UInt64(saat), leitung: leitung)
            sim.ueblicherDreh(pauseMs: 50_000, weiterMs: 60_000, endeMs: 100_000)
            sim.laufen(bisMs: 120_000)
            #expect(sim.grundpruefung() == [], "Saat \(saat)")
            #expect(sim.regie.clips.count == 4, "Saat \(saat)")
            groesster = max(groesster, KopplungAblaufSimTests.groessterUhrFehler(sim))
            gemeldet = max(gemeldet, sim.regie.clips.compactMap(\.uhrGenauigkeitMs).max() ?? 0)
        }
        #expect(groesster < 20)
        print("Uhr bei 40 ms Schwankung: größter Fehler", groesster, "ms, gemeldete Genauigkeit höchstens", gemeldet, "ms")
    }

    @Test("Gleiche Saat, gleicher Lauf: Protokoll und Nachrichten-Zahl sind gleich")
    func gleicheSaat() {
        func lauf() -> KopplungSim {
            var leitung = LeitungsEinstellung()
            leitung.verlust = 0.15
            leitung.doppelt = 0.05
            leitung.vertauscht = 0.05
            let sim = KopplungSim(kameras: 2, saat: 42, leitung: leitung)
            sim.ueblicherDreh(pauseMs: 40_000, weiterMs: 50_000, endeMs: 80_000)
            sim.laufen(bisMs: 110_000)
            return sim
        }
        let a = lauf()
        let b = lauf()
        #expect(a.regie.protokoll == b.regie.protokoll)
        #expect(a.regie.empfangeneClips == b.regie.empfangeneClips)
        #expect(a.gesendet == b.gesendet)
        #expect(a.verloren == b.verloren)
    }
}
