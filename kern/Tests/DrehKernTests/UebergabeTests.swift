import Foundation
import Testing
@testable import DrehKern

/// Die Übergabe-Probe: kern/Tests/Proben/uebergabe/ (Eingabe von werkzeug/uebergabe_probe_erzeugen.mjs,
/// Soll-Mappe `Dreh_D13_2026-12-09/` und Soll-Schnittliste `schnittliste.json`).
enum UebergabeProbe {
    static let ordner: URL = Beispiele.ordner
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("kern")
        .appendingPathComponent("Tests")
        .appendingPathComponent("Proben")
        .appendingPathComponent("uebergabe")
    static let mappe = "Dreh_D13_2026-12-09"

    static func eingabe() throws -> UebergabeEingabe {
        try Kodierung.lesen(UebergabeEingabe.self, aus: Data(contentsOf: ordner.appendingPathComponent("eingabe.json")))
    }

    static func daten(_ pfad: String) throws -> Data {
        try Data(contentsOf: ordner.appendingPathComponent(mappe).appendingPathComponent(pfad))
    }

    /// Text ohne Windows-Zeilenenden (falls Git sie beim Auschecken setzt).
    static func text(_ daten: Data) -> String {
        String(decoding: daten, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
    }
}

/// Die drei Beispiel-Drehs aus `beispiele/dreh/` mit erfundenen Clips (je Dreh ein Clip, so lang wie der Dreh).
enum UebergabeBeispiel {
    static func drehs() throws -> [DrehMitEreignissen] {
        try ["teil_fuer_teil", "in_einem_durch", "nachdrehen"].map { try DrehBeispiele.mitEreignissen($0) }
    }

    static func clips() throws -> [Clip] {
        let l2 = try DrehBeispiele.dreh("teil_fuer_teil")
        let l3 = try DrehBeispiele.dreh("in_einem_durch")
        let l4 = try DrehBeispiele.dreh("nachdrehen")
        let g = DrehBeispiele.geraet
        return [
            Clip(drehId: l2.id, geraetId: g, dateiname: "D13_L02_D_001.mov", start: l2.start, dauerMs: 90_000),
            Clip(drehId: l3.id, geraetId: g, dateiname: "D13_L03_D_001.mov", start: l3.start, dauerMs: 372_000),
            Clip(drehId: l4.id, geraetId: g, dateiname: "D13_L04_D_001.mov", start: l4.start, dauerMs: 41_000),
        ]
    }

    static func eingabe(clips: [Clip]? = nil) throws -> UebergabeEingabe {
        UebergabeEingabe(videoKuerzel: "D13", plan: try DrehBeispiele.plan(), drehs: try drehs(), clips: try clips ?? self.clips())
    }

    static let l2 = "D13_L02_D_001.mov"
    static let l3 = "D13_L03_D_001.mov"
    static let l4 = "D13_L04_D_001.mov"

    /// Timeline-Marker an einem Bild (25 Bilder/s → 40 ms je Bild).
    static func aufBild(_ bild: Int, _ name: String, _ art: SchnittMarkerArt) -> SchnittMarker {
        SchnittMarker(stelleMs: bild * 40, name: name, art: art)
    }
}

@Suite("Übergabe: Schnittliste aus Takes und Mappe für Resolve")
struct UebergabeTests {
    typealias B = UebergabeBeispiel

