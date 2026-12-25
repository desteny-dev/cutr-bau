import Foundation
import Testing
@testable import DrehKern

// Rohschnitt 2 (Auftrag S24): Schnitt-Dokument, Korrekturen anwenden, Hilfen für die Oberfläche, Vorschläge, Abgleich.
// Kleine erfundene Drehs aus `RohschnittHilfen.swift`: ein Take von 10 s bis 20 s ergibt 9,7 s bis 20,3 s im Dreh.

/// Bausteine für die Korrektur-Tests.
enum KorBau {
    typealias Bau = RohBau

    /// Start von Dreh 1 in `RohBau.dreh` (ms seit 1970).
    static let drehStart = 1_796_835_600_000 + 86_400_000

    /// Zeitpunkt `ms` nach dem Start von Dreh 1.
    static func am(_ ms: Int) -> Zeitpunkt { Zeitpunkt(millisekunden: drehStart + ms) }

    /// Lange nach allen Drehs, `n` Sekunden auseinander.
    static func spaeter(_ n: Int) -> Zeitpunkt { am(30 * 86_400_000 + n * 1000) }

    /// Feste Kennung einer Korrektur.
    static func id(_ n: Int) -> Kennung { Bau.kennung(3000 + n) }

    static let teil1 = Bau.teilId(1)

    static let strich = Strich(farbe: "#FF3B30", breite: 8, art: .kreis, punkte: [[100, 100], [200, 200]])

    static func rechnen(_ plan: Plan, _ drehs: [DrehMitEreignissen], _ clips: [Clip], _ k: [Korrektur],
                        material: [Material]? = nil, geraete: [Geraet] = RohBau.alle) -> Rohschnitt {
        Rohschnitt.rechnen(RohschnittEingabe(plan: plan, drehs: drehs, clips: clips, geraete: geraete,
                                             korrekturen: k, material: material))
    }

    /// Ein Teil, ein guter Take (Vorgabe 10 s bis 20 s), Clips von B, C, D über den ganzen Dreh.
    static func einTake(_ k: [Korrektur], teil: Teil = RohBau.teil(1), clips: [Clip]? = nil,
                        material: [Material]? = nil, von: Int = 10_000, bis: Int = 20_000) -> Rohschnitt {
        rechnen(Bau.plan([[teil]]),
                [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, von, bis, .gut), .aufnahmeEnde(30_000)])],
                clips ?? Bau.ganz([Bau.b, Bau.c, Bau.d]), k, material: material)
    }

    /// Teil 1 mit zwei guten Takes: Nr. 1 von 1 s bis 5 s, Nr. 2 von 6 s bis 12 s.
    static let zweiTakeDreh = Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 5_000, .gut),
                                                .take(1, 6_000, 12_000, .gut), .aufnahmeEnde(30_000)])

    static func zweiTakes(_ k: [Korrektur]) -> Rohschnitt {
        rechnen(Bau.plan([[Bau.teil(1)]]), [zweiTakeDreh], Bau.ganz([Bau.b, Bau.c, Bau.d]), k)
    }

    /// Clips von B, C, D von `start` bis `start + dauer` im Dreh.
    static func clips(start: Int, dauer: Int) -> [Clip] {
        [Bau.b, Bau.c, Bau.d].map { Bau.clip($0, start: start, dauer: dauer, genauigkeit: $0.rolle == .regie ? 0 : 8) }
    }

    static func dokument(_ k: [Korrektur], video: Kennung = RohBau.video) -> SchnittDokument {
        SchnittDokument(id: Bau.kennung(4000), videoId: video, korrekturen: k)
    }
}

// MARK: - Schnitt-Dokument

@Suite("Schnitt-Dokument: Form, Prüfung, Bearbeiten")
struct SchnittDokumentTests {
    typealias K = KorBau

    @Test("Codable: snake_case, leere Felder fehlen, Rundweg gleich")
    func codable() throws {
        let k = Korrektur.neueKamera(.c, teil: K.teil1, am: K.spaeter(1), id: K.id(1))
        let text = String(decoding: try Kodierung.schreiben(k), as: UTF8.self)
        #expect(text.contains("\"teil_id\""))
        #expect(text.contains("\"angelegt_am\""))
        #expect(!text.contains("dreh_id"))
        #expect(!text.contains("striche"))
        let alle: [Korrektur] = [
            k,
            .neuerTake(dreh: RohBau.dreh1, nummer: 2, teil: K.teil1, am: K.spaeter(2)),
            .neuerSchnitt(anfangMs: 500, endeMs: -1_000, teil: K.teil1, am: K.spaeter(3)),
            .neuerOverlayText("Neu", dazu: Dazu.kennung(teil: K.teil1, stelle: 0), teil: K.teil1, am: K.spaeter(4)),
            .neueBRoll(.hinzufuegen, material: Kennung(), dazu: nil, vonMs: 0, dauerMs: 2_000, teil: K.teil1, am: K.spaeter(5)),
            .neuerSound(material: Kennung(), stelleMs: 100, teil: K.teil1, am: K.spaeter(6)),
            .neuerEffekt("Wackler", stelleMs: 0, teil: K.teil1, am: K.spaeter(7)),
            .neuerUebergang("Blende", teil: K.teil1, am: K.spaeter(8)),
            .neueKritzelei([K.strich], stelleMs: 0, dauerMs: 1_000, teil: K.teil1, am: K.spaeter(9)),
            .neueAuslassung(dreh: RohBau.dreh1, clip: 1, vonMs: 4_000, bisMs: 5_500, quelle: .ki, zustand: .vorschlag,
                            grund: "versprecher", am: K.spaeter(10)),
            .neueTrennung(drehMs: 4_000, dreh: RohBau.dreh1, nummer: 1, teil: K.teil1, stueck: nil, am: K.spaeter(11), id: K.id(2)),
            .neuerRand(vonMs: 4_100, bisMs: 6_000, dreh: RohBau.dreh1, nummer: 1, teil: K.teil1, stueck: K.id(2), bisStueck: nil,
                       am: K.spaeter(12)),
            .neuerTon(lautstaerke: 60, stumm: true, teil: K.teil1, stueck: K.id(2), am: K.spaeter(13)),
            .neuesEntfernen(dreh: RohBau.dreh1, nummer: 1, teil: K.teil1, stueck: nil, bisStueck: K.id(2), am: K.spaeter(14)),
            .neuerUebergang("Blende", dauerMs: 500, teil: K.teil1, stueck: K.id(2), am: K.spaeter(15)),
        ]
        let d = K.dokument(alle)
        let zurueck = try Kodierung.lesen(SchnittDokument.self, aus: Kodierung.schreiben(d))
        #expect(zurueck == d)
        #expect(d.maengel.isEmpty, "\(d.maengel)")
        #expect(Set(alle.map(\.art)) == Set(KorrekturArt.allCases))
    }

