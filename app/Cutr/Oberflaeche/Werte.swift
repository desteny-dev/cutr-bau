import SwiftUI
import UIKit
import DrehKern

// Alle Farben, Schriften, Abstände, Radien und Maße der App aus `design/VORGABE.md` (Version 8, Auftrag D8).
// Nirgends sonst im Code steht eine Farbe oder eine Schriftgröße (Auftrag 14).
// Hell und dunkel: Jede Farbe ist eine System-Farbe oder hat einen Wert je Modus; Drehen ist immer dunkel (`Werte.drehModus`).

// MARK: - Farben

/// Farben der Oberfläche (ohne die Format-Farben, die sind eine eigene Reihe unten).
enum Farbe: String, CaseIterable, Sendable {
    /// Hintergrund (System, gruppiert): dunkel ≈ #000000, hell ≈ #F2F2F7.
    case hintergrund
    /// Karten (System, gruppiert, zweite Ebene): dunkel ≈ #1C1C1E, hell ≈ #FFFFFF.
    case karte
    /// Karte auf einer Karte (System, gruppiert, dritte Ebene; Kamera-Blatt): dunkel ≈ #2C2C2E, hell ≈ #F2F2F7.
    case karteInnen
    /// Text (System label).
    case text
    /// Nebentext. Dunkel: System secondaryLabel. Hell: dieselbe Farbe (#3C3C43) mit 80 % statt 60 % Deckung,
    /// weil 60 % auf Weiß nur 3,4 : 1 ergibt (Regel: mindestens 4,5 : 1). Steht im Bericht unter „Fehlt in der Vorgabe“.
    case nebentext
    /// Trennlinien (System separator).
    case trennlinie
    /// Akzent: dunkel Weiß, hell Schwarz. Nur für gewählten Tab, gewählten Filter, Hauptknopf, Verweise, erreichte Ziele, aktiven Teil.
    case akzent
    /// Text auf dem Akzent: dunkel Schwarz, hell Weiß.
    case aufAkzent
    /// Haarlinie um jede Karte: dunkel Weiß 10 %, hell Schwarz 6 %.
    case kartenKante
    /// Ruhige Füllung im Inhalt (System-Füllung 3): Rinne von Balken und Schalter, Chip, Neben-Knopf.
    case fuellung
    /// Daumen des Schalters: dunkel System-Grau 2, hell Weiß.
    case daumen
    /// Säulen außer „heute“ (System-Grau).
    case balken
    /// Fläche des gewählten Tabs auf dem Glas der Leiste unten (System-Füllung).
    case auswahl
    /// System-Rot: nur Aufnahme läuft, Take-Band, Heute-Linie, Fehler.
    case rot
    /// Das Orange der Farbreihe (`StandFarbe.dran`): „gerade dran“ und Warnungen (Warnungen tragen immer ein „!“).
    case orange
    /// Fläche eines Vorschaubilds, solange es kein Bild gibt (System-Grau 3).
    case vorschau
    /// Figur im Vorschaubild-Ersatz (System-Grau).
    case vorschauFigur

    var ui: UIColor {
        switch self {
        case .hintergrund: return .systemGroupedBackground
        case .karte: return .secondarySystemGroupedBackground
        case .karteInnen: return .tertiarySystemGroupedBackground
        case .text: return .label
        case .nebentext:
            return UIColor { merkmale in
                if merkmale.userInterfaceStyle == .dark {
                    return UIColor.secondaryLabel.resolvedColor(with: merkmale)
                }
                return UIColor(red: 60 / 255, green: 60 / 255, blue: 67 / 255, alpha: 0.8)
            }
        case .trennlinie: return .separator
        case .akzent:
            return UIColor { $0.userInterfaceStyle == .dark ? .white : .black }
        case .aufAkzent:
            return UIColor { $0.userInterfaceStyle == .dark ? .black : .white }
        case .kartenKante:
            return UIColor { merkmale in
                merkmale.userInterfaceStyle == .dark
                    ? UIColor(white: 1, alpha: 0.10)
                    : UIColor(white: 0, alpha: 0.06)
            }
        case .fuellung: return .tertiarySystemFill
        case .daumen:
            return UIColor { merkmale in
                merkmale.userInterfaceStyle == .dark
                    ? UIColor.systemGray2.resolvedColor(with: merkmale)
                    : UIColor.white
            }
        case .balken: return .systemGray
        case .auswahl: return .systemFill
        case .rot: return .systemRed
        case .orange: return StandFarbe.dran.ui
        case .vorschau: return .systemGray3
        case .vorschauFigur: return .systemGray
        }
    }

