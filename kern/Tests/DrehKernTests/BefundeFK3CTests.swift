import Foundation
import Testing
@testable import DrehKern

/// Befunde aus `berichte/PRUEFUNG_FP3.md` (Auftrag FK3C): M2 Datei-Kürzel an einer Stelle, M3 Kamera ohne Uhr,
/// M5 einzelne Mängel halten die Übergabe aus, G5 kleinere Datei im Ziel und verschobene Ton-Marke.
/// Jeder Test hier schlägt ohne die Änderung fehl.
@Suite("FK3C: Übergabe hält einzelne Mängel aus, Kürzel für Dateien an einer Stelle")
struct BefundeFK3CTests {
    typealias B = UebergabeBeispiel
    typealias K = KamerasProbe

    /// `LIESMICH.txt` der Mappe als Text.
    private func liesMich(_ mappe: UebergabeMappe) -> String {
        guard let datei = mappe.dateien.first(where: { $0.pfad == Uebergabe.liesMichDatei }) else { return "" }
        return String(decoding: datei.inhalt, as: UTF8.self)
    }

    /// Die Clips der Kamera-Probe mit einem anderen Kürzel im Namen (`D13_L02_B_001.mov` → `<Kürzel>_L02_B_001.mov`).
    private func clips(_ clips: [Clip], kuerzel: String) -> [Clip] {
        var neu = clips
        for i in neu.indices {
            neu[i].dateiname = neu[i].dateiname.replacingOccurrences(of: "D13_", with: kuerzel + "_")
        }
        return neu
    }

    // MARK: M2 – ein Weg zum Datei-Kürzel

