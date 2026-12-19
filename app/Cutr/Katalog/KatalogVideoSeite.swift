import SwiftUI
import DrehKern

/// Katalog-Einträge der Video-Seite (Auftrag D6, Punkt 7; Fassung 1 ist gelöscht): geplant (quer und hoch), im Schnitt und online.
/// Die Beispiel-Daten bringen erfundene Zahlen mit (`mitBeispielZahlen`); „online_leer“ zeigt dasselbe Video ohne Zahlen: dort steht
/// überall „–“. Der erste Eintrag zeigt die Seite so, wie man sie normal sieht.
enum KatalogVideoSeite {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("video_seite_geplant", seite: "Video-Seite", zustand: "geplant, Video im Querformat: Bild breit, nichts abgehakt außer Geplant", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(geplantesVideo(quer: true))])
            },
            eintrag("video_seite_plan_teils", seite: "Video-Seite", zustand: "im Dreh: Plan als Liste, gedreht ✓, als Nächstes gerahmt, offen", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(teilsGedrehtesVideo())])
            },
            eintrag("video_seite_geplant_hoch", seite: "Video-Seite", zustand: "geplant, Short im Hochformat: Bild schmal neben dem Titel", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(geplantesVideo(quer: false))])
            },
            eintrag("video_seite_online", seite: "Video-Seite", zustand: "online: Aufrufe, Likes, Kommentare, Geteilt, Hook-Kurve", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(videoKennung(.zahlen))])
            },
            eintrag("video_seite_gedreht", seite: "Video-Seite", zustand: "im Schnitt: Takes, Gewählt, Übergabe, Termin", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(videoKennung(.material))])
            },
            eintrag("video_seite_online_leer", seite: "Video-Seite", zustand: "online ohne Zahlen: überall „–“", modus: .dunkel) {
                Geruest(ort: .videos, pfad: [.video(videoKennung(.zahlen))]).environment(ohneZahlen())
            },
            eintrag("video_seite_online_hell", seite: "Video-Seite", zustand: "online, hell", modus: .hell) {
                Geruest(ort: .videos, pfad: [.video(videoKennung(.zahlen))])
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

    /// Ein Video, das wirklich nur geplant ist (Bild „geplant“, keine Datei, nichts gedreht), im Quer- oder Hochformat.
    @MainActor
    private static func geplantesVideo(quer: Bool) -> Kennung {
        let zustand = AppZustand.beispiel()
        let treffer = zustand.videos.first {
            zustand.bildStand(von: $0) == .geplant
                && VideoSeiteInhalt.kartenArt(stand: zustand.stand(von: $0)) == .plan
                && ($0.art.bildformat.seitenverhaeltnis > 1) == quer
        }
        return (treffer ?? zustand.videos.first)?.id ?? Kennung()
    }

    /// Ein Video mit Plan, von dem schon Szenen gedreht sind (D9: der Plan zeigt gedreht · als Nächstes · offen);
    /// gibt es keins, das geplante Video im Querformat.
    @MainActor
    private static func teilsGedrehtesVideo() -> Kennung {
        let zustand = AppZustand.beispiel()
        let treffer = zustand.videos.first { video in
            guard let timeline = zustand.videoSeiteInhalt(von: video).timeline else { return false }
            return timeline.zaehlung.gedreht > 0 && timeline.naechste != nil
        }
        return treffer?.id ?? geplantesVideo(quer: true)
    }

    /// Das erste Video der Beispiel-Daten, dessen Karte diese Art ist (Regel im Kern: `VideoSeiteInhalt.kartenArt`);
    /// gibt es keins, das erste Video.
    @MainActor
    private static func videoKennung(_ art: VideoKartenArt) -> Kennung {
        let zustand = AppZustand.beispiel()
        let treffer = zustand.videos.first { VideoSeiteInhalt.kartenArt(stand: zustand.stand(von: $0)) == art }
        return (treffer ?? zustand.videos.first)?.id ?? Kennung()
    }

    /// Die Beispiel-Daten ohne erfundene Zahlen und ohne Aufrufe: so sieht ein Video aus, zu dem es noch keine Zahlen gibt.
    @MainActor
    private static func ohneZahlen() -> AppZustand {
        var daten = BeispielDaten.laden(bundle: .main)
        daten.videoAufrufe = [:]
        return AppZustand(daten: daten, festesJetzt: BeispielDaten.jetzt, mitBeispielZahlen: false)
    }
}
