import Foundation
import Testing
@testable import DrehKern

/// Auftrag VS13: Orte sind eine eigene Dokument-Art (Weg `/orte/<id>`), und ein Plan mit Ort am Kapitel liest sich im Kern
/// so, wie er vom Server kommt. Alles erfunden.
@Suite("VS13 Orte als Dokument")
struct VS13Tests {
    let adresse = URL(string: "http://127.0.0.1:8787/")!

    static func ortJSON(_ name: String) throws -> String {
        let ordner = Beispiele.ordner.deletingLastPathComponent().appendingPathComponent("format3").appendingPathComponent("ort")
        return String(decoding: try Data(contentsOf: ordner.appendingPathComponent(name + ".json")), as: UTF8.self)
    }

    @Test("Adresse und Weg eines Orts")
    func adresseUndWeg() {
        let ort = Ort(name: "Werkbank")
        let adresse = DokumentAdresse.ort(ort.id)
        #expect(adresse.art == .ort)
        #expect(adresse.weg == "/orte/" + ort.id.text)
        #expect(Dokument.ort(ort).adresse == adresse)
        #expect(Dokument.ort(ort).art == .ort)
        #expect(Dokument.ort(ort).ort == ort)
        #expect(Dokument.ort(ort).postblatt == nil)
    }

    @Test("Ein Ort geht durch Dokument: schreiben, lesen, Version setzen, Papierkorb")
    func rundlauf() throws {
        var ort = Ort(name: "Garten", breite: 47.5, laenge: 9.75)
        let daten = try Dokument.ort(ort).json()
        let zurueck = try Dokument.lesen(.ort, aus: daten)
        #expect(zurueck == .ort(ort))
        #expect(Dokument.ort(ort).imPapierkorb == false)
        #expect(Dokument.ort(ort).mitVersion(5).ort?.version == 5)
        ort.geloeschtAm = Zeitpunkt(millisekunden: 1_000)
        #expect(Dokument.ort(ort).imPapierkorb)
        #expect(Dokument.ort(ort).maengel.isEmpty)
    }

    @Test("Der Umschlag eines Orts: {art, dokument} wird wieder zum Ort")
    func umschlag() throws {
        let ort = Ort(name: "Werkbank")
        let daten = try JSONEncoder().encode(Dokument.ort(ort))
        let zurueck = try JSONDecoder().decode(Dokument.self, from: daten)
        #expect(zurueck == .ort(ort))
    }

    @Test("Stand lesen: ein Ort (mit und ohne Lage) kommt wie jedes Dokument an, die übrigen Arten bleiben heil")
    func standMitOrt() async throws {
        let garten = try Self.ortJSON("garten")
        let plan = String(decoding: try Beispiele.daten("plan", "day13"), as: UTF8.self)
        let json = """
        {"seit":0,"bis":4,"dokumente":[
          {"art":"ort","id":"1441985b-734d-448b-b11a-b78f58c237d3","version":2,"dokument":\(garten)},
          {"art":"plan","id":"x","version":1,"dokument":\(plan)}],
         "auftraege":[]}
        """
        let netz = ServerNetz(adresse: adresse, sitzung: TokenImSpeicher("abc"), transport: FesterTransport([(200, json)]))
        let stand = try await netz.standHolen(seit: 0)
        let arten = stand.dokumente.map { $0.adresse.art }
        #expect(arten == [.ort, .plan])
        let erster = try #require(stand.dokumente.first)
        #expect(erster.version == 2)
        #expect(erster.dokument.ort?.name == "Garten")
        #expect(erster.adresse.weg == "/orte/1441985b-734d-448b-b11a-b78f58c237d3")
    }

