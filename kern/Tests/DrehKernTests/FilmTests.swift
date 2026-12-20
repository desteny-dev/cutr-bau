import Foundation
import Testing
@testable import DrehKern

// Auftrag E06: der Film zum Ansehen (aus dem Rohschnitt über den Bau-Plan) und die Wiedergabe eines Takes.

@Suite("Film: Rohschnitt als ein Film")
struct FilmTests {
    typealias Bau = RohBau

    /// Die Namen aller Dateien der Clips (Original).
    static func dateien(_ clips: [Clip]) -> Set<String> {
        Set(clips.map(\.dateiname))
    }

    /// Das Beispiel Day 13 mit drei Kameras: alle Dateien da.
    static func beispiel(vorhanden: Bool = true, schnitt: SchnittDokument? = nil) throws -> (FilmErgebnis, RohschnittEingabe) {
        let e = try RohschnittBeispiel.eingabe()
        let ergebnis = FilmBau.bauen(
            plan: e.plan, drehs: e.drehs, clips: e.clips, geraete: e.geraete, schnitt: schnitt,
            vorhandeneDateien: vorhanden ? dateien(e.clips) : [])
        return (ergebnis, e)
    }

    @Test("Beispiel-Dreh: Stücke in der Reihenfolge des Rohschnitts, nahtlos, so lang wie der Rohschnitt, mit Datei")
    func beispielReihenfolge() throws {
        let (ergebnis, e) = try Self.beispiel()
        let film = ergebnis.film
        let roh = Rohschnitt.rechnen(e)

        #expect(film.stuecke.count >= 3)
        #expect(film.stuecke.map(\.teilId) == roh.stuecke.map(\.teilId))
        #expect(film.dauerMs == roh.dauerMs)
        #expect(film.stuecke.first?.filmVonMs == 0)
        #expect(film.stuecke.last?.filmBisMs == film.dauerMs)

        var vorher = 0
        for stueck in film.stuecke {
            #expect(stueck.filmVonMs == vorher)
            let bild = try #require(stueck.bild)
            #expect(stueck.dauerMs == bild.dauerMs)
            #expect(stueck.dauerMs > 0)
            vorher = stueck.filmBisMs
        }
        #expect(film.vollstaendig)
        #expect(film.fehlende.isEmpty)
        #expect(film.schnitte.count == film.stuecke.count - 1)
    }

    @Test("Beispiel-Dreh: der Film hat so viele Schnitte wie Stücke minus eins, jeder liegt am Beginn eines Stücks")
    func beispielSchnitte() throws {
        let film = try Self.beispiel().0.film
        let anfaenge = Set(film.stuecke.map(\.filmVonMs))
        #expect(film.schnitte.allSatisfy { anfaenge.contains($0) && $0 > 0 })
        #expect(film.schnitte == film.schnitte.sorted())
    }

    @Test("Position: jeder Beginn eines Stücks liegt im Stück, die Stelle in der Datei folgt aus Beginn plus Abstand")
    func position() throws {
        let film = try Self.beispiel().0.film
        for (i, s) in film.stuecke.enumerated() {
            let p = try #require(film.position(beiMs: s.filmVonMs))
            #expect(p.stueck == i)
            #expect(p.imStueckMs == 0)
            #expect(p.dateiMs == s.bild?.vonMs)
            let mitte = try #require(film.position(beiMs: s.filmVonMs + s.dauerMs / 2))
            #expect(mitte.stueck == i)
            #expect(mitte.dateiMs == (s.bild?.vonMs ?? 0) + s.dauerMs / 2)
        }
        // Am Ende und dahinter: das letzte Stück, ganz am Ende.
        let letzter = try #require(film.position(beiMs: film.dauerMs + 5_000))
        #expect(letzter.stueck == film.stuecke.count - 1)
        #expect(letzter.imStueckMs == film.stuecke.last?.dauerMs)
        // Vor dem Anfang: das erste Stück, ganz vorn.
        let erster = try #require(film.position(beiMs: -50))
        #expect(erster.stueck == 0)
        #expect(erster.imStueckMs == 0)
    }

    @Test("Schnitte: vorwärts springt zum nächsten, zurück erst zum Beginn des Stücks, dann zum davor")
    func springen() throws {
        let film = try Self.beispiel().0.film
        let zweites = film.stuecke[1].filmVonMs
        let drittes = film.stuecke[2].filmVonMs
        #expect(film.naechsterSchnitt(nach: 0) == zweites)
        #expect(film.naechsterSchnitt(nach: zweites) == drittes)
        #expect(film.naechsterSchnitt(nach: film.dauerMs) == nil)
        // Mitten im dritten Stück: zurück = Beginn des dritten.
        #expect(film.vorherigerSchnitt(vor: drittes + 4_000) == drittes)
        // Gleich am Beginn des dritten (weniger als eine Sekunde): zurück = Beginn des zweiten.
        #expect(film.vorherigerSchnitt(vor: drittes + 200) == zweites)
        #expect(film.vorherigerSchnitt(vor: 300) == 0)
    }

