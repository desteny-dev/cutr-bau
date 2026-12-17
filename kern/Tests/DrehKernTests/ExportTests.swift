import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import Testing
@testable import DrehKern

/// Die Beispiel-Schnittliste `beispiele/export/schnittliste.json`.
enum ExportBeispiel {
    static let datei: URL = Beispiele.ordner
        .deletingLastPathComponent()
        .appendingPathComponent("export")
        .appendingPathComponent("schnittliste.json")

    static func liste() throws -> Schnittliste {
        try Kodierung.lesen(Schnittliste.self, aus: Data(contentsOf: datei))
    }
}

/// Liest eine FCPXML zurück: alle Elemente mit ihren Attributen, in Reihenfolge, mit Eltern-Pfad.
final class XMLLeser: NSObject, XMLParserDelegate {
    struct Element {
        var name: String
        var attribute: [String: String]
        /// Namen der Eltern, außen zuerst.
        var pfad: [String]
    }

    private(set) var elemente: [Element] = []
    private var stapel: [String] = []
    private(set) var fehler: Error?

    static func lesen(_ text: String) -> XMLLeser {
        let leser = XMLLeser()
        let parser = XMLParser(data: Data(text.utf8))
        parser.delegate = leser
        if !parser.parse() {
            leser.fehler = parser.parserError ?? ExportFehler.keineStuecke
        }
        return leser
    }

    func parser(
        _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
        qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]
    ) {
        elemente.append(Element(name: elementName, attribute: attributeDict, pfad: stapel))
        stapel.append(elementName)
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        stapel.removeLast()
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        fehler = parseError
    }

    func alle(_ name: String, unter eltern: String? = nil) -> [Element] {
        elemente.filter { $0.name == name && (eltern == nil || $0.pfad.last == eltern) }
    }
}

/// Liest eine FCPXML-Zeit `n/25s` oder `0s` als Bilder; nil, wenn sie kein ganzes Bild bei dieser Bildrate ist.
func bilder(_ zeit: String?, bildrate: Int) -> Int? {
    guard let zeit, zeit.hasSuffix("s") else { return nil }
    let ohne = zeit.dropLast()
    if ohne == "0" { return 0 }
    let teile = ohne.split(separator: "/")
    guard teile.count == 2, let zaehler = Int(teile[0]), let nenner = Int(teile[1]), nenner == bildrate else { return nil }
    return zaehler
}

@Suite("Export: Schnittliste → FCPXML und erwartet.json")
struct ExportTests {
    // MARK: Rundung

    @Test("Millisekunden werden auf das nächste ganze Bild gerundet, die Hälfte nach oben")
    func rundung() {
        #expect(Bilder.aus(ms: 0, bildrate: 25) == 0)
        #expect(Bilder.aus(ms: 19, bildrate: 25) == 0)
        #expect(Bilder.aus(ms: 20, bildrate: 25) == 1)  // genau ein halbes Bild
        #expect(Bilder.aus(ms: 59, bildrate: 25) == 1)
        #expect(Bilder.aus(ms: 60, bildrate: 25) == 2)
        #expect(Bilder.aus(ms: 3000, bildrate: 25) == 75)
        #expect(Bilder.aus(ms: 11_400, bildrate: 25) == 285)
        #expect(Bilder.aus(ms: 5200, bildrate: 25) == 130)
        #expect(Bilder.aus(ms: 1000, bildrate: 30) == 30)
        #expect(Bilder.aus(ms: 16, bildrate: 30) == 0)  // 0,48 Bild
        #expect(Bilder.aus(ms: 17, bildrate: 30) == 1)  // 0,51 Bild
        #expect(Bilder.aus(ms: 3_600_000, bildrate: 50) == 180_000)
        #expect(Bilder.ms(bild: 75, bildrate: 25) == 3000)
    }

    @Test("Die Länge eines Stücks entsteht aus den gerundeten Enden, damit Stücke lückenlos passen")
    func laengeAusGerundetenEnden() throws {
        // 0,020–0,059 s: beide Enden runden auf Bild 1 → 0 Bilder, das Stück ist leer.
        let leer = Schnittliste(
            name: "x", clips: [clip("D13_L02_D_001.mov", 10_000)],
            stuecke: [Stueck(clip: "D13_L02_D_001.mov", vonMs: 20, bisMs: 59, name: "a")])
        #expect(throws: ExportFehler.stueckLeer(1)) { try Schnittplan(leer) }
        // 0,019–0,060 s: Bild 0 bis 2.
        let plan = try Schnittplan(Schnittliste(
            name: "x", clips: [clip("D13_L02_D_001.mov", 10_000)],
            stuecke: [Stueck(clip: "D13_L02_D_001.mov", vonMs: 19, bisMs: 60, name: "a")]))
        #expect(plan.stuecke[0].quelleVon == 0)
        #expect(plan.stuecke[0].laenge == 2)
    }

