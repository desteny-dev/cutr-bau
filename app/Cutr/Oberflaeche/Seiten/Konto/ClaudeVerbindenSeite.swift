import SwiftUI
import UIKit
import DrehKern

/// „Claude verbinden“ (Auftrag E01), erreichbar über Konto: oben die Adresse des MCP-Servers zum Kopieren, darunter die Anleitung in drei
/// Schritten, danach die Liste der verbundenen Clients mit „Trennen“. Trennen ist beim Server endgültig; darum steht in der Zeile 5 s
/// „Rückgängig“, bevor es gesendet wird. Die Seite rechnet nichts: Adresse, Sätze, Zeilen und Zustände kommen aus dem Kern
/// (`ClaudeVerbinden.bauen`), die Liste und das Trennen aus `AnmeldeZustand`.
struct ClaudeVerbindenSeite: View {
    @Environment(AppZustand.self) private var zustand
    /// Ob die Adresse gerade als kopiert gezeigt wird (zwei Sekunden lang).
    @State private var kopiert = false

    var body: some View {
        let anmeldung = zustand.anmeldung
        // Die ganze Adresse (mit https://), nicht die Anzeige ohne: Claude braucht eine vollständige Adresse.
        let server = anmeldung?.serverAdresse?.absoluteString ?? ServerVorgabe.adresse
        let seite = ClaudeVerbinden.bauen(
            server: server,
            verbindungen: anmeldung == nil ? [] : anmeldung?.claudeVerbindungen,
            fehler: anmeldung?.claudeFehler,
            vorgemerkt: anmeldung?.trennenVorgemerkt ?? [],
            jetzt: zustand.jetzt)
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                adresse(seite)
                anleitung(seite)
                liste(seite, anmeldung: anmeldung)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .weicheKanten(.bottom)
        .background(Farbe.hintergrund.wert)
        .navigationTitle(seite.titel)
        .navigationBarTitleDisplayMode(.inline)
        .task { await anmeldung?.claudeVerbindungenLaden() }
    }

    // MARK: - Adresse

    private func adresse(_ seite: ClaudeVerbinden) -> some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            Karte("Adresse") {
                Zeile(seite.mcpAdresse)
                    .textSelection(.enabled)
                    .accessibilityIdentifier(Bedienkennung.claudeVerbinden("adresse"))
            }
            Knopf(kopiert ? seite.kopiertText : seite.kopierKnopf, symbol: kopiert ? "checkmark" : "doc.on.doc", art: .haupt) {
                kopieren(seite.mcpAdresse)
            }
            .accessibilityIdentifier(Bedienkennung.claudeVerbinden("kopieren"))
        }
    }

    private func kopieren(_ text: String) {
        UIPasteboard.general.string = text
        Bewegung.mit(.wechsel) { kopiert = true }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            Bewegung.mit(.wechsel) { kopiert = false }
        }
    }

    // MARK: - Anleitung

    private func anleitung(_ seite: ClaudeVerbinden) -> some View {
        Karte("So geht es") {
            KartenBlock {
                ForEach(Array(seite.schritte.enumerated()), id: \.offset) { stelle, schritt in
                    HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                        Text("\(stelle + 1)")
                            .font(Schrift.zeilenTitel.font)
                            .foregroundStyle(Farbe.nebentext.wert)
                            .frame(minWidth: Abstand.normal, alignment: .leading)
                        Text(schritt)
                            .font(Schrift.text.font)
                            .foregroundStyle(Farbe.text.wert)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .accessibilityIdentifier(Bedienkennung.claudeVerbinden("anleitung"))
    }

    // MARK: - Liste

    @ViewBuilder
    private func liste(_ seite: ClaudeVerbinden, anmeldung: AnmeldeZustand?) -> some View {
        Karte(seite.listenKopf) {
            if let zeile = seite.listenZeile {
                KartenBlock {
                    Nebentext(zeile)
                }
            }
            ForEach(seite.zeilen) { zeile in
                Zeile(zeile.name, unten: {
                    Nebentext(zeile.zusatz)
                }, hinten: {
                    TextVerweis(zeile.knopf, kennung: Bedienkennung.claudeVerbinden("trennen_" + zeile.id)) {
                        if zeile.vorgemerkt {
                            anmeldung?.trennenZurueck(zeile.id)
                        } else {
                            anmeldung?.trennen(zeile.id)
                        }
                    }
                })
            }
        }
        .accessibilityIdentifier(Bedienkennung.claudeVerbinden("liste"))
        if let satz = anmeldung?.trennenFehler {
            WarnZeile(satz)
                .padding(.horizontal, Abstand.rand)
        }
    }
}
