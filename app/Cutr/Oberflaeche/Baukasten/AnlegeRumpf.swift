import SwiftUI

/// Der gemeinsame Aufbau der Blätter zum Anlegen (Kanal, Format, Video): eine oder mehrere Karten mit den Feldern, darunter die
/// Sätze, wenn die Eingabe nicht gilt (jeder als Warn-Zeile; die Eingabe bleibt stehen), unten der Hauptknopf.
/// Die Sätze liefert der Kern; hier steht nur, wie sie aussehen.
struct AnlegeRumpf<Felder: View>: View {
    let saetze: [String]
    let knopfTitel: String
    let knopfKennung: String
    /// Solange der Schritt läuft, nimmt der Knopf keinen zweiten Tipp an.
    let laeuft: Bool
    let aktion: () -> Void
    @ViewBuilder let felder: Felder

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            felder
            if !saetze.isEmpty {
                VStack(alignment: .leading, spacing: Abstand.klein) {
                    ForEach(saetze, id: \.self) { satz in
                        WarnZeile(satz)
                    }
                }
                .padding(.horizontal, Abstand.rand)
            }
            Spacer(minLength: 0)
            Knopf(knopfTitel, art: .haupt) {
                if !laeuft { aktion() }
            }
            .accessibilityIdentifier(knopfKennung)
            .padding(.bottom, Abstand.normal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
