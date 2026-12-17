import Foundation
import Testing
@testable import DrehKern

@Suite("Uhren-Abgleich: Dreh-Zeit, Stelle im Clip, Gegenprobe")
struct UhrDrehTests {
    typealias K = UhrKennung

    /// Das Beispiel des Auftrags: Regie-Null bei 0, Kamera B mit Versatz 502 300 → 502 318 in zehn Minuten.
    static let uhren = DrehUhren(regieNullMs: 0, regieId: K.regie, verlaeufe: [K.b: UhrTests.beispielVerlauf()])

    /// Clip von B mit erstem Bild bei −1200 Dreh-Zeit (Geräte-Uhr 501 100), 400 s lang.
    static let clipB = uhren.clipEintragen(K.clip(K.b, 1, startMs: 501_100, dauerMs: 400_000), erstesBildMs: 501_100)

    // MARK: Dreh-Zeit und Gerät jetzt

    @Test("Beispiel: erstes Bild bei Geräte-Uhr 501 100 → start_dreh_ms −1200, Genauigkeit 5")
    func beispielClipStart() {
        #expect(Self.clipB.startDrehMs == -1200)
        #expect(Self.clipB.uhrGenauigkeitMs == 5) // 4 + 1 (11 205 ms bis zum Stützpunkt)
        #expect(Self.uhren.clipStart(geraetId: K.b, erstesBildMs: 501_100) == ZeitMitGenauigkeit(ms: -1200, genauigkeitMs: 5))
        #expect(Self.uhren.geraeteZeit(geraetId: K.b, drehMs: -1200) == 501_100)
    }

    @Test("Regie: Dreh-Zeit = Regie-Uhr − Null, Genauigkeit 0")
    func regieDrehZeit() {
        let uhren = DrehUhren(regieNullMs: 1_796_835_600_000, regieId: K.regie)
        #expect(uhren.drehMs(regieMs: 1_796_835_599_000) == -1000)
        #expect(uhren.clipStart(geraetId: K.regie, erstesBildMs: 1_796_835_601_234) == ZeitMitGenauigkeit(ms: 1234, genauigkeitMs: 0))
        #expect(uhren.geraeteZeit(geraetId: K.regie, drehMs: 1234) == 1_796_835_601_234)
        let clip = uhren.clipEintragen(K.clip(K.regie, 1, startMs: 1_796_835_598_800, dauerMs: 60_000),
                                       erstesBildMs: 1_796_835_598_800)
        #expect(clip.startDrehMs == -1200)
        #expect(clip.uhrGenauigkeitMs == 0)
    }

    @Test("Gerät jetzt: Regie 0/0, Kamera aus dem Verlauf, unbekannt = nicht gemessen; Gerät bekommt den Versatz")
    func geraetJetzt() {
        #expect(Self.uhren.stand(geraetId: K.regie, regieJetztMs: 123) == UhrStand(versatzMs: 0, genauigkeitMs: 0))
        #expect(Self.uhren.stand(geraetId: K.b, regieJetztMs: 310_000) == UhrStand(versatzMs: 502_309, genauigkeitMs: 19))
        #expect(Self.uhren.stand(geraetId: K.c, regieJetztMs: 310_000) == nil)
        #expect(Self.uhren.drehZeit(geraetId: K.c, geraetMs: 5) == nil)
        let leer = DrehUhren(regieNullMs: 0, regieId: K.regie, verlaeufe: [K.c: UhrVerlauf()])
        #expect(leer.stand(geraetId: K.c, regieJetztMs: 0) == nil)

        let b = Geraet(id: K.b, name: "Kamera B", rolle: .kamera, buchstabe: .b)
        let stand = Self.uhren.stand(geraetId: K.b, regieJetztMs: 310_000)!
        #expect(b.mitUhr(stand).uhrVersatzMs == 502_309)
        #expect(b.mitUhr(stand).uhrGenauigkeitMs == 19)
    }

