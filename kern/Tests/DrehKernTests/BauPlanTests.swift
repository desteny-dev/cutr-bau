import Foundation
import Testing
@testable import DrehKern

// Bau-Plan (Auftrag S24) und das Beispiel Day 13 mit den Korrekturen K1 (Teil 5 Kamera B) und K2 (Teil 9 Ende −0,5 s).

@Suite("Bau-Plan: Dateien, Ebenen, Fingerabdruck")
struct BauPlanTests {
    typealias K = KorBau
    typealias Bau = RohBau

    /// Clips von B, C, D über den ganzen Dreh, jeder mit Vorschau „vorschau_<Original>“.
    static let clipsMitVorschau: [Clip] = Bau.ganz([Bau.b, Bau.c, Bau.d]).map { clip in
        var c = clip
        c.vorschauDateiname = "vorschau_" + clip.dateiname
        return c
    }

    static func bauen(_ r: Rohschnitt, _ dateien: Set<String>, material: [Material] = []) -> BauPlan {
        BauPlan.bauen(r, clips: clipsMitVorschau, material: material, vorhandeneDateien: dateien)
    }

    @Test("Datei je Stück: Vorschau, sonst Original, sonst „fehlt“ – Bild und Ton von D")
    func dateien() throws {
        let r = K.einTake([], clips: Self.clipsMitVorschau)
        let clipD = try #require(Self.clipsMitVorschau.last)
        #expect(clipD.dateiname == "D13_L01_D_001.mov")

        let beide = try #require(Self.bauen(r, ["vorschau_D13_L01_D_001.mov", "D13_L01_D_001.mov"]).abschnitte.first?.stuecke.first)
        #expect(beide.bild == BauDatei(quelle: .vorschau, dateiname: "vorschau_D13_L01_D_001.mov", clipId: clipD.id,
                                       vonMs: 9_700, bisMs: 20_300))
        #expect(beide.ton == beide.bild)
        #expect(beide.kamera == .d)
        #expect(beide.filmVonMs == 0)
        #expect(beide.filmBisMs == 10_600)

        let original = try #require(Self.bauen(r, ["D13_L01_D_001.mov", "vorschau_D13_L01_C_001.mov"]).abschnitte.first?.stuecke.first)
        #expect(original.bild.quelle == .original)
        #expect(original.bild.dateiname == "D13_L01_D_001.mov")

        let keine = try #require(Self.bauen(r, []).abschnitte.first?.stuecke.first)
        #expect(keine.bild == BauDatei(quelle: .fehlt, dateiname: nil, clipId: clipD.id, vonMs: 9_700, bisMs: 20_300))
    }

    @Test("Ohne Clips: Bild „fehlt“ ohne Clip, kein Ton")
    func ohneClips() throws {
        let r = K.einTake([], clips: [])
        let s = try #require(BauPlan.bauen(r, clips: [], material: [], vorhandeneDateien: []).abschnitte.first?.stuecke.first)
        #expect(s.bild == BauDatei(quelle: .fehlt, dateiname: nil, clipId: nil, vonMs: 0, bisMs: 0))
        #expect(s.ton == nil)
    }

    @Test("Kamera von Hand: das Bild kommt aus dem Clip dieser Kamera, der Ton weiter von D")
    func kameraVonHand() throws {
        let r = K.einTake([.neueKamera(.c, teil: K.teil1, am: K.spaeter(1))], clips: Self.clipsMitVorschau)
        let s = try #require(Self.bauen(r, ["D13_L01_C_001.mov", "D13_L01_D_001.mov"]).abschnitte.first?.stuecke.first)
        #expect(s.kamera == .c)
        #expect(s.bild.dateiname == "D13_L01_C_001.mov")
        #expect(s.ton?.dateiname == "D13_L01_D_001.mov")
    }

    @Test("Ebenen: erst Plan (ohne Tafel), dann Korrekturen; nichts reicht über das Ende des Stücks")
    func ebenen() throws {
        let funken = MaterialProbe.video(.bRoll, "Funken")
        let zisch = MaterialProbe.sound("Zisch")
        let teil = Bau.teil(1, dazu: [Dazu(art: .overlay, text: "Hallo"),
                                      Dazu(art: .bRoll, text: "Funken", materialId: funken.id),
                                      Dazu(art: .sound, text: "Zisch"),
                                      Dazu(art: .tafel, text: "Tafel")])
        let kritzelei = Korrektur.neueKritzelei([K.strich], stelleMs: 9_000, dauerMs: 5_000, teil: K.teil1, am: K.spaeter(1))
        let sound = Korrektur.neuerSound(material: zisch.id, stelleMs: 2_000, teil: K.teil1, am: K.spaeter(2))
        let r = K.einTake([kritzelei, sound], teil: teil, clips: Self.clipsMitVorschau, material: [funken, zisch])
        let plan = Self.bauen(r, [], material: [funken, zisch])
        let ebenen = try #require(plan.abschnitte.first?.ebenen)
        let t = K.teil1
        let erwartet: [BauEbene] = [
            BauEbene(art: .overlay, teilId: t, filmVonMs: 0, filmBisMs: 10_600, text: "Hallo"),
            BauEbene(art: .bRoll, teilId: t, filmVonMs: 0, filmBisMs: 10_600, materialId: funken.id, dateiname: "probe.mov",
                     text: "Funken"),
            BauEbene(art: .sound, teilId: t, filmVonMs: 0, filmBisMs: nil, text: "Zisch"),
            BauEbene(art: .kritzelei, teilId: t, filmVonMs: 9_000, filmBisMs: 10_600, striche: [K.strich],
                     korrekturId: kritzelei.id),
            BauEbene(art: .sound, teilId: t, filmVonMs: 2_000, filmBisMs: nil, materialId: zisch.id, dateiname: "probe.wav",
                     korrekturId: sound.id),
        ]
        #expect(ebenen == erwartet)
    }

    // MARK: Fingerabdruck

    /// Zwei Abschnitte mit je einem Teil (Takes 1–11 s und 11–21 s).
    static func zweiAbschnitte(_ k: [Korrektur]) -> BauPlan {
        let r = K.rechnen(Bau.plan([[Bau.teil(1)], [Bau.teil(2)]]),
                          [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 11_000, .gut),
                                                .take(2, 11_000, 21_000, .gut), .aufnahmeEnde(22_000)])],
                          clipsMitVorschau, k)
        return bauen(r, [])
    }

    @Test("Fingerabdruck: 16 Hex-Zeichen, gleich bei gleicher Eingabe, je Abschnitt verschieden")
    func fingerabdruck() {
        let p = Self.zweiAbschnitte([])
        #expect(p.abschnitte.count == 2)
        let zeichen = Set("0123456789abcdef")
        for a in p.abschnitte {
            #expect(a.fingerabdruck.count == 16)
            #expect(a.fingerabdruck.allSatisfy { zeichen.contains($0) })
        }
        #expect(p.abschnitte[0].fingerabdruck != p.abschnitte[1].fingerabdruck)
        #expect(Self.zweiAbschnitte([]) == p)
        #expect(BauPlan.geaenderteAbschnitte(alt: p, neu: Self.zweiAbschnitte([])).isEmpty)
    }

    @Test("Geändert: nur der Abschnitt mit der Korrektur – auch wenn spätere im Film wandern")
    func geaendert() {
        let vorher = Self.zweiAbschnitte([])
        let kamera = Self.zweiAbschnitte([.neueKamera(.c, teil: Bau.teilId(2), am: K.spaeter(1))])
        #expect(BauPlan.geaenderteAbschnitte(alt: vorher, neu: kamera) == [Bau.abschnittId(1)])

        let kuerzer = Self.zweiAbschnitte([.neuerSchnitt(anfangMs: 500, endeMs: 0, teil: Bau.teilId(1), am: K.spaeter(1))])
        #expect(kuerzer.abschnitte[1].filmVonMs == vorher.abschnitte[1].filmVonMs - 500)
        #expect(BauPlan.geaenderteAbschnitte(alt: vorher, neu: kuerzer) == [Bau.abschnittId(0)])

        let kritzelei = Self.zweiAbschnitte([.neueKritzelei([K.strich], stelleMs: 0, dauerMs: 1_000, teil: Bau.teilId(2),
                                                            am: K.spaeter(1))])
        #expect(BauPlan.geaenderteAbschnitte(alt: vorher, neu: kritzelei) == [Bau.abschnittId(1)])
    }

    @Test("Ohne alten Bau-Plan oder bei neuem Abschnitt: diese neu bauen")
    func ohneAlt() {
        let p = Self.zweiAbschnitte([])
        #expect(BauPlan.geaenderteAbschnitte(alt: nil, neu: p) == [Bau.abschnittId(0), Bau.abschnittId(1)])
        let nurEiner = BauPlan(dauerMs: p.dauerMs, abschnitte: [p.abschnitte[0]])
        #expect(BauPlan.geaenderteAbschnitte(alt: nurEiner, neu: p) == [Bau.abschnittId(1)])
        #expect(BauPlan.geaenderteAbschnitte(alt: p, neu: nurEiner).isEmpty)
    }

    @Test("FNV-1a wie bekannt; Felder getrennt („ab“+„c“ ≠ „a“+„bc“)")
    func fnv() {
        var a = Fnv()
        a.byte(UInt8(ascii: "a"))
        #expect(a.hex == "af63dc4c8601ec8c")
        var leer = Fnv()
        #expect(leer.hex == "cbf29ce484222325")
        leer.feld("")
        #expect(leer.hex != "cbf29ce484222325")
        var x = Fnv()
        x.feld("ab")
        x.feld("c")
        var y = Fnv()
        y.feld("a")
        y.feld("bc")
        #expect(x.hex != y.hex)
    }

    @Test("Bau-Plan übersteht Speichern und Lesen (snake_case)")
    func codable() throws {
        let p = Self.zweiAbschnitte([.neueKritzelei([K.strich], stelleMs: 0, dauerMs: 1_000, teil: Bau.teilId(2),
                                                    am: K.spaeter(1))])
        let daten = try Kodierung.schreiben(p)
        let text = String(decoding: daten, as: UTF8.self)
        #expect(text.contains("\"film_von_ms\""))
        #expect(text.contains("\"fingerabdruck\""))
        #expect(try Kodierung.lesen(BauPlan.self, aus: daten) == p)
    }
}

