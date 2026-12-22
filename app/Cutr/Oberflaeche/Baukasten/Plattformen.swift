import SwiftUI
import DrehKern

// Die Plattformen als Zeichen (Auftrag D3, Punkt 3): neun Vektor-Zeichen, einfarbig, alle mit derselben optischen Größe.
// Gezeichnet mit derselben Linienstärke; TikTok und Pinterest seit D12 als echte Glyphen (Simple Icons, CC0, `MarkenGlyphe`).
// Welche es gibt und in welcher Reihenfolge, steht im Kern (`PlattformArt`); hier steht nur die Form je Eintrag.
// Keine Marken-Dateien. Der Name steht immer als Vorlese-Text dabei.

/// Das Zeichen einer Plattform, einfarbig.
struct PlattformZeichen: View {
    let art: PlattformArt
    var groesse: CGFloat = Mass.plattformZeichen
    var farbe: Color = Farbe.text.wert

    init(art: PlattformArt, groesse: CGFloat = Mass.plattformZeichen, farbe: Color = Farbe.text.wert) {
        self.art = art
        self.groesse = groesse
        self.farbe = farbe
    }

    init(plattform: Plattform, groesse: CGFloat = Mass.plattformZeichen, farbe: Color = Farbe.text.wert) {
        self.init(art: plattform.art, groesse: groesse, farbe: farbe)
    }

    var body: some View {
        ZStack {
            ZeichenLinien(art: art)
                .stroke(farbe, style: StrokeStyle(lineWidth: groesse * Mass.plattformStrich, lineCap: .round, lineJoin: .round))
            ZeichenFlaechen(art: art)
                .fill(farbe)
        }
        .frame(width: groesse, height: groesse)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(art.name)
    }
}

/// Eine Reihe kleiner Zeichen (in Zeilen: die Plattformen, auf denen das Video liegt).
struct PlattformReihe: View {
    let arten: [PlattformArt]

    init(arten: [PlattformArt]) {
        self.arten = arten
    }

    init(plattformen: [Plattform]) {
        self.arten = plattformen.map { $0.art }
    }

    var body: some View {
        HStack(spacing: Abstand.mittel) {
            ForEach(arten, id: \.self) { art in
                PlattformZeichen(art: art, groesse: Mass.plattformKlein, farbe: Farbe.nebentext.wert)
            }
        }
    }
}

/// Die Linien eines Zeichens (in Anteilen der Breite 0 … 1; y nach unten). Alle Zeichen haben dieselbe Linienstärke
/// (`Mass.plattformStrich`, Anteil der Größe) und füllen dasselbe Feld.
private struct ZeichenLinien: Shape {
    let art: PlattformArt

    func path(in rect: CGRect) -> Path {
        let b = rect.width
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * b, y: rect.minY + y * b)
        }
        func kasten(_ x: CGFloat, _ y: CGFloat, _ breite: CGFloat, _ hoehe: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * b, y: rect.minY + y * b, width: breite * b, height: hoehe * b)
        }
        func ecke(_ anteil: CGFloat) -> CGSize {
            CGSize(width: anteil * b, height: anteil * b)
        }
        var pfad = Path()
        switch art {
        case .youtube:
            pfad.addRoundedRect(in: kasten(0.06, 0.20, 0.88, 0.60), cornerSize: ecke(0.2), style: .continuous)
        case .instagram:
            pfad.addRoundedRect(in: kasten(0.08, 0.08, 0.84, 0.84), cornerSize: ecke(0.26), style: .continuous)
            pfad.addEllipse(in: kasten(0.30, 0.30, 0.40, 0.40))
        case .facebook:
            pfad.addEllipse(in: kasten(0.07, 0.07, 0.86, 0.86))
            pfad.move(to: p(0.56, 0.92))
            pfad.addLine(to: p(0.56, 0.42))
            pfad.addCurve(to: p(0.72, 0.27), control1: p(0.56, 0.33), control2: p(0.62, 0.27))
            pfad.move(to: p(0.42, 0.50))
            pfad.addLine(to: p(0.72, 0.50))
        case .threads:
            pfad.addEllipse(in: kasten(0.34, 0.40, 0.30, 0.30))
            pfad.move(to: p(0.64, 0.55))
            pfad.addCurve(to: p(0.50, 0.14), control1: p(0.64, 0.90), control2: p(0.18, 0.90))
            pfad.addCurve(to: p(0.80, 0.40), control1: p(0.66, 0.14), control2: p(0.78, 0.24))
        case .x:
            pfad.move(to: p(0.17, 0.15))
            pfad.addLine(to: p(0.83, 0.85))
            pfad.move(to: p(0.83, 0.15))
            pfad.addLine(to: p(0.17, 0.85))
        case .linkedin:
            pfad.addRoundedRect(in: kasten(0.08, 0.08, 0.84, 0.84), cornerSize: ecke(0.16), style: .continuous)
            pfad.move(to: p(0.30, 0.44))
            pfad.addLine(to: p(0.30, 0.72))
            pfad.move(to: p(0.50, 0.72))
            pfad.addLine(to: p(0.50, 0.44))
            pfad.move(to: p(0.50, 0.56))
            pfad.addCurve(to: p(0.72, 0.60), control1: p(0.52, 0.42), control2: p(0.72, 0.42))
            pfad.addLine(to: p(0.72, 0.72))
        case .snapchat:
            pfad.move(to: p(0.22, 0.62))
            pfad.addLine(to: p(0.22, 0.40))
            pfad.addCurve(to: p(0.50, 0.10), control1: p(0.22, 0.22), control2: p(0.34, 0.10))
            pfad.addCurve(to: p(0.78, 0.40), control1: p(0.66, 0.10), control2: p(0.78, 0.22))
            pfad.addLine(to: p(0.78, 0.62))
            pfad.addLine(to: p(0.92, 0.70))
            pfad.addLine(to: p(0.72, 0.78))
            pfad.addLine(to: p(0.50, 0.92))
            pfad.addLine(to: p(0.28, 0.78))
            pfad.addLine(to: p(0.08, 0.70))
            pfad.closeSubpath()
        case .tiktok, .pinterest:
            break
        }
        return pfad
    }
}

