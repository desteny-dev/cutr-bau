import SwiftUI
import DrehKern

/// Katalog-Einträge zu Auftrag G2: die Dreh-Seite eines Videos ohne Plan (A9). Die Bilder zeichnen dieselbe Ansicht wie die App
/// (`DrehSeitenAnsicht`); der Ersatz-Plan und die Zeile statt des Texts kommen aus dem Kern (`OhnePlanDrehen`).
/// Die Seiten „Plan erstellen“ (A11) stehen in `KatalogVideoSeite`.
enum KatalogG2 {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("video_ohne_plan_drehen", zustand: "Dreh-Seite eines Videos ohne Plan, vor dem Start: statt Text steht der Titel des Videos, die Kamera und der Knopf Start sind da") {
                ansicht(DrehSeitenEingabe(stand: bereit, plan: ersatz, takes: [:], timeline: timeline,
                                          erkennungAn: true, erkennungSichtbar: true, freiZeile: zeile))
            },
            eintrag("video_ohne_plan_drehen_laeuft", zustand: "Dreh-Seite eines Videos ohne Plan während des Takes: rote Zeit, der Titel des Videos statt der Sätze") {
                ansicht(DrehSeitenEingabe(stand: laeuft, plan: ersatz, takes: [:], timeline: timeline,
                                          erkennungAn: true, erkennungSichtbar: true, freiZeile: zeile))
            },
        ]
    }

    // MARK: - Beispiel (erfunden)

    private static var video: Video {
        Video(kanalId: Kennung(text: "e7a0b1c2-0000-4000-8000-000000000901") ?? Kennung(), titel: "Wie eine Glocke gegossen wird",
              angelegtAm: BeispielDaten.jetzt)
    }

    private static var ersatz: Plan { OhnePlanDrehen.ersatz(video: video) }
    private static var teilId: Kennung { ersatz.abschnitte.first?.teile.first?.id ?? Kennung() }
    private static var zeile: String { OhnePlanDrehen.zeile(videoTitel: video.titel) }

    private static var timeline: DrehTimelineStand {
        DrehKern.DrehSeite.beispielTimeline(plan: ersatz, tempo: nil, fest: [], vorlaeufig: nil, laeuft: false)
    }

    private static var bereit: DrehSeitenStand {
        DrehSeitenStand(phase: .bereit, teilId: teilId, teilNummer: 1, satz: 0, takeNummer: 1, textModus: .frei)
    }

    private static var laeuft: DrehSeitenStand {
        DrehSeitenStand(
            phase: .aufnahme, teilId: teilId, teilNummer: 1, satz: 0, takeNummer: 1,
            zeitText: DauerText.uhr(ms: 7_000), textModus: .frei)
    }

    // MARK: - Hilfe

    @MainActor
    private static func ansicht(_ eingabe: DrehSeitenEingabe) -> DrehSeitenAnsicht {
        DrehSeitenAnsicht(eingabe: eingabe, bild: AnyView(AufnahmeBildPlatzhalter()), aktionen: DrehSeitenAktionen(), menueOffen: false)
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        zustand: String,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: "Dreh-Seite ohne Plan", zustand: zustand, modus: .dunkel) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}