    var wert: Color { Color(uiColor: ui) }
}

/// Format-Farben (Reihe aus dem Kern `FormatFarbe`, Version 6): sieben ruhige, gedämpfte Töne, die zum grauen Look passen
/// und sich auf einen Blick unterscheiden (Violett, Pink, Blau, Türkis, Oliv, Sand, Grau). Nie als Akzent.
/// Grün gehört allein dem Stand „erledigt“ (`StandFarbe.erledigt`): Der Kern-Fall `.gruen` bleibt (alte Daten, Kern-Tests),
/// zeigt sich aber als Oliv und wird beim Anlegen eines Formats nicht mehr angeboten.
/// Jede Farbe hat zwei Töne: hell (tief, damit sie auf Weiß lesbar ist) und dunkel (hell, damit sie auf Schwarz lesbar ist).
/// Die Folge-Plakette trägt die Farbe ihres Formats: Schrift in der Farbe, Grund dieselbe Farbe sehr blass.
extension FormatFarbe {
    var name: String {
        switch self {
        case .violett: return "Violett"
        case .pink: return "Pink"
        case .blau: return "Blau"
        case .tuerkis: return "Türkis"
        case .gruen: return "Oliv"
        case .sand: return "Sand"
        case .grau: return "Grau"
        }
    }

    /// Ton im hellen Modus (R, G, B).
    private var hellTon: (Int, Int, Int) {
        switch self {
        case .violett: return (0x5B, 0x3F, 0xD6)
        case .pink: return (0xA6, 0x24, 0x64)
        case .blau: return (0x1C, 0x59, 0xB0)
        case .tuerkis: return (0x07, 0x65, 0x5F)
        case .gruen: return (0x55, 0x66, 0x1A)
        case .sand: return (0x6B, 0x5A, 0x36)
        case .grau: return (0x59, 0x59, 0x5C)
        }
    }

    /// Ton im dunklen Modus (R, G, B).
    private var dunkelTon: (Int, Int, Int) {
        switch self {
        case .violett: return (0xA1, 0x8C, 0xFF)
        case .pink: return (0xFF, 0x7D, 0xB8)
        case .blau: return (0x6A, 0xAA, 0xFF)
        case .tuerkis: return (0x4F, 0xD1, 0xC5)
        case .gruen: return (0xB4, 0xC6, 0x5C)
        case .sand: return (0xD8, 0xC4, 0x94)
        case .grau: return (0xA1, 0xA1, 0xA6)
        }
    }

    /// Die Farbe, je nach Modus.
    var ui: UIColor {
        let hell = hellTon
        let dunkel = dunkelTon
        return UIColor { merkmale in
            let ton = merkmale.userInterfaceStyle == .dark ? dunkel : hell
            return rgb(ton.0, ton.1, ton.2)
        }
    }

    var wert: Color { Color(uiColor: ui) }

    /// So viel von der Farbe steht im blassen Grund (Plakette, Kachel-Bild).
    static let flaechenAnteil: CGFloat = 0.16

    /// Die Farbe sehr blass, durchscheinend (Grund der Plakette).
    var flaeche: Color { Color(uiColor: ui.withAlphaComponent(Self.flaechenAnteil)) }

    /// Die blasse Farbe auf einem Grund fest gemischt (für die Kontrast-Prüfung der Plakette).
    func flaeche(auf grund: UIColor) -> UIColor {
        let farbe = ui
        return UIColor { merkmale in
            let vorn = farbe.resolvedColor(with: merkmale)
            let hinten = grund.resolvedColor(with: merkmale)
            var vr: CGFloat = 0, vg: CGFloat = 0, vb: CGFloat = 0, va: CGFloat = 0
            var hr: CGFloat = 0, hg: CGFloat = 0, hb: CGFloat = 0, ha: CGFloat = 0
            vorn.getRed(&vr, green: &vg, blue: &vb, alpha: &va)
            hinten.getRed(&hr, green: &hg, blue: &hb, alpha: &ha)
            let a = FormatFarbe.flaechenAnteil
            return UIColor(red: vr * a + hr * (1 - a), green: vg * a + hg * (1 - a), blue: vb * a + hb * (1 - a), alpha: 1)
        }
    }
}

private func rgb(_ r: Int, _ g: Int, _ b: Int) -> UIColor {
    UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
}

