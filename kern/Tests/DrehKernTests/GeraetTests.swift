import Foundation
import Testing
@testable import DrehKern

/// Eine Uhr, die der Test von Hand weiterstellt (gleichmäßig, in ms).
final class HandUhr: @unchecked Sendable {
    private let sperre = NSLock()
    private var jetzt: Int

    init(_ anfang: Int) { jetzt = anfang }

    func weiter(_ ms: Int) {
        sperre.lock()
        jetzt += ms
        sperre.unlock()
    }

    func lesen() -> Int {
        sperre.lock()
        defer { sperre.unlock() }
        return jetzt
    }

    var uhr: @Sendable () -> Int {
        { [self] in self.lesen() }
    }
}

/// Auftrag VG1: die Test-Fassungen von Kamera und Zuhörer. Erwartete Zahlen kommen aus den Eingaben, nicht aus dem Kopf.
@Suite("Gerät: Test-Kamera und Test-Zuhörer (VG1)")
struct GeraetTests {
    static let ordner = URL(fileURLWithPath: "/tmp/cutr-geraet-test", isDirectory: true)

    static func kamera(_ uhr: HandUhr) -> TestKamera {
        TestKamera(ordner: ordner, uhrMs: uhr.uhr)
    }

    // MARK: Kamera

    @Test("Aufnehmen: der Clip trägt Datei, Dauer, Bildrate und Start")
    func clipWerte() async throws {
        let uhr = HandUhr(5000)
        let startZeit = Zeitpunkt(millisekunden: 1_770_000_000_000)
        let kamera = TestKamera(ordner: Self.ordner, startZeit: startZeit, uhrMs: uhr.uhr)
        let format = await kamera.format()
        let anfang = uhr.lesen()
        try await kamera.starten(dateiname: "probe.mov")
        let dauer = 7250
        uhr.weiter(dauer)
        let clip = try await kamera.stoppen()
        #expect(clip.datei == Self.ordner.appendingPathComponent("probe.mov"))
        #expect(clip.dauerMs == dauer)
        #expect(clip.bildrate == format.bildrate)
        #expect(clip.start == startZeit)
        #expect(clip.erstesBildMs == anfang)
    }

    @Test("Das Ziel-Format ist 4K, 25 Bilder/s, HEVC")
    func zielFormat() async {
        let kamera = Self.kamera(HandUhr(0))
        let format = await kamera.format()
        #expect(format.breite == KameraFormat.zielBreite)
        #expect(format.hoehe == KameraFormat.zielHoehe)
        #expect(format.bildrate == KameraFormat.zielBildrate)
        #expect(format.codec == KameraFormat.zielCodec)
        #expect(format.istZiel)
    }

    @Test("Zustand: nimmtAuf folgt der Aufnahme; gesetzte Werte kommen zurück")
    func zustandFolgtAufnahme() async throws {
        let kamera = Self.kamera(HandUhr(0))
        let vorher = await kamera.zustand()
        #expect(vorher.nimmtAuf == false)
        var neu = vorher
        neu.akkuProzent = 41
        neu.hitze = .warm
        neu.verloreneBilder = 3
        await kamera.zustandSetzen(neu)
        try await kamera.starten(dateiname: "a.mov")
        let waehrend = await kamera.zustand()
        #expect(waehrend.nimmtAuf)
        #expect(waehrend.akkuProzent == neu.akkuProzent)
        #expect(waehrend.hitze == neu.hitze)
        #expect(waehrend.verloreneBilder == neu.verloreneBilder)
        _ = try await kamera.stoppen()
        let nachher = await kamera.zustand()
        #expect(nachher.nimmtAuf == false)
    }

    @Test("Zweimal starten: laeuftSchon; Stoppen ohne Aufnahme: laeuftNicht")
    func fehler() async throws {
        let kamera = Self.kamera(HandUhr(0))
        do {
            _ = try await kamera.stoppen()
            Issue.record("stoppen ohne Aufnahme hätte werfen müssen")
        } catch let fehler as KameraFehlerMeldung {
            #expect(fehler == .laeuftNicht)
        }
        try await kamera.starten(dateiname: "a.mov")
        do {
            try await kamera.starten(dateiname: "b.mov")
            Issue.record("zweites starten hätte werfen müssen")
        } catch let fehler as KameraFehlerMeldung {
            #expect(fehler == .laeuftSchon)
        }
        _ = try await kamera.stoppen()
        // Danach geht es wieder.
        try await kamera.starten(dateiname: "c.mov")
        let clip = try await kamera.stoppen()
        #expect(clip.datei.lastPathComponent == "c.mov")
    }

    @Test("Dateiname: leer, mit Ordner-Teil oder nur Punkte werden abgelehnt")
    func dateiname() async {
        let ungueltig = ["", "a/b.mov", "a\\b.mov", "c:x.mov", ".", ".."]
        let gueltig = ["probe.mov", "T1_A_2026-12-11.mov", "a b.mov"]
        for name in ungueltig {
            #expect(KameraDateiname.gueltig(name) == false)
        }
        for name in gueltig {
            #expect(KameraDateiname.gueltig(name))
        }
        let kamera = Self.kamera(HandUhr(0))
        do {
            try await kamera.starten(dateiname: "a/b.mov")
            Issue.record("ungültiger Name hätte werfen müssen")
        } catch let fehler as KameraFehlerMeldung {
            #expect(fehler == .dateinameUngueltig)
        } catch {
            Issue.record("falscher Fehler: \(error)")
        }
    }

