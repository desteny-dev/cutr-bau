import Foundation
import Testing
@testable import DrehKern

/// Auftrag D12: Spalte der Kugeln im Rhythmus „Heute“.
/// Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert (keine im Kopf gerechneten Zahlen).
@Suite("D12: Rhythmus-Kugeln in einer Spalte")
struct D12Tests {
    private func zeile(_ erledigt: Int, _ ziel: Int) -> TaktZeile {
        TaktZeile(formatId: nil, name: "x", erledigt: erledigt, ziel: ziel, zeitraum: .woche,
                  von: Zeitpunkt(millisekunden: 0), bis: Zeitpunkt(millisekunden: 1))
    }

    @Test("Die Spalte ist so breit wie die längste Reihe Kugeln")
    func spalteWieLaengsteReihe() {
        let zeilen = [zeile(2, 3), zeile(1, 1), zeile(0, 2)]
        let laengste = zeilen[0].kugeln?.count ?? -1
        #expect(RhythmusZeitraum.kugelSpalten(zeilen: zeilen) == laengste)
    }

    @Test("Zeilen ohne Kugeln (Ziel 0 oder zu groß) zählen nicht")
    func ohneKugelnZaehltNicht() {
        let gross = zeile(1, TaktZeile.hoechstensKugeln + 1)
        #expect(gross.kugeln == nil)
        let klein = zeile(0, 2)
        let erwartet = klein.kugeln?.count ?? -1
        #expect(RhythmusZeitraum.kugelSpalten(zeilen: [gross, klein, zeile(0, 0)]) == erwartet)
        #expect(RhythmusZeitraum.kugelSpalten(zeilen: [gross]) == 0)
        #expect(RhythmusZeitraum.kugelSpalten(zeilen: []) == 0)
    }
}

/// Auftrag D12: Kennzeichnung ohne Kürzel-Salat – Format ausgeschrieben, Stand als Zeichen statt Wort.
@Suite("D12: Kennzeichnung im Tab Dreh")
struct D12KennzeichnungTests {
    static let heute = K.tag("2026-12-10")

    static func eintraege(_ videos: [Video], formate: [Format] = []) -> [DrehEintrag] {
        DrehUebersicht.eintraege(videos: videos, staende: [:], formate: formate, heute: heute)
    }

    @Test("Ein geplantes Video trägt keine Angabe: das Zeichen vorn zeigt den Stand")
    func geplantOhneAngabe() throws {
        let geplant = try #require(Self.eintraege([K.video("Neu", termin: "2026-12-12")]).first)
        #expect(geplant.angabe == nil)
        #expect(geplant.untertext == geplant.zeichen.wort)
    }

    @Test("Verzug und Verschoben bleiben als Angabe, ohne das Wort des Zeichens")
    func verzugUndVerschoben() throws {
        let verzug = try #require(Self.eintraege([K.video("Alt", termin: "2026-11-30")]).first)
        let satz = try #require(verzug.verzugSatz)
        #expect(verzug.angabe == "S" + satz.dropFirst())
        let verschoben = try #require(Self.eintraege([
            K.video("Spaet", termin: "2026-12-03", posts: [K.post(.youtube, "2026-12-08T10:00:00.000Z")])
        ]).first)
        let von = try #require(verschoben.verschobenVon)
        #expect(verschoben.angabe == "Geplant für " + KalenderText.tagMonat(von))
        let wort = verschoben.zeichen.wort
        #expect(verschoben.angabe?.hasPrefix(wort + " ·") == false)
    }

    @Test("Der Format-Name steht ausgeschrieben am Eintrag; ohne Format keiner")
    func formatName() throws {
        let format = DesignRunde6Tests.format("Sechzig Tage", "S", .violett)
        let mit = try #require(Self.eintraege(
            [K.video("Mit", formatId: format.id, termin: "2026-12-12")], formate: [format]).first)
        #expect(mit.formatName == format.name)
        let ohne = try #require(Self.eintraege([K.video("Ohne", termin: "2026-12-12")], formate: [format]).first)
        #expect(ohne.formatName == nil)
    }
}
