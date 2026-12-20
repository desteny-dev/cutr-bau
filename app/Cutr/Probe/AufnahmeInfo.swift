import SwiftUI
import DrehKern

// Das Menü „Optionen“ der Aufnahme-Seite (Auftrag D8, Punkt 7; D9; D10): Es öffnet sich über den Knopf „Optionen“ in der Ecke der
// Kamera-Box als Glas-Karte über der Seite; die Seite dahinter ist unscharf und abgedunkelt (`hinterUeberlagerung`). Welche Teile
// in welcher Reihenfolge darin stehen, entscheidet der Kern (`AufnahmeMenueTeil.teile`, Titel `.titel`): „Achtung“ (nur wenn eine
// Kamera warnt, dann oben), „Kameras“ (je eine kleine Vorschau; antippen = an/ab, die letzte bleibt; nur ab zwei Kameras),
// „Bildhilfen“ (Schärfe, Zebra, Gitter), „Kamera-Daten“ (Akku, Speicher, Temperatur, Verbindung) und „Dreh beenden“. Alles steht in
// einem festen Raster aus gleich großen Zellen, nichts bricht um. Alle Texte und Werte kommen fertig aus dem Kern
// (`AufnahmeKamera.warnungen`, `AufnahmeInfoZeile.werte`, `AufnahmeBildHilfe`); hier steht nur, wie sie aussehen.

/// Das Wort auf dem Knopf und über dem Menü.
enum AufnahmeOptionen {
    static let wort = "Optionen"
}

struct AufnahmeOptionenMenue: View {
    let ansicht: AufnahmeAnsicht
    /// Die Teile in ihrer Reihenfolge (vom Kern, `AufnahmeMenueTeil.teile`).
    let teile: [AufnahmeMenueTeil]
    /// Die Kameras, die gerade im Bild stehen.
    let sichtbar: [KameraBuchstabe]
    /// Die Kamera, deren Live-Bild im Bereich oben steht.
    let bildBei: KameraBuchstabe?
    let bild: AnyView
    let bildHilfen: Set<AufnahmeBildHilfe>
    let kameraTipp: (KameraBuchstabe) -> Void
    let hilfeTipp: (AufnahmeBildHilfe) -> Void
    /// „Dreh beenden“; nil = der Teil fehlt (die Seite hat keinen Weg zurück).
    let beenden: (() -> Void)?
    let schliessen: () -> Void
    /// E04: Inhalt der Teile, die die Seite mitbringt (Kamera vorn/hinten, Text); nil = der Teil fehlt.
    var zusatz: (AufnahmeMenueTeil) -> AnyView? = { _ in nil }

    private let spalten = [GridItem(.flexible(), spacing: Abstand.mittel), GridItem(.flexible(), spacing: Abstand.mittel)]

