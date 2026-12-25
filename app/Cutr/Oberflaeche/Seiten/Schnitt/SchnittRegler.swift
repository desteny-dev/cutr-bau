import DrehKern
import SwiftUI

/// Ein Regler im Schnitt (Lautstärke, Dauer des Übergangs): schmale Rinne, großer Daumen, die ganze Fläche lässt sich anfassen. Solange
/// der Finger ihn hält, ändert sich nur der Wert auf der Seite; der Film ändert sich beim Loslassen (ein Schritt rückgängig).
struct SchnittRegler: View {
    let wert: Int
    let spanne: ClosedRange<Int>
    let schritt: Int
    /// So weit rückt er mit VoiceOver.
    let vorleseSchritt: Int
    let name: String
    let vorlesen: String
    let kennung: String
    let zieht: (Int) -> Void
    let fertig: (Int) -> Void

    /// Vom Finger bis zur Mitte des Daumens: So springt er beim Anfassen nicht.
    @State private var versatz: Double?
    @State private var letzter: Int?
    @GestureState private var haelt = false

    private static let rinne: CGFloat = 6
    private static let daumen = 14.0

    var body: some View {
        GeometryReader { geo in
            let weg = max(1, Double(geo.size.width) - 2 * Self.daumen)
            let mitte = Self.daumen + anteil * weg
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Farbe.fuellung.wert)
                    .frame(height: Self.rinne)
                Capsule()
                    .fill(Farbe.akzent.wert)
                    .frame(width: CGFloat(mitte), height: Self.rinne)
                Circle()
                    .fill(Farbe.akzent.wert)
                    .frame(width: CGFloat(2 * Self.daumen), height: CGFloat(2 * Self.daumen))
                    .offset(x: CGFloat(mitte - Self.daumen))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($haelt) { _, stand, _ in stand = true }
                    .onChanged { finger in
                        let x = Double(finger.location.x)
                        let um: Double
                        if let versatz {
                            um = versatz
                        } else {
                            um = abs(x - mitte) <= Double(Mass.tippMin) / 2 ? x - mitte : 0
                            versatz = um
                        }
                        let neu = gerundet((x - um - Self.daumen) / weg)
                        guard neu != letzter else { return }
                        letzter = neu
                        zieht(neu)
                    })
        }
        .onChange(of: haelt) { _, jetzt in
            guard !jetzt else { return }
            versatz = nil
            if let letzter { fertig(letzter) }
            letzter = nil
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(vorlesen)
        .accessibilityAdjustableAction { richtung in
            let neu = wert + (richtung == .increment ? vorleseSchritt : -vorleseSchritt)
            fertig(min(max(neu, spanne.lowerBound), spanne.upperBound))
        }
        .accessibilityIdentifier(kennung)
    }

    private var anteil: Double {
        let lang = spanne.upperBound - spanne.lowerBound
        guard lang > 0 else { return 1 }
        return min(max(Double(wert - spanne.lowerBound) / Double(lang), 0), 1)
    }

    private func gerundet(_ anteil: Double) -> Int {
        let roh = Double(spanne.lowerBound) + min(max(anteil, 0), 1) * Double(spanne.upperBound - spanne.lowerBound)
        let neu = Int((roh / Double(schritt)).rounded()) * schritt
        return min(max(neu, spanne.lowerBound), spanne.upperBound)
    }
}
