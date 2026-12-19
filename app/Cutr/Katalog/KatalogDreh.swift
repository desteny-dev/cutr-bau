import SwiftUI
import DrehKern

/// Katalog-Einträge Dreh (Auftrag D9): Woche mit Ringen, ⓘ-Pop-up, neues Video.
/// Der erste Eintrag einer Seite zeigt sie so, wie man sie normal sieht.
enum KatalogDreh {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("dreh_info", seite: "Dreh", zustand: "ⓘ oben bei der Woche offen: Pop-up „Zeichen“ mit den fünf Zeichen von oben nach unten (geplant, in Bearbeitung, fertig, online, Verzug), je Zeichen und kurze Bedeutung", modus: .dunkel) {
                Geruest(ort: .dreh, dreh: DrehAnfang(infoOffen: true))
            },
            eintrag("dreh_info_hell", seite: "Dreh", zustand: "ⓘ-Pop-up „Zeichen“, hell", modus: .hell) {
                Geruest(ort: .dreh, dreh: DrehAnfang(infoOffen: true))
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
