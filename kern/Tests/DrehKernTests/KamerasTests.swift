import Foundation
import Testing
@testable import DrehKern

/// Die Kamera-Probe (S04): kern/Tests/Proben/kameras/ (von werkzeug/kameras_probe_erzeugen.mjs).
/// Day 13, Dreh 2, Abschnitt 1: D ist die Regie, B und C sind Kameras (B beginnt 1,36 s vor, C 4 s nach der Regie).
/// Soll: `D/Dreh_D13_2026-12-09/` (Mappe der Regie), `B/…/geraet.json`, `C/…/geraet.json`.
enum KamerasProbe {
    static let ordner: URL = UebergabeProbe.ordner.deletingLastPathComponent().appendingPathComponent("kameras")
    static let mappe = "Dreh_D13_2026-12-09"
    static let d = "D13_L02_D_001.mov"
    static let b = "D13_L02_B_001.mov"
    static let c = "D13_L02_C_001.mov"
    static let hook = "1.1 Hook"
    static let stand = "1.2 Stand nach Tag 12"

    static func eingabe() throws -> UebergabeEingabe {
        try Kodierung.lesen(UebergabeEingabe.self, aus: Data(contentsOf: ordner.appendingPathComponent("eingabe.json")))
    }

    /// Die Probe mit geänderten Clips.
    static func mit(_ aendern: (inout [Clip]) -> Void) throws -> UebergabeEingabe {
        var eingabe = try eingabe()
        aendern(&eingabe.clips)
        return eingabe
    }

    /// Datei im Soll-Ordner eines Geräts (`D`, `B`, `C`).
    static func daten(_ geraet: String, _ pfad: String) throws -> Data {
        try Data(contentsOf: ordner.appendingPathComponent(geraet).appendingPathComponent(mappe).appendingPathComponent(pfad))
    }

    static func stelle(_ clips: [Clip], _ name: String) -> Int {
        clips.firstIndex { $0.dateiname == name } ?? -1
    }

    /// Je Clip-Element (Stück) höchstens ein Marker auf demselben Bild (Resolve zeigt je Bild nur einen).
    static func einMarkerJeBild(_ plan: Schnittplan) -> Bool {
        plan.stuecke.allSatisfy { stueck in
            let bilder = plan.sichtbareMarker(stueck: stueck.nummer).map(\.bildImClip)
            return Set(bilder).count == bilder.count
        }
    }

    /// Timeline-Marker (ohne Clip) einer Schnittliste.
    static func aufDerTimeline(_ liste: Schnittliste) -> [SchnittMarker] {
        liste.marker.filter { $0.clip == nil }
    }
}

@Suite("Übergabe mit mehreren Kameras: Spuren, fehlende Kameras, Uhr, Geräte-Ordner (S04)")
struct KamerasTests {
    typealias K = KamerasProbe
    typealias B = UebergabeBeispiel

