import SwiftUI
import DrehKern

// Die Diagramme der Zahlen (Version 4): die Linie der Follower und die Balken der Aufrufe über einen Zeitraum, dazu der
// Schalter für den Zeitraum. Die Oberfläche rechnet nichts: Höhen (0 … 1000), Texte und Zeiträume kommen aus dem Kern
// (`ZahlenVerlauf`, `VerlaufPunkt`, `VerlaufZeitraum`).

/// Der Schalter „7 T · 30 T · 1 J · Alles“; mit `ausgeschrieben` „7 Tage · 30 Tage · 1 Jahr · Alles“ (Seite Verlauf).
struct ZeitraumWahl: View {
    @Binding var gewaehlt: VerlaufZeitraum
    var ausgeschrieben = false

    var body: some View {
        Schalter(
            plaetze: VerlaufZeitraum.allCases.map { zeitraum in
                SchalterPlatz(ausgeschrieben ? zeitraum.langTitel : zeitraum.titel, wert: zeitraum, kennung: Bedienkennung.zeitraum(zeitraum.rawValue))
            },
            gewaehlt: $gewaehlt)
    }
}

/// Der Schalter „Aufrufe · Follower“ der Seite Verlauf: zwei Glas-Kapseln so hoch wie die Plattform-Kreise (Auftrag D6, Punkt 1).
struct VerlaufWertWahl: View {
    @Binding var gewaehlt: VerlaufWert

    var body: some View {
        GlasSchalter(
            plaetze: VerlaufWert.allCases.map { wert in
                SchalterPlatz(wert.titel, wert: wert, kennung: Bedienkennung.verlaufWert(wert.rawValue))
            },
            gewaehlt: $gewaehlt)
    }
}

/// Der Linienzug durch eine Reihe von Höhen (0 … 1000, oben ist 1000). Mit `flaeche` wird die Fläche darunter gefüllt.
private struct LinienZug: Shape {
    let hoehen: [Int]
    var flaeche = false
    /// Platz am Rand, damit der Punkt am Ende nicht abgeschnitten wird.
    var rand: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        var pfad = Path()
        let punkte = Self.punkte(hoehen, in: rect.insetBy(dx: rand, dy: rand))
        guard let erster = punkte.first, let letzter = punkte.last else { return pfad }
        if flaeche {
            pfad.move(to: CGPoint(x: erster.x, y: rect.maxY))
            pfad.addLine(to: erster)
        } else {
            pfad.move(to: erster)
        }
        for punkt in punkte.dropFirst() {
            pfad.addLine(to: punkt)
        }
        if flaeche {
            pfad.addLine(to: CGPoint(x: letzter.x, y: rect.maxY))
            pfad.closeSubpath()
        }
        return pfad
    }

    /// Die Punkte im Rechteck: gleiche Abstände von links nach rechts, die Höhe aus dem Promille-Wert.
    static func punkte(_ hoehen: [Int], in rect: CGRect) -> [CGPoint] {
        guard !hoehen.isEmpty else { return [] }
        let schritte = max(hoehen.count - 1, 1)
        return hoehen.enumerated().map { stelle, hoehe in
            let x = rect.minX + rect.width * CGFloat(stelle) / CGFloat(schritte)
            let anteil = CGFloat(min(max(hoehe, 0), 1000)) / 1000
            return CGPoint(x: x, y: rect.maxY - rect.height * anteil)
        }
    }
}

/// Die Achsen eines Diagramms (Auftrag D6, Punkt 3): links die Zahlen, dahinter gestrichelte Hilfslinien, unten das Datum an drei Stellen.
/// Wo eine Linie liegt, sagt `lage` (von oben, aus ihrer Höhe in Promille); Linien, Zahlen und Datum kommen aus dem Kern (`VerlaufAchse`).
private struct AchsenRahmen<Inhalt: View>: View {
    let linien: [AchsenLinie]
    let marken: [DatumMarke]
    let hoehe: CGFloat
    let lage: (Int) -> CGFloat
    let inhalt: Inhalt

    init(linien: [AchsenLinie], marken: [DatumMarke], hoehe: CGFloat, lage: @escaping (Int) -> CGFloat, @ViewBuilder inhalt: () -> Inhalt) {
        self.linien = linien
        self.marken = marken
        self.hoehe = hoehe
        self.lage = lage
        self.inhalt = inhalt()
    }