    @Test("Prüfung: ±2 s in Schritten von 0,5 s, fremde Felder, Farbe, Striche, Take-Nummer")
    func pruefung() {
        func maengel(_ k: Korrektur) -> [Mangel] { K.dokument([k]).maengel }
        #expect(maengel(.neuerSchnitt(anfangMs: -2_000, endeMs: 2_000, teil: K.teil1, am: K.spaeter(1))).isEmpty)
        #expect(maengel(.neuerSchnitt(anfangMs: 0, endeMs: 2_500, teil: K.teil1, am: K.spaeter(1))).count == 1)
        #expect(maengel(.neuerSchnitt(anfangMs: 250, endeMs: 0, teil: K.teil1, am: K.spaeter(1))).count == 1)
        var fremd = Korrektur.neueKamera(.b, teil: K.teil1, am: K.spaeter(1))
        fremd.text = "zu viel"
        #expect(maengel(fremd).map(\.pfad) == ["korrekturen/\(fremd.id.text)/text"])
        let klein = Strich(farbe: "#ff3b30", breite: 8, art: .frei, punkte: [[0, 0]])
        #expect(maengel(.neueKritzelei([klein], stelleMs: 0, dauerMs: 1, teil: K.teil1, am: K.spaeter(1))).count == 1)
        let viele = Array(repeating: K.strich, count: SchnittDokument.stricheMax + 1)
        #expect(maengel(.neueKritzelei(viele, stelleMs: 0, dauerMs: 1, teil: K.teil1, am: K.spaeter(1))).count == 1)
        let punkt = Strich(farbe: "#FF3B30", breite: 8, art: .frei, punkte: [[0, 1_001]])
        #expect(maengel(.neueKritzelei([punkt], stelleMs: 0, dauerMs: 1, teil: K.teil1, am: K.spaeter(1))).count == 1)
        #expect(maengel(.neuerTake(dreh: RohBau.dreh1, nummer: 0, teil: K.teil1, am: K.spaeter(1))).count == 1)
        #expect(maengel(.neueBRoll(.tauschen, material: Kennung(), dazu: nil, vonMs: 0, dauerMs: 1, teil: K.teil1,
                                   am: K.spaeter(1))).count == 1)
    }

    @Test("Höchstens 256 KB: viele volle Kritzeleien sind zu groß")
    func groesse() {
        let voll = Strich(farbe: "#FF3B30", breite: 100, art: .frei,
                          punkte: Array(repeating: [1_000, 1_000], count: SchnittDokument.punkteMax))
        let striche = Array(repeating: voll, count: SchnittDokument.stricheMax)
        let eine = Korrektur.neueKritzelei(striche, stelleMs: 0, dauerMs: 1, teil: K.teil1, am: K.spaeter(1))
        #expect(K.dokument([eine]).maengel.isEmpty)
        let viele = (0..<6).map { i in
            Korrektur.neueKritzelei(striche, stelleMs: 0, dauerMs: 1, teil: K.teil1, am: K.spaeter(i))
        }
        let kb = SchnittDokument.maxBytes / 1024
        #expect(K.dokument(viele).maengel.map(\.text) == ["Das Schnitt-Dokument ist zu groß: höchstens \(kb) KB."])
    }

    @Test("Hinzufügen: dieselbe Kennung nur einmal; Rückgängig nimmt die zuletzt angelegte, bis nichts mehr da ist")
    func rueckgaengigBisLeer() {
        let a = Korrektur.neueKamera(.b, teil: K.teil1, am: K.spaeter(1), id: K.id(1))
        let b = Korrektur.neueKamera(.c, teil: K.teil1, am: K.spaeter(2), id: K.id(2))
        // In anderer Reihenfolge angekommen (zweites Gerät): es zählt, wann sie angelegt wurde.
        var d = SchnittDokument.neu(video: RohBau.video).mitKorrektur(b).mitKorrektur(a).mitKorrektur(a)
        #expect(d.korrekturen.count == 2)
        #expect(d.letzteKorrektur?.id == b.id)
        d = d.ohneLetzteKorrektur()
        #expect(d.wirksameKorrekturen.map(\.id) == [a.id])
        d = d.ohneLetzteKorrektur()
        #expect(d.wirksameKorrekturen.isEmpty)
        #expect(d.letzteKorrektur == nil)
        #expect(d.ohneLetzteKorrektur() == d)
        #expect(d.korrekturen.count == 2)
        #expect(d.entfernt == [b.id, a.id])
    }

    @Test("Zusammenführen: Vereinigung nach Kennung; auf einem Gerät entfernt bleibt entfernt; zweimal = einmal")
    func zusammenfuehren() {
        let a = Korrektur.neueKamera(.b, teil: K.teil1, am: K.spaeter(1), id: K.id(1))
        let b = Korrektur.neuerEffekt("Wackler", stelleMs: 0, teil: K.teil1, am: K.spaeter(2), id: K.id(2))
        let c = Korrektur.neuerUebergang("Blende", teil: K.teil1, am: K.spaeter(3), id: K.id(3))
        let iphone = K.dokument([a, b]).ohneKorrektur(a.id)
        var anderes = SchnittDokument(id: RohBau.kennung(4001), videoId: RohBau.video, hauptKamera: .b, korrekturen: [a, c])
        anderes.tonGeraet = .b
        let zusammen = iphone.zusammengefuehrt(mit: anderes)
        #expect(zusammen.id == iphone.id)
        #expect(zusammen.korrekturen.map(\.id) == [a.id, b.id, c.id])
        #expect(zusammen.wirksameKorrekturen.map(\.id) == [b.id, c.id])
        #expect(zusammen.hauptKamera == .b)
        #expect(zusammen.zusammengefuehrt(mit: anderes) == zusammen)
        // Umgekehrt: a bleibt auch dort entfernt.
        #expect(anderes.zusammengefuehrt(mit: iphone).wirksameKorrekturen.map(\.id) == [b.id, c.id])
    }

    @Test("Kennung einer Zugabe: fest, je Stelle und Teil verschieden")
    func dazuKennung() {
        let eins = Dazu.kennung(teil: K.teil1, stelle: 0)
        #expect(eins == Dazu.kennung(teil: K.teil1, stelle: 0))
        #expect(eins != Dazu.kennung(teil: K.teil1, stelle: 1))
        #expect(eins != Dazu.kennung(teil: RohBau.teilId(2), stelle: 0))
        #expect(eins != K.teil1)
        #expect(Kennung(text: eins.text) == eins)
    }
}

