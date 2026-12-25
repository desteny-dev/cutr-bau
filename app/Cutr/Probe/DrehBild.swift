import SwiftUI
import DrehKern

// Die Bausteine rund um das Bild der Film-Seite (Auftrag FP2: aus den Dateien der alten Aufnahme- und Probe-Seite hierher gezogen,
// als die Hör-Probe aus der App genommen wurde): Maße, Bild-Platzhalter, Gitter über dem Live-Bild und das „!“ auf einer Ecke.
// Die Regeln dazu stehen im Kern.

extension Mass {
    /// Die großen runden Knöpfe (Stopp, Weiter, Nochmal, Von vorn, Start): mindestens 64 pt.
    static let aufnahmeKnopf: CGFloat = 64
    /// Kamera-Punkt (A, B, C): sichtbar 32 pt, die Tippfläche darum ist 44 × 44.
    static let aufnahmePunkt: CGFloat = 32
    /// Das „!“ auf der Ecke einer Pille. Ab dieser Größe zeigt `StandPunkt` das „!“ (`Mass.standPunktMitZeichen`).
    static let aufnahmeWarnZeichen: CGFloat = 16
    /// So breit ist die Figur im Platzhalter-Bild.
    static let aufnahmeFigur: CGFloat = 160
    /// Timeline: der Zeiger, der senkrecht durch alle Ebenen läuft.
    static let zeigerBreite: CGFloat = 2
    /// Der sichtbare Strich des Griffs.
    static let aufnahmeGriffStrich = CGSize(width: 36, height: 4)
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

/// Was SwiftUI über das Live-Bild legt: das Gitter genau auf dem Rechteck, in dem das Bild liegt, und der Satz, wenn die Haltung
/// nicht zum Format passt. Schärfe, Zu hell und Wasserwaage zeichnet die Vorschau selbst (`KameraHilfenAnsicht`); sie erfährt von
/// hier, welche Hilfen an sind, und nur von hier. Ohne Quelle (Platzhalter, Test-Video) liegt das Gitter auf dem ganzen Bild.
struct AufnahmeBildUeberlagerung: View {
    let hilfen: Set<AufnahmeBildHilfe>
    let quelle: BildHilfenQuelle?
    /// Das ganze Bild (`DrehAufteilung.bildInhalt`), mittig hinter dieser Fläche. Darauf liegt das Gitter; der Satz bleibt in der Fläche.
    let inhalt: BildRechteck

    /// Haltung und Format ändern sich selten: Zweimal je Sekunde nachsehen reicht.
    private static let nachsehenS = 0.5

    var body: some View {
        Group {
            if let quelle {
                TimelineView(.periodic(from: .now, by: Self.nachsehenS)) { _ in
                    zeichnen(quelle.stand())
                }
            } else {
                zeichnen(nil)
            }
        }
        .onChange(of: hilfen, initial: true) { _, neu in quelle?.hilfen = neu }
        .onDisappear { quelle?.hilfen = [] }
    }

    private func zeichnen(_ stand: BildHilfenStand?) -> some View {
        GeometryReader { flaeche in
            let bild = stand?.bildRechteck(flaecheBreite: inhalt.breite, flaecheHoehe: inhalt.hoehe)
                ?? BildRechteck(x: 0, y: 0, breite: inhalt.breite, hoehe: inhalt.hoehe)
            ZStack(alignment: .top) {
                if hilfen.contains(.gitter) {
                    gitter(bild)
                        .stroke(Farbe.text.wert.opacity(0.26), lineWidth: 1)
                        .frame(width: CGFloat(inhalt.breite), height: CGFloat(inhalt.hoehe))
                        .frame(width: flaeche.size.width, height: flaeche.size.height)
                        .accessibilityHidden(true)
                }
                if let satz = stand?.hinweis {
                    Text(satz)
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.text.wert)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Abstand.mittel)
                        .padding(.vertical, Abstand.klein)
                        .background(Farbe.karte.wert.opacity(BildKreis.glas), in: Capsule())
                        // Unter Zurück und dem Schalter, vor den Hilfen rechts.
                        .padding(.top, Mass.tippMin + Abstand.mittel)
                        .padding(.horizontal, Mass.tippMin + Abstand.mittel)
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
}
