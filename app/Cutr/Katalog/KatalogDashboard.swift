import SwiftUI
import DrehKern

/// Katalog-Einträge Dashboard (Auftrag D9): Plattform-Wahl in zwei Fassungen (Jonathan wählt) (der Rhythmus mit Kugeln steht in `dashboard_unten`).
/// A: Kapsel, die Auswahl füllt ihr Feld bis an den Rand (gleicher Innenabstand rundum). B: etwas höher, Box mit runden Ecken,
/// Eckradius der Auswahl = äußerer Radius minus Innenabstand, größere Zeichen. Die Fassung kommt über `\.segmentFassung`.
enum KatalogDashboard {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("dashboard_segment_a", seite: "Dashboard", zustand: "Plattform-Wahl Fassung A: Kapsel, Auswahl bis an den Rand", modus: .dunkel) {
                Geruest(ort: .dashboard).environment(\.segmentFassung, .a)
            },
            eintrag("dashboard_segment_b", seite: "Dashboard", zustand: "Plattform-Wahl Fassung B: höhere Box, Ecken gleich laufend", modus: .dunkel) {
                Geruest(ort: .dashboard).environment(\.segmentFassung, .b)
            },
            eintrag("dashboard_segment_b_hell", seite: "Dashboard", zustand: "Plattform-Wahl Fassung B, hell", modus: .hell) {
                Geruest(ort: .dashboard).environment(\.segmentFassung, .b)
            },
        ]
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
