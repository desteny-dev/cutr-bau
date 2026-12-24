import Foundation
import Testing
@testable import DrehKern

/// Auftrag SC2: die Schnitt-Seite auf dem Kern. Geprüft: der Stand aus der Ablage, Speichern und Neu-Öffnen (die Daten der App
/// nachgestellt), Zeiger und Wahl, Namen. Erfundene Daten aus `SC1Beispiel`.
struct SC2Tests {
    /// Eine Ablage in einem frischen Ordner mit den Clips des Beispiels und leeren Film-Dateien.
    private func ablage(fuer b: SC1Beispiel) throws -> URL {
        let wurzel = FileManager.default.temporaryDirectory.appendingPathComponent("sc2-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: wurzel, withIntermediateDirectories: true)
        let ordner = wurzel.resolvingSymlinksInPath()
        let a = try AufnahmeAblage(ordner: ordner)
        for clip in b.stand.clips {
            try a.clipEintragen(clip)
            let datei = a.filmOrdner.appendingPathComponent(clip.dateiname)
            #expect(FileManager.default.createFile(atPath: datei.path, contents: Data()))
        }
        return ordner
    }

    private func laden(_ b: SC1Beispiel, ordner: URL?, dokument: SchnittDokument?, video: Video? = nil,
                       drehs: [DrehMitEreignissen]? = nil) -> SchnittStand {
        SchnittLader.stand(
            plan: b.stand.plan, video: video ?? b.stand.video, drehs: drehs ?? b.stand.drehs, dokument: dokument,
            geraete: b.stand.geraete, ordner: ordner)
    }

    @Test("Der Stand aus der Ablage hat Clips und Dateien; ohne Ordner ist er leer")
    func standAusAblage() throws {
        let b = SC1Beispiel.bauen()
        let ohne = laden(b, ordner: nil, dokument: nil)
        #expect(ohne.clips.isEmpty)
        #expect(ohne.vorhandeneDateien.isEmpty)
        let ordner = try ablage(fuer: b)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let mit = laden(b, ordner: ordner, dokument: b.stand.dokument)
        #expect(mit.clips.count == b.stand.clips.count)
        #expect(mit.vorhandeneDateien == Set(b.stand.clips.map { $0.dateiname }))
        var gleich = b.stand
        gleich.vorhandeneDateien = mit.vorhandeneDateien
        gleich.clips = mit.clips
        gleich.transkripte = mit.transkripte
        gleich.vorgabeModus = mit.vorgabeModus
        let kurzMit = sc1Kurz(SchnittAnsicht(mit))
        let kurzGleich = sc1Kurz(SchnittAnsicht(gleich))
        #expect(kurzMit == kurzGleich, "\(kurzMit) gegen \(kurzGleich)")
        #expect(SchnittLader.filmOrdner(ordner) != nil)
        #expect(SchnittLader.filmOrdner(nil) == nil)
    }

    @Test("Ein Dokument im Papierkorb zählt nicht")
    func papierkorbDokument() throws {
        let b = SC1Beispiel.bauen()
        var d = SchnittDokument.neu(video: b.stand.video.id)
        d.geloeschtAm = Zeitpunkt(millisekunden: 5)
        #expect(laden(b, ordner: nil, dokument: d).dokument == nil)
    }

    /// Die Daten der App nachgestellt: das Video und das Schnitt-Dokument als Dokumente, die Ereignisse je Dreh.
    private struct Speicher {
        var video: Dokument?
        var schnitt: Dokument?
        var drehs: [DrehMitEreignissen]

        mutating func speichere(_ w: SchnittWirkung, _ schritte: [Schritt]) {
            for s in schritte {
                if case .videoAendern = s.aenderung {
                    video = s.anwenden(auf: video).dokument
                } else {
                    schnitt = s.anwenden(auf: schnitt).dokument
                }
            }
            drehs = drehs.map { d in
                let dazu = w.ereignisse.filter { $0.drehId == d.dreh.id }
                return dazu.isEmpty ? d : DrehMitEreignissen(dreh: d.dreh, ereignisse: d.ereignisse + dazu)
            }
        }
    }

    @Test("Neu öffnen: Take getauscht, Stille aus, Kamera, Raus und Rückgängig sind noch da")
    func nachNeustart() throws {
        let b = SC1Beispiel.bauen(stille: true, mitKameraA: false)
        let ordner = try ablage(fuer: b)
        defer { try? FileManager.default.removeItem(at: ordner) }
        var speicher = Speicher(video: .video(b.stand.video), schnitt: nil, drehs: b.stand.drehs)
        var arbeit = SchnittBearbeitung(laden(b, ordner: ordner, dokument: nil))
        var n = 0
        func jetzt() -> Zeitpunkt { n += 1; return SC1Beispiel.jetzt(n) }
        func neuOeffnen() -> SchnittAnsicht {
            SchnittAnsicht(laden(b, ordner: ordner, dokument: speicher.schnitt?.schnitt, video: speicher.video?.video,
                                 drehs: speicher.drehs))
        }
        func tu(_ w: SchnittWirkung?) throws {
            let wirkung = try #require(w)
            let schritte = arbeit.ausfuehren(wirkung)
            speicher.speichere(wirkung, schritte)
        }

        let vorher = arbeit.ansicht
        #expect(vorher.stilleAn)
        try tu(vorher.tausche(teil: b.teile[1], drehId: b.drehId, nummer: 3, jetzt: jetzt()))
        try tu(arbeit.ansicht.stille(raus: false))
        #expect(arbeit.ansicht.stuecke[1].takeNummer == 3)
        #expect(!arbeit.ansicht.stilleAn)
        let danach = neuOeffnen()
        #expect(danach.stuecke[1].takeNummer == 3)
        #expect(!danach.stilleAn)
        #expect(sc1Kurz(danach) == sc1Kurz(arbeit.ansicht))
        #expect(danach.rohschnitt == arbeit.ansicht.rohschnitt)

        try tu(arbeit.ansicht.kamera(teil: b.teile[1], buchstabe: .a, jetzt: jetzt()))
        try tu(arbeit.ansicht.raus(vonMs: 2_000, bisMs: 3_000, jetzt: jetzt()))
        let mitAllem = neuOeffnen()
        #expect(sc1Kurz(mitAllem) == sc1Kurz(arbeit.ansicht))

        // Rückgängig geht auch nach dem Neu-Öffnen in der Datei weiter: Das Zurücknehmen wird gespeichert.
        let rueckErgebnis = arbeit.rueckgaengig(jetzt: jetzt())
        let rueck = try #require(rueckErgebnis)
        speicher.speichere(rueck.wirkung, rueck.schritte)
        #expect(sc1Kurz(neuOeffnen()) == sc1Kurz(arbeit.ansicht))
        #expect(sc1Kurz(neuOeffnen()) != sc1Kurz(mitAllem))
        let wiederErgebnis = arbeit.wiederholen(jetzt: jetzt())
        let wieder = try #require(wiederErgebnis)
        speicher.speichere(wieder.wirkung, wieder.schritte)
        #expect(sc1Kurz(neuOeffnen()) == sc1Kurz(mitAllem))
    }

    @Test("Zeiger und Wahl")
    func zeigerUndWahl() throws {
        let b = SC1Beispiel.bauen()
        let a = SchnittAnsicht(b.stand)
        #expect(a.stuecke.count == 3)
        let anfang = SchnittWahl.anfang(in: a)
        #expect(anfang.zeigerMs == 0)
        #expect(anfang.teil == a.stuecke.first?.teilId)
        // Zeiger: gehalten im Film, das Stück dort ist gewählt.
        let zu_weit = anfang.zeiger(a.dauerMs + 5_000, in: a)
        #expect(zu_weit.zeigerMs == a.dauerMs - 1)
        #expect(zu_weit.teil == a.stuecke.last?.teilId)
        let davor = zu_weit.zeiger(-3, in: a)
        #expect(davor.zeigerMs == 0)
        #expect(davor.teil == a.stuecke.first?.teilId)
        // Wahl: der Zeiger springt an den Anfang des Stücks, steht er schon darin, bleibt er.
        let zweites = a.stuecke[1]
        let gewaehlt = anfang.waehle(teil: zweites.teilId, in: a)
        #expect(gewaehlt.zeigerMs == zweites.filmVonMs)
        let mitten = gewaehlt.zeiger(zweites.filmVonMs + 1_000, in: a)
        #expect(mitten.waehle(teil: zweites.teilId, in: a).zeigerMs == mitten.zeigerMs)
        #expect(mitten.stueck(in: a)?.teilId == zweites.teilId)
        #expect(anfang.waehle(teil: Kennung(), in: a) == anfang)
        // Nach einer Änderung bleibt das Stück gewählt und der Zeiger liegt darin.
        var arbeit = SchnittBearbeitung(b.stand)
        arbeit.ausfuehren(arbeit.ansicht.raus(vonMs: zweites.filmVonMs + 500, bisMs: zweites.filmVonMs + 1_500, jetzt: SC1Beispiel.jetzt(1)))
        let nachher = mitten.angepasst(an: arbeit.ansicht)
        #expect(nachher.teil == zweites.teilId)
        let neues = try #require(nachher.stueck(in: arbeit.ansicht))
        #expect(nachher.zeigerMs >= neues.filmVonMs)
        #expect(nachher.zeigerMs < neues.filmBisMs)
        // Das Stück gibt es nicht mehr: es gilt das Stück am Zeiger.
        let fremd = SchnittWahl(zeigerMs: 100, teil: Kennung()).angepasst(an: a)
        #expect(fremd.teil == a.stueck(beiMs: 100)?.teilId)
    }

    @Test("Kamera am Zeiger, Anfang des Teils und Griffe von „Stelle raus“")
    func kameraAmZeiger() throws {
        let b = SC1Beispiel.bauen(mitKameraA: false)
        var arbeit = SchnittBearbeitung(b.stand)
        let zweites = arbeit.ansicht.stuecke[1]
        let stelle = zweites.filmVonMs + 3_000
        var wahl = SchnittWahl.anfang(in: arbeit.ansicht).zeiger(stelle, in: arbeit.ansicht)
        #expect(wahl.teilAnfangMs(in: arbeit.ansicht) == nil)
        #expect(wahl.kameraAmZeiger(in: arbeit.ansicht) == zweites.kameras.first?.buchstabe)
        #expect(wahl.kannTeilen(in: arbeit.ansicht) == arbeit.ansicht.kannTeilen(filmMs: stelle))
        let teilen = arbeit.ansicht.teilen(filmMs: stelle, jetzt: SC1Beispiel.jetzt(1))
        arbeit.ausfuehren(teilen)
        wahl = wahl.angepasst(an: arbeit.ansicht)
        let hinten = wahl.zeiger(stelle + 500, in: arbeit.ansicht)
        let neu = try #require(arbeit.ansicht.stueck(teil: zweites.teilId))
        #expect(neu.kameras.count == 2)
        #expect(hinten.teilAnfangMs(in: arbeit.ansicht) == neu.kameras[1].filmVonMs)
        #expect(hinten.kameraAmZeiger(in: arbeit.ansicht) == neu.kameras[1].buchstabe)
        let vorn = hinten.zeiger(zweites.filmVonMs + 100, in: arbeit.ansicht)
        #expect(vorn.teilAnfangMs(in: arbeit.ansicht) == neu.kameras[0].filmVonMs)
        let griffe = try #require(hinten.rausAnfang(in: arbeit.ansicht))
        #expect(griffe.vonMs >= neu.filmVonMs)
        #expect(griffe.bisMs <= neu.filmBisMs)
        #expect(griffe.bisMs > griffe.vonMs)
    }

    @Test("Namen der Stücke kommen aus dem Plan")
    func namen() throws {
        let b = SC1Beispiel.bauen()
        let a = SchnittAnsicht(b.stand)
        for s in a.stuecke {
            let kurz = a.kurzname(teil: s.teilId)
            #expect(!kurz.isEmpty)
            #expect(a.name(teil: s.teilId).hasPrefix(kurz))
        }
        #expect(a.kurzname(teil: Kennung()).isEmpty)
        #expect(a.name(teil: Kennung()).isEmpty)
    }
}