/// Die vollen Flächen eines Zeichens (Dreieck bei YouTube, Punkte bei Instagram und LinkedIn).
private struct ZeichenFlaechen: Shape {
    let art: PlattformArt

    func path(in rect: CGRect) -> Path {
        let b = rect.width
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * b, y: rect.minY + y * b)
        }
        func punkt(_ x: CGFloat, _ y: CGFloat, _ halbmesser: CGFloat) -> CGRect {
            let links = rect.minX + (x - halbmesser) * b
            let oben = rect.minY + (y - halbmesser) * b
            return CGRect(x: links, y: oben, width: 2 * halbmesser * b, height: 2 * halbmesser * b)
        }
        var pfad = Path()
        switch art {
        case .youtube:
            pfad.move(to: p(0.42, 0.36))
            pfad.addLine(to: p(0.66, 0.50))
            pfad.addLine(to: p(0.42, 0.64))
            pfad.closeSubpath()
        case .instagram:
            pfad.addEllipse(in: punkt(0.74, 0.26, 0.05))
        case .linkedin:
            pfad.addEllipse(in: punkt(0.30, 0.30, 0.06))
        case .tiktok:
            pfad = MarkenGlyphe.tiktok(in: rect)
        case .pinterest:
            pfad = MarkenGlyphe.pinterest(in: rect)
        case .facebook, .threads, .x, .snapchat:
            break
        }
        return pfad
    }
}

/// D12 (Rückmeldung 20.12.): TikTok und Pinterest als die echten Glyphen aus Simple Icons (simple-icons 16.41.0, Lizenz CC0),
/// umgerechnet in absolute Befehle im Raster 24 × 24 (bis D11 eigene Linien, die man nicht erkannte). Gefüllt mit der
/// Regel „nonzero“ (wie in Simple Icons). Optische Größe: so viel des Feldes nimmt die Glyphe ein, damit sie so groß und
/// kräftig wirkt wie YouTube und Instagram (angesehen nebeneinander, Bild `baukasten_plattform_zeichen`).
private enum MarkenGlyphe {
    static let anteilTiktok: CGFloat = 0.92
    static let anteilPinterest: CGFloat = 0.86

    /// Rechnet einen Punkt im Raster 24 × 24 in das Feld um (mittig, `anteil` der Breite).
    private static func umrechnung(_ rect: CGRect, _ anteil: CGFloat) -> (CGFloat, CGFloat) -> CGPoint {
        let schritt = anteil * rect.width / 24
        let rand = (rect.width - 24 * schritt) / 2
        return { x, y in
            CGPoint(x: rect.minX + rand + x * schritt, y: rect.minY + rand + y * schritt)
        }
    }

