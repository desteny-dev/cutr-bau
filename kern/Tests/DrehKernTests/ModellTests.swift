import Foundation
import Testing
@testable import DrehKern

@Suite("Datenmodell und Daten-Format")
struct ModellTests {
    /// Liest jede Datei eines Dings, schreibt sie neu und vergleicht beide in fester Form.
    private func rundlauf<T: Codable>(_ typ: T.Type, _ ding: String) throws -> Int {
        let dateien = try Beispiele.dateien(ding)
        for datei in dateien {
            let original = try Data(contentsOf: datei)
            let wert = try Kodierung.lesen(typ, aus: original)
            let neu = try Kodierung.schreiben(wert)
            let gleich = try Beispiele.kanonisch(original) == Beispiele.kanonisch(neu)
            #expect(gleich, "Rundlauf verändert \(ding)/\(datei.lastPathComponent):\n\(String(decoding: neu, as: UTF8.self))")
        }
        return dateien.count
    }

    @Test("Jede Beispiel-Datei übersteht Lesen und Schreiben unverändert", arguments: Beispiele.dinge)
    func rundlaufJederBeispielDatei(ding: String) throws {
        let anzahl: Int
        switch ding {
        case "nutzer": anzahl = try rundlauf(Nutzer.self, ding)
        case "kanal": anzahl = try rundlauf(Kanal.self, ding)
        case "format": anzahl = try rundlauf(Format.self, ding)
        case "video": anzahl = try rundlauf(Video.self, ding)
        case "plan": anzahl = try rundlauf(Plan.self, ding)
        case "claude_auftrag": anzahl = try rundlauf(ClaudeAuftrag.self, ding)
        case "geraet": anzahl = try rundlauf(Geraet.self, ding)
        case "dreh": anzahl = try rundlauf(Dreh.self, ding)
        case "ereignis": anzahl = try rundlauf(Ereignis.self, ding)
        case "clip": anzahl = try rundlauf(Clip.self, ding)
        case "transkript": anzahl = try rundlauf(Transkript.self, ding)
        default:
            Issue.record("Unbekanntes Ding \(ding)")
            return
        }
        #expect(anzahl > 0, "Keine Beispiel-Datei für \(ding)")
    }

    @Test("Jeder Ordner in den Beispielen ist ein bekanntes Ding")
    func jederOrdnerIstBekannt() throws {
        let ordner = try FileManager.default
            .contentsOfDirectory(at: Beispiele.ordner, includingPropertiesForKeys: nil)
            .map(\.lastPathComponent)
            .filter { !$0.hasPrefix(".") }
        #expect(Set(ordner) == Set(Beispiele.dinge))
    }

    @Test("Ein Zeitpunkt wird mit Millisekunden in UTC gelesen und geschrieben")
    func zeitpunktMitMillisekunden() throws {
        let fall: [(String, Int)] = [
            ("2026-12-09T17:00:00.000Z", 1_796_835_600_000),
            ("1970-01-01T00:00:00.000Z", 0),
            ("1969-12-31T23:59:59.999Z", -1),
            ("2024-02-29T12:34:56.789Z", 1_709_210_096_789),
        ]
        for (text, millisekunden) in fall {
            let zeitpunkt = try #require(Zeitpunkt(text: text))
            #expect(zeitpunkt.millisekunden == millisekunden, "\(text)")
            #expect(zeitpunkt.text == text)
        }
    }

    @Test("Ein Zeitpunkt ohne Millisekunden wird mit .000 geschrieben")
    func zeitpunktOhneMillisekunden() throws {
        #expect(Zeitpunkt(text: "2026-12-09T17:00:00Z")?.text == "2026-12-09T17:00:00.000Z")
        #expect(Zeitpunkt(text: "2026-12-09T17:00:00.5Z")?.text == "2026-12-09T17:00:00.500Z")
        #expect(Zeitpunkt(text: "2026-12-09T17:00:00.123456Z")?.text == "2026-12-09T17:00:00.123Z")
    }

