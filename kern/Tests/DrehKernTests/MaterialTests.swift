import Foundation
import Testing
@testable import DrehKern

@Suite("Material: Daten-Format und Prüf-Regeln")
struct MaterialPruefTests {
    private func rundlauf<T: Codable>(_ typ: T.Type, _ ding: String) throws -> Int {
        let dateien = try MaterialBeispiele.dateien(ding)
        for datei in dateien {
            let original = try Data(contentsOf: datei)
            let neu = try Kodierung.schreiben(try Kodierung.lesen(typ, aus: original))
            let gleich = try Beispiele.kanonisch(original) == Beispiele.kanonisch(neu)
            #expect(gleich, "Rundlauf verändert \(ding)/\(datei.lastPathComponent)")
        }
        return dateien.count
    }

    @Test("Jede Datei der Beispiel-Sammlung übersteht Lesen und Schreiben unverändert", arguments: MaterialBeispiele.dinge)
    func rundlaufBeispielSammlung(ding: String) throws {
        let anzahl: Int
        switch ding {
        case "material": anzahl = try rundlauf(Material.self, ding)
        case "material_ordner": anzahl = try rundlauf(MaterialOrdner.self, ding)
        case "dreh": anzahl = try rundlauf(Dreh.self, ding)
        case "clip": anzahl = try rundlauf(Clip.self, ding)
        case "geraet": anzahl = try rundlauf(Geraet.self, ding)
        default:
            Issue.record("Unbekanntes Ding \(ding)")
            return
        }
        #expect(anzahl > 0)
    }

    @Test("Beispiel-Sammlung: 40 Sounds (+1 im Papierkorb), 15 B-Roll, 8 Bilder, 5 Clips, 6 Ordner – alle ohne Fehler")
    func beispielSammlungGueltig() throws {
        let material = try MaterialBeispiele.material()
        let ordner = try MaterialBeispiele.ordnerListe()
        let aktiv = material.filter { $0.geloeschtAm == nil }
        #expect(aktiv.filter { $0.bereich == .sounds }.count == 40)
        #expect(material.filter { $0.bereich == .sounds }.count == 41)
        #expect(aktiv.filter { $0.bereich == .bRoll }.count == 15)
        #expect(aktiv.filter { $0.bereich == .bilder }.count == 8)
        #expect(aktiv.filter { $0.bereich == .clips }.count == 5)
        #expect(ordner.count == 6)
        for m in material {
            #expect(MaterialPruefung.fehler(m, ordner: ordner) == [], "\(m.name)")
        }
        for o in ordner {
            #expect(MaterialPruefung.fehler(o, alle: ordner) == [], "\(o.name)")
        }
    }