// MARK: - Anwenden

@Suite("Korrekturen anwenden: Kamera, Take, Schnitt")
struct KorrekturAnwendenTests {
    typealias K = KorBau
    typealias Bau = RohBau

    @Test("Kamera C von Hand: Grund Korrektur, kein „?“")
    func kamera() throws {
        let r = K.einTake([.neueKamera(.c, teil: K.teil1, am: K.spaeter(1))])
        let s = try #require(r.stuecke.first)
        #expect(s.kamera.buchstabe == .c)
        #expect(s.kamera.grund == .korrektur)
        #expect(s.kamera.geraetId == Bau.c.id)
        #expect(r.unsicher.isEmpty)
        #expect(r.uebersprungen.isEmpty)
    }

    @Test("Kamera: die neueste gilt (bei gleicher Zeit die größere Kennung)")
    func kameraNeuesteGilt() throws {
        let r = K.einTake([.neueKamera(.c, teil: K.teil1, am: K.spaeter(2)), .neueKamera(.b, teil: K.teil1, am: K.spaeter(1))])
        let s = try #require(r.stuecke.first)
        #expect(s.kamera.buchstabe == .c)
        let gleich = K.einTake([.neueKamera(.c, teil: K.teil1, am: K.spaeter(1), id: K.id(2)),
                                .neueKamera(.b, teil: K.teil1, am: K.spaeter(1), id: K.id(1))])
        let g = try #require(gleich.stuecke.first)
        #expect(g.kamera.buchstabe == .c)
    }

    @Test("Kamera ohne Bild: übersprungen, die Regel gilt weiter")
    func kameraOhneBild() throws {
        let k = Korrektur.neueKamera(.a, teil: K.teil1, am: K.spaeter(1))
        let r = K.einTake([k])
        let s = try #require(r.stuecke.first)
        #expect(s.kamera.buchstabe == .d)
        #expect(s.kamera.grund == .vorgabe)
        #expect(r.uebersprungen == [RohschnittUebersprungen(korrekturId: k.id, teilId: K.teil1, grund: .keinBild)])
    }

    @Test("Wunsch A und Kamera von Hand: kein Marker „KAMERA A“")
    func wunschAMitKorrektur() {
        let ohne = K.einTake([], teil: Bau.teil(1, wunsch: .a))
        #expect(ohne.marker.map(\.art) == [.kameraA])
        let mit = K.einTake([.neueKamera(.b, teil: K.teil1, am: K.spaeter(1))], teil: Bau.teil(1, wunsch: .a))
        #expect(mit.marker.isEmpty)
        #expect(mit.stuecke.first?.kamera.buchstabe == .b)
    }

    @Test("Take von Hand: gilt statt des letzten guten")
    func take() throws {
        let vorher = K.zweiTakes([])
        #expect(vorher.stuecke.first?.take.nummer == 2)
        let r = K.zweiTakes([.neuerTake(dreh: Bau.dreh1, nummer: 1, teil: K.teil1, am: K.spaeter(1))])
        let s = try #require(r.stuecke.first)
        #expect(s.take == RohschnittTake(drehId: Bau.dreh1, nummer: 1, vonMs: 1_000, bisMs: 5_000))
        #expect(r.unsicher.isEmpty)
    }

    @Test("Neuerer guter Take seit der Wahl: „?“ mit dem Satz")
    func neuererTake() throws {
        // Gewählt nach 5,5 s im Dreh – Take 2 endet erst bei 12 s.
        let r = K.zweiTakes([.neuerTake(dreh: Bau.dreh1, nummer: 1, teil: K.teil1, am: K.am(5_500))])
        #expect(r.stuecke.first?.take.nummer == 1)
        let u = try #require(r.unsicher.first)
        #expect(u.gruende == [RohschnittGrund(art: .neuerTake, satz: "Seit deiner Wahl gibt es einen neueren Take.")])
    }

    @Test("Take, den es nicht gibt: verwaist, der letzte gute bleibt")
    func takeVerwaist() {
        let k = Korrektur.neuerTake(dreh: Bau.dreh1, nummer: 9, teil: K.teil1, am: K.spaeter(1))
        let r = K.zweiTakes([k])
        #expect(r.stuecke.first?.take.nummer == 2)
        #expect(r.uebersprungen.map(\.grund) == [.verwaist])
    }

    @Test("Schnitt: Anfang 0,5 s später, Ende 1 s früher")
    func schnitt() throws {
        let r = K.einTake([.neuerSchnitt(anfangMs: 500, endeMs: -1_000, teil: K.teil1, am: K.spaeter(1))])
        let s = try #require(r.stuecke.first)
        #expect(s.drehVonMs == 10_200)
        #expect(s.drehBisMs == 19_300)
        #expect(r.dauerMs == 9_100)
        let neuer = K.einTake([.neuerSchnitt(anfangMs: 500, endeMs: -1_000, teil: K.teil1, am: K.spaeter(1)),
                               .neuerSchnitt(anfangMs: 0, endeMs: 0, teil: K.teil1, am: K.spaeter(2))])
        #expect(neuer.dauerMs == 10_600)
    }

