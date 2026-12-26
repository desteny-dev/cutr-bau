import Testing
import Foundation
@testable import DrehKern

/// Auftrag UE: die Vorschau eines Übergangs und die Wache über das Abspielen.
@Suite("UE Spiel")
struct UESpielTests {
    typealias B = SchnittBeispiel

    @Test("Vorschau: von kurz vor bis kurz nach dem Übergang, danach steht der Zeiger an der Stelle; der Übergang ist ganz drin")
    func vorschau() throws {
        let b = B.bauen()
        for art in [UebergangArt.blende, .schwarz] {
            var arbeit = SchnittBearbeitung(b.stand)
            let teil = b.teile[2]
            let w: SchnittWirkung = try #require(arbeit.ansicht.uebergang(teil: teil, art, jetzt: B.jetzt(1)))
            arbeit.ausfuehren(w)
            let a = arbeit.ansicht
            let naht = try #require(a.naehte.first { $0.teilId == teil })
            let spanne = try #require(a.nahtVorschau(teil: teil))
            let halb = a.uebergangDauerMs(teil: teil) / 2
            let luft = SchnittAnsicht.nahtLuftMs
            #expect(halb > 0)
            #expect(spanne.danachMs == naht.filmMs)
            #expect(spanne.vonMs == max(0, naht.filmMs - halb - luft))
            #expect(spanne.bisMs == min(a.dauerMs, naht.filmMs + halb + luft))
        }
    }

    @Test("Vorschau: Ein harter Schnitt hat keine Dauer; ohne Stelle davor gibt es keine; sie bleibt immer im Film")
    func vorschauRand() throws {
        let a = SchnittBearbeitung(B.bauen().stand).ansicht
        let erstes = try #require(a.stuecke.first)
        #expect(a.nahtVorschau(teil: erstes.id) == nil)
        #expect(a.nahtVorschau(teil: Kennung()) == nil)
        for naht in a.naehte {
            let spanne = try #require(a.nahtVorschau(teil: naht.teilId))
            #expect(spanne.vonMs >= 0 && spanne.vonMs < naht.filmMs)
            #expect(spanne.bisMs <= a.dauerMs && spanne.bisMs > naht.filmMs)
            if naht.art == .schnitt {
                #expect(naht.filmMs - spanne.vonMs <= SchnittAnsicht.nahtLuftMs)
            }
        }
    }

    @Test("Wache: Solange sich die Stelle bewegt, hängt nichts; steht sie so lange wie die Frist, hängt er")
    func wache() {
        var w = SpielWacht(uhrMs: 0, positionMs: 1_000)
        var uhr = 0
        for schritt in 1...100 {
            uhr += 200
            let haengt = w.haengt(uhrMs: uhr, positionMs: 1_000 + schritt * 40)
            #expect(!haengt)
        }
        let steht = uhr
        var gemeldet: Int?
        while gemeldet == nil, uhr < steht + 60_000 {
            uhr += 200
            if w.haengt(uhrMs: uhr, positionMs: 5_000) { gemeldet = uhr }
        }
        #expect(gemeldet == steht + SpielWacht.fristMs)
    }

    @Test("Wache: Eine lange Pause der App selbst (Hintergrund) gilt nicht als Hängen; eine zurückgestellte Uhr auch nicht")
    func wachePause() {
        var w = SpielWacht(uhrMs: 0, positionMs: 0)
        let nachPause = w.haengt(uhrMs: 600_000, positionMs: 0)
        #expect(!nachPause)
        let zurueck = w.haengt(uhrMs: 10, positionMs: 0)
        #expect(!zurueck)
        let bewegt = w.haengt(uhrMs: 210, positionMs: 40)
        #expect(!bewegt)
    }
}