/// Die Farben des Stands (Auftrag D9): dunkel, edel, gedämpft – kein leuchtendes Blau, kein Spielzeug-Grün.
/// geplant/offen = Grau (Ring), in Bearbeitung = Orange (Ring), fertig = Grün (Ring), online/erledigt = Grün (gefüllter Punkt),
/// Verzug = Rot (gefüllter Punkt, nur wenn noch nicht begonnen; die Regel steht im Kern). Das Blau „fertig“ aus v8 ist weg:
/// fertig und online teilen das Grün und unterscheiden sich in der Form (Ring / Punkt).
/// Hell und dunkel, mindestens 4,5 : 1 (`werkzeug/kontrast.mjs`).
/// Zusammen mit den Format-Farben ist das die eine feste Farbreihe der App; die Töne stehen nur hier und sind leicht zu tauschen.
/// Feste Farben für Video, Clip und Sound gibt es nicht (Begründung: VORGABE §4).
enum StandFarbe: String, CaseIterable, Sendable {
    case erledigt
    case dran
    case offen
    case verzug

    var name: String {
        switch self {
        case .erledigt: return "Grün"
        case .dran: return "Orange"
        case .offen: return "Grau"
        case .verzug: return "Rot"
        }
    }

    /// Ton im hellen Modus (R, G, B).
    private var hellTon: (Int, Int, Int) {
        switch self {
        case .erledigt: return (0x2E, 0x62, 0x44)
        case .dran: return (0x8A, 0x4F, 0x16)
        case .offen: return (0x5C, 0x5C, 0x61)
        case .verzug: return (0xA3, 0x32, 0x32)
        }
    }

    /// Ton im dunklen Modus (R, G, B).
    private var dunkelTon: (Int, Int, Int) {
        switch self {
        case .erledigt: return (0x86, 0xB5, 0x98)
        case .dran: return (0xDD, 0xA0, 0x68)
        case .offen: return (0x9A, 0x9A, 0xA0)
        case .verzug: return (0xE0, 0x82, 0x7B)
        }
    }

    var ui: UIColor {
        let hell = hellTon
        let dunkel = dunkelTon
        return UIColor { merkmale in
            let ton = merkmale.userInterfaceStyle == .dark ? dunkel : hell
            return rgb(ton.0, ton.1, ton.2)
        }
    }

    var wert: Color { Color(uiColor: ui) }

    /// Die Farbe sehr blass (Grund hinter dem Zeichen).
    var flaeche: Color { Color(uiColor: ui.withAlphaComponent(FormatFarbe.flaechenAnteil)) }

    /// Die blasse Farbe auf einem Grund fest gemischt (für die Kontrast-Prüfung).
    func flaeche(auf grund: UIColor) -> UIColor {
        let farbe = ui
        return UIColor { merkmale in
            let vorn = farbe.resolvedColor(with: merkmale)
            let hinten = grund.resolvedColor(with: merkmale)
            var vr: CGFloat = 0, vg: CGFloat = 0, vb: CGFloat = 0, va: CGFloat = 0
            var hr: CGFloat = 0, hg: CGFloat = 0, hb: CGFloat = 0, ha: CGFloat = 0
            vorn.getRed(&vr, green: &vg, blue: &vb, alpha: &va)
            hinten.getRed(&hr, green: &hg, blue: &hb, alpha: &ha)
            let a = FormatFarbe.flaechenAnteil
            return UIColor(red: vr * a + hr * (1 - a), green: vg * a + hg * (1 - a), blue: vb * a + hb * (1 - a), alpha: 1)
        }
    }
}

/// Auftrag DN: Grün und Orange des Dreh-Modus, genau wie in den Soll-Bildern (`plan/soll_dreh`, dort nur dunkel). Auf Schwarz und auf den
/// Farben der Kapitel wirkt das gedämpfte Paar aus `StandFarbe` blass; Haken und Punkte sind hier klein und müssen sofort zu sehen sein.
/// Hell gelten die Töne aus VORGABE, Version 6.
enum DrehFarbe: String, CaseIterable, Sendable {
    /// Gedreht, bereit: der Haken.
    case gruen
    /// Angefangen, neu, Hinweis: der Punkt.
    case orange

    var ui: UIColor {
        UIColor { merkmale in
            let dunkel = merkmale.userInterfaceStyle == .dark
            switch self {
            case .gruen: return dunkel ? rgb(0x6F, 0xD0, 0x8A) : rgb(0x17, 0x66, 0x30)
            case .orange: return dunkel ? rgb(0xFF, 0xA2, 0x4D) : rgb(0x92, 0x45, 0x00)
            }
        }
    }

    var wert: Color { Color(uiColor: ui) }
}

// MARK: - Schrift