    @Test("Schnitt am Clip-Rand: ein Schnitt über den Rand hinaus wird übersprungen, das Stück bleibt")
    func schnittAmRand() throws {
        // Clips von 9 s bis 20,5 s: Take mit Zugabe 9,7 s bis 20,3 s. Anfang 2 s früher läge davor.
        let clips = K.clips(start: 9_000, dauer: 11_500)
        let ohne = K.einTake([], clips: clips)
        let k = Korrektur.neuerSchnitt(anfangMs: -2_000, endeMs: 2_000, teil: K.teil1, am: K.spaeter(1))
        let r = K.einTake([k], clips: clips)
        let s = try #require(r.stuecke.first)
        #expect(s.drehVonMs == ohne.stuecke.first?.drehVonMs)
        #expect(s.drehBisMs == ohne.stuecke.first?.drehBisMs)
        #expect(r.uebersprungen == [RohschnittUebersprungen(korrekturId: k.id, teilId: K.teil1, grund: .keinBild)])
    }

    @Test("Schnitt kürzt nur: im Take mit Zugabe bleibt er gültig, sonst übersprungen (FP3 G2)")
    func schnittBleibtImTake() throws {
        let ohne = K.einTake([])
        let vorn = Rohschnitt.zugabeMs
        // Gleich viel kürzer an beiden Enden: gültig.
        let innen = K.einTake([.neuerSchnitt(anfangMs: vorn, endeMs: -vorn, teil: K.teil1, am: K.spaeter(1))])
        let si = try #require(innen.stuecke.first)
        #expect(si.drehVonMs == (ohne.stuecke.first?.drehVonMs ?? 0) + vorn)
        #expect(si.drehBisMs == (ohne.stuecke.first?.drehBisMs ?? 0) - vorn)
        #expect(innen.uebersprungen.isEmpty)
        // Nur 1 ms über das Ende hinaus: übersprungen.
        let k = Korrektur.neuerSchnitt(anfangMs: 0, endeMs: 1, teil: K.teil1, am: K.spaeter(1))
        let aussen = K.einTake([k])
        #expect(aussen.stuecke == ohne.stuecke)
        #expect(aussen.uebersprungen.map(\.korrekturId) == [k.id])
    }

    @Test("Schnitt: Prüfung-Beispiel Stück 10,0–11,5 s, Anfang +2 s, Ende −2 s: übersprungen, Stück bleibt (FP3 G2)")
    func schnittPruefungBeispiel() throws {
        let k = Korrektur.neuerSchnitt(anfangMs: 2_000, endeMs: -2_000, teil: K.teil1, am: K.spaeter(1))
        let ohne = K.einTake([], von: 10_000, bis: 11_500)
        let r = K.einTake([k], von: 10_000, bis: 11_500)
        #expect(r.stuecke == ohne.stuecke)
        #expect(r.uebersprungen == [RohschnittUebersprungen(korrekturId: k.id, teilId: K.teil1, grund: .keinBild)])
    }

    @Test("Schnitt: ein Stück wird höchstens 0,5 s kurz")
    func schnittMindestens() throws {
        let ohne = K.einTake([], von: 10_000, bis: 13_000)
        let basis = try #require(ohne.stuecke.first)
        let k = Korrektur.neuerSchnitt(anfangMs: 1_000, endeMs: -1_000, teil: K.teil1, am: K.spaeter(1))
        let s = try #require(K.einTake([k], von: 10_000, bis: 13_000).stuecke.first)
        #expect(s.drehVonMs == basis.drehVonMs + 1_000)
        #expect(s.drehBisMs == basis.drehBisMs - 1_000)
        // Würde die Länge unter das Mindeste fallen, zählt das Mindeste (so lange es im Take mit Zugabe bleibt).
        let haelfte = basis.dauerMs / 2
        let zusammen = Korrektur.neuerSchnitt(anfangMs: haelfte, endeMs: -haelfte, teil: K.teil1, am: K.spaeter(2))
        let kurz = K.einTake([zusammen], von: 10_000, bis: 13_000)
        let sk = try #require(kurz.stuecke.first)
        #expect(sk.dauerMs == Rohschnitt.mindestStueckMs)
        #expect(sk.drehVonMs == basis.drehVonMs + haelfte)
        #expect(kurz.uebersprungen.isEmpty)
    }

    @Test("Teil fehlt im Plan oder hat kein Stück: alle seine Korrekturen verwaist, in der Reihenfolge des Anlegens")
    func verwaist() {
        let fremd = Korrektur.neueKamera(.b, teil: Bau.teilId(99), am: K.spaeter(3))
        let kamera = Korrektur.neueKamera(.b, teil: Bau.teilId(2), am: K.spaeter(1))
        let sound = Korrektur.neuerSound(material: Kennung(), stelleMs: 0, teil: Bau.teilId(2), am: K.spaeter(2))
        let r = K.rechnen(Bau.plan([[Bau.teil(1), Bau.teil(2)]]),
                          [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 10_000, 20_000, .gut), .aufnahmeEnde(30_000)])],
                          Bau.ganz([Bau.b, Bau.c, Bau.d]), [fremd, sound, kamera])
        #expect(r.stuecke.count == 1)
        #expect(r.uebersprungen.map(\.korrekturId) == [kamera.id, sound.id, fremd.id])
        #expect(Set(r.uebersprungen.map(\.grund)) == [.verwaist])
    }
}

@Suite("Korrekturen anwenden: Zugaben, Marker, Material")
struct KorrekturZugabenTests {
    typealias K = KorBau
    typealias Bau = RohBau

