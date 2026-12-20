import SwiftUI
import DrehKern

/// Die Seite „Papierkorb“ (Auftrag E09): die Videos des Kanals, die man hineingelegt hat, zuletzt hineingelegte zuerst. Je Video steht,
/// seit wann es dort liegt, und „Zurückholen“ bringt es mit allem, was dazugehört, in die Listen zurück (5 Sekunden „Rückgängig“).
/// Nichts wird gelöscht. Die Seite rechnet nichts: Reihenfolge, Wörter und Schritte kommen aus dem Kern (`PapierkorbText`).
struct PapierkorbSeite: View {
    @Environment(AppZustand.self) private var zustand

    var body: some View {
        let videos = zustand.videosImPapierkorb
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                if videos.isEmpty {
                    Karte {
                        KartenBlock {
                            Nebentext(PapierkorbText.leer)
                        }
                    }
                } else {
                    Karte {
                        ForEach(videos, id: \.id) { video in
                            zeile(video)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .background(Farbe.hintergrund.wert)
        .navigationTitle(PapierkorbText.liste)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func zeile(_ video: Video) -> some View {
        Zeile(video.titel, unten: {
            if let am = video.geloeschtAm {
                Nebentext(PapierkorbText.seit(am, heute: zustand.heute))
            }
        }, hinten: {
            TextVerweis(PapierkorbText.zurueckholen, kennung: Bedienkennung.papierkorbZurueck(video.id.text)) {
                Task { _ = await zustand.papierkorb(video, hinein: false) }
            }
        })
    }
}
