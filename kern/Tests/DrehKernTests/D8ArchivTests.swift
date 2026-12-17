import Foundation
import Testing
@testable import DrehKern

/// Auftrag D8, Punkt 2: das Archiv in Ordnern. Erwartet wird, was aus den Eingaben folgt (feste Namen, einfache Zählungen).
@Suite("D8 Archiv: Sichten, Ordner, Ebenen")
struct D8ArchivTests {
    static let jetzt = Zeitpunkt(millisekunden: 1_800_000_000_000)

    static func format(_ name: String, _ kuerzel: String, _ bildformat: Bildformat) -> Format {
        Format(
            kanalId: K.kanal, name: name, farbe: .violett, kuerzel: kuerzel,
            taktZiel: TaktZiel(anzahl: 1, zeitraum: .woche), vorlage: Vorlage(bildformat: bildformat, zielLaengeMs: 60_000))
    }

    /// Zwei Formate (Werkstatt quer, 60 Days hoch), Videos darin, Shorts, ein Video ohne Format und eins im Papierkorb.
    struct Welt {
        let werkstatt = D8ArchivTests.format("Werkstatt", "W", .quer)
        let tage = D8ArchivTests.format("60 Days", "D", .hoch)
        let lang1: Video
        let lang2: Video
        let kurzA: Video
        let kurzB: Video
        let tag1: Video
        let frei: Video
        let weg: Video

        init() {
            lang1 = K.video("Lang 1", formatId: werkstatt.id, termin: "2026-12-01")
            lang2 = K.video("Lang 2", formatId: werkstatt.id, termin: "2026-12-05")
            // Gleiches Format wie das Video: steht nur im Video.
            kurzA = K.video("Kurz A", formatId: werkstatt.id, art: .short, originalId: lang1.id, termin: "2026-12-02")
            // Anderes Format als das Video: steht im Video und in seinem eigenen Format.
            kurzB = K.video("Kurz B", formatId: tage.id, art: .short, originalId: lang1.id, termin: "2026-12-03")
            tag1 = K.video("Tag 1", formatId: tage.id, art: .short, termin: "2026-12-04")
            frei = K.video("Frei", termin: "2026-12-06")
            weg = K.video("Weg", formatId: werkstatt.id, geloeschtAm: D8ArchivTests.jetzt)
        }

        var formate: [Format] { [werkstatt, tage] }

        var eintraege: [ArchivEintrag] {
            Archiv.videoEintraege(
                videos: [lang1, lang2, kurzA, kurzB, tag1, frei, weg], formate: formate, plaene: [], staende: [:],
                tempo: nil, jetzt: D8ArchivTests.jetzt)
        }

        func ebene(_ pfad: [ArchivSchritt] = [], sicht: ArchivSicht = .ordner) -> ArchivEbene {
            Archiv.ebene(art: .videos, sicht: sicht, pfad: pfad, eintraege: eintraege, formate: formate)
        }
    }

    static func eintrag(
        _ id: String, art: ArchivArt, gruppe: String, taetigkeit: String? = nil, bezug: Int
    ) -> ArchivEintrag {
        ArchivEintrag(
            id: id, art: art, titel: id, gruppe: gruppe, taetigkeit: taetigkeit,
            dauerText: "0:10", datumText: "1.1.", bezugszeit: Zeitpunkt(millisekunden: bezug))
    }

    // MARK: Sichten

    @Test("Jede Art hat ihre Sichten; Ordner ist die erste, Chronologisch die letzte")
    func sichten() {
        #expect(ArchivArt.videos.sichten == [.ordner, .chronologisch])
        #expect(ArchivArt.sounds.sichten == [.ordner, .chronologisch])
        #expect(ArchivArt.clips.sichten == [.ordner, .ort, .chronologisch])
        for art in ArchivArt.allCases {
            #expect(art.sichten.first == .ordner)
            #expect(art.sichten.last == .chronologisch)
            #expect(art.standardSicht == .ordner)
        }
    }

