import Foundation
import Testing
@testable import DrehKern

@Suite("Neues Video anlegen")
struct NeuesVideoTests {
    static func format(_ bildformat: Bildformat) -> Format {
        Format(
            kanalId: K.kanal, name: "Test", farbe: .blau, kuerzel: "T",
            taktZiel: TaktZiel(anzahl: 1, zeitraum: .woche),
            vorlage: Vorlage(bildformat: bildformat, zielLaengeMs: 60_000))
    }

    @Test("Die Folge folgt auf die höchste vergebene, die Art zum Bildformat des Formats")
    func folgeUndArt() {
        for bildformat in Bildformat.allCases {
            let format = Self.format(bildformat)
            let vorhanden = [
                K.video("a", formatId: format.id, folgeNummer: 3),
                K.video("b", formatId: format.id, folgeNummer: 7, geloeschtAm: Zeitpunkt(millisekunden: 5)),
            ]
            let neu = NeuesVideo.anlegen(format: format, kanalId: K.kanal, videos: vorhanden, jetzt: Zeitpunkt(millisekunden: 9))
            #expect(neu.folgeNummer == Formate.naechsteFolge(formatId: format.id, videos: vorhanden))
            #expect(neu.art.bildformat == bildformat)
            #expect(neu.formatId == format.id)
            #expect(neu.zielLaengeMs == format.vorlage.zielLaengeMs)
            #expect(neu.titel == NeuesVideo.titel)
        }
    }

    @Test("Ein neues Video ist geplant: kein Termin, keine Posts, nicht im Papierkorb")
    func istGeplant() {
        let neu = NeuesVideo.anlegen(format: Self.format(.quer), kanalId: K.kanal, videos: [], jetzt: Zeitpunkt(millisekunden: 9))
        #expect(neu.termin == nil)
        #expect(neu.posts.isEmpty)
        #expect(neu.geloeschtAm == nil)
        #expect(neu.zumSchnittUebergebenAm == nil)
        #expect(Stand.von(video: neu, plan: nil) == Stand.von(video: K.video("x"), plan: nil))
    }

    @Test("Ohne Format (Einzeln) zählt nur, was auch ohne Format ist, und es gibt keine Ziel-Länge")
    func einzeln() {
        let vorhanden = [K.video("a", folgeNummer: 2), K.video("b", formatId: Self.format(.hoch).id, folgeNummer: 9)]
        let neu = NeuesVideo.anlegen(format: nil, kanalId: K.kanal, videos: vorhanden, jetzt: Zeitpunkt(millisekunden: 9))
        #expect(neu.formatId == nil)
        #expect(neu.folgeNummer == Formate.naechsteFolge(formatId: nil, videos: vorhanden))
        #expect(neu.zielLaengeMs == nil)
        #expect(neu.art == .langvideo)
    }

    @Test("Art und Bildformat passen in beide Richtungen zusammen")
    func artUmkehr() {
        for art in VideoArt.allCases {
            #expect(NeuesVideo.art(art.bildformat) == art)
        }
    }
}
