import SwiftUI
import DrehKern

// Das Kamera-Menü der Aufnahme-Seite (Auftrag D8, Punkt 7): Es öffnet sich unter „A ▾“ im Kopf als Glas-Karte über der Seite; die Seite
// dahinter ist unscharf (`hinterUeberlagerung`). Von oben nach unten: die Kameras mit je einer kleinen Vorschau (antippen nimmt eine
// ins Bild oder heraus), die Anzeige (A · A + B · Alle), die Daten je Kamera (Akku, Speicher, Wärme, Verbindung) und die einfachen
// Bildhilfen (Schärfe, Zebra, Gitter). Alles steht in einem festen Raster aus gleich großen Zellen, nichts bricht um. Alle Texte,
// die Wahl der Anzeige und die Kamera-Daten kommen fertig aus dem Kern (`AufnahmeKameraAnzeige`, `AufnahmeInfoZeile`,
// `AufnahmeBildHilfe`); hier steht nur, wie sie aussehen.

struct AufnahmeKameraMenue: View {
    let ansicht: AufnahmeAnsicht
    /// Die Kameras, die gerade im Bild stehen.
    let sichtbar: [KameraBuchstabe]
    /// Die Kamera, deren Live-Bild im Bereich oben steht.
    let bildBei: KameraBuchstabe?
    let bild: AnyView
    let bildHilfen: Set<AufnahmeBildHilfe>
    let kameraTipp: (KameraBuchstabe) -> Void
    let voreinstellung: ([KameraBuchstabe]) -> Void
    let hilfeTipp: (AufnahmeBildHilfe) -> Void
    let schliessen: () -> Void

    private let spalten = [GridItem(.flexible(), spacing: Abstand.mittel), GridItem(.flexible(), spacing: Abstand.mittel)]

    private var verfuegbar: [KameraBuchstabe] { ansicht.kameras.map(\.buchstabe) }

