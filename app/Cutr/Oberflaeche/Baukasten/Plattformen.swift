import SwiftUI
import DrehKern

// Die Plattformen als Zeichen (Auftrag D3, Punkt 3): neun gezeichnete Vektor-Zeichen, einfarbig, alle mit derselben
// Linienstärke und derselben optischen Größe. Welche es gibt und in welcher Reihenfolge, steht im Kern (`PlattformArt`);
// hier steht nur die Form je Eintrag. Keine Marken-Dateien. Der Name steht immer als Vorlese-Text dabei.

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
                .stroke(farbe, style: StrokeStyle(lineWidth: groesse * ZeichenLinien.dicke, lineCap: .round, lineJoin: .round))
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

/// Die Linien eines Zeichens (in Anteilen der Breite 0 … 1; y nach unten).
private struct ZeichenLinien: Shape {
    let art: PlattformArt

    /// Linienstärke als Anteil der Größe.
    static let dicke: CGFloat = 0.09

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
        case .tiktok:
            pfad.move(to: p(0.58, 0.10))
            pfad.addLine(to: p(0.58, 0.68))
            pfad.move(to: p(0.58, 0.10))
            pfad.addCurve(to: p(0.84, 0.34), control1: p(0.60, 0.26), control2: p(0.70, 0.34))
            pfad.addEllipse(in: kasten(0.24, 0.54, 0.34, 0.34))
        case .pinterest:
            pfad.addEllipse(in: kasten(0.07, 0.07, 0.86, 0.86))
            pfad.move(to: p(0.42, 0.80))
            pfad.addLine(to: p(0.42, 0.25))
            pfad.addLine(to: p(0.50, 0.25))
            pfad.addCurve(to: p(0.50, 0.55), control1: p(0.70, 0.25), control2: p(0.70, 0.55))
            pfad.addLine(to: p(0.42, 0.55))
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
        case .tiktok, .pinterest, .facebook, .threads, .x, .snapchat:
            break
        }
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
/// Innenabstand (Fassung A: Pille, Fassung B: höhere Box, `SegmentFassung`; Jonathan wählt); es gleitet beim Wählen zum neuen Feld (Bewegung `wechsel`, Haptik `auswahl`). Keine
/// Buchstaben, keine Wörter; der Name steht als Vorlese-Text dabei. Die Felder teilen die Breite gleich, nichts ändert die Breite
/// beim Wählen.
struct PlattformSegment<Wert: Hashable>: View {
    let optionen: [PlattformWahlOption<Wert>]
    let gewaehlt: Wert
    let waehle: (Wert) -> Void
    @Environment(\.segmentFassung) private var fassung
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

    /// Außen: A eine Kapsel, B eine Box mit runden Ecken.
    private var aussenForm: RoundedRectangle {
        switch fassung {
        case .a: return RoundedRectangle(cornerRadius: fassung.hoehe / 2, style: .continuous)
        case .b: return RoundedRectangle(cornerRadius: Mass.segmentBoxRadius, style: .continuous)
        }
    }

    /// Die Auswahl füllt ihr Feld bis an den Rand; ihr Eckradius ist der äußere minus Innenabstand (D9), so laufen die Ecken gleich.
    private var auswahlRadius: CGFloat {
        switch fassung {
        case .a: return fassung.hoehe / 2 - Abstand.klein
        case .b: return Mass.segmentBoxRadius - Abstand.klein
        }
    }

    private func feld(_ option: PlattformWahlOption<Wert>) -> some View {
        let istGewaehlt = option.wert == gewaehlt
        let farbe = istGewaehlt ? Farbe.aufAkzent.wert : Farbe.nebentext.wert
        return Taste(haptik: istGewaehlt ? nil : .auswahl, stil: .zeile, aktion: {
            Bewegung.mit(.wechsel) { waehle(option.wert) }
        }) {
            Group {
                if let art = option.art {
                    PlattformZeichen(art: art, groesse: fassung.zeichen, farbe: farbe)
                } else {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: fassung.zeichen, weight: .semibold))
                        .foregroundStyle(farbe)
                }
            }
            .frame(maxWidth: .infinity, minHeight: fassung.hoehe - 2 * Abstand.klein)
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

/// Zwei Fassungen der Plattform-Wahl (Auftrag D9, Jonathan wählt im Katalog: `dashboard_segment_a`, `_b`).
/// A: Kapsel wie bisher, die Auswahl füllt ihr Feld bis an den Rand. B: etwas höher, eine Box mit runden Ecken, größere Zeichen.
enum SegmentFassung: Sendable {
    case a
    case b

    /// Höhe der ganzen Wahl.
    var hoehe: CGFloat {
        switch self {
        case .a: return Mass.tippMin
        case .b: return Mass.segmentBoxHoehe
        }
    }

    /// Größe der Zeichen.
    var zeichen: CGFloat {
        switch self {
        case .a: return Mass.segmentZeichen
        case .b: return Mass.segmentZeichenGross
        }
    }
}

private struct SegmentFassungSchluessel: EnvironmentKey {
    static let defaultValue: SegmentFassung = .a
}

extension EnvironmentValues {
    /// Welche Fassung der Plattform-Wahl gezeichnet wird; Standard A.
    var segmentFassung: SegmentFassung {
        get { self[SegmentFassungSchluessel.self] }
        set { self[SegmentFassungSchluessel.self] = newValue }
    }
}

extension Mass {
    /// Zeichen in der Wahl der Plattform (größer als `plattformZeichen`).
    static let segmentZeichen: CGFloat = 26
    /// Zeichen in Fassung B der Wahl (die Box ist höher, die Zeichen wachsen mit).
    static let segmentZeichenGross: CGFloat = 30
    /// Höhe der Wahl in Fassung B (mehr Box als Pille).
    static let segmentBoxHoehe: CGFloat = 56
    /// Äußerer Eckradius in Fassung B; die Auswahl hat ihn minus Innenabstand (= `Radius.kachelBild`).
    static let segmentBoxRadius: CGFloat = Radius.kachelBild + Abstand.klein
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