    @Test("Overlay-Text: die neueste je Zugabe; Tafel oder unbekannte Zugabe: verwaist")
    func overlay() throws {
        let teil = Bau.teil(1, dazu: [Dazu(art: .tafel, text: "Tafel"), Dazu(art: .overlay, text: "Alt")])
        let zugabe = Dazu.kennung(teil: K.teil1, stelle: 1)
        let tafel = Korrektur.neuerOverlayText("Nein", dazu: Dazu.kennung(teil: K.teil1, stelle: 0), teil: K.teil1,
                                               am: K.spaeter(3))
        let fehlt = Korrektur.neuerOverlayText("Nein", dazu: Dazu.kennung(teil: K.teil1, stelle: 5), teil: K.teil1,
                                               am: K.spaeter(4))
        let r = K.einTake([.neuerOverlayText("Neu", dazu: zugabe, teil: K.teil1, am: K.spaeter(1)),
                           .neuerOverlayText("Neuer", dazu: zugabe, teil: K.teil1, am: K.spaeter(2)), tafel, fehlt],
                          teil: teil)
        let s = try #require(r.stuecke.first)
        #expect(s.dazu == [Dazu(art: .overlay, text: "Neuer")])
        #expect(r.uebersprungen.map(\.korrekturId) == [tafel.id, fehlt.id])
    }

    @Test("B-Roll: tauschen ersetzt die aus dem Plan, entfernen nimmt die getauschte weg, hinzufügen kommt dazu")
    func bRoll() throws {
        let funken = MaterialProbe.video(.bRoll, "Funken")
        let eisen = MaterialProbe.video(.bRoll, "Eisen")
        let teil = Bau.teil(1, dazu: [Dazu(art: .bRoll, text: "Funken", materialId: funken.id)])
        let tausch = Korrektur.neueBRoll(.tauschen, material: eisen.id, dazu: Dazu.kennung(teil: K.teil1, stelle: 0),
                                         vonMs: 0, dauerMs: 2_000, teil: K.teil1, am: K.spaeter(1))
        let r1 = K.einTake([tausch], teil: teil, material: [funken, eisen])
        let s1 = try #require(r1.stuecke.first)
        #expect(s1.dazu.isEmpty)
        #expect(s1.zusatz == [RohschnittZusatz(art: .bRoll, korrekturId: tausch.id, materialId: eisen.id, vonMs: 0,
                                               dauerMs: 2_000)])
        let weg = Korrektur.neueBRoll(.entfernen, material: nil, dazu: tausch.id, vonMs: 0, dauerMs: 2_000,
                                      teil: K.teil1, am: K.spaeter(2))
        let dazu = Korrektur.neueBRoll(.hinzufuegen, material: funken.id, dazu: nil, vonMs: 3_000, dauerMs: 1_000,
                                       teil: K.teil1, am: K.spaeter(3))
        let r2 = K.einTake([tausch, weg, dazu], teil: teil, material: [funken, eisen])
        let s2 = try #require(r2.stuecke.first)
        #expect(s2.dazu.isEmpty)
        #expect(s2.zusatz.map(\.korrekturId) == [dazu.id])
        #expect(r2.uebersprungen.isEmpty)
        // Ein zweites Entfernen hat kein Ziel mehr.
        let nochmal = Korrektur.neueBRoll(.entfernen, material: nil, dazu: tausch.id, vonMs: 0, dauerMs: 1,
                                          teil: K.teil1, am: K.spaeter(4))
        #expect(K.einTake([tausch, weg, nochmal], teil: teil).uebersprungen.map(\.korrekturId) == [nochmal.id])
    }

    @Test("B-Roll, Sounds, Kritzeleien sammeln sich in der Reihenfolge des Anlegens")
    func sammeln() throws {
        let zisch = MaterialProbe.sound("Zisch")
        let klong = MaterialProbe.sound("Klong")
        let a = Korrektur.neuerSound(material: zisch.id, stelleMs: 1_000, teil: K.teil1, am: K.spaeter(1))
        let b = Korrektur.neueKritzelei([K.strich], stelleMs: 2_000, dauerMs: 3_000, teil: K.teil1, am: K.spaeter(2))
        let c = Korrektur.neuerSound(material: klong.id, stelleMs: 4_000, teil: K.teil1, am: K.spaeter(3))
        let d = Korrektur.neuerSound(material: zisch.id, stelleMs: 5_000, teil: K.teil1, am: K.spaeter(4))
        let r = K.einTake([d, c, b, a], material: [zisch, klong])
        let s = try #require(r.stuecke.first)
        #expect(s.zusatz.map(\.korrekturId) == [a.id, b.id, c.id, d.id])
        #expect(s.zusatz.map(\.art) == [.sound, .kritzelei, .sound, .sound])
        #expect(s.zusatz[1] == RohschnittZusatz(art: .kritzelei, korrekturId: b.id, vonMs: 2_000, dauerMs: 3_000,
                                                striche: [K.strich]))
    }

    @Test("Material fehlt oder liegt im Papierkorb: verwaist; ohne Material-Liste wird nicht geprüft")
    func materialFehlt() {
        var alt = MaterialProbe.sound("Alt")
        alt.geloeschtAm = Zeitpunkt(millisekunden: 1)
        let fehlt = Korrektur.neuerSound(material: Kennung(), stelleMs: 0, teil: K.teil1, am: K.spaeter(1))
        let papierkorb = Korrektur.neuerSound(material: alt.id, stelleMs: 0, teil: K.teil1, am: K.spaeter(2))
        let r = K.einTake([fehlt, papierkorb], material: [alt])
        #expect(r.uebersprungen.map(\.korrekturId) == [fehlt.id, papierkorb.id])
        #expect(r.stuecke.first?.zusatz.isEmpty == true)
        #expect(K.einTake([fehlt, papierkorb]).stuecke.first?.zusatz.count == 2)
    }

    @Test("Übergang am Anfang, Effekte an ihrer Stelle (höchstens am Ende des Stücks)")
    func marker() {
        let r = K.einTake([.neuerEffekt("Zoom-Ruck", stelleMs: 99_000, teil: K.teil1, am: K.spaeter(1)),
                           .neuerUebergang("Blende", teil: K.teil1, am: K.spaeter(2)),
                           .neuerEffekt("Wackler", stelleMs: 2_000, teil: K.teil1, am: K.spaeter(3))])
        #expect(r.marker.map(\.art) == [.uebergang, .effekt, .effekt])
        #expect(r.marker.map(\.text) == ["Blende", "Wackler", "Zoom-Ruck"])
        #expect(r.marker.map(\.filmMs) == [0, 2_000, 10_600])
    }

    @Test("Korrekturen ändern nichts am Rohschnitt ohne Korrekturen (S23 bleibt)")
    func ohneKorrekturenWieVorher() {
        let r = K.einTake([])
        #expect(r == RohBau.einTake())
        #expect(r.uebersprungen.isEmpty)
        #expect(r.stuecke.allSatisfy { $0.zusatz.isEmpty })
    }
}

