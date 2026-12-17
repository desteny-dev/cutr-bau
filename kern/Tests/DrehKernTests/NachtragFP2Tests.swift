import Foundation
import Testing
@testable import DrehKern

/// Befunde M8, M9, M10, G6 der Prüfung FP2 (`berichte/PRUEFUNG_FP2.md`), umgesetzt mit S03.
@Suite("Prüfung FP2: Regie-Gerät, Nullpunkt der Dreh-Zeit, Leser, Kleines der Kopplung")
struct NachtragFP2Tests {
    typealias K = Kopplung

    // MARK: M8 – nur Ereignisse und Clips des Regie-Geräts

    @Test("M8: Ereignisse eines zweiten Geräts (alle doppelt, dazu ein Aufnahme-Ende mitten im Take) ändern die Takes nicht")
    func takesNurVonDerRegie() throws {
        for name in ["teil_fuer_teil", "in_einem_durch", "nachdrehen"] {
            let d = try DrehBeispiele.mitEreignissen(name)
            let g = Geraet(id: K.b, name: "B", rolle: .kamera, buchstabe: .b)
            // B schickt eine Kopie jedes Ereignisses der Regie (gleiche Zeit) und meldet „Speicher voll“ mit Aufnahme-Ende.
            var kopien: [Ereignis] = []
            for (i, e) in d.ereignisse.enumerated() {
                var kopie = e
                kopie.id = K.k(1000 + i)
                kopie.geraetId = K.b
                kopien.append(kopie)
            }
            let abbruch = Ereignis(id: K.k(999), drehId: d.dreh.id, geraetId: K.b, zeitMs: 20_000, art: .aufnahmeEnde)

            // Ohne Kopplungs-Ereignis: Regie ist der Schreiber des ersten Ereignisses.
            var ohne = d
            ohne.ereignisse += kopien + [abbruch]
            #expect(TakeAbleitung.regieGeraet(ohne) == DrehBeispiele.geraet)
            #expect(TakeAbleitung.takes(ohne) == TakeAbleitung.takes(d), "\(name)")

            // Mit Kopplung: Die Regie schreibt „Gerät da“ zuerst; Ereignisse von B stehen davor und dazwischen.
            var mit = d
            mit.ereignisse.insert(
                .geraetDa(id: K.k(51), drehId: d.dreh.id, regieId: DrehBeispiele.geraet, zeitMs: 0, geraet: g), at: 0)
            mit.ereignisse.insert(abbruch, at: 1)
            mit.ereignisse += kopien
            #expect(TakeAbleitung.regieGeraet(mit) == DrehBeispiele.geraet)
            #expect(TakeAbleitung.takes(mit) == TakeAbleitung.takes(d), "\(name)")
            #expect(TakeAbleitung.teile([mit]) == TakeAbleitung.teile([d]), "\(name)")
        }
    }

    @Test("M8: Das Regie-Gerät kommt aus dem ersten Kopplungs-Ereignis, auch wenn ein Kamera-Ereignis in der Datei davor steht")
    func regieAusKopplung() throws {
        let d = try DrehBeispiele.mitEreignissen("teil_fuer_teil")
        var mit = d
        let vorn = Ereignis(id: K.k(60), drehId: d.dreh.id, geraetId: K.b, zeitMs: 0, art: .aufnahmeStart)
        let da = Ereignis.geraetDa(id: K.k(61), drehId: d.dreh.id, regieId: DrehBeispiele.geraet, zeitMs: 0,
                                   geraet: Geraet(id: K.b, name: "B", rolle: .kamera, buchstabe: .b))
        mit.ereignisse.insert(contentsOf: [vorn, da], at: 0)
        #expect(TakeAbleitung.regieGeraet(mit) == DrehBeispiele.geraet)
        #expect(TakeAbleitung.takes(mit) == TakeAbleitung.takes(d))
        #expect(TakeAbleitung.regieGeraet(DrehMitEreignissen(dreh: d.dreh, ereignisse: [])) == nil)
    }

