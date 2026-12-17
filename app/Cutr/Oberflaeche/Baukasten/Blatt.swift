import SwiftUI

/// Blatt: Inhalt zum Bearbeiten, kommt von unten (Hintergrund gesperrt). Oben links der Titel, rechts ✕ (Glas-Kreis).
/// Wird mit `.blatt(istOffen:)` geöffnet; `BlattInhalt` ist das, was im Blatt steht.
/// Die Bewegung des Blatts selbst macht das System (wie überall in iOS).
struct BlattInhalt<Inhalt: View>: View {
    let titel: String
    let schliessen: () -> Void
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.rand) {
            HStack(spacing: Abstand.normal) {
                Text(titel)
                    .font(Schrift.abschnitt.font)
                    .foregroundStyle(Farbe.text.wert)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Abstand.mittel)
                Taste(haptik: .leicht, aktion: schliessen) {
                    Image(systemName: "xmark")
                        .font(Schrift.knopf.font)
                        .foregroundStyle(Farbe.text.wert)
                        .frame(width: Mass.tippMin, height: Mass.tippMin)
                        .contentShape(Circle())
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Schließen")
                .accessibilityIdentifier(Bedienkennung.blattSchliessen)
            }
            inhalt
        }
        .padding(.horizontal, Abstand.seite)
        .padding(.top, Abstand.gross)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

extension View {
    /// Öffnet ein Blatt von unten (halbe oder ganze Höhe, mit Griff oben).
    func blatt<Inhalt: View>(
        istOffen: Binding<Bool>,
        titel: String,
        @ViewBuilder inhalt: @escaping () -> Inhalt
    ) -> some View {
        hinterUeberlagerung(istOffen.wrappedValue).sheet(isPresented: istOffen) {
            BlattInhalt(titel: titel, schliessen: { istOffen.wrappedValue = false }, inhalt: inhalt)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    /// Öffnet ein Blatt für einen Wert (z. B. welches Blatt zum Anlegen); `nil` = zu. Wechselt der Wert, wechselt das Blatt.
    /// Die Blätter zum Anlegen haben ein Eingabefeld und stehen darum in ganzer Höhe (mit der Tastatur bliebe sonst kein Platz).
    func blatt<Wert: Identifiable, Inhalt: View>(
        wert: Binding<Wert?>,
        titel: @escaping (Wert) -> String,
        @ViewBuilder inhalt: @escaping (Wert) -> Inhalt
    ) -> some View {
        hinterUeberlagerung(wert.wrappedValue != nil).sheet(item: wert) { eintrag in
            BlattInhalt(
                titel: titel(eintrag), schliessen: { wert.wrappedValue = nil },
                inhalt: { inhalt(eintrag) })
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    /// Öffnet den Dreh als Vollbild, immer dunkel.
    func drehVollbild<Inhalt: View>(
        istOffen: Binding<Bool>,
        @ViewBuilder inhalt: @escaping () -> Inhalt
    ) -> some View {
        fullScreenCover(isPresented: istOffen) {
            inhalt()
                .preferredColorScheme(Werte.drehModus)
        }
    }
}