    /// Nur die Teile, die hier auch wirken („Dreh beenden“ nur mit einem Weg zurück, Kamera und Text nur mit Inhalt).
    private var sichtbareTeile: [AufnahmeMenueTeil] {
        teile.filter { teil in
            switch teil {
            case .beenden: return beenden != nil
            case .kameraSeite, .sprechArt, .probe: return zusatz(teil) != nil
            case .warnungen, .kameras, .bildHilfen, .kameraDaten: return true
            }
        }
    }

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
                Text(AufnahmeOptionen.wort)
                    .font(Schrift.abschnitt.font)
                    .foregroundStyle(Farbe.text.wert)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Abstand.mittel)
                schliessenKnopf
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.rand) {
                    ForEach(sichtbareTeile, id: \.self) { teil in
                        VStack(alignment: .leading, spacing: Abstand.mittel) {
                            if teil != .beenden {
                                titel(teil.titel)
                            }
                            inhalt(teil)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier(Bedienkennung.aufnahmeMenue(teil.rawValue))
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(Abstand.rand)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.karte, style: .continuous))
        .accessibilityAddTraits(.isModal)
    }

    @ViewBuilder
    private func inhalt(_ teil: AufnahmeMenueTeil) -> some View {
        switch teil {
        case .warnungen: achtung
        case .kameras: vorschauen
        case .bildHilfen: hilfen
        case .kameraSeite, .sprechArt, .probe: zusatz(teil) ?? AnyView(EmptyView())
        case .kameraDaten: daten
        case .beenden: beendenKnopf
        }
    }

    private func titel(_ text: String) -> some View {
        Text(text)
            .font(Schrift.nebentext.font)
            .foregroundStyle(Farbe.nebentext.wert)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Achtung

    /// Je Kamera mit Warnung eine Zeile: rotes „!“, Buchstabe und Name, dahinter die Sätze („Akku knapp“).
    private var achtung: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            ForEach(ansicht.kameras.filter { $0.hatWarnung }, id: \.buchstabe) { kamera in
                HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                    StandPunkt(.verzug, groesse: Mass.aufnahmeWarnZeichen)
                        .accessibilityHidden(true)
                    Text(kamera.buchstabe.rawValue + " · " + kamera.name)
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                        .fixedSize()
                    Text(kamera.warnungen.map { $0.satz }.joined(separator: " · "))
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: Mass.tippMin)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(kamera.vorlesen)
            }
        }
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
    /// Buchstabe und Name. Antippen schaltet die Kamera an oder ab. Im Bild = Rahmen in der Akzentfarbe und ein Haken, sonst ein leerer
    /// Kreis. Warnt die Kamera, sitzt das „!“ auf der Ecke der Pille.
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
                Text(kamera.buchstabe.rawValue + " · " + kamera.name)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, Abstand.mittel)
                    .padding(.vertical, Abstand.klein)
                    .glassEffect(.regular, in: .capsule)
                    .overlay(alignment: .topTrailing) {
                        if kamera.hatWarnung {
                            AufnahmeEckWarnung()
                        }
                    }
                    .padding(Abstand.mittel)
            }
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(form)
            .overlay {
                if imBild {
                    form.strokeBorder(Farbe.akzent.wert, lineWidth: Mass.auswahlRahmen)
                }
            }
            .overlay(alignment: .topTrailing) {
                // An oder ab auf einen Blick: im Bild ein Haken, sonst ein leerer Kreis.
                Image(systemName: imBild ? "checkmark.circle.fill" : "circle")
                    .font(Schrift.symbol.font)
                    .foregroundStyle(imBild ? Farbe.akzent.wert : Farbe.text.wert)
                    .padding(Abstand.mittel)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(kamera.vorlesen + (imBild ? ", im Bild" : ""))
        .accessibilityAddTraits(imBild ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_" + kamera.buchstabe.rawValue))
    }

    // MARK: Daten je Kamera

    private var daten: some View {
        VStack(alignment: .leading, spacing: Abstand.rand) {
            ForEach(ansicht.infoNachProblem, id: \.buchstabe) { zeile in
                AufnahmeInfoBlock(zeile: zeile)
            }
        }
    }

    // MARK: Bildhilfen

    private var hilfen: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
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

    // MARK: Dreh beenden

    /// Eine ganze Reihe, mindestens 44 pt hoch: zurück zur Video-Seite; die Takes bleiben.
    private var beendenKnopf: some View {
        Taste(haptik: .mittel, aktion: {
            schliessen()
            beenden?()
        }) {
            HStack(spacing: Abstand.mittel) {
                Image(systemName: "stop.circle")
                    .font(Schrift.symbol.font)
                    .accessibilityHidden(true)
                Text(AufnahmeMenueTeil.beenden.titel)
                    .font(Schrift.knopf.font)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Farbe.text.wert)
            .padding(.horizontal, Abstand.rand)
            .frame(maxWidth: .infinity, minHeight: Mass.tippMin)
            .background(Farbe.fuellung.wert, in: Capsule())
            .contentShape(Capsule())
        }
        .accessibilityLabel(AufnahmeMenueTeil.beenden.titel)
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

/// Eine Kamera im Menü (D7: festes Raster, nichts bricht um; D9: übersichtlich): Kopf mit Buchstabe und Name, darunter die vier
/// Werte Akku, Speicher, Temperatur, Verbindung in einem Raster aus gleich großen Zellen (zwei Spalten, zwei Reihen; bei größter
/// Schrift eine Spalte). Jede Zelle: Zeichen und Wort klein oben, der Wert darunter. Hat die Kamera mit einem Wert ein Problem, steht
/// statt des Zeichens das „!“ – kein Satz wie „Akku knapp“. Nur ein Fehler des Geräts („Speicher voll“), den kein Wert zeigt, steht als
/// Satz darunter. Kameras mit Problem stehen oben (Reihenfolge vom Kern).
struct AufnahmeInfoBlock: View {
    let zeile: AufnahmeInfoZeile
    @Environment(\.dynamicTypeSize) private var schriftGroesse

    private var spalten: [GridItem] {
        let zahl = schriftGroesse.isAccessibilitySize ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: Abstand.mittel, alignment: .topLeading), count: zahl)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            kopf
            LazyVGrid(columns: spalten, alignment: .leading, spacing: Abstand.mittel) {
                ForEach(zeile.werte, id: \.art) { wert in
                    zelle(wert)
                }
            }
            ForEach(zeile.fehlerSaetze, id: \.self) { satz in
                Text(satz)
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
                        AufnahmeEckWarnung()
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

    /// Eine Zelle: oben Zeichen (oder „!“) und Wort klein, darunter der Wert in einer Zeile; alle Zellen gleich groß.
    private func zelle(_ wert: AufnahmeInfoWert) -> some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            HStack(spacing: Abstand.klein) {
                zeichen(wert)
                Text(wert.wort)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Text(wert.text)
                .font(Schrift.chip.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(Abstand.normal)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Farbe.fuellung.wert, in: RoundedRectangle(cornerRadius: Radius.plakette, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// Das Zeichen des Werts, oder das „!“, wenn die Kamera damit ein Problem hat. Immer gleich breit.
    private func zeichen(_ wert: AufnahmeInfoWert) -> some View {
        Group {
            if wert.problem {
                StandPunkt(.verzug, groesse: Mass.aufnahmeWarnZeichen)
            } else {
                Image(systemName: wert.art.symbol)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: Mass.aufnahmeWarnZeichen, height: Mass.aufnahmeWarnZeichen, alignment: .center)
    }
}

extension AufnahmeWarnungArt {
    /// Das Zeichen eines Werts im Kamera-Menü.
    var symbol: String {
        switch self {
        case .akku: return "battery.50"
        case .speicher: return "sdcard"
        case .hitze: return "thermometer.medium"
        case .verbindung: return "wifi"
        case .fehler: return "exclamationmark.triangle"
        }
    }
}

// MARK: - Bildhilfen über dem Bild

/// G1 (A6/A7): Was über dem Live-Bild liegt: Gitter, Zebra und Schärfe-Hilfe genau auf dem Rechteck, in dem das Bild liegt
/// (eingepasst, nicht auf der ganzen Box), dazu der Satz, wenn die Haltung nicht zum Format passt. Der Stand kommt von der
/// Kamera (`BildHilfenQuelle`, ein paar Mal je Sekunde gelesen); Rechteck und Zellen rechnet der Kern (`BildHilfenStand`).
/// Ohne Quelle (Platzhalter, Test-Video) liegt das Gitter auf der ganzen Fläche wie das Bild.
struct AufnahmeBildUeberlagerung: View {
    let hilfen: Set<AufnahmeBildHilfe>
    let quelle: BildHilfenQuelle?

    var body: some View {
        Group {
            if let quelle {
                TimelineView(.periodic(from: .now, by: 1.0 / Double(BildHilfenAnalyse.bilderJeSekunde))) { _ in
                    zeichnen(quelle.stand())
                }
            } else {
                zeichnen(nil)
            }
        }
        .onChange(of: hilfen, initial: true) { _, neu in
            quelle?.aktiv = AufnahmeBildHilfe.brauchtBilder(neu)
        }
        .onDisappear { quelle?.aktiv = false }
    }

    private func zeichnen(_ stand: BildHilfenStand?) -> some View {
        GeometryReader { flaeche in
            let bild = stand?.bildRechteck(flaecheBreite: flaeche.size.width, flaecheHoehe: flaeche.size.height)
                ?? BildRechteck(x: 0, y: 0, breite: flaeche.size.width, hoehe: flaeche.size.height)
            ZStack(alignment: .top) {
                if let stand, hilfen.contains(.schaerfe) {
                    zellen(BildHilfenStand.zellen(stand.schaerfe, in: bild))
                        .fill(Farbe.akzent.wert.opacity(0.7))
                }
                if let stand, hilfen.contains(.zebra) {
                    streifen(BildHilfenStand.zellen(stand.zebra, in: bild), groesse: flaeche.size)
                }
                if hilfen.contains(.gitter) {
                    gitter(bild)
                        .stroke(Farbe.text.wert.opacity(0.6), lineWidth: Mass.haarlinie * 2)
                }
                if let satz = stand?.hinweis {
                    Text(satz)
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.text.wert)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Abstand.mittel)
                        .padding(.vertical, Abstand.klein)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.top, Abstand.normal)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier(Bedienkennung.aufnahme("haltung_hinweis"))
                }
            }
            .frame(width: flaeche.size.width, height: flaeche.size.height, alignment: .top)
        }
        .allowsHitTesting(false)
    }

    private func gitter(_ bild: BildRechteck) -> Path {
        let linien = bild.gitterLinien
        return Path { weg in
            for x in linien.senkrecht {
                weg.move(to: CGPoint(x: x, y: bild.y))
                weg.addLine(to: CGPoint(x: x, y: bild.y + bild.hoehe))
            }
            for y in linien.waagrecht {
                weg.move(to: CGPoint(x: bild.x, y: y))
                weg.addLine(to: CGPoint(x: bild.x + bild.breite, y: y))
            }
        }
    }

    private func zellen(_ liste: [BildRechteck]) -> Path {
        Path { weg in
            for z in liste {
                weg.addRect(CGRect(x: z.x, y: z.y, width: z.breite, height: z.hoehe))
            }
        }
    }

    /// Zebra: schräge Streifen, nur in den zu hellen Zellen.
    private func streifen(_ liste: [BildRechteck], groesse: CGSize) -> some View {
        let abstand = Mass.haarlinie * 12
        let laenge = groesse.width + groesse.height
        return Path { weg in
            var x = -groesse.height
            while x < laenge {
                weg.move(to: CGPoint(x: x, y: groesse.height))
                weg.addLine(to: CGPoint(x: x + groesse.height, y: 0))
                x += abstand
            }
        }
        .stroke(Farbe.balken.wert, lineWidth: Mass.haarlinie * 4)
        .mask { zellen(liste).fill(Farbe.text.wert) }
    }
}

/// Die Marke im Bild, solange Zebra oder Schärfe an ist (kleine Glas-Kapsel oben rechts): je Hilfe ihr Symbol und ihr Wort
/// (G1, A7). Welche Hilfen dort stehen, sagt der Kern (`AufnahmeBildHilfe.marke`).
struct AufnahmeBildHilfenMarke: View {
    let hilfen: Set<AufnahmeBildHilfe>

    var body: some View {
        let liste = AufnahmeBildHilfe.marke(hilfen)
        if !liste.isEmpty {
            HStack(spacing: Abstand.mittel) {
                ForEach(liste, id: \.self) { hilfe in
                    Label(hilfe.wort, systemImage: hilfe.symbol)
                        .labelStyle(.titleAndIcon)
                }
            }
            .font(Schrift.nebentext.font)
            .foregroundStyle(Farbe.text.wert)
            .lineLimit(1)
            .padding(.horizontal, Abstand.mittel)
            .padding(.vertical, Abstand.klein)
            .glassEffect(.regular, in: .capsule)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(Bedienkennung.aufnahme("hilfe_marke"))
        }
    }
}