/// Schriften: System-Schrift (SF Pro) mit Dynamic Type; Zahlen mit gleich breiten Ziffern.
/// `groesse` ist die Größe bei der Standard-Einstellung des iPhones; der Test prüft sie gegen das System.
enum Schrift: CaseIterable, Sendable {
    /// Großer Titel 34 fett.
    case grosserTitel
    /// Die eine wichtigste Zahl einer Karte, 28 fett.
    case zahlGross
    /// Überschrift eines Bereichs oder Blatts, 22 fett.
    case abschnitt
    /// Zahlen nebeneinander (Follower, Kennzahlen), 22 fett.
    case zahl
    /// Zeilen-Titel 17 halbfett.
    case zeilenTitel
    /// Fließtext 17.
    case text
    /// Eingaben 16.
    case eingabe
    /// Knöpfe 17 halbfett.
    case knopf
    /// Filter-Chips 15 halbfett (fehlt in der Vorgabe; nächstliegend: System „Unterüberschrift“, wie die Referenz-Bilder).
    case chip
    /// Nebentext 13.
    case nebentext
    /// Beschriftung in Leiste und Schalter 13 halbfett.
    case beschriftung
    /// Symbole in der Leiste unten, 20.
    case symbol
    /// Das ＋ im runden Knopf, 22.
    case plus
    /// Folge-Plakette 11 fett: einzige Ausnahme unter 13 pt, immer auf der ruhigen Füllung.
    case plakette

    var stil: UIFont.TextStyle {
        switch self {
        case .grosserTitel: return .largeTitle
        case .zahlGross: return .title1
        case .abschnitt, .zahl: return .title2
        case .zeilenTitel, .text, .knopf: return .body
        case .eingabe: return .callout
        case .chip: return .subheadline
        case .nebentext, .beschriftung: return .footnote
        case .symbol: return .title3
        case .plus: return .title2
        case .plakette: return .caption2
        }
    }

    var gewicht: Font.Weight {
        switch self {
        case .grosserTitel, .zahlGross, .abschnitt, .zahl, .plakette: return .bold
        case .zeilenTitel, .knopf, .chip, .beschriftung, .plus: return .semibold
        case .symbol: return .medium
        case .text, .eingabe, .nebentext: return .regular
        }
    }

    /// Größe in Punkten bei Standard-Einstellung (wächst mit der Schrift-Einstellung des iPhones).
    var groesse: CGFloat {
        switch self {
        case .grosserTitel: return 34
        case .zahlGross: return 28
        case .abschnitt, .zahl: return 22
        case .symbol: return 20
        case .zeilenTitel, .text, .knopf: return 17
        case .eingabe: return 16
        case .chip: return 15
        case .nebentext, .beschriftung: return 13
        case .plus: return 22
        case .plakette: return 11
        }
    }

    /// Darf unter 13 pt liegen (nur die Plakette, laut Vorgabe).
    var ausnahmeUnter13: Bool { self == .plakette }

    var font: Font {
        Font.system(Self.swiftUIStil(stil), design: .default, weight: gewicht).monospacedDigit()
    }

    private static func swiftUIStil(_ stil: UIFont.TextStyle) -> Font.TextStyle {
        switch stil {
        case .largeTitle: return .largeTitle
        case .title1: return .title
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .subheadline: return .subheadline
        case .callout: return .callout
        case .footnote: return .footnote
        case .caption1: return .caption
        case .caption2: return .caption2
        default: return .body
        }
    }
}

// MARK: - Schrift der Dreh-Seite

extension Schrift {
    /// Auftrag DR: Auf der Dreh-Seite rechnet der Kern jede Größe (Soll-Bild mal Schrift-Einstellung des iPhones, `DrehAufteilung`),
    /// damit Zeilen und Schrift zusammen wachsen und nichts überlappt. Darum hier die nackte Größe, ohne Dynamic Type obendrauf.
    static func dreh(_ groesse: Double, _ gewicht: Font.Weight = .regular) -> Font {
        .system(size: CGFloat(groesse), weight: gewicht)
    }

    /// Dieselbe Schrift für Ebenen, die ihre Wörter als fertiges Bild zeigen (`TimelineBrett`).
    static func drehUI(_ groesse: Double, _ gewicht: UIFont.Weight = .regular) -> UIFont {
        .systemFont(ofSize: CGFloat(groesse), weight: gewicht)
    }
}

// MARK: - Farben im Kamerabild