    // MARK: Dateinamen

    @Test("Feste Dateinamen: D13_L02_D_001.mov")
    func dateinamen() throws {
        let name = try #require(Clipname(videoKuerzel: "D13", drehNummer: 2, geraet: .d, nummer: 1))
        #expect(name.text == "D13_L02_D_001.mov")
        #expect(name.ohneEndung == "D13_L02_D_001")
        #expect(Clipname(videoKuerzel: "WL4", drehNummer: 12, geraet: .a, nummer: 123)?.text == "WL4_L12_A_123.mov")
        // Zurücklesen
        let gelesen = try #require(Clipname(text: "D13_L02_D_001.mov"))
        #expect(gelesen == name)
        // Was der Regel nicht folgt
        #expect(Clipname(videoKuerzel: "d13", drehNummer: 2, geraet: .d, nummer: 1) == nil)
        #expect(Clipname(videoKuerzel: "D", drehNummer: 2, geraet: .d, nummer: 1) == nil)
        #expect(Clipname(videoKuerzel: "ABCD1", drehNummer: 2, geraet: .d, nummer: 1) == nil)
        #expect(Clipname(videoKuerzel: "D13", drehNummer: 100, geraet: .d, nummer: 1) == nil)
        #expect(Clipname(videoKuerzel: "D13", drehNummer: 2, geraet: .d, nummer: 1000) == nil)
        for falsch in ["C0001.MP4", "D13_L2_D_001.mov", "D13_L02_E_001.mov", "D13_L02_D_01.mov", "D13_L02_D_001.mp4", "D13_L02_D_001"] {
            #expect(Clipname(text: falsch) == nil, "\(falsch)")
        }
    }

    @Test("Die Dateinamen der Beispiel-Daten folgen der Regel")
    func dateinamenDerBeispiele() throws {
        for clip in try ExportBeispiel.liste().clips {
            let name = try #require(Clipname(text: clip.dateiname))
            #expect(name.text == clip.dateiname)
            #expect(name.geraet == clip.geraet)
        }
        for clip in try Beispiele.alle(Clip.self, "clip") {
            #expect(Clipname(text: clip.dateiname)?.text == clip.dateiname, "\(clip.dateiname)")
        }
    }

    // MARK: Beispiel aus dem Auftrag

    @Test("Beispiel: drei Stücke mit 210, 175 und 175 Bildern an den Plätzen 0, 210 und 385; das erste ab Bild 75")
    func beispielInBildern() throws {
        let plan = try Schnittplan(ExportBeispiel.liste())
        #expect(plan.stuecke.map(\.laenge) == [210, 175, 175])
        #expect(plan.stuecke.map(\.platz) == [0, 210, 385])
        #expect(plan.stuecke.map(\.quelleVon) == [75, 375, 50])
        #expect(plan.stuecke.map(\.quelleBis) == [285, 550, 225])
        #expect(plan.dauerBilder == 560)
        #expect(plan.clips.map(\.dauerBilder) == [750, 600, 900])

        let marker = Dictionary(uniqueKeysWithValues: plan.marker.map { ($0.name, $0) })
        let teil = try #require(marker["Teil 1 · Hook"])
        #expect(teil.stellen == [MarkerStelle(stueck: 1, bild: 0)])
        #expect(teil.bildImClip == 75)
        let merken = try #require(marker["Merken"])
        #expect(merken.stellen == [MarkerStelle(stueck: 1, bild: 130)])
        #expect(merken.bildImClip == 205)
        // Ton-Marke bei 2,000 s im Clip 001: vor dem ersten Stück, also auf der Timeline nicht zu sehen.
        let ton = try #require(marker["Ton-Marke"])
        #expect(ton.ort == .clip)
        #expect(ton.clip == "D13_L02_D_001.mov")
        #expect(ton.bildImClip == 50)
        #expect(ton.stellen.isEmpty)
    }

