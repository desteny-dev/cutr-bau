import SwiftUI

/// Wie eine Menge von Videos oder Formaten dargestellt wird: als Liste (eine Zeile je Eintrag) oder als Raster (Bilder).
/// Die Wahl gilt je Stelle (Dashboard, Videos) und bleibt, solange die App läuft (`AppZustand`).
enum AnsichtArt: String, Hashable, CaseIterable, Sendable {
    case liste
    case raster

    var titel: String {
        switch self {
        case .liste: return "Liste"
        case .raster: return "Raster"
        }
    }

    var symbol: String {
        switch self {
        case .liste: return "list.bullet"
        case .raster: return "square.grid.2x2"
        }
    }
}

/// Der kleine Schalter „Liste · Raster“ (nur Symbole, 2 Plätze). Er sitzt oben rechts in der Karte oder über dem Raster.
/// `kennungListe` und `kennungRaster` stehen in `Bedienkennung`.
struct AnsichtWahl: View {
    @Binding var gewaehlt: AnsichtArt
    let kennungListe: String
    let kennungRaster: String

    var body: some View {
        Schalter(
            plaetze: [
                SchalterPlatz(AnsichtArt.liste.titel, wert: AnsichtArt.liste, symbol: AnsichtArt.liste.symbol, kennung: kennungListe),
                SchalterPlatz(AnsichtArt.raster.titel, wert: AnsichtArt.raster, symbol: AnsichtArt.raster.symbol, kennung: kennungRaster)
            ],
            gewaehlt: $gewaehlt)
        .frame(width: Mass.ansichtWahlBreite)
    }
}
