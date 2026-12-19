import Foundation
import Testing
@testable import DrehKern

/// Auftrag D9, Archiv: Suche im gewählten Bereich (Titel, Gruppe, Tätigkeit; ohne Groß/klein und Akzente) und der Ort-Filter
/// der Clips. Erwartet werden feste Kennungen aus den Eingaben, keine gerechneten Zahlen.
@Suite("D9 Archiv: Suche und Ort-Filter")
struct D9ArchivTests {
    static func eintrag(
        _ id: String, art: ArchivArt, titel: String, gruppe: String, taetigkeit: String? = nil, bezug: Int
    ) -> ArchivEintrag {
        ArchivEintrag(
            id: id, art: art, titel: titel, gruppe: gruppe, taetigkeit: taetigkeit,
            dauerText: "0:10", datumText: "1.1.", bezugszeit: Zeitpunkt(millisekunden: bezug))
    }

    /// Erfundene Einträge: Clips an zwei Orten, ein Sound, ein Video.
    static let alle: [ArchivEintrag] = [
        eintrag("c1", art: .clips, titel: "Brett kürzen", gruppe: "Werkstatt", taetigkeit: "Sägen", bezug: 6),
        eintrag("c2", art: .clips, titel: "Kante glätten", gruppe: "Werkstatt", taetigkeit: "Schleifen", bezug: 5),
        eintrag("c3", art: .clips, titel: "Äpfel", gruppe: "Garten", taetigkeit: "Ernten", bezug: 4),
        eintrag("c4", art: .clips, titel: "Ast ab", gruppe: "Garten", taetigkeit: "Sägen", bezug: 3),
        eintrag("s1", art: .sounds, titel: "Sägen leise", gruppe: "Effekte", bezug: 2),
        eintrag("v1", art: .videos, titel: "Werkbank bauen", gruppe: "Werkstatt", bezug: 1),
    ]

    static var clips: [ArchivEintrag] { alle.filter { $0.art == .clips } }

    // MARK: Suche

    @Test("Leerer Text oder nur Leerzeichen: keine Suche, alle Einträge in derselben Reihenfolge")
    func leererText() {
        #expect(Archiv.sucht("") == false)
        #expect(Archiv.sucht("   ") == false)
        #expect(Archiv.sucht(" a ") == true)
        #expect(Archiv.suchen(Self.alle, text: "").map(\.id) == Self.alle.map(\.id))
        #expect(Archiv.suchen(Self.alle, text: "  \n ").map(\.id) == Self.alle.map(\.id))
    }

    @Test("Findet im Titel, in der Gruppe und in der Tätigkeit")
    func dreiFelder() {
        #expect(Archiv.suchen(Self.clips, text: "Brett").map(\.id) == ["c1"])
        #expect(Archiv.suchen(Self.clips, text: "Garten").map(\.id) == ["c3", "c4"])
        #expect(Archiv.suchen(Self.clips, text: "Schleifen").map(\.id) == ["c2"])
        #expect(Archiv.suchen(Self.clips, text: "Hobeln").isEmpty)
    }

    @Test("Ohne Rücksicht auf Groß/klein und Akzente")
    func faltung() {
        #expect(Archiv.suchen(Self.clips, text: "SÄGEN").map(\.id) == ["c1", "c4"])
        #expect(Archiv.suchen(Self.clips, text: "sagen").map(\.id) == ["c1", "c4"])
        #expect(Archiv.suchen(Self.clips, text: "apfel").map(\.id) == ["c3"])
        #expect(Archiv.suchen(Self.clips, text: "kurzen").map(\.id) == ["c1"])
    }

    @Test("Mehrere Wörter: jedes muss vorkommen, egal in welchem Feld")
    func mehrereWoerter() {
        #expect(Archiv.suchen(Self.clips, text: "sägen garten").map(\.id) == ["c4"])
        #expect(Archiv.suchen(Self.clips, text: "  werkstatt   sägen ").map(\.id) == ["c1"])
        #expect(Archiv.suchen(Self.clips, text: "sägen hobeln").isEmpty)
    }