// MARK: - Beispiel Day 13

@Suite("Beispiel Day 13: Korrekturen K1 und K2")
struct SchnittBeispielTests {
    static var datei: URL {
        RohschnittBeispiel.ordner.appendingPathComponent("schnitt").appendingPathComponent("day13_drei_kameras.json")
    }

    static func dokument() throws -> SchnittDokument {
        try Kodierung.lesen(SchnittDokument.self, aus: Data(contentsOf: datei))
    }

    static func rechnen(_ korrekturen: [Korrektur]) throws -> Rohschnitt {
        var e = try RohschnittBeispiel.eingabe()
        e.korrekturen = korrekturen
        return Rohschnitt.rechnen(e)
    }

    static func bauen(_ r: Rohschnitt) throws -> BauPlan {
        BauPlan.bauen(r, clips: try RohschnittBeispiel.eingabe().clips, material: [], vorhandeneDateien: [])
    }

    static let teil5 = Kennung(text: "3b678b0a-9214-4ed8-9a76-44e09fdf283c")!
    static let teil9 = Kennung(text: "f2837e88-05c9-4cba-ad6f-c6a5874d4e74")!
    static let teil10 = Kennung(text: "feb8033c-dd62-45a9-97f0-b662fd8c5e8f")!
    static let kritzelei = Kennung(text: "5c1d7e2a-24a0-4e6b-9f3d-1a2b3c4d5e13")!
    static let k1 = Kennung(text: "5c1d7e2a-24a0-4e6b-9f3d-1a2b3c4d5e11")!
    static let k2 = Kennung(text: "5c1d7e2a-24a0-4e6b-9f3d-1a2b3c4d5e12")!