    @Test("Nicht gemessenes Gerät: der Clip bleibt, wie er ist")
    func clipOhneUhr() {
        let sony = K.clip(K.sony, 1, startMs: 1_796_835_600_000, dauerMs: 60_000)
        #expect(Self.uhren.clipEintragen(sony, erstesBildMs: 1_796_835_600_000) == sony)
        #expect(sony.startDrehMs == nil)
    }

    @Test("Das erste Bild kommt aus der Angabe, clip.start (Uhrzeit) zählt nicht (FP2 M9)")
    func clipStartAusAngabe() {
        let clip = K.clip(K.b, 2, startMs: 501_100, dauerMs: 1000)
        #expect(Self.uhren.clipEintragen(clip, erstesBildMs: 512_305).startDrehMs == 10_005)
    }

    @Test("Nachtragen: spätere Messungen berechnen start_dreh_ms neu, näher an der Wahrheit")
    func nachtragenClip() {
        let uhr = SimUhr(versatz: 250_000.5, driftMillionstel: 40)
        let leitung = SimLeitung(schwankungMs: 4)
        let erstesBild = 1_000_000 // wahre Regie-Zeit des ersten Bildes, mitten in einer Lücke
        let k = Int(uhr.geraet(Double(erstesBild)).rounded(.down))
        let bisher = UhrVerlauf(UhrSim.messungen(uhr, leitung, start: 2, bisMs: 590_000))
        let vorher = DrehUhren(regieNullMs: 0, regieId: K.regie, verlaeufe: [K.b: bisher])
            .clipEintragen(K.clip(K.b, 1, startMs: k, dauerMs: 60_000), erstesBildMs: k)
        let nachher = DrehUhren(regieNullMs: 0, regieId: K.regie,
                                verlaeufe: [K.b: bisher.mit(UhrSim.messungen(uhr, leitung, start: 3, vonMs: 900_000, bisMs: 1_300_000))])
            .clipEintragen(vorher, erstesBildMs: k)
        #expect(nachher.uhrGenauigkeitMs! < vorher.uhrGenauigkeitMs!)
        let wahr = uhr.regie(Double(k))
        #expect(abs(Double(vorher.startDrehMs!) - wahr) <= Double(vorher.uhrGenauigkeitMs! + 1))
        #expect(abs(Double(nachher.startDrehMs!) - wahr) <= Double(nachher.uhrGenauigkeitMs! + 1))
        #expect(nachher.startDrehMs != vorher.startDrehMs) // ohne Lücke rund 16 ms näher (40 Millionstel × 400 s)
    }

    @Test("Clip-Felder im JSON: fehlen, wenn nicht gemessen; sonst hin und zurück gleich")
    func clipJSON() throws {
        let ohne = K.clip(K.b, 1, startMs: 0, dauerMs: 1000)
        let text = String(decoding: try Kodierung.schreiben(ohne), as: UTF8.self)
        #expect(!text.contains("start_dreh_ms"))
        #expect(!text.contains("uhr_genauigkeit_ms"))
        #expect(!text.contains("vorschau_dateiname"))
        var mit = ohne
        mit.startDrehMs = -1200
        mit.uhrGenauigkeitMs = 5
        mit.vorschauDateiname = "D13_L01_B_001_vorschau.mp4"
        let daten = try Kodierung.schreiben(mit)
        let felder = try Beispiele.woerterbuch(daten)
        #expect(felder["start_dreh_ms"] as? Int == -1200)
        #expect(felder["uhr_genauigkeit_ms"] as? Int == 5)
        #expect(try Kodierung.lesen(Clip.self, aus: daten) == mit)
    }

    @Test("Beispiel-Clips in beispiele/kopplung passen zur Rechnung")
    func beispielDateien() throws {
        let ordner = Beispiele.ordner.deletingLastPathComponent()
            .appendingPathComponent("kopplung").appendingPathComponent("clip")
        let b = try Kodierung.lesen(Clip.self, aus: Data(contentsOf: ordner.appendingPathComponent("uhr_clip_b.json")))
        let c = try Kodierung.lesen(Clip.self, aus: Data(contentsOf: ordner.appendingPathComponent("uhr_clip_c.json")))
        #expect(b.startDrehMs == Self.clipB.startDrehMs)
        #expect(b.uhrGenauigkeitMs == Self.clipB.uhrGenauigkeitMs)
        #expect(b.vorschauDateiname != nil)
        #expect(c.startDrehMs != nil && c.uhrGenauigkeitMs != nil)
        #expect(b.dauerMs == Self.clipB.dauerMs)
    }