    @Test("Drei Beispiel-Drehs: je Teil der beste Take ± 0,3 s, in der Reihenfolge des Plans")
    func stueckeAusDenDrehs() throws {
        let liste = try Uebergabe.schnittliste(B.eingabe())
        #expect(liste.stuecke == [
            Stueck(clip: B.l2, vonMs: 13_700, bisMs: 31_300, name: "1.1 Hook"),
            Stueck(clip: B.l2, vonMs: 30_700, bisMs: 66_300, name: "1.2 Stand nach Tag 12"),
            // Nachdreh ersetzt Take: „Drei Fehler“ war in L02 gut, in L03 kam ein späterer guter Take.
            Stueck(clip: B.l3, vonMs: 20_700, bisMs: 64_300, name: "2.1 Drei Fehler"),
            Stueck(clip: B.l3, vonMs: 65_700, bisMs: 120_300, name: "2.2 Der Riss"),
            Stueck(clip: B.l3, vonMs: 184_700, bisMs: 240_300, name: "2.3 Eigentlich ein Fehler"),
            // Unsicherer Vorschlag, von Hand ✓ → dieser Take.
            Stueck(clip: B.l3, vonMs: 241_700, bisMs: 300_300, name: "3.1 Form und Ofen"),
            Stueck(clip: B.l3, vonMs: 301_700, bisMs: 370_300, name: "3.2 Gießen"),
            // Nachdrehen: Take 2 (18–41 s); die Zugabe hinten endet am Clip-Ende (41 s).
            Stueck(clip: B.l4, vonMs: 17_700, bisMs: 41_000, name: "3.3 Warten"),
        ])
        #expect(liste.clips.map { $0.dateiname } == [B.l2, B.l3, B.l4])
        #expect(liste.bildrate == 25)
        #expect(liste.name == "D13 2026-12-10")
    }

    @Test("Drei Beispiel-Drehs: Teil-Marker, B-ROLL, Plan-Marker, FEHLT am Ende, Merken nur im verwendeten Take")
    func markerAusDenDrehs() throws {
        let liste = try Uebergabe.schnittliste(B.eingabe())
        #expect(liste.marker == [
            B.aufBild(0, "1.1 Hook", .teil),
            B.aufBild(440, "1.2 Stand nach Tag 12", .teil),
            // B-Roll ohne Take: am letzten Bild des Teils davor.
            B.aufBild(1329, "B-ROLL: Werkstatt am Morgen", .planMarker),
            B.aufBild(1330, "2.1 Drei Fehler", .teil),
            B.aufBild(2420, "2.2 Der Riss", .teil),
            // Stelle 2 s ab Beginn des Takes (66 s im Clip → 68 s = Bild 1700; Stück ab Bild 1643 an Platz 2420).
            B.aufBild(2477, "Riss nah zeigen", .planMarker),
            B.aufBild(3785, "2.3 Eigentlich ein Fehler", .teil),
            B.aufBild(5175, "3.1 Form und Ofen", .teil),
            B.aufBild(6640, "3.2 Gießen", .teil),
            // Plan-Marker ohne Stelle gehört an den Teil-Anfang; dort liegt schon der Teil-Marker → ein Bild weiter.
            B.aufBild(6641, "Ton-Marke vor dem Guss", .planMarker),
            B.aufBild(8355, "3.3 Warten", .teil),
            // Drei Teile ohne Take am Ende: FEHLT (mit ihren Plan-Markern) auf den letzten Bildern, in Plan-Reihenfolge.
            B.aufBild(8932, "FEHLT: Form öffnen", .fehlt),
            B.aufBild(8933, "FEHLT: Klingt sie?", .fehlt),
            B.aufBild(8934, "Klang der ersten Glocke einschneiden", .planMarker),
            B.aufBild(8935, "FEHLT: Morgen", .fehlt),
            B.aufBild(8936, "Abspann", .planMarker),
            // Merken bei 70 s in L02 liegt im ersetzten Take von „Drei Fehler“ → kein Marker; 95 s in L03 liegt im „Riss“.
            SchnittMarker(stelleMs: 95_000, name: "Merken", art: .merken, clip: B.l3),
        ])
        let plan = try Schnittplan(liste)
        #expect(plan.dauerBilder == 8937)
        let merken = try #require(plan.marker.first { $0.art == .merken })
        #expect(merken.stellen == [MarkerStelle(stueck: 4, bild: 3152)])
        // Je Bild höchstens ein Marker.
        let bilder = plan.marker.flatMap { $0.stellen.map(\.bild) }
        #expect(Set(bilder).count == bilder.count)
    }

    @Test("Zahlen der Mappe: 8 Teile, 3 fehlen, 3 Clips; Ordner nach dem Tag des letzten Drehs")
    func mappeAusDenDrehs() throws {
        let mappe = try Uebergabe.mappe(B.eingabe())
        #expect(mappe.ordner == "Dreh_D13_2026-12-10")
        #expect(mappe.teile == 8)
        #expect(mappe.fehlendeTeile == 3)
        #expect(mappe.clips == [B.l2, B.l3, B.l4])
        #expect(mappe.dateien.map(\.pfad) == [
            "D13.fcpxml", "erwartet.json", "LIESMICH.txt",
            "wort/D13_L02_D_001.json", "wort/D13_L03_D_001.json", "wort/D13_L04_D_001.json",
        ])
        let zahlen = Uebergabe.zahlen(mappe, clipBytes: [B.l2: 900_000_000, B.l3: 1_500_000_000, B.l4: 40_000_000])
        #expect(zahlen.teile == 8)
        #expect(zahlen.fehlendeTeile == 3)
        #expect(zahlen.clips == 3)
        #expect(zahlen.bytes == 2_440_000_000 + mappe.textBytes)
        #expect(zahlen.groesse == "2,4 GB")
    }

    @Test("Ton-Marke in jedem verwendeten Clip, auch außerhalb der Stücke; nicht in unbenutzten Clips")
    func tonMarken() throws {
        let probe = try UebergabeProbe.eingabe()
        let liste = try Uebergabe.schnittliste(probe)
        let ton = liste.marker.filter { $0.art == .tonMarke }
        #expect(ton.map { "\($0.clip ?? "") \($0.stelleMs)" } == [
            "D13_L02_D_001.mov 2000", "D13_L02_D_001.mov 28000",
            "D13_L02_D_002.mov 2000", "D13_L02_D_002.mov 22000",
            "D13_L02_D_003.mov 2000", "D13_L02_D_003.mov 34000",
        ])
        // Ohne verwendeten Take in Clip 3 fällt seine Ton-Marke weg, der Clip bleibt in der Mappe.
        var ohne = probe
        ohne.drehs[0].ereignisse = ohne.drehs[0].ereignisse.filter { $0.zeitMs < 70_000 }
        let kurz = try Uebergabe.schnittliste(ohne)
        #expect(!kurz.marker.contains { $0.clip == "D13_L02_D_003.mov" })
        #expect(kurz.clips.count == 3)
    }

    @Test("Zugabe: nie vor den Anfang und nie über das Ende des Clips")
    func zugabeAmRand() throws {
        let liste = try Uebergabe.schnittliste(UebergabeProbe.eingabe())
        let riss = try #require(liste.stuecke.first { $0.name == "2.2 Der Riss" })
        #expect(riss.vonMs == 9_700)
        #expect(riss.bisMs == 24_000)  // Take endet 23,9 s, Clip 24 s
        let eigentlich = try #require(liste.stuecke.first { $0.name == "2.3 Eigentlich ein Fehler" })
        #expect(eigentlich.vonMs == 0)  // Take beginnt am Clip-Anfang
        #expect(eigentlich.bisMs == 10_300)
    }

    @Test("Probe: die Schnittliste aus den Takes ist die Soll-Schnittliste")
    func probeSchnittliste() throws {
        let liste = try Uebergabe.schnittliste(UebergabeProbe.eingabe())
        let soll = try Kodierung.lesen(
            Schnittliste.self, aus: Data(contentsOf: UebergabeProbe.ordner.appendingPathComponent("schnittliste.json")))
        #expect(liste.stuecke == soll.stuecke)
        #expect(liste.marker == soll.marker)
        #expect(liste == soll)
    }

    @Test("Probe: die Mappe ist Datei für Datei die Soll-Mappe Dreh_D13_2026-12-09")
    func probeMappe() throws {
        let mappe = try Uebergabe.mappe(UebergabeProbe.eingabe())
        #expect(mappe.ordner == UebergabeProbe.mappe)
        #expect(mappe.clips == ["D13_L02_D_001.mov", "D13_L02_D_002.mov", "D13_L02_D_003.mov"])
        #expect(mappe.teile == 6)
        #expect(mappe.fehlendeTeile == 5)
        var datei: [String: Data] = [:]
        for d in mappe.dateien { datei[d.pfad] = d.inhalt }

        let fcpxmlIst = try #require(datei["D13.fcpxml"])
        let fcpxmlSoll = try UebergabeProbe.daten("D13.fcpxml")
        #expect(UebergabeProbe.text(fcpxmlIst) == UebergabeProbe.text(fcpxmlSoll))
        let erwartetIst = try #require(datei["erwartet.json"])
        let erwartet = try Kodierung.lesen(Erwartet.self, aus: erwartetIst)
        let erwartetSoll = try Kodierung.lesen(Erwartet.self, aus: UebergabeProbe.daten("erwartet.json"))
        #expect(erwartet == erwartetSoll)
        let liesIst = try #require(datei["LIESMICH.txt"])
        let liesSoll = try UebergabeProbe.daten("LIESMICH.txt")
        #expect(UebergabeProbe.text(liesIst) == UebergabeProbe.text(liesSoll))
        for name in ["D13_L02_D_001", "D13_L02_D_002", "D13_L02_D_003"] {
            let pfad = "wort/\(name).json"
            let istDaten = try #require(datei[pfad])
            let ist = try Kodierung.lesen(WortDatei.self, aus: istDaten)
            let soll = try Kodierung.lesen(WortDatei.self, aus: UebergabeProbe.daten(pfad))
            #expect(ist == soll)
        }
        let wortDaten = try #require(datei["wort/D13_L02_D_001.json"])
        let wort = try Kodierung.lesen(WortDatei.self, aus: wortDaten)
        #expect(wort.sprache == "en")
        #expect(wort.woerter.count == 5)
    }

    @Test("LIESMICH.txt: drei Sätze – Ordner kopieren, in Resolve importieren, Sony an der Ton-Marke anlegen")
    func liesMich() {
        let text = Uebergabe.liesMich(ordner: "Dreh_D13_2026-12-10", fcpxml: "D13.fcpxml")
        let zeilen = text.split(separator: "\n")
        #expect(zeilen.count == 3)
        #expect(zeilen[0].contains("Dreh_D13_2026-12-10"))
        #expect(zeilen[1].contains("D13.fcpxml"))
        #expect(zeilen[2].contains("Ton-Marke"))
    }

    @Test("Marker verteilen: feste bleiben, andere rücken auf das nächste freie Bild, am Ende rückwärts")
    func verteilen() {
        func w(_ bild: Int, fest: Bool = false) -> MarkerWunsch {
            MarkerWunsch(name: "m", art: .planMarker, bild: bild, fest: fest)
        }
        #expect(Uebergabe.verteilen([w(5), w(5, fest: true), w(5)], dauer: 100, belegt: []) == [6, 5, 7])
        #expect(Uebergabe.verteilen([w(9), w(9), w(9)], dauer: 10, belegt: []) == [7, 8, 9])
        #expect(Uebergabe.verteilen([w(3)], dauer: 10, belegt: [3, 4]) == [5])
        #expect(Uebergabe.verteilen([w(9)], dauer: 10, belegt: [9]) == [8])
    }

    @Test("Fehler: falsches Kürzel, fremder Clip-Name, verschiedene Bildraten, Take ohne Clip, nichts gedreht")
    func fehler() throws {
        var eingabe = try B.eingabe()
        eingabe.videoKuerzel = "d13"
        #expect(throws: ExportFehler.kuerzelUngueltig("d13")) { try Uebergabe.schnittliste(eingabe) }

        // Ein falsch benannter Clip bricht die Übergabe nicht ab: er bleibt draußen, der Teil wird „FEHLT“ (BefundeFK3CTests).
        var clips = try B.clips()
        clips[0].dateiname = "IMG_0001.mov"
        #expect((try? Uebergabe.schnittliste(B.eingabe(clips: clips))) != nil)

        clips = try B.clips()
        clips[1].bildrate = 30
        #expect(throws: ExportFehler.bildratenVerschieden(clips[1].dateiname)) {
            try Uebergabe.schnittliste(B.eingabe(clips: clips))
        }

        // Fehlt die Datei zu einem Take, bricht die Übergabe nicht ab: der Teil wird „FEHLT“ (BefundeFEXTests).
        clips = try B.clips()
        clips.removeLast()
        #expect((try? Uebergabe.schnittliste(B.eingabe(clips: clips))) != nil)

        // Material-Clips gehören nicht zum Video.
        clips = try B.clips()
        clips.append(Clip(drehId: clips[0].drehId, geraetId: DrehBeispiele.geraet, dateiname: "M_2026-12-10_D_001.mov",
                          start: clips[0].start, dauerMs: 5000, ziel: .material))
        let mitMaterial = try Uebergabe.schnittliste(B.eingabe(clips: clips))
        #expect(mitMaterial.clips.count == 3)

        let leer = UebergabeEingabe(videoKuerzel: "D13", plan: try DrehBeispiele.plan(), drehs: [DrehMitEreignissen](), clips: [])
        #expect(throws: ExportFehler.keineClips) { try Uebergabe.schnittliste(leer) }
    }

    @Test("Platz: verschobene Clips brauchen nur Text-Dateien und Reserve; Größe für die Anzeige")
    func platz() throws {
        let mappe = try Uebergabe.mappe(B.eingabe())
        let bytes: [String: Int64] = [B.l2: 900_000_000, B.l3: 1_500_000_000, B.l4: 40_000_000]
        #expect(Uebergabe.platzNoetig(mappe, clipBytes: bytes, verschieben: true) == mappe.textBytes + Uebergabe.reserveBytes)
        #expect(Uebergabe.platzNoetig(mappe, clipBytes: bytes, verschieben: false)
            == mappe.textBytes + Uebergabe.reserveBytes + 2_440_000_000)
        #expect(Uebergabe.groesseText(0) == "0 KB")
        #expect(Uebergabe.groesseText(840_000) == "840 KB")
        #expect(Uebergabe.groesseText(37_400_000) == "37 MB")
        #expect(Uebergabe.groesseText(2_449_999_999) == "2,4 GB")
        #expect(Uebergabe.groesseText(2_450_000_000) == "2,5 GB")
    }
}