    var body: some View {
        VStack(spacing: Abstand.mittel) {
            HStack(alignment: .top, spacing: Abstand.mittel) {
                zahlen
                ZStack {
                    gitter
                    inhalt
                }
                .frame(height: hoehe)
            }
            HStack(spacing: Abstand.mittel) {
                Color.clear.frame(width: Mass.achseBreite, height: 1)
                datum
            }
        }
    }

    private var zahlen: some View {
        ZStack {
            ForEach(linien, id: \.self) { linie in
                Text(linie.text)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: Mass.achseBreite, alignment: .trailing)
                    .position(x: Mass.achseBreite / 2, y: lage(linie.promille))
            }
        }
        .frame(width: Mass.achseBreite, height: hoehe)
        .accessibilityHidden(true)
    }

    private var gitter: some View {
        GeometryReader { flaeche in
            Path { pfad in
                for linie in linien {
                    let y = lage(linie.promille)
                    pfad.move(to: CGPoint(x: 0, y: y))
                    pfad.addLine(to: CGPoint(x: flaeche.size.width, y: y))
                }
            }
            .stroke(
                Farbe.trennlinie.wert,
                style: StrokeStyle(lineWidth: Mass.haarlinie, dash: [Mass.strich, Mass.strichLuecke]))
        }
        .accessibilityHidden(true)
    }

    /// Das Datum: der erste Punkt links, der letzte rechts, der mittlere in der Mitte.
    private var datum: some View {
        ZStack {
            ForEach(Array(marken.enumerated()), id: \.offset) { stelle, marke in
                Text(marke.text)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: ausrichtung(stelle))
            }
        }
        .accessibilityHidden(true)
    }

    private func ausrichtung(_ stelle: Int) -> Alignment {
        if stelle == 0 { return .leading }
        return stelle == marken.count - 1 ? .trailing : .center
    }
}

/// Die Linie der Follower über den Zeitraum, mit blasser Fläche darunter und einem Punkt am Ende („jetzt“); links die Zahlen,
/// dahinter Hilfslinien, unten das Datum. Beim Erscheinen wird die Linie gezeichnet (Bewegung `wachsen`).
struct VerlaufLinie: View {
    let verlauf: ZahlenVerlauf
    var hoehe: CGFloat = Mass.diagrammHoehe
    @Environment(\.ohneBewegung) private var ohneBewegung
    @State private var gezeichnet = false

    var body: some View {
        let voll = gezeichnet || ohneBewegung
        let hoehen = verlauf.punkte.map { $0.followerPromille }
        AchsenRahmen(
            linien: verlauf.followerAchse, marken: verlauf.datumMarken, hoehe: hoehe,
            lage: { promille in
                // Die Linie läuft mit Rand `Mass.linienPunkt` (damit der Endpunkt nicht abgeschnitten wird).
                Mass.linienPunkt + (hoehe - 2 * Mass.linienPunkt) * (1 - CGFloat(promille) / 1000)
            }
        ) {
            ZStack {
                LinienZug(hoehen: hoehen, flaeche: true, rand: Mass.linienPunkt)
                    .fill(Farbe.akzent.wert.opacity(Mass.linienFlaeche))
                    .opacity(voll ? 1 : 0)
                LinienZug(hoehen: hoehen, rand: Mass.linienPunkt)
                    .trim(from: 0, to: voll ? 1 : 0)
                    .stroke(
                        Farbe.akzent.wert,
                        style: StrokeStyle(lineWidth: Mass.linienDicke, lineCap: .round, lineJoin: .round))
                endPunkt(hoehen)
                    .opacity(voll ? 1 : 0)
            }
            .animation(ohneBewegung ? nil : Bewegung.wachsen.animation, value: gezeichnet)
        }
        .onAppear { gezeichnet = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Follower, \(verlauf.vonText) bis \(verlauf.bisText), Stand \(verlauf.followerStandZeile)")
    }

    /// Der Punkt am Ende der Linie, mit Rand in der Farbe der Karte.
    private func endPunkt(_ hoehen: [Int]) -> some View {
        GeometryReader { flaeche in
            let rahmen = CGRect(origin: .zero, size: flaeche.size).insetBy(dx: Mass.linienPunkt, dy: Mass.linienPunkt)
            let ende = LinienZug.punkte(hoehen, in: rahmen).last ?? .zero
            Circle()
                .fill(Farbe.akzent.wert)
                .overlay(Circle().strokeBorder(Farbe.karte.wert, lineWidth: Mass.stempelRahmen))
                .frame(width: Mass.linienPunkt, height: Mass.linienPunkt)
                .position(ende)
        }
    }
}

/// Die Balken der Aufrufe über den Zeitraum: ein Balken je Punkt, der letzte (heute) im Akzent, die übrigen ruhig; links die Zahlen,
/// dahinter Hilfslinien, unten das Datum. Die Balken wachsen beim Erscheinen (Bewegung `wachsen`).
struct VerlaufBalken: View {
    let verlauf: ZahlenVerlauf
    var hoehe: CGFloat = Mass.diagrammHoehe
    @Environment(\.ohneBewegung) private var ohneBewegung
    @State private var gewachsen = false