// MARK: - Hilfen für die Oberfläche

@Suite("Korrigieren: Klartext, Kameras, Takes, nächster Rand, Schritte")
struct KorrigierenHilfenTests {
    typealias K = KorBau
    typealias Bau = RohBau

    @Test("Klartext je Art")
    func klartext() {
        let funken = MaterialProbe.video(.bRoll, "Funken")
        let zisch = MaterialProbe.sound("Zisch")
        func t(_ k: Korrektur) -> String { SchnittKorrekturen.klartext(k, material: [funken, zisch]) }
        let am = K.spaeter(1)
        #expect(t(.neueKamera(.c, teil: K.teil1, am: am)) == "Kamera C")
        #expect(t(.neuerTake(dreh: Bau.dreh1, nummer: 3, teil: K.teil1, am: am)) == "Take 3")
        #expect(t(.neuerSchnitt(anfangMs: 1_000, endeMs: -500, teil: K.teil1, am: am)) == "Anfang 1 s später, Ende 0,5 s früher")
        #expect(t(.neuerSchnitt(anfangMs: 0, endeMs: 1_500, teil: K.teil1, am: am)) == "Ende 1,5 s später")
        #expect(t(.neuerSchnitt(anfangMs: 0, endeMs: 0, teil: K.teil1, am: am)) == "Schnitt wie vorher")
        #expect(t(.neuerOverlayText("Hallo", dazu: Kennung(), teil: K.teil1, am: am)) == "Overlay: „Hallo“")
        #expect(t(.neueBRoll(.hinzufuegen, material: funken.id, dazu: nil, vonMs: 0, dauerMs: 1, teil: K.teil1, am: am)) == "B-Roll: Funken")
        #expect(t(.neueBRoll(.hinzufuegen, material: Kennung(), dazu: nil, vonMs: 0, dauerMs: 1, teil: K.teil1, am: am)) == "B-Roll")
        #expect(t(.neueBRoll(.entfernen, material: nil, dazu: Kennung(), vonMs: 0, dauerMs: 1, teil: K.teil1, am: am)) == "B-Roll entfernt")
        #expect(t(.neuerSound(material: zisch.id, stelleMs: 0, teil: K.teil1, am: am)) == "Sound: Zisch")
        #expect(t(.neuerEffekt("Wackler", stelleMs: 0, teil: K.teil1, am: am)) == "Effekt: Wackler")
        #expect(t(.neuerUebergang("Blende", teil: K.teil1, am: am)) == "Übergang: Blende")
        #expect(t(.neueKritzelei([K.strich], stelleMs: 0, dauerMs: 1, teil: K.teil1, am: am)) == "Kritzelei")
    }

    @Test("Zeilen eines Teils: ältere derselben Art gelten nicht mehr; zurückgenommene fehlen")
    func zeilen() {
        let x = Kennung()
        let y = Kennung()
        let liste: [Korrektur] = [
            .neueKamera(.b, teil: K.teil1, am: K.spaeter(1), id: K.id(1)),
            .neueKamera(.c, teil: K.teil1, am: K.spaeter(2), id: K.id(2)),
            .neuerSound(material: Kennung(), stelleMs: 0, teil: K.teil1, am: K.spaeter(3)),
            .neuerOverlayText("A", dazu: x, teil: K.teil1, am: K.spaeter(4)),
            .neuerOverlayText("B", dazu: x, teil: K.teil1, am: K.spaeter(5)),
            .neuerOverlayText("C", dazu: y, teil: K.teil1, am: K.spaeter(6)),
            .neueKamera(.d, teil: Bau.teilId(2), am: K.spaeter(7)),
        ]
        let d = K.dokument(liste)
        let z = SchnittKorrekturen.zeilen(teil: K.teil1, in: d)
        #expect(z.map(\.gilt) == [false, true, true, false, true, true])
        #expect(z.first?.text == "Kamera B")
        let ohne = SchnittKorrekturen.zeilen(teil: K.teil1, in: d.ohneKorrektur(K.id(2)))
        #expect(ohne.count == 5)
        #expect(ohne.first?.gilt == true)
    }

    @Test("Kameras zur Wahl: nur vorhandene Geräte, „hat Bild“, gewählt")
    func kameras() throws {
        let s = try #require(K.einTake([]).stuecke.first)
        let alle = SchnittKorrekturen.kameras(stueck: s, geraete: Bau.alle)
        let erwartet: [KameraWahl] = [KameraWahl(buchstabe: .a, hatBild: false, gewaehlt: false),
                                      KameraWahl(buchstabe: .b, hatBild: true, gewaehlt: false),
                                      KameraWahl(buchstabe: .c, hatBild: true, gewaehlt: false),
                                      KameraWahl(buchstabe: .d, hatBild: true, gewaehlt: true)]
        #expect(alle == erwartet)
        #expect(SchnittKorrekturen.kameras(stueck: s, geraete: [Bau.d, Bau.b]).map(\.buchstabe) == [.b, .d])
    }

    @Test("Takes eines Teils: alle, der im Rohschnitt ist gewählt")
    func takes() {
        let r = K.zweiTakes([])
        let liste = SchnittKorrekturen.takes(teil: K.teil1, drehs: [K.zweiTakeDreh], rohschnitt: r)
        #expect(liste.map(\.nummer) == [1, 2])
        #expect(liste.map(\.dauerMs) == [4_000, 6_000])
        #expect(liste.map(\.gewaehlt) == [false, true])
        #expect(liste.map(\.urteil) == [.gut, .gut])
    }

