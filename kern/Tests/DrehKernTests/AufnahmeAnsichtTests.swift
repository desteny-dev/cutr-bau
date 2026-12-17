import Foundation
import Testing
@testable import DrehKern

/// Auftrag D5, Punkt 10: die Werte der Aufnahme-Seite. Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert
/// (keine im Kopf gerechneten Zahlen).
@Suite("Aufnahme-Seite: Zustand, Songtext, Knöpfe, Warnungen, Info")
struct AufnahmeAnsichtTests {
    // MARK: Beispiele

    static let saetze = ["Eins", "Zwei", "Drei", "Vier", "Fünf", "Sechs"]

    static func zustand(akku: Int = 80, laedt: Bool = false, speicherGB: Int = 20, minuten: Int = 65, hitze: Hitze = .normal,
                        fehler: String? = nil) -> GeraetZustand {
        GeraetZustand(akkuProzent: akku, laedt: laedt, speicherFreiBytes: speicherGB * 1_000_000_000, reichtMinuten: minuten,
                      hitze: hitze, lage: .hochkant, kameraBereit: true, nimmtAuf: false, fehler: fehler)
    }

    static func steuerung(phase: SteuerungsPhase, satz: Int? = nil, teil: Int? = 2, take: Int? = 3,
                          aufnahme: Bool = false, vonVorn: Bool = false, countdownRestMs: Int? = nil) -> SteuerungsAnsicht {
        SteuerungsAnsicht(
            phase: phase, textModus: .ablesen, teilId: nil, teilNummer: teil, teilZahl: 5, satz: satz, satzZahl: saetze.count,
            zeigt: .text, stelle: nil, takeNummer: take, zeitMs: 83_000, zeitText: DauerText.uhr(ms: 83_000),
            countdownRestMs: countdownRestMs, rueckgaengigRestMs: nil, nachlaufRestMs: nil, aufnahmeLaeuft: aufnahme,
            clipZahl: 1, bilanz: Bilanz(aufgenommenMs: 90_000, takeZahl: 4, teilZahl: 3, teile: []),
            bilanzText: "1:30 aufgenommen · 4 Takes in 3 Teilen", hinweis: nil, durchlauf: 1, bereichText: "",
            vonVornMoeglich: vonVorn)
    }

    static func geraet(_ buchstabe: KameraBuchstabe, regie: Bool = false, stand: KopplungsGeraetStand = .bereit,
                       zustand: GeraetZustand? = nil, bild: LiveBildStand? = nil) -> KopplungsGeraet {
        KopplungsGeraet(
            id: Kennung(), buchstabe: buchstabe, name: buchstabe.rawValue + " nah", geraetName: "iPhone",
            istRegie: regie, stand: stand, zeile: buchstabe.rawValue, zustand: zustand, fehler: zustand?.fehler, bild: bild)
    }

    static func kopplung(_ drehen: SteuerungsAnsicht, _ geraete: [KopplungsGeraet]) -> KopplungsAnsicht {
        KopplungsAnsicht(drehen: drehen, geraete: geraete, hinweis: nil, alleErreichbar: true)
    }

    // MARK: Zustand

    @Test("Jede Phase gehört zu genau einem der drei Zustände: bereit, Countdown und Pause = vor · Aufnahme = während · Rest = nach")
    func zustandJePhase() {
        for phase in SteuerungsPhase.allCases {
            let z = AufnahmeZustand(phase: phase)
            switch phase {
            case .bereit, .countdown, .pause: #expect(z == .vor)
            case .aufnahme: #expect(z == .waehrend)
            case .nachlauf, .fertig, .alleBestaetigen: #expect(z == .nach)
            }
        }
    }

    // MARK: Songtext

    @Test("Songtext in der Mitte: eine Zeile davor blass, die jetzige, zwei danach; Rollen und Nummern stimmen")
    func songtextMitte() {
        let zeilen = AufnahmeAnsicht.zeilen(saetze: Self.saetze, aktuell: 2)
        let davor = AufnahmeAnsicht.zeilenDavor
        let danach = AufnahmeAnsicht.zeilenDanach
        #expect(zeilen.count == davor + 1 + danach)
        #expect(zeilen.map(\.nummer) == [1, 2, 3, 4])
        #expect(zeilen.map(\.text) == ["Zwei", "Drei", "Vier", "Fünf"])
        #expect(zeilen.map(\.rolle) == [.vorher, .jetzt, .danach, .danach])
        #expect(zeilen.filter { $0.rolle == .jetzt }.count == 1)
    }