    @Test("M2: Original und Short mit Kamera B: verschiedene Clip-Namen, Übergabe, Ordner und Geräte-Ordner nehmen das Datei-Kürzel")
    func dateiKuerzelEinWeg() throws {
        let day13 = try Day13.laden()
        let videos = day13.alleVideos
        let original = day13.video("day12")
        let short = day13.video("day12_short1")
        let probe = try K.eingabe()
        let anzeige = try #require(FolgeFarbe.kuerzel(von: short, formate: day13.formate, videos: videos))
        let dateiShort = try #require(FolgeFarbe.dateiKuerzel(von: short, formate: day13.formate, videos: videos))
        #expect(dateiShort != anzeige)

        let clipsOriginal = clips(probe.clips, kuerzel: anzeige)
        let clipsShort = clips(probe.clips, kuerzel: dateiShort)
        let eingabeOriginal = try #require(UebergabeEingabe(
            video: original, formate: day13.formate, videos: videos, plan: probe.plan, drehs: probe.drehs,
            clips: clipsOriginal))
        let eingabeShort = try #require(UebergabeEingabe(
            video: short, formate: day13.formate, videos: videos, plan: probe.plan, drehs: probe.drehs,
            clips: clipsShort))
        #expect(eingabeOriginal.videoKuerzel == anzeige)
        #expect(eingabeShort.videoKuerzel == dateiShort)

        // Die Übergabe läuft für beide, ohne Auslassungen, und keine Datei heißt zweimal.
        let mappeOriginal = try Uebergabe.mappe(eingabeOriginal)
        let mappeShort = try Uebergabe.mappe(eingabeShort)
        #expect(mappeOriginal.ausgelassen.isEmpty)
        #expect(mappeShort.ausgelassen.isEmpty)
        #expect(mappeOriginal.ordner != mappeShort.ordner)
        let alle = mappeOriginal.clips + mappeShort.clips
        #expect(Set(alle).count == alle.count)
        // In der Mappe liegen nur die Clips der Regie (D); die Kamera B kommt über den Geräte-Ordner (unten).
        #expect(mappeOriginal.clips == [anzeige + "_L02_D_001.mov"])
        #expect(mappeShort.clips == [dateiShort + "_L02_D_001.mov"])

        // Geräte-Ordner von B zum Short: gleicher Ordner wie die Mappe der Regie, Clip mit dem Datei-Kürzel.
        let geraetB = probe.clips[K.stelle(probe.clips, K.b)].geraetId
        let ordnerB = try GeraeteOrdner.fuer(
            video: short, formate: day13.formate, videos: videos, drehs: probe.drehs.map(\.dreh),
            clips: clipsShort, geraetId: geraetB)
        #expect(ordnerB.ordner == mappeShort.ordner)
        #expect(ordnerB.clips == [dateiShort + "_L02_B_001.mov"])
    }

    @Test("M2: `vorbereiten` bekommt für einen Short das Datei-Kürzel, für das Original das Kürzel des Videos")
    func vorbereitenNimmtDateiKuerzel() throws {
        let day13 = try Day13.laden()
        let videos = day13.alleVideos
        let original = day13.video("day12")
        let short = day13.video("day12_short1")
        let drehId = try K.eingabe().drehs[0].dreh.id
        let dateiShort = try #require(FolgeFarbe.dateiKuerzel(von: short, formate: day13.formate, videos: videos))
        let dateiOriginal = try #require(FolgeFarbe.dateiKuerzel(von: original, formate: day13.formate, videos: videos))
        let fuerShort = try #require(DrehVorbereiten.fuer(
            video: short, formate: day13.formate, videos: videos, drehNummer: 2, drehId: drehId))
        let fuerOriginal = try #require(DrehVorbereiten.fuer(
            video: original, formate: day13.formate, videos: videos, drehNummer: 2, drehId: drehId))
        #expect(fuerShort.videoKuerzel == dateiShort)
        #expect(fuerShort.videoArt == .short)
        #expect(fuerOriginal.videoKuerzel == dateiOriginal)
        #expect(fuerShort.videoKuerzel != fuerOriginal.videoKuerzel)
        // Der Name, den die Kamera daraus macht, ist ein gültiger Clip-Name mit demselben Kürzel.
        let name = try #require(Clipname(videoKuerzel: fuerShort.videoKuerzel, drehNummer: 2, geraet: .b, nummer: 1))
        #expect(Clipname(text: name.text)?.videoKuerzel == dateiShort)
    }

    // MARK: M3 – Kamera ohne Dreh-Zeit

    @Test("M3: Kamera B mit Clips, aber ohne Dreh-Zeit: an jedem Teil „B ohne Uhr · von Hand anlegen“, nichts verschwindet still")
    func kameraOhneUhr() throws {
        let eingabe = try K.mit { clips in
            clips[K.stelle(clips, K.b)].startDrehMs = nil
        }
        let liste = try Uebergabe.schnittliste(eingabe)
        let ohneUhr = Uebergabe.ohneUhrName(.b)
        #expect(ohneUhr == "B ohne Uhr · von Hand anlegen")
        let aufDerTimeline = K.aufDerTimeline(liste)
        let marker = aufDerTimeline.filter { $0.name == ohneUhr }
        #expect(marker.count == 2)
        #expect(marker.allSatisfy { $0.art == .kamera })
        // Es ist keine Kamera, die „fehlt“: sie hat Clips, nur keine Uhr.
        #expect(!aufDerTimeline.contains { $0.name.hasPrefix("B fehlt") })
        // Der Clip bleibt in der Liste (er muss in den Ordner), hat aber kein Stück.
        #expect(liste.clips.contains { $0.dateiname == K.b })
        #expect(!liste.stuecke.contains { $0.clip == K.b })
        // Die Marker liegen je Teil direkt hinter dem Teil-Marker (gleiche Regel wie „B fehlt“).
        let teile = aufDerTimeline.filter { $0.art == .teil }
        #expect(teile.count == 2)
        for teil in teile {
            let bild = teil.stelleMs / 40 + 1
            #expect(marker.contains { $0.stelleMs / 40 == bild })
        }
        // Mit Uhr ist der Marker weg.
        let mitUhr = try Uebergabe.schnittliste(K.eingabe())
        #expect(!mitUhr.marker.contains { $0.name == ohneUhr })
        let geplant = try Schnittplan(liste)
        #expect(K.einMarkerJeBild(geplant))
    }

    // MARK: M5 – ein Mangel hält die Übergabe nicht auf

    @Test("M5: falsch benannter Clip der Regie: draußen, im Bericht genannt, seine Teile „FEHLT“, die Mappe entsteht")
    func falschBenannterClip() throws {
        let vorher = try Uebergabe.mappe(B.eingabe())
        var clips = try B.clips()
        clips[0].dateiname = "IMG_0001.mov"
        let nachher = try Uebergabe.mappe(B.eingabe(clips: clips))
        #expect(nachher.ausgelassen == [AusgelasseneDatei(name: "IMG_0001.mov", grund: .nameFalsch)])
        #expect(!nachher.clips.contains("IMG_0001.mov"))
        #expect(nachher.clips == [B.l3, B.l4])
        #expect(nachher.fehlendeTeile > vorher.fehlendeTeile)
        #expect(liesMich(nachher).contains("IMG_0001.mov: heißt falsch"))
        #expect(vorher.ausgelassen.isEmpty)
        #expect(!liesMich(vorher).contains("Ausgelassen"))
    }

    @Test("M5: Clip, den der Aufrufer nicht gefunden hat (`fehlendeDateien`): draußen, genannt, Teile „FEHLT“")
    func fehlenderClip() throws {
        let vorher = try Uebergabe.mappe(B.eingabe())
        let nachher = try Uebergabe.mappe(B.eingabe(), fehlendeDateien: [B.l3])
        #expect(nachher.ausgelassen == [AusgelasseneDatei(name: B.l3, grund: .fehlt)])
        #expect(nachher.clips == [B.l2, B.l4])
        #expect(nachher.fehlendeTeile > vorher.fehlendeTeile)
        let fehlt = nachher.schnittliste.marker.filter { $0.art == .fehlt }
        #expect(fehlt.count == nachher.fehlendeTeile)
        #expect(liesMich(nachher).contains(B.l3 + ": fehlt"))
        // Die Schnittliste selbst sagt es genauso.
        let liste = try Uebergabe.schnittliste(B.eingabe(), fehlendeDateien: [B.l3])
        #expect(!liste.stuecke.contains { $0.clip == B.l3 })
    }

    @Test("M5: Clip kürzer als ein Bild: draußen und genannt, nichts bricht ab")
    func zuKurzerClip() throws {
        var clips = try B.clips()
        clips[2].dauerMs = 20
        let nachher = try Uebergabe.mappe(B.eingabe(clips: clips))
        #expect(nachher.ausgelassen == [AusgelasseneDatei(name: B.l4, grund: .zuKurz)])
        #expect(nachher.clips == [B.l2, B.l3])
        #expect(AusgelasseneDatei.bericht(nachher.ausgelassen).contains(B.l4 + ": kürzer als ein Bild"))
    }

    @Test("M5: ein Clip einer Kamera fehlt: die Regie und die andere Kamera bleiben, der Clip steht im Bericht")
    func fehlenderKameraClip() throws {
        let mappe = try Uebergabe.mappe(K.eingabe(), fehlendeDateien: [K.b])
        #expect(mappe.ausgelassen == [AusgelasseneDatei(name: K.b, grund: .fehlt)])
        // Die Mappe hält nur die Clips der Regie (D); die Clips der Kameras gehören in ihre Geräte-Ordner.
        #expect(mappe.clips == [K.d])
        #expect(mappe.fehlendeTeile == 0)
        #expect(!mappe.schnittliste.stuecke.contains { $0.clip == K.b })
        #expect(mappe.schnittliste.stuecke.contains { $0.clip == K.c })
    }

    @Test("M5: Geräte-Ordner einer Kamera lässt einen fehlenden Clip aus und nennt ihn")
    func geraeteOrdnerOhneFehlendenClip() throws {
        var eingabe = try K.eingabe()
        var zweiter = eingabe.clips[K.stelle(eingabe.clips, K.b)]
        zweiter.id = Kennung()
        zweiter.dateiname = "D13_L02_B_002.mov"
        eingabe.clips.append(zweiter)
        let geraetB = zweiter.geraetId
        let ohne = try GeraeteOrdner.fuer(eingabe, geraetId: geraetB, fehlendeDateien: [zweiter.dateiname])
        #expect(ohne.clips == [K.b])
        #expect(ohne.ausgelassen == [AusgelasseneDatei(name: zweiter.dateiname, grund: .fehlt)])
        let alle = try GeraeteOrdner.fuer(eingabe, geraetId: geraetB)
        #expect(alle.clips == [K.b, zweiter.dateiname])
        #expect(alle.ausgelassen.isEmpty)
    }

    @Test("M5: der Bericht nennt jede ausgelassene Datei mit Grund; ohne Auslassung bleibt er leer")
    func berichtText() {
        #expect(AusgelasseneDatei.bericht([]) == "")
        let liste = [
            AusgelasseneDatei(name: "a.mov", grund: .fehlt),
            AusgelasseneDatei(name: "b.mov", grund: .nameFalsch),
            AusgelasseneDatei(name: "c.mov", grund: .zuKurz),
        ]
        let text = AusgelasseneDatei.bericht(liste)
        #expect(text.contains("a.mov: fehlt"))
        #expect(text.contains("b.mov: heißt falsch"))
        #expect(text.contains("c.mov: kürzer als ein Bild"))
    }

    // MARK: G5 – kleinere Datei im Ziel, verschobene Ton-Marke

    @Test("G5: eine kleinere Datei gleichen Namens im Ziel gilt als unfertig und darf ersetzt werden; eine größere nicht")
    func kleinereDateiWirdErsetzt() throws {
        try Uebergabe.pruefeErsetzen(name: B.l2, bytesQuelle: 5_000, bytesZiel: 4_999)
        try Uebergabe.pruefeErsetzen(name: B.l2, bytesQuelle: 5_000, bytesZiel: 0)
        try Uebergabe.pruefeErsetzen(name: B.l2, bytesQuelle: 5_000, bytesZiel: 5_000)
        #expect(throws: ExportFehler.dateiFremd(B.l2)) {
            try Uebergabe.pruefeErsetzen(name: B.l2, bytesQuelle: 5_000, bytesZiel: 5_001)
        }
    }

    @Test("G5: eine Ton-Marke, die auf das früheste Bild rücken musste, heißt „Ton-Marke · verschoben“; die anderen nicht")
    func verschobeneTonMarke() throws {
        #expect(Uebergabe.tonMarkeBenannt(verschoben: false) == "Ton-Marke")
        #expect(Uebergabe.tonMarkeBenannt(verschoben: true) == "Ton-Marke · verschoben")

        // Die Probe: kein Piep am Anfang → alle heißen „Ton-Marke“.
        let normal = try Uebergabe.schnittliste(UebergabeProbe.eingabe())
        let normaleTon = normal.marker.filter { $0.art == .tonMarke }
        #expect(!normaleTon.isEmpty)
        #expect(normaleTon.allSatisfy { $0.name == Uebergabe.tonMarkeName })

        // Dieselbe Probe mit dem Piep im ersten Bild jeder Aufnahme (wie G2): alle rücken und tragen den Zusatz.
        var probe = try UebergabeProbe.eingabe()
        for d in probe.drehs.indices {
            var start = 0
            for i in probe.drehs[d].ereignisse.indices {
                let art = probe.drehs[d].ereignisse[i].art
                if art == .aufnahmeStart {
                    start = probe.drehs[d].ereignisse[i].zeitMs
                } else if art == .tonMarke {
                    probe.drehs[d].ereignisse[i].zeitMs = start
                }
            }
        }
        let frueh = try Uebergabe.schnittliste(probe)
        let fruehTon = frueh.marker.filter { $0.art == .tonMarke }
        #expect(!fruehTon.isEmpty)
        #expect(fruehTon.allSatisfy { $0.name == Uebergabe.tonMarkeBenannt(verschoben: true) })
        // Der Schnittplan und die Datei lassen sich damit bauen.
        _ = try Schnittplan(frueh)
        let erwartet = try Kodierung.lesen(Erwartet.self, aus: try Export.dateien(frueh).erwartet)
        #expect(erwartet.marker.contains { $0.name == Uebergabe.tonMarkeBenannt(verschoben: true) })
    }
}
