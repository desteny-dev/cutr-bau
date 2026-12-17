import Foundation
import Testing
@testable import DrehKern

@Suite("Material: Suche, Filter, Zähl-Zeile")
struct MaterialSucheTests {
    private func sounds(_ suche: String = "", _ filter: MaterialFilter = .keiner) throws -> MaterialErgebnis {
        try bereich(.sounds, suche, filter)
    }

    private func bereich(_ b: MaterialBereich, _ suche: String = "", _ filter: MaterialFilter = .keiner) throws -> MaterialErgebnis {
        MaterialSuche.ergebnis(bereich: b, eintraege: try MaterialBeispiele.material(),
                               ordner: try MaterialBeispiele.ordnerListe(), suche: suche, filter: filter)
    }

    @Test("Beispiel: „feu“ in Sounds → 6 Treffer, Name vor Tag vor Ordner; „6 von 40“")
    func beispielFeu() throws {
        let e = try sounds("feu")
        #expect(e.treffer.map(\.name) == [
            "Feuer knistern lang", "Whoosh Flamme", "Funkenflug", "Streichholz", "Holz bricht", "Glut knackt",
        ])
        #expect(e.gesamt == 40)
        #expect(e.zaehlZeile == "6 von 40")
    }

    @Test("Beispiel: dazu Effekt + unter 5 s → „2 von 40 · Filter aktiv“")
    func beispielFeuMitFilter() throws {
        let e = try sounds("feu", MaterialFilter(art: .effekt, dauer: .unter5))
        #expect(e.treffer.count == 2)
        #expect(e.zaehlZeile == "2 von 40 · Filter aktiv")
        #expect(e.treffer.allSatisfy { $0.soundArt == .effekt && ($0.dauerMs ?? 99_999) < 5000 })
    }

    @Test("Groß/Klein egal; Umlaute: ä = ae = a")
    func umlaute() throws {
        #expect(try sounds("FEU").treffer.map(\.id) == sounds("feu").treffer.map(\.id))
        let a = try sounds("übergänge").treffer.map(\.id)
        #expect(a.count == 8)
        #expect(try sounds("uebergaenge").treffer.map(\.id) == a)
        #expect(try sounds("ubergange").treffer.map(\.id) == a)
        #expect(try sounds("Vogel").treffer.first?.name == "Vögel am Morgen")
        #expect(try sounds("voegel").treffer.first?.name == "Vögel am Morgen")
        #expect(try sounds("tuer").treffer.first?.name == "Tür zu")
        #expect(try bereich(.bRoll, "hande").treffer.first?.name == "Hände mit Hammer")
        #expect(TextRegel.falten("Straße") == "strasse")
        #expect(TextRegel.falten("Müller") == TextRegel.falten("Mueller"))
    }

    @Test("Wort-Anfang: „euer“ trifft „Feuer“ nicht")
    func wortAnfang() throws {
        #expect(try sounds("euer").treffer.isEmpty)
        #expect(Set(try bereich(.bRoll, "nacht").treffer.map(\.name)) == ["Lagerfeuer Nacht", "Straße bei Nacht"])
    }

    @Test("Zwei Wörter: beide müssen treffen, egal in welchem Feld")
    func zweiWoerter() throws {
        #expect(try sounds("whoosh flamme").treffer.map(\.name) == ["Whoosh Flamme"])
        #expect(try sounds("metall hammer").treffer.map(\.name) == ["Hammer Schlag"])
        #expect(try sounds("whoosh xylophon").treffer.isEmpty)
    }

    @Test("Reihenfolge: Name vor Tag vor Ordner, bei Gleichstand neueste zuerst")
    func reihenfolge() {
        let ordner = MaterialOrdner(kanalId: MaterialProbe.kanal, bereich: .sounds, name: "Glocken")
        let imOrdner = MaterialProbe.sound("Ding", ordner: ordner.id, am: 900)
        let tagAlt = MaterialProbe.sound("Klang A", tags: ["glocke"], am: 100)
        let tagNeu = MaterialProbe.sound("Klang B", ki: ["glocke"], am: 500)
        let name = MaterialProbe.sound("Glocke hell", am: 1)
        let anders = MaterialProbe.sound("Wind", am: 2000)
        let treffer = MaterialSuche.suchen("glock", in: [imOrdner, tagAlt, anders, tagNeu, name], ordner: [ordner])
        #expect(treffer.map(\.name) == ["Glocke hell", "Klang B", "Klang A", "Ding"])
        // Leere Suche: alle, neueste zuerst.
        #expect(MaterialSuche.suchen("  ", in: [name, anders, tagAlt], ordner: []).map(\.name) == ["Wind", "Klang A", "Glocke hell"])
    }

    @Test("Kein Treffer: „0 von 40“; Einträge im Papierkorb werden nie gefunden")
    func keinTreffer() throws {
        let e = try sounds("xylophon")
        #expect(e.treffer.isEmpty)
        #expect(e.zaehlZeile == "0 von 40")
        #expect(try sounds("feuerwerk").treffer.isEmpty)
        #expect(try MaterialBeispiele.material().contains { $0.name == "Feuerwerk alt" && $0.geloeschtAm != nil })
    }

    @Test("Zähl-Zeile ohne Suche: Zahl und Bereich, Einzahl bei 1")
    func zaehlZeile() throws {
        #expect(try sounds().zaehlZeile == "40 Sounds")
        #expect(try bereich(.bRoll).zaehlZeile == "15 B-Roll")
        #expect(try bereich(.bilder).zaehlZeile == "8 Bilder")
        #expect(try bereich(.clips).zaehlZeile == "5 Clips")
        #expect(MaterialSuche.zaehlZeile(treffer: 1, gesamt: 1, bereich: .sounds, sucheAktiv: false, filterAktiv: false) == "1 Sound")
        #expect(MaterialSuche.zaehlZeile(treffer: 1, gesamt: 1, bereich: .bilder, sucheAktiv: false, filterAktiv: false) == "1 Bild")
        #expect(MaterialSuche.zaehlZeile(treffer: 0, gesamt: 0, bereich: .clips, sucheAktiv: false, filterAktiv: false) == "0 Clips")
        #expect(try sounds("", MaterialFilter(art: .musik)).zaehlZeile == "6 von 40 · Filter aktiv")
    }

    @Test("Art-Filter: Effekt/Musik bei Sounds, Hochkant/Quer sonst")
    func artFilter() throws {
        #expect(try sounds("", MaterialFilter(art: .effekt)).treffer.count == 34)
        #expect(try sounds("", MaterialFilter(art: .musik)).treffer.count == 6)
        #expect(try bereich(.bRoll, "", MaterialFilter(art: .hochkant)).treffer.count == 6)
        #expect(try bereich(.bRoll, "", MaterialFilter(art: .quer)).treffer.count == 9)
        #expect(try bereich(.bilder, "", MaterialFilter(art: .hochkant)).treffer.count == 3)
        #expect(try bereich(.bilder, "", MaterialFilter(art: .quer)).treffer.count == 4)
        #expect(try bereich(.clips, "", MaterialFilter(art: .hochkant)).treffer.count == 5)
        #expect(MaterialArtFilter.angebot(.sounds) == [.effekt, .musik])
        #expect(MaterialArtFilter.angebot(.bilder) == [.hochkant, .quer])
        // quadratisch ist weder hochkant noch quer
        let quadrat = MaterialProbe.bild(breite: 1000, hoehe: 1000)
        #expect(!MaterialFilter(art: .hochkant).passt(quadrat) && !MaterialFilter(art: .quer).passt(quadrat))
    }

    @Test("Dauer-Filter: unter 5 s · 5–30 s · über 30 s, Grenzen; Bilder haben keinen")
    func dauerFilter() throws {
        #expect(try sounds("", MaterialFilter(dauer: .unter5)).treffer.count == 19)
        #expect(try sounds("", MaterialFilter(dauer: .von5bis30)).treffer.count == 14)
        #expect(try sounds("", MaterialFilter(dauer: .ueber30)).treffer.count == 7)
        func dauer(_ ms: Int) -> [MaterialDauerFilter] {
            MaterialDauerFilter.allCases.filter { MaterialFilter(dauer: $0).passt(MaterialProbe.sound(ms: ms)) }
        }
        #expect(dauer(4999) == [.unter5])
        #expect(dauer(5000) == [.von5bis30])
        #expect(dauer(30_000) == [.von5bis30])
        #expect(dauer(30_001) == [.ueber30])
        #expect(MaterialDauerFilter.angebot(.bilder).isEmpty)
        #expect(MaterialDauerFilter.angebot(.bRoll) == [.unter5, .von5bis30, .ueber30])
        #expect(!MaterialFilter(dauer: .unter5).passt(MaterialProbe.bild()))
        #expect(MaterialDauerFilter.allCases.map(\.anzeige) == ["unter 5 s", "5–30 s", "über 30 s"])
    }

    @Test("Tag-Filter: jeder gewählte Tag muss da sein (bestätigt oder vorgeschlagen); 8 häufigste Tags")
    func tagFilter() throws {
        let a = MaterialProbe.sound("A", tags: ["feuer"], ki: ["holz"])
        let b = MaterialProbe.sound("B", tags: ["feuer"])
        #expect(MaterialFilter(tags: ["feuer", "holz"]).passt(a))
        #expect(!MaterialFilter(tags: ["feuer", "holz"]).passt(b))
        #expect(MaterialFilter(tags: ["holz"]).passt(a))
        #expect(!MaterialFilter.keiner.istAktiv && MaterialFilter(tags: ["x"]).istAktiv)
        #expect(try sounds("", MaterialFilter(tags: ["metall"])).zaehlZeile == "4 von 40 · Filter aktiv")
        let haeufig = MaterialSuche.haeufigsteTags(bereich: .sounds, eintraege: try MaterialBeispiele.material())
        #expect(haeufig == ["metall", "natur", "whoosh", "feuer", "funken", "holz", "knacken", "ruhig"])
    }
}