    static func tiktok(in rect: CGRect) -> Path {
        let p = umrechnung(rect, anteilTiktok)
        var pfad = Path()
        pfad.move(to: p(12.525, 0.02))
        pfad.addCurve(to: p(16.435, 0), control1: p(13.835, 0), control2: p(15.135, 0.01))
        pfad.addCurve(to: p(18.185, 4.17), control1: p(16.515, 1.53), control2: p(17.065, 3.09))
        pfad.addCurve(to: p(22.425, 5.96), control1: p(19.305, 5.28), control2: p(20.885, 5.79))
        pfad.addLine(to: p(22.425, 9.99))
        pfad.addCurve(to: p(18.225, 9.02), control1: p(20.985, 9.94), control2: p(19.535, 9.64))
        pfad.addCurve(to: p(16.605, 8.09), control1: p(17.655, 8.76), control2: p(17.125, 8.43))
        pfad.addCurve(to: p(16.585, 16.84), control1: p(16.595, 11.01), control2: p(16.615, 13.93))
        pfad.addCurve(to: p(15.235, 20.78), control1: p(16.505, 18.24), control2: p(16.045, 19.63))
        pfad.addCurve(to: p(9.325, 23.99), control1: p(13.925, 22.7), control2: p(11.655, 23.95))
        pfad.addCurve(to: p(5.245, 22.96), control1: p(7.895, 24.07), control2: p(6.465, 23.68))
        pfad.addCurve(to: p(1.595, 17.25), control1: p(3.225, 21.77), control2: p(1.805, 19.59))
        pfad.addCurve(to: p(1.585, 15.76), control1: p(1.575, 16.75), control2: p(1.565, 16.25))
        pfad.addCurve(to: p(4.165, 10.8), control1: p(1.765, 13.86), control2: p(2.705, 12.04))
        pfad.addCurve(to: p(10.315, 9.08), control1: p(5.825, 9.36), control2: p(8.145, 8.67))
        pfad.addCurve(to: p(10.275, 13.52), control1: p(10.335, 10.56), control2: p(10.275, 12.04))
        pfad.addCurve(to: p(7.255, 13.89), control1: p(9.285, 13.2), control2: p(8.125, 13.29))
        pfad.addCurve(to: p(5.895, 15.64), control1: p(6.625, 14.3), control2: p(6.145, 14.93))
        pfad.addCurve(to: p(5.755, 17.25), control1: p(5.685, 16.15), control2: p(5.745, 16.71))
        pfad.addCurve(to: p(9.255, 20.12), control1: p(5.995, 18.89), control2: p(7.575, 20.27))
        pfad.addCurve(to: p(12.025, 18.51), control1: p(10.375, 20.11), control2: p(11.445, 19.46))
        pfad.addCurve(to: p(12.435, 17.45), control1: p(12.215, 18.18), control2: p(12.425, 17.84))
        pfad.addCurve(to: p(12.505, 12.09), control1: p(12.535, 15.66), control2: p(12.495, 13.88))
        pfad.addCurve(to: p(12.525, 0.02), control1: p(12.515, 8.06), control2: p(12.495, 4.04))
        pfad.closeSubpath()
        return pfad
    }

