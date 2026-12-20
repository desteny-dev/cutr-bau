import SwiftUI
import DrehKern

/// Seiten des Auftrags E01 für die Bilder: „Claude verbinden“ (mit Liste, leer, Rückgängig, Fehler), das Konto mit dem neuen Eintrag
/// und „Plan erstellen“ mit Fehler und „Plan ist da“. Alle Einträge zeigen erfundene Werte; es wird nichts gesendet.
/// Die Uhr steht fest (`BeispielDaten.jetzt`), die Zeilen sagen darum immer „vor 3 Tagen“ und „gestern“.
enum KatalogE01 {
    private static let tag: Int = 86_400_000
    private static let jetzt: Int = 1_796_900_400_000

    private static var clients: [ClaudeVerbindung] {
        [
            ClaudeVerbindung(
                id: "aaaaaaaaaaaaaaaaaaaaaaaa", name: "Claude", angelegt: Zeitpunkt(millisekunden: jetzt - 3 * tag),
                zuletzt: Zeitpunkt(millisekunden: jetzt - tag)),
            ClaudeVerbindung(
                id: "bbbbbbbbbbbbbbbbbbbbbbbb", name: "Claude Code", angelegt: Zeitpunkt(millisekunden: jetzt - 10 * tag)),
        ]
    }

    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("claude_verbinden", "Adresse zum Kopieren, Anleitung, zwei verbundene Clients mit „Trennen“", .dunkel,
                  AnmeldeZustand.fuerKontoBild(claude: clients)),
            eintrag("claude_verbinden_hell", "Wie oben, hell", .hell, AnmeldeZustand.fuerKontoBild(claude: clients)),
            eintrag("claude_verbinden_leer", "Noch nichts verbunden: der Satz, warum es fehlt", .dunkel,
                  AnmeldeZustand.fuerKontoBild(claude: [])),
            eintrag("claude_verbinden_getrennt", "Ein Client zum Trennen vorgemerkt: „Rückgängig“", .dunkel,
                  AnmeldeZustand.fuerKontoBild(claude: clients, vorgemerkt: ["bbbbbbbbbbbbbbbbbbbbbbbb"])),
            eintrag("claude_verbinden_fehler", "Die Liste ging nicht: Satz statt Liste", .dunkel,
                  AnmeldeZustand.fuerKontoBild(claudeFehler: ClaudeVerbinden.fehlerSatz(.keinNetz("Keine Verbindung")))),
            KatalogEintrag(name: "konto_claude", seite: "Konto", zustand: "Mit „Claude verbinden“ (verbunden) und „Server ändern“", modus: .dunkel) {
                let zustand = AppZustand.beispiel()
                zustand.anmeldung = AnmeldeZustand.fuerKontoBild(claude: clients)
                return AnyView(
                    Geruest(ort: .dashboard, pfad: [.konto])
                        .environment(zustand)
                        .environment(\.ohneBewegung, true))
            },
            KatalogEintrag(name: "plan_erstellen_fehler", seite: "Plan erstellen", zustand: "Senden ging nicht: Satz und „Noch einmal“", modus: .dunkel) {
                AnyView(NavigationStack { PlanErstellenSeite(videoId: Kennung(), stand: .fehler(.keinNetz)) }
                    .environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
            },
            KatalogEintrag(name: "plan_erstellen_plan_da", seite: "Plan erstellen", zustand: "Claude hat geplant: „Plan ansehen“", modus: .dunkel) {
                AnyView(NavigationStack { PlanErstellenSeite(videoId: Kennung(), stand: .planDa(.claude)) }
                    .environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
            },
        ]
    }

    @MainActor
    private static func eintrag(_ name: String, _ zustand: String, _ modus: KatalogEintrag.Modus, _ anmeldung: AnmeldeZustand) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: "Claude verbinden", zustand: zustand, modus: modus) {
            let app = AppZustand.beispiel()
            app.anmeldung = anmeldung
            return AnyView(
                Geruest(ort: .dashboard, pfad: [.konto, .claudeVerbinden])
                    .environment(app)
                    .environment(\.ohneBewegung, true))
        }
    }
}