    @Test("Eine Sicht, die es für die Art nicht gibt, oder ein unbekannter Text gibt die Standard-Sicht")
    func gueltigeSicht() {
        #expect(ArchivArt.videos.gueltigeSicht(.ort) == .ordner)
        #expect(ArchivArt.clips.gueltigeSicht(.ort) == .ort)
        #expect(ArchivArt.sounds.gueltigeSicht(nil) == .ordner)
        #expect(ArchivArt.sounds.gueltigeSicht(text: "chronologisch") == .chronologisch)
        #expect(ArchivArt.sounds.gueltigeSicht(text: "quatsch") == .ordner)
        #expect(ArchivArt.sounds.gueltigeSicht(text: nil) == .ordner)
        // Der gespeicherte Text ist der rawValue.
        for sicht in ArchivSicht.allCases {
            #expect(ArchivArt.clips.gueltigeSicht(text: sicht.rawValue) == sicht)
        }
    }

    @Test("Der Speicher-Name ist je Art verschieden")
    func schluessel() {
        let namen = ArchivArt.allCases.map(\.sichtSchluessel)
        #expect(Set(namen).count == ArchivArt.allCases.count)
        #expect(ArchivArt.videos.sichtSchluessel == "archiv_sicht_videos")
    }

    @Test("Jede Sicht hat einen Namen")
    func titel() {
        for art in ArchivArt.allCases {
            for sicht in art.sichten {
                #expect(!art.sichtTitel(sicht).isEmpty)
            }
        }
        #expect(ArchivArt.videos.sichtTitel(.chronologisch) == "Chronologisch")
    }

    // MARK: Videos

    @Test("Ebene 1: die Formate in der Reihenfolge des Kanals, „Einzeln“ zuletzt, ohne Papierkorb")
    func videosOberste() {
        let welt = Welt()
        let ebene = welt.ebene()
        #expect(ebene.titel == nil)
        #expect(ebene.pfad.isEmpty)
        #expect(ebene.ordner.map(\.name) == ["Werkstatt", "60 Days", Formate.nameEinzeln])
        #expect(ebene.ordner.map(\.formatId) == [welt.werkstatt.id, welt.tage.id, nil])
        // Im Papierkorb zählt nichts; ein Short im Format seines Videos steht nur im Video.
        #expect(ebene.ordner.map(\.anzahl) == [2, 2, 1])
        #expect(ebene.ordner.map(\.bildformat) == [.quer, .hoch, nil])
        #expect(ebene.ordner[0].anzahlText == Archiv.anzahlText(art: .videos, anzahl: 2))
        #expect(ebene.anzahlText == Archiv.ordnerAnzahlText(3))
        #expect(ebene.eintraege.isEmpty)
    }

    @Test("Ein Format ohne Video hat keinen Ordner")
    func leeresFormat() {
        let welt = Welt()
        let leer = D8ArchivTests.format("Leer", "L", .quer)
        let ebene = Archiv.ebene(
            art: .videos, sicht: .ordner, pfad: [], eintraege: welt.eintraege, formate: [leer] + welt.formate)
        #expect(!ebene.ordner.contains { $0.name == "Leer" })
        #expect(ebene.ordner.count == 3)
    }

    @Test("Ebene 2: ein Format zeigt seine Videos, neueste zuerst; Shorts im selben Format fehlen dort")
    func videosImFormat() {
        let welt = Welt()
        let ebene = welt.ebene([.ordner(welt.werkstatt.id.text)])
        #expect(ebene.titel == "Werkstatt")
        #expect(ebene.pfad == [.ordner(welt.werkstatt.id.text)])
        #expect(ebene.eintraege.map(\.titel) == ["Lang 2", "Lang 1"])
        #expect(ebene.video == nil)
        #expect(ebene.anzahlText == Archiv.anzahlText(art: .videos, anzahl: 2))
        // Der Ordner zeigt so viele, wie seine Kachel sagt.
        #expect(ebene.eintraege.count == ebene.ordner.count + welt.ebene().ordner[0].anzahl)
    }

    @Test("Ein Short in einem anderen Format als sein Video steht in seinem Format und im Video")
    func shortInAnderemFormat() {
        let welt = Welt()
        let tage = welt.ebene([.ordner(welt.tage.id.text)])
        #expect(tage.eintraege.map(\.titel) == ["Tag 1", "Kurz B"])
        let imVideo = welt.ebene([.ordner(welt.werkstatt.id.text), .video(welt.lang1.id)])
        #expect(imVideo.eintraege.map(\.titel).contains("Kurz B"))
    }