    static func pinterest(in rect: CGRect) -> Path {
        let p = umrechnung(rect, anteilPinterest)
        var pfad = Path()
        pfad.move(to: p(12.017, 0))
        pfad.addCurve(to: p(0.029, 11.987), control1: p(5.396, 0), control2: p(0.029, 5.367))
        pfad.addCurve(to: p(7.647, 23.149), control1: p(0.029, 17.066), control2: p(3.187, 21.404))
        pfad.addCurve(to: p(7.688, 19.71), control1: p(7.542, 22.2), control2: p(7.448, 20.746))
        pfad.addCurve(to: p(9.094, 13.753), control1: p(7.907, 18.773), control2: p(9.094, 13.753))
        pfad.addCurve(to: p(8.735, 11.972), control1: p(9.094, 13.753), control2: p(8.735, 13.033))
        pfad.addCurve(to: p(10.903, 9.061), control1: p(8.735, 10.309), control2: p(9.702, 9.061))
        pfad.addCurve(to: p(12.421, 10.749), control1: p(11.927, 9.061), control2: p(12.421, 9.83))
        pfad.addCurve(to: p(11.429, 14.741), control1: p(12.421, 11.778), control2: p(11.768, 13.316))
        pfad.addCurve(to: p(13.204, 16.906), control1: p(11.144, 15.934), control2: p(12.029, 16.906))
        pfad.addCurve(to: p(16.972, 11.419), control1: p(15.332, 16.906), control2: p(16.972, 14.661))
        pfad.addCurve(to: p(11.964, 6.55), control1: p(16.972, 8.558), control2: p(14.909, 6.55))
        pfad.addCurve(to: p(6.555, 11.749), control1: p(8.554, 6.55), control2: p(6.555, 9.112))
        pfad.addCurve(to: p(7.444, 14.49), control1: p(6.555, 12.782), control2: p(6.949, 13.892))
        pfad.addCurve(to: p(7.529, 14.835), control1: p(7.543, 14.61), control2: p(7.556, 14.715))
        pfad.addCurve(to: p(7.195, 16.198), control1: p(7.439, 15.21), control2: p(7.236, 16.034))
        pfad.addCurve(to: p(6.794, 16.363), control1: p(7.142, 16.423), control2: p(7.023, 16.469))
        pfad.addCurve(to: p(4.361, 11.717), control1: p(5.299, 15.673), control2: p(4.361, 13.485))
        pfad.addCurve(to: p(12.281, 4.465), control1: p(4.361, 7.941), control2: p(7.109, 4.465))
        pfad.addCurve(to: p(19.673, 11.388), control1: p(16.439, 4.465), control2: p(19.673, 7.432))
        pfad.addCurve(to: p(13.44, 18.85), control1: p(19.673, 15.523), control2: p(17.066, 18.85))
        pfad.addCurve(to: p(10.682, 17.471), control1: p(12.226, 18.85), control2: p(11.086, 18.221))
        pfad.addLine(to: p(9.933, 20.319))
        pfad.addCurve(to: p(8.435, 23.465), control1: p(9.664, 21.364), control2: p(8.929, 22.671))
        pfad.addCurve(to: p(11.985, 24), control1: p(9.558, 23.81), control2: p(10.741, 24))
        pfad.addCurve(to: p(23.97, 12.013), control1: p(18.592, 24), control2: p(23.97, 18.635))
        pfad.addCurve(to: p(11.985, 0.026), control1: p(23.97, 5.39), control2: p(18.592, 0.026))
        pfad.addLine(to: p(12.017, 0))
        pfad.closeSubpath()
        return pfad
    }
}

/// Ein Feld in der Wahl der Plattform: „Gesamt“ (ohne Plattform, Zeichen mit vier Quadraten) oder eine Plattform. `Wert` ist das, was die Seite wählt.
struct PlattformWahlOption<Wert: Hashable>: Identifiable {
    let wert: Wert
    let art: PlattformArt?
    /// Der volle Name („YouTube“, „Gesamt“); er steht nur als Vorlese-Text dabei.
    let titel: String
    let kennung: String

    var id: Wert { wert }
}

/// Wahl der Plattform (Version 8, Auftrag D8, Punkt 1): ein Umschalter mit einem Feld je Wahl (Gesamt + die Plattformen, bis zu fünf),
/// kein Haufen einzelner Knöpfe. Die Rinne ist so hoch wie die Kanal-Pille und der Profil-Kreis im Kopf (`Mass.tippMin`); die Zeichen
/// sind größer als vorher (`Mass.segmentZeichen`). D9: Das gewählte Feld füllt sein Feld bis an den äußeren Rand, rundum gleicher
/// Innenabstand; D10: die Pille (Fassung A) gilt. Es gleitet beim Wählen zum neuen Feld (Bewegung `wechsel`, Haptik `auswahl`). Keine
/// Buchstaben, keine Wörter; der Name steht als Vorlese-Text dabei. Die Felder teilen die Breite gleich, nichts ändert die Breite
/// beim Wählen.
struct PlattformSegment<Wert: Hashable>: View {
    let optionen: [PlattformWahlOption<Wert>]
    let gewaehlt: Wert
    let waehle: (Wert) -> Void
    @Namespace private var raum

    var body: some View {
        HStack(spacing: 0) {
            ForEach(optionen) { option in
                feld(option)
            }
        }
        .padding(Abstand.klein)
        .frame(maxWidth: .infinity)
        .background(Farbe.fuellung.wert, in: aussenForm)
        .dynamicTypeSize(...Werte.groessteSchriftLeiste)
    }

    /// Außen eine Kapsel (so hoch wie die Tippfläche).
    private var aussenForm: RoundedRectangle {
        RoundedRectangle(cornerRadius: Mass.tippMin / 2, style: .continuous)
    }

