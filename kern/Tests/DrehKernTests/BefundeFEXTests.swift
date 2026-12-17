import Foundation
import Testing
@testable import DrehKern

/// Auftrag FEX: die übrigen Befunde aus `berichte/PRUEFUNG_FP2.md` (M6, M7, G2, G7; G3 steht in MaterialTests).
/// Jeder Test hier schlägt ohne die Änderung fehl. Erwartete Zahlen kommen aus dem Stand vor dem Schritt oder aus dem Code.
@Suite("FEX: ein Fehler stoppt nicht die Übergabe, kein Name doppelt, Ton-Marke, Kurztitel, Kamera-Satz")
struct BefundeFEXTests {
    typealias B = UebergabeBeispiel
    typealias Z = ZahlenBau

    // MARK: M6 – ein Mangel stoppt nicht die ganze Übergabe

    @Test("M6: fehlt die Datei zu einem Teil, entsteht die Mappe trotzdem: ein Stück weniger, ein „FEHLT“ mehr")
    func dateiFehltTeilWirdFehlt() throws {
        let vorher = try Uebergabe.mappe(B.eingabe())
        var clips = try B.clips()
        clips.removeAll { $0.dateiname == B.l4 }
        let nachher = try Uebergabe.mappe(B.eingabe(clips: clips))

        #expect(nachher.teile == vorher.teile - 1)
        #expect(nachher.fehlendeTeile == vorher.fehlendeTeile + 1)
        #expect(nachher.clips == vorher.clips.filter { $0 != B.l4 })
        let fehlt = nachher.schnittliste.marker.filter { $0.art == .fehlt }.map(\.name)
        #expect(fehlt.contains("FEHLT: Warten"))
        // Die übrigen Stücke bleiben dieselben.
        #expect(nachher.schnittliste.stuecke == vorher.schnittliste.stuecke.filter { $0.clip != B.l4 })
    }

    @Test("M6: ist die Datei zu kurz für den Take, wird der Teil „FEHLT“ statt eines Fehlers")
    func dateiZuKurzWirdFehlt() throws {
        let vorher = try Uebergabe.mappe(B.eingabe())
        var clips = try B.clips()
        let stelle = try #require(clips.firstIndex { $0.dateiname == B.l4 })
        clips[stelle].dauerMs = 5000
        let nachher = try Uebergabe.mappe(B.eingabe(clips: clips))
        #expect(nachher.fehlendeTeile == vorher.fehlendeTeile + 1)
        #expect(nachher.schnittliste.marker.contains { $0.art == .fehlt && $0.name == "FEHLT: Warten" })
    }

    @Test("M6: ein Fehler, der wirklich stoppt, nennt den Clip oder den Teil")
    func fehlerNennenWas() throws {
        var clips = try B.clips()
        clips[1].bildrate = 30
        let abweichend = clips[1].dateiname
        do {
            _ = try Uebergabe.schnittliste(B.eingabe(clips: clips))
            Issue.record("Verschiedene Bildraten müssen die Übergabe stoppen")
        } catch let fehler as ExportFehler {
            #expect(fehler == ExportFehler.bildratenVerschieden(abweichend))
            #expect(fehler.description.contains(abweichend))
        }

        // Kein Teil hat einen Take: der Fehler nennt den ersten Teil des Plans.
        var leer = try B.eingabe()
        for index in leer.drehs.indices { leer.drehs[index].ereignisse = [] }
        do {
            _ = try Uebergabe.schnittliste(leer)
            Issue.record("Ohne Takes darf keine Timeline entstehen")
        } catch let fehler as ExportFehler {
            let ersterTeil = try #require(try B.eingabe().plan.abschnitte.first?.teile.first?.titel)
            #expect(fehler.description.contains(ersterTeil))
        }
    }

    @Test("M6: die Dauer eines Clips in Bildern wird abgerundet (30 020 ms bei 25 Bildern/s = 750, nicht 751)")
    func dauerAbgerundet() throws {
        #expect(Bilder.ganze(ms: 30_020, bildrate: 25) == 750)
        // Dagegen rundet die Stelle im Clip: das Bild, in dem ein Zeitpunkt liegt.
        #expect(Bilder.aus(ms: 30_020, bildrate: 25) != Bilder.ganze(ms: 30_020, bildrate: 25))

        let datei = "D13_L01_D_001.mov"
        let liste = Schnittliste(
            name: "Probe", bildrate: 25, breite: 1080, hoehe: 1920,
            clips: [SchnittClip(dateiname: datei, dauerMs: 30_020, start: Zeitpunkt(millisekunden: 0), geraet: .d)],
            stuecke: [Stueck(clip: datei, vonMs: 0, bisMs: 30_000, name: "Probe")])
        let plan = try Schnittplan(liste)
        #expect(try #require(plan.clips.first).dauerBilder == Bilder.ganze(ms: 30_020, bildrate: 25))
    }

