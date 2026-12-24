import Foundation
import Testing
@testable import DrehKern

/// Auftrag SN: Schneiden, das wirklich schneidet. Die Änderungen der Schnitt-Seite werden über denselben Weg gespeichert wie die
/// anderen Änderungen der App (Abgleich-Dienst: Schritte und Ereignis-Dateien), sind nach einem Neustart noch da, und Rückgängig
/// führt genau zurück.
@Suite("Schneiden speichert (SN)")
struct SNTests {
    typealias B = SchnittBeispiel

    /// Den Stand so laden, wie die App es nach einem Neustart tut: Dokumente und Drehs aus dem Abgleich-Dienst, dazu Clips,
    /// Geräte und Dateien des iPhones (die liegen nicht im Dienst).
    static func laden(_ dienst: AbgleichDienst, wie basis: SchnittStand) async -> SchnittStand {
        let videoId = basis.video.id
        let dokumente = await dienst.dokumente
        var stand = basis
        stand.drehs = await dienst.drehsMitEreignissen().filter { $0.dreh.videoId == videoId }
        stand.dokument = dokumente.compactMap { $0.schnitt }.first { $0.videoId == videoId }
        if let video = dokumente.compactMap({ $0.video }).first(where: { $0.id == videoId }) { stand.video = video }
        return stand
    }

    /// Schritte und Ereignisse einer Änderung über den Dienst speichern (wie `AppZustand` mit Anmeldung).
    static func speichern(_ dienst: AbgleichDienst, _ ereignisse: [Ereignis], _ schritte: [Schritt]) async throws {
        for s in schritte {
            let v = try await dienst.ausfuehren(s)
            if case .angewendet = v { continue }
            Issue.record("Schritt nicht angewendet: \(s.aenderung) → \(v)")
        }
        var drehs: [Kennung] = []
        for e in ereignisse where !drehs.contains(e.drehId) { drehs.append(e.drehId) }
        for d in drehs {
            try await dienst.ereignisseAnhaengen(ereignisse.filter { $0.drehId == d }, dreh: d)
        }
    }

    /// Ein Gerät, auf dem Video, Plan, Drehs (mit Ereignissen) und Schnitt-Dokument des Beispiels liegen.
    static func geraet(_ b: SchnittBeispiel, speicher: SpeicherImArbeitsspeicher) async throws -> AbgleichDienst {
        let netz = TestNetz(server: TestServer(uhr: AbgleichHilfe.uhr))
        let dienst = try AbgleichDienst(speicher: speicher, netz: netz, uhr: AbgleichHilfe.uhr)
        var schritte = [Schritt(.videoAnlegen(b.stand.video)), Schritt(.planAnlegen(b.stand.plan))]
        schritte += b.stand.drehs.map { Schritt(.drehSpeichern($0.dreh)) }
        if let d = b.stand.dokument { schritte.append(Schritt(.schnittAnlegen(d))) }
        try await speichern(dienst, [], schritte)
        for d in b.stand.drehs {
            try await dienst.ereignisseAnhaengen(d.ereignisse, dreh: d.dreh.id)
        }
        return dienst
    }

    /// Die Stücke des Films kurz: Teil, Take, Lage im Film.
    static func kurz(_ a: SchnittAnsicht) -> [String] {
        a.stuecke.map { s in "\(s.teilId.text.prefix(4)) T\(s.takeNummer) \(s.filmVonMs)–\(s.filmBisMs)" }
    }

