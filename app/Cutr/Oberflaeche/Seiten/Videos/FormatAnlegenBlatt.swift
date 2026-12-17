import SwiftUI
import DrehKern

/// Blatt „Neues Format“ (Auftrag VA2): Name und Kürzel (1 bis 3 Großbuchstaben, sie stehen in der Folge-Plakette, z. B. „D“).
/// Farbe, Takt und Vorlage setzt die App mit festen Startwerten (`AnlegeStandard`). Gilt die Eingabe nicht, stehen die Sätze
/// des Kerns unter den Karten und die Eingabe bleibt.
struct FormatAnlegenBlatt: View {
    @Environment(AppZustand.self) private var zustand
    @State private var name = ""
    @State private var kuerzel = ""
    @State private var saetze: [String] = []
    @State private var laeuft = false

    /// `anfangSaetze`: Sätze, die schon beim Erscheinen dastehen (für den Katalog: der Zustand „Eingabe gilt nicht“).
    init(anfangSaetze: [String] = []) {
        _saetze = State(initialValue: anfangSaetze)
    }

    var body: some View {
        AnlegeRumpf(
            saetze: saetze, knopfTitel: "Format anlegen", knopfKennung: Bedienkennung.formatAnlegen,
            laeuft: laeuft, aktion: anlegen
        ) {
            Karte("Name des Formats") {
                Eingabefeld(
                    "Wochenrückblick", text: $name, art: .name, vorlesen: "Name des Formats",
                    kennung: Bedienkennung.formatName, fokussieren: true)
            }
            Karte("Kürzel") {
                Eingabefeld(
                    "W", text: $kuerzel, art: .kuerzel, vorlesen: "Kürzel des Formats",
                    kennung: Bedienkennung.formatKuerzel, abschicken: anlegen)
            }
        }
    }

    private func anlegen() {
        guard !laeuft else { return }
        laeuft = true
        Task {
            let ergebnis = await zustand.legeFormatAn(name: name, kuerzel: kuerzel)
            laeuft = false
            switch ergebnis {
            case .angelegt: zustand.anlegeBlatt = nil
            case .saetze(let neu): saetze = neu
            }
        }
    }
}
