import Foundation
import Testing
@testable import DrehKern

/// Auftrag E09: Die Auswahl und die Schritte fürs Ändern und der Papierkorb. Erwartet wird, was aus den Eingaben folgt
/// oder was der Kern selbst liefert (Vorher/Nachher), keine im Kopf gerechneten Zahlen.
@Suite("E09: Bearbeiten und Papierkorb")
struct E09BearbeitenTests {
    private let heute = Kalendertag(jahr: 2026, monat: 12, tag: 9)

    private func format() throws -> Format { try Day13.laden().format("D") }
    private func kanal() throws -> Kanal { try Day13.laden().kanal }
    private func video() throws -> Video { try AbgleichHilfe.video() }

    // MARK: Auswahl

    @Test("Sprachen: Deutsch und Englisch; eine fremde Sprache fällt nicht still weg")
    func sprachen() {
        #expect(Bearbeiten.sprachen.map(\.kuerzel) == ["de", "en"])
        #expect(Bearbeiten.sprachName("en") == "Englisch")
        #expect(Bearbeiten.sprachName("fr") == "FR")
        let mitFremder = Bearbeiten.sprachen(aktuell: "fr")
        #expect(mitFremder.count == Bearbeiten.sprachen.count + 1)
        #expect(Bearbeiten.sprachen(aktuell: "de").count == Bearbeiten.sprachen.count)
    }

    @Test("Takt-Text: Einzahl und Mehrzahl")
    func taktText() {
        #expect(Bearbeiten.taktText(TaktZiel(anzahl: 1, zeitraum: .woche)) == "1 Video pro Woche")
        #expect(Bearbeiten.taktText(TaktZiel(anzahl: 2, zeitraum: .woche)) == "2 Videos pro Woche")
        #expect(Bearbeiten.taktText(TaktZiel(anzahl: 3, zeitraum: .monat)) == "3 Videos pro Monat")
    }

    @Test("Länge: Minuten und Millisekunden gehen hin und zurück; eine eigene Länge steht mit in der Auswahl")
    func laenge() {
        for minuten in Bearbeiten.laengenMinuten {
            #expect(Bearbeiten.minuten(ms: Bearbeiten.ms(minuten: minuten)) == minuten)
        }
        #expect(Bearbeiten.minuten(ms: 0) == 0)
        let mitEigener = Bearbeiten.laengenMinuten(aktuell: 7)
        #expect(mitEigener.contains(7))
        #expect(mitEigener == mitEigener.sorted())
        #expect(Bearbeiten.laengenMinuten(aktuell: 5) == Bearbeiten.laengenMinuten)
    }

    @Test("Bildformat: hoch und quer; das Quadrat nur, wenn das Format es schon hat")
    func bildformate() {
        #expect(Bearbeiten.bildformate(aktuell: .quer) == [.hoch, .quer])
        #expect(Bearbeiten.bildformate(aktuell: .quadratisch).contains(.quadratisch))
    }

    // MARK: Termin

    @Test("Termin: ab heute zählen, nie vor heute, und der Text sagt es in Worten")
    func termin() {
        #expect(Bearbeiten.termin(nil, um: 1, heute: heute) == heute.plus(tage: 1))
        #expect(Bearbeiten.termin(nil, um: -1, heute: heute) == heute)
        #expect(Bearbeiten.termin(heute.plus(tage: 3), um: 7, heute: heute) == heute.plus(tage: 10))
        #expect(Bearbeiten.termin(heute.plus(tage: 1), um: -5, heute: heute) == heute)
        #expect(Bearbeiten.terminText(nil, heute: heute) == "Kein Termin")
        #expect(Bearbeiten.terminText(heute, heute: heute) == "Heute")
        #expect(Bearbeiten.terminText(heute.plus(tage: 1), heute: heute) == "Morgen")
    }

    @Test("Termin ‹ und ›: ohne Termin beginnt › heute; ‹ gibt es nur nach heute")
    func terminPfeile() {
        #expect(Bearbeiten.terminSpaeter(nil, heute: heute) == heute)
        #expect(Bearbeiten.terminSpaeter(heute, heute: heute) == heute.plus(tage: 1))
        #expect(!Bearbeiten.kannFrueher(nil, heute: heute))
        #expect(!Bearbeiten.kannFrueher(heute, heute: heute))
        #expect(Bearbeiten.kannFrueher(heute.plus(tage: 1), heute: heute))
        #expect(Bearbeiten.terminFrueher(heute.plus(tage: 1), heute: heute) == heute)
        #expect(Bearbeiten.terminFrueher(heute, heute: heute) == heute)
    }

