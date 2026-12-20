import SwiftUI
import DrehKern

/// Konto (Auftrag VA1): eine Karte mit der E-Mail, dem Server und dem Zeitpunkt des letzten Abgleichs, darunter „Abmelden“.
/// Der Kopf mit „Zurück“ und dem Titel ist der der anderen Unterseiten (wie „Verlauf“). Die Seite rechnet nichts:
/// Adresse, „vor 2 min“ und „kein Netz“ kommen aus `AnmeldeZustand`.
/// Ohne Anmeldung (Beispiel-Modus) zeigt die Karte nur die E-Mail und es gibt keinen Knopf.
/// E01: „Claude verbinden“ führt tiefer (Adresse, Anleitung, Liste); die Server-Adresse ist fest vorgegeben und lässt sich nur hier
/// ändern („Server ändern“ meldet ab und fragt die neue Adresse).
struct KontoSeite: View {
    @Environment(AppZustand.self) private var zustand
    let oeffne: (Ziel) -> Void

    init(oeffne: @escaping (Ziel) -> Void = { _ in }) {
        self.oeffne = oeffne
    }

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
                Karte {
                    Taste(haptik: .leicht, stil: .zeile, aktion: { oeffne(.claudeVerbinden) }) {
                        Zeile(ClaudeVerbinden.seitenTitel, unten: {
                            Nebentext(ClaudeVerbinden.kontoZeile(zustand.kiVerbindung))
                        }, hinten: {
                            ZeilenPfeil()
                        })
                    }
                    .accessibilityIdentifier(Bedienkennung.kontoClaude)
                }
                if let anmeldung {
                    Knopf("Server ändern", art: .neben) {
                        Task { await anmeldung.serverAendernVorbereiten() }
                    }
                    .accessibilityIdentifier(Bedienkennung.kontoServerAendern)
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
        .alert(
            "Server ändern?",
            isPresented: Binding(
                get: { anmeldung?.serverAendernNachfrage ?? false },
                set: { anmeldung?.serverAendernNachfrage = $0 })
        ) {
            Button("Server ändern", role: .destructive) {
                if let anmeldung { Task { await anmeldung.serverAendern() } }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Du wirst abgemeldet und gibst danach die neue Adresse ein. " + AnmeldeSaetze.abmeldenSatz(wartend: anmeldung?.wartend ?? 0))
        }
    }


    /// Die E-Mail des Kontos.
    private var email: String {
        zustand.anmeldung?.kontoEmail ?? zustand.daten.nutzer?.email ?? "–"
    }
}