    @Test("M8: Clips von zwei Geräten mit derselben Nummer – der Schnitt nimmt den Clip der Regie (D), nicht B")
    func schnittNimmtRegieClip() throws {
        let ohneB = try Uebergabe.schnittliste(UebergabeBeispiel.eingabe())
        let l2 = try DrehBeispiele.dreh("teil_fuer_teil")
        // „D13_L02_B_001.mov“ steht im Namen vor „…_D_001.mov“ und hätte vorher gewonnen.
        let clipB = Clip(drehId: l2.id, geraetId: K.b, dateiname: "D13_L02_B_001.mov", start: l2.start, dauerMs: 90_000)
        let mitB = try Uebergabe.schnittliste(UebergabeBeispiel.eingabe(clips: try UebergabeBeispiel.clips() + [clipB]))
        #expect(mitB.stuecke == ohneB.stuecke)
        #expect(mitB.stuecke.allSatisfy { !$0.clip.contains("_B_") })
        #expect(mitB.clips.map(\.dateiname).contains("D13_L02_B_001.mov"))
    }

    // MARK: M9 – Nullpunkt der Dreh-Zeit

    @Test("M9: Start bei 5 s, Take 7–12 s liegt im Clip bei 2–7 s (Regie und Kamera B, Takes und Uhren gleich)")
    func startBeiFuenfSekunden() throws {
        // Ereignisse der Regie: Aufnahme-Start bei Dreh-Zeit 5 s, guter Take 7–12 s.
        let plan = KleinerDreh.plan(1)
        var a = KleinerDreh.ablauf(plan)
        _ = try a.eingabe(.starten, zeitMs: 5000)
        _ = try a.eingabe(.nochmal, zeitMs: 7000)
        _ = try a.eingabe(.weiter, zeitMs: 12_000)
        let take = try #require(TakeAbleitung.takes(DrehMitEreignissen(dreh: a.dreh, ereignisse: a.ereignisse))
            .last { $0.urteil == .gut })
        #expect(take.clipStartMs == 5000)
        #expect(take.vonMs - take.clipStartMs == 2000)
        #expect(take.bisMs - take.clipStartMs == 7000)

        // Uhren: Dreh-Zeit 0 = Regie-Uhr 4000. Erstes Bild der Regie bei Regie-Uhr 9000 → start_dreh_ms 5000.
        let u = UhrKennung.self
        let uhren = DrehUhren(regieNullMs: 4000, regieId: u.regie, verlaeufe: [u.b: UhrTests.beispielVerlauf()])
        let regieClip = uhren.clipEintragen(u.clip(u.regie, 1, startMs: 1_796_835_600_000, dauerMs: 20_000),
                                            erstesBildMs: 9000)
        #expect(regieClip.startDrehMs == 5000)
        let stueckRegie = try #require(uhren.stelle(vonMs: take.vonMs, bisMs: take.bisMs, clips: [regieClip]).stueck)
        #expect(stueckRegie.vonImClipMs == take.vonMs - take.clipStartMs)
        #expect(stueckRegie.bisImClipMs == 7000)

        // Kamera B (Uhr ~502 300 ms vor): erstes Bild ebenfalls bei Dreh-Zeit 5 s; clip.start (Uhrzeit) zählt nicht.
        let erstesB = try #require(uhren.geraeteZeit(geraetId: u.b, drehMs: 5000))
        let clipB = uhren.clipEintragen(u.clip(u.b, 1, startMs: 1_796_835_600_000, dauerMs: 20_000), erstesBildMs: erstesB)
        #expect(clipB.startDrehMs == 5000)
        let stueckB = try #require(uhren.stelle(vonMs: take.vonMs, bisMs: take.bisMs, clips: [clipB]).stueck)
        #expect(abs(stueckB.vonImClipMs - 2000) <= 1)