    @Test("Songtext am Anfang und am Ende: das Fenster wird kleiner, die jetzige Zeile bleibt genau eine")
    func songtextRaender() {
        let anfang = AufnahmeAnsicht.zeilen(saetze: Self.saetze, aktuell: 0)
        #expect(anfang.first?.rolle == .jetzt)
        #expect(anfang.first?.nummer == 0)
        #expect(anfang.count == 1 + AufnahmeAnsicht.zeilenDanach)
        let ende = AufnahmeAnsicht.zeilen(saetze: Self.saetze, aktuell: Self.saetze.count - 1)
        #expect(ende.last?.rolle == .jetzt)
        #expect(ende.last?.nummer == Self.saetze.count - 1)
        #expect(ende.count == AufnahmeAnsicht.zeilenDavor + 1)
    }

    @Test("Songtext ohne gerade Zeile: die ersten Zeilen stehen ruhig da, nie eine als jetzt; ohne Sätze keine Zeilen")
    func songtextOhneStelle() {
        let ohne = AufnahmeAnsicht.zeilen(saetze: Self.saetze, aktuell: nil)
        #expect(ohne.allSatisfy { $0.rolle == .danach })
        #expect(ohne.map(\.nummer) == Array(0..<ohne.count))
        let ausserhalb = AufnahmeAnsicht.zeilen(saetze: Self.saetze, aktuell: Self.saetze.count)
        #expect(ausserhalb.allSatisfy { $0.rolle == .danach })
        #expect(AufnahmeAnsicht.zeilen(saetze: [], aktuell: 0).isEmpty)
        let kurz = AufnahmeAnsicht.zeilen(saetze: ["Nur eine"], aktuell: nil)
        #expect(kurz.count == 1)
    }

    @Test("Songtext wandert mit: je Stelle genau eine jetzige Zeile mit dem Text dieser Stelle")
    func songtextWandert() {
        for stelle in 0..<Self.saetze.count {
            let zeilen = AufnahmeAnsicht.zeilen(saetze: Self.saetze, aktuell: stelle)
            let jetzt = zeilen.filter { $0.rolle == .jetzt }
            #expect(jetzt.count == 1)
            #expect(jetzt.first?.nummer == stelle)
            #expect(jetzt.first?.text == Self.saetze[stelle])
        }
    }

    // MARK: Kopf

    @Test("Kopf: „Teil 2 · Take 3“, ohne Teil nur der Take, ohne Take nur der Teil, ohne beides leer")
    func kopf() {
        #expect(AufnahmeAnsicht.kopfText(teilNummer: 2, takeNummer: 3) == "Teil 2 · Take 3")
        #expect(AufnahmeAnsicht.kopfText(teilNummer: nil, takeNummer: 3) == "Take 3")
        #expect(AufnahmeAnsicht.kopfText(teilNummer: 2, takeNummer: nil) == "Teil 2")
        #expect(AufnahmeAnsicht.kopfText(teilNummer: nil, takeNummer: nil).isEmpty)
    }

    // MARK: Knöpfe

    @Test("Knöpfe: während der Aufnahme Nochmal · Stopp · Weiter, mit „Von vorn“ davor, nur wenn die Steuerung es erlaubt")
    func knoepfeWaehrend() {
        let ohne = AufnahmeAnsicht.knoepfe(phase: .aufnahme, vonVornMoeglich: false)
        #expect(ohne == [.nochmal, .stopp, .weiter])
        let mit = AufnahmeAnsicht.knoepfe(phase: .aufnahme, vonVornMoeglich: true)
        let erwartet: [AufnahmeKnopf] = [.vonVorn] + ohne
        #expect(mit == erwartet)
        // Außerhalb der Aufnahme gibt es „Von vorn“ nie, auch wenn die Steuerung es meldet.
        for phase in SteuerungsPhase.allCases where phase != .aufnahme {
            #expect(!AufnahmeAnsicht.knoepfe(phase: phase, vonVornMoeglich: true).contains(.vonVorn))
        }
    }