@Suite("Material: Tag-Vorschlag")
struct TagVorschlagTests {
    @Test("Beispiel: hammer_schlag_03_final.wav (0,8 s) + Kenn-Wort hammer (91) → hammer, schlag, effekt")
    func beispielHammer() {
        let tags = TagVorschlag.vorschlag(dateiname: "hammer_schlag_03_final.wav", kennWoerter: [KennWort("hammer", sicherheit: 91)],
                                          bereich: .sounds, dauerMs: 800)
        #expect(tags == ["hammer", "schlag", "effekt"])
    }

    @Test("Quelle Dateiname: Trennzeichen, CamelCase, ohne Ziffern und Füllwörter")
    func quelleDateiname() {
        #expect(TagVorschlag.vorschlag(dateiname: "Lagerfeuer_Nacht.jpg", bereich: .bilder) == ["lagerfeuer", "nacht"])
        #expect(TagVorschlag.vorschlag(dateiname: "HammerSchlag2.wav", bereich: .sounds) == ["hammer", "schlag"])
        #expect(TagVorschlag.vorschlag(dateiname: "IMG_2041_final_Kopie.jpg", bereich: .bilder) == [])
        #expect(TagVorschlag.vorschlag(dateiname: "säge-holz v2.mp3", bereich: .sounds) == ["säge", "holz"])
    }