    @Test("Fehlende Angaben werden weggelassen; liegt_auf kennt Geräte und „pc“")
    func fehlendeAngabenWeggelassen() throws {
        let bild = MaterialProbe.bild()
        let json = try #require(try JSONSerialization.jsonObject(with: Kodierung.schreiben(bild)) as? [String: Any])
        for feld in ["ordner_id", "sound_art", "dauer_ms", "clip_id", "vorschau_bild", "wellenform", "geloescht_am"] {
            #expect(json[feld] == nil, "\(feld) müsste fehlen")
        }
        #expect(json["liegt_auf"] as? [String] == ["pc"])
        #expect(json["herkunft"] as? String == "import")
        #expect(MaterialOrt(text: "pc") == .pc)
        #expect(MaterialOrt(text: MaterialProbe.geraet.text) == .geraet(MaterialProbe.geraet))
        #expect(MaterialOrt(text: "PC") == nil)
        #expect(throws: (any Error).self) {
            try Kodierung.lesen([MaterialOrt].self, aus: Data(#"["handy"]"#.utf8))
        }
    }

    @Test("Bild ohne Maße und Bild mit Dauer sind Fehler")
    func bildRegeln() {
        var bild = MaterialProbe.bild()
        #expect(MaterialPruefung.fehler(bild) == [])
        bild.breite = nil
        #expect(MaterialPruefung.fehler(bild) == [.bildOhneMasse])
        bild = MaterialProbe.bild()
        bild.dauerMs = 4000
        #expect(MaterialPruefung.fehler(bild) == [.dauerBeiBild])
        bild = MaterialProbe.bild(breite: 0)
        #expect(MaterialPruefung.fehler(bild) == [.masseNichtPositiv])
    }

    @Test("Sound mit Maßen und Sound ohne Dauer sind Fehler")
    func soundRegeln() {
        var sound = MaterialProbe.sound()
        #expect(MaterialPruefung.fehler(sound) == [])
        sound.breite = 100
        sound.hoehe = 100
        #expect(MaterialPruefung.fehler(sound) == [.soundMitMassen])
        sound = MaterialProbe.sound()
        sound.dauerMs = nil
        #expect(MaterialPruefung.fehler(sound) == [.soundOhneDauer])
        sound = MaterialProbe.sound(ms: -1)
        #expect(MaterialPruefung.fehler(sound) == [.dauerNegativ])
    }

    @Test("Clips und B-Roll brauchen Dauer und Maße")
    func videoRegeln() {
        #expect(MaterialPruefung.fehler(MaterialProbe.video(.clips)) == [])
        #expect(MaterialPruefung.fehler(MaterialProbe.video(.bRoll, ms: nil)) == [.ohneDauer])
        var ohneMasse = MaterialProbe.video()
        ohneMasse.hoehe = nil
        #expect(MaterialPruefung.fehler(ohneMasse) == [.ohneMasse])
    }

    @Test("Sound-Art und Wellenform gibt es nur bei Sounds")
    func nurBeiSounds() {
        var bild = MaterialProbe.bild()
        bild.soundArt = .effekt
        bild.wellenform = Array(repeating: 10, count: 60)
        #expect(MaterialPruefung.fehler(bild) == [.soundArtNurBeiSounds, .wellenformNurBeiSounds])
    }

    @Test("Wellenform: genau 60 Werte, jeder 0–100")
    func wellenform() {
        var sound = MaterialProbe.sound()
        sound.wellenform = Array(repeating: 10, count: 59)
        #expect(MaterialPruefung.fehler(sound) == [.wellenformNicht60Werte(anzahl: 59)])
        sound.wellenform = Array(repeating: 10, count: 59) + [101]
        #expect(MaterialPruefung.fehler(sound) == [.wellenformWertAusserhalb(wert: 101)])
        sound.wellenform = nil
        #expect(MaterialPruefung.fehler(sound) == [])
    }

    @Test("Vorschau-Bild: JPEG als Base64, höchstens 20 480 Bytes")
    func vorschau() {
        var bild = MaterialProbe.bild()
        bild.vorschauBild = "/9j/" + String(repeating: "A", count: 27_303) + "="
        #expect(MaterialPruefung.base64Bytes(bild.vorschauBild!) == 20_480)
        #expect(MaterialPruefung.fehler(bild) == [])
        bild.vorschauBild = "/9j/" + String(repeating: "A", count: 27_304)
        #expect(MaterialPruefung.fehler(bild) == [.vorschauZuGross(bytes: 20_481)])
        bild.vorschauBild = "iVBORw0KGgo="
        #expect(MaterialPruefung.fehler(bild) == [.vorschauKeinJPEG])
    }

    @Test("Tag-Regeln: klein, ein bis zwei Wörter, höchstens 24 Zeichen, ohne Dopplung, höchstens 12")
    func tagRegeln() {
        #expect(TagRegel.fehler("feuer") == [])
        #expect(TagRegel.fehler("e-gitarre") == [])
        #expect(TagRegel.fehler("tür zu") == [])
        #expect(TagRegel.fehler(String(repeating: "x", count: 24)) == [])
        #expect(TagRegel.fehler("Feuer") == [.tagNichtKlein("Feuer")])
        #expect(TagRegel.fehler("feuer im ofen") == [.tagMehrAlsZweiWoerter("feuer im ofen")])
        #expect(TagRegel.fehler("abcdefghijklmnopqrstuvwxy") == [.tagZuLang("abcdefghijklmnopqrstuvwxy")])
        #expect(TagRegel.fehler("") == [.tagLeer])
        #expect(TagRegel.fehler("feuer  holz") == [.tagLeerraum("feuer  holz")])
        #expect(TagRegel.fehler(" feuer") == [.tagLeerraum(" feuer")])
        #expect(TagRegel.fehler("feuer\tholz") == [.tagLeerraum("feuer\tholz")])
        #expect(TagRegel.normal("  Lager   Feuer ") == "lager feuer")
        #expect(TagRegel.normal("ein zwei drei") == nil)

        let zwoelf = (1...12).map { "tag\($0)" }
        #expect(MaterialPruefung.fehler(MaterialProbe.sound(tags: zwoelf)) == [])
        #expect(MaterialPruefung.fehler(MaterialProbe.sound(tags: zwoelf + ["tag13"])) == [.mehrAls12Tags(anzahl: 13)])
        #expect(MaterialPruefung.fehler(MaterialProbe.sound(tags: ["feuer", "feuer"])) == [.tagDoppelt("feuer")])
        // Dieselben Regeln gelten für die vorgeschlagenen Tags.
        #expect(MaterialPruefung.fehler(MaterialProbe.sound(ki: ["Feuer"])) == [.tagNichtKlein("Feuer")])
    }

    @Test("Name und Dateiname: nicht leer, Längen, kein Leerraum am Rand")
    func nameRegeln() {
        #expect(MaterialPruefung.fehler(MaterialProbe.sound("")) == [.nameLeer])
        #expect(MaterialPruefung.fehler(MaterialProbe.sound(String(repeating: "x", count: 80))) == [])
        #expect(MaterialPruefung.fehler(MaterialProbe.sound(String(repeating: "x", count: 81))) == [.nameZuLang])
        #expect(MaterialPruefung.fehler(MaterialProbe.sound("Funken ")) == [.nameLeerraumAmRand])
        var sound = MaterialProbe.sound()
        sound.dateiname = ""
        #expect(MaterialPruefung.fehler(sound) == [.dateinameLeer])
        sound = MaterialProbe.sound()
        sound.groesseBytes = -5
        #expect(MaterialPruefung.fehler(sound) == [.groesseNegativ])
    }

    @Test("Frei gedreht braucht einen Clip; liegt_auf ohne Dopplung")
    func herkunftUndOrt() {
        var clip = MaterialProbe.video(.clips)
        clip.herkunft = .freiGedreht
        #expect(MaterialPruefung.fehler(clip) == [.freiGedrehtOhneClip])
        clip.clipId = Kennung()
        #expect(MaterialPruefung.fehler(clip) == [])
        clip.liegtAuf = [.pc, .pc]
        #expect(MaterialPruefung.fehler(clip) == [.liegtAufDoppelt])
    }

    @Test("Ordner-Verweis: muss es geben, im selben Bereich und Kanal")
    func ordnerVerweis() {
        let feuer = MaterialOrdner(kanalId: MaterialProbe.kanal, bereich: .sounds, name: "Feuer")
        let werkstatt = MaterialOrdner(kanalId: MaterialProbe.kanal, bereich: .bRoll, name: "Werkstatt")
        let fremd = MaterialOrdner(kanalId: Kennung(), bereich: .sounds, name: "Feuer")
        var weg = MaterialOrdner(kanalId: MaterialProbe.kanal, bereich: .sounds, name: "Alt")
        weg.geloeschtAm = Zeitpunkt(millisekunden: 0)
        let alle = [feuer, werkstatt, fremd, weg]
        #expect(MaterialPruefung.fehler(MaterialProbe.sound(ordner: feuer.id), ordner: alle) == [])
        #expect(MaterialPruefung.fehler(MaterialProbe.sound(ordner: werkstatt.id), ordner: alle) == [.ordnerAusAnderemBereich])
        #expect(MaterialPruefung.fehler(MaterialProbe.sound(ordner: fremd.id), ordner: alle) == [.ordnerAusAnderemKanal])
        #expect(MaterialPruefung.fehler(MaterialProbe.sound(ordner: Kennung()), ordner: alle) == [.ordnerUnbekannt])
        // Ein Ordner im Papierkorb ist nicht unbekannt: seine Sounds sind nicht fehlerhaft (FP2 G3).
        #expect(MaterialPruefung.fehler(MaterialProbe.sound(ordner: weg.id), ordner: alle) == [])
        // Ohne Ordner-Liste wird der Verweis nicht geprüft.
        #expect(MaterialPruefung.fehler(MaterialProbe.sound(ordner: Kennung())) == [])
    }

    @Test("Ordner-Name: 1–40 Zeichen, je Bereich eindeutig ohne Unterschied bei Groß/Klein")
    func ordnerName() {
        let k = MaterialProbe.kanal
        let feuer = MaterialOrdner(kanalId: k, bereich: .sounds, name: "Feuer")
        #expect(MaterialPruefung.fehler(MaterialOrdner(kanalId: k, bereich: .sounds, name: String(repeating: "x", count: 40))) == [])
        #expect(MaterialPruefung.fehler(MaterialOrdner(kanalId: k, bereich: .sounds, name: String(repeating: "x", count: 41))) == [.nameZuLang])
        #expect(MaterialPruefung.fehler(MaterialOrdner(kanalId: k, bereich: .sounds, name: "")) == [.nameLeer])
        #expect(MaterialPruefung.fehler(MaterialOrdner(kanalId: k, bereich: .sounds, name: "feuer"), alle: [feuer]) == [.nameDoppelt])
        #expect(MaterialPruefung.fehler(MaterialOrdner(kanalId: k, bereich: .sounds, name: "FEUER"), alle: [feuer]) == [.nameDoppelt])
        #expect(MaterialPruefung.fehler(MaterialOrdner(kanalId: k, bereich: .bRoll, name: "Feuer"), alle: [feuer]) == [])
        #expect(MaterialPruefung.fehler(MaterialOrdner(kanalId: Kennung(), bereich: .sounds, name: "Feuer"), alle: [feuer]) == [])
        // derselbe Ordner zählt nicht gegen sich selbst, ein Ordner im Papierkorb auch nicht
        #expect(MaterialPruefung.fehler(feuer, alle: [feuer]) == [])
        var weg = feuer
        weg.id = Kennung()
        weg.geloeschtAm = Zeitpunkt(millisekunden: 0)
        #expect(MaterialPruefung.fehler(MaterialOrdner(kanalId: k, bereich: .sounds, name: "Feuer"), alle: [weg]) == [])
    }

    @Test("Dazu: neue Art „sound“, material_id nur wenn gesetzt")
    func dazuFormat() throws {
        let id = Kennung()
        let mit = try JSONSerialization.jsonObject(with: Kodierung.schreiben(Dazu(art: .sound, text: "Funkenflug", materialId: id))) as? [String: String]
        #expect(mit == ["art": "sound", "text": "Funkenflug", "material_id": id.text])
        let ohne = try JSONSerialization.jsonObject(with: Kodierung.schreiben(Dazu(art: .tafel, text: "Titel"))) as? [String: String]
        #expect(ohne == ["art": "tafel", "text": "Titel"])
        let gelesen = try Kodierung.lesen(Dazu.self, aus: Kodierung.schreiben(Dazu(art: .sound, text: "x", materialId: id)))
        #expect(gelesen.materialId == id)
    }

    @Test("Dreh frei: ohne video_id und ohne Teile")
    func drehFreiFormat() throws {
        let dreh = FreiDrehen.dreh(start: Zeitpunkt(millisekunden: 0))
        #expect(dreh.art == .frei && dreh.videoId == nil && dreh.teilIds.isEmpty && dreh.nummer == 1)
        let json = try #require(try JSONSerialization.jsonObject(with: Kodierung.schreiben(dreh)) as? [String: Any])
        #expect(json["video_id"] == nil)
        #expect(json["art"] as? String == "frei")
        let beispiele = try MaterialBeispiele.alle(Dreh.self, "dreh")
        #expect(beispiele.count == 3)
        #expect(beispiele.allSatisfy { $0.art == .frei && $0.videoId == nil && $0.teilIds.isEmpty })
    }
}

@Suite("Material: Liste eines Bereichs")
struct MaterialListeTests {
    @Test("Sounds: Ordner mit Zahl der Einträge (nach Namen), darunter die Einträge ohne Ordner, neueste zuerst")
    func listeSounds() throws {
        let liste = MaterialListe.bereich(.sounds, eintraege: try MaterialBeispiele.material(),
                                          ordner: try MaterialBeispiele.ordnerListe(),
                                          geraete: try MaterialBeispiele.geraete(), hier: try MaterialBeispiele.hier())
        #expect(liste.ordner.map(\.ordner.name) == ["Feuer", "Metall", "Musik", "Übergänge"])
        #expect(liste.ordner.map(\.anzahl) == [5, 10, 6, 8])
        #expect(liste.eintraege.map(\.name) == [
            "Piep", "Kamera Auslöser", "Lachen", "Applaus", "Wasser tropft", "Vögel am Morgen", "Wind",
            "Regen auf Dach", "Schritte Holzboden", "Tür zu", "Klick",
        ])
        let imOrdner = MaterialListe.ordner(liste.ordner[0].ordner.id, eintraege: try MaterialBeispiele.material(),
                                            geraete: [], hier: try MaterialBeispiele.hier())
        #expect(imOrdner.map(\.name) == ["Feuer knistern lang", "Funkenflug", "Streichholz", "Holz bricht", "Glut knackt"])
    }

    @Test("Zeile: Dauer „0:04“, höchstens 3 Tags (bestätigte zuerst), Bilder ohne Dauer")
    func zeile() throws {
        let hier = try MaterialBeispiele.hier()
        let haende = MaterialListe.zeile(try MaterialBeispiele.eintrag("Hände mit Hammer"), geraete: [], hier: hier)
        #expect(haende.dauer == "0:04")
        #expect(haende.tags == ["hände", "hammer"])
        let bild = MaterialListe.zeile(try MaterialBeispiele.eintrag("Messer fertig"), geraete: [], hier: hier)
        #expect(bild.dauer == nil)
        let viele = MaterialProbe.sound(ms: 42_000, tags: ["a1", "b2"], ki: ["b2", "c3", "d4"])
        #expect(MaterialListe.zeile(viele, geraete: [], hier: hier).tags == ["a1", "b2", "c3"])
        #expect(MaterialListe.zeile(viele, geraete: [], hier: hier).dauer == "0:42")
    }

    @Test("„liegt auf“ in Klartext und spielbar nur, wenn die Datei hier liegt")
    func liegtAuf() throws {
        let hier = try MaterialBeispiele.hier()
        let geraete = try MaterialBeispiele.geraete()
        let applaus = MaterialListe.zeile(try MaterialBeispiele.eintrag("Applaus"), geraete: geraete, hier: hier)
        #expect(applaus.liegtAuf == ["iPhone 13 Pro Max"])
        #expect(!applaus.spielbar)
        let voegel = MaterialListe.zeile(try MaterialBeispiele.eintrag("Vögel am Morgen"), geraete: geraete, hier: hier)
        #expect(voegel.liegtAuf == ["dieses iPhone", "PC"])
        #expect(voegel.spielbar)
        let vorschau = MaterialListe.zeile(try MaterialBeispiele.eintrag("Day 12 Vorschau"), geraete: geraete, hier: hier)
        #expect(vorschau.liegtAuf == ["PC"])
        #expect(!vorschau.spielbar)
        #expect(MaterialListe.liegtAuf([.pc, .geraet(hier)], geraete: [], hier: hier) == ["dieses iPhone", "PC"])
        #expect(MaterialListe.liegtAuf([.geraet(Kennung())], geraete: [], hier: hier) == ["anderes Gerät"])
    }

    @Test("Papierkorb: gelöschte Einträge fehlen; Einträge eines gelöschten Ordners stehen ohne Ordner")
    func papierkorb() {
        var ordner = MaterialOrdner(kanalId: MaterialProbe.kanal, bereich: .sounds, name: "Alt")
        let drin = MaterialProbe.sound("Drin", ordner: ordner.id, am: 1)
        var weg = MaterialProbe.sound("Weg", am: 2)
        weg.geloeschtAm = Zeitpunkt(millisekunden: 3)
        let hier = Kennung()
        var liste = MaterialListe.bereich(.sounds, eintraege: [drin, weg], ordner: [ordner], geraete: [], hier: hier)
        #expect(liste.ordner.map(\.anzahl) == [1])
        #expect(liste.eintraege.isEmpty)
        ordner.geloeschtAm = Zeitpunkt(millisekunden: 4)
        liste = MaterialListe.bereich(.sounds, eintraege: [drin, weg], ordner: [ordner], geraete: [], hier: hier)
        #expect(liste.ordner.isEmpty)
        #expect(liste.eintraege.map(\.name) == ["Drin"])
    }
}