    @Test("Knöpfe: vor dem Take Start, im Countdown Stopp, nach dem Take Nochmal (und Weiter im Nachlauf); nie ein leerer Satz")
    func knoepfeVorNach() {
        #expect(AufnahmeAnsicht.knoepfe(phase: .bereit, vonVornMoeglich: false) == [.start])
        #expect(AufnahmeAnsicht.knoepfe(phase: .pause, vonVornMoeglich: false) == [.start])
        #expect(AufnahmeAnsicht.knoepfe(phase: .countdown, vonVornMoeglich: false) == [.stopp])
        #expect(AufnahmeAnsicht.knoepfe(phase: .nachlauf, vonVornMoeglich: false) == [.nochmal, .weiter])
        for phase in SteuerungsPhase.allCases {
            #expect(!AufnahmeAnsicht.knoepfe(phase: phase, vonVornMoeglich: false).isEmpty)
        }
        for knopf in AufnahmeKnopf.allCases { #expect(!knopf.wort.isEmpty) }
    }

    // MARK: Warnungen

    @Test("Warnung nur bei Grund: Akku unter der Grenze der Bereit-Prüfung (und nicht am Netz), Speicher unter der Warn-Grenze, heiß, Fehler")
    func warnungen() {
        #expect(AufnahmeWarnung.pruefen(zustand: Self.zustand(), stand: .bereit).isEmpty)
        let akku = Self.zustand(akku: Bereit.akkuMindestProzent - 1)
        #expect(AufnahmeWarnung.pruefen(zustand: akku, stand: .bereit).map(\.art) == [.akku])
        let amNetz = Self.zustand(akku: Bereit.akkuMindestProzent - 1, laedt: true)
        #expect(AufnahmeWarnung.pruefen(zustand: amNetz, stand: .bereit).isEmpty)
        let grenze = Self.zustand(akku: Bereit.akkuMindestProzent)
        #expect(AufnahmeWarnung.pruefen(zustand: grenze, stand: .bereit).isEmpty)
        let wenig = GeraetZustand(
            akkuProzent: 80, laedt: false, speicherFreiBytes: SteuerungsEinstellungen().speicherWarnBytes - 1, reichtMinuten: 3,
            hitze: .normal, lage: .quer, kameraBereit: true, nimmtAuf: false)
        #expect(AufnahmeWarnung.pruefen(zustand: wenig, stand: .bereit).map(\.art) == [.speicher])
        let heiss = Self.zustand(hitze: .heiss)
        #expect(AufnahmeWarnung.pruefen(zustand: heiss, stand: .nimmtAuf).map(\.art) == [.hitze])
        let warm = Self.zustand(hitze: .warm)
        #expect(AufnahmeWarnung.pruefen(zustand: warm, stand: .nimmtAuf).isEmpty)
        let fehler = Self.zustand(fehler: KameraFehler.speicherVoll.rawValue)
        let ausFehler = AufnahmeWarnung.pruefen(zustand: fehler, stand: .bereit)
        #expect(ausFehler.map(\.art) == [.fehler])
        #expect(ausFehler.first?.satz == AufnahmeSaetze.fehler(KameraFehler.speicherVoll.rawValue))
    }

    @Test("Warnung der Verbindung: nur wenn der Punkt „weg“ ist; ohne Meldung des Geräts bleibt sie die einzige")
    func warnungVerbindung() {
        #expect(AufnahmeWarnung.pruefen(zustand: nil, stand: .weg).map(\.art) == [.verbindung])
        #expect(AufnahmeWarnung.pruefen(zustand: nil, stand: .verbindet).isEmpty)
        #expect(AufnahmeWarnung.pruefen(zustand: nil, stand: .bereit).isEmpty)
        let beides = AufnahmeWarnung.pruefen(zustand: Self.zustand(hitze: .heiss), stand: .weg)
        #expect(beides.map(\.art) == [.verbindung, .hitze])
    }

    @Test("Stand der Kamera: nicht erreichbar zählt als weg, auch wenn sie zuletzt aufnahm")
    func kameraStand() {
        for stand in KopplungsGeraetStand.allCases {
            let punkt = AufnahmeKameraStand(stand)
            switch stand {
            case .verbindet: #expect(punkt == .verbindet)
            case .bereit: #expect(punkt == .bereit)
            case .nimmtAuf: #expect(punkt == .nimmtAuf)
            case .nichtErreichbar, .nichtErreichbarNimmtAuf: #expect(punkt == .weg)
            }
        }
    }

    // MARK: Ganze Ansicht

    @Test("Ansicht während des Takes: Zeit der Steuerung, Kopf, Songtext an der Stelle, vier Knöpfe mit „Von vorn“")
    func ansichtWaehrend() {
        let drehen = Self.steuerung(phase: .aufnahme, satz: 2, aufnahme: true, vonVorn: true)
        let regie = Self.geraet(.d, regie: true, stand: .nimmtAuf, zustand: Self.zustand())
        let ansicht = AufnahmeAnsicht.bauen(kopplung: Self.kopplung(drehen, [regie]), saetze: Self.saetze)
        #expect(ansicht.zustand == .waehrend)
        #expect(ansicht.kopf == AufnahmeAnsicht.kopfText(teilNummer: drehen.teilNummer, takeNummer: drehen.takeNummer))
        #expect(ansicht.zeitText == drehen.zeitText)
        #expect(ansicht.zeilen == AufnahmeAnsicht.zeilen(saetze: Self.saetze, aktuell: 2))
        #expect(ansicht.knoepfe == AufnahmeAnsicht.knoepfe(phase: .aufnahme, vonVornMoeglich: true))
        #expect(!ansicht.hatWarnung)
    }

    @Test("Ansicht vor dem Take: Countdown in ganzen Sekunden aufgerundet; ohne Countdown keine Zeit")
    func ansichtVor() {
        let regie = Self.geraet(.d, regie: true, zustand: Self.zustand())
        let mit = AufnahmeAnsicht.bauen(
            kopplung: Self.kopplung(Self.steuerung(phase: .countdown, countdownRestMs: 2_100), [regie]), saetze: Self.saetze)
        #expect(mit.zustand == .vor)
        let sekunden = Int(mit.zeitText ?? "")
        #expect(sekunden == 3)
        let ohne = AufnahmeAnsicht.bauen(kopplung: Self.kopplung(Self.steuerung(phase: .bereit), [regie]), saetze: Self.saetze)
        #expect(ohne.zeitText == nil)
        #expect(ohne.zeilen.allSatisfy { $0.rolle == .danach })
    }

    @Test("Ansicht nach dem Take: Bilanz der Steuerung, keine Zeit, kein Text")
    func ansichtNach() {
        let drehen = Self.steuerung(phase: .nachlauf)
        let regie = Self.geraet(.d, regie: true, zustand: Self.zustand())
        let ansicht = AufnahmeAnsicht.bauen(kopplung: Self.kopplung(drehen, [regie]), saetze: Self.saetze)
        #expect(ansicht.zustand == .nach)
        #expect(ansicht.zeitText == nil)
        #expect(ansicht.zeilen.isEmpty)
        #expect(ansicht.bilanzText == drehen.bilanzText)
    }

    @Test("Kamera-Punkte: Reihenfolge der Geräte, genau eine gewählt (Wunsch, sonst das Live-Bild, sonst die Regie), Warnung am betroffenen Punkt")
    func kameraPunkte() {
        let drehen = Self.steuerung(phase: .aufnahme, satz: 0, aufnahme: true)
        let regie = Self.geraet(.d, regie: true, stand: .nimmtAuf, zustand: Self.zustand())
        let b = Self.geraet(.b, stand: .nimmtAuf, zustand: Self.zustand(akku: Bereit.akkuMindestProzent - 5))
        let c = Self.geraet(.c, stand: .nichtErreichbarNimmtAuf, zustand: nil)
        let ansicht = AufnahmeAnsicht.bauen(kopplung: Self.kopplung(drehen, [regie, b, c]), saetze: Self.saetze)
        #expect(ansicht.kameras.map(\.buchstabe) == [.d, .b, .c])
        #expect(ansicht.kameras.filter(\.gewaehlt).map(\.buchstabe) == [.d])
        #expect(ansicht.kameras.map(\.hatWarnung) == [false, true, true])
        #expect(ansicht.kameras[1].warnungen.map(\.art) == [.akku])
        #expect(ansicht.kameras[2].warnungen.map(\.art) == [.verbindung])
        #expect(ansicht.hatWarnung)
        let wunsch = AufnahmeAnsicht.bauen(kopplung: Self.kopplung(drehen, [regie, b, c]), saetze: Self.saetze, gewaehlt: .b)
        #expect(wunsch.gewaehlteKamera?.buchstabe == .b)
        #expect(wunsch.kameras.filter(\.gewaehlt).count == 1)
        let unbekannt = AufnahmeAnsicht.bauen(kopplung: Self.kopplung(drehen, [regie, b, c]), saetze: Self.saetze, gewaehlt: .a)
        #expect(unbekannt.gewaehlteKamera?.buchstabe == .d)
    }

    @Test("Info: je Kamera Akku, Speicher als Zeit (wie die Bereit-Prüfung), Hitze und Verbindung; ohne Meldung Striche")
    func info() {
        let drehen = Self.steuerung(phase: .aufnahme, satz: 0, aufnahme: true)
        let z = Self.zustand(akku: 55, laedt: true, minuten: 125, hitze: .warm)
        let regie = Self.geraet(.d, regie: true, stand: .nimmtAuf, zustand: z)
        let b = Self.geraet(.b, stand: .verbindet, zustand: nil)
        let c = Self.geraet(.c, stand: .nichtErreichbar, zustand: nil)
        let ansicht = AufnahmeAnsicht.bauen(kopplung: Self.kopplung(drehen, [regie, b, c]), saetze: Self.saetze)
        #expect(ansicht.info.count == 3)
        let erste = ansicht.info[0]
        #expect(erste.akkuText == "55 % · lädt")
        let speicherErwartet = "reicht " + Bereit.dauerText(minuten: 125)
        #expect(erste.speicherText == speicherErwartet)
        #expect(erste.hitzeText == AufnahmeSaetze.hitzeWort(.warm))
        #expect(erste.verbindungText == AufnahmeSaetze.regie)
        let zweite = ansicht.info[1]
        #expect(zweite.akkuText == AufnahmeSaetze.keinWert)
        #expect(zweite.speicherText == AufnahmeSaetze.keinWert)
        #expect(zweite.hitzeText == AufnahmeSaetze.keinWert)
        #expect(zweite.verbindungText == AufnahmeSaetze.verbindet)
        #expect(ansicht.info[2].verbindungText == AufnahmeSaetze.nichtErreichbar)
        #expect(ansicht.info.map(\.buchstabe) == ansicht.kameras.map(\.buchstabe))
    }

    @Test("Hauptknopf: genau einer je Zustand, immer einer der gezeigten Knöpfe (Start, sonst Stopp, sonst Weiter)")
    func hauptKnopf() {
        let regie = Self.geraet(.d, regie: true, zustand: Self.zustand())
        for phase in SteuerungsPhase.allCases {
            let ansicht = AufnahmeAnsicht.bauen(kopplung: Self.kopplung(Self.steuerung(phase: phase), [regie]), saetze: Self.saetze)
            let haupt = ansicht.hauptKnopf
            #expect(haupt != nil)
            if let haupt { #expect(ansicht.knoepfe.contains(haupt)) }
            switch ansicht.zustand {
            case .vor:
                let erwartet: AufnahmeKnopf = phase == .countdown ? .stopp : .start
                #expect(haupt == erwartet)
            case .waehrend: #expect(haupt == .stopp)
            case .nach: #expect(haupt == .weiter || haupt == .nochmal)
            }
        }
    }

    @Test("Aus einzelnen Werten (ein iPhone allein) kommt dieselbe Ansicht wie aus der Kopplung")
    func ausEinzelnenWerten() {
        let drehen = Self.steuerung(phase: .aufnahme, satz: 1, aufnahme: true)
        let regie = Self.geraet(.d, regie: true, stand: .nimmtAuf, zustand: Self.zustand())
        let ausKopplung = AufnahmeAnsicht.bauen(kopplung: Self.kopplung(drehen, [regie]), saetze: Self.saetze)
        let allein = AufnahmeGeraet(buchstabe: .d, name: regie.name, istRegie: true, stand: .nimmtAuf, zustand: regie.zustand)
        let ausWerten = AufnahmeAnsicht.bauen(
            phase: drehen.phase, teilNummer: drehen.teilNummer, takeNummer: drehen.takeNummer, zeitText: drehen.zeitText,
            countdownRestMs: drehen.countdownRestMs, satz: drehen.satz, saetze: Self.saetze,
            vonVornMoeglich: drehen.vonVornMoeglich, bilanzText: drehen.bilanzText, geraete: [allein])
        #expect(ausWerten == ausKopplung)
    }

    @Test("Vorlese-Satz einer Kamera nennt Buchstabe, Stand und jede Warnung")
    func vorlesen() {
        let punkt = AufnahmeKamera(
            buchstabe: .b, name: "B nah", stand: .nimmtAuf, gewaehlt: false,
            warnungen: [AufnahmeWarnung(art: .akku, satz: AufnahmeSaetze.akkuKnapp)])
        #expect(punkt.vorlesen.contains("B"))
        #expect(punkt.vorlesen.contains(AufnahmeSaetze.standWort(.nimmtAuf)))
        #expect(punkt.vorlesen.contains(AufnahmeSaetze.akkuKnapp))
    }
}