    @Test("Zeit-Text und Streifen: von 0 bis 1000 Promille ohne Lücke")
    func zeitUndStreifen() throws {
        let film = try Self.beispiel().0.film
        #expect(film.zeitText(positionMs: 0) == "0:00 / " + DauerText.uhr(ms: film.dauerMs))
        #expect(film.zeitText(positionMs: film.dauerMs * 2) == DauerText.uhr(ms: film.dauerMs) + " / " + DauerText.uhr(ms: film.dauerMs))
        let streifen = film.streifen
        #expect(streifen.count == film.stuecke.count)
        #expect(streifen.first?.vonPromille == 0)
        #expect(streifen.last?.bisPromille == 1000)
        for (a, b) in zip(streifen, streifen.dropFirst()) {
            #expect(a.bisPromille == b.vonPromille)
        }
    }

    @Test("Fehlen alle Dateien, bleibt die Länge gleich, kein Stück hat ein Bild, der Film ist nicht vollständig")
    func dateienFehlen() throws {
        let mit = try Self.beispiel().0.film
        let ohne = try Self.beispiel(vorhanden: false).0.film
        #expect(ohne.dauerMs == mit.dauerMs)
        #expect(ohne.stuecke.map(\.filmVonMs) == mit.stuecke.map(\.filmVonMs))
        #expect(ohne.stuecke.allSatisfy { $0.bild == nil && $0.fehlt })
        #expect(!ohne.vollstaendig)
        let p = try #require(ohne.position(beiMs: 1_000))
        #expect(p.dateiMs == nil)
        #expect(ohne.fehltBei(ms: 1_000))
        #expect(!mit.fehltBei(ms: 1_000))
        #expect(!Film.leer.fehltBei(ms: 0))
        #expect(mit.promille(beiMs: 0) == 0)
        #expect(mit.promille(beiMs: mit.dauerMs) == 1000)
        #expect(mit.promille(beiMs: mit.dauerMs * 3) == 1000)
        #expect(Film.leer.promille(beiMs: 500) == 0)
        let inhalt = SchneidenInhalt.von(film: ohne)
        #expect(inhalt.zustand == .luecken)
        #expect(!inhalt.spielbar)
        #expect(inhalt.hinweis != nil)
    }

    @Test("Schneiden-Inhalt: bereit, leer, mit Lücken")
    func inhalt() throws {
        let film = try Self.beispiel().0.film
        let bereit = SchneidenInhalt.von(film: film)
        #expect(bereit.zustand == .bereit)
        #expect(bereit.spielbar)
        #expect(bereit.hinweis == nil)
        #expect(bereit.dauerText == DauerText.uhr(ms: film.dauerMs))
        #expect(bereit.szenenText == String(film.stuecke.count) + " Szenen")

        let leer = SchneidenInhalt.von(film: .leer)
        #expect(leer.zustand == .leer)
        #expect(!leer.spielbar)
        #expect(leer.hinweis == nil)

        // Fehlt nur ein Stück: der Film läuft, der Hinweis nennt ein Stück.
        var teils = film
        teils.stuecke[0].bild = nil
        let luecke = SchneidenInhalt.von(film: teils)
        #expect(luecke.zustand == .luecken)
        #expect(luecke.spielbar)
        #expect(luecke.hinweis == SchneidenInhalt.hinweisText(1))
        #expect(SchneidenInhalt.szenen(1) == "1 Szene")
    }

    // MARK: Ein iPhone

    /// Drei Teile hintereinander, gedreht mit einem einzigen iPhone (Regie D), ohne dass irgendwo ein Gerät eingetragen ist.
    static func einIPhone(dateien: Bool = true) -> FilmErgebnis {
        let teile = [Bau.teil(1), Bau.teil(2), Bau.teil(3)]
        var schritte: [RohBau.Schritt] = [.aufnahmeStart(0)]
        for i in 0..<teile.count {
            schritte.append(.take(i + 1, 1_000 + i * 10_000, 11_000 + i * 10_000, .gut))
        }
        schritte.append(.aufnahmeEnde(40_000))
        let drehs = [Bau.dreh(Bau.dreh1, schritte)]
        let clips = Bau.ganz([Bau.d], dauer: 45_000)
        return FilmBau.bauen(plan: Bau.plan([teile]), drehs: drehs, clips: clips, geraete: [],
                             vorhandeneDateien: dateien ? Self.dateien(clips) : [])
    }

    @Test("Ein iPhone ohne eingetragene Geräte: es ist die Regie D, jedes Stück hat sein Bild und seinen Ton")
    func einIPhoneBild() throws {
        let film = Self.einIPhone().film
        #expect(film.stuecke.count == 3)
        #expect(film.vollstaendig)
        #expect(film.stuecke.allSatisfy { $0.kamera == .d })
        #expect(film.stuecke.allSatisfy { $0.ton != nil })
        let namen = Set(film.stuecke.compactMap { $0.bild?.dateiname })
        #expect(namen == ["D13_L01_D_001.mov"])
        // Die Stücke stehen in der Datei in der Reihenfolge der Takes.
        let von = film.stuecke.compactMap { $0.bild?.vonMs }
        #expect(von == von.sorted())
        // Der Film ist so lang wie die Summe der Stücke.
        var summe = 0
        for s in film.stuecke { summe += s.dauerMs }
        #expect(film.dauerMs == summe)
    }