    @Test("Ebene 3: ein Video zeigt seine Shorts, neueste zuerst, und sich selbst")
    func shortsImVideo() {
        let welt = Welt()
        let pfad: [ArchivSchritt] = [.ordner(welt.werkstatt.id.text), .video(welt.lang1.id)]
        let ebene = welt.ebene(pfad)
        #expect(ebene.pfad == pfad)
        #expect(ebene.titel == "Lang 1")
        #expect(ebene.video?.videoId == welt.lang1.id)
        #expect(ebene.eintraege.map(\.titel) == ["Kurz B", "Kurz A"])
        #expect(ebene.anzahlText == Archiv.shortsText(ebene.eintraege.count))
        #expect(ebene.eintraege.allSatisfy { $0.originalId == welt.lang1.id })
    }

    @Test("Die Shorts eines Videos: nur die aus ihm, nie es selbst; ohne Shorts leer")
    func shortsAus() {
        let welt = Welt()
        let alle = welt.eintraege
        #expect(Archiv.shorts(aus: welt.lang1.id, in: alle).count == 2)
        #expect(Archiv.shorts(aus: welt.lang2.id, in: alle).isEmpty)
        #expect(Archiv.shorts(aus: welt.tag1.id, in: alle).isEmpty)
        #expect(Archiv.shortsText(0) == "Noch kein Short")
        #expect(Archiv.shortsText(1) == "1 Short")
        #expect(Archiv.shortsText(2) == "2 Shorts")
    }

    @Test("Ein Schritt, den es nicht gibt, fällt samt dem Rest weg")
    func unbekannterSchritt() {
        let welt = Welt()
        #expect(welt.ebene([.ordner("gibt-es-nicht")]).pfad.isEmpty)
        let nurOrdner = welt.ebene([.ordner(welt.werkstatt.id.text), .video(Kennung())])
        #expect(nurOrdner.pfad == [.ordner(welt.werkstatt.id.text)])
        // Ein Video als erster Schritt gilt nicht.
        #expect(welt.ebene([.video(welt.lang1.id)]).pfad.isEmpty)
    }

    @Test("Chronologisch hat keine Ordner und bleibt oben")
    func chronologisch() {
        let welt = Welt()
        let ebene = welt.ebene([.ordner(welt.werkstatt.id.text)], sicht: .chronologisch)
        #expect(ebene.ordner.isEmpty)
        #expect(ebene.pfad.isEmpty)
        #expect(Archiv.ordner(art: .videos, sicht: .chronologisch, eintraege: welt.eintraege, formate: welt.formate).isEmpty)
    }

    @Test("Der Eintrag eines Videos weiß, aus welchem Video er entstanden ist")
    func originalWirdMitgegeben() {
        let welt = Welt()
        let kurz = welt.eintraege.first { $0.videoId == welt.kurzA.id }
        #expect(kurz?.originalId == welt.lang1.id)
        #expect(welt.eintraege.first { $0.videoId == welt.lang1.id }?.originalId == nil)
    }

    @Test("Ein Format, das es nicht mehr gibt, zählt zu „Einzeln“")
    func unbekanntesFormat() {
        let welt = Welt()
        let verwaist = K.video("Verwaist", formatId: Kennung())
        let eintraege = Archiv.videoEintraege(
            videos: [verwaist], formate: welt.formate, plaene: [], staende: [:], tempo: nil, jetzt: Self.jetzt)
        let ordner = Archiv.ordner(art: .videos, sicht: .ordner, eintraege: eintraege, formate: welt.formate)
        #expect(ordner.map(\.id) == [Archiv.ordnerEinzeln])
        #expect(ordner.first?.name == Formate.nameEinzeln)
    }

    // MARK: Clips und Sounds

    static let clips: [ArchivEintrag] = [
        eintrag("a", art: .clips, gruppe: "Werkstatt", taetigkeit: "Hobeln", bezug: 4),
        eintrag("b", art: .clips, gruppe: "Werkstatt", taetigkeit: "Schleifen", bezug: 3),
        eintrag("c", art: .clips, gruppe: "Garten", taetigkeit: "Hobeln", bezug: 2),
        eintrag("d", art: .clips, gruppe: "Garten", taetigkeit: nil, bezug: 1),
    ]

