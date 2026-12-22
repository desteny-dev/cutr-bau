import SwiftUI
import DrehKern

/// Katalog-Einträge Dashboard (Auftrag D10): der Rhythmus als Woche und als Monat (Umschalter in der Rhythmus-Box; ohne Wahl
/// gilt der Vorschlag des Kerns; D12: der Schalter steht oben neben Heute · Kalender, kein „Vorschlag“-Text). Die Plattform-Wahl hat seit D10 nur noch die Kapsel (Fassung A);
/// sie steht in `dashboard`.
enum KatalogDashboard {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("dashboard_rhythmus_woche", seite: "Dashboard", zustand: "Rhythmus als Woche gewählt (D12): Woche · Monat oben neben Heute · Kalender, ohne Überschrift; je Format das Ziel der Woche, Kugeln links bündig in einer Spalte; Rest bis Sonntag", modus: .dunkel) {
                Geruest(ort: .dashboard, dashboard: DashboardAnfang(unten: true)).environment(mitTakt(.woche))
            },
            eintrag("dashboard_rhythmus_monat", seite: "Dashboard", zustand: "Rhythmus als Monat gewählt: Monat, Ziele auf den Monat umgerechnet, Rest bis Monatsende", modus: .dunkel) {
                Geruest(ort: .dashboard, dashboard: DashboardAnfang(unten: true)).environment(mitTakt(.monat))
            },
        ]
    }

    /// Beispiel-Zustand mit gewähltem Rhythmus-Zeitraum.
    @MainActor
    private static func mitTakt(_ zeitraum: Zeitraum) -> AppZustand {
        let zustand = AppZustand.beispiel()
        zustand.waehle(rhythmusTakt: zeitraum)
        return zustand
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        seite: String,
        zustand: String,
        modus: KatalogEintrag.Modus,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: seite, zustand: zustand, modus: modus) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}
