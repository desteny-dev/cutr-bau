import SwiftUI
import DrehKern

// Auftrag DR: der feste Platz für alles, was die Kamera im Bild bedient (Bildhilfen, Wenden, Zoom, Werte; `plan/soll_dreh/soll_1`).
// Auftrag KB füllt diese Datei. Bis dahin stehen hier nur die beiden Knöpfe, die es schon gab: Wenden und die Werte.
// Zurück, der Schalter Dreh | Schnitt, die rote Zeit und die Buchstaben mehrerer Kameras gehören der Dreh-Seite (`DrehBildFlaeche`).

struct BildBedienung: View {
    /// Die Werte dieser Kamera; nil = keine einstellbare Kamera.
    let kamera: KameraBlattDaten?
    /// Das Blatt mit den Werten (es liegt unten über der Seite, die Seite zeichnet es).
    @Binding var blattOffen: Bool
    let hilfen: Set<AufnahmeBildHilfe>
    let hilfenSetzen: (Set<AufnahmeBildHilfe>) -> Void
    /// Vorn oder hinten; nil = geht jetzt nicht (während der Aufnahme, bei mehreren Kameras): Dann steht der Knopf nicht da.
    let wenden: (() -> Void)?
    /// Die Aufnahme läuft (Soll-Bild 2: Zoom und Werte bleiben, die Hilfen treten zurück).
    let laeuft: Bool
    /// Wo was steht, in Punkten der ganzen Seite; jede Fläche ist mindestens 44 hoch und überlappt keine andere (Kern `DrehAufteilung`).
    let plaetze: DrehBildPlaetze

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let wenden {
                Taste(haptik: .leicht, aktion: wenden) {
                    BildKreis(symbol: "arrow.triangle.2.circlepath")
                }
                .accessibilityLabel("Kamera vorn oder hinten")
                .accessibilityIdentifier(Bedienkennung.film("wenden"))
                .platz(plaetze.wenden)
                .transition(.opacity)
            }
            if let kamera {
                KameraBlattKnopf(stand: kamera.stand, offen: $blattOffen)
                    .dynamicTypeSize(.large)
                    .platz(plaetze.werte)
            }
        }
    }
}