    @Test("Nächster Rand: „Ende von Teil 1“; genau in der Mitte der Anfang; außerhalb das erste/letzte Stück")
    func naechsterRand() throws {
        let plan = Bau.plan([[Bau.teil(1), Bau.teil(2)]])
        let r = Bau.reihe([Bau.teil(1), Bau.teil(2)])
        #expect(r.stuecke.map(\.filmBisMs) == [10_600, 21_200])
        func rand(_ ms: Int) throws -> Rand { try #require(SchnittKorrekturen.naechsterRand(filmMs: ms, rohschnitt: r, plan: plan)) }
        let a = try rand(1_000)
        #expect(a == Rand(teilId: Bau.teilId(1), seite: .anfang, filmMs: 0, text: "Anfang von Teil 1"))
        let b = try rand(9_000)
        #expect(b == Rand(teilId: Bau.teilId(1), seite: .ende, filmMs: 10_600, text: "Ende von Teil 1"))
        let mitte = try rand(5_300)
        #expect(mitte.seite == .anfang)
        let zwei = try rand(12_000)
        #expect(zwei.text == "Anfang von Teil 2")
        let danach = try rand(30_000)
        #expect(danach.text == "Ende von Teil 2")
        #expect(danach.filmMs == 21_200)
        let davor = try rand(-5)
        #expect(davor.text == "Anfang von Teil 1")
        let leer = Rohschnitt(dauerMs: 0, abschnitte: [], stuecke: [], unsicher: [], marker: [])
        #expect(SchnittKorrekturen.naechsterRand(filmMs: 0, rohschnitt: leer, plan: plan) == nil)
    }

    @Test("Schritt: ohne Dokument anlegen, sonst hinzufügen; Rückgängig nimmt die letzte zurück")
    func schritte() throws {
        let k = Korrektur.neueKamera(.c, teil: K.teil1, am: K.spaeter(1))
        let neu = SchnittKorrekturen.schritt(k, video: Bau.video, vorhanden: nil, neueKennung: Bau.kennung(4000))
        #expect(neu.aenderung == .schnittAnlegen(K.dokument([k])))
        #expect(neu.adresse == .schnitt(video: Bau.video))
        let dazu = SchnittKorrekturen.schritt(k, video: Bau.video, vorhanden: K.dokument([]))
        #expect(dazu.aenderung == .korrekturHinzufuegen(video: Bau.video, korrektur: k))
        #expect(SchnittKorrekturen.rueckgaengig(K.dokument([])) == nil)
        let zurueck = try #require(SchnittKorrekturen.rueckgaengig(K.dokument([k])))
        #expect(zurueck.aenderung == .korrekturZuruecknehmen(video: Bau.video, korrektur: k.id))
    }

    @Test("Anwenden: hinzufügen, zurücknehmen, anlegen mit anderer Kennung führt zusammen, ohne Dokument geht nicht")
    func anwenden() {
        let a = Korrektur.neueKamera(.c, teil: K.teil1, am: K.spaeter(1), id: K.id(1))
        let b = Korrektur.neuerUebergang("Blende", teil: K.teil1, am: K.spaeter(2), id: K.id(2))
        let da = K.dokument([a])
        #expect(Schritt(.korrekturHinzufuegen(video: Bau.video, korrektur: b)).anwenden(auf: .schnitt(da))
            == .neu(.schnitt(da.mitKorrektur(b))))
        #expect(Schritt(.korrekturZuruecknehmen(video: Bau.video, korrektur: a.id)).anwenden(auf: .schnitt(da))
            == .neu(.schnitt(da.ohneKorrektur(a.id))))
        #expect(Schritt(.korrekturHinzufuegen(video: Bau.video, korrektur: b)).anwenden(auf: nil)
            == .gehtNichtMehr(.dokumentFehlt))
        let anderes = SchnittDokument(id: Bau.kennung(4001), videoId: Bau.video, korrekturen: [b])
        #expect(Schritt(.schnittAnlegen(anderes)).anwenden(auf: .schnitt(da)) == .neu(.schnitt(da.zusammengefuehrt(mit: anderes))))
        #expect(Schritt(.schnittAnlegen(da)).anwenden(auf: .schnitt(da)) == .neu(.schnitt(da)))
        #expect(Schritt(.schnittAnlegen(da)).anwenden(auf: nil) == .neu(.schnitt(da)))
    }

    @Test("Die neuen Schritte überstehen Speichern und Lesen")
    func schritteAlsJSON() throws {
        let k = Korrektur.neueKritzelei([K.strich], stelleMs: 0, dauerMs: 1, teil: K.teil1, am: K.spaeter(1))
        let liste = [Schritt(.schnittAnlegen(K.dokument([k]))),
                     Schritt(.korrekturHinzufuegen(video: Bau.video, korrektur: k)),
                     Schritt(.korrekturZuruecknehmen(video: Bau.video, korrektur: k.id))]
        let zurueck = try Kodierung.lesen([Schritt].self, aus: Kodierung.schreiben(liste))
        #expect(zurueck == liste)
        let dokument = Dokument.schnitt(K.dokument([k]))
        #expect(try Kodierung.lesen(Dokument.self, aus: Kodierung.schreiben(dokument)) == dokument)
        #expect(dokument.adresse == .schnitt(video: Bau.video))
    }
}

// MARK: - Abgleich über den nachgestellten Server

@Suite("Schnitt-Dokument im Abgleich")
struct SchnittAbgleichTests {
    typealias H = AbgleichHilfe

