import SwiftUI
import DrehKern

/// Katalog-Einträge der Take-Seiten (Auftrag DA14): Bibliothek, Vorschau mit den zwei Griffen, „Bitte prüfen“.
/// Alle zeigen das erfundene Beispiel „Der Tisch“ aus dem Kern (`TakeBeispiel`): Abschnitt „Leim“ hat drei Takes, Take 3 ist
/// empfohlen. Der zweite Eintrag zeigt den Fall des Auftrags: Take 2 um 0,4 s gekürzt und gewählt („Take 2 · deine Wahl“),
/// die Empfehlung bleibt sichtbar. Das Blatt der Vorschau steht hier fest unten (das System-Blatt zeichnet der Bilder-Test nicht).
enum KatalogDA14 {
    private static let seite = "Takes"
    /// So viel der Bibliothek bleibt über dem Blatt sichtbar; das Blatt füllt den Rest (auch auf dem kleinen iPhone).
    private static let blattAbstandOben: CGFloat = 56

    @MainActor
    static var eintraege: [KatalogEintrag] {
        let beispiel = TakeBeispiel.bauen()
        let gewaehlt = beispiel.gezogenUndGewaehlt()
        return [
            eintrag("takes_bibliothek", zustand: "Bibliothek: je Szene die Abschnitte mit ihren Takes, im Abschnitt „Leim“ drei Takes, „Take 3 · Empfehlung“ gilt, oben „Bitte prüfen“", modus: .dunkel) {
                ansicht(beispiel.lage)
            },
            eintrag("takes_bibliothek_gewaehlt", zustand: "Take 2 gekürzt und als Bester Take gewählt: „Take 2 · deine Wahl“, die Empfehlung „Take 3“ bleibt zu sehen", modus: .dunkel) {
                ansicht(gewaehlt)
            },
            eintrag("takes_vorschau", zustand: "Vorschau von Take 2: Film, Leiste mit Griff Anfang und Ende, gehörte Wörter, Kamera D oder B, Bewertung ◇ Empfehlung und ◆ deine", modus: .dunkel) {
                vorschau(gewaehlt, beispiel.takes[1])
            },
            eintrag("takes_vorschau_hell", zustand: "Vorschau von Take 2, hell", modus: .hell) {
                vorschau(gewaehlt, beispiel.takes[1])
            },
            eintrag("takes_pruefen", zustand: "Bitte prüfen: Stücke mit Stimme, die die App nicht zuordnen kann, je eine Antwort mit einem Tipp; „Sonst gesagt“ eingeklappt", modus: .dunkel) {
                NavigationStack {
                    PruefenAnsicht(lage: beispiel.lage, knotenId: nil, jetzt: { TakeBeispiel.jetzt }, tippen: { _ in })
                        .navigationTitle(TakeSeitenText.pruefenTitel)
                        .navigationBarTitleDisplayMode(.inline)
                }
            },
        ]
    }

    @MainActor
    private static func ansicht(_ lage: TakeLage) -> some View {
        NavigationStack {
            TakesAnsicht(lage: lage, jetzt: { TakeBeispiel.jetzt }, still: true, tippen: { _ in }, drehen: {}, pruefen: { _ in })
                .navigationTitle(TakeSeitenText.titel)
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// Das Blatt der Vorschau, statisch gezeichnet: über der Bibliothek, unten, mit abgerundeten oberen Ecken.
    @MainActor
    private static func vorschau(_ lage: TakeLage, _ takeId: Kennung) -> some View {
        ZStack(alignment: .bottom) {
            ansicht(lage)
            BlattInhalt(titel: TakeSeitenText.vorschau, schliessen: {}) {
                TakeVorschauBlatt(lage: lage, takeId: takeId, jetzt: { TakeBeispiel.jetzt }, still: true, tippen: { _ in })
            }
            .background(
                Farbe.karte.wert,
                in: UnevenRoundedRectangle(topLeadingRadius: Radius.karte, topTrailingRadius: Radius.karte, style: .continuous)
            )
            .padding(.top, blattAbstandOben)
            .ignoresSafeArea(edges: .bottom)
        }
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        zustand: String,
        modus: KatalogEintrag.Modus,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: seite, zustand: zustand, modus: modus) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}