    @Test("Beispiel aus dem Auftrag: Ende von Stück 2 um 1,2 s nach links, dann Take 2 – Take 2 ist 1,2 s kürzer")
    func beispielAusDemAuftrag() throws {
        let b = B.bauen()
        let teil = b.teile[1]
        var arbeit = SchnittBearbeitung(b.stand)
        let vorher = try #require(arbeit.ansicht.stueck(teil: teil))
        #expect(vorher.takeNummer == 3)
        let zeile2 = try #require(arbeit.ansicht.takes(teil: teil).first { $0.wahl.nummer == 2 })

        // Zum Vergleich: nur Take 2, ohne zu ziehen.
        var nurTake = SchnittBearbeitung(b.stand)
        nurTake.ausfuehren(nurTake.ansicht.tausche(teil: teil, drehId: zeile2.wahl.drehId, nummer: 2, jetzt: B.jetzt(1)))
        let lang = try #require(nurTake.ansicht.stueck(teil: teil))
        #expect(lang.takeNummer == 2)

        let kante: SchnittWirkung = try #require(arbeit.ansicht.kante(teil: teil, seite: .ende, umMs: -1_200, jetzt: B.jetzt(1)))
        arbeit.ausfuehren(kante)
        let gezogen = try #require(arbeit.ansicht.stueck(teil: teil))
        #expect(vorher.dauerMs - gezogen.dauerMs == 1_200)
        let tausch = try #require(arbeit.ansicht.tausche(teil: teil, drehId: zeile2.wahl.drehId, nummer: 2, jetzt: B.jetzt(2)))
        #expect(tausch.ereignisse.count == 2)
        arbeit.ausfuehren(tausch)
        let neu = try #require(arbeit.ansicht.stueck(teil: teil))
        #expect(neu.takeNummer == 2)
        #expect(lang.dauerMs - neu.dauerMs == 1_200)
        #expect(nurTake.ansicht.dauerMs - arbeit.ansicht.dauerMs == 1_200)
        // Der Film, den Spieler und „Film sichern“ bekommen, hat genau diese Länge.
        #expect(arbeit.ansicht.film.dauerMs == arbeit.ansicht.dauerMs)
    }