    @Test("erwartet.json passt zur Schnittliste")
    func erwartetPasst() throws {
        let liste = try ExportBeispiel.liste()
        let (_, daten) = try Export.dateien(liste)
        let erwartet = try Kodierung.lesen(Erwartet.self, aus: daten)
        #expect(erwartet.fcpxmlFassung == "1.10")
        #expect(erwartet.bildrate == 25)
        #expect(erwartet.fehlendeMedien == 0)
        #expect(erwartet.dauerBilder == 560)
        #expect(erwartet.clips.map(\.dateiname) == liste.clips.map(\.dateiname))
        #expect(erwartet.clips.map(\.name) == ["D13_L02_D_001", "D13_L02_D_002", "D13_L02_D_003"])
        #expect(erwartet.stuecke.count == liste.stuecke.count)
        for (soll, stueck) in zip(liste.stuecke, erwartet.stuecke) {
            #expect(stueck.clip == soll.clip)
            #expect(stueck.name == soll.name)
            #expect(stueck.quelleVon == soll.vonMs / 40)
            #expect(stueck.quelleBis == soll.bisMs / 40)
            #expect(stueck.laenge == stueck.quelleBis - stueck.quelleVon)
        }
        // Lückenlos: jedes Stück beginnt, wo das vorige endet.
        var platz = 0
        for stueck in erwartet.stuecke {
            #expect(stueck.platz == platz)
            platz += stueck.laenge
        }
        #expect(platz == erwartet.dauerBilder)
        #expect(erwartet.marker.map(\.name) == ["Teil 1 · Hook", "Merken", "Ton-Marke"])
        #expect(erwartet.marker.map(\.bild) == [0, 130, nil])
        #expect(erwartet.marker.map(\.bildImClip) == [75, 205, 50])
        #expect(erwartet.marker.map(\.ort) == ["timeline", "timeline", "clip"])

        // Im JSON: Felder deutsch mit Unterstrich, keine null.
        let text = String(decoding: daten, as: UTF8.self)
        #expect(!text.contains("null"))
        #expect(text.contains("\"quelle_von\""))
        #expect(text.contains("\"bild_im_clip\""))
    }

    // MARK: FCPXML

