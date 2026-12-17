import SwiftUI

// Wiederhergestellt (Master, 11.12.): VA2 hatte diese beiden Teile beim Umbau von FormatKachelAnsicht.swift
// entfernt, sie werden aber weiter benutzt (VideosSeite, BaukastenSchau, ArchivAnsichten).

extension View {
    /// Die Fläche einer Kachel: deckende Karte mit Haarlinie, oder gestrichelt („noch nicht da“).
    func kartenFlaeche(gestrichelt: Bool = false) -> some View {
        modifier(KartenFlaeche(gestrichelt: gestrichelt))
    }
}

private struct KartenFlaeche: ViewModifier {
    let gestrichelt: Bool

    private var form: RoundedRectangle {
        RoundedRectangle(cornerRadius: Radius.karte, style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .background(gestrichelt ? Color.clear : Farbe.karte.wert, in: form)
            .overlay {
                if gestrichelt {
                    form.strokeBorder(
                        Farbe.vorschauFigur.wert,
                        style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strich, Mass.strichLuecke]))
                } else {
                    form
                        .strokeBorder(Farbe.kartenKante.wert, lineWidth: Mass.haarlinie)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(form)
    }
}

/// Zwei Spalten gleich hoher Kacheln. Die Kacheln einer Zeile sind gleich hoch; eine letzte einzelne Kachel steht links
/// und ist so breit wie die anderen.
struct KachelRaster: View {
    let kacheln: [AnyView]
    var spalten: Int = 2

    var body: some View {
        VStack(spacing: Abstand.normal) {
            ForEach(Array(zeilen.enumerated()), id: \.offset) { _, gruppe in
                HStack(spacing: Abstand.normal) {
                    ForEach(Array(gruppe.enumerated()), id: \.offset) { _, kachel in
                        kachel
                    }
                    ForEach(0..<(spalten - gruppe.count), id: \.self) { _ in
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var zeilen: [[AnyView]] {
        stride(from: 0, to: kacheln.count, by: spalten).map { Array(kacheln[$0..<min($0 + spalten, kacheln.count)]) }
    }
}