        // FK3A: Dieselbe Rechnung über die eine Stelle `DrehZeit` (wie Übergabe und Rohschnitt): gleiche Stücke,
        // nichts wird von den Take-Zeiten abgezogen.
        let zeit = DrehZeit(drehId: UhrKennung.dreh, ereignisse: a.ereignisse, clips: [regieClip, clipB], uhren: uhren,
                            regieId: u.regie)
        let ueberZeitRegie = try #require(zeit.stelle(geraetId: u.regie, vonMs: take.vonMs, bisMs: take.bisMs).stueck)
        let ueberZeitB = try #require(zeit.stelle(geraetId: u.b, vonMs: take.vonMs, bisMs: take.bisMs).stueck)
        #expect(ueberZeitRegie == stueckRegie)
        #expect(ueberZeitB == stueckB)
    }

    // MARK: M10 – Leser liefert alle guten Nachrichten

    @Test("M10: Ein Stück mit Zustand, kaputtem Clip und Quittung → Zustand und Quittung kommen an, der Clip steht in „kaputt“")
    func leserVerliertNichts() throws {
        let zustand = K.beispiel(.zustand)
        let quittung = K.beispiel(.quittung)
        let kaputterClip = K.rahmen(kopf: "{\"art\":\"clip\",\"daten\":{\"dateiname\":7},\"nr\":3,\"v\":1,"
            + "\"von\":\"00000000-0000-4000-8000-000000000002\",\"zeit_ms\":5}")
        var leser = NachrichtenLeser()
        let stueck = try Rahmen.schreiben(zustand) + kaputterClip + (try Rahmen.schreiben(quittung))
        #expect(try leser.lesen(stueck) == [zustand, quittung])
        #expect(leser.kaputt == ["clip"])
        #expect(leser.fehler == nil)
        #expect(leser.wartendeBytes == 0)
        // Der Leser bleibt brauchbar.
        let hallo = K.beispiel(.hallo)
        #expect(try leser.lesen(try Rahmen.schreiben(hallo)) == [hallo])
        #expect(leser.kaputt == ["clip"])
    }

    // MARK: G6 – Kleines der Kopplung

    @Test("G6: Uhren-Zeile über 40 ms nennt „Schnitt über Ton-Marke“, bis 40 ms nicht")
    func uhrenZeileTonMarke() throws {
        let z = BereitTests.zustaende()
        let vierzig = BereitTests.urteil(try BereitTests.liste(uhrB: 40, uhrC: 3), z)
        #expect(vierzig.uhren == "Uhren: auf 40 ms genau")
        let ueber = BereitTests.urteil(try BereitTests.liste(uhrB: 41, uhrC: 3), z)
        #expect(ueber.uhren == "Uhren: auf 41 ms genau · Schnitt über Ton-Marke")
        #expect(ueber.uhrenStufe == .warnung)
    }

    @Test("G6: Kaputte Uhr-Antworten (riesige Zeiten, zu lange Laufzeit) sind ungültig und bringen nichts zum Absturz")
    func kaputteUhrAntwort() {
        let riesig = [
            UhrMessung(t0: 10_000, t1: Int.max, t2: Int.max, t3: 10_009),
            UhrMessung(t0: 10_000, t1: Int.min, t2: Int.max, t3: 10_009),
            UhrMessung(t0: 10_000, t1: 0, t2: Int.max, t3: 10_009),
            UhrMessung(t0: 10_000, t1: (1 << 45) + 1, t2: (1 << 45) + 1, t3: 10_009),
        ]
        for m in riesig { #expect(!m.gueltig) }
        // Laufzeit über 10 s zählt nicht, 10 s genau noch.
        #expect(!UhrMessung(t0: 0, t1: 500, t2: 500, t3: 10_001).gueltig)
        #expect(UhrMessung(t0: 0, t1: 500, t2: 500, t3: 10_000).gueltig)
        // Ein Verlauf mit kaputten Antworten rechnet wie ohne sie.
        let gut = UhrTests.beispielVerlauf()
        let mit = gut.mit(riesig)
        #expect(mit.stuetzpunkte == gut.stuetzpunkte)
        #expect(mit.stand(regieJetztMs: 300_000) == gut.stand(regieJetztMs: 300_000))
    }

    @Test("G6: Platz ohne Leerraum am Rand; nur Leerraum → Vorgabe des Buchstabens")
    func platzGekuerzt() {
        var g = Geraet(id: K.b, name: "iPhone 18 Pro Max", rolle: .kamera, buchstabe: .b)
        g.platz = " nah \n"
        #expect(GeraeteListe.platz(g) == "nah")
        #expect(GeraeteListe.anzeigeName(g) == "B nah")
        g.platz = "  Tisch "
        #expect(GeraeteListe.anzeigeName(g) == "B Tisch")
        g.platz = "   "
        #expect(GeraeteListe.platz(g) == GeraeteListe.vorgabePlatz(.b))
    }
}