    var body: some View {
        let voll = gewachsen || ohneBewegung
        let letzter = verlauf.punkte.count - 1
        AchsenRahmen(
            linien: verlauf.aufrufeAchse, marken: verlauf.datumMarken, hoehe: hoehe,
            lage: { promille in hoehe - Self.hoehe(promille: promille, gesamt: hoehe) }
        ) {
            HStack(alignment: .bottom, spacing: Abstand.winzig) {
                ForEach(Array(verlauf.punkte.enumerated()), id: \.offset) { stelle, punkt in
                    Rectangle()
                        .fill(stelle == letzter ? Farbe.akzent.wert : Farbe.balken.wert)
                        .frame(height: voll ? Self.hoehe(promille: punkt.aufrufePromille, gesamt: hoehe) : Mass.verlaufBalkenMin)
                        .clipShape(Self.form)
                        .animation(ohneBewegung ? nil : Bewegung.wachsen.gestaffelt(stelle), value: gewachsen)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: hoehe, alignment: .bottom)
        }
        .onAppear { gewachsen = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Aufrufe, \(verlauf.vonText) bis \(verlauf.bisText), zusammen \(verlauf.aufrufeSummeText), \(verlauf.aufrufeSchnittText)")
    }

    private static let form = UnevenRoundedRectangle(
        topLeadingRadius: Radius.saeule,
        bottomLeadingRadius: Radius.saeuleFuss,
        bottomTrailingRadius: Radius.saeuleFuss,
        topTrailingRadius: Radius.saeule,
        style: .continuous)

    /// Höhe eines Balkens in Punkten aus seinem Anteil (0…1000) am höchsten; eine Hilfslinie liegt auf der Höhe des Balkens mit ihrem Wert.
    private static func hoehe(promille: Int, gesamt: CGFloat) -> CGFloat {
        Mass.verlaufBalkenMin + (gesamt - Mass.verlaufBalkenMin) * CGFloat(promille) / 1000
    }
}

/// Eine Nebenzeile mit fetter Zahl (Auftrag D6, Punkt 2; Regel in VORGABE §3, gilt überall): „**+429** in 7 Tagen“, „**+18 %** zur Vorwoche“,
/// „Ø **1.949** am Tag“. Die Zahl ist fett und gleich groß wie die Zeile. Welche Stücke fett sind, sagt der Kern (`ZahlenSatz`).
struct Nebenzeile: View {
    let zeile: String
    var zeilen = 1

    init(_ zeile: String, zeilen: Int = 1) {
        self.zeile = zeile
        self.zeilen = zeilen
    }

    var body: some View {
        Text(text)
            .font(Schrift.nebentext.font)
            .foregroundStyle(Farbe.nebentext.wert)
            .lineLimit(zeilen)
            .multilineTextAlignment(.leading)
    }

    private var text: AttributedString {
        var ergebnis = AttributedString()
        for teil in ZahlenSatz.teile(zeile) {
            var stueck = AttributedString(teil.text)
            if teil.fett {
                stueck.inlinePresentationIntent = .stronglyEmphasized
                stueck.foregroundColor = Farbe.text.wert
            }
            ergebnis += stueck
        }
        return ergebnis
    }
}

/// Eine Zahl der Box oben auf dem Dashboard: der Titel („Follower“, „Aufrufe“) groß, darunter die große Zahl und eine kleine Zeile
/// („+429 in 7 Tagen“). Sie wird nicht angetippt; das Diagramm darunter zeigt immer die Aufrufe (Auftrag D4, Punkt 6).
/// Alle Texte kommen aus dem Kern (`UebersichtSicht`).
struct ZahlenAngabe: View {
    let titel: String
    let zahl: String
    let zeile: String

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.winzig) {
            Text(titel)
                .font(Schrift.zeilenTitel.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Text(zahl)
                .font(Schrift.zahlGross.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            Nebenzeile(zeile, zeilen: 2)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(titel), \(zahl), \(zeile)")
    }
}