/// Auftrag KB: Farben, die über dem Kamerabild liegen. Sie sind in jedem Modus gleich, weil darunter ein Bild liegt.
enum BildFarbe: Sendable {
    /// Gewählter Zoom, Fokus-Rahmen, Wasserwaage „gerade“, Belichtungs-Wert (Soll-Bild 1 und 4: #FFD60A).
    case gewaehlt
    /// Wasserwaage, solange es schief steht.
    case linie
    /// Scharfe Kanten.
    case schaerfe
    /// Streifen auf zu hellen Stellen: dunkel, weil sie immer auf fast Weiß liegen.
    case zuHell
    /// Der Kreis unter der gewählten Zahl in der Zoom-Kapsel.
    case zoomGrund

    /// Die eine Stelle mit den Zahlen.
    var hilfe: BildHilfenFarbe {
        switch self {
        case .gewaehlt: return BildHilfenFarbe(rot: 255, gruen: 214, blau: 10)
        case .linie: return BildHilfenFarbe(rot: 255, gruen: 255, blau: 255)
        case .schaerfe: return BildHilfenFarbe(rot: 48, gruen: 255, blau: 96)
        case .zuHell: return BildHilfenFarbe(rot: 20, gruen: 20, blau: 24, deckung: 0.85)
        case .zoomGrund: return BildHilfenFarbe(rot: 130, gruen: 130, blau: 138, deckung: 0.75)
        }
    }

    var ui: UIColor {
        let f = hilfe
        return UIColor(red: CGFloat(f.rot) / 255, green: CGFloat(f.gruen) / 255, blue: CGFloat(f.blau) / 255, alpha: CGFloat(f.deckung))
    }

    var wert: Color { Color(uiColor: ui) }
}

// MARK: - Abstände, Radien, Maße

enum Abstand {
    static let winzig: CGFloat = 2
    static let klein: CGFloat = 4
    static let mittel: CGFloat = 8
    /// Zwischen zwei Karten, Überschrift zur Karte.
    static let normal: CGFloat = 12
    /// Innenrand einer Karte.
    static let rand: CGFloat = 16
    /// Rand der Seite links und rechts.
    static let seite: CGFloat = 20
    static let gross: CGFloat = 24
    /// Zwischen zwei Bereichen einer Seite.
    static let bereich: CGFloat = 32
    /// Der eine Abstand zwischen Boxen (D12, VORGABE v12 §0.3): zwischen zwei Boxen, Box ↔ Knopf, Knopf ↔ Tab-Leiste, Kopf ↔
    /// erste Box. Überall gleich, wie im Dashboard; `werkzeug/vor_push.mjs` prüft, dass Seiten keinen eigenen erfinden.
    static let box: CGFloat = 16
}

enum Radius {
    /// Karten mit Listen.
    static let karte: CGFloat = 26
    /// Vorschaubilder und Stand-Füllung.
    static let vorschau: CGFloat = 7
    /// Titelbilder der Kacheln und des Rasters.
    static let kachelBild: CGFloat = 12
    /// Folge-Plakette.
    static let plakette: CGFloat = 6
    /// Kanal-Pille im Kopf (geschlossen eine Kapsel von 44 pt Höhe, offen eine Karte mit denselben Ecken).
    static let pille: CGFloat = 22
    /// Säulen (oben abgerundet) und Stücke des Takt-Balkens.
    static let saeule: CGFloat = 5
    /// Untere Ecken einer Säule.
    static let saeuleFuss: CGFloat = 1.5
    static let taktBalken: CGFloat = 3

    /// Ein Bild, das mit `einzug` Abstand in einer Karte liegt, rundet parallel zur Karte (D12, Rückmeldung 20.12.: „Video-Box
    /// oben und unten gleiche Rundung“): Karten-Radius minus Einzug, nie kleiner als ein Vorschaubild. So laufen Bild- und
    /// Kartenecke gleichmäßig nebeneinander, und die Kachel wirkt oben (Bild) und unten (Karte) gleich rund.
    static func innen(einzug: CGFloat) -> CGFloat {
        max(karte - einzug, vorschau)
    }
}

/// Apple-Rundung (R13): überall die kontinuierliche Kurve („Squircle“) – die einzige Stelle, an der ein abgerundetes Rechteck entsteht.
/// Kreise und Kapseln bleiben, was sie sind. `vor_push` meldet jedes `RoundedRectangle`, `UnevenRoundedRectangle`, `.cornerRadius` und
/// `.rect(cornerRadius:)` außerhalb dieser Datei.
enum Rundung {
    static func rund(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }

    static func ungleich(
        obenLinks: CGFloat = 0, untenLinks: CGFloat = 0, untenRechts: CGFloat = 0, obenRechts: CGFloat = 0
    ) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: obenLinks, bottomLeadingRadius: untenLinks,
            bottomTrailingRadius: untenRechts, topTrailingRadius: obenRechts,
            style: .continuous)
    }
}