    @Test("Ein unmöglicher Zeitpunkt wird abgelehnt")
    func unmoeglicherZeitpunkt() {
        for text in [
            "2026-02-30T00:00:00.000Z", "2026-12-09T24:00:00.000Z", "2026-12-09 17:00:00.000Z",
            "2026-12-09T17:00:00.000+01:00", "2026-12-09T17:00:00.Z", "heute",
        ] {
            #expect(Zeitpunkt(text: text) == nil, "\(text)")
        }
    }

    @Test("Ein Zeitpunkt stimmt mit dem Datum von Foundation überein")
    func zeitpunktWieFoundation() throws {
        let zeitpunkt = try #require(Zeitpunkt(text: "2026-12-09T17:00:00.250Z"))
        #expect(zeitpunkt.datum == Date(timeIntervalSince1970: 1_796_835_600.25))
        #expect(Zeitpunkt(zeitpunkt.datum) == zeitpunkt)
    }

    @Test("Ein Kalendertag wird als JJJJ-MM-TT gelesen und beginnt in Wien um Mitternacht")
    func kalendertag() throws {
        let tag = try #require(Kalendertag(text: "2026-12-10"))
        #expect(tag == Kalendertag(jahr: 2026, monat: 12, tag: 10))
        #expect(tag.text == "2026-12-10")
        #expect(tag.beginn(in: Day13.wien).text == "2026-12-09T23:00:00.000Z")
        // Sommerzeit: am 30.3.2026 gilt in Wien UTC+2.
        #expect(Kalendertag(jahr: 2026, monat: 3, tag: 30).beginn(in: Day13.wien).text == "2026-03-29T22:00:00.000Z")
        #expect(Kalendertag(jahr: 2026, monat: 3, tag: 29).beginn(in: Day13.wien).text == "2026-03-28T23:00:00.000Z")
        #expect(Kalendertag(text: "2026-02-29") == nil)
        #expect(Kalendertag(text: "2026-12-1") == nil)
    }

    @Test("Eine Kennung wird groß oder klein gelesen und klein geschrieben")
    func kennungKlein() throws {
        let kennung = try #require(Kennung(text: "8AEE9223-BC79-4A5C-8574-6D0B21CF75B8"))
        #expect(kennung.text == "8aee9223-bc79-4a5c-8574-6d0b21cf75b8")
        let json = String(decoding: try Kodierung.schreiben([kennung]), as: UTF8.self)
        #expect(json.contains("8aee9223-bc79-4a5c-8574-6d0b21cf75b8"))
        #expect(Kennung(text: "keine-uuid") == nil)
    }

    @Test("Ein unbekanntes Feld führt beim Lesen nicht zu einem Fehler")
    func unbekanntesFeld() throws {
        var feld = try Beispiele.woerterbuch(Beispiele.daten("video", "day13"))
        feld["kommt_spaeter"] = ["irgendwas": 1] as [String: Any]
        let video = try Kodierung.lesen(Video.self, aus: Beispiele.json(feld))
        #expect(video.titel == "Day 13 · The Second Cast")
    }