@Suite("Material: in ein Video einfügen")
struct MaterialEinfuegenTests {
    private func plan() -> Plan {
        PlanBau.plan([PlanBau.abschnitt("A", ziel: 60, [
            PlanBau.sprechen("Hook", woerter: 10),
            PlanBau.handlung("Schmieden", sekunden: 20),
        ])])
    }

    @Test("Sounds werden „sound“, B-Roll, Clips und Bilder „b_roll“ – mit Name und material_id")
    func einfuegenInTeil() {
        let teil = plan().alleTeile[0]
        let sound = MaterialProbe.sound("Funkenflug")
        let fest = Kennung()
        let neu = MaterialEinfuegen.einfuegen(sound, in: teil, id: fest)
        #expect(neu.dazu == [Dazu(art: .sound, text: "Funkenflug", materialId: sound.id, id: fest)])
        #expect(MaterialEinfuegen.einfuegen(sound, in: teil).dazu.first?.id != nil)
        #expect(neu.id == teil.id && neu.text == teil.text)
        #expect(MaterialEinfuegen.dazu(MaterialProbe.video(.bRoll)).art == .bRoll)
        #expect(MaterialEinfuegen.dazu(MaterialProbe.video(.clips)).art == .bRoll)
        #expect(MaterialEinfuegen.dazu(MaterialProbe.bild()).art == .bRoll)
    }

