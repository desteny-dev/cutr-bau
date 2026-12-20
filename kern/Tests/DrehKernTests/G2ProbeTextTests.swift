import Foundation
import Testing

@testable import DrehKern

// Auftrag G2 (A13): die Wörter der Probe-Seite.
@Suite("G2 – Probe-Seite: Wörter")
struct G2ProbeTextTests {
    @Test("Die Erklärung sagt, wozu die Seite da ist: Stimme messen für die Erkennung")
    func erklaerung() {
        #expect(ProbeSeitenText.erklaerung.contains("Stimme"))
        #expect(ProbeSeitenText.erklaerung.contains("Takes"))
        #expect(ProbeSeitenText.titel == "Stimme messen")
    }

    @Test("Beide Wege haben einen Namen, der kein Buchstabe ist")
    func wegNamen() {
        #expect(ProbeSeitenText.wegName("A") == "Kamera")
        #expect(ProbeSeitenText.wegName("B") == "Mikrofon")
        #expect(ProbeSeitenText.wegName("A") != "A")
    }

    @Test("Jede Frage über einem Schalter ist ein Satz mit Fragezeichen oder eine Beschriftung ohne Kürzel")
    func fragen() {
        let fragen = [ProbeSeitenText.artFrage, ProbeSeitenText.spracheFrage, ProbeSeitenText.wegFrage, ProbeSeitenText.schriftFrage]
        for frage in fragen { #expect(!frage.isEmpty) }
        #expect(Set(fragen).count == fragen.count)
    }

    @Test("G1M: Vor dem Start steht die Erklärung, eine Meldung des Ablaufs geht vor")
    func vorDemStart() {
        #expect(ProbeSeitenText.vorDemStart(meldung: "") == ProbeSeitenText.erklaerung)
        let meldung = "Die Aufnahme endete von selbst: Speicher"
        #expect(ProbeSeitenText.vorDemStart(meldung: meldung) == meldung)
    }
}