    @Test("Ein Video ohne Titel wird abgelehnt")
    func videoOhneTitel() throws {
        var feld = try Beispiele.woerterbuch(Beispiele.daten("video", "day13"))
        feld["titel"] = nil
        let daten = try Beispiele.json(feld)
        #expect(throws: DecodingError.self) {
            try Kodierung.lesen(Video.self, aus: daten)
        }
    }

    @Test("Der Stand wird nie gespeichert, schema_version immer")
    func standIstKeinFeld() throws {
        let video = try Beispiele.lesen(Video.self, "video", "day12")
        let feld = try Beispiele.woerterbuch(Kodierung.schreiben(video))
        #expect(feld["stand"] == nil)
        #expect(feld["schema_version"] as? Int == 1)
        #expect(feld["version"] as? Int != nil)
    }

    @Test("Fehlende Angaben werden weggelassen, nicht als null geschrieben")
    func fehlendeAngabenWeggelassen() throws {
        let video = try Beispiele.lesen(Video.self, "video", "einzeln3")
        let text = String(decoding: try Kodierung.schreiben(video), as: UTF8.self)
        #expect(!text.contains("null"))
        #expect(!text.contains("format_id"))
        #expect(!text.contains("original_id"))
    }

    @Test("Ein Format-Kürzel hat 1 bis 3 Großbuchstaben")
    func formatKuerzel() {
        for gut in ["D", "W", "ABC"] { #expect(Format.istGueltigesKuerzel(gut), "\(gut)") }
        for schlecht in ["", "ABCD", "d", "D1", "Ä"] { #expect(!Format.istGueltigesKuerzel(schlecht), "\(schlecht)") }
    }

    @Test("Frei geformte Ereignis-Daten behalten Zahl, Wahrheit, Text und Liste")
    func jsonWert() throws {
        let daten = Data(#"{"a":1,"b":true,"c":"x","d":[null,2.5],"e":{"f":-3}}"#.utf8)
        let wert = try Kodierung.lesen([String: JSONWert].self, aus: daten)
        #expect(wert["a"] == .ganzzahl(1))
        #expect(wert["b"] == .wahrheit(true))
        #expect(wert["c"] == .text("x"))
        #expect(wert["d"] == .liste([.leer, .zahl(2.5)]))
        #expect(wert["e"] == .objekt(["f": .ganzzahl(-3)]))
        #expect(try Beispiele.kanonisch(Kodierung.schreiben(wert)) == Beispiele.kanonisch(daten))
    }

    @Test("Der Plan von Day 13 hat 4 Abschnitte mit 40, 90, 140 und 90 Sekunden")
    func planDay13Abschnitte() throws {
        let day13 = try Day13.laden()
        let plan = try #require(day13.plaene["day13"])
        #expect(plan.videoId == day13.video("day13").id)
        #expect(plan.abschnitte.map(\.zielDauerMs) == [40_000, 90_000, 140_000, 90_000])
        for abschnitt in plan.abschnitte {
            #expect((2...4).contains(abschnitt.teile.count), "\(abschnitt.titel)")
            #expect((1...5).contains(abschnitt.farbe))
        }
    }

    @Test("Die Wortzahlen von Day 13 liegen nahe 101, 228, 456 und 228")
    func planDay13Woerter() throws {
        let plan = try #require(try Day13.laden().plaene["day13"])
        let soll = [101, 228, 456, 228]
        for (abschnitt, ziel) in zip(plan.abschnitte, soll) {
            let woerter = abschnitt.teile
                .flatMap(\.text)
                .flatMap { $0.split(whereSeparator: \.isWhitespace) }
                .count
            #expect(abs(woerter - ziel) * 10 <= ziel, "\(abschnitt.titel): \(woerter) statt etwa \(ziel)")
        }
    }

    @Test("Day 13 hat eine Handlung ohne Text und einen Teil mit Stichworten")
    func planDay13Teile() throws {
        let teile = try #require(try Day13.laden().plaene["day13"]).alleTeile
        #expect(teile.contains { $0.art == .handlung && $0.text.isEmpty })
        #expect(teile.contains { $0.imDrehZeigen == .stichworte && !$0.stichworte.isEmpty })
    }

    @Test("Der Kanal Nathan spricht Englisch mit Tempo 152 und hat zwei Formate")
    func kanalNathan() throws {
        let day13 = try Day13.laden()
        #expect(day13.kanal.name == "Nathan")
        #expect(day13.kanal.spracheVideos == "en")
        #expect(day13.kanal.tempoWoerterProMinute == 152)
        #expect(day13.kanal.taktEinzeln == TaktZiel(anzahl: 1, zeitraum: .woche))
        let d = day13.format("D")
        #expect(d.name == "60 Days")
        #expect(d.taktZiel == TaktZiel(anzahl: 3, zeitraum: .woche))
        #expect(d.vorlage == Vorlage(bildformat: .quer, zielLaengeMs: 360_000))
        #expect(day13.format("W").taktZiel == TaktZiel(anzahl: 1, zeitraum: .woche))
    }
}