    @Test("Zwei Geräte legen je ein Schnitt-Dokument an: 409, danach sind die Korrekturen beider da")
    func zweiGeraete() async throws {
        let server = TestServer(uhr: H.uhr)
        let video = try H.video()
        await server.einspielen([.video(video)])
        let g = try await H.geraet(server)
        try await g.dienst.holen()

        let teil = KorBau.teil1
        let adresse = DokumentAdresse.schnitt(video: video.id)

        // Dieses Gerät legt das Schnitt-Dokument an und korrigiert weiter.
        let meine = Korrektur.neuerUebergang("Blende", teil: teil, am: H.jetzt, id: KorBau.id(2))
        try await g.dienst.ausfuehren(SchnittKorrekturen.schritt(meine, video: video.id, vorhanden: nil))
        let hier = try #require(await g.dienst.dokument(adresse)?.schnitt)
        #expect(hier.korrekturen.map(\.id) == [meine.id])
        let zweite = Korrektur.neuerEffekt("Wackler", stelleMs: 0, teil: teil, am: H.jetzt, id: KorBau.id(3))
        try await g.dienst.ausfuehren(SchnittKorrekturen.schritt(zweite, video: video.id, vorhanden: hier))

        // Inzwischen hat ein anderes Gerät eines mit anderer Kennung angelegt.
        let ipad = Korrektur.neueKamera(.b, teil: teil, am: H.jetzt, id: KorBau.id(1))
        let anderes = SchnittDokument(id: RohBau.kennung(4001), videoId: video.id, korrekturen: [ipad])
        await server.schreibenOhnePruefung(.schnitt(anderes))

        #expect(await g.dienst.senden() == .fertig(2))
        let amServer = try #require(await server.dokument(adresse)?.dokument.schnitt)
        #expect(amServer.id == anderes.id)
        #expect(Set(amServer.korrekturen.map(\.id)) == [ipad.id, meine.id, zweite.id])
        #expect(await g.dienst.nichtUebernommen.isEmpty)
    }

    @Test("Schnitt-Dokument für ein Video, das es nicht gibt: abgelehnt (404)")
    func videoFehlt() async throws {
        let server = TestServer(uhr: H.uhr)
        await server.einspielen([.video(try H.video())])
        let g = try await H.geraet(server)
        let k = Korrektur.neueKamera(.b, teil: KorBau.teil1, am: H.jetzt)
        try await g.dienst.ausfuehren(SchnittKorrekturen.schritt(k, video: Kennung(), vorhanden: nil))
        #expect(await g.dienst.senden() == .fertig(0))
        #expect(await g.dienst.nichtUebernommen.first?.grund == .abgelehnt(status: 404, text: "Video nicht gefunden."))
    }
}

// MARK: - Vorschläge

@Suite("Vorschläge ohne KI")
struct KorrekturVorschlaegeTests {
    typealias V = KorrekturVorschlaege

    static let teil = Teil(titel: "Glühendes Eisen schmieden", art: .sprechen, text: ["Das Eisen wird heiß."])

    static func video(_ name: String, _ bereich: MaterialBereich = .bRoll, tags: [String] = [], am: Int = 0) -> Material {
        var m = MaterialProbe.video(bereich, name)
        m.tags = tags
        m.angelegtAm = Zeitpunkt(millisekunden: am)
        return m
    }

    @Test("Suchwörter aus Titel und Text: gefaltet, ohne Füllwörter, je einmal")
    func suchwoerter() {
        let w = V.suchwoerter(Self.teil)
        #expect(Array(w.prefix(3)) == ["gluhendes", "eisen", "schmieden"])
        #expect(!w.contains("das"))
        #expect(w.filter { $0 == "eisen" }.count == 1)
    }

    @Test("B-Roll: mehr Treffer zuerst, dann Treffer im Namen; Sounds, Bilder und Papierkorb nicht")
    func bRoll() {
        var alt = Self.video("Eisen alt")
        alt.geloeschtAm = Zeitpunkt(millisekunden: 1)
        let material = [
            Self.video("Hammer", tags: ["Schmieden"]),
            Self.video("Eisen Nahaufnahme", .clips),
            Self.video("Glühendes Eisen"),
            Self.video("Wiese"),
            alt,
            MaterialProbe.sound("Eisen"),
            MaterialProbe.bild("Eisen"),
        ]
        let v = V.bRoll(teil: Self.teil, material: material)
        #expect(v.material.map(\.name) == ["Glühendes Eisen", "Eisen Nahaufnahme", "Hammer"])
        #expect(v.suchwoerter == V.suchwoerter(Self.teil))
    }

    @Test("B-Roll: höchstens 6, bei Gleichstand das neuere zuerst; kein Material = keine Vorschläge")
    func bRollObergrenze() {
        let material = (0..<8).map { i in Self.video("Eisen \(i)", am: i) }
        let v = V.bRoll(teil: Self.teil, material: material)
        #expect(v.material.count == V.hoechstens)
        #expect(v.material.map(\.name) == ["Eisen 7", "Eisen 6", "Eisen 5", "Eisen 4", "Eisen 3", "Eisen 2"])
        #expect(V.bRoll(teil: Self.teil, material: []).material.isEmpty)
    }

    @Test("Sounds: die zuletzt benutzten des Kanals, neueste zuerst, je einmal, höchstens 6")
    func sounds() {
        let sounds = (0..<8).map { i in MaterialProbe.sound("Sound \(i)") }
        var weg = MaterialProbe.sound("Weg")
        weg.geloeschtAm = Zeitpunkt(millisekunden: 1)
        var fremd = MaterialProbe.sound("Fremd")
        fremd.kanalId = Kennung()
        func sound(_ m: Material, _ s: Int) -> Korrektur {
            .neuerSound(material: m.id, stelleMs: 0, teil: KorBau.teil1, am: KorBau.spaeter(s))
        }
        let ersteListe: [Korrektur] = [sound(sounds[0], 1), sound(sounds[1], 2), sound(weg, 20), sound(fremd, 21)]
        var zweiteListe: [Korrektur] = []
        for i in 2..<8 {
            zweiteListe.append(sound(sounds[i], i + 1))
        }
        zweiteListe.append(sound(sounds[0], 10))
        let eins = SchnittDokument(videoId: Kennung(), korrekturen: ersteListe)
        let zwei = SchnittDokument(videoId: Kennung(), korrekturen: zweiteListe)
        let liste = V.sounds(kanal: MaterialProbe.kanal, schnitte: [eins, zwei], material: sounds + [weg, fremd])
        #expect(liste.map(\.name) == ["Sound 0", "Sound 7", "Sound 6", "Sound 5", "Sound 4", "Sound 3"])
        #expect(V.sounds(kanal: MaterialProbe.kanal, schnitte: [], material: sounds).isEmpty)
    }

    @Test("Effekte: fest drei")
    func effekte() {
        #expect(V.effektNamen == ["Zoom-Ruck", "Text-Einblendung", "Wackler"])
    }
}
