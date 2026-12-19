import Foundation
import Testing
@testable import DrehKern

/// Auftrag D8, Punkt 5: der Tab Dreh. Ring je Format, Punkte je Tag (1 bis 12 Videos, normal und gewählt), der Verzug als Zusatz
/// zum Stand. Erwartet wird, was der Auftrag nennt (2 × 2 und 3 × 3, „+N“ allein in der letzten Reihe) oder was der Kern selbst liefert.
@Suite("D8 Dreh: Ring, Punkte je Tag, Verzug")
struct D8DrehTests {
    static let heute = K.tag("2026-12-10")

    /// `anzahl` Videos am selben Tag (12.12.), keins im Verzug.
    static func eintraege(_ anzahl: Int) -> [DrehEintrag] {
        let videos = (0..<anzahl).map { K.video("V" + String($0 + 10), termin: "2026-12-12") }
        return DrehUebersicht.eintraege(videos: videos, staende: [:], formate: [], heute: heute)
    }

    // MARK: Ring

    @Test("Ring: erledigt durch Ziel, nie über 1 und nie unter 0; ohne Ziel leer")
    func ringFuellung() {
        #expect(FormatRing.fuellung(erledigt: 0, ziel: 3) == 0)
        #expect(FormatRing.fuellung(erledigt: 3, ziel: 3) == 1)
        #expect(FormatRing.fuellung(erledigt: 5, ziel: 3) == 1)
        #expect(FormatRing.fuellung(erledigt: -2, ziel: 3) == 0)
        #expect(FormatRing.fuellung(erledigt: 2, ziel: 0) == 0)
        let zweiDrittel = FormatRing.fuellung(erledigt: 2, ziel: 3)
        #expect(abs(zweiDrittel - Double(2) / Double(3)) < 0.000_001)
    }

    @Test("Ring: Das Format mit Takt trägt Füllung und Bildformat; ohne Takt ist der Ring leer")
    func ringImFormat() throws {
        let mit = DesignRunde6Tests.format("60 Days", "D", .violett)
        let ohne = DesignRunde6Tests.format("Shorts", "S", .pink)
        let zeile = TaktZeile(
            formatId: mit.id, name: mit.name, erledigt: 2, ziel: 3, zeitraum: .woche,
            von: Zeitpunkt(millisekunden: 0), bis: Zeitpunkt(millisekunden: 1))
        let liste = DrehUebersicht.aktivitaeten(
            formate: [mit, ohne], videos: [], drehs: [], heute: Self.heute, takt: [zeile])
        #expect(liste[0].hatTakt)
        #expect(liste[0].fuellung == FormatRing.fuellung(erledigt: zeile.erledigt, ziel: zeile.ziel))
        #expect(liste[0].zahl == "2/3")
        #expect(liste[0].bildformat == mit.vorlage.bildformat)
        #expect(!liste[1].hatTakt)
        #expect(liste[1].fuellung == 0)
    }

    // MARK: Punkte je Tag

    @Test("Punkte normal, 1 bis 12 Videos: bis 4 alle (2 × 2), ab 5 oben 2 Punkte und unten nur „+N“")
    func punkteNormal() {
        for anzahl in 1...12 {
            let punkte = DrehUebersicht.TagesPunkte(Self.eintraege(anzahl))
            #expect(punkte.breite == 2)
            #expect(punkte.sichtbar.count + punkte.mehr == anzahl)
            if anzahl <= 4 {
                #expect(punkte.mehr == 0)
                #expect(punkte.mehrText == nil)
                #expect(punkte.sichtbar.count == anzahl)
            } else {
                #expect(punkte.sichtbar.count == 2)
                #expect(punkte.reihen.count == 1)
                #expect(punkte.mehr == anzahl - 2)
                let erwartet = "+" + String(anzahl - 2)
                #expect(punkte.mehrText == erwartet)
            }
            #expect(punkte.reihen.allSatisfy { $0.count <= 2 })
        }
    }

    @Test("Punkte am gewählten Tag, 1 bis 12 Videos: bis 9 alle (3 × 3), ab 10 zwei Reihen à 3 und „+N“ in der dritten Reihe")
    func punkteGewaehlt() {
        for anzahl in 1...12 {
            let punkte = DrehUebersicht.TagesPunkte(Self.eintraege(anzahl), gewaehlt: true)
            #expect(punkte.breite == 3)
            #expect(punkte.sichtbar.count + punkte.mehr == anzahl)
            if anzahl <= 9 {
                #expect(punkte.mehr == 0)
                #expect(punkte.sichtbar.count == anzahl)
            } else {
                #expect(punkte.reihen.map(\.count) == [3, 3])
                #expect(punkte.mehr == anzahl - 6)
                let erwartet = "+" + String(anzahl - 6)
                #expect(punkte.mehrText == erwartet)
                #expect(punkte.reihenZahl == 3)
            }
            #expect(punkte.reihen.allSatisfy { $0.count <= 3 })
        }
    }

