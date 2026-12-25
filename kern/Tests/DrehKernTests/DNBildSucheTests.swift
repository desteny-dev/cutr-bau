import Foundation
import Testing
@testable import DrehKern

/// Auftrag DN, Punkt 5 und Nachtrag 2.9: Das Vorschaubild hängt an der Meldung der Kamera, dass ihre Datei fertig ist.
@Suite struct DNBildSucheTests {
    static let teil = Kennung(UUID())

    static func take(_ nummer: Int) -> Take {
        Take(teilId: teil, drehId: teil, clip: nummer, clipStartMs: 0, vonMs: 0, bisMs: 4_000, urteil: .gut, sicher: true, nummer: nummer)
    }

    @Test func dateiNachDemTake() {
        var suche = BildSuche()
        let takes = [Self.teil: Self.take(1)]
        let neuerTake = suche.beginnt(takes)
        #expect(neuerTake)
        let ohneNeues = suche.beginnt(takes)
        #expect(!ohneNeues, "Ohne Neues wird nicht gelesen")
        suche.dateiFertig()
        let datei = suche.beginnt(takes)
        #expect(datei, "Die fertige Datei löst das Lesen aus")
        let danach = suche.beginnt(takes)
        #expect(!danach, "Genau einmal")
    }

    @Test func dateiVorDemTake() {
        var suche = BildSuche()
        let vorher = suche.beginnt([:])
        #expect(vorher)
        suche.dateiFertig()
        let datei = suche.beginnt([:])
        #expect(datei)
        let take = suche.beginnt([Self.teil: Self.take(1)])
        #expect(take, "Der Take kommt nach der Datei: noch einmal lesen")
    }

    /// Hält den Stopp fest, bis der Test ihn freigibt: So lange schreibt die Kamera noch an der Datei.
    actor LangsameKamera: Kamera {
        let innen: TestKamera
        private var frei = false
        private var wartende: [CheckedContinuation<Void, Never>] = []

        init(innen: TestKamera) { self.innen = innen }

        func dateiFertig() {
            frei = true
            for w in wartende { w.resume() }
            wartende = []
        }

        func format() async -> KameraFormat { await innen.format() }
        func starten(dateiname: String) async throws { try await innen.starten(dateiname: dateiname) }
        func stoppen() async throws -> KameraClip {
            if !frei { await withCheckedContinuation { wartende.append($0) } }
            return try await innen.stoppen()
        }
        func zustand() async -> KameraZustand { await innen.zustand() }
        func abbrueche() async -> AsyncStream<KameraAbbruch> { await innen.abbrueche() }
    }

    /// Was der Melder sagte und ob der Eintrag dabei schon in der Ablage stand.
    final class Merkzettel: @unchecked Sendable {
        private let sperre = NSLock()
        private var liste: [(datei: String, inAblage: Bool)] = []
        func merken(_ datei: String, inAblage: Bool) { sperre.withLock { liste.append((datei, inAblage)) } }
        var alle: [(datei: String, inAblage: Bool)] { sperre.withLock { liste } }
    }

    @Test func meldungKommtErstMitDerFertigenDatei() async throws {
        let ordner = AufnahmeHilfe.frischerOrdner()
        defer { try? FileManager.default.removeItem(at: ordner) }
        let uhr = HandUhr(100_000)
        let ablage = try AufnahmeAblage(ordner: ordner)
        let netz = TestNetz(server: TestServer(uhr: AbgleichHilfe.uhr))
        try await netz.schnellAnmelden(email: "nathan@beispiel.test")
        let abgleich = try AbgleichDienst(speicher: SpeicherImArbeitsspeicher(), netz: netz, uhr: AbgleichHilfe.uhr)
        let kamera = LangsameKamera(innen: TestKamera(ordner: ablage.filmOrdner, uhrMs: uhr.uhr))
        let dienst = AufnahmeDienst(ablage: ablage, kamera: kamera, zuhoerer: TestZuhoerer(woerter: []), abgleich: abgleich,
                                    geraetId: KleinerDreh.geraet)
        let plan = SteuerungBau.plan()
        let dreh = KleinerDreh.dreh(plan)
        let zettel = Merkzettel()
        await dienst.clipMelderSetzen { clip in
            let stand = try? ablage.laden(dreh: dreh.id, sprache: "de")
            zettel.merken(clip.dateiname, inAblage: stand?.clips.contains { $0.dateiname == clip.dateiname } ?? false)
        }

        let steuerung = await dienst.neuerDreh(dreh, plan: plan, einstellungen: SteuerungsEinstellungen(countdownMs: 0), uhrMs: uhr.uhr)
        try await steuerung.teilStarten()
        uhr.weiter(5_000)
        let stopp = Task { try await steuerung.pause() }
        let takeDa = await SteuerungHilfe.warten {
            let ereignisse = await steuerung.ereignisse()
            return ereignisse.contains { $0.art == .aufnahmeEnde }
        }
        #expect(takeDa, "Der Stopp steht in den Ereignissen, bevor die Datei fertig ist")
        #expect(zettel.alle.isEmpty, "Ohne fertige Datei keine Meldung")

        await kamera.dateiFertig()
        _ = try await stopp.value
        let gemeldet = zettel.alle
        #expect(!gemeldet.isEmpty)
        let alleInAblage = gemeldet.allSatisfy { $0.inAblage }
        #expect(alleInAblage, "Bei der Meldung steht der Clip schon in der Ablage")
        let namen = Set(gemeldet.map { $0.datei })
        let clips = try ablage.laden(dreh: dreh.id, sprache: "de").clips.map { $0.dateiname }
        #expect(namen == Set(clips))
        await steuerung.schliessen()
    }
}