    /// Die Korrekturen des Beispiels bis einschließlich `bis` (in der Reihenfolge, in der sie angelegt wurden).
    static func bis(_ id: Kennung) throws -> [Korrektur] {
        let alle = try dokument().wirksameKorrekturen
        let ende = try #require(alle.firstIndex { $0.id == id })
        return Array(alle[...ende])
    }

    @Test("Das Schnitt-Beispiel ist gültig und liest sich unverändert zurück")
    func beispielGueltig() throws {
        let d = try Self.dokument()
        #expect(d.maengel.isEmpty, "\(d.maengel)")
        #expect(d.wirksameKorrekturen.map(\.id) == [Self.kritzelei, Self.k1, Self.k2])
        #expect(try Beispiele.kanonisch(Kodierung.schreiben(d)) == Beispiele.kanonisch(Data(contentsOf: Self.datei)))
    }

    @Test("Nur die Kritzelei: der Rohschnitt wie in S23, die Kritzelei an Teil 10")
    func basis() throws {
        let r = try Self.rechnen(Self.bis(Self.kritzelei))
        let erwartet = try Kodierung.lesen(Rohschnitt.self, aus: RohschnittBeispiel.erwartetDaten())
        var ohne = r
        for i in ohne.stuecke.indices { ohne.stuecke[i].zusatz = [] }
        #expect(ohne == erwartet)
        let teil10 = try #require(r.stuecke.first { $0.teilId == Self.teil10 })
        #expect(teil10.zusatz.map(\.korrekturId) == [Self.kritzelei])
        #expect(teil10.zusatz.first?.vonMs == 4_000)
        #expect(r.uebersprungen.isEmpty)
    }

