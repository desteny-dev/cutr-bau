import SwiftUI
import DrehKern

// Die Bausteine rund um das Bild der Film-Seite (Auftrag FP2: aus den Dateien der alten Aufnahme- und Probe-Seite hierher gezogen,
// als die Hör-Probe aus der App genommen wurde): Maße, Bild-Platzhalter, Bildhilfen über dem Live-Bild, das „!“ auf einer Ecke
// und die Zelle der Raster im Kamera-Blatt. Die Regeln dazu stehen im Kern.

extension Mass {
    /// Die großen runden Knöpfe (Stopp, Weiter, Nochmal, Von vorn, Start): mindestens 64 pt.
    static let aufnahmeKnopf: CGFloat = 64
    /// Kamera-Punkt (A, B, C): sichtbar 32 pt, die Tippfläche darum ist 44 × 44.
    static let aufnahmePunkt: CGFloat = 32
    /// Der rote Punkt vor der laufenden Zeit.
    static let aufnahmeRec: CGFloat = 10
    /// Das „!“ auf der Ecke einer Pille. Ab dieser Größe zeigt `StandPunkt` das „!“ (`Mass.standPunktMitZeichen`).
    static let aufnahmeWarnZeichen: CGFloat = 16
    /// So breit ist die Figur im Platzhalter-Bild.
    static let aufnahmeFigur: CGFloat = 160
    /// So breit wird das Kamera-Menü und das Pop-up zum Take höchstens.
    static let aufnahmeInfoBreite: CGFloat = 420
    /// Timeline: der Zeiger, der senkrecht durch alle Ebenen läuft.
    static let zeigerBreite: CGFloat = 2
    /// D10: So hoch ist ein Griff zwischen zwei Bereichen im Aufbau (die Lücke); seine Tippfläche ist trotzdem 44 pt hoch.
    static let aufnahmeGriffLuecke: CGFloat = 12
    /// Der sichtbare Strich des Griffs.
    static let aufnahmeGriffStrich = CGSize(width: 36, height: 4)
    /// So weit verschiebt ein Wisch mit VoiceOver (Anpassen) die Grenze.
    static let aufnahmeGriffSchritt: CGFloat = 40
}

/// Das Live-Bild im Katalog (und wo es keine Kamera gibt): die ruhige Fläche mit der Figur, wie ein Vorschaubild ohne Bild.
struct AufnahmeBildPlatzhalter: View {
    var body: some View {
        ZStack {
            Farbe.vorschau.wert
            Image(systemName: "person.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(Farbe.vorschauFigur.wert)
                .frame(maxWidth: Mass.aufnahmeFigur)
                .accessibilityHidden(true)
        }
    }
}

/// Das „!“ auf der Ecke einer Pille (z. B. ein Gerät mit Warnung): halb über dem Rand, fängt keine Tipps ab.
struct AufnahmeEckWarnung: View {
    var body: some View {
        StandPunkt(.verzug, groesse: Mass.aufnahmeWarnZeichen)
            .offset(x: Abstand.klein, y: -Abstand.klein)
            .allowsHitTesting(false)
    }
}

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

/// Eine Zelle in den Rastern der Aufnahme (Wahl, Takes-Pop-up, Bildhilfen): immer gleich hoch, füllt ihre Spalte, der Text steht auf
/// einer Zeile und bricht nie um. Gewählt = Rahmen in der Akzentfarbe und volle Füllung.
struct AufnahmeZelle: View {
    let text: String
    var symbol: String?
    var gewaehlt = false
    var kennung: String
    var aktion: (() -> Void)?

    var body: some View {
        if let aktion {
            Taste(haptik: .auswahl, aktion: aktion) { inhalt }
                .accessibilityLabel(text)
                .accessibilityAddTraits(gewaehlt ? [.isSelected, .isButton] : .isButton)
                .accessibilityIdentifier(kennung)
        } else {
            inhalt
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(kennung)
        }
    }

    private var inhalt: some View {
        HStack(spacing: Abstand.klein) {
            if let symbol {
                Image(systemName: symbol)
                    .font(Schrift.symbol.font)
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(Schrift.chip.font)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundStyle(Farbe.text.wert)
        .padding(.horizontal, Abstand.mittel)
        .frame(maxWidth: .infinity)
        .frame(height: Mass.tippMin)
        .background(gewaehlt ? Farbe.auswahl.wert : Farbe.fuellung.wert, in: Rundung.rund(Radius.plakette))
        .overlay {
            if gewaehlt {
                Rundung.rund(Radius.plakette)
                    .strokeBorder(Farbe.akzent.wert, lineWidth: Mass.auswahlRahmen)
            }
        }
        .contentShape(Rectangle())
    }
}