enum Mass {
    /// Kleinste Tippfläche (44 × 44 pt).
    static let tippMin: CGFloat = 44
    /// Kanal-Wahl im Kopf: So breit darf der Name des Kanals höchstens sein, danach wird er abgeschnitten.
    static let kanalNameBreite: CGFloat = 150
    /// Zeilen in Karten: mindestens 52 pt hoch.
    static let zeileMin: CGFloat = 52
    /// Trennlinie 0,5 pt, eingerückt.
    static let trennlinie: CGFloat = 0.5
    static let trennlinieEinzug: CGFloat = 16
    /// Knöpfe (Kapseln).
    static let knopfHoehe: CGFloat = 50
    /// Sichtbare Höhe eines Filter-Chips (Tippfläche bleibt 44).
    static let chipHoehe: CGFloat = 36
    /// Höhe der Kapsel mit den Tabs unten.
    static let leisteKapsel: CGFloat = 64
    /// So breit ist die Kapsel mit den Tabs höchstens (mittig, vier gleich breite Plätze).
    static let leisteBreite: CGFloat = 372
    /// So viel Platz braucht der Kopf (Kanal-Pille und Konto) unter dem Statusbereich: Inhalt beginnt darunter.
    static let kopfPlatz: CGFloat = 56
    /// So breit ist die Kanal-Pille, wenn sie offen ist (mindestens).
    static let pilleOffenBreite: CGFloat = 240
    /// Das ＋ neben einer Überschrift (sichtbar 36, Tippfläche 44).
    static let plusKnopf: CGFloat = 36
    /// Innenrand der Folge-Plakette.
    static let plaketteRandWaagrecht: CGFloat = 5
    static let plaketteRandSenkrecht: CGFloat = 1
    /// Bild des Formats in der Zeile des Takts (Breite; die Höhe folgt dem 16:9).
    static let taktBild: CGFloat = 56
    /// Takt-Balken: Höhe eines Stücks.
    static let taktBalken: CGFloat = 6
    /// Säulen: Höhe der höchsten Säule und kleinste sichtbare Höhe.
    static let saeulenHoehe: CGFloat = 96
    static let saeuleMin: CGFloat = 4
    /// Haarlinie um jede Karte.
    static let haarlinie: CGFloat = 0.5
    /// Eingang (leere Stelle zum Antippen): Mindesthöhe.
    static let eingangHoehe: CGFloat = 72
    /// Innenrand der Marke.
    static let markeRandWaagrecht: CGFloat = 8
    static let markeRandSenkrecht: CGFloat = 2
    /// Sichtbare Höhe des Schalters im Inhalt (Tippfläche bleibt 44).
    static let schalterHoehe: CGFloat = 36
    /// Luft unter dem letzten Inhalt einer Seite. Den Platz für die Leiste unten gibt das Gerüst dazu
    /// (`Geruest`: gemessene Höhe der Leiste), damit die letzte Zeile über der Leiste erreichbar ist.
    static let platzUnten: CGFloat = Abstand.box
    /// Höhe der Leiste unten bei normaler Schrift (Kreis + Rand darunter); das Gerüst misst die echte Höhe nach.
    static let leisteHoehe: CGFloat = leisteKapsel + Abstand.klein
    /// Weicher Rand oben und unten: So weit über der Leiste (bzw. unter dem Kopf) wird der Inhalt unscharf und blasser.
    static let randAuslauf: CGFloat = Abstand.box
    /// Fester Platz für das Vorschaubild in jeder Zeile (der Text beginnt überall an derselben Stelle).
    static let bildPlatz = CGSize(width: 56, height: 40)
    /// Zeichen auf dem Vorschaubild (Pfeil, Uhr, Schere): ein voller Kreis, im Hoch- und Querformat gleich groß.
    static let stempel: CGFloat = 26
    /// Der Rahmen um den Kreis in der Farbe der Karte: Er löst den Kreis vom Bild.
    static let stempelRahmen: CGFloat = 2
    /// Rahmen um das gewählte Format in der Auswahl im Tab Dreh.
    static let auswahlRahmen: CGFloat = 2
    /// Größe des Symbols im Kreis (Punkte).
    static let stempelSymbol: CGFloat = 12
    /// Unschärfe der fertigen, noch nicht gepostete Vorschaubilder.
    static let unscharf: CGFloat = 2.5
    /// Plattform-Zeichen: normal (Filter, Vergleich) und klein (in Zeilen).
    static let plattformZeichen: CGFloat = 22
    static let plattformKlein: CGFloat = 16
    /// Zeichen und Höhe der Kachel in der Plattform-Wahl beim Anlegen eines Kanals.
    static let plattformKachelZeichen: CGFloat = 28
    static let plattformKachelHoehe: CGFloat = 76
    /// Säulen: Platz über der höchsten Säule für den Wert.
    static let saeulenWertPlatz: CGFloat = 24
    /// Balken im Vergleich der Plattformen.
    static let vergleichBalken: CGFloat = 8
    /// Format-Kachel im Raster: Höhe des Bilds oben.
    static let kachelBild: CGFloat = 88
    /// Der Punkt in der Farbe des Formats in der Leiste „hervorgehoben“.
    static let formatPunkt: CGFloat = 10
    /// Breite des großen Bilds eines Hochformat-Videos auf der Seite des Videos (Querformat: ganze Breite).
    static let videoBildHochBreite: CGFloat = 200
    /// Dicke des Rahmens um die Videos des hervorgehobenen Formats (langes Drücken).
    static let hervorhebungRand: CGFloat = 2
    /// Breite des Schalters Liste · Raster.
    static let ansichtWahlBreite: CGFloat = 96
    /// Breite eines Bilds im Muster der Stände (Bilder-Seite „Baukasten“): Hoch- und Querformat.
    static let musterHoch: CGFloat = 60
    static let musterQuer: CGFloat = 104
    /// Symbol auf der Platte „Neues Format“ (Raster).
    static let sonderSymbol: CGFloat = 30
    /// Bild eines Videos im Raster (Breite durch Höhe): Hochformat 3 : 4 für die Vorschau und die Kanäle mit Hochformat,
    /// 16 : 9 bei YouTube.
    static let rasterHoch: CGFloat = 3.0 / 4.0
    static let rasterQuer: CGFloat = 16.0 / 9.0
    /// Spalten des Rasters der Vorschau und der Kanäle mit Hochformat.
    static let rasterSpalten = 3
    /// Spalten des Rasters bei YouTube (Querformat).
    static let rasterSpaltenQuer = 2
    /// Kopfbild im Kopf des Tabs Kanal bei YouTube (Höhe; die Breite ist die der Seite).
    static let kanalKopfbild: CGFloat = 96
    /// Zeichen der Plattform im Kopfbild.
    static let plattformGross: CGFloat = 32
    /// Höhe der Vorschau auf der Probe-Seite.
    static let probeVorschauHoehe: CGFloat = 190
    /// Auftrag E06: so hoch wird das Bild des Spielers höchstens (ein Hochformat-Film wird nicht höher als der Bildschirm).
    static let wiedergabeHoehe: CGFloat = 320
    /// Deckkraft eines Knopfs, der gerade nichts tut (z. B. „Weiter“ vor dem Start der Probe).
    static let gesperrt: Double = 0.4
    /// Der große Kreis oben auf der Seite „Kanal hinzufügen“.
    static let kanalKreisGross: CGFloat = 88
    /// Breite des Felds „Kürzel“ bei den ersten Formaten (1 bis 3 Großbuchstaben).
    static let kuerzelFeldBreite: CGFloat = 72
    /// So viele erste Formate lassen sich auf der Seite „Kanal hinzufügen“ eintragen; weitere legt man später im Tab Videos an.
    static let ersteFormateMax = 4
    /// Diagramm der Seite Verlauf: Höhe, Dicke der Linie, Größe des Punkts am Ende.
    static let diagrammHoehe: CGFloat = 176
    /// Breite der Zahlen links am Diagramm (Verlauf, Auftrag D6, Punkt 3).
    static let achseBreite: CGFloat = 48
    static let linienDicke: CGFloat = 2.5
    static let linienPunkt: CGFloat = 9
    /// Deckung der ruhigen Füllung hinter dem gestrichelten Rahmen eines Felds, das noch kein Bild hat.
    static let feldLeer: Double = 0.5
    /// Deckung der blassen Fläche unter der Linie.
    static let linienFlaeche: Double = 0.14
    /// Schmalster Balken im Verlauf (Höhe).
    static let verlaufBalkenMin: CGFloat = 3
    /// Bild im Auswahl-Streifen der Formate (Dreh).
    static let formatWahlBild = CGSize(width: 96, height: 60)
    /// Spalten der Format-Wahl für ein neues Video.
    static let formatWahlSpalten = 3
    /// Stand-Füllung: gestrichelter Rand 1,5 pt (Strich 4, Lücke 3).
    static let gestrichelt: CGFloat = 1.5
    static let strich: CGFloat = 4
    static let strichLuecke: CGFloat = 3
    static let duennerRand: CGFloat = 1