    // MARK: Schritte

    @Test("Unverändert gespeichert: keine Schritte")
    func nichtsGeaendert() throws {
        let k = try kanal(), f = try format(), v = try video()
        #expect(Bearbeiten.schritte(kanal: k, eingabe: Bearbeiten.eingabe(kanal: k)).isEmpty)
        #expect(Bearbeiten.schritte(format: f, eingabe: Bearbeiten.eingabe(format: f)).isEmpty)
        #expect(Bearbeiten.schritte(video: v, eingabe: Bearbeiten.eingabe(video: v, vorgabe: .ablesen), vorgabe: .ablesen).isEmpty)
    }

    @Test("Kanal: nur Name und Sprache, der Name getrimmt")
    func kanalSchritte() throws {
        let k = try kanal()
        var e = Bearbeiten.eingabe(kanal: k)
        e.name = "  Neuer Name \n"
        e.sprache = k.spracheVideos == "de" ? "en" : "de"
        let schritte = Bearbeiten.schritte(kanal: k, eingabe: e)
        #expect(schritte.count == 2)
        #expect(schritte.first?.aenderung == .kanalAendern(kanal: k.id, feld: .name("Neuer Name")))
        #expect(schritte.last?.aenderung == .kanalAendern(kanal: k.id, feld: .spracheVideos(e.sprache)))
    }

    @Test("Format: Takt von 3 auf 2 gibt genau einen Schritt, und der Takt ist danach 2")
    func formatTakt() throws {
        let f = try format()
        var e = Bearbeiten.eingabe(format: f)
        e.takt = TaktZiel(anzahl: 2, zeitraum: f.taktZiel.zeitraum)
        let schritte = Bearbeiten.schritte(format: f, eingabe: e)
        #expect(schritte.count == 1)
        guard case .neu(let neu) = schritte.first?.anwenden(auf: .format(f)) else {
            Issue.record("Der Schritt ließ sich nicht anwenden.")
            return
        }
        #expect(neu.format?.taktZiel == e.takt)
        #expect(neu.format?.vorlage == f.vorlage)
    }

    @Test("Beispiel aus dem Auftrag: Takt 3 → 2 pro Woche ändert die Zeile der Ringe sofort auf „x von 2“, erledigt bleibt")
    func taktRingeSofort() throws {
        let tag = try Day13.laden()
        let f = tag.format("D")
        var e = Bearbeiten.eingabe(format: f)
        e.takt = TaktZiel(anzahl: 2, zeitraum: .woche)
        guard case .neu(let neu) = Bearbeiten.schritte(format: f, eingabe: e).first?.anwenden(auf: .format(f)),
              let geaendert = neu.format
        else {
            Issue.record("Der Schritt ließ sich nicht anwenden.")
            return
        }
        func zeile(_ formate: [Format]) -> TaktZeile? {
            Takt.zeilen(
                kanal: tag.kanal, formate: formate, videos: tag.alleVideos, jetzt: Day13.jetzt, zeitzone: Day13.wien
            ).first { $0.formatId == f.id }
        }
        let vorher = zeile(tag.formate)
        var formate = tag.formate
        if let stelle = formate.firstIndex(where: { $0.id == f.id }) { formate[stelle] = geaendert }
        let nachher = zeile(formate)
        #expect(vorher?.ziel == f.taktZiel.anzahl)
        #expect(nachher?.ziel == e.takt.anzahl)
        #expect(nachher?.erledigt == vorher?.erledigt)
        #expect(nachher?.zeitraum == .woche)
    }

    @Test("Format: Länge und Hoch/Quer ergeben eine Vorlage; bleibt die Minuten-Zahl, bleibt die genaue Länge")
    func formatVorlage() throws {
        var f = try format()
        f.vorlage = Vorlage(bildformat: .quer, zielLaengeMs: 330_000)
        var e = Bearbeiten.eingabe(format: f)
        e.bildformat = .hoch
        let nurForm = Bearbeiten.schritte(format: f, eingabe: e)
        #expect(nurForm.count == 1)
        #expect(nurForm.first?.aenderung == .formatAendern(format: f.id, feld: .vorlage(Vorlage(bildformat: .hoch, zielLaengeMs: 330_000))))
        e.laengeMinuten = 10
        let beides = Bearbeiten.schritte(format: f, eingabe: e)
        #expect(beides.first?.aenderung == .formatAendern(format: f.id, feld: .vorlage(Vorlage(bildformat: .hoch, zielLaengeMs: 600_000))))
    }