    @Test("Die FCPXML ist gültiges XML in Fassung 1.10")
    func gueltigesXML() throws {
        let text = FCPXML.text(try Schnittplan(ExportBeispiel.liste()))
        #expect(text.hasPrefix(#"<?xml version="1.0" encoding="UTF-8"?>"#))
        let leser = XMLLeser.lesen(text)
        #expect(leser.fehler == nil)
        let wurzel = try #require(leser.elemente.first)
        #expect(wurzel.name == "fcpxml")
        #expect(wurzel.attribute["version"] == "1.10")
        let format = try #require(leser.alle("format").first)
        #expect(format.attribute["frameDuration"] == "1/25s")
        #expect(format.attribute["width"] == "1920")
        #expect(format.attribute["height"] == "1080")
        #expect(format.attribute["name"] == "FFVideoFormat1080p25")
        #expect(leser.alle("asset").count == 3)
        #expect(leser.alle("media-rep", unter: "asset").map { $0.attribute["src"] } == [
            "D13_L02_D_001.mov", "D13_L02_D_002.mov", "D13_L02_D_003.mov",
        ])
        #expect(leser.alle("project").count == 1)
        #expect(leser.alle("sequence").first?.attribute["duration"] == "560/25s")
    }

    @Test("Alle Zeiten in der FCPXML sind ganze Bilder, geschrieben als n/25s")
    func zeitenSindGanzeBilder() throws {
        let text = FCPXML.text(try Schnittplan(ExportBeispiel.liste()))
        let leser = XMLLeser.lesen(text)
        var gezaehlt = 0
        for element in leser.elemente {
            for schluessel in ["offset", "start", "duration", "tcStart"] {
                guard let wert = element.attribute[schluessel] else { continue }
                #expect(bilder(wert, bildrate: 25) != nil, "\(element.name) \(schluessel)=\(wert)")
                if wert != "0s" { #expect(wert.hasSuffix("/25s")) }
                gezaehlt += 1
            }
        }
        #expect(gezaehlt > 20)
        #expect(FCPXML.zeit(75, bildrate: 25) == "75/25s")
        #expect(FCPXML.zeit(0, bildrate: 25) == "0s")
        #expect(FCPXML.zeit(30, bildrate: 30) == "30/30s")
    }

    @Test("Stücke und Marker in der FCPXML stimmen mit erwartet.json überein")
    func fcpxmlGegenErwartet() throws {
        let (fcpxml, daten) = try Export.dateien(ExportBeispiel.liste())
        let erwartet = try Kodierung.lesen(Erwartet.self, aus: daten)
        let leser = XMLLeser.lesen(fcpxml)
        #expect(leser.fehler == nil)

        var assetName: [String: String] = [:]
        for asset in leser.alle("asset") {
            assetName[asset.attribute["id"] ?? ""] = asset.attribute["name"]
        }
        let stuecke = leser.alle("asset-clip", unter: "spine")
        #expect(stuecke.count == erwartet.stuecke.count)
        for (element, soll) in zip(stuecke, erwartet.stuecke) {
            let start = try #require(bilder(element.attribute["start"], bildrate: 25))
            let dauer = try #require(bilder(element.attribute["duration"], bildrate: 25))
            let platz = try #require(bilder(element.attribute["offset"], bildrate: 25))
            #expect(start == soll.quelleVon)
            #expect(start + dauer == soll.quelleBis)
            #expect(dauer == soll.laenge)
            #expect(platz == soll.platz)
            #expect(assetName[element.attribute["ref"] ?? ""].map { $0 + ".mov" } == soll.clip)
        }
        #expect(stuecke.map { bilder($0.attribute["duration"], bildrate: 25) } == [210, 175, 175])
        #expect(stuecke.map { bilder($0.attribute["offset"], bildrate: 25) } == [0, 210, 385])
        #expect(bilder(stuecke.first?.attribute["start"], bildrate: 25) == 75)

        // Marker im ersten Stück: Teil bei Bild 75 im Clip (Timeline 0), Merken bei 205 (Timeline 130).
        let imSpine = leser.alle("marker", unter: "asset-clip").filter { $0.pfad.contains("spine") }
        #expect(imSpine.map { $0.attribute["value"] } == ["Teil 1 · Hook", "Merken"])
        #expect(imSpine.map { bilder($0.attribute["start"], bildrate: 25) } == [75, 205])
        #expect(imSpine.map { $0.attribute["duration"] } == ["1/25s", "1/25s"])
        // Ton-Marke am Clip im Ereignis, bei Bild 50.
        let imEreignis = leser.alle("marker", unter: "asset-clip").filter { !$0.pfad.contains("spine") }
        #expect(imEreignis.map { $0.attribute["value"] } == ["Ton-Marke"])
        #expect(imEreignis.map { bilder($0.attribute["start"], bildrate: 25) } == [50])
        #expect(imEreignis.first?.attribute["note"] == "Ton-Marke")
    }

    @Test("Eine Ton-Marke im Schnitt steht an jedem Stück, in dem sie zu sehen ist, und am Clip im Ereignis")
    func clipMarkerImSchnitt() throws {
        var liste = try ExportBeispiel.liste()
        liste.marker = [SchnittMarker(stelleMs: 20_000, name: "Ton-Marke", art: .tonMarke, clip: "D13_L02_D_001.mov")]
        let plan = try Schnittplan(liste)
        // 20 s = Bild 500 im Clip 001 → Stück 2 (375..<550), Timeline 210 + 125 = 335.
        #expect(plan.marker[0].stellen == [MarkerStelle(stueck: 2, bild: 335)])
        let leser = XMLLeser.lesen(FCPXML.text(plan))
        let marker = leser.alle("marker")
        #expect(marker.count == 2)
        #expect(marker.allSatisfy { bilder($0.attribute["start"], bildrate: 25) == 500 })
    }

    @Test("Ein Marker „Fehlt“ ist ein offener Aufgaben-Marker; ein Marker genau am Ende liegt auf dem letzten Bild")
    func fehltMarker() throws {
        var liste = try ExportBeispiel.liste()
        liste.marker = [SchnittMarker(stelleMs: 22_400, name: "FEHLT: Teil 4", art: .fehlt)]
        let plan = try Schnittplan(liste)
        #expect(plan.marker[0].stellen == [MarkerStelle(stueck: 3, bild: 559)])
        #expect(plan.marker[0].bildImClip == 224)
        let leser = XMLLeser.lesen(FCPXML.text(plan))
        let marker = try #require(leser.alle("marker").first)
        #expect(marker.attribute["completed"] == "0")
        #expect(marker.attribute["note"] == "Fehlt")
        #expect(marker.attribute["value"] == "FEHLT: Teil 4")
    }

    @Test("Sonderzeichen in Namen werden für XML maskiert")
    func maskieren() throws {
        var liste = try ExportBeispiel.liste()
        liste.name = #"Tom & "Jerry" <1>"#
        liste.marker = [SchnittMarker(stelleMs: 0, name: "Plan's B-Roll & Overlay", art: .planMarker)]
        let text = FCPXML.text(try Schnittplan(liste))
        let leser = XMLLeser.lesen(text)
        #expect(leser.fehler == nil)
        #expect(leser.alle("project").first?.attribute["name"] == #"Tom & "Jerry" <1>"#)
        #expect(leser.alle("marker").first?.attribute["value"] == "Plan's B-Roll & Overlay")
        #expect(leser.alle("marker").first?.attribute["note"] == "Plan-Marker")
    }

    @Test("Mit Clip-Ordner steht eine volle Datei-Adresse in der FCPXML")
    func medienOrdner() {
        #expect(FCPXML.quelle("D13_L02_D_001.mov", medienOrdner: nil) == "D13_L02_D_001.mov")
        #expect(FCPXML.quelle("D13_L02_D_001.mov", medienOrdner: #"C:\Dreh\D13 Probe"#)
            == "file:///C:/Dreh/D13%20Probe/D13_L02_D_001.mov")
        #expect(FCPXML.quelle("D13_L02_D_001.mov", medienOrdner: "C:/Dreh/")
            == "file:///C:/Dreh/D13_L02_D_001.mov")
        #expect(FCPXML.quelle("D13_L02_D_001.mov", medienOrdner: "/Volumes/Dreh")
            == "file:///Volumes/Dreh/D13_L02_D_001.mov")
    }

    // MARK: Fehler

    @Test("Fehlerhafte Schnittlisten werden mit Grund abgelehnt")
    func fehler() throws {
        let gut = try ExportBeispiel.liste()
        var liste = gut
        liste.bildrate = 0
        #expect(throws: ExportFehler.bildrateUngueltig(0)) { try Schnittplan(liste) }
        liste = gut
        liste.stuecke = []
        #expect(throws: ExportFehler.keineStuecke) { try Schnittplan(liste) }
        liste = gut
        liste.clips.append(gut.clips[0])
        #expect(throws: ExportFehler.clipDoppelt("D13_L02_D_001.mov")) { try Schnittplan(liste) }
        liste = gut
        liste.clips[0].geraet = .a
        #expect(throws: ExportFehler.geraetPasstNicht("D13_L02_D_001.mov")) { try Schnittplan(liste) }
        liste = gut
        liste.stuecke[1].clip = "D13_L02_D_009.mov"
        #expect(throws: ExportFehler.clipUnbekannt("D13_L02_D_009.mov")) { try Schnittplan(liste) }
        liste = gut
        liste.stuecke[2].bisMs = 24_100  // Clip 002 ist 24 s lang
        #expect(throws: ExportFehler.stueckAusserhalb(3)) { try Schnittplan(liste) }
        liste = gut
        liste.stuecke[0].bisMs = 3000
        #expect(throws: ExportFehler.stueckLeer(1)) { try Schnittplan(liste) }
        liste = gut
        liste.marker.append(SchnittMarker(stelleMs: 22_500, name: "zu spät", art: .merken))
        #expect(throws: ExportFehler.markerAusserhalb("zu spät")) { try Schnittplan(liste) }
        liste = gut
        liste.marker.append(SchnittMarker(stelleMs: 31_000, name: "nach dem Clip", art: .tonMarke, clip: "D13_L02_D_001.mov"))
        #expect(throws: ExportFehler.markerAusserhalb("nach dem Clip")) { try Schnittplan(liste) }
        // Ein fremder Name (Sony) ist erlaubt; das Gerät wird dann nicht am Namen geprüft.
        liste = gut
        liste.clips.append(SchnittClip(dateiname: "C0001.MP4", dauerMs: 31_700, start: gut.clips[0].start, geraet: .a))
        #expect(throws: Never.self) { try Schnittplan(liste) }
    }

    @Test("Die Schnittliste liest und schreibt dieselben Felder wie das Beispiel")
    func schnittlisteRundreise() throws {
        let daten = try Data(contentsOf: ExportBeispiel.datei)
        let liste = try Kodierung.lesen(Schnittliste.self, aus: daten)
        #expect(liste.clips.count == 3)
        #expect(liste.marker.last?.art == .tonMarke)
        #expect(try Beispiele.kanonisch(Kodierung.schreiben(liste)) == Beispiele.kanonisch(daten))
    }

    private func clip(_ name: String, _ dauerMs: Int) -> SchnittClip {
        SchnittClip(dateiname: name, dauerMs: dauerMs, start: Zeitpunkt(millisekunden: 0), geraet: .d)
    }
}