    @Test("Einfügen in einen Teil des Plans; unbekannter Teil ergibt nil")
    func einfuegenInPlan() throws {
        let p = plan()
        let broll = MaterialProbe.video(.bRoll, "Glühendes Eisen")
        let fest = Kennung()
        let neu = try #require(MaterialEinfuegen.einfuegen(broll, teilId: p.alleTeile[1].id, in: p, id: fest))
        #expect(neu.alleTeile[0].dazu.isEmpty)
        #expect(neu.alleTeile[1].dazu == [Dazu(art: .bRoll, text: "Glühendes Eisen", materialId: broll.id, id: fest)])
        #expect(MaterialEinfuegen.einfuegen(broll, teilId: Kennung(), in: p) == nil)
    }

    @Test("Material eines Videos: jeder Eintrag einmal, in Reihenfolge des Plans, Fehlendes benannt")
    func materialEinesVideos() throws {
        var p = plan()
        var sound = MaterialProbe.sound("Funkenflug")
        sound.geloeschtAm = Zeitpunkt(millisekunden: 9)   // im Papierkorb, aber der Plan braucht ihn
        let broll = MaterialProbe.video(.bRoll, "Funken")
        let unbenutzt = MaterialProbe.bild()
        let fehlt = Kennung()
        p = try #require(MaterialEinfuegen.einfuegen(sound, teilId: p.alleTeile[0].id, in: p))
        p = try #require(MaterialEinfuegen.einfuegen(broll, teilId: p.alleTeile[1].id, in: p))
        p = try #require(MaterialEinfuegen.einfuegen(sound, teilId: p.alleTeile[1].id, in: p))
        p.abschnitte[0].teile[1].dazu.append(Dazu(art: .sound, text: "Weg", materialId: fehlt))
        p.abschnitte[0].teile[1].dazu.append(Dazu(art: .tafel, text: "Titel"))
        let ergebnis = MaterialEinfuegen.materialDesVideos(plan: p, material: [unbenutzt, broll, sound])
        #expect(ergebnis.eintraege.map(\.id) == [sound.id, broll.id])
        #expect(ergebnis.fehlend == [fehlt])
    }
}

