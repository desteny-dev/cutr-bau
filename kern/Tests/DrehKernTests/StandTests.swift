import Foundation
import Testing
@testable import DrehKern

@Suite("Stand eines Videos")
struct StandTests {
    @Test("Ein Video mit Post ist online")
    func mitPostOnline() throws {
        let day13 = try Day13.laden()
        #expect(Stand.von(video: day13.video("day12"), plan: nil) == .online)
        #expect(Stand.von(video: day13.video("day11"), plan: nil) == .online)
        #expect(Stand.von(video: day13.video("day12_short1"), plan: nil) == .online)
    }

    @Test("Ein übergebenes Video ohne Post ist im Schnitt")
    func uebergebenImSchnitt() throws {
        let day13 = try Day13.laden()
        var video = day13.video("day13")
        video.zumSchnittUebergebenAm = Zeitpunkt(text: "2026-12-10T20:00:00.000Z")
        let stand = Stand.von(video: video, plan: day13.plaene["day13"])
        #expect(stand == .imSchnitt)
        #expect(stand.sichtbar == .imSchnitt)
    }

    @Test("Ein Video nur mit Titel ist intern Idee und sichtbar Geplant")
    func nurTitelIdee() throws {
        let day13 = try Day13.laden()
        let stand = Stand.von(video: day13.video("einzeln3"), plan: nil)
        #expect(stand == .idee)
        #expect(stand.sichtbar == .geplant)
    }

    @Test("Ein Video nur mit Abschnitten ist eine Idee")
    func nurAbschnitteIdee() throws {
        let day13 = try Day13.laden()
        let plan = try #require(day13.plaene["day14"])
        #expect(!plan.abschnitte.isEmpty)
        #expect(Stand.von(video: day13.video("day14"), plan: plan) == .idee)
    }

    @Test("Ein Video mit Teilen im Plan ist geplant")
    func mitTeilenGeplant() throws {
        let day13 = try Day13.laden()
        let stand = Stand.von(video: day13.video("day13"), plan: day13.plaene["day13"])
        #expect(stand == .geplant)
        #expect(stand.sichtbar == .geplant)
    }

    @Test("Hat jeder Teil außer B-Roll einen brauchbaren Take, ist das Video gedreht")
    func alleTeileGedreht() throws {
        let day13 = try Day13.laden()
        let plan = try #require(day13.plaene["day13"])
        let mitTake = Set(plan.alleTeile.filter { $0.art != .bRoll }.map(\.id))
        let stand = Stand.von(video: day13.video("day13"), plan: plan, teileMitBrauchbaremTake: mitTake)
        #expect(stand == .gedreht)
        #expect(stand.sichtbar == .imSchnitt)
    }

    @Test("Fehlt einem Teil der Take, ist das Video erst teils gedreht und sichtbar schon im Schnitt")
    func einTeilFehlt() throws {
        let day13 = try Day13.laden()
        let plan = try #require(day13.plaene["day13"])
        var mitTake = Set(plan.alleTeile.filter { $0.art != .bRoll }.map(\.id))
        mitTake.remove(plan.abschnitte[3].teile[1].id)
        let stand = Stand.von(video: day13.video("day13"), plan: plan, teileMitBrauchbaremTake: mitTake)
        #expect(stand == .teilsGedreht)
        #expect(stand.sichtbar == .imSchnitt)
    }

    @Test("Ein Take eines Teils, der nicht im Plan steht, ändert den Stand nicht")
    func fremderTeil() throws {
        let day13 = try Day13.laden()
        let plan = try #require(day13.plaene["day13"])
        #expect(Stand.von(video: day13.video("day13"), plan: plan, teileMitBrauchbaremTake: [Kennung()]) == .geplant)
    }

    @Test("Der Plan eines anderen Videos zählt nicht")
    func fremderPlan() throws {
        let day13 = try Day13.laden()
        #expect(Stand.von(video: day13.video("einzeln3"), plan: day13.plaene["day13"]) == .idee)
    }

    @Test("Ein Plan nur mit B-Roll ist nie ganz gedreht; mit aufgenommenem B-Roll ist er im Schnitt, ohne geplant")
    func nurBRoll() throws {
        let video = Video(kanalId: Kennung(), titel: "Nur Bilder", angelegtAm: Zeitpunkt(millisekunden: 0))
        let teil = Teil(titel: "Werkstatt", art: .bRoll, festeDauerMs: 4000)
        let plan = Plan(videoId: video.id, abschnitte: [
            Abschnitt(titel: "Bilder", farbe: 1, zielDauerMs: 4000, teile: [teil]),
        ])
        let mitTake = Stand.von(video: video, plan: plan, teileMitBrauchbaremTake: [teil.id])
        #expect(mitTake == .teilsGedreht)
        #expect(mitTake.sichtbar == .imSchnitt)
        #expect(Stand.von(video: video, plan: plan) == .geplant)
    }

    @Test("Ein Post geht vor „übergeben“ und Übergeben geht vor dem Plan")
    func reihenfolgeDerRegeln() throws {
        let day13 = try Day13.laden()
        let day11 = day13.video("day11")
        #expect(day11.zumSchnittUebergebenAm != nil && !day11.posts.isEmpty)
        #expect(Stand.von(video: day11, plan: nil) == .online)
        #expect(Stand.allCases.sorted() == [.idee, .geplant, .teilsGedreht, .gedreht, .imSchnitt, .online])
    }

    @Test("Am 9.12. stehen die Beispiel-Videos so, wie der Auftrag sagt")
    func beispielAm9Dezember() throws {
        let day13 = try Day13.laden()
        var stand: [String: Stand] = [:]
        for (name, video) in day13.videos {
            stand[name] = Stand.von(video: video, plan: day13.plaene[name])
        }
        #expect(stand == [
            "day11": .online, "day11_short1": .online, "day11_short2": .online,
            "day12": .online, "day12_short1": .online, "day12_short2": .idee,
            "day13": .geplant, "day14": .idee,
            "wortlos4": .online, "einzeln2": .online, "einzeln3": .idee,
        ])
    }
}
