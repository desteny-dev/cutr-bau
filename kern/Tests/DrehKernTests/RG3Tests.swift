import Foundation
import Testing
@testable import DrehKern

/// Auftrag RG3: Was der Rundgang-Test von der App lesen muss, ohne es zu sehen. Die Timeline zeichnet nur, was im Ausschnitt liegt;
/// der Test zählt darum über `FilmReihe.stueckWort`. Was die App beim Abgleich nicht übernimmt, steht im Protokoll.
@Suite("RG3: Rundgang lesbar")
struct RG3Tests {
    @Test("Mit Plan: alle Szenen zählen, auch die außerhalb des Ausschnitts; Kapitel antippen wählt alle")
    func stueckWortMitPlan() throws {
        let a = try FPTests.acht()
        var sitzung = FilmSitzung(plan: a.plan, tempo: nil, stand: FilmTakeStand())
        var seite = FilmSeite.bauen(FPTests.eingabe(a, sitzung, stand: FilmTakeStand()))
        #expect(seite.reihe.stueckWort == "Stücke 8 · gewählt 1 · gedreht 0")

        // Wie der Rundgang in Weg 1: das erste Kapitel antippen, dann das zweite (die Spanne wächst über beide).
        sitzung.antippen(a.plan.abschnitte[0].id)
        seite = FilmSeite.bauen(FPTests.eingabe(a, sitzung, stand: FilmTakeStand()))
        #expect(seite.reihe.stueckWort == "Stücke 8 · gewählt 1,2,3,4 · gedreht 0")
        sitzung.antippen(a.plan.abschnitte[1].id)
        let gedreht = FPTests.gedreht([a.stueck(1), a.stueck(2)])
        seite = FilmSeite.bauen(FPTests.eingabe(a, sitzung, stand: gedreht))
        #expect(seite.reihe.stueckWort == "Stücke 8 · gewählt 1,2,3,4,5,6,7,8 · gedreht 2")
    }

    @Test("Ohne Plan (Losfilmen): jede Aufnahme ist ein Stück; gewählt ist das angesehene")
    func stueckWortOhnePlan() throws {
        let video = try FS1Tests.beispiel().video
        let stuecke = (0..<3).map { _ in FilmFreiStueck(id: Kennung(), dauerMs: 3_000) }
        var sitzung = FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand())
        func wort() -> String {
            FilmSeite.bauen(FilmSeitenEingabe(plan: nil, video: video, tempo: nil, stand: FilmTakeStand(), sitzung: sitzung,
                                              phase: .pause, freiStuecke: stuecke)).reihe.stueckWort
        }
        #expect(wort() == "Stücke 3 · gewählt keins · gedreht 3")
        sitzung.stueckAntippen(stuecke[0].id, stuecke: stuecke)
        #expect(wort() == "Stücke 3 · gewählt 1 · gedreht 3")
        // Leer: nichts gedreht.
        let leer = FilmSeite.bauen(FilmSeitenEingabe(plan: nil, video: video, tempo: nil, stand: FilmTakeStand(),
                                                     sitzung: FilmSitzung(plan: nil, tempo: nil, stand: FilmTakeStand()),
                                                     phase: .bereit, freiStuecke: []))
        #expect(leer.reihe.stueckWort == "Stücke 0 · gewählt keins · gedreht 0")
    }

    @Test("Nicht übernommen: die Protokoll-Zeile nennt Adresse und Grund, nie Namen oder Texte")
    func protokollZeile() throws {
        let video = try AbgleichHilfe.video()
        let schritt = Schritt(.videoAnlegen(video))
        let abgelehnt = NichtUebernommen(
            schritt: schritt, grund: .abgelehnt(status: 400, text: "Titel geheim"), am: AbgleichHilfe.uhr())
        #expect(abgelehnt.protokollZeile == "video:\(video.id.text) · abgelehnt 400")
        let geaendert = NichtUebernommen(
            schritt: schritt, grund: .inzwischenGeaendert(was: "Der Titel", name: video.titel), am: AbgleichHilfe.uhr())
        #expect(!geaendert.protokollZeile.contains(video.titel))
        #expect(geaendert.protokollZeile.hasSuffix("inzwischen geändert"))
    }
}