@Suite("Frei drehen")
struct FreiDrehenTests {
    private let wien = Takt.standardZeitzone

    @Test("Clip-Name FREI_<JJJJMMTT>_<Gerät>_<Nr>.mov, lesen und schreiben")
    func clipName() throws {
        let name = try #require(FreiClipname(tag: Kalendertag(jahr: 2026, monat: 12, tag: 10), geraet: .d, nummer: 1))
        #expect(name.text == "FREI_20261210_D_001.mov")
        #expect(name.ohneEndung == "FREI_20261210_D_001")
        #expect(FreiClipname(text: "FREI_20261210_D_001.mov") == name)
        #expect(FreiClipname(text: "FREI_20261310_D_001.mov") == nil)
        #expect(FreiClipname(text: "FREI_20261210_E_001.mov") == nil)
        #expect(FreiClipname(text: "D13_L02_D_001.mov") == nil)
        #expect(FreiClipname(tag: Kalendertag(jahr: 2026, monat: 12, tag: 10), geraet: .d, nummer: 1000) == nil)
        // Der feste Name eines Video-Clips kennt den freien Namen nicht.
        #expect(Clipname(text: "FREI_20261210_D_001.mov") == nil)
    }

    @Test("Nummer fortlaufend je Tag über alle Geräte; der Tag zählt in Wien")
    func naechsteNummer() throws {
        let mittag = try #require(Zeitpunkt(text: "2026-12-10T11:00:00.000Z"))
        #expect(FreiDrehen.naechsterName(start: mittag, geraet: .d, vorhandene: [])?.text == "FREI_20261210_D_001.mov")
        let erster = ["FREI_20261210_D_001.mov"]
        #expect(FreiDrehen.naechsterName(start: mittag, geraet: .d, vorhandene: erster)?.text == "FREI_20261210_D_002.mov")
        let andere = ["FREI_20261210_D_001.mov", "FREI_20261210_D_004.mov", "FREI_20261209_D_007.mov",
                      "FREI_20261210_B_009.mov", "D13_L01_D_012.mov"]
        // Die höchste Nummer des Tages gilt für alle Geräte (hier die 9 von Gerät B), FP2 M7.
        #expect(FreiDrehen.naechsterName(start: mittag, geraet: .d, vorhandene: andere)?.text == "FREI_20261210_D_010.mov")
        #expect(FreiDrehen.naechsterName(start: mittag, geraet: .b, vorhandene: erster)?.text == "FREI_20261210_B_002.mov")
        let nacht = try #require(Zeitpunkt(text: "2026-12-09T23:30:00.000Z"))
        #expect(FreiDrehen.tag(nacht, zeitzone: wien) == Kalendertag(jahr: 2026, monat: 12, tag: 10))
        let sommer = try #require(Zeitpunkt(text: "2026-07-01T22:30:00.000Z"))
        #expect(FreiDrehen.tag(sommer, zeitzone: wien) == Kalendertag(jahr: 2026, monat: 7, tag: 2))
    }

