import SwiftUI
import DrehKern

/// Das kleine Zeichen für das Bildformat eines Videos (Auftrag D8, Punkt 4): hoch = schmales Rechteck, quer = breites Rechteck,
/// quadratisch = Quadrat. Dezent in der Farbe des Nebentexts; es steht überall, wo ein Video oder ein Format erscheint
/// (Dreh, Archiv, Kalender-Liste, Video-Seite, Kanal). Die Form kommt aus `BildformatForm` im Kern; hier wird nur gezeichnet.
/// Nur dieser Baustein zeichnet das Zeichen: kein Ort baut sich ein eigenes Rechteck.
struct BildformatZeichen: View {
    let bildformat: Bildformat
    /// Höhe des Rahmens, in dem das Zeichen steht (die Form füllt sie nach `BildformatForm.verhaeltnis`).
    var hoehe: CGFloat = Mass.bildformatZeichen

    var body: some View {
        let verhaeltnis = BildformatForm.verhaeltnis(bildformat)
        // Das Zeichen füllt den Rahmen: das längere Maß ist `hoehe`.
        let breite = verhaeltnis >= 1 ? hoehe : hoehe * verhaeltnis
        let hoch = verhaeltnis >= 1 ? hoehe / verhaeltnis : hoehe
        RoundedRectangle(cornerRadius: Radius.bildformatZeichen, style: .continuous)
            .strokeBorder(Farbe.nebentext.wert, lineWidth: Mass.bildformatZeichenRand)
            .frame(width: breite, height: hoch)
            .frame(width: hoehe, height: hoehe)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(BildformatForm.wort(bildformat))
    }
}

extension Mass {
    /// Rahmen des Bildformat-Zeichens (die Form darin ist kleiner).
    static let bildformatZeichen: CGFloat = 14
    static let bildformatZeichenRand: CGFloat = 1.5
}

extension Radius {
    static let bildformatZeichen: CGFloat = 2
}