    @Test("K1 (Teil 5 Kamera B): B gilt; weiter 3 unsicher – Teil 5 jetzt wegen der Uhr von B")
    func k1() throws {
        let basis = try Self.rechnen(Self.bis(Self.kritzelei))
        let r = try Self.rechnen(Self.bis(Self.k1))
        let vorher = try #require(basis.stuecke.first { $0.teilId == Self.teil5 })
        let s5 = try #require(r.stuecke.first { $0.teilId == Self.teil5 })
        #expect(s5.kamera.buchstabe == .b)
        #expect(s5.kamera.grund == .korrektur)
        // Nur die Kamera wechselt: Zeiten, Dauer und Zahl der „?“ bleiben (Vergleich mit vorher).
        #expect(s5.filmVonMs == vorher.filmVonMs)
        #expect(s5.filmBisMs == vorher.filmBisMs)
        #expect(r.dauerMs == basis.dauerMs)
        #expect(r.unsicher.count == basis.unsicher.count)
        // Zahlen aus dem Erzeuger-Nachbau (_lauf/s24_gen_k.mjs, „K1“), nicht von Hand.
        #expect(s5.filmVonMs == 66_400)
        #expect(s5.filmBisMs == 77_000)
        #expect(r.dauerMs == 203_450)
        #expect(r.unsicher.count == 3)
        #expect(r.unsicher.map(\.filmMs) == [66_400, 172_250, 203_450])
        let arten: [[UnsicherArt]] = r.unsicher.map { $0.gruende.map(\.art) }
        let erwartet: [[UnsicherArt]] = [[.uhr], [.uhr], [.teilFehlt]]
        #expect(arten == erwartet)
        #expect(r.uebersprungen.isEmpty)
    }

    @Test("K2 (Teil 9 Ende −0,5 s): Film 0,5 s kürzer, die Kritzelei an Teil 10 bleibt, Zoom bleibt")
    func k2() throws {
        let r1 = try Self.rechnen(Self.bis(Self.k1))
        let r = try Self.rechnen(Self.bis(Self.k2))
        #expect(r.dauerMs == r1.dauerMs - 500)
        let s9vorher = try #require(r1.stuecke.first { $0.teilId == Self.teil9 })
        let s9 = try #require(r.stuecke.first { $0.teilId == Self.teil9 })
        #expect(s9.filmVonMs == s9vorher.filmVonMs)
        #expect(s9.filmBisMs == s9vorher.filmBisMs - 500)
        #expect(s9.drehVonMs == s9vorher.drehVonMs)
        #expect(s9.drehBisMs == s9vorher.drehBisMs - 500)
        let s10 = try #require(r.stuecke.first { $0.teilId == Self.teil10 })
        #expect(s10.filmVonMs == s9.filmBisMs)
        // Zahlen aus dem Erzeuger-Nachbau (_lauf/s24_gen_k.mjs, „K1+K2“), nicht von Hand.
        #expect(r.dauerMs == 202_950)
        #expect(s9.filmBisMs == 171_750)
        #expect(s10.zusatz.map(\.korrekturId) == [Self.kritzelei])
        #expect(r.abschnitte.last?.filmVonMs == 171_750)
        #expect(r.abschnitte.last?.filmBisMs == 202_950)
        #expect(r.stuecke.map(\.zoomPromille) == r1.stuecke.map(\.zoomPromille))
        #expect(r.unsicher.count == 3)
    }

    @Test("Bau-Plan: K1 ändert Abschnitt 2, K2 Abschnitt 3; zusammen 2 und 3")
    func bauPlan() throws {
        let basis = try Self.bauen(Self.rechnen(Self.bis(Self.kritzelei)))
        let nachK1 = try Self.bauen(Self.rechnen(Self.bis(Self.k1)))
        let nachK2 = try Self.bauen(Self.rechnen(Self.bis(Self.k2)))
        let ids = basis.abschnitte.map(\.abschnittId)
        #expect(ids.count == 4)
        #expect(BauPlan.geaenderteAbschnitte(alt: basis, neu: nachK1) == [ids[1]])
        #expect(BauPlan.geaenderteAbschnitte(alt: nachK1, neu: nachK2) == [ids[2]])
        #expect(BauPlan.geaenderteAbschnitte(alt: basis, neu: nachK2) == [ids[1], ids[2]])
        #expect(nachK2.dauerMs == 202_950)
    }

    @Test("Rückgängig nimmt K2 zurück und ergibt genau den Stand nach K1")
    func rueckgaengig() throws {
        let d = try Self.dokument()
        let schritt = try #require(SchnittKorrekturen.rueckgaengig(d))
        #expect(schritt.aenderung == .korrekturZuruecknehmen(video: d.videoId, korrektur: Self.k2))
        let zurueck = try #require(schritt.anwenden(auf: .schnitt(d)).dokument?.schnitt)
        #expect(zurueck == d.ohneLetzteKorrektur())
        let r = try Self.rechnen(zurueck.wirksameKorrekturen)
        let nachK1 = try Self.rechnen(Self.bis(Self.k1))
        #expect(r == nachK1)
    }
}