    /// Die Auswahl füllt ihr Feld bis an den Rand; ihr Eckradius ist der äußere minus Innenabstand (D9), so laufen die Ecken gleich.
    private var auswahlRadius: CGFloat {
        Mass.tippMin / 2 - Abstand.klein
    }

    private func feld(_ option: PlattformWahlOption<Wert>) -> some View {
        let istGewaehlt = option.wert == gewaehlt
        let farbe = istGewaehlt ? Farbe.aufAkzent.wert : Farbe.nebentext.wert
        return Taste(haptik: istGewaehlt ? nil : .auswahl, stil: .zeile, aktion: {
            Bewegung.mit(.wechsel) { waehle(option.wert) }
        }) {
            Group {
                if let art = option.art {
                    PlattformZeichen(art: art, groesse: Mass.segmentZeichen, farbe: farbe)
                } else {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: Mass.segmentZeichen, weight: .semibold))
                        .foregroundStyle(farbe)
                }
            }
            .frame(maxWidth: .infinity, minHeight: Mass.tippMin - 2 * Abstand.klein)
            .background {
                if istGewaehlt {
                    RoundedRectangle(cornerRadius: auswahlRadius, style: .continuous)
                        .fill(Farbe.akzent.wert)
                        .matchedGeometryEffect(id: "daumen", in: raum)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(option.titel)
        .accessibilityAddTraits(istGewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(option.kennung)
    }
}

extension Mass {
    /// Zeichen in der Wahl der Plattform (größer als `plattformZeichen`).
    static let segmentZeichen: CGFloat = 26
    /// Linienstärke der Plattform-Zeichen als Anteil ihrer Größe (gleich für alle Zeichen, D10).
    static let plattformStrich: CGFloat = 0.09
}

/// Filter der Zahlen auf dem Dashboard und der Seite Verlauf: „Gesamt“ und die verbundenen Plattformen als Umschalter (`PlattformSegment`).
/// Antippen wählt (Bewegung `wechsel`, Haptik `auswahl`); die Auswahl gilt für die ganze Seite.
/// Welche Auswahl es gibt, sagt der Kern (`ZahlenAuswahl.optionen`).
struct PlattformFilter: View {
    let optionen: [ZahlenAuswahl]
    let gewaehlt: ZahlenAuswahl
    let waehle: (ZahlenAuswahl) -> Void

    var body: some View {
        PlattformSegment(
            optionen: optionen.map { auswahl in
                PlattformWahlOption(
                    wert: auswahl, art: auswahl.einzelne?.art, titel: auswahl.titel,
                    kennung: Bedienkennung.plattform(auswahl.einzelne?.rawValue))
            },
            gewaehlt: gewaehlt, waehle: waehle)
            .accessibilityIdentifier(Bedienkennung.plattformFilter)
    }
}

/// Wahl der Plattform im Tab Kanal: „Gesamt“ und die Plattformen, die der Kanal hat (Kern: `PlattformArt.angeboten`), als Umschalter wie im Filter.
struct KanalPlattformWahl: View {
    let arten: [PlattformArt]
    /// Die gewählte Plattform; nil = „Gesamt“.
    let gewaehlt: PlattformArt?
    let waehleGesamt: () -> Void
    let waehle: (PlattformArt) -> Void

    /// Die Plätze: „Gesamt“ (Wert nil) und die Plattformen.
    private var optionen: [PlattformWahlOption<PlattformArt?>] {
        let gesamt = PlattformWahlOption<PlattformArt?>(
            wert: nil, art: nil, titel: "Gesamt", kennung: Bedienkennung.kanalGesamt)
        let einzelne = arten.map { art in
            PlattformWahlOption<PlattformArt?>(
                wert: art, art: art, titel: art.name, kennung: Bedienkennung.kanalPlattform(art.rawValue))
        }
        return [gesamt] + einzelne
    }

    var body: some View {
        PlattformSegment(
            optionen: optionen, gewaehlt: gewaehlt,
            waehle: { wahl in
                if let wahl { waehle(wahl) } else { waehleGesamt() }
            })
    }
}

/// Die Plattformen beim Anlegen eines Kanals (Auftrag D5, Punkt 8): eine Reihe gleich großer Kacheln von links nach rechts, jede mit
/// dem Zeichen der Plattform und ihrem Namen; Antippen wählt oder nimmt die Wahl zurück (Mehrfachwahl). Gewählt = Akzent-Fläche.
/// Bei sehr großer Schrift stehen die Kacheln untereinander (Zeichen links, Name daneben), damit kein Name abgeschnitten wird.
struct PlattformKachelReihe: View {
    @Environment(\.dynamicTypeSize) private var schriftGroesse
    let arten: [PlattformArt]
    let gewaehlt: Set<PlattformArt>
    let kennung: (PlattformArt) -> String
    let schalte: (PlattformArt) -> Void

    var body: some View {
        if schriftGroesse.isAccessibilitySize {
            VStack(spacing: Abstand.mittel) {
                ForEach(arten, id: \.self) { art in
                    kachel(art, liegend: true)
                }
            }
        } else {
            GleichBreiteReihe(spalten: max(arten.count, 1), abstand: Abstand.mittel) {
                ForEach(arten, id: \.self) { art in
                    kachel(art, liegend: false)
                }
            }
        }
    }

    private func kachel(_ art: PlattformArt, liegend: Bool) -> some View {
        PlattformKachel(art: art, istGewaehlt: gewaehlt.contains(art), liegend: liegend, kennung: kennung(art)) {
            schalte(art)
        }
    }
}

/// Eine Kachel der Plattform-Wahl: Zeichen oben, Name darunter (liegend: Zeichen links, Name daneben).
struct PlattformKachel: View {
    let art: PlattformArt
    let istGewaehlt: Bool
    let liegend: Bool
    let kennung: String
    let aktion: () -> Void

    var body: some View {
        Taste(haptik: .auswahl, aktion: {
            Bewegung.mit(.wechsel) { aktion() }
        }) {
            inhalt
                .foregroundStyle(istGewaehlt ? Farbe.aufAkzent.wert : Farbe.text.wert)
                .frame(maxWidth: .infinity, minHeight: Mass.plattformKachelHoehe)
                .padding(.horizontal, Abstand.klein)
                .background(
                    istGewaehlt ? Farbe.akzent.wert : Farbe.fuellung.wert,
                    in: RoundedRectangle(cornerRadius: Radius.kachelBild, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .accessibilityLabel(art.name)
        .accessibilityAddTraits(istGewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(kennung)
    }

    @ViewBuilder
    private var inhalt: some View {
        let zeichen = PlattformZeichen(
            art: art, groesse: Mass.plattformKachelZeichen,
            farbe: istGewaehlt ? Farbe.aufAkzent.wert : Farbe.text.wert)
        if liegend {
            HStack(spacing: Abstand.normal) {
                zeichen
                Text(art.name)
                    .font(Schrift.chip.font)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Abstand.normal)
        } else {
            VStack(spacing: Abstand.klein) {
                zeichen
                Text(art.name)
                    .font(Schrift.beschriftung.font)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }
}

/// Eine Zeile im Vergleich der Plattformen („Gesamt“): Zeichen, Name und Follower, rechts die Aufrufe, darunter ein Balken.
/// Alle Zahlen und die Länge des Balkens kommen aus dem Kern (`PlattformVergleich`).
struct PlattformVergleichReihe: View {
    let zeile: PlattformVergleich
    @Environment(\.ohneBewegung) private var ohneBewegung
    @State private var gewachsen = false

    var body: some View {
        let voll = gewachsen || ohneBewegung
        HStack(alignment: .top, spacing: Abstand.normal) {
            PlattformZeichen(plattform: zeile.plattform)
            VStack(alignment: .leading, spacing: Abstand.mittel) {
                HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                    Text(zeile.plattform.name)
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                    Text(zeile.followerText + " Follower")
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .lineLimit(1)
                    Spacer(minLength: Abstand.mittel)
                    Text(zeile.aufrufeText)
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                }
                balken(voll: voll)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(zeile.plattform.name), \(zeile.followerText) Follower, \(zeile.aufrufeText) Aufrufe")
        .onAppear { gewachsen = true }
    }

    private func balken(voll: Bool) -> some View {
        GeometryReader { flaeche in
            let anteil = CGFloat(zeile.anteilPromille) / 1000
            Capsule()
                .fill(Farbe.fuellung.wert)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Farbe.balken.wert)
                        .frame(width: voll ? max(flaeche.size.width * anteil, Mass.vergleichBalken) : Mass.vergleichBalken)
                        .animation(ohneBewegung ? nil : Bewegung.wachsen.animation, value: gewachsen)
                }
        }
        .frame(height: Mass.vergleichBalken)
    }
}