    @Test("Punktregel allein: die Reihen und das „+N“ aus der Zahl")
    func punktePlan() {
        #expect(DrehUebersicht.TagesPunkte.plan(anzahl: 0).reihen.isEmpty)
        #expect(DrehUebersicht.TagesPunkte.plan(anzahl: 3).reihen == [2, 1])
        #expect(DrehUebersicht.TagesPunkte.plan(anzahl: 4).reihen == [2, 2])
        #expect(DrehUebersicht.TagesPunkte.plan(anzahl: 5).reihen == [2])
        #expect(DrehUebersicht.TagesPunkte.plan(anzahl: 5).mehr == 3)
        #expect(DrehUebersicht.TagesPunkte.plan(anzahl: 9, gewaehlt: true).reihen == [3, 3, 3])
        #expect(DrehUebersicht.TagesPunkte.plan(anzahl: 10, gewaehlt: true).reihen == [3, 3])
        #expect(DrehUebersicht.TagesPunkte.plan(anzahl: 10, gewaehlt: true).mehr == 4)
    }

    @Test("Verschobene Videos stehen blass hinter den eigenen, nur wenn Platz ist und kein „+N“ nötig war")
    func punkteVerschobene() {
        let eigene = Self.eintraege(2)
        let fremde = Self.eintraege(3)
        let mitPlatz = DrehUebersicht.TagesPunkte(eigene, verschobene: fremde)
        #expect(mitPlatz.reihen.flatMap { $0 }.count == 4)
        #expect(mitPlatz.reihen.flatMap { $0 }.filter(\.istBlass).count == 2)
        #expect(mitPlatz.sichtbar.count == 2)
        #expect(mitPlatz.mehr == 0)
        let voll = DrehUebersicht.TagesPunkte(Self.eintraege(5), verschobene: fremde)
        #expect(voll.reihen.flatMap { $0 }.filter(\.istBlass).isEmpty)
        #expect(voll.mehr == 3)
    }

    // MARK: Verzug als Zusatz

    @Test("D9: Wer begonnen hat, ist nie im Verzug und zeigt seinen Stand, auch wenn der Termin vorbei ist")
    func verzugZeigtStand() throws {
        let alt = K.video("Alt", termin: "2026-11-30")
        let imDreh = DrehUebersicht.eintraege(videos: [alt], staende: [alt.id: .teilsGedreht], formate: [], heute: Self.heute)
        let eintrag = try #require(imDreh.first)
        #expect(eintrag.zeichen == .inBearbeitung)
        #expect(!eintrag.imVerzug)
        #expect(eintrag.verzugTage == 0)
        #expect(eintrag.verzugSatz == nil)
        let fertig = DrehUebersicht.eintraege(
            videos: [alt], staende: [alt.id: .imSchnitt], bildStaende: [alt.id: .fertig], formate: [], heute: Self.heute)
        #expect(fertig.first?.zeichen == .fertig)
        #expect(fertig.first?.imVerzug == false)
        let offen = DrehUebersicht.eintraege(videos: [alt], staende: [alt.id: .geplant], formate: [], heute: Self.heute)
        #expect(offen.first?.zeichen == .verzug)
        #expect(offen.first?.imVerzug == true)
    }

    @Test("Verzug: Ein Video im Verzug steht an einem vollen Tag zuerst, die Zähler zählen es als „fehlt“ und nicht als offen")
    func verzugZuerstUndGezaehlt() throws {
        var liste = Self.eintraege(8)
        var verzug = try #require(liste.last)
        verzug.verzugTage = 3
        liste[liste.count - 1] = verzug
        let punkte = DrehUebersicht.TagesPunkte(liste)
        #expect(punkte.sichtbar.first?.video.id == verzug.video.id)
        let monat = DrehUebersicht.monat(mit: K.tag("2026-12-12"), eintraege: liste, heute: Self.heute)
        let tag = try #require(monat.wochen.flatMap { $0 }.first { $0.tag == K.tag("2026-12-12") })
        #expect(tag.fehlt == 1)
        #expect(tag.geplant == liste.count - 1)
        #expect(tag.erledigt == 0)
    }

    @Test("D9: Die Legende im ⓘ-Pop-up hat fünf Zeichen in der Reihenfolge des Ablaufs, der Verzug zuletzt, je mit Bedeutung")
    func legende() {
        #expect(DrehUebersicht.legende == DrehZeichen.allCases)
        #expect(DrehUebersicht.legende == [.geplant, .inBearbeitung, .fertig, .online, .verzug])
        #expect(DrehUebersicht.legende.allSatisfy { !$0.bedeutung.isEmpty })
        #expect(Set(DrehUebersicht.legende.map(\.bedeutung)).count == DrehUebersicht.legende.count)
    }
}