    // MARK: Stelle im Clip

    @Test("Beispiel: Take 300 000–320 000 liegt bei B bei 301 209–321 209 (Uhren laufen 9 ms auseinander)")
    func beispielStelle() {
        let stelle = Self.uhren.stelle(vonMs: 300_000, bisMs: 320_000, clips: [Self.clipB])
        guard case .ganz(let s) = stelle else { Issue.record("nicht ganz: \(stelle)"); return }
        #expect(s.clipId == Self.clipB.id)
        #expect(s.vonImClipMs == 301_209)
        #expect(s.bisImClipMs == 321_209)
        #expect(s.vonDrehMs == 300_000 && s.bisDrehMs == 320_000)
        #expect(s.genauigkeitMs == 19) // 4 + 15 angefangene 20 s bis zum nächsten Stützpunkt
    }

    @Test("Regie-Clip mit start_dreh_ms −1200: Take 300 000–320 000 bei 301 200–321 200, Genauigkeit 0")
    func regieStelle() {
        let clip = K.clip(K.regie, 1, startMs: 0, dauerMs: 400_000, startDrehMs: -1200, genauigkeit: 0)
        let stelle = Self.uhren.stelle(vonMs: 300_000, bisMs: 320_000, clips: [clip])
        #expect(stelle == .ganz(ClipStueck(clipId: clip.id, vonDrehMs: 300_000, bisDrehMs: 320_000,
                                           vonImClipMs: 301_200, bisImClipMs: 321_200, genauigkeitMs: 0)))
    }

    @Test("Negatives start_dreh_ms: ein Take vor der Null liegt trotzdem im Clip")
    func negativerStart() {
        let stelle = Self.uhren.stelle(vonMs: -1000, bisMs: -500, clips: [Self.clipB])
        #expect(stelle.stueck?.vonImClipMs == 200)
        #expect(stelle.stueck?.bisImClipMs == 700)
        if case .ganz = stelle {} else { Issue.record("nicht ganz: \(stelle)") }
    }

    @Test("Teilweise: der Clip endet mitten im Take")
    func teilweise() {
        let stelle = Self.uhren.stelle(vonMs: 350_000, bisMs: 450_000, clips: [Self.clipB])
        guard case .teilweise(let s) = stelle else { Issue.record("nicht teilweise: \(stelle)"); return }
        #expect(s.vonImClipMs == 351_210)
        #expect(s.bisImClipMs == 400_000)
        #expect(s.vonDrehMs == 350_000)
        #expect(s.bisDrehMs == 398_788) // Clip-Ende in Dreh-Zeit
    }

    @Test("Gar nicht aufgenommen: Take nach dem Clip, leerer Bereich, kein Clip")
    func nichtAufgenommen() {
        #expect(Self.uhren.stelle(vonMs: 500_000, bisMs: 510_000, clips: [Self.clipB]) == .nichtAufgenommen)
        #expect(Self.uhren.stelle(vonMs: -90_000, bisMs: -80_000, clips: [Self.clipB]) == .nichtAufgenommen)
        #expect(Self.uhren.stelle(vonMs: 320_000, bisMs: 300_000, clips: [Self.clipB]) == .nichtAufgenommen)
        #expect(Self.uhren.stelle(vonMs: 300_000, bisMs: 320_000, clips: []) == .nichtAufgenommen)
    }

    @Test("Zwei Clips eines Geräts (Pause): Take im zweiten Clip ganz; Take über die Pause: das längere Stück")
    func zweiClips() {
        let erster = Self.clipB2(1, ersterBild: -1200, dauerMs: 100_000)
        let zweiter = Self.clipB2(2, ersterBild: 200_000, dauerMs: 200_000)
        let clips = [zweiter, erster] // Reihenfolge egal

        guard case .ganz(let s) = Self.uhren.stelle(vonMs: 300_000, bisMs: 320_000, clips: clips) else {
            Issue.record("nicht ganz"); return
        }
        #expect(s.clipId == zweiter.id)
        #expect(s.vonImClipMs == 100_003) // 3 ms Auseinanderlaufen in 100 s
        #expect(s.bisImClipMs == 120_004)

        // 90 000–210 000: im ersten Clip 91 202–100 000 (8 798 ms), im zweiten 0–10 000 → der zweite.
        guard case .teilweise(let t) = Self.uhren.stelle(vonMs: 90_000, bisMs: 210_000, clips: clips) else {
            Issue.record("nicht teilweise"); return
        }
        #expect(t.clipId == zweiter.id)
        #expect(t.vonImClipMs == 0 && t.bisImClipMs == 10_000)
        #expect(t.vonDrehMs == 200_000 && t.bisDrehMs == 210_000)

        // Take ganz im ersten Clip
        #expect(Self.uhren.stelle(vonMs: 10_000, bisMs: 20_000, clips: clips).stueck?.clipId == erster.id)
    }

    /// Clip von B, dessen erstes Bild zur Dreh-Zeit `ersterBild` liegt.
    static func clipB2(_ nummer: Int, ersterBild: Int, dauerMs: Int) -> Clip {
        let k = uhren.geraeteZeit(geraetId: K.b, drehMs: ersterBild)!
        return uhren.clipEintragen(K.clip(K.b, nummer, startMs: k, dauerMs: dauerMs), erstesBildMs: k)
    }

    @Test("Alle Geräte auf einmal: Regie, B, C ohne Clip, Sony ohne und mit start_dreh_ms")
    func alleGeraete() {
        let regie = K.clip(K.regie, 1, startMs: 0, dauerMs: 400_000, startDrehMs: -1200, genauigkeit: 0)
        let sonyOhne = K.clip(K.sony, 1, startMs: 0, dauerMs: 400_000)
        let uhren = DrehUhren(regieNullMs: 0, regieId: K.regie,
                              verlaeufe: [K.b: UhrTests.beispielVerlauf(), K.c: UhrVerlauf()])
        let stellen = uhren.stellen(vonMs: 300_000, bisMs: 320_000, clips: [regie, Self.clipB, sonyOhne])
        #expect(Set(stellen.keys) == [K.regie, K.b, K.c, K.sony])
        #expect(stellen[K.regie]?.stueck?.vonImClipMs == 301_200)
        #expect(stellen[K.b]?.stueck?.vonImClipMs == 301_209)
        #expect(stellen[K.c] == .nichtAufgenommen)
        #expect(stellen[K.sony] == .nichtAufgenommen) // ohne start_dreh_ms zählt der Clip nicht

        // Sony mit start_dreh_ms (z. B. über die Ton-Marke): einfache Rechnung, Genauigkeit vom Clip.
        let sonyMit = K.clip(K.sony, 2, startMs: 0, dauerMs: 400_000, startDrehMs: 299_000, genauigkeit: 40)
        #expect(uhren.stelle(vonMs: 300_000, bisMs: 320_000, clips: [sonyMit])
                == .ganz(ClipStueck(clipId: sonyMit.id, vonDrehMs: 300_000, bisDrehMs: 320_000,
                                    vonImClipMs: 1000, bisImClipMs: 21_000, genauigkeitMs: 40)))
    }

    @Test("Drei Kamera-Geräte nachgestellt (0, 20, 40 Millionstel): Stelle im Clip liegt in der Genauigkeit",
          arguments: [0.0, 20.0, 40.0])
    func dreiKameras(drift: Double) {
        let null = 1_796_835_600_000
        for (nummer, geraet) in [K.b, K.c, K.sony].enumerated() {
            let uhr = SimUhr(versatz: -98_765.4 + Double(nummer) * 3_333_333.3, driftMillionstel: drift - Double(nummer) * 7)
            let verlauf = UhrVerlauf(UhrSim.messungen(uhr, start: UInt64(nummer + 11),
                                                      vonMs: null - 60_000, bisMs: null + 1_500_000))
            let uhren = DrehUhren(regieNullMs: null, regieId: K.regie, verlaeufe: [geraet: verlauf])
            // Wahres erstes Bild bei Regie-Zeit null − 2 345,6; der Clip läuft 20 min.
            let kStart = Int(uhr.geraet(Double(null) - 2_345.6).rounded(.down))
            let clip = uhren.clipEintragen(K.clip(geraet, 1, startMs: kStart, dauerMs: 1_200_000), erstesBildMs: kStart)
            for von in stride(from: 0, through: 1_100_000, by: 31_337) {
                guard case .ganz(let s) = uhren.stelle(vonMs: von, bisMs: von + 20_000, clips: [clip]) else {
                    Issue.record("Take \(von) nicht ganz"); continue
                }
                // Wahr: Abstand auf der Uhr des Geräts vom ersten Bild bis zum Take.
                let wahrVon = uhr.geraet(Double(von + null)) - Double(kStart)
                let wahrBis = uhr.geraet(Double(von + 20_000 + null)) - Double(kStart)
                // +1: start_dreh_ms ist auf ganze ms gerundet.
                let grenze = Double(s.genauigkeitMs! + 1)
                #expect(abs(Double(s.vonImClipMs) - wahrVon) <= grenze, "Drift \(drift), Gerät \(nummer), Take \(von)")
                #expect(abs(Double(s.bisImClipMs) - wahrBis) <= grenze, "Drift \(drift), Gerät \(nummer), Take \(von)")
            }
        }
    }

    // MARK: Gegenprobe

    @Test("Gegenprobe über die Ton-Marke: Abweichung berechnet − gemessen je Gerät")
    func gegenprobe() {
        let regie = K.clip(K.regie, 1, startMs: 0, dauerMs: 400_000, startDrehMs: -1200, genauigkeit: 0)
        let c = K.clip(K.c, 1, startMs: 0, dauerMs: 10_000, startDrehMs: 0, genauigkeit: 3)
        let probe = Self.uhren.gegenprobe(
            tonMarkeDrehMs: 300_000,
            piepImClipMs: [Self.clipB.id: 301_215, regie.id: 301_200, c.id: 5_000],
            clips: [Self.clipB, regie, c])
        #expect(probe[K.b] == TonMarkenProbe(geraetId: K.b, clipId: Self.clipB.id, berechnetMs: 301_209,
                                             gemessenMs: 301_215, genauigkeitMs: 19))
        #expect(probe[K.b]?.abweichungMs == -6)
        #expect(probe[K.regie]?.abweichungMs == 0)
        #expect(probe[K.c] == nil) // Clip von C endet vor der Ton-Marke
    }

    @Test("Gegenprobe nachgestellt: Piep im Clip gemessen, Abweichung bleibt in der Genauigkeit")
    func gegenprobeNachgestellt() {
        let uhr = SimUhr(versatz: 7_777_777.7, driftMillionstel: 40)
        let verlauf = UhrVerlauf(UhrSim.messungen(uhr, SimLeitung(hinMs: 2, zurueckMs: 14, schwankungMs: 25), start: 21))
        let uhren = DrehUhren(regieNullMs: 0, regieId: K.regie, verlaeufe: [K.c: verlauf])
        let kStart = Int(uhr.geraet(-800.3).rounded(.down))
        let clip = uhren.clipEintragen(K.clip(K.c, 1, startMs: kStart, dauerMs: 900_000), erstesBildMs: kStart)
        let tonMarke = 654_321
        let piep = UhrRechnung.halbAuf(uhr.geraet(Double(tonMarke)) - Double(kStart))
        let probe = uhren.gegenprobe(tonMarkeDrehMs: tonMarke, piepImClipMs: [clip.id: piep], clips: [clip])[K.c]!
        #expect(abs(probe.abweichungMs) <= probe.genauigkeitMs! + 1)
    }
}