    @Test("Quelle Ordner-Name")
    func quelleOrdner() {
        #expect(TagVorschlag.vorschlag(dateiname: nil, ordnerName: "Metall", bereich: .sounds) == ["metall"])
        #expect(TagVorschlag.vorschlag(dateiname: nil, ordnerName: "Übergänge", bereich: .sounds) == ["übergänge"])
    }

    @Test("Quelle Kenn-Wörter: übersetzt; unbekannte und unsichere fallen weg")
    func quelleKennWoerter() {
        let tags = TagVorschlag.vorschlag(dateiname: nil, kennWoerter: [
            KennWort("Fire", sicherheit: 80), KennWort("sparks", sicherheit: 70),
            KennWort("flux capacitor", sicherheit: 99), KennWort("anvil", sicherheit: 29), KennWort("forge", sicherheit: 30),
        ], bereich: .sounds)
        #expect(tags == ["feuer", "funken", "schmiede"])
        #expect(KennWoerter.deutsch("Angle-Grinder") == "flex")
        #expect(KennWoerter.deutsch("flux capacitor") == nil)
    }

    @Test("Quelle Ableitungen: kurz → effekt, lang → musik, hochkant/quer")
    func quelleAbleitungen() {
        #expect(TagVorschlag.vorschlag(dateiname: nil, bereich: .sounds, dauerMs: 4999) == ["effekt"])
        #expect(TagVorschlag.vorschlag(dateiname: nil, bereich: .sounds, dauerMs: 5000) == [])
        #expect(TagVorschlag.vorschlag(dateiname: nil, bereich: .sounds, dauerMs: 30_001) == ["musik"])
        #expect(TagVorschlag.vorschlag(dateiname: nil, bereich: .bilder, breite: 3000, hoehe: 4000) == ["hochkant"])
        #expect(TagVorschlag.vorschlag(dateiname: nil, bereich: .bRoll, dauerMs: 1000, breite: 3840, hoehe: 2160) == ["quer"])
        #expect(TagVorschlag.vorschlag(dateiname: nil, bereich: .bilder, breite: 1000, hoehe: 1000) == [])
    }

    @Test("Höchstens 5; mehr Punkte zuerst")
    func hoechstensFuenf() {
        let tags = TagVorschlag.vorschlag(dateiname: "eins_zwei_drei_vier_fuenf_sechs.wav", kennWoerter: [KennWort("fire", sicherheit: 95)],
                                          bereich: .sounds, dauerMs: 1000)
        #expect(tags == ["feuer", "eins", "zwei", "drei", "vier"])
    }

    @Test("Dopplung: ein Tag aus mehreren Quellen kommt einmal und zählt mehr; vorhandene Tags nicht noch einmal")
    func dopplung() {
        let tags = TagVorschlag.vorschlag(dateiname: "knistern_holz_holz.wav", ordnerName: "Feuer",
                                          kennWoerter: [KennWort("fire", sicherheit: 50), KennWort("flames", sicherheit: 40)],
                                          bereich: .sounds)
        #expect(tags == ["feuer", "knistern", "holz", "flamme"])
        var m = MaterialProbe.sound(ms: 800, tags: ["hammer"])
        m.dateiname = "hammer_schlag.wav"
        #expect(TagVorschlag.vorschlag(fuer: m) == ["schlag", "effekt"])
    }

    @Test("Kenn-Wort-Liste: mindestens 150, jeder Tag gültig, jedes Wort einmal")
    func kennWortListe() {
        #expect(KennWoerter.paare.count >= 150)
        #expect(KennWoerter.tabelle.count == KennWoerter.paare.count)
        #expect(KennWoerter.paare.allSatisfy { TagRegel.istGueltig($0.1) })
    }
}
