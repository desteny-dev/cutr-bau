import Foundation
import Testing

@testable import DrehKern

// Auftrag G2 (A11): „Claude plant“ ohne Ende. Der Zustand ist ehrlich („Wartet auf Claude“), das Thema ist Pflicht, die Antwort
// von Claude steht auf der Seite, und man kann abbrechen.
@Suite("G2 – Plan erstellen: wartet auf Claude")
struct G2PlanWartetTests {
    let video = Kennung()
    let jetzt = Zeitpunkt(millisekunden: 0)

    private func auftrag(thema: String? = "Der Guss der Glocke", status: ClaudeAuftragStatus = .offen, antwort: String? = nil)
        -> ClaudeAuftrag
    {
        var a = PlanErstellen.auftrag(videoId: video, modus: .frei, thema: thema, jetzt: jetzt)
        a.status = status
        a.antwortText = antwort
        return a
    }

    @Test("Offener Auftrag: Titel, Satz zum Sagen, Knöpfe Kopieren und Abbrechen, kein Hauptknopf")
    func wartet() {
        let a = auftrag()
        let seite = PlanErstellen.bauen(stand: .plant(.claude), modus: .frei, auftrag: a)
        #expect(seite.titel == "Wartet auf Claude")
        #expect(seite.zeile.contains("Plane mein Video"))
        #expect(seite.abholSatz == "Plane mein Video")
        #expect(seite.kopierKnopf == "Satz kopieren")
        #expect(seite.abbrechenKnopf == "Abbrechen")
        #expect(seite.hauptKnopf == nil)
        #expect(!seite.fragtThema)
        #expect(seite.thema == "Der Guss der Glocke")
        #expect(!seite.modusWaehlbar)
    }

    @Test("Die anderen Stände haben weder den Satz noch Kopieren noch Abbrechen")
    func nurImWarten() {
        let a = auftrag(status: .erledigt)
        let staende: [PlanErstellenStand] = [
            .keineKI, .bereit(.claude), .vorschlag(.claude), .planDa(.claude), .fehler(.keinNetz), .keinPlanGeschrieben(.claude),
        ]
        for stand in staende {
            let seite = PlanErstellen.bauen(stand: stand, modus: .ablesen, auftrag: a)
            #expect(seite.abholSatz == nil)
            #expect(seite.kopierKnopf == nil)
            #expect(seite.abbrechenKnopf == nil)
            #expect(seite.thema == nil)
        }
    }

    @Test("Das Feld „Worum geht's?“ steht dort, wo man einen neuen Auftrag anlegt")
    func themaFeldSteht() {
        let mit: [PlanErstellenStand] = [.keineKI, .bereit(.claude), .fehler(.keinNetz), .keinPlanGeschrieben(.claude)]
        for stand in mit {
            #expect(PlanErstellen.bauen(stand: stand, modus: .ablesen).fragtThema)
        }
        let ohne: [PlanErstellenStand] = [.plant(.claude), .vorschlag(.claude), .planDa(.claude)]
        for stand in ohne {
            #expect(!PlanErstellen.bauen(stand: stand, modus: .ablesen).fragtThema)
        }
    }

    @Test("Pflicht-Feld: leer oder nur Leerraum gilt nicht, sonst wird es bereinigt und gekürzt")
    func themaPflicht() {
        #expect(!PlanErstellen.planenErlaubt(thema: ""))
        #expect(!PlanErstellen.planenErlaubt(thema: "  \n\t "))
        #expect(PlanErstellen.planenErlaubt(thema: "Glocke"))
        #expect(PlanErstellen.themaBereinigt("  Zweiter \n Guss   der Glocke ") == "Zweiter Guss der Glocke")
        let lang = String(repeating: "a", count: PlanErstellen.themaMaxZeichen + 50)
        #expect(PlanErstellen.themaBereinigt(lang)?.count == PlanErstellen.themaMaxZeichen)
    }

    @Test("Das Thema steht in den Angaben des Auftrags und lässt sich wieder herauslesen; ohne Thema steht nur die Sprech-Art da")
    func themaInDenAngaben() {
        let a = auftrag(thema: "  Der Guss \n der Glocke ")
        #expect(a.angaben.contains("Der Guss der Glocke"))
        #expect(a.angaben.contains(PlanErstellen.modusWort(.frei)))
        #expect(PlanErstellen.thema(ausAngaben: a.angaben) == "Der Guss der Glocke")
        let ohne = auftrag(thema: nil)
        #expect(ohne.angaben == "Sprech-Art: " + PlanErstellen.modusWort(.frei))
        #expect(PlanErstellen.thema(ausAngaben: ohne.angaben) == nil)
        let leer = auftrag(thema: "   ")
        #expect(PlanErstellen.thema(ausAngaben: leer.angaben) == nil)
    }

    @Test("Erledigt ohne Plan: Titel „Kein Plan geschrieben“ und Claudes Antwort; ohne Antwort ein ehrlicher Satz")
    func keinPlan() {
        let verbunden = KIVerbindung.verbunden(.claude)
        let mit = auftrag(status: .erledigt, antwort: "  Kein Plan, weil das Thema fehlt.  ")
        #expect(
            PlanErstellen.stand(verbindung: verbunden, auftrag: mit, planVorhanden: false, fehler: nil)
                == .keinPlanGeschrieben(.claude))
        let seite = PlanErstellen.bauen(stand: .keinPlanGeschrieben(.claude), modus: .ablesen, auftrag: mit)
        #expect(seite.titel == "Kein Plan geschrieben")
        #expect(seite.antwort == "Kein Plan, weil das Thema fehlt.")
        #expect(seite.hauptKnopf == "Noch einmal planen lassen")
        #expect(seite.modusWaehlbar)

        let stumm = auftrag(status: .erledigt, antwort: nil)
        let ohne = PlanErstellen.bauen(stand: .keinPlanGeschrieben(.claude), modus: .ablesen, auftrag: stumm)
        #expect(ohne.antwort == nil)
        #expect(ohne.zeile.contains("keine Antwort"))
        let leerAntwort = auftrag(status: .erledigt, antwort: "   ")
        #expect(PlanErstellen.bauen(stand: .keinPlanGeschrieben(.claude), modus: .ablesen, auftrag: leerAntwort).antwort == nil)
    }

    @Test("Erledigt mit Plan: „Plan ist da“ zeigt Claudes Antwort mit")
    func planDaMitAntwort() {
        let a = auftrag(status: .erledigt, antwort: "Fertig, 4 Kapitel.")
        let seite = PlanErstellen.bauen(stand: .planDa(.claude), modus: .ablesen, auftrag: a)
        #expect(seite.antwort == "Fertig, 4 Kapitel.")
        #expect(seite.hauptKnopf == "Plan ansehen")
    }

    @Test("Abgebrochen (von Hand) ist kein offener Auftrag mehr: die Seite fragt wieder nach dem Thema")
    func abgebrochen() {
        let a = auftrag(status: .vonHand)
        let stand = PlanErstellen.stand(verbindung: .verbunden(.claude), auftrag: a, planVorhanden: false, fehler: nil)
        #expect(stand == .bereit(.claude))
    }
}
