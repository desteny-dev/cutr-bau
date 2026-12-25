import DrehKern
import SwiftUI

/// Ein Bild aus einer Datei (Kern `SchnittBild`), gelesen von `FilmBilder`. Solange es lädt (oder ohne Datei), die ruhige Fläche;
/// kommt ein neues Bild, bleibt das alte stehen, bis das neue da ist (kein Flackern beim Ziehen).
struct FilmBildKachel: View {
    let bild: SchnittBild?
    let bilder: FilmBilder?
    /// Die längere Seite in Pixeln.
    let kante: CGFloat
    /// Genau an der Stelle (Bild an der Kante) statt in der Nähe.
    var genau = false

    @State private var geladen: FilmBildDaten?

    /// Beim Ziehen kommen viele Wünsche hintereinander: erst lesen, wenn der Finger so lange an einer Stelle bleibt.
    private static let ruheMs = 60

    var body: some View {
        ZStack {
            // Genau (über dem Film): durchsichtig, bis das Bild da ist; sonst die ruhige Fläche.
            if genau { Color.clear } else { Farbe.vorschau.wert }
            if let daten = geladen ?? bild.flatMap({ bilder?.beispiel($0) }) {
                Image(decorative: daten.bild, scale: 1)
                    .resizable()
                    .scaledToFill()
            }
        }
        .clipped()
        .task(id: bild) {
            guard let bild, let bilder else {
                geladen = nil
                return
            }
            if genau {
                try? await Task.sleep(for: .milliseconds(Self.ruheMs))
                if Task.isCancelled { return }
            }
            let neu = await bilder.bild(bild, kante: kante, genau: genau)
            if !Task.isCancelled, let neu { geladen = neu }
        }
    }
}
