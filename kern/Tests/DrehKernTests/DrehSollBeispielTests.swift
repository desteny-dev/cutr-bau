import Foundation
import Testing
@testable import DrehKern

/// Auftrag DR: Die Regeln ergeben für das Beispiel genau das, was in den Soll-Bildern steht (`plan/soll_dreh/soll_1` bis `soll_5`).
@Suite("DR: die Inhalte der Soll-Bilder")
struct DrehSollBeispielTests {
    @Test("Soll 1: 2.1 Wo stehen wir, Abschnitt b, Sprechen 0:09, Take 3, neu ist die Werkbank")
    func bereit() {
        let stand = FilmSeite.bauen(DrehSollBeispiel.bereit())
        let info = stand.info
        #expect(info.ueberNummer == "2")
        #expect(info.ueber == "Der Stand")
        #expect(info.nummer == "2.1")
        #expect(info.name == "Wo stehen wir")
        #expect(info.kreise.map { $0.buchstabe } == ["a", "b", "c"])
        #expect(info.kreise.map { $0.gedreht } == [true, false, false])
        #expect(info.kreise.map { $0.istDran } == [false, true, false])
        #expect(info.art == "Sprechen")
        #expect(info.geplant == "0:09")
        #expect(info.take.wort == "Take")
        #expect(info.take.nummer == 3)
        #expect(stand.neu.map { $0.text } == ["Werkbank"])
        #expect(DauerText.uhr(ms: stand.reihe.zeigerMs) == "0:37")
        #expect(DauerText.uhr(ms: stand.reihe.spanneVonMs ?? 0) == "0:37")
        #expect(DauerText.uhr(ms: stand.reihe.spanneBisMs ?? 0) == "0:46")
        #expect(stand.bild == .kamera)
        #expect(stand.leiste.links == nil)
        #expect(stand.leiste.rechts == nil)
        #expect(stand.mitte == .aufnahme)
        #expect(stand.text?.zeilen.count == 3)
        #expect(stand.text?.aktiv == 1)
        #expect(stand.text?.linieNach == 1)
    }

    @Test("Soll 2: Während der Aufnahme bleibt alles stehen, nur „Neu“ geht und die Leiste hat Nochmal und Weiter")
    func aufnahme() {
        let stand = FilmSeite.bauen(DrehSollBeispiel.aufnahme())
        #expect(stand.aufnahmeLaeuft)
        #expect(!stand.schalterFrei)
        #expect(stand.info.name == "Wo stehen wir")
        #expect(stand.info.geplant == "0:09")
        #expect(stand.info.take.nummer == 3)
        #expect(stand.neu.isEmpty)
        #expect(stand.leiste.links == .nochmal)
        #expect(stand.leiste.rechts == .weiter)
        #expect(stand.mitte == .stopp)
        #expect(stand.text?.aktiv == 1)
    }

    @Test("Soll 3: ohne Plan der Name des Videos, 3 Stücke, als Nächstes Stück 4")
    func ohnePlan() {
        let stand = FilmSeite.bauen(DrehSollBeispiel.ohnePlan())
        #expect(stand.info.name == "Werkstatt-Runde")
        #expect(stand.info.ueber == "3 Stücke · 0:17")
        #expect(stand.info.take.wort == "Stück")
        #expect(stand.info.take.nummer == 4)
        #expect(stand.leiste.links == .abspielen)
        #expect(stand.leiste.rechts == nil)
        #expect(stand.mitte == .aufnahme)
    }

    @Test("Der Zeiger auf Gedrehtem zeigt den Film, auf Offenem die Titelkarte")
    func bild() {
        let kamera = [FilmSeiteTests.geraet(.a)]
        #expect(FilmSeite.bauen(DrehSollBeispiel.ansehen(geraete: kamera)).bild == .film)
        let karte = FilmSeite.bauen(DrehSollBeispiel.titelkarte(geraete: kamera))
        #expect(karte.bild == .titelkarte)
        #expect(karte.titelkarte?.titel == "Der Riss")
    }

    @Test("Der Ton am Zeiger ist der des Kapitels, in dem er steht")
    func ton() {
        var reihe = FilmSeite.bauen(DrehSollBeispiel.bereit()).reihe
        let kapitel = reihe.zeilen[0]
        #expect(kapitel.count == 2)
        #expect(reihe.tonAmZeiger == kapitel[1].farbe)
        reihe.zeigerMs = 0
        #expect(reihe.tonAmZeiger == kapitel[0].farbe)
        // Genau auf der Grenze gilt schon das nächste.
        reihe.zeigerMs = kapitel[1].vonMs
        #expect(reihe.tonAmZeiger == kapitel[1].farbe)
        reihe.zeilen = []
        #expect(reihe.tonAmZeiger == 1)
    }

    @Test("Return macht das nächste Stichwort, auch mitten im Wort und beim Einfügen")
    func stichworte() {
        let weiter = StichwortTippen.getippt(["Begrüßung", "Ende"], stelle: 0, text: "Begrüßung\n")
        #expect(weiter.zeilen == ["Begrüßung", "", "Ende"])
        #expect(weiter.stelle == 1)
        let mitten = StichwortTippen.getippt(["Werkstatt zeigen"], stelle: 0, text: "Werkstatt\n zeigen")
        #expect(mitten.zeilen == ["Werkstatt", " zeigen"])
        let ohne = StichwortTippen.getippt(["Beg"], stelle: 0, text: "Begr")
        #expect(ohne.zeilen == ["Begr"])
        #expect(ohne.stelle == 0)
        let falsch = StichwortTippen.getippt(["Eins"], stelle: 4, text: "Zwei")
        #expect(falsch.zeilen == ["Eins"])
        #expect(StichwortTippen.fertig(["Begrüßung ", "", "  ", "Frage"]) == ["Begrüßung", "Frage"])
    }
}
