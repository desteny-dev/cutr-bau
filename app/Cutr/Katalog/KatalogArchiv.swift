import SwiftUI
import DrehKern

/// Katalog-Einträge Archiv (Auftrag D9): Suche oben, Ordner, Filter nach Ort.
/// Der erste Eintrag einer Seite zeigt sie so, wie man sie normal sieht.
enum KatalogArchiv {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("archiv_suche", seite: "Archiv", zustand: "Suchleiste ganz oben über Videos · Clips · Sounds, darunter die Ordner der Formate", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart())
            },
            eintrag("archiv_suche_treffer", seite: "Archiv", zustand: "Clips: Suche „sagen“ findet „Sägen“ (ohne Akzent), Treffer als flache Liste", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(art: .clips, suche: "sagen"))
            },
            eintrag("archiv_suche_videos", seite: "Archiv", zustand: "Videos: Suche nach Titel, Treffer aus allen Formaten als flache Liste", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(suche: sucheVideos()))
            },
            eintrag("archiv_suche_kein_treffer", seite: "Archiv", zustand: "Suche ohne Treffer: nur „Kein Treffer“, die Leiste leert das ✕", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(art: .sounds, suche: "Keller"))
            },
            eintrag("archiv_clips_ort_offen", seite: "Archiv", zustand: "Clips: Ort-Filter aufgeklappt (Alle Orte und jeder Ort mit Zahl)", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(art: .clips, ortOffen: true))
            },
            eintrag("archiv_clips_ort_gewaehlt", seite: "Archiv", zustand: "Clips: Ort „Werkstatt“ gewählt, nur noch deren Tätigkeits-Ordner", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(art: .clips, ort: "Werkstatt"))
            },
            eintrag("archiv_clips_ort_hell", seite: "Archiv", zustand: "Clips: Ort-Filter aufgeklappt, hell", modus: .hell) {
                Geruest(ort: .videos, videos: ArchivStart(art: .clips, ort: "Werkstatt", ortOffen: true))
            },
        ]
    }

    /// Das erste Wort des Titels des neuesten Videos der Beispiel-Daten (findet sicher etwas, ohne einen Titel fest zu kennen).
    @MainActor
    private static func sucheVideos() -> String {
        let titel = AppZustand.beispiel().archivVideos.first?.titel ?? ""
        return Archiv.suchWoerter(titel).first ?? ""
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