    @Test("Video: Name, Termin und Sprech-Art; die Sprech-Art nur, wenn sie von der wirksamen abweicht")
    func videoSchritte() throws {
        var v = try video()
        v.drehText = nil
        var e = Bearbeiten.eingabe(video: v, vorgabe: .ablesen)
        #expect(e.sprechArt == .ablesen)
        e.titel = " Anderer Titel "
        e.termin = heute.plus(tage: 2)
        let ohneArt = Bearbeiten.schritte(video: v, eingabe: e, vorgabe: .ablesen)
        let erwartet = v.termin == e.termin ? 1 : 2
        #expect(ohneArt.count == erwartet)
        e.sprechArt = .frei
        let mitArt = Bearbeiten.schritte(video: v, eingabe: e, vorgabe: .ablesen)
        #expect(mitArt.last?.aenderung == .videoAendern(video: v.id, feld: .drehText(.frei)))
        #expect(mitArt.count == ohneArt.count + 1)
    }

    // MARK: Prüfen

    @Test("Leerer Name: der Satz kommt vom Kern; gültige Eingaben haben keine Sätze")
    func saetze() throws {
        let k = try kanal(), f = try format(), v = try video()
        var ek = Bearbeiten.eingabe(kanal: k)
        ek.name = "   "
        #expect(!Bearbeiten.saetze(kanal: k, eingabe: ek).isEmpty)
        var ef = Bearbeiten.eingabe(format: f)
        ef.name = ""
        #expect(!Bearbeiten.saetze(format: f, eingabe: ef).isEmpty)
        #expect(Bearbeiten.saetze(format: f, eingabe: Bearbeiten.eingabe(format: f)).isEmpty)
        var ev = Bearbeiten.eingabe(video: v, vorgabe: .ablesen)
        ev.titel = ""
        #expect(!Bearbeiten.saetze(video: v, eingabe: ev, vorgabe: .ablesen).isEmpty)
    }

    // MARK: Papierkorb

    @Test("Papierkorb: hinein und zurück; das Video liegt dann im Papierkorb und ist wieder da")
    func papierkorb() throws {
        let v = try video()
        guard case .neu(let drin) = PapierkorbText.hineinlegen(v, am: Day13.jetzt).anwenden(auf: .video(v)) else {
            Issue.record("In den Papierkorb ging nicht.")
            return
        }
        #expect(drin.video?.geloeschtAm == Day13.jetzt)
        guard case .neu(let wieder) = PapierkorbText.holen(v).anwenden(auf: drin) else {
            Issue.record("Zurückholen ging nicht.")
            return
        }
        #expect(wieder.video?.geloeschtAm == nil)
        #expect(wieder.video?.titel == v.titel)
    }

    @Test("Papierkorb-Liste: nur Videos dieses Kanals im Papierkorb, zuletzt hineingelegte zuerst")
    func papierkorbListe() throws {
        let tage = try Day13.laden().alleVideos
        var a = tage[0], b = tage[1]
        a.geloeschtAm = Day13.jetzt
        b.geloeschtAm = Zeitpunkt(millisekunden: Day13.jetzt.millisekunden + 1000)
        var alle: [Video] = [a, b]
        alle.append(contentsOf: tage.dropFirst(2))
        let liste = PapierkorbText.videos(alle, kanalId: a.kanalId)
        #expect(liste.first?.id == b.id)
        #expect(liste.allSatisfy { $0.geloeschtAm != nil })
        #expect(PapierkorbText.videos([a], kanalId: nil).isEmpty)
    }

    @Test("Papierkorb-Wörter: seit heute, gestern, vor Tagen")
    func papierkorbWorte() {
        let tag = Kalendertag(zeitpunkt: Day13.jetzt, zeitzone: Takt.standardZeitzone)
        #expect(PapierkorbText.seit(Day13.jetzt, heute: tag) == "seit heute")
        #expect(PapierkorbText.seit(Day13.jetzt, heute: tag.plus(tage: 1)) == "seit gestern")
        #expect(PapierkorbText.seit(Day13.jetzt, heute: tag.plus(tage: 4)) == "seit 4 Tagen")
        #expect(PapierkorbText.hineingelegt("Titel").contains("Papierkorb"))
        #expect(PapierkorbText.anzahlText(1) == "1 Video")
        #expect(PapierkorbText.anzahlText(3) == "3 Videos")
    }
}
