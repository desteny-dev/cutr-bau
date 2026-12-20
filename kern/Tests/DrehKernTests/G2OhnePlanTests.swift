import Foundation
import Testing

@testable import DrehKern

// Auftrag G2 (A9): Ein Video ohne Plan lässt sich drehen (frei reden, geschnitten wird später).
@Suite("G2 – ohne Plan drehen")
struct G2OhnePlanTests {
    let jetzt = Zeitpunkt(millisekunden: 0)
    let video = Video(kanalId: Kennung(), titel: "Mein freies Video", angelegtAm: Zeitpunkt(millisekunden: 0))

    @Test("Ohne Plan und ohne Abschnitt gilt der Ersatz, mit Abschnitt der gespeicherte Plan")
    func ersatzOderGespeichert() {
        let ersatz = OhnePlanDrehen.planFuerDreh(gespeichert: nil, video: video)
        #expect(ersatz.abschnitte.count == 1)
        #expect(ersatz.alleTeile.count == 1)
        #expect(ersatz.videoId == video.id)
        let leer = Plan(videoId: video.id, abschnitte: [])
        let ausLeer = OhnePlanDrehen.planFuerDreh(gespeichert: leer, video: video)
        #expect(ausLeer.alleTeile.count == 1)
        #expect(OhnePlanDrehen.istOhnePlan(gespeichert: nil))
        #expect(OhnePlanDrehen.istOhnePlan(gespeichert: leer))
        let teil = Teil(titel: "Hallo", art: .sprechen, text: ["Hallo Welt"])
        let echt = Plan(videoId: video.id, abschnitte: [Abschnitt(titel: "A", farbe: 1, zielDauerMs: 0, teile: [teil])])
        let gewaehlt = OhnePlanDrehen.planFuerDreh(gespeichert: echt, video: video)
        #expect(gewaehlt == echt)
        #expect(!OhnePlanDrehen.istOhnePlan(gespeichert: echt))
    }

    @Test("Die Kennungen des Ersatz-Plans bleiben bei jedem Aufruf gleich und unterscheiden sich je Video")
    func kennungenStabil() {
        let a = OhnePlanDrehen.ersatz(video: video)
        let b = OhnePlanDrehen.ersatz(video: video)
        #expect(a == b)
        let anderes = Video(kanalId: video.kanalId, titel: "Anderes", angelegtAm: jetzt)
        let c = OhnePlanDrehen.ersatz(video: anderes)
        #expect(a.alleTeile[0].id != c.alleTeile[0].id)
        let ids = [a.id, a.abschnitte[0].id, a.alleTeile[0].id]
        #expect(Set(ids).count == 3)
        #expect(!ids.contains(video.id))
    }

    @Test("Auf dem Ersatz-Plan lässt sich ein Dreh anlegen, mit und ohne Erkennung")
    func drehAnlegbar() throws {
        let plan = OhnePlanDrehen.ersatz(video: video)
        let dyn = try #require(DrehSeite.drehAnlegen(
            videoId: video.id, plan: plan, auswahl: .alles, bisherige: [], start: jetzt, dynamisch: true))
        #expect(dyn.art == .dynamisch)
        let fest = try #require(DrehSeite.drehAnlegen(
            videoId: video.id, plan: plan, auswahl: .alles, bisherige: [], start: jetzt))
        #expect(fest.teilIds == [plan.alleTeile[0].id])
    }

    @Test("Die Dreh-Seite zeigt keinen Text vom Plan; der Ersatz-Teil wird nicht gesprochen und hat die feste Dauer")
    func keinText() {
        let plan = OhnePlanDrehen.ersatz(video: video)
        let teil = plan.alleTeile[0]
        let stand = DrehSeitenStand(phase: .bereit, teilId: teil.id, textModus: .ablesen)
        #expect(DrehSeite.saetze(stand: stand, plan: plan).isEmpty)
        #expect(PlanRechnung.wirdGesprochen(teil) == false)
        #expect(PlanRechnung.gesprochenImDreh(teil).isEmpty)
        let dauer = PlanRechnung.dauerMs(plan: plan, tempo: nil)
        #expect(dauer == PlanRechnung.standardTeilDauerMs)
    }

    @Test("Die Zeile auf der Dreh-Seite ist der Titel des Videos, ohne Titel das Wort frei")
    func zeile() {
        #expect(OhnePlanDrehen.zeile(videoTitel: "Mein freies Video") == "Mein freies Video")
        #expect(OhnePlanDrehen.zeile(videoTitel: "  Titel \n") == "Titel")
        #expect(OhnePlanDrehen.zeile(videoTitel: "   ") == OhnePlanDrehen.freiWort)
        #expect(OhnePlanDrehen.zeile(videoTitel: "") == "frei")
    }
}