    @Test("Einen Ort schreiben: PUT /orte/<id> mit {basis, dokument}")
    func ortSchreiben() async throws {
        let ort = Ort(name: "Werkbank")
        let transport = FesterTransport([(200, #"{"version":1}"#), (409, "{\"version\":3,\"dokument\":" + (try Self.ortJSON("garten")) + "}")])
        let netz = ServerNetz(adresse: adresse, sitzung: TokenImSpeicher("abc"), transport: transport)
        let antwort = try await netz.dokumentSchreiben(.ort(ort.id), basis: 0, dokument: .ort(ort))
        #expect(antwort == .gespeichert(version: 1))
        let konflikt = try await netz.dokumentSchreiben(.ort(ort.id), basis: 1, dokument: .ort(ort))
        if case .konflikt(let version, let dokument) = konflikt {
            #expect(version == 3)
            #expect(dokument?.ort?.name == "Garten")
        } else {
            Issue.record("Konflikt erwartet")
        }
        let erste = try #require(transport.anfragen.first)
        #expect(erste.methode == "PUT")
        #expect(erste.url.path == "/api/v1/orte/" + ort.id.text)
    }

    @Test("Beispiel des Auftrags: Werkbank am Kapitel 2, Garten an 2.2 b; 2.1 zeigt nichts Eigenes, 2.2 b zeigt Garten")
    func werkbankUndGarten() throws {
        let werkbank = Ort(name: "Werkbank")
        let garten = Ort(name: "Garten")
        let video = BestandHilfen.video("Guss")
        let hook = Teil(titel: "Hook", art: .sprechen, text: ["Heute gieße ich Bronze."])
        let a1 = Teil(titel: "Erster Blick", art: .sprechen, text: ["So sieht es aus."])
        let a2 = Teil(
            titel: "Die Form", art: .sprechen, text: ["Das ist die Form.", "Draußen trocknet sie."],
            abschnitte: [
                TeilAbschnitt(titel: "Drinnen", abSatz: 0),
                TeilAbschnitt(titel: "Draußen", abSatz: 1, ortId: garten.id),
            ])
        let plan = Plan(videoId: video.id, abschnitte: [
            Abschnitt(titel: "Hook", farbe: 1, zielDauerMs: 10_000, teile: [hook]),
            Abschnitt(titel: "Der Stand", farbe: 2, zielDauerMs: 30_000, teile: [a1, a2], ortId: werkbank.id),
        ])
        // Der Plan geht als Dokument durch den Abgleich (wie vom Server) und kommt gleich zurück.
        let zurueck = try #require(try Dokument.lesen(.plan, aus: Dokument.plan(plan).json()).plan)
        #expect(zurueck == plan)
        let kapitel = zurueck.abschnitte[1]
        let szene21 = kapitel.teile[0]
        let szene22 = kapitel.teile[1]
        let abschnittB = try #require(szene22.abschnitte?[1])
        // Eigenes nur dort, wo der Plan es nennt.
        #expect(szene21.ortId == nil)
        #expect(kapitel.ortId == werkbank.id)
        #expect(abschnittB.ortId == garten.id)
        // Wirksam: 2.1 erbt die Werkbank, 2.2 b steht im Garten.
        let in21 = PlanErbe.ort(in: zurueck, kapitel: kapitel.id, szene: szene21.id)
        #expect(in21.ortId == werkbank.id)
        #expect(in21.istGeerbt)
        let in22b = PlanErbe.ort(in: zurueck, kapitel: kapitel.id, szene: szene22.id, abschnitt: abschnittB.id)
        #expect(in22b.ortId == garten.id)
        #expect(in22b.istEigen)
        // Der Plan-Baum zeigt es so: 2.1 nichts, 2.2 b „Garten“ (Erben rechnet nur PlanErbe).
        let orte = [werkbank, garten]
        let baum = try #require(PlanBaum.bauen(
            plan: zurueck, bestand: PL1Tests.bestand(video), tempo: 150, vorgabe: .ablesen, orte: [werkbank, garten],
            offen: PL1Tests.alleOffen(zurueck)))
        #expect(try PL1Tests.zeile(baum, szene21.id).angaben.isEmpty)
        #expect(try PL1Tests.zeile(baum, abschnittB.id).angaben == [PlanAngabe(art: .ort, text: "Garten")])
    }
}
