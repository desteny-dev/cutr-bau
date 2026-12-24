import SwiftUI
import DrehKern

/// Katalog-Einträge Archiv (Auftrag D9, D10): Suche oben, Umschalter Liste · Kacheln, Ordner. Clips und Sounds sind leer (E09) und stehen darum nicht zur Wahl (PE; Seiten dazu: `videos_clips`, `videos_sounds`).
/// Der erste Eintrag einer Seite zeigt sie so, wie man sie normal sieht.
enum KatalogArchiv {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("archiv_suche", seite: "Archiv", zustand: "Suchleiste ganz oben, darunter die Ordner der Formate (ohne Clips und Sounds keine Wahl der Art)", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart())
            },
            eintrag("archiv_suche_videos", seite: "Archiv", zustand: "Videos: Suche nach Titel, Treffer aus allen Formaten als flache Liste", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(suche: sucheVideos()))
            },
            eintrag("archiv_suche_kein_treffer", seite: "Archiv", zustand: "Videos: Suche ohne Treffer: nur „Kein Treffer“, die Leiste leert das ✕", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(suche: "Keller"))
            },
            eintrag("archiv_umschalter_liste", seite: "Archiv", zustand: "Umschalter neben der Suche auf Liste: die Formate als Zeilen, der Knopf zeigt jetzt Kacheln", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(darstellung: .liste))
            },
            eintrag("archiv_ordner_ohne_zeichen", seite: "Archiv", zustand: "Formate als Ordner-Kacheln ohne Zeichen Hochkant/Quer (das steht nur am einzelnen Video), hell", modus: .hell) {
                Geruest(ort: .videos, videos: ArchivStart())
            },
            eintrag("archiv_video_zeichen", seite: "Archiv", zustand: "Ein Format geöffnet, Kacheln: Hochkant/Quer steht an jedem einzelnen Video; D12: Bild parallel zur Kachel gerundet", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(pfad: ersterOrdner(.videos)))
            },
        ]
    }

    /// Das erste Wort des Titels des neuesten Videos der Beispiel-Daten (findet sicher etwas, ohne einen Titel fest zu kennen).
    @MainActor
    private static func sucheVideos() -> String {
        let titel = AppZustand.beispiel().archivVideos.first?.titel ?? ""
        return Archiv.suchWoerter(titel).first ?? ""
    }

    /// Der Weg in den ersten Ordner einer Art in den Beispiel-Daten (der Kern legt die Ordner fest); leer, wenn es keinen gibt.
    @MainActor
    private static func ersterOrdner(_ art: ArchivArt) -> [ArchivSchritt] {
        let zustand = AppZustand.beispiel()
        let eintraege = Archiv.nurArt(art, ort: nil, eintraege: zustand.archivEintraege(art))
        let ebene = Archiv.ebene(art: art, sicht: .ordner, pfad: [], eintraege: eintraege, formate: zustand.formate)
        guard let ordner = ebene.ordner.first else { return [] }
        return [.ordner(ordner.id)]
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