    @Test("M6: ein Clip mit angefangenem letzten Bild: das Stück reicht höchstens bis zum letzten ganzen Bild")
    func stueckEndetAmLetztenGanzenBild() throws {
        var clips = try B.clips()
        let stelle = try #require(clips.firstIndex { $0.dateiname == B.l4 })
        clips[stelle].dauerMs = 41_020  // 1025,5 Bilder
        let liste = try Uebergabe.schnittliste(B.eingabe(clips: clips))
        let plan = try Schnittplan(liste)
        let geplant = try #require(plan.clips.first { $0.dateiname == B.l4 })
        #expect(geplant.dauerBilder == Bilder.ganze(ms: 41_020, bildrate: 25))
        for stueck in plan.stuecke where stueck.clip == B.l4 {
            #expect(stueck.quelleBis <= geplant.dauerBilder)
        }
    }

    // MARK: M7 – kein Name doppelt

    @Test("M7: Original und seine Shorts tragen verschiedene Datei-Kürzel; die Anzeige-Kürzel bleiben gleich")
    func shortBekommtEigenesDateiKuerzel() throws {
        let day13 = try Day13.laden()
        let videos = day13.alleVideos
        let original = day13.video("day12")
        let short1 = day13.video("day12_short1")
        let short2 = day13.video("day12_short2")
        func datei(_ v: Video) -> String? { FolgeFarbe.dateiKuerzel(von: v, formate: day13.formate, videos: videos) }
        func anzeige(_ v: Video) -> String? { FolgeFarbe.kuerzel(von: v, formate: day13.formate, videos: videos) }

        let namen = [datei(original), datei(short1), datei(short2)]
        #expect(!namen.contains { $0 == nil })
        #expect(Set(namen.compactMap { $0 }).count == 3)
        // Die Anzeige (Plakette) bleibt: ein Short trägt das Kürzel seines Originals.
        #expect(anzeige(short1) == anzeige(original))
        // Das Datei-Kürzel des Originals ist sein Kürzel; das des Shorts hängt `S<Nummer>` daran.
        let kuerzel = try #require(anzeige(original))
        #expect(datei(original) == kuerzel)
        #expect(datei(short1) == kuerzel + FolgeFarbe.shortMarke + "1")
        #expect(datei(short2) == kuerzel + FolgeFarbe.shortMarke + "2")
        // Jedes davon ist ein gültiges Clip-Kürzel; ohne Nummer nach dem S nicht.
        for name in namen.compactMap({ $0 }) { #expect(Clipname.istKuerzel(name)) }
        #expect(!Clipname.istKuerzel(kuerzel + "S"))
        #expect(!Clipname.istKuerzel(kuerzel + "S1X"))
    }

    @Test("M7: aus den verschiedenen Datei-Kürzeln folgen verschiedene Clip-Namen und Mappen-Namen")
    func clipUndMappeNamenVerschieden() throws {
        let original = try #require(Clipname(videoKuerzel: "D13", drehNummer: 1, geraet: .d, nummer: 1))
        let short = try #require(Clipname(videoKuerzel: "D13S1", drehNummer: 1, geraet: .d, nummer: 1))
        #expect(original.text != short.text)
        // Der Name lässt sich wieder lesen, mit dem Short-Kürzel.
        #expect(Clipname(text: short.text)?.videoKuerzel == "D13S1")
        let tag = Kalendertag(jahr: 2026, monat: 12, tag: 10)
        #expect(Uebergabe.ordnerName(videoKuerzel: "D13", tag: tag) != Uebergabe.ordnerName(videoKuerzel: "D13S1", tag: tag))
        #expect(Uebergabe.fcpxmlDatei(videoKuerzel: "D13") != Uebergabe.fcpxmlDatei(videoKuerzel: "D13S1"))
    }

    @Test("M7: freie Clips zählen über alle Geräte; zwei Geräte „D“ ergeben nie denselben Namen")
    func freieClipsOhneDoppelnamen() throws {
        let start = Zeitpunkt(millisekunden: 1_797_000_000_000)  // ein Tag, an dem nichts sonst liegt
        var vorhandene: [String] = []
        var namen: [String] = []
        // Abwechselnd zwei Geräte mit demselben Buchstaben.
        for _ in 0..<4 {
            let name = try #require(FreiDrehen.naechsterName(start: start, geraet: .d, vorhandene: vorhandene))
            namen.append(name.text)
            vorhandene.append(name.text)
        }
        #expect(Set(namen).count == namen.count)
        // Ein anderes Gerät am selben Tag setzt die Zählung fort, es beginnt nicht wieder bei 001.
        let weiter = try #require(FreiDrehen.naechsterName(start: start, geraet: .b, vorhandene: vorhandene))
        #expect(!vorhandene.contains(weiter.text))
        let hoechste = vorhandene.compactMap(FreiClipname.init(text:)).map(\.nummer).max() ?? 0
        #expect(weiter.nummer == hoechste + 1)
    }

    @Test("M7/G5: eine größere Datei unter demselben Namen wird nie überschrieben; gleich große und kleinere schon")
    func nichtsFremdesUeberschreiben() throws {
        try Uebergabe.pruefeErsetzen(name: B.l2, bytesQuelle: 1_000, bytesZiel: 1_000)
        try Uebergabe.pruefeErsetzen(name: B.l2, bytesQuelle: 1_000, bytesZiel: 999)  // kleiner = unfertig (FK3C G5)
        do {
            try Uebergabe.pruefeErsetzen(name: B.l2, bytesQuelle: 1_000, bytesZiel: 1_001)
            Issue.record("Eine andere Datei unter demselben Namen darf nicht ersetzt werden")
        } catch let fehler as ExportFehler {
            #expect(fehler == ExportFehler.dateiFremd(B.l2))
            #expect(fehler.description.contains(B.l2))
        }
    }

    // MARK: G2 – der Piep nie auf den ersten Bildern

    @Test("G2: die Ton-Marke liegt frühestens 2 Bilder nach dem Anfang des Clips, auch wenn der Piep früher kam")
    func tonMarkeNichtAmAnfang() throws {
        var probe = try UebergabeProbe.eingabe()
        for d in probe.drehs.indices {
            var start = 0
            for i in probe.drehs[d].ereignisse.indices {
                let art = probe.drehs[d].ereignisse[i].art
                if art == .aufnahmeStart {
                    start = probe.drehs[d].ereignisse[i].zeitMs
                } else if art == .tonMarke {
                    probe.drehs[d].ereignisse[i].zeitMs = start  // Piep im ersten Bild
                }
            }
        }
        let liste = try Uebergabe.schnittliste(probe)
        let ton = liste.marker.filter { $0.art == .tonMarke }
        #expect(!ton.isEmpty)
        let frueh = Uebergabe.tonMarkeFruehestensMs(bildrate: liste.bildrate)
        #expect(frueh == Bilder.ms(bild: 2, bildrate: liste.bildrate))
        #expect(ton.allSatisfy { $0.stelleMs >= frueh })
        // Der Schnittplan lässt sich damit bauen.
        _ = try Schnittplan(liste)
    }

    // MARK: G7 – Kurztitel und „nur Kamera“

    @Test("G7: ohne Feld, Kürzel und Wort im Titel steht ein Ersatz, nie ein leerer Kurztitel", arguments: ["", "   ", "\n"])
    func kurztitelNieLeer(titel: String) {
        let text = Kurztitel.anzeige(von: K.video(titel), formate: [], videos: [])
        #expect(!text.isEmpty)
        #expect(text == Kurztitel.ersatz)
        #expect(Kurztitel.istGueltig(text))
    }

    @Test("G7: ein Kürzel mit hoher Folge-Nummer wird auf 6 Zeichen gekürzt")
    func kuerzelHoechstensSechs() throws {
        let video = K.video("Irgendein Titel", folgeNummer: 1_234_567)
        let ganz = try #require(FolgeFarbe.kuerzel(von: video, formate: [], videos: []))
        #expect(ganz.count > Kurztitel.hoechstens)
        let text = Kurztitel.anzeige(von: video, formate: [], videos: [])
        #expect(text.count <= Kurztitel.hoechstens)
        #expect(text == String(ganz.prefix(Kurztitel.hoechstens)))
        #expect(Kurztitel.istGueltig(text))
    }

    @Test("G7: „nur Kamera C“ nur, wenn C das ganze Fenster deckt; überlappende Stücke zählen einmal")
    func nurKameraBrauchtDasGanzeFenster() {
        // Fenster 1:40–2:20 (40 s). Zwei gleiche Stücke von C bis 2:00 decken nur 20 s, nicht zweimal 20 s.
        let doppelt = [Z.stueck(Z.a, "Form bauen", 0, 120, .c), Z.stueck(Z.a, "Form bauen", 0, 120, .c)]
        let luecke = Zahlen.auffaelligkeit(Z.abfall100bis140, stellen: doppelt).satzText
        #expect(!luecke.contains("nur Kamera"))
        // Dasselbe ohne Lücke: C deckt das ganze Fenster → der Halbsatz bleibt.
        let ganz = [Z.stueck(Z.a, "Form bauen", 0, 400, .c), Z.stueck(Z.a, "Form bauen", 100, 200, .c)]
        #expect(Zahlen.auffaelligkeit(Z.abfall100bis140, stellen: ganz).satzText.hasSuffix(", nur Kamera C."))
        // Aneinanderstoßende Stücke derselben Kamera decken ebenfalls das ganze Fenster.
        let anschluss = [Z.stueck(Z.a, "Form bauen", 0, 120, .c), Z.stueck(Z.a, "Form bauen", 120, 400, .c)]
        #expect(Zahlen.auffaelligkeit(Z.abfall100bis140, stellen: anschluss).satzText.hasSuffix(", nur Kamera C."))
    }
}