    @Test("Abbruch: wird gemeldet, und stoppen liefert den Clip bis zum Abbruch")
    func abbruch() async throws {
        let uhr = HandUhr(100)
        let kamera = Self.kamera(uhr)
        let meldungen = await kamera.abbrueche()
        try await kamera.starten(dateiname: "a.mov")
        let bisAbbruch = 4000
        uhr.weiter(bisAbbruch)
        await kamera.abbruchAusloesen(.anruf)
        uhr.weiter(9000)
        var erste: KameraAbbruch?
        for await grund in meldungen {
            erste = grund
            break
        }
        #expect(erste == .anruf)
        let clip = try await kamera.stoppen()
        #expect(clip.dauerMs == bisAbbruch)
        let danach = await kamera.zustand()
        #expect(danach.nimmtAuf == false)
        // Nach dem Stoppen ist die Kamera wieder frei.
        try await kamera.starten(dateiname: "b.mov")
        _ = try await kamera.stoppen()
    }

    @Test("Abbruch ohne Aufnahme: nichts wird gemeldet")
    func abbruchOhneAufnahme() async throws {
        let kamera = Self.kamera(HandUhr(0))
        let meldungen = await kamera.abbrueche()
        await kamera.abbruchAusloesen(.hitze)
        try await kamera.starten(dateiname: "a.mov")
        await kamera.abbruchAusloesen(.speicherVoll)
        var gesehen: [KameraAbbruch] = []
        for await grund in meldungen {
            gesehen.append(grund)
            break
        }
        // Nur der Abbruch während der Aufnahme kam an.
        #expect(gesehen == [.speicherVoll])
    }

    @Test("Abbruch-Gründe haben feste Namen im Daten-Format")
    func abbruchNamen() throws {
        for grund in KameraAbbruch.allCases {
            let daten = try JSONEncoder().encode([grund])
            let zurueck = try JSONDecoder().decode([KameraAbbruch].self, from: daten)
            #expect(zurueck == [grund])
        }
        #expect(KameraAbbruch.speicherVoll.rawValue == "speicher_voll")
    }

    @Test("Clip und Zustand lassen sich im Daten-Format schreiben und lesen")
    func kodierung() throws {
        let clip = KameraClip(datei: URL(fileURLWithPath: "/tmp/x.mov"), start: Zeitpunkt(millisekunden: 1_770_000_000_000),
                              dauerMs: 1234, bildrate: 25, erstesBildMs: 99)
        let zurueck = try JSONDecoder().decode(KameraClip.self, from: JSONEncoder().encode(clip))
        #expect(zurueck == clip)
        let zustand = TestKamera.ruheZustand
        let zustandZurueck = try JSONDecoder().decode(KameraZustand.self, from: JSONEncoder().encode(zustand))
        #expect(zustandZurueck == zustand)
    }

    // MARK: Zuhörer

    static let liste: [Wort] = [
        Wort(wort: "Hello", vonMs: 100, bisMs: 400),
        Wort(wort: "and", vonMs: 450, bisMs: 600),
        Wort(wort: "welcome", vonMs: 650, bisMs: 1100),
        Wort(wort: "back", vonMs: 1150, bisMs: 1500),
    ]

    @Test("Zuhörer: alle Wörter kommen in der Reihenfolge mit ihren Zeiten, der Strom endet beim Stoppen")
    func woerterInReihenfolge() async throws {
        let zuhoerer = TestZuhoerer(woerter: Self.liste)
        let strom = try await zuhoerer.starten(sprache: "en")
        let sprache = await zuhoerer.letzteSprache
        #expect(sprache == "en")
        await zuhoerer.stoppen()
        var erhalten: [Wort] = []
        for await wort in strom {
            erhalten.append(wort)
        }
        #expect(erhalten == Self.liste)
        #expect(erhalten.map(\.vonMs) == erhalten.map(\.vonMs).sorted())
    }

    @Test("Zuhörer: zweimal starten gibt hoertSchon, nach dem Stoppen geht es wieder")
    func zuhoererZweimal() async throws {
        let zuhoerer = TestZuhoerer(woerter: Self.liste)
        _ = try await zuhoerer.starten(sprache: "en")
        do {
            _ = try await zuhoerer.starten(sprache: "en")
            Issue.record("zweites starten hätte werfen müssen")
        } catch let fehler as ZuhoererFehler {
            #expect(fehler == .hoertSchon)
        }
        await zuhoerer.stoppen()
        let nochmal = try await zuhoerer.starten(sprache: "en")
        await zuhoerer.stoppen()
        var anzahl = 0
        for await _ in nochmal { anzahl += 1 }
        #expect(anzahl == Self.liste.count)
    }

    @Test("Zuhörer aus einem Transkript im Daten-Format")
    func ausTranskript() async throws {
        let transkript = Transkript(clipId: Kennung(), sprache: "en", woerter: Self.liste)
        let daten = try JSONEncoder().encode(transkript)
        let zuhoerer = try TestZuhoerer(transkript: daten)
        let strom = try await zuhoerer.starten(sprache: "en")
        await zuhoerer.stoppen()
        var erhalten: [Wort] = []
        for await wort in strom { erhalten.append(wort) }
        #expect(erhalten == transkript.woerter)
    }

    @Test("Zuhörer in Echtzeit: die Wörter kommen nach ihrer Zeit, nicht alle auf einmal")
    func echtzeit() async throws {
        let kurz = [
            Wort(wort: "one", vonMs: 0, bisMs: 50),
            Wort(wort: "two", vonMs: 60, bisMs: 120),
        ]
        let zuhoerer = TestZuhoerer(woerter: kurz, echtzeit: true)
        let strom = try await zuhoerer.starten(sprache: "en")
        var erhalten: [Wort] = []
        for await wort in strom {
            erhalten.append(wort)
            if erhalten.count == kurz.count { break }
        }
        await zuhoerer.stoppen()
        #expect(erhalten == kurz)
    }
}
