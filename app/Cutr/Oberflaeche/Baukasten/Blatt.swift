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

/// Das, was in einer Bestätigung unter dem Titel steht (`bestaetigung(...)`): der Satz, der Knopf für die Handlung, „Abbrechen“.
/// Fest gezeichnet liegt es in einer `BlattVorschau` (Bilder-Test).
struct BestaetigungKoerper: View {
    let text: String
    let bestaetigenTitel: String
    let kennung: String
    let schliessen: () -> Void
    let bestaetigen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.box) {
            Text(text)
                .font(Schrift.text.font)
                .foregroundStyle(Farbe.text.wert)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Knopf(bestaetigenTitel) {
                schliessen()
                bestaetigen()
            }
            .accessibilityIdentifier(kennung)
            Knopf("Abbrechen", art: .neben, aktion: schliessen)
                .accessibilityIdentifier(Bedienkennung.bestaetigungAbbrechen)
        }
    }
}

/// Ein Blatt, fest gezeichnet (Katalog, Bilder und feste Vorgaben einer Seite: der Bilder-Test zeichnet das System-Blatt nicht).
/// Dahinter wie beim echten Blatt: abgedunkelt und unscharf (`hinterUeberlagerung`). D12: Jedes nachgezeichnete Blatt nutzt diesen
/// Baustein (vor_push prüft das), der Bilder-Test misst den Schleier (`testBlattDunkeltAb`).
struct BlattVorschau<Hinter: View, Inhalt: View>: View {
    let titel: String
    /// Feste Höhe des Blatts; nil = es reicht bis `abstandOben` unter den oberen Rand.
    var hoehe: CGFloat? = nil
    var abstandOben: CGFloat = 0
    @ViewBuilder let hinter: Hinter
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        ZStack(alignment: .bottom) {
            hinter
                .hinterUeberlagerung(true)
            BlattInhalt(titel: titel, schliessen: {}) {
                inhalt
            }
            .frame(height: hoehe)
            .background(
                Farbe.karte.wert,
                in: Rundung.ungleich(obenLinks: Radius.karte, obenRechts: Radius.karte)
            )
            .padding(.top, abstandOben)
            .ignoresSafeArea(edges: .bottom)
        }
    }
}

extension View {
    /// Öffnet ein Blatt von unten (halbe oder ganze Höhe, mit Griff oben).
    func blatt<Inhalt: View>(
        istOffen: Binding<Bool>,
        titel: String,
        @ViewBuilder inhalt: @escaping () -> Inhalt
    ) -> some View {
        blattSchleier(istOffen.wrappedValue).sheet(isPresented: istOffen) {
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
        blattSchleier(wert.wrappedValue != nil).sheet(item: wert) { eintrag in
            BlattInhalt(
                titel: titel(eintrag), schliessen: { wert.wrappedValue = nil },
                inhalt: { inhalt(eintrag) })
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    /// Bestätigung (R13): die Nachfrage vor einer Handlung, die man nicht einfach zurücknimmt („Abmelden?“). Sie ist ein kleines Blatt
    /// (statt der System-Meldung): Dahinter ist alles abgedunkelt und unscharf wie bei jedem Blatt. Oben der Titel als Frage, darunter der
    /// Satz dazu, dann der Knopf für die Handlung und „Abbrechen“. `bestaetigen` läuft, nachdem das Blatt zu ist.
    func bestaetigung(
        istOffen: Binding<Bool>,
        titel: String,
        text: String,
        bestaetigenTitel: String,
        kennung: String,
        bestaetigen: @escaping () -> Void
    ) -> some View {
        blattSchleier(istOffen.wrappedValue).sheet(isPresented: istOffen) {
            BlattInhalt(titel: titel, schliessen: { istOffen.wrappedValue = false }) {
                BestaetigungKoerper(
                    text: text, bestaetigenTitel: bestaetigenTitel, kennung: kennung,
                    schliessen: { istOffen.wrappedValue = false }, bestaetigen: bestaetigen)
            }
            .presentationDetents([.medium])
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