    var body: some View {
        ZStack {
            // Ein Tipp neben die Karte schließt sie.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { schliessen() }
                .accessibilityHidden(true)
            karte
                .frame(maxWidth: Mass.aufnahmeInfoBreite, maxHeight: Mass.aufnahmeInfoHoehe)
                .padding(.horizontal, Abstand.seite)
                .padding(.vertical, Abstand.gross)
                .transition(Bewegung.vonUnten)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_menue_ansicht"))
    }

    private var karte: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            HStack {
                Text("Kameras")
                    .font(Schrift.abschnitt.font)
                    .foregroundStyle(Farbe.text.wert)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Abstand.mittel)
                schliessenKnopf
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.rand) {
                    vorschauen
                    anzeige
                    daten
                    hilfen
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(Abstand.rand)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.karte, style: .continuous))
        .accessibilityAddTraits(.isModal)
    }

    private func titel(_ text: String) -> some View {
        Text(text)
            .font(Schrift.nebentext.font)
            .foregroundStyle(Farbe.nebentext.wert)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Vorschau je Kamera

    private var vorschauen: some View {
        LazyVGrid(columns: spalten, spacing: Abstand.mittel) {
            ForEach(ansicht.kameras, id: \.buchstabe) { kamera in
                vorschau(kamera)
            }
        }
    }

    /// Eine kleine Vorschau (16 : 9): das Live-Bild bei der Kamera, deren Bild gewählt ist, bei den anderen die ruhige Fläche; unten
    /// Buchstabe und Name. Im Bild = Rahmen in der Akzentfarbe. Warnt die Kamera, steht das „!“ dabei.
    private func vorschau(_ kamera: AufnahmeKamera) -> some View {
        let imBild = sichtbar.contains(kamera.buchstabe)
        let form = RoundedRectangle(cornerRadius: Radius.kachelBild, style: .continuous)
        return Taste(haptik: .auswahl, aktion: { kameraTipp(kamera.buchstabe) }) {
            ZStack(alignment: .bottomLeading) {
                if kamera.buchstabe == bildBei {
                    bild
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                } else {
                    AufnahmeBildPlatzhalter()
                }
                HStack(spacing: Abstand.klein) {
                    Text(kamera.buchstabe.rawValue + " · " + kamera.name)
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if kamera.hatWarnung {
                        StandPunkt(.verzug, groesse: Mass.aufnahmeWarnZeichen)
                    }
                }
                .padding(.horizontal, Abstand.mittel)
                .padding(.vertical, Abstand.klein)
                .glassEffect(.regular, in: .capsule)
                .padding(Abstand.mittel)
            }
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(form)
            .overlay {
                if imBild {
                    form.strokeBorder(Farbe.akzent.wert, lineWidth: Mass.auswahlRahmen)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(kamera.vorlesen + (imBild ? ", im Bild" : ""))
        .accessibilityAddTraits(imBild ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_" + kamera.buchstabe.rawValue))
    }

    // MARK: Anzeige: A · A + B · Alle

    private var anzeige: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            titel("Anzeige")
            HStack(spacing: Abstand.mittel) {
                ForEach(Array(AufnahmeKameraAnzeige.voreinstellungen(verfuegbar: verfuegbar).enumerated()), id: \.offset) { _, wahl in
                    AufnahmeZelle(
                        text: AufnahmeKameraAnzeige.wahlText(gewaehlt: wahl, verfuegbar: verfuegbar),
                        gewaehlt: wahl == sichtbar,
                        kennung: Bedienkennung.aufnahme("anzeige_" + wahl.map(\.rawValue).joined()),
                        aktion: { voreinstellung(wahl) })
                }
            }
        }
    }

    // MARK: Daten je Kamera

    private var daten: some View {
        VStack(alignment: .leading, spacing: Abstand.rand) {
            titel("Kamera-Daten")
            ForEach(ansicht.infoNachProblem, id: \.buchstabe) { zeile in
                AufnahmeInfoBlock(zeile: zeile)
            }
        }
    }

    // MARK: Bildhilfen

    private var hilfen: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            titel("Bildhilfen")
            HStack(spacing: Abstand.mittel) {
                ForEach(AufnahmeBildHilfe.allCases, id: \.self) { hilfe in
                    AufnahmeZelle(
                        text: hilfe.wort, symbol: hilfe.symbol, gewaehlt: bildHilfen.contains(hilfe),
                        kennung: Bedienkennung.aufnahme("hilfe_" + hilfe.rawValue), aktion: { hilfeTipp(hilfe) })
                }
            }
            if let erste = AufnahmeBildHilfe.allCases.first(where: { bildHilfen.contains($0) }) {
                Text(erste.zeile)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private var schliessenKnopf: some View {
        Taste(haptik: .leicht, aktion: schliessen) {
            Image(systemName: "xmark")
                .font(Schrift.symbol.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .contentShape(Circle())
        }
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Schließen")
        .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_menue_zu"))
    }
}

/// Eine Kamera im Menü (D7: festes Raster, nichts bricht um): Kopf mit Buchstabe und Name, darunter die vier Werte
/// in einem Raster aus vier Spalten (Zeichen, Wert, Zeichen, Wert) und zwei Reihen: oben Akku und Speicher, unten Wärme und
/// Verbindung. Jede Zelle ist eine Zeile; ist der Platz knapp, schrumpft die Schrift ein wenig, sie bricht nie um. Bei
/// größter Schrift steht ein Wert je Reihe (zwei Spalten). Bei Problem steht statt des Zeichens das „!“; der Satz dazu steht
/// darunter und darf umbrechen, er ist ein Satz, kein Wert. Kameras mit Problem stehen oben (Reihenfolge vom Kern).
struct AufnahmeInfoBlock: View {
    let zeile: AufnahmeInfoZeile
    @Environment(\.dynamicTypeSize) private var schriftGroesse

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            kopf
            raster
            ForEach(zeile.warnungen, id: \.art) { warnung in
                Text(warnung.satz)
                    .font(Schrift.chip.font)
                    .foregroundStyle(Farbe.text.wert)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.aufnahme("info_" + zeile.buchstabe.rawValue))
    }

    private var kopf: some View {
        HStack(spacing: Abstand.normal) {
            Text(zeile.buchstabe.rawValue)
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Mass.aufnahmePunkt, height: Mass.aufnahmePunkt)
                .background(Farbe.fuellung.wert, in: Circle())
                .overlay(alignment: .topTrailing) {
                    if zeile.hatProblem {
                        StandPunkt(.verzug, groesse: Mass.aufnahmeWarnZeichen)
                            .offset(x: Abstand.klein, y: -Abstand.klein)
                    }
                }
                .accessibilityHidden(true)
            Text(zeile.name)
                .font(Schrift.zeilenTitel.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
    }

    /// Vier Spalten, zwei Reihen. Die Spalten für die Zeichen sind gleich breit, die für die Werte teilen sich den Rest.
    @ViewBuilder
    private var raster: some View {
        if schriftGroesse.isAccessibilitySize {
            Grid(alignment: .leading, horizontalSpacing: Abstand.klein, verticalSpacing: Abstand.mittel) {
                GridRow { zeichen("battery.50", .akku); text(zeile.akkuText) }
                GridRow { zeichen("sdcard", .speicher); text(zeile.speicherText) }
                GridRow { zeichen("thermometer.medium", .hitze); text(zeile.hitzeText) }
                GridRow { zeichen("wifi", .verbindung); text(zeile.verbindungText) }
            }
        } else {
            Grid(alignment: .leading, horizontalSpacing: Abstand.klein, verticalSpacing: Abstand.mittel) {
                GridRow {
                    zeichen("battery.50", .akku)
                    text(zeile.akkuText)
                    zeichen("sdcard", .speicher)
                    text(zeile.speicherText)
                }
                GridRow {
                    zeichen("thermometer.medium", .hitze)
                    text(zeile.hitzeText)
                    zeichen("wifi", .verbindung)
                    text(zeile.verbindungText)
                }
            }
        }
    }

    /// Das Zeichen des Werts, oder das „!“, wenn die Kamera damit ein Problem hat. Immer gleich breit.
    private func zeichen(_ symbol: String, _ art: AufnahmeWarnungArt) -> some View {
        Group {
            if zeile.hatProblemMit(art) {
                StandPunkt(.verzug, groesse: Mass.aufnahmeWarnZeichen)
            } else {
                Image(systemName: symbol)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: Mass.aufnahmeWarnZeichen, alignment: .center)
    }

    /// Der Wert: genau eine Zeile, nimmt den Platz seiner Spalte, schrumpft bei Bedarf bis 75 %, bricht nie um.
    private func text(_ wert: String) -> some View {
        Text(wert)
            .font(Schrift.chip.font)
            .foregroundStyle(Farbe.text.wert)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Gitter über dem Bild

/// Die Bildhilfe „Gitter“: zwei senkrechte und zwei waagrechte Linien in Dritteln über dem Live-Bild. Schärfe und Zebra brauchen die
/// Pixel der Kamera (Aufnahme-Modul) und zeigen bis dahin nur die Marke „Schärfe“ bzw. „Zebra“ im Bild (`AufnahmeBildHilfenMarke`).
struct AufnahmeGitter: View {
    var body: some View {
        GeometryReader { flaeche in
            Path { weg in
                for teil in [1.0, 2.0] {
                    let x = flaeche.size.width * teil / 3
                    let y = flaeche.size.height * teil / 3
                    weg.move(to: CGPoint(x: x, y: 0))
                    weg.addLine(to: CGPoint(x: x, y: flaeche.size.height))
                    weg.move(to: CGPoint(x: 0, y: y))
                    weg.addLine(to: CGPoint(x: flaeche.size.width, y: y))
                }
            }
            .stroke(Farbe.text.wert.opacity(0.6), lineWidth: Mass.haarlinie * 2)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Die Marke im Bild, solange eine Bildhilfe an ist (kleine Glas-Kapsel oben rechts).
struct AufnahmeBildHilfenMarke: View {
    let hilfen: Set<AufnahmeBildHilfe>

    var body: some View {
        let text = AufnahmeBildHilfe.allCases.filter { hilfen.contains($0) && $0 != .gitter }.map(\.wort).joined(separator: " · ")
        if !text.isEmpty {
            Text(text)
                .font(Schrift.nebentext.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .padding(.horizontal, Abstand.mittel)
                .padding(.vertical, Abstand.klein)
                .glassEffect(.regular, in: .capsule)
                .accessibilityIdentifier(Bedienkennung.aufnahme("hilfe_marke"))
        }
    }
}
