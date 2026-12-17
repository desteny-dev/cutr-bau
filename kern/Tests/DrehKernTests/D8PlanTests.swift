import Foundation
import Testing
@testable import DrehKern

/// Auftrag D8: Namen der drei Ebenen mit Rückfall, Gliederung des Plans und die Zählung der Szenen.
/// Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert; keine im Kopf gerechneten Zahlen.
@Suite("D8: Plan-Gliederung, Ebenen-Namen, Szenen-Zählung")
struct D8PlanTests {
    @Test("Name eingegeben: der Name; sonst das Wort der Ebene mit Nummer")
    func namenRueckfall() {
        for ebene in PlanEbene.allCases {
            #expect(PlanNamen.name("Mein Name", ebene: ebene, nummer: 3) == "Mein Name")
            #expect(PlanNamen.name("  Mein Name \n", ebene: ebene, nummer: 3) == "Mein Name")
            let rueckfall = ebene.wort + " 3"
            #expect(PlanNamen.name(nil, ebene: ebene, nummer: 3) == rueckfall)
            #expect(PlanNamen.name("", ebene: ebene, nummer: 3) == rueckfall)
            #expect(PlanNamen.name("   ", ebene: ebene, nummer: 3) == rueckfall)
        }
        #expect(PlanEbene.kapitel.wort == "Kapitel")
        #expect(PlanEbene.szene.wort == "Szene")
        #expect(PlanEbene.abschnitt.wort == "Abschnitt")
    }

    /// Ein Plan mit zwei Kapiteln: das erste ohne Namen, das zweite benannt; Szenen teils ohne Namen; eine Szene mit Abschnitten.
    static func beispielPlan() -> Plan {
        var szeneMitAbschnitten = PlanBau.sprechen("", woerter: 10)
        szeneMitAbschnitten.text = [PlanBau.woerter(10), PlanBau.woerter(20), PlanBau.woerter(30)]
        szeneMitAbschnitten.abschnitte = [
            TeilAbschnitt(titel: nil, abSatz: 0),
            TeilAbschnitt(titel: "Mitte", abSatz: 1),
        ]
        let kapitel1 = PlanBau.abschnitt(
            "", farbe: 2, ziel: 60,
            [PlanBau.sprechen("", woerter: 40), szeneMitAbschnitten])
        let kapitel2 = PlanBau.abschnitt(
            "Schluss", farbe: 4, ziel: 30,
            [PlanBau.handlung("Winken", sekunden: 5), PlanBau.sprechen("Ende", woerter: 15)])
        return PlanBau.plan([kapitel1, kapitel2])
    }

