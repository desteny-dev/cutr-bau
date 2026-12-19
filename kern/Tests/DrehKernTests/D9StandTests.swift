import Foundation
import Testing
@testable import DrehKern

/// Auftrag D9, Stände: geplant · in Bearbeitung (Dreh + Schnitt) · fertig · online · Verzug.
/// Verzug nur, wenn noch nicht begonnen. Erwartet wird, was der Auftrag nennt, oder was der Kern selbst liefert.
@Suite("D9 Stände: Verzug nur ohne Beginn, in Bearbeitung fasst Dreh und Schnitt")
struct D9StandTests {
    static let heute = K.tag("2026-12-10")
    static let gestern = K.tag("2026-12-09")
    static let morgen = K.tag("2026-12-11")

    @Test("Verzug nur, wenn der Termin vorbei ist und noch nichts begonnen hat", arguments: Stand.allCases)
    func verzugNurOhneBeginn(stand: Stand) {
        let begonnen = stand != .idee && stand != .geplant
        let vorbei = DrehUebersicht.imVerzug(stand: stand, termin: Self.gestern, heute: Self.heute)
        #expect(vorbei == !begonnen)
        #expect(!DrehUebersicht.imVerzug(stand: stand, termin: Self.heute, heute: Self.heute))
        #expect(!DrehUebersicht.imVerzug(stand: stand, termin: Self.morgen, heute: Self.heute))
        #expect(!DrehUebersicht.imVerzug(stand: stand, termin: nil, heute: Self.heute))
    }

    @Test("Wer begonnen hat und spät dran ist, zeigt seinen Stand: teils gedreht, gedreht und im Schnitt sind alle „in Bearbeitung“")
    func inBearbeitungFasstZusammen() {
        let staende: [Stand] = [.teilsGedreht, .gedreht, .imSchnitt]
        for stand in staende {
            #expect(DrehUebersicht.zeichen(stand: stand, termin: Self.gestern, heute: Self.heute) == .inBearbeitung)
            #expect(DrehUebersicht.zeichen(stand: stand, termin: Self.morgen, heute: Self.heute) == .inBearbeitung)
        }
    }

    @Test("Ein fertiges Bild bleibt „fertig“, auch wenn der Termin vorbei ist; online bleibt online")
    func fertigUndOnline() {
        #expect(DrehUebersicht.zeichen(stand: .imSchnitt, termin: Self.gestern, heute: Self.heute, bildStand: .fertig) == .fertig)
        #expect(DrehUebersicht.zeichen(stand: .online, termin: Self.gestern, heute: Self.heute) == .online)
        #expect(!DrehZeichen.online.istOffen)
        #expect(DrehZeichen.verzug.istOffen)
    }

    @Test("Der Eintrag eines nicht begonnenen Videos nach dem Termin trägt Zeichen, Tage und Satz des Verzugs")
    func eintragImVerzug() throws {
        let video = K.video("Alt", termin: "2026-12-07")
        let liste = DrehUebersicht.eintraege(videos: [video], staende: [video.id: .geplant], formate: [], heute: Self.heute)
        let eintrag = try #require(liste.first)
        #expect(eintrag.zeichen == .verzug)
        #expect(eintrag.imVerzug)
        let tage = Self.heute.tagNummer - K.tag("2026-12-07").tagNummer
        #expect(eintrag.verzugTage == tage)
        #expect(eintrag.verzugSatz == DrehUebersicht.verzugText(tage: tage))
    }

    @Test("Ein begonnenes Video nach dem Termin trägt keinen Verzug-Satz und keine Verzug-Tage")
    func eintragBegonnen() throws {
        let video = K.video("Alt", termin: "2026-12-07")
        let liste = DrehUebersicht.eintraege(videos: [video], staende: [video.id: .gedreht], formate: [], heute: Self.heute)
        let eintrag = try #require(liste.first)
        #expect(eintrag.zeichen == .inBearbeitung)
        #expect(!eintrag.imVerzug)
        #expect(eintrag.verzugSatz == nil)
        #expect(eintrag.untertext == DrehZeichen.inBearbeitung.wort)
    }

    @Test("Legende für das ⓘ-Pop-up: Reihenfolge des Ablaufs, jedes Zeichen mit eigenem Wort und eigener Bedeutung")
    func legende() {
        let reihe: [DrehZeichen] = [.geplant, .inBearbeitung, .fertig, .online, .verzug]
        #expect(DrehUebersicht.legende == reihe)
        #expect(Set(reihe.map(\.wort)).count == reihe.count)
        #expect(Set(reihe.map(\.bedeutung)).count == reihe.count)
        #expect(reihe.allSatisfy { !$0.bedeutung.isEmpty })
    }
}
