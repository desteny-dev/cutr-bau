import SwiftUI
import DrehKern

/// Konto (Auftrag VA1): eine Karte mit der E-Mail, dem Server und dem Zeitpunkt des letzten Abgleichs, darunter „Abmelden“.
/// Der Kopf mit „Zurück“ und dem Titel ist der der anderen Unterseiten (wie „Verlauf“). Die Seite rechnet nichts:
/// Adresse, „vor 2 min“ und „kein Netz“ kommen aus `AnmeldeZustand`.
/// Ohne Anmeldung (Beispiel-Modus) zeigt die Karte nur die E-Mail und es gibt keinen Knopf.
struct KontoSeite: View {
    @Environment(AppZustand.self) private var zustand

    var body: some View {
        let anmeldung = zustand.anmeldung
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                Karte("Konto") {
                    Zeile(email, unten: { Nebentext("E-Mail") })
                    if let anmeldung {
                        Zeile(anmeldung.serverAnzeige, unten: { Nebentext("Server") })
                        // Die Zeit läuft weiter, auch wenn sich sonst nichts ändert.
                        TimelineView(.periodic(from: .now, by: 30)) { zeit in
                            Zeile(anmeldung.zuletztText(jetzt: zeit.date), unten: { Nebentext("Zuletzt abgeglichen") })
                        }
                    }
                }
                if let anmeldung {
                    Knopf("Abmelden", art: .neben) {
                        Task { await anmeldung.abmeldenVorbereiten() }
                    }
                    .accessibilityIdentifier(Bedienkennung.kontoAbmelden)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .background(Farbe.hintergrund.wert)
        .navigationTitle("Konto")
        .navigationBarTitleDisplayMode(.inline)
        .alert(
            "Abmelden?",
            isPresented: Binding(
                get: { anmeldung?.abmeldenNachfrage ?? false },
                set: { anmeldung?.abmeldenNachfrage = $0 })
        ) {
            Button("Abmelden", role: .destructive) {
                if let anmeldung { Task { await anmeldung.abmelden() } }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text(AnmeldeSaetze.abmeldenSatz(wartend: anmeldung?.wartend ?? 0))
        }
    }

    /// Die E-Mail des Kontos.
    private var email: String {
        zustand.anmeldung?.kontoEmail ?? zustand.daten.nutzer?.email ?? "–"
    }
}