    /// Unschärfe (Radius) dessen, was unter einer Überlagerung liegt (Blatt, Pop-up, aufklappende Liste).
    static let ueberlagerungUnscharf: CGFloat = 6

    /// Höhe des nachgezeichneten Blatts im Katalog-Bild `baukasten_blatt_*`.
    static let blattMuster: CGFloat = 300

    /// Vorschaubild je Bildformat: quer 56 × 32, hoch 24 × 40, quadratisch 32 × 32 (quadratisch fehlt in der Vorgabe).
    static func vorschau(_ bildformat: Bildformat) -> CGSize {
        switch bildformat {
        case .quer: return CGSize(width: 56, height: 32)
        case .hoch: return CGSize(width: 24, height: 40)
        case .quadratisch: return CGSize(width: 32, height: 32)
        }
    }
}

// MARK: - Modus und Kontrast

enum Werte {
    /// Drehen ist immer dunkel.
    static var drehModus: ColorScheme { .dark }

    /// Größte Schrift-Einstellung für Leiste unten und Kopf (wie die System-Leisten); Inhalte wachsen weiter.
    static var groessteSchriftLeiste: DynamicTypeSize { .xxxLarge }

    /// Ein Paar Text-Farbe auf Hintergrund, für die Kontrast-Prüfung (mindestens 4,5 : 1, hell und dunkel).
    struct TextPaar {
        let name: String
        let text: UIColor
        let grund: UIColor
    }

