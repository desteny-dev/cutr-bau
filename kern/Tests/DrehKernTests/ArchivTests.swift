import Foundation
import Testing
@testable import DrehKern

/// Auftrag D6, Punkt 4: das Archiv. Erwartet wird, was aus den Eingaben folgt (Vergleich mit dem Kern selbst oder mit festen Namen).
@Suite("Archiv: Kacheln, Filter, Reihenfolge")
struct ArchivTests {
    static let jetzt = Zeitpunkt(millisekunden: 1_800_000_000_000)

    static func eintrag(
        _ id: String, art: ArchivArt = .clips, gruppe: String, taetigkeit: String? = nil, bezug: Int
    ) -> ArchivEintrag {
        ArchivEintrag(
            id: id, art: art, titel: id, gruppe: gruppe, taetigkeit: taetigkeit,
            dauerText: "0:10", datumText: "1.1.", bezugszeit: Zeitpunkt(millisekunden: bezug))
    }

    @Test("Die Gruppen stehen in der Reihenfolge des ersten Vorkommens und zählen mit")
    func gruppenZaehlen() {
        let alle = [
            Self.eintrag("a", gruppe: "Werkstatt", bezug: 3),
            Self.eintrag("b", gruppe: "Garten", bezug: 2),
            Self.eintrag("c", gruppe: "Werkstatt", bezug: 1),
        ]
        let gruppen = Archiv.gruppen(alle)
        #expect(gruppen.map(\.name) == ["Werkstatt", "Garten"])
        #expect(gruppen.map(\.anzahl) == [2, 1])
    }

    @Test("Filtern nach Ort und Tätigkeit: beide Bedingungen gelten, die Reihenfolge bleibt")
    func filtern() {
        let alle = [
            Self.eintrag("a", gruppe: "Werkstatt", taetigkeit: "Sägen", bezug: 3),
            Self.eintrag("b", gruppe: "Werkstatt", taetigkeit: "Schleifen", bezug: 2),
            Self.eintrag("c", gruppe: "Garten", taetigkeit: "Sägen", bezug: 1),
        ]
        #expect(Archiv.filtern(alle, gruppe: nil).map(\.id) == ["a", "b", "c"])
        #expect(Archiv.filtern(alle, gruppe: "Werkstatt").map(\.id) == ["a", "b"])
        #expect(Archiv.filtern(alle, gruppe: nil, taetigkeit: "Sägen").map(\.id) == ["a", "c"])
        #expect(Archiv.filtern(alle, gruppe: "Werkstatt", taetigkeit: "Sägen").map(\.id) == ["a"])
        #expect(Archiv.filtern(alle, gruppe: "Himmel").isEmpty)
    }

    @Test("Neueste zuerst; bei gleicher Zeit nach Titel")
    func reihenfolge() {
        let alle = [
            Self.eintrag("b", gruppe: "x", bezug: 5),
            Self.eintrag("c", gruppe: "x", bezug: 9),
            Self.eintrag("a", gruppe: "x", bezug: 5),
        ]
        #expect(Archiv.sortiert(alle).map(\.id) == ["c", "a", "b"])
    }

    @Test("Anzahl-Text: keins, eins, mehrere")
    func anzahlText() {
        #expect(Archiv.anzahlText(art: .videos, anzahl: 0) == "Noch kein Video")
        #expect(Archiv.anzahlText(art: .clips, anzahl: 1) == "1 Clip")
        #expect(Archiv.anzahlText(art: .sounds, anzahl: 31) == "31 Sounds")
        // Für Videos gilt dieselbe Regel wie bei den Formaten.
        #expect(Archiv.anzahlText(art: .videos, anzahl: 8) == Formate.anzahlText(8))
    }

    @Test("Videos: ohne Papierkorb, Format-Name oder „Einzeln“, Dauer wie auf der Video-Seite, Stand aus dem Bestand")
    func videoKacheln() {
        let eins = K.video("Eins", termin: "2026-12-12")
        let zwei = K.video("Zwei", termin: "2026-12-20")
        let weg = K.video("Weg", geloeschtAm: Self.jetzt)
        let eintraege = Archiv.videoEintraege(
            videos: [eins, zwei, weg], formate: [], plaene: [], staende: [eins.id: .fertig],
            tempo: nil, jetzt: Self.jetzt)
        #expect(eintraege.count == 2)
        // Der spätere Termin steht oben.
        #expect(eintraege.map(\.titel) == ["Zwei", "Eins"])
        #expect(eintraege.allSatisfy { $0.gruppe == Formate.nameEinzeln })
        #expect(eintraege.first { $0.videoId == eins.id }?.bildStand == .fertig)
        #expect(eintraege.first { $0.videoId == zwei.id }?.bildStand == .geplant)
        let erwartet = VideoSeiteInhalt.dauerText(video: eins, plan: nil, tempo: nil)
        #expect(eintraege.first { $0.videoId == eins.id }?.dauerText == erwartet)
    }

    @Test("Die Angaben-Zeile lässt „–“ und leere Teile weg")
    func angaben() {
        var kachel = Self.eintrag("a", gruppe: "x", bezug: 1)
        #expect(kachel.angabenText == "0:10 · 1.1.")
        kachel.dauerText = ZahlenText.fehlt
        #expect(kachel.angabenText == "1.1.")
        kachel.datumText = ""
        #expect(kachel.angabenText.isEmpty)
    }
}