    @Test("Zweiter Clip am selben Tag bekommt Nr 002; ein Dreh einer anderen Art bekommt keinen freien Clip")
    func zweiterClip() throws {
        let geraet = Geraet(name: "Dieses iPhone", rolle: .regie, buchstabe: .d)
        let start = try #require(Zeitpunkt(text: "2026-12-10T10:00:00.000Z"))
        let dreh = FreiDrehen.dreh(start: start)
        let eins = try #require(FreiDrehen.clip(dreh: dreh, geraet: geraet, start: start, dauerMs: 18_000, vorhandene: []))
        let zwei = try #require(FreiDrehen.clip(dreh: dreh, geraet: geraet, start: Zeitpunkt(millisekunden: start.millisekunden + 600_000),
                                                dauerMs: 9000, vorhandene: [eins.dateiname]))
        #expect(eins.dateiname == "FREI_20261210_D_001.mov")
        #expect(zwei.dateiname == "FREI_20261210_D_002.mov")
        #expect(eins.ziel == .material && zwei.ziel == .material)
        #expect(eins.drehId == dreh.id && eins.geraetId == geraet.id)
        let videoDreh = Dreh(videoId: Kennung(), nummer: 1, art: .teilFuerTeil, teilIds: [], start: start)
        #expect(FreiDrehen.clip(dreh: videoDreh, geraet: geraet, start: start, dauerMs: 1000, vorhandene: []) == nil)
    }

    @Test("Ordner „Frei gedreht“ wird nur einmal angelegt")
    func ordnerNurEinmal() throws {
        let kanal = Kennung()
        let geraet = Kennung()
        let start = try #require(Zeitpunkt(text: "2026-12-10T10:00:00.000Z"))
        let clip1 = Clip(drehId: Kennung(), geraetId: geraet, dateiname: "FREI_20261210_D_001.mov", start: start,
                         dauerMs: 18_000, ziel: .material)
        let clip2 = Clip(drehId: clip1.drehId, geraetId: geraet, dateiname: "FREI_20261210_D_002.mov", start: start,
                         dauerMs: 5000, ziel: .material)
        var ordner: [MaterialOrdner] = [MaterialOrdner(kanalId: kanal, bereich: .sounds, name: "Frei gedreht")]
        let erstes = FreiDrehen.eintrag(clip: clip1, kanalId: kanal, ordner: ordner, breite: 2160, hoehe: 3840, groesseBytes: 1)
        let neu = try #require(erstes.neuerOrdner)
        #expect(neu.name == "Frei gedreht" && neu.bereich == .clips && neu.kanalId == kanal)
        #expect(erstes.eintrag.ordnerId == neu.id)
        ordner.append(neu)
        let zweites = FreiDrehen.eintrag(clip: clip2, kanalId: kanal, ordner: ordner, breite: 3840, hoehe: 2160, groesseBytes: 1)
        #expect(zweites.neuerOrdner == nil)
        #expect(zweites.eintrag.ordnerId == neu.id)
        // Groß/Klein egal: ein vorhandener „frei gedreht“ wird genommen.
        let klein = MaterialOrdner(kanalId: kanal, bereich: .clips, name: "frei gedreht")
        let gefunden = FreiDrehen.ordner(kanalId: kanal, vorhandene: [klein])
        #expect(gefunden.ordner == klein)
        #expect(!gefunden.neu)
    }

    @Test("Fertiger Clip → Eintrag in Clips: herkunft frei_gedreht, clip_id, Name ohne Endung, liegt auf dem Gerät")
    func eintragAusClip() throws {
        let kanal = Kennung()
        let geraet = Kennung()
        let start = try #require(Zeitpunkt(text: "2026-12-10T10:00:00.000Z"))
        let clip = Clip(drehId: Kennung(), geraetId: geraet, dateiname: "FREI_20261210_D_003.mov", start: start,
                        dauerMs: 240_000, ziel: .material)
        let m = FreiDrehen.eintrag(clip: clip, kanalId: kanal, ordner: [], breite: 3840, hoehe: 2160, groesseBytes: 99).eintrag
        #expect(m.bereich == .clips && m.herkunft == .freiGedreht && m.clipId == clip.id)
        #expect(m.name == "FREI_20261210_D_003" && m.dateiname == clip.dateiname)
        #expect(m.dauerMs == 240_000 && m.breite == 3840 && m.hoehe == 2160 && m.groesseBytes == 99)
        #expect(m.liegtAuf == [.geraet(geraet)])
        #expect(m.tags.isEmpty && m.tagsKi == ["quer"])
        #expect(m.angelegtAm.text == "2026-12-10T10:04:00.000Z")
        #expect(MaterialPruefung.fehler(m) == [])
    }

    @Test("Beispiel-Sammlung: Clip-Namen und Einträge der frei gedrehten Clips entstehen genau so aus den Regeln")
    func beispielFreiGedreht() throws {
        let clips = try MaterialBeispiele.alle(Clip.self, "clip").sorted { $0.start < $1.start }
        let ordner = try MaterialBeispiele.ordnerListe()
        let material = try MaterialBeispiele.material()
        let iphone = try Beispiele.lesen(Geraet.self, "geraet", "iphone")
        #expect(clips.count == 5)
        var vorhandene: [String] = []
        for clip in clips {
            #expect(FreiDrehen.naechsterName(start: clip.start, geraet: iphone.buchstabe, vorhandene: vorhandene)?.text == clip.dateiname)
            vorhandene.append(clip.dateiname)
            let beispiel = try #require(material.first(where: { $0.clipId == clip.id }))
            let erzeugt = FreiDrehen.eintrag(
                clip: clip, kanalId: beispiel.kanalId, ordner: ordner, breite: beispiel.breite ?? 0,
                hoehe: beispiel.hoehe ?? 0, groesseBytes: beispiel.groesseBytes, vorschauBild: beispiel.vorschauBild,
                id: beispiel.id)
            #expect(erzeugt.neuerOrdner == nil)
            #expect(erzeugt.eintrag == beispiel, "\(clip.dateiname)")
        }
    }

    @Test("Takes: ein freier Dreh liefert keine Takes und keine Zeichen; Merken bleibt")
    func keineTakes() {
        let teil = Kennung()
        let geraet = Kennung()
        func ereignisse(_ dreh: Dreh) -> [Ereignis] {
            func e(_ ms: Int, _ art: EreignisArt, _ daten: [String: JSONWert] = [:]) -> Ereignis {
                Ereignis(drehId: dreh.id, geraetId: geraet, zeitMs: ms, art: art, daten: daten)
            }
            return [
                e(0, .aufnahmeStart),
                e(1000, .takeStart, [DatenSchluessel.teilId: .text(teil.text)]),
                e(4000, .merken),
                e(5000, .takeEnde, [DatenSchluessel.teilId: .text(teil.text), DatenSchluessel.urteil: .text("gut")]),
                e(6000, .merken),
                e(9000, .aufnahmeEnde),
            ]
        }
        let frei = FreiDrehen.dreh(start: Zeitpunkt(millisekunden: 0))
        let mitFrei = DrehMitEreignissen(dreh: frei, ereignisse: ereignisse(frei))
        #expect(TakeAbleitung.takes(mitFrei).isEmpty)
        #expect(TakeAbleitung.teile([mitFrei]).isEmpty)
        #expect(TakeAbleitung.auswerten([mitFrei]).aufgenommenMs == 9000)
        #expect(FreiDrehen.merkStellen(mitFrei) == [4000, 6000])
        // Gegenprobe: dieselben Ereignisse in einem Dreh Teil für Teil ergeben einen Take.
        let normal = Dreh(videoId: Kennung(), nummer: 1, art: .teilFuerTeil, teilIds: [teil], start: Zeitpunkt(millisekunden: 0))
        #expect(TakeAbleitung.takes(DrehMitEreignissen(dreh: normal, ereignisse: ereignisse(normal))).count == 1)
    }
}