    /// Die Format-Farben als Liste (für die Prüfung, dass sie verschieden sind).
    static var formatFarbenUI: [UIColor] {
        FormatFarbe.allCases.map(\.ui)
    }

    /// Die ganze Farbreihe der App (Format-Farben, dann Stand-Farben) mit Namen, für die Prüfung.
    static var farbReihe: [(name: String, farbe: UIColor)] {
        var reihe: [(name: String, farbe: UIColor)] = []
        for farbe in FormatFarbe.allCases { reihe.append((name: "Format " + farbe.rawValue, farbe: farbe.ui)) }
        for farbe in StandFarbe.allCases { reihe.append((name: "Stand " + farbe.rawValue, farbe: farbe.ui)) }
        return reihe
    }

    /// Alle Paare Text/Hintergrund, die in der App vorkommen.
    static var textPaare: [TextPaar] {
        var paare: [TextPaar] = []
        for grund in [Farbe.hintergrund, Farbe.karte, Farbe.karteInnen] {
            for text in [Farbe.text, Farbe.nebentext, Farbe.akzent] {
                paare.append(TextPaar(name: "\(text.rawValue) auf \(grund.rawValue)", text: text.ui, grund: grund.ui))
            }
        }
        paare.append(TextPaar(name: "aufAkzent auf akzent", text: Farbe.aufAkzent.ui, grund: Farbe.akzent.ui))
        paare.append(TextPaar(name: "text auf daumen", text: Farbe.text.ui, grund: Farbe.daumen.ui))
        for farbe in FormatFarbe.allCases {
            for grund in [Farbe.hintergrund, Farbe.karte] {
                paare.append(TextPaar(
                    name: "Plakette \(farbe.rawValue) auf \(grund.rawValue)", text: farbe.ui, grund: farbe.flaeche(auf: grund.ui)))
            }
        }
        for farbe in StandFarbe.allCases {
            for grund in [Farbe.hintergrund, Farbe.karte] {
                paare.append(TextPaar(
                    name: "Stand \(farbe.rawValue) auf \(grund.rawValue)", text: farbe.ui, grund: farbe.flaeche(auf: grund.ui)))
            }
        }
        for farbe in DrehFarbe.allCases {
            for grund in [Farbe.hintergrund, Farbe.karte] {
                paare.append(TextPaar(name: "Dreh \(farbe.rawValue) auf \(grund.rawValue)", text: farbe.ui, grund: grund.ui))
            }
        }
        // D10: Text auf den Füllungen der Ebenen (Kopf der Aufnahme, Pillen der Timeline): jede Stufe aus dem Kern, jeder Ton.
        let stufen = Set(EbenenFarbe.familieProzent + [EbenenFarbe.klarKapitelProzent]).sorted()
        for prozent in stufen {
            for ton in KapitelFarbe.alleToene {
                for grund in [Farbe.hintergrund, Farbe.karte] {
                    paare.append(TextPaar(
                        name: "Ebene \(prozent) % \(KapitelFarbe.farbe(ton).rawValue) auf \(grund.rawValue)", text: Farbe.text.ui,
                        grund: KapitelFarbe.fuellung(ton, prozent: prozent, auf: grund.ui)))
                }
            }
        }
        return paare
    }
}