    @Test("Clips: Ordner nach Tätigkeit, nach Namen geordnet; ohne Tätigkeit „Sonstiges“")
    func clipsNachTaetigkeit() {
        let ordner = Archiv.ordner(art: .clips, sicht: .ordner, eintraege: Self.clips, formate: [])
        #expect(ordner.map(\.name) == ["Hobeln", "Schleifen", Archiv.nameSonstiges])
        #expect(ordner.map(\.anzahl) == [2, 1, 1])
        #expect(ordner.allSatisfy { $0.formatId == nil && $0.bildformat == nil })
        #expect(ordner.map(\.anzahl).reduce(0, +) == Self.clips.count)
    }

    @Test("Clips: Ordner nach Ort")
    func clipsNachOrt() {
        let ordner = Archiv.ordner(art: .clips, sicht: .ort, eintraege: Self.clips, formate: [])
        #expect(ordner.map(\.name) == ["Garten", "Werkstatt"])
        #expect(ordner.map(\.anzahl) == [2, 2])
    }

    @Test("Clips: ein Ordner zeigt seine Clips, neueste zuerst")
    func clipsImOrdner() {
        let ebene = Archiv.ebene(
            art: .clips, sicht: .ordner, pfad: [.ordner("Hobeln")], eintraege: Self.clips, formate: [])
        #expect(ebene.titel == "Hobeln")
        #expect(ebene.eintraege.map(\.id) == ["a", "c"])
        #expect(ebene.anzahlText == Archiv.anzahlText(art: .clips, anzahl: 2))
        let amOrt = Archiv.ebene(
            art: .clips, sicht: .ort, pfad: [.ordner("Garten")], eintraege: Self.clips, formate: [])
        #expect(amOrt.eintraege.map(\.id) == ["c", "d"])
    }

    @Test("Clips: Ein Ordner der Sicht Ordner gilt nicht in der Sicht Orte")
    func clipsSichtenGetrennt() {
        let ebene = Archiv.ebene(
            art: .clips, sicht: .ort, pfad: [.ordner("Hobeln")], eintraege: Self.clips, formate: [])
        #expect(ebene.pfad.isEmpty)
    }

    @Test("Sounds: Ordner nach Art (was zu hören ist)")
    func soundsNachArt() {
        let sounds = [
            Self.eintrag("x", art: .sounds, gruppe: "Musik", bezug: 3),
            Self.eintrag("y", art: .sounds, gruppe: "Effekte", bezug: 2),
            Self.eintrag("z", art: .sounds, gruppe: "Musik", bezug: 1),
        ]
        let ordner = Archiv.ordner(art: .sounds, sicht: .ordner, eintraege: sounds, formate: [])
        #expect(ordner.map(\.name) == ["Effekte", "Musik"])
        #expect(ordner.map(\.anzahl) == [1, 2])
        let ebene = Archiv.ebene(art: .sounds, sicht: .ordner, pfad: [.ordner("Musik")], eintraege: sounds, formate: [])
        #expect(ebene.eintraege.map(\.id) == ["x", "z"])
    }

    @Test("Einträge einer anderen Art zählen nicht")
    func andereArt() {
        let gemischt = Self.clips + [Self.eintrag("s", art: .sounds, gruppe: "Musik", bezug: 9)]
        let ordner = Archiv.ordner(art: .clips, sicht: .ordner, eintraege: gemischt, formate: [])
        #expect(ordner.map(\.anzahl).reduce(0, +) == Self.clips.count)
    }

    @Test("Ohne Einträge gibt es keinen Ordner und die Ebene ist leer")
    func leer() {
        let ebene = Archiv.ebene(art: .sounds, sicht: .ordner, pfad: [], eintraege: [], formate: [])
        #expect(ebene.istLeer)
        #expect(ebene.anzahlText == Archiv.ordnerAnzahlText(0))
        #expect(Archiv.ordnerAnzahlText(0) == "Noch kein Ordner")
        #expect(Archiv.ordnerAnzahlText(1) == "1 Ordner")
        #expect(Archiv.ordnerAnzahlText(4) == "4 Ordner")
    }
}
