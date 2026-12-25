import DrehKern
import SwiftUI

/// Auftrag DR, SN: der Strich zwischen zwei Bereichen, im Dreh und im Schnitt derselbe: sichtbar 32 breit, zum Anfassen 120 × 44. Wohin er
/// sich ziehen lässt, sagt der Kern (`DrehAufteilung.gezogen`, `SchnittAufteilung.gezogen`).
struct DrehGriffStrich: View {
    let griff: DrehGriff
    let strich: BildRechteck
    let tipp: BildRechteck
    let name: String
    /// So weit ist der Finger seit dem Anfassen gegangen (Punkte, nach unten positiv).
    let zieht: (Double) -> Void
    let endet: () -> Void
    /// Mit VoiceOver: so weit auf einmal.
    let rueckt: (Double) -> Void

    @State private var gehalten = false
    @GestureState private var haelt = false

    private static let schritt = 24.0

    var body: some View {
        ZStack(alignment: .topLeading) {
            Capsule()
                .fill(Farbe.nebentext.wert.opacity(0.7))
                .platz(strich)
                .allowsHitTesting(false)
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .updating($haelt) { _, stand, _ in stand = true }
                        .onChanged { wert in
                            if !gehalten {
                                gehalten = true
                                Haptik.gib(.auswahl)
                                BildZaehler.beginnt(griff == .bild ? "Griff Bild" : "Griff Timeline")
                            }
                            zieht(Double(wert.translation.height))
                        })
                // Auch wenn das iPhone die Geste abbricht, ist der Griff losgelassen.
                .onChange(of: haelt) { _, jetzt in
                    guard !jetzt, gehalten else { return }
                    gehalten = false
                    BildZaehler.endet()
                    endet()
                }
                .accessibilityElement()
                .accessibilityLabel(name)
                .accessibilityHint("Hoch- oder runterwischen verschiebt die Grenze")
                .accessibilityAdjustableAction { richtung in rueckt(richtung == .increment ? Self.schritt : -Self.schritt) }
                .accessibilityIdentifier(Bedienkennung.film("griff_" + String(griff.rawValue)))
                .platz(tipp)
        }
    }
}