    @Test("Treffer: nur der gewählte Bereich, neueste zuerst")
    func trefferImBereich() {
        let clips = Archiv.treffer(art: .clips, text: "sägen", eintraege: Self.alle)
        #expect(clips.map(\.id) == ["c1", "c4"])
        let sounds = Archiv.treffer(art: .sounds, text: "sägen", eintraege: Self.alle)
        #expect(sounds.map(\.id) == ["s1"])
        let videos = Archiv.treffer(art: .videos, text: "werk", eintraege: Self.alle)
        #expect(videos.map(\.id) == ["v1"])
        let umgedreht = Archiv.treffer(art: .clips, text: "", eintraege: Array(Self.alle.reversed()))
        #expect(umgedreht.map(\.id) == Archiv.sortiert(Self.clips).map(\.id))
    }

    @Test("Ohne Treffer steht „Kein Treffer“, sonst die Zahl wie überall")
    func trefferText() {
        #expect(Archiv.trefferText(art: .clips, anzahl: 0) == Archiv.keinTreffer)
        #expect(Archiv.trefferText(art: .clips, anzahl: 1) == Archiv.anzahlText(art: .clips, anzahl: 1))
        #expect(Archiv.trefferText(art: .sounds, anzahl: 3) == Archiv.anzahlText(art: .sounds, anzahl: 3))
    }

    @Test("Platzhalter nennt den Bereich")
    func hinweis() {
        #expect(ArchivArt.clips.suchHinweis == "In Clips suchen")
        #expect(ArchivArt.videos.suchHinweis.contains(ArchivArt.videos.titel))
    }

    // MARK: Ort-Filter

    @Test("Nur Clips haben den Ort-Filter; die Orte kommen nach Namen geordnet mit ihrer Zahl")
    func orte() {
        #expect(ArchivArt.clips.hatOrtFilter)
        #expect(!ArchivArt.videos.hatOrtFilter)
        #expect(!ArchivArt.sounds.hatOrtFilter)
        let orte = Archiv.orte(art: .clips, eintraege: Self.alle)
        #expect(orte.map(\.name) == ["Garten", "Werkstatt"])
        #expect(orte.map(\.anzahl) == [2, 2])
        #expect(Archiv.orte(art: .videos, eintraege: Self.alle).isEmpty)
        #expect(Archiv.orte(art: .sounds, eintraege: Self.alle).isEmpty)
    }

    @Test("Ein gewählter Ort filtert Ordner und Inhalt; bei Videos und Sounds gilt er nicht")
    func ortFiltert() {
        let garten = Archiv.nurArt(.clips, ort: "Garten", eintraege: Self.alle)
        #expect(garten.map(\.id) == ["c3", "c4"])
        let ordner = Archiv.ordner(art: .clips, sicht: .ordner, eintraege: garten, formate: [])
        #expect(ordner.map(\.name) == ["Ernten", "Sägen"])
        let ebene = Archiv.ebene(art: .clips, sicht: .ordner, pfad: [.ordner("Sägen")], eintraege: garten, formate: [])
        #expect(ebene.eintraege.map(\.id) == ["c4"])
        let ohneOrt = Archiv.ebene(
            art: .clips, sicht: .ordner, pfad: [.ordner("Sägen")],
            eintraege: Archiv.nurArt(.clips, ort: nil, eintraege: Self.alle), formate: [])
        #expect(ohneOrt.eintraege.map(\.id) == ["c1", "c4"])
        #expect(Archiv.nurArt(.sounds, ort: "Garten", eintraege: Self.alle).map(\.id) == ["s1"])
    }

    @Test("Suche und Ort zusammen")
    func sucheMitOrt() {
        let treffer = Archiv.treffer(art: .clips, text: "sägen", ort: "Werkstatt", eintraege: Self.alle)
        #expect(treffer.map(\.id) == ["c1"])
    }

    @Test("Ein Ort, den es nicht gibt, gilt nicht; der Knopf zeigt „Alle Orte“ oder den Ort")
    func gueltigerOrt() {
        #expect(Archiv.gueltigerOrt("Garten", art: .clips, eintraege: Self.alle) == "Garten")
        #expect(Archiv.gueltigerOrt("Keller", art: .clips, eintraege: Self.alle) == nil)
        #expect(Archiv.gueltigerOrt("Garten", art: .sounds, eintraege: Self.alle) == nil)
        #expect(Archiv.gueltigerOrt(nil, art: .clips, eintraege: Self.alle) == nil)
        #expect(Archiv.ortFilterText(nil) == Archiv.alleOrte)
        #expect(Archiv.ortFilterText("Garten") == "Garten")
    }
}