    @Test("Eine Reihe von Änderungen speichern, neu starten (neuer Dienst, derselbe Speicher), neu laden: derselbe Film")
    func speichernNeuLaden() async throws {
        let b = B.bauen()
        let speicher = SpeicherImArbeitsspeicher()
        let dienst = try await Self.geraet(b, speicher: speicher)
        var arbeit = SchnittBearbeitung(await Self.laden(dienst, wie: b.stand))
        #expect(arbeit.ansicht.film == SchnittAnsicht(b.stand).film)
        var n = 10
        func jetzt() -> Zeitpunkt { n += 1; return B.jetzt(n) }
        func tu(_ w: SchnittWirkung?) async throws {
            let w: SchnittWirkung = try #require(w)
            try await Self.speichern(dienst, w.ereignisse, arbeit.ausfuehren(w))
        }

        let teil2 = b.teile[1]
        try await tu(arbeit.ansicht.kante(teil: teil2, seite: .ende, umMs: -1_200, jetzt: jetzt()))
        let zeile2 = try #require(arbeit.ansicht.takes(teil: teil2).first { $0.wahl.nummer == 2 })
        try await tu(arbeit.ansicht.tausche(teil: teil2, drehId: zeile2.wahl.drehId, nummer: 2, jetzt: jetzt()))
        try await tu(arbeit.ansicht.kamera(teil: b.teile[0], buchstabe: .b, jetzt: jetzt()))
        try await tu(arbeit.ansicht.uebergang(teil: b.teile[2], .schwarz, jetzt: jetzt()))
        let s4 = try #require(arbeit.ansicht.stueck(teil: b.teile[3]))
        try await tu(arbeit.ansicht.raus(vonMs: s4.filmVonMs + 500, bisMs: s4.filmVonMs + 1_300, jetzt: jetzt()))
        let pause = try #require(arbeit.ansicht.pausen.first)
        try await tu(arbeit.ansicht.pauseUmschalten(pause, jetzt: jetzt()))
        try await tu(arbeit.ansicht.bewerte(takeId: try #require(zeile2.takeId), wert: .gut, jetzt: jetzt()))
        try await tu(arbeit.ansicht.stille(raus: false))
        // Rückgängig und Wiederholen gehen denselben Weg.
        for _ in 0..<2 {
            let zurueck = arbeit.rueckgaengig(jetzt: jetzt())
            let r = try #require(zurueck)
            try await Self.speichern(dienst, r.wirkung.ereignisse, r.schritte)
        }
        let wieder = arbeit.wiederholen(jetzt: jetzt())
        let w = try #require(wieder)
        try await Self.speichern(dienst, w.wirkung.ereignisse, w.schritte)

        let erwartet = arbeit.ansicht
        #expect(erwartet.stuecke[1].takeNummer == 2)

        // Neustart: ein neuer Dienst über denselben Speicher (nichts gesendet).
        let neu = try AbgleichDienst(speicher: speicher, netz: TestNetz(server: TestServer(uhr: AbgleichHilfe.uhr)), uhr: AbgleichHilfe.uhr)
        let geladen = SchnittAnsicht(await Self.laden(neu, wie: b.stand))
        #expect(Self.kurz(geladen) == Self.kurz(erwartet))
        #expect(geladen.film == erwartet.film)
        #expect(geladen.rohschnitt == erwartet.rohschnitt)
        #expect(geladen.dauerMs == erwartet.dauerMs)
        #expect(geladen.stilleAn == erwartet.stilleAn)
        #expect(geladen.stand.dokument == arbeit.stand.dokument)
    }

    @Test("Rückgängig führt genau zurück: nach jedem Schritt zurück derselbe Film wie vorher, am Ende der Anfang")
    func rueckgaengigGenau() throws {
        let b = B.bauen()
        var arbeit = SchnittBearbeitung(b.stand)
        var n = 0
        func jetzt() -> Zeitpunkt { n += 1; return B.jetzt(n) }
        var filme = [arbeit.ansicht.film]
        var roh = [arbeit.ansicht.rohschnitt]
        func tu(_ w: SchnittWirkung?) throws {
            let w: SchnittWirkung = try #require(w)
            arbeit.ausfuehren(w)
            filme.append(arbeit.ansicht.film)
            roh.append(arbeit.ansicht.rohschnitt)
        }
        let teil2 = b.teile[1]
        try tu(arbeit.ansicht.kante(teil: teil2, seite: .ende, umMs: -1_200, jetzt: jetzt()))
        let zeile2 = try #require(arbeit.ansicht.takes(teil: teil2).first { $0.wahl.nummer == 2 })
        try tu(arbeit.ansicht.tausche(teil: teil2, drehId: zeile2.wahl.drehId, nummer: 2, jetzt: jetzt()))
        try tu(arbeit.ansicht.kante(teil: b.teile[4], seite: .anfang, umMs: -700, jetzt: jetzt()))
        try tu(arbeit.ansicht.kamera(teil: b.teile[0], buchstabe: .b, jetzt: jetzt()))
        try tu(arbeit.ansicht.uebergang(teil: b.teile[3], .schwarz, jetzt: jetzt()))
        let s3 = try #require(arbeit.ansicht.stueck(teil: b.teile[2]))
        try tu(arbeit.ansicht.raus(vonMs: s3.filmVonMs + 400, bisMs: s3.filmVonMs + 1_000, jetzt: jetzt()))
        try tu(arbeit.ansicht.pauseUmschalten(try #require(arbeit.ansicht.pausen.first), jetzt: jetzt()))
        try tu(arbeit.ansicht.stille(raus: false))
        let stelle = try #require(arbeit.ansicht.stellen.first { !$0.korrekturIds.isEmpty })
        try tu(arbeit.ansicht.zurueckholen(stelle, jetzt: jetzt()))
        #expect(filme.count == 10)
        for i in stride(from: filme.count - 2, through: 0, by: -1) {
            let zurueck = arbeit.rueckgaengig(jetzt: jetzt())
            #expect(zurueck != nil)
            #expect(arbeit.ansicht.film == filme[i], "Rückgängig bis Schritt \(i)")
            #expect(arbeit.ansicht.rohschnitt == roh[i], "Rückgängig bis Schritt \(i)")
        }
        #expect(!arbeit.kannRueckgaengig)
        #expect(arbeit.ansicht.film == SchnittAnsicht(b.stand).film)
        // Und alles wiederholt: wieder der letzte Film.
        while arbeit.kannWiederholen { arbeit.wiederholen(jetzt: jetzt()) }
        #expect(arbeit.ansicht.film == filme.last)
    }
}
