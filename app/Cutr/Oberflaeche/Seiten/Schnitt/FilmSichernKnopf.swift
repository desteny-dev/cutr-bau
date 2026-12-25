import SwiftUI
import DrehKern

// Auftrag SI, SN: „Film sichern“ steht im Schnitt immer oben rechts im Bild, ein Kreis wie die übrigen Knöpfe dort. Während des Baus
// läuft der Fortschritt als Ring darin, ein Tipp bricht ab. Was dabei herauskam, steht unter dem Film-Streifen (`SchnittUntenAnsicht`).
// Gesichert wird der Film, den der Schnitt zeigt (`FilmSicherer.quelle`); die Oberfläche rechnet nichts.

struct FilmSichernKnopf: View {
    let sicherer: FilmSicherer

    /// Durchmesser und Stärke des Rings, Kante des Vierecks zum Abbrechen.
    private static let ring: CGFloat = 31
    private static let ringBreite: CGFloat = 3
    private static let viereck: CGFloat = 8

    var body: some View {
        let baut = sicherer.stand == .baut
        let aktiv = baut || sicherer.kannSichern
        Taste(haptik: baut ? .leicht : .mittel, aktion: tippen) {
            if baut {
                fortschritt
                    .frame(width: Mass.schalterHoehe, height: Mass.schalterHoehe)
                    .background(Farbe.karte.wert.opacity(BildKreis.glas), in: Circle())
                    .frame(width: Mass.tippMin, height: Mass.tippMin)
                    .contentShape(Rectangle())
            } else {
                BildKreis(symbol: SchnittMoeglichkeit.sichern.symbol)
            }
        }
        .disabled(!aktiv)
        .opacity(aktiv ? 1 : SchnittFlaeche.blass)
        .accessibilityLabel(baut ? FilmSichernText.baut : FilmSichernText.sichern)
        .accessibilityValue(baut ? FilmSichernText.prozent(sicherer.fortschritt) : "")
        .accessibilityHint(baut ? FilmSichernText.abbrechen : "")
        .accessibilityIdentifier(Bedienkennung.schneiden("sichern"))
    }

    private var fortschritt: some View {
        ZStack {
            Circle()
                .stroke(Farbe.fuellung.wert, lineWidth: Self.ringBreite)
            Circle()
                .trim(from: 0, to: max(0.02, min(1, sicherer.fortschritt)))
                .stroke(Farbe.akzent.wert, style: StrokeStyle(lineWidth: Self.ringBreite, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(Bewegung.tipp.animation, value: sicherer.fortschritt)
            Farbe.text.wert
                .frame(width: Self.viereck, height: Self.viereck)
                .clipShape(Rundung.rund(Abstand.winzig))
        }
        .frame(width: Self.ring, height: Self.ring)
    }

    private func tippen() {
        if sicherer.stand == .baut {
            sicherer.abbrechen()
        } else {
            sicherer.sichern()
        }
    }
}