    @Test("Namen der Gliederung: eingegeben oder Rückfall, Szenen durch den ganzen Plan nummeriert")
    func gliederungNamen() {
        let plan = Self.beispielPlan()
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: 150)
        #expect(gliederung.kapitel.count == plan.abschnitte.count)
        #expect(gliederung.kapitel[0].kapitel.name == "Kapitel 1")
        #expect(gliederung.kapitel[1].kapitel.name == "Schluss")
        let szenen = gliederung.szenen
        #expect(szenen.count == plan.alleTeile.count)
        #expect(szenen[0].name == "Szene 1")
        #expect(szenen[1].name == "Szene 2")
        #expect(szenen[2].name == "Winken")
        #expect(szenen[3].name == "Ende")
        // Die Szene mit Abschnitten: der zweite hat einen Namen, der erste fällt zurück.
        let abschnitte = gliederung.abschnitte
        #expect(abschnitte.count == 2)
        #expect(abschnitte[0].name == "Abschnitt 1")
        #expect(abschnitte[1].name == "Mitte")
        #expect(gliederung.hatAbschnitte)
    }

    @Test("Zeiten: Szenen füllen ihr Kapitel lückenlos, Abschnitte ihre Szene, Summe = Dauer des Plans")
    func gliederungZeiten() {
        let plan = Self.beispielPlan()
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: 150)
        #expect(gliederung.gesamtMs == PlanRechnung.dauerMs(plan: plan, tempo: 150))
        var erwartetVon = 0
        for knoten in gliederung.kapitel {
            #expect(knoten.kapitel.vonMs == erwartetVon)
            var szeneVon = knoten.kapitel.vonMs
            for szene in knoten.szenen {
                #expect(szene.szene.vonMs == szeneVon)
                szeneVon = szene.szene.bisMs
            }
            #expect(szeneVon == knoten.kapitel.bisMs)
            erwartetVon = knoten.kapitel.bisMs
        }
        #expect(erwartetVon == gliederung.gesamtMs)
        for szene in gliederung.kapitel.flatMap(\.szenen) where !szene.abschnitte.isEmpty {
            #expect(szene.abschnitte.first?.vonMs == szene.szene.vonMs)
            #expect(szene.abschnitte.last?.bisMs == szene.szene.bisMs)
            for (links, rechts) in zip(szene.abschnitte, szene.abschnitte.dropFirst()) {
                #expect(links.bisMs == rechts.vonMs)
            }
        }
    }

    @Test("Ohne Abschnitte im Plan: die dritte Ebene fehlt, nichts bricht")
    func ohneAbschnitte() {
        let plan = PlanBau.beispiel()
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: 152)
        #expect(!gliederung.hatAbschnitte)
        #expect(gliederung.abschnitte.isEmpty)
        #expect(gliederung.szenen.count == plan.alleTeile.count)
    }

    @Test("Abschnitte, die auf einen fehlenden Satz zeigen oder doppelt beginnen, zählen nicht")
    func ungueltigeAbschnitte() {
        var szene = PlanBau.sprechen("", woerter: 10)
        szene.text = [PlanBau.woerter(5), PlanBau.woerter(5)]
        szene.abschnitte = [
            TeilAbschnitt(abSatz: 0), TeilAbschnitt(abSatz: 0), TeilAbschnitt(abSatz: 99), TeilAbschnitt(abSatz: -1),
        ]
        let plan = PlanBau.plan([PlanBau.abschnitt("K", ziel: 10, [szene])])
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: 150)
        #expect(gliederung.abschnitte.count == 1)
    }

    @Test("Szenen ohne Sprechtext haben keine Abschnitte")
    func handlungOhneAbschnitte() {
        var szene = PlanBau.handlung("Winken", sekunden: 5)
        szene.abschnitte = [TeilAbschnitt(abSatz: 0)]
        let plan = PlanBau.plan([PlanBau.abschnitt("K", ziel: 10, [szene])])
        #expect(PlanGliederung.bauen(plan: plan, tempo: 150).abschnitte.isEmpty)
    }

    @Test("Der Plan mit Abschnitten bleibt über JSON gleich; ohne Abschnitte steht kein Feld dabei")
    func kodierung() throws {
        let plan = Self.beispielPlan()
        let daten = try Kodierung.schreiben(plan)
        let zurueck = try Kodierung.lesen(Plan.self, aus: daten)
        #expect(zurueck == plan)
        let text = String(decoding: daten, as: UTF8.self)
        #expect(text.contains("ab_satz"))
        let ohne = PlanBau.plan([PlanBau.abschnitt("K", ziel: 10, [PlanBau.sprechen("S", woerter: 5)])])
        let ohneText = String(decoding: try Kodierung.schreiben(ohne), as: UTF8.self)
        #expect(!ohneText.contains("ab_satz"))
    }

    @Test("Szenen-Zählung: „Szenen“ und „Gedreht x von y“ haben dieselbe Grundlage")
    func zaehlung() {
        let a = Kennung(), b = Kennung(), c = Kennung()
        let zaehlung = SzenenZaehlung.rechnen(zuDrehen: [a, b, c], mitTake: [b, Kennung()])
        #expect(zaehlung.anzahl == 3)
        #expect(zaehlung.gedreht == 1)
        #expect(zaehlung.text == "1 von 3")
        let leer = SzenenZaehlung.rechnen(zuDrehen: [], mitTake: [a])
        #expect(leer.anzahl == 0)
        #expect(leer.gedreht == 0)
    }

    @Test("Gliederung: B-Roll bleibt für später, die übrigen Szenen sind die zu drehenden")
    func bRollBleibtFuerSpaeter() {
        var plan = Self.beispielPlan()
        var bRoll = PlanBau.handlung("Straße", sekunden: 4)
        bRoll.art = .bRoll
        plan.abschnitte[1].teile.append(bRoll)
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: 150)
        let spaeter = gliederung.szenen.filter(\.bleibtFuerSpaeter)
        #expect(spaeter.count == 1)
        #expect(spaeter.first?.szeneId == bRoll.id)
        #expect(gliederung.szenen.count == plan.alleTeile.count)
    }
}
