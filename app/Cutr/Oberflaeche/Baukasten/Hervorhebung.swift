import SwiftUI

// Hervorheben (langes Drücken auf ein Video), Version 5: Die Videos des Formats bekommen einen Rahmen in der Farbe des Formats,
// alle übrigen bleiben genau wie sie sind (nichts wird grau). Unten über der Leiste steht, was gerade hervorgehoben ist, mit
// dem Knopf „Beenden“. Tippen auf ein Video öffnet es wie immer.

extension View {
    /// Legt um die Fläche den Rahmen eines hervorgehobenen Videos (in der Farbe des Formats); `an` = false ändert nichts.
    /// `einzug` rückt den Rahmen nach innen (in einer Zeile, damit er die Kante der Karte nicht berührt).
    func formatRahmen(_ an: Bool, farbe: FormatFarbe, radius: CGFloat, einzug: CGFloat = 0) -> some View {
        overlay {
            if an {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(farbe.wert, lineWidth: Mass.hervorhebungRand)
                    .padding(einzug)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(Bewegung.wechsel.animation, value: an)
    }
}

/// Die Leiste „D hervorgehoben · Beenden“: ein Punkt in der Farbe des Formats, der Name, rechts der Knopf. Steht auf Glas
/// (Ebene ③), weil sie über dem Inhalt schwebt.
struct HervorhebungsLeiste: View {
    let name: String
    let farbe: FormatFarbe
    let beenden: () -> Void

    var body: some View {
        HStack(spacing: Abstand.mittel) {
            Circle()
                .fill(farbe.wert)
                .frame(width: Mass.formatPunkt, height: Mass.formatPunkt)
                .accessibilityHidden(true)
            Text("\(name) hervorgehoben")
                .font(Schrift.chip.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
            Text("·")
                .font(Schrift.chip.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .accessibilityHidden(true)
            Taste(haptik: .leicht, aktion: beenden) {
                Text("Beenden")
                    .font(Schrift.chip.font)
                    .foregroundStyle(Farbe.akzent.wert)
                    .frame(minHeight: Mass.tippMin)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier(Bedienkennung.hervorhebungBeenden)
        }
        .padding(.leading, Abstand.rand)
        .padding(.trailing, Abstand.normal)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.hervorhebungLeiste)
    }
}
