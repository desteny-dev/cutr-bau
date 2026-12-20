import SwiftUI
import DrehKern

/// Katalog-Einträge Archiv (Auftrag D9, D10): Suche oben, Umschalter Liste · Kacheln, Ordner, Filter nach Ort als Pop-up.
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
            eintrag("archiv_umschalter_liste", seite: "Archiv", zustand: "Umschalter neben der Suche auf Liste: die Formate als Zeilen, der Knopf zeigt jetzt Kacheln", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(darstellung: .liste))
            },
            eintrag("archiv_ordner_ohne_zeichen", seite: "Archiv", zustand: "Formate als Ordner-Kacheln ohne Zeichen Hochkant/Quer (das steht nur am einzelnen Video), hell", modus: .hell) {
                Geruest(ort: .videos, videos: ArchivStart())
            },
            eintrag("archiv_video_zeichen", seite: "Archiv", zustand: "Ein Format geöffnet, Kacheln: Hochkant/Quer steht an jedem einzelnen Video", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(pfad: ersterOrdner(.videos)))
            },
            eintrag("archiv_clips_liste", seite: "Archiv", zustand: "Clips: eine Tätigkeit geöffnet, als Liste", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(art: .clips, pfad: ersterOrdner(.clips), darstellung: .liste))
            },
            eintrag("archiv_clips_kacheln", seite: "Archiv", zustand: "Clips: eine Tätigkeit geöffnet, als Kacheln", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(art: .clips, pfad: ersterOrdner(.clips), darstellung: .kacheln))
            },
            eintrag("archiv_clips_ort_popup", seite: "Archiv", zustand: "Clips: Pop-up des Ort-Filters aus der Pille (Alle Orte und jeder Ort mit Zahl), Seite dahinter unscharf und abgedunkelt", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(art: .clips, ortOffen: true))
            },
            eintrag("archiv_clips_ort_gewaehlt", seite: "Archiv", zustand: "Clips: Ort „Werkstatt“ gewählt, nur noch deren Tätigkeits-Ordner", modus: .dunkel) {
                Geruest(ort: .videos, videos: ArchivStart(art: .clips, ort: "Werkstatt"))
            },
            eintrag("archiv_clips_ort_hell", seite: "Archiv", zustand: "Clips: Pop-up des Ort-Filters offen, „Werkstatt“ mit Haken, hell", modus: .hell) {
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