    @Test("Ein iPhone: fehlt die Datei, bleibt das Stück schwarz (Bild fehlt), die Länge bleibt")
    func einIPhoneOhneDatei() throws {
        let mit = Self.einIPhone().film
        let ohne = Self.einIPhone(dateien: false).film
        #expect(ohne.dauerMs == mit.dauerMs)
        #expect(ohne.stuecke.allSatisfy { $0.fehlt })
    }

    @Test("Geräte aus den Clips: die Regie der Ereignisse wird D, ein anderes Gerät bekommt den Buchstaben seines Clip-Namens")
    func geraeteAusClips() {
        let teile = [Bau.teil(1)]
        let drehs = [Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 1_000, 11_000, .gut), .aufnahmeEnde(20_000)])]
        let clips = Bau.ganz([Bau.d, Bau.b], dauer: 25_000)
        _ = teile
        let geraete = FilmBau.geraete(clips: clips, drehs: drehs)
        let regie = geraete.first { $0.id == Bau.d.id }
        let kamera = geraete.first { $0.id == Bau.b.id }
        #expect(regie?.buchstabe == .d)
        #expect(regie?.rolle == .regie)
        #expect(kamera?.buchstabe == .b)
        #expect(kamera?.rolle == .kamera)
        // Bekannte Geräte gehen vor und kommen nicht doppelt.
        let mitBekannten = FilmBau.geraete(clips: clips, drehs: drehs, bekannt: [Bau.d])
        #expect(mitBekannten.filter { $0.id == Bau.d.id }.count == 1)
        #expect(mitBekannten.count == 2)
    }

    // MARK: Schnitt-Dokument

    @Test("Schnitt-Dokument: Haupt-Kamera gilt, im Papierkorb gilt es nicht")
    func schnittDokument() throws {
        let e = try RohschnittBeispiel.eingabe()
        let ohne = try Self.beispiel().0.film
        #expect(ohne.stuecke.contains { $0.kamera != .b } )

        var dokument = SchnittDokument(videoId: e.plan.videoId, hauptKamera: .b)
        // Ohne Wunsch im Plan gilt die Haupt-Kamera; wo der Plan eine andere Kamera will, bleibt sie.
        let mitB = try Self.beispiel(schnitt: dokument).0.film
        let ohneWunsch = e.plan.alleTeile.filter { $0.kameraWunsch == nil }.map(\.id)
        let ohneWunschStuecke = mitB.stuecke.filter { ohneWunsch.contains($0.teilId) && !$0.fehlt }
        #expect(ohneWunschStuecke.allSatisfy { $0.kamera == .b })

        dokument.geloeschtAm = Zeitpunkt(millisekunden: 1_796_835_600_000)
        let geloescht = try Self.beispiel(schnitt: dokument).0.film
        #expect(geloescht == ohne)
    }

    // MARK: Take abspielen

    @Test("Take abspielen: die Stelle in der Datei der Regie, vom Beginn des Takes bis zu seinem Ende")
    func takeStelle() throws {
        let clip = Bau.clip(Bau.d, start: 0, dauer: 30_000)
        let dreh = Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 10_000, 20_000, .gut), .aufnahmeEnde(30_000)])
        let take = Take(teilId: Bau.teilId(1), drehId: Bau.dreh1, clip: 1, clipStartMs: 0, vonMs: 10_000, bisMs: 20_000,
                        urteil: .gut, sicher: true, nummer: 1)
        let stelle = try #require(TakeWiedergabe.stelle(take: take, dreh: dreh, clips: [clip], vorhandeneDateien: [clip.dateiname]))
        #expect(stelle.dateiname == clip.dateiname)
        #expect(stelle.vonMs == take.vonMs - (clip.startDrehMs ?? 0))
        #expect(stelle.dauerMs == take.dauerMs)

        // Als Film: ein Stück, so lang wie der Take, ab 0.
        let film = Film.einzeln(stelle)
        #expect(film.stuecke.count == 1)
        #expect(film.dauerMs == take.dauerMs)
        #expect(film.stuecke.first?.filmVonMs == 0)
        #expect(film.vollstaendig)
        #expect(film.schnitte.isEmpty)

        // Liegt die Datei nicht auf dem Gerät: keine Wiedergabe.
        #expect(TakeWiedergabe.stelle(take: take, dreh: dreh, clips: [clip], vorhandeneDateien: []) == nil)
        // Hat die Regie keinen Clip: keine Wiedergabe.
        #expect(TakeWiedergabe.stelle(take: take, dreh: dreh, clips: [], vorhandeneDateien: [clip.dateiname]) == nil)
    }
}