    @Test("Probe: Teil 1 wünscht B → von oben B, D, C; Teil 2 ohne Wunsch → D, B, C; nur D hörbar")
    func probeSpuren() throws {
        let liste = try Uebergabe.schnittliste(K.eingabe())
        #expect(liste.stuecke == [
            Stueck(clip: K.c, vonMs: 1_720, bisMs: 10_320, name: K.hook, spur: 1, stumm: true),
            Stueck(clip: K.d, vonMs: 5_700, bisMs: 14_300, name: K.hook, spur: 2),
            Stueck(clip: K.b, vonMs: 7_080, bisMs: 15_680, name: K.hook, spur: 3, stumm: true),
            Stueck(clip: K.c, vonMs: 9_720, bisMs: 20_320, name: K.stand, spur: 1, stumm: true),
            Stueck(clip: K.b, vonMs: 15_080, bisMs: 25_680, name: K.stand, spur: 2, stumm: true),
            Stueck(clip: K.d, vonMs: 13_700, bisMs: 24_300, name: K.stand, spur: 3),
        ])
        #expect(K.aufDerTimeline(liste) == [
            B.aufBild(0, K.hook, .teil),
            B.aufBild(215, K.stand, .teil),
            B.aufBild(479, "B-ROLL: Werkstatt am Morgen", .planMarker),
        ])
        let plan = try Schnittplan(liste)
        #expect(plan.dauerBilder == 480)
        #expect(plan.spuren == 3)
        #expect(plan.darueber(1).map(\.nummer) == [2, 3])
        #expect(plan.darueber(4).map(\.nummer) == [5, 6])
        // Gleiche Lage und Länge über jedem Stück auf Spur 1.
        for stueck in plan.stuecke where stueck.spur > 1 {
            let unten = try #require(stueck.traeger.map { plan.stuecke[$0 - 1] })
            #expect(stueck.platz == unten.platz)
            #expect(stueck.laenge == unten.laenge)
        }
        // Hörbar nur die Regie.
        #expect(plan.stuecke.filter { !$0.stumm }.map(\.clip) == [K.d, K.d])
        #expect(K.einMarkerJeBild(plan))
    }

    @Test("Probe: die Ton-Marke liegt in jedem Clip jeder Kamera und in allen Spuren auf demselben Bild")
    func probeTonMarken() throws {
        let liste = try Uebergabe.schnittliste(K.eingabe())
        let ton = liste.marker.filter { $0.art == .tonMarke }
        #expect(ton.map { "\($0.clip ?? "") \($0.stelleMs)" } == [
            "\(K.d) 10000", "\(K.b) 11360", "\(K.c) 6000",
            "\(K.d) 20000", "\(K.b) 21360", "\(K.c) 16000",
        ])
        let plan = try Schnittplan(liste)
        let stellen = plan.marker.filter { $0.art == .tonMarke }.map(\.stellen)
        #expect(stellen == [
            [MarkerStelle(stueck: 2, bild: 107)], [MarkerStelle(stueck: 3, bild: 107)], [MarkerStelle(stueck: 1, bild: 107)],
            [MarkerStelle(stueck: 6, bild: 372)], [MarkerStelle(stueck: 5, bild: 372)], [MarkerStelle(stueck: 4, bild: 372)],
        ])
        // Merken bleibt wie in Auftrag 13 (im Clip der Regie).
        #expect(liste.marker.filter { $0.art == .merken } == [SchnittMarker(stelleMs: 8_000, name: "Merken", art: .merken, clip: K.d)])
    }

    @Test("Probe: die Mappe der Regie ist Datei für Datei die Soll-Mappe; nur die Clips der Regie kommen hinein")
    func probeMappe() throws {
        let mappe = try Uebergabe.mappe(K.eingabe())
        #expect(mappe.ordner == K.mappe)
        #expect(mappe.clips == [K.d])
        #expect(mappe.teile == 2)
        #expect(mappe.fehlendeTeile == 0)
        #expect(mappe.dateien.map(\.pfad) == [
            "D13.fcpxml", "erwartet.json", "LIESMICH.txt",
            "wort/D13_L02_B_001.json", "wort/D13_L02_C_001.json", "wort/D13_L02_D_001.json",
        ])
        var datei: [String: Data] = [:]
        for d in mappe.dateien { datei[d.pfad] = d.inhalt }

        let fcpxml = try #require(datei["D13.fcpxml"])
        let fcpxmlSoll = try K.daten("D", "D13.fcpxml")
        #expect(UebergabeProbe.text(fcpxml) == UebergabeProbe.text(fcpxmlSoll))
        let erwartetDaten = try #require(datei["erwartet.json"])
        let erwartet = try Kodierung.lesen(Erwartet.self, aus: erwartetDaten)
        let erwartetSoll = try Kodierung.lesen(Erwartet.self, aus: K.daten("D", "erwartet.json"))
        #expect(erwartet == erwartetSoll)
        #expect(erwartet.geraete.map(\.buchstabe) == [.b, .c, .d])
        #expect(erwartet.geraete.map(\.dateien) == [[K.b], [K.c], [K.d]])
        #expect(erwartet.stuecke.map(\.spur) == [1, 2, 3, 1, 2, 3])
        #expect(erwartet.stuecke.map(\.stumm) == [true, false, true, true, true, false])
        let lies = try #require(datei["LIESMICH.txt"])
        let liesSoll = try K.daten("D", "LIESMICH.txt")
        #expect(UebergabeProbe.text(lies) == UebergabeProbe.text(liesSoll))
        for name in ["D13_L02_B_001", "D13_L02_C_001", "D13_L02_D_001"] {
            let pfad = "wort/\(name).json"
            let istDaten = try #require(datei[pfad])
            let ist = try Kodierung.lesen(WortDatei.self, aus: istDaten)
            let soll = try Kodierung.lesen(WortDatei.self, aus: K.daten("D", pfad))
            #expect(ist == soll)
        }
    }

    @Test("Probe: FCPXML – höhere Spuren als verbundene Clips mit lane, offset = Start des Clips darunter, stumm −96 dB")
    func probeFCPXML() throws {
        let mappe = try Uebergabe.mappe(K.eingabe())
        let text = String(decoding: try #require(mappe.dateien.first { $0.pfad == "D13.fcpxml" }).inhalt, as: UTF8.self)
        #expect(text.contains(#"<asset-clip ref="r4" lane="1" offset="43/25s" name="1.1 Hook" start="143/25s" duration="215/25s" format="r1" tcFormat="NDF">"#))
        #expect(text.contains(#"<asset-clip ref="r2" lane="2" offset="43/25s" name="1.1 Hook" start="177/25s" duration="215/25s" format="r1" tcFormat="NDF">"#))
        #expect(text.components(separatedBy: #"<adjust-volume amount="-96dB"/>"#).count - 1 == 4)
        #expect(text.components(separatedBy: " lane=").count - 1 == 4)
    }

    @Test("Kamera fehlt für die Teile: kein Stück, Marker „B fehlt: …“, Wunsch B fällt auf die Regie zurück")
    func kameraFehlt() throws {
        let eingabe = try K.mit { clips in
            let i = K.stelle(clips, K.b)
            clips[i].startDrehMs = 26_000
            clips[i].dauerMs = 4_000
        }
        let liste = try Uebergabe.schnittliste(eingabe)
        #expect(liste.stuecke == [
            Stueck(clip: K.c, vonMs: 1_720, bisMs: 10_320, name: K.hook, spur: 1, stumm: true),
            Stueck(clip: K.d, vonMs: 5_700, bisMs: 14_300, name: K.hook, spur: 2),
            Stueck(clip: K.c, vonMs: 9_720, bisMs: 20_320, name: K.stand, spur: 1, stumm: true),
            Stueck(clip: K.d, vonMs: 13_700, bisMs: 24_300, name: K.stand, spur: 2),
        ])
        #expect(K.aufDerTimeline(liste) == [
            B.aufBild(0, K.hook, .teil),
            B.aufBild(1, "B fehlt: Hook", .kamera),
            B.aufBild(215, K.stand, .teil),
            B.aufBild(216, "B fehlt: Stand nach Tag 12", .kamera),
            B.aufBild(479, "B-ROLL: Werkstatt am Morgen", .planMarker),
        ])
        // Der Clip bleibt in der Liste (er muss trotzdem in den Ordner), trägt aber keine Marker.
        #expect(liste.clips.map(\.dateiname) == [K.b, K.c, K.d])
        #expect(!liste.marker.contains { $0.clip == K.b })
        let mappe = try Uebergabe.mappe(eingabe)
        #expect(mappe.teile == 2)
        #expect(mappe.fehlendeTeile == 0)
        let geplant = try Schnittplan(liste)
        #expect(K.einMarkerJeBild(geplant))
    }

    @Test("Teilweise aufgenommen: C beginnt mitten im Hook → kein Stück, „C fehlt: Hook“; im Stand liegt C wieder unten")
    func teilweise() throws {
        let eingabe = try K.mit { clips in
            let i = K.stelle(clips, K.c)
            clips[i].startDrehMs = 12_000
            clips[i].dauerMs = 18_000
        }
        let liste = try Uebergabe.schnittliste(eingabe)
        #expect(liste.stuecke == [
            Stueck(clip: K.d, vonMs: 5_700, bisMs: 14_300, name: K.hook, spur: 1),
            Stueck(clip: K.b, vonMs: 7_080, bisMs: 15_680, name: K.hook, spur: 2, stumm: true),
            Stueck(clip: K.c, vonMs: 1_720, bisMs: 12_320, name: K.stand, spur: 1, stumm: true),
            Stueck(clip: K.b, vonMs: 15_080, bisMs: 25_680, name: K.stand, spur: 2, stumm: true),
            Stueck(clip: K.d, vonMs: 13_700, bisMs: 24_300, name: K.stand, spur: 3),
        ])
        #expect(K.aufDerTimeline(liste) == [
            B.aufBild(0, K.hook, .teil),
            B.aufBild(1, "C fehlt: Hook", .kamera),
            B.aufBild(215, K.stand, .teil),
            B.aufBild(479, "B-ROLL: Werkstatt am Morgen", .planMarker),
        ])
        // Die erste Ton-Marke (10 s) liegt vor dem Beginn von C.
        #expect(liste.marker.filter { $0.clip == K.c }.map(\.stelleMs) == [8_000])
        let geplant = try Schnittplan(liste)
        #expect(K.einMarkerJeBild(geplant))
    }

    @Test("Zwei Clips einer Kamera (Pause): jeder Teil nimmt den Clip, der ihn ganz hat; Ton-Marke in beiden")
    func pause() throws {
        let b2 = "D13_L02_B_002.mov"
        let eingabe = try K.mit { clips in
            let i = K.stelle(clips, K.b)
            clips[i].dauerMs = 16_000
            var zweiter = clips[i]
            zweiter.id = Kennung()
            zweiter.dateiname = b2
            zweiter.start = Zeitpunkt(millisekunden: clips[i].start.millisekunden + 14_360)
            zweiter.startDrehMs = 13_000
            zweiter.dauerMs = 13_000
            clips.append(zweiter)
        }
        let liste = try Uebergabe.schnittliste(eingabe)
        #expect(liste.stuecke == [
            Stueck(clip: K.c, vonMs: 1_720, bisMs: 10_320, name: K.hook, spur: 1, stumm: true),
            Stueck(clip: K.d, vonMs: 5_700, bisMs: 14_300, name: K.hook, spur: 2),
            Stueck(clip: K.b, vonMs: 7_080, bisMs: 15_680, name: K.hook, spur: 3, stumm: true),
            Stueck(clip: K.c, vonMs: 9_720, bisMs: 20_320, name: K.stand, spur: 1, stumm: true),
            Stueck(clip: b2, vonMs: 720, bisMs: 11_320, name: K.stand, spur: 2, stumm: true),
            Stueck(clip: K.d, vonMs: 13_700, bisMs: 24_300, name: K.stand, spur: 3),
        ])
        let tonB = liste.marker.filter { $0.art == .tonMarke && $0.clip?.contains("_B_") == true }
        #expect(tonB.map { "\($0.clip ?? "") \($0.stelleMs)" } == ["\(K.b) 11360", "\(b2) 7000"])
        let plan = try Schnittplan(liste)
        let tonBilder: [Int] = plan.marker.filter { $0.art == .tonMarke }.flatMap { $0.stellen.map(\.bild) }
        #expect(tonBilder == [107, 107, 107, 372, 372, 372])
        let erwartet = try Kodierung.lesen(Erwartet.self, aus: try Export.dateien(liste).erwartet)
        #expect(erwartet.geraete.first { $0.buchstabe == .b }?.dateien == [K.b, b2])
        let ordnerB = try GeraeteOrdner.fuer(eingabe, geraetId: eingabe.clips[K.stelle(eingabe.clips, K.b)].geraetId)
        #expect(ordnerB.clips == [K.b, b2])
        #expect(K.einMarkerJeBild(plan))
    }

    @Test("Uhr ungenauer als 40 ms oder nicht gemessen: Marker „Uhr ungenau: …“ am zweiten Bild des Kamera-Stücks")
    func uhrUngenau() throws {
        let eingabe = try K.mit { clips in
            clips[K.stelle(clips, K.b)].uhrGenauigkeitMs = nil
            clips[K.stelle(clips, K.c)].uhrGenauigkeitMs = 60
        }
        let liste = try Uebergabe.schnittliste(eingabe)
        let uhr = liste.marker.filter { $0.art == .kamera }
        #expect(uhr == [
            SchnittMarker(stelleMs: 7_120, name: "Uhr ungenau: B über Ton ausrichten", art: .kamera, clip: K.b),
            SchnittMarker(stelleMs: 1_760, name: "Uhr ungenau: C über Ton ausrichten", art: .kamera, clip: K.c),
            SchnittMarker(stelleMs: 15_120, name: "Uhr ungenau: B über Ton ausrichten", art: .kamera, clip: K.b),
            SchnittMarker(stelleMs: 9_760, name: "Uhr ungenau: C über Ton ausrichten", art: .kamera, clip: K.c),
        ])
        let plan = try Schnittplan(liste)
        #expect(plan.marker.filter { $0.art == .kamera }.map(\.stellen) == [
            [MarkerStelle(stueck: 3, bild: 1)],
            [MarkerStelle(stueck: 1, bild: 1)],
            [MarkerStelle(stueck: 3, bild: 201), MarkerStelle(stueck: 5, bild: 216)],
            [MarkerStelle(stueck: 1, bild: 201), MarkerStelle(stueck: 4, bild: 216)],
        ])
        // C liegt auf Spur 1: der Teil-Marker bleibt auf dem ersten Bild, „Uhr ungenau“ auf dem zweiten.
        #expect(K.einMarkerJeBild(plan))
        // Die Stücke bleiben dieselben.
        let genau = try Uebergabe.schnittliste(K.eingabe())
        #expect(liste.stuecke == genau.stuecke)

        // Genau 40 ms ist noch genau genug.
        let grenze = try K.mit { clips in clips[K.stelle(clips, K.c)].uhrGenauigkeitMs = 40 }
        let ander = try Uebergabe.schnittliste(grenze)
        #expect(!ander.marker.contains { $0.art == .kamera })

        // Das Beispiel beispiele/export/schnittliste_kameras.json ist genau diese Rechnung.
        let beispielDatei = ExportBeispiel.datei.deletingLastPathComponent()
            .appendingPathComponent("schnittliste_kameras.json")
        let beispiel = try Kodierung.lesen(Schnittliste.self, aus: Data(contentsOf: beispielDatei))
        #expect(beispiel.stuecke == liste.stuecke)
        #expect(Set(beispiel.marker) == Set(liste.marker))
        #expect(beispiel.marker.count == liste.marker.count)
        #expect(beispiel.clips.map(\.dateiname) == liste.clips.map(\.dateiname))
        #expect(beispiel.clips.map(\.start) == liste.clips.map(\.start))
    }

    @Test("Ein Gerät: keine Spuren, nichts stumm, kein lane, Schnittliste ohne spur/stumm – wie Auftrag 13")
    func einGeraet() throws {
        let liste = try Uebergabe.schnittliste(UebergabeProbe.eingabe())
        #expect(liste.stuecke.allSatisfy { $0.spur == 1 && !$0.stumm })
        let json = String(decoding: try Kodierung.schreiben(liste), as: UTF8.self)
        #expect(!json.contains(#""spur""#))
        #expect(!json.contains(#""stumm""#))
        let mappe = try Uebergabe.mappe(UebergabeProbe.eingabe())
        let fcpxml = String(decoding: try #require(mappe.dateien.first { $0.pfad == "D13.fcpxml" }).inhalt, as: UTF8.self)
        #expect(!fcpxml.contains("lane="))
        #expect(!fcpxml.contains("adjust-volume"))
        let lies = String(decoding: try #require(mappe.dateien.first { $0.pfad == "LIESMICH.txt" }).inhalt, as: UTF8.self)
        #expect(lies.split(separator: "\n").count == 3)
        let erwartet = try Kodierung.lesen(Erwartet.self, aus: try #require(mappe.dateien.first { $0.pfad == "erwartet.json" }).inhalt)
        #expect(erwartet.geraete.map(\.buchstabe) == [.d])
        #expect(erwartet.geraete.first?.dateien == mappe.clips)
        // Die Byte-Gleichheit der Mappe prüft UebergabeTests.probeMappe gegen die Soll-Dateien aus Auftrag 13.
    }

    @Test("Nachdreh mit anderer Gerätezahl: L02 mit B und C, L03 nur D, L04 mit B; Marker wie mit einem Gerät")
    func nachdreh() throws {
        let l2 = try DrehBeispiele.dreh("teil_fuer_teil")
        let l4 = try DrehBeispiele.dreh("nachdrehen")
        let geraetB = Kennung(text: "f0672579-01bb-4681-b858-174df5dd823d")!
        let geraetC = Kennung(text: "954a0ff8-39af-41ce-88f2-a32dc733b32d")!
        let b2 = "D13_L02_B_001.mov"
        let c2 = "D13_L02_C_001.mov"
        let b4 = "D13_L04_B_001.mov"
        var clips = try B.clips()
        clips.append(Clip(drehId: l2.id, geraetId: geraetB, dateiname: b2, start: l2.start, dauerMs: 92_000,
                          startDrehMs: -1_000, uhrGenauigkeitMs: 5))
        clips.append(Clip(drehId: l2.id, geraetId: geraetC, dateiname: c2, start: l2.start, dauerMs: 91_000,
                          startDrehMs: 300, uhrGenauigkeitMs: 5))
        clips.append(Clip(drehId: l4.id, geraetId: geraetB, dateiname: b4, start: l4.start, dauerMs: 45_000,
                          startDrehMs: -2_000, uhrGenauigkeitMs: 5))
        let eingabe = try B.eingabe(clips: clips)
        let liste = try Uebergabe.schnittliste(eingabe)
        let hook = "1.1 Hook"
        let stand = "1.2 Stand nach Tag 12"
        #expect(liste.stuecke == [
            Stueck(clip: c2, vonMs: 13_440, bisMs: 31_040, name: hook, spur: 1, stumm: true),
            Stueck(clip: b2, vonMs: 14_720, bisMs: 32_320, name: hook, spur: 2, stumm: true),
            Stueck(clip: B.l2, vonMs: 13_700, bisMs: 31_300, name: hook, spur: 3),
            Stueck(clip: c2, vonMs: 30_440, bisMs: 66_040, name: stand, spur: 1, stumm: true),
            Stueck(clip: b2, vonMs: 31_720, bisMs: 67_320, name: stand, spur: 2, stumm: true),
            Stueck(clip: B.l2, vonMs: 30_700, bisMs: 66_300, name: stand, spur: 3),
            // L03 hat nur D; „Der Riss“ wünscht B – das gibt es in diesem Dreh nicht.
            Stueck(clip: B.l3, vonMs: 20_700, bisMs: 64_300, name: "2.1 Drei Fehler"),
            Stueck(clip: B.l3, vonMs: 65_700, bisMs: 120_300, name: "2.2 Der Riss"),
            Stueck(clip: B.l3, vonMs: 184_700, bisMs: 240_300, name: "2.3 Eigentlich ein Fehler"),
            Stueck(clip: B.l3, vonMs: 241_700, bisMs: 300_300, name: "3.1 Form und Ofen"),
            Stueck(clip: B.l3, vonMs: 301_700, bisMs: 370_300, name: "3.2 Gießen"),
            // L04: B und D; C war nicht dabei und fehlt darum nicht.
            Stueck(clip: b4, vonMs: 19_720, bisMs: 43_000, name: "3.3 Warten", spur: 1, stumm: true),
            Stueck(clip: B.l4, vonMs: 17_700, bisMs: 41_000, name: "3.3 Warten", spur: 2),
        ])
        // Marker und Länge wie mit einem Gerät.
        let ein = try Uebergabe.schnittliste(B.eingabe())
        #expect(liste.marker == ein.marker)
        let geplant = try Schnittplan(liste)
        let einPlan = try Schnittplan(ein)
        #expect(geplant.dauerBilder == einPlan.dauerBilder)
        #expect(K.einMarkerJeBild(geplant))

        let mappe = try Uebergabe.mappe(eingabe)
        #expect(mappe.teile == 8)
        #expect(mappe.fehlendeTeile == 3)
        #expect(mappe.clips == [B.l2, B.l3, B.l4])
        let lies = Uebergabe.liesMich(ordner: mappe.ordner, fcpxml: "D13.fcpxml", kameras: [.b, .c], ton: .d)
        let text = String(decoding: try #require(mappe.dateien.first { $0.pfad == "LIESMICH.txt" }).inhalt, as: UTF8.self)
        #expect(text == lies)
        let zeilen = text.split(separator: "\n")
        #expect(zeilen.count == 4)
        #expect(zeilen[3].contains("B, C"))
        #expect(zeilen[3].contains("nur der Ton von D"))
        #expect(zeilen[3].contains("uebergabe_sammeln"))
        let erwartet = try Kodierung.lesen(Erwartet.self, aus: try #require(mappe.dateien.first { $0.pfad == "erwartet.json" }).inhalt)
        #expect(erwartet.geraete.map(\.buchstabe) == [.b, .c, .d])
        #expect(erwartet.geraete.map(\.dateien) == [[b2, b4], [c2], [B.l2, B.l3, B.l4]])
        // Ordner von B über beide Drehs, Name nach dem letzten Dreh (wie die Mappe).
        let ordnerB = try GeraeteOrdner.fuer(eingabe, geraetId: geraetB)
        #expect(ordnerB.ordner == mappe.ordner)
        #expect(ordnerB.clips == [b2, b4])
    }

    @Test("Schnittplan: Spur 2 nur direkt über Spur 1 und gleich lang; FCPXML schreibt lane, offset und −96 dB")
    func spurenVonHand() throws {
        let clips = [
            SchnittClip(dateiname: "D13_L02_D_001.mov", dauerMs: 10_000, start: Zeitpunkt(millisekunden: 0), geraet: .d),
            SchnittClip(dateiname: "D13_L02_B_001.mov", dauerMs: 10_000, start: Zeitpunkt(millisekunden: 0), geraet: .b),
        ]
        func liste(_ stuecke: [Stueck]) -> Schnittliste {
            Schnittliste(name: "Spuren", clips: clips, stuecke: stuecke)
        }
        let d = clips[0].dateiname
        let b = clips[1].dateiname
        #expect(throws: ExportFehler.spurFalsch(2)) {
            try Schnittplan(liste([Stueck(clip: d, vonMs: 0, bisMs: 2_000, name: "a"),
                                   Stueck(clip: b, vonMs: 0, bisMs: 2_000, name: "a", spur: 3)]))
        }
        #expect(throws: ExportFehler.spurFalsch(2)) {
            try Schnittplan(liste([Stueck(clip: d, vonMs: 0, bisMs: 2_000, name: "a"),
                                   Stueck(clip: b, vonMs: 0, bisMs: 2_040, name: "a", spur: 2)]))
        }
        #expect(throws: ExportFehler.spurFalsch(1)) {
            try Schnittplan(liste([Stueck(clip: b, vonMs: 0, bisMs: 2_000, name: "a", spur: 2),
                                   Stueck(clip: d, vonMs: 0, bisMs: 2_000, name: "a")]))
        }
        let gut = liste([
            Stueck(clip: d, vonMs: 1_000, bisMs: 3_000, name: "a"),
            Stueck(clip: b, vonMs: 2_000, bisMs: 4_000, name: "a", spur: 2, stumm: true),
            Stueck(clip: d, vonMs: 5_000, bisMs: 6_000, name: "b"),
        ])
        let plan = try Schnittplan(gut)
        #expect(plan.stuecke.map(\.platz) == [0, 0, 50])
        #expect(plan.stuecke.map(\.traeger) == [nil, 1, nil])
        #expect(plan.dauerBilder == 75)
        let text = FCPXML.text(plan)
        // Als Liste statt langer +-Kette: Xcodes Compiler gibt bei langen Ketten in #expect auf (Codemagic 10.12.).
        let zeilen: [String] = [
            #"                        <asset-clip ref="r2" offset="0s" name="a" start="25/25s" duration="50/25s" format="r1" tcFormat="NDF">"#,
            #"                            <asset-clip ref="r3" lane="1" offset="25/25s" name="a" start="50/25s" duration="50/25s" format="r1" tcFormat="NDF">"#,
            #"                                <adjust-volume amount="-96dB"/>"#,
            "                            </asset-clip>",
            "                        </asset-clip>",
            #"                        <asset-clip ref="r2" offset="50/25s" name="b" start="125/25s" duration="25/25s" format="r1" tcFormat="NDF"/>"#,
        ]
        let block = zeilen.joined(separator: "\n")
        #expect(text.contains(block))
        let erwartet = try Kodierung.lesen(Erwartet.self, aus: try Export.dateien(gut).erwartet)
        #expect(erwartet.stuecke.map(\.spur) == [1, 2, 1])
        #expect(erwartet.stuecke.map(\.stumm) == [false, true, false])
        #expect(erwartet.stuecke.map(\.platz) == [0, 0, 50])
    }

    @Test("Geräte-Ordner: B und C wie die Probe; Fehler bei fremdem Gerät, gemischten Buchstaben, unklarer Regie")
    func geraeteOrdner() throws {
        let eingabe = try K.eingabe()
        for (buchstabe, name) in [("B", K.b), ("C", K.c)] {
            let id = eingabe.clips[K.stelle(eingabe.clips, name)].geraetId
            let ordner = try GeraeteOrdner.fuer(eingabe, geraetId: id)
            #expect(ordner.ordner == K.mappe)
            #expect(ordner.buchstabe.rawValue == buchstabe)
            #expect(ordner.clips == [name])
            #expect(ordner.dateien.map(\.pfad) == [GeraeteOrdner.geraetDatei])
            let ist = try Kodierung.lesen(GeraetDatei.self, aus: try #require(ordner.dateien.first).inhalt)
            let soll = try Kodierung.lesen(GeraetDatei.self, aus: K.daten(buchstabe, GeraeteOrdner.geraetDatei))
            #expect(ist == soll)
        }
        #expect(throws: ExportFehler.keineClips) { try GeraeteOrdner.fuer(eingabe, geraetId: Kennung()) }

        let idB = eingabe.clips[K.stelle(eingabe.clips, K.b)].geraetId
        let gemischt = try K.mit { clips in clips[K.stelle(clips, K.c)].geraetId = idB }
        #expect(throws: ExportFehler.geraeteGemischt) { try GeraeteOrdner.fuer(gemischt, geraetId: idB) }

        // Die Regie hat Clips mit zwei Buchstaben → nicht zu entscheiden, welche Spur den Ton trägt.
        let idD = eingabe.clips[K.stelle(eingabe.clips, K.d)].geraetId
        let unklar = try K.mit { clips in clips[K.stelle(clips, K.b)].geraetId = idD }
        #expect(throws: ExportFehler.regieUnklar) { try Uebergabe.schnittliste(unklar) }
    }

    @Test("Stück als JSON: Spur 1 und „nicht stumm“ werden weggelassen; fehlen sie, gelten 1 und nein")
    func stueckKodierung() throws {
        let einfach = String(decoding: try Kodierung.schreiben(Stueck(clip: "x.mov", vonMs: 0, bisMs: 40, name: "n")), as: UTF8.self)
        #expect(!einfach.contains(#""spur""#))
        #expect(!einfach.contains(#""stumm""#))
        let oben = Stueck(clip: "x.mov", vonMs: 0, bisMs: 40, name: "n", spur: 2, stumm: true)
        let text = String(decoding: try Kodierung.schreiben(oben), as: UTF8.self)
        #expect(text.contains(#""spur""#))
        #expect(text.contains(#""stumm""#))
        let zurueck = try Kodierung.lesen(Stueck.self, aus: Data(text.utf8))
        #expect(zurueck == oben)
        let ohne = try Kodierung.lesen(Stueck.self, aus: Data(#"{"clip":"x.mov","von_ms":0,"bis_ms":40,"name":"n"}"#.utf8))
        #expect(ohne.spur == 1)
        #expect(!ohne.stumm)
    }

    @Test("LIESMICH mit Kameras: vierter Satz nennt die Kameras, das Sammeln und das Ton-Gerät")
    func liesMichKameras() {
        let text = Uebergabe.liesMich(ordner: K.mappe, fcpxml: "D13.fcpxml", kameras: [.b, .c], ton: .d)
        let zeilen = text.split(separator: "\n")
        #expect(zeilen.count == 4)
        #expect(zeilen[3].contains("B, C"))
        #expect(zeilen[3].contains("nur der Ton von D"))
        #expect(zeilen[3].contains("stumm"))
        let ohneTon = Uebergabe.liesMich(ordner: K.mappe, fcpxml: "D13.fcpxml", kameras: [.b])
        #expect(ohneTon.contains("nur der Ton der Regie"))
    }
}
