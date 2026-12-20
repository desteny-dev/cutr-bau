import SwiftUI

// Überlagerungen (Auftrag D4, Punkt 1; D10: auch abgedunkelt): Was unter einem Blatt, einem Pop-up oder einer aufklappenden Liste
// liegt, wird unscharf und abgedunkelt. Diese eine Stelle gibt es im Baukasten; Blatt, Pop-up aus der Pille, ⓘ-Fenster und
// Kanal-Pille rufen sie auf.

extension View {
    /// Macht diese Ansicht unscharf und dunkler, solange darüber eine Überlagerung offen ist.
    /// Beides kommt und geht mit der Bewegung `.ueberlagerung`. Der Schleier nimmt keine Tipps an.
    func hinterUeberlagerung(_ offen: Bool) -> some View {
        blur(radius: offen ? Mass.ueberlagerungUnscharf : 0)
            .overlay {
                Color.black
                    .opacity(offen ? Mass.ueberlagerungSchleier : 0)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .animation(Bewegung.ueberlagerung.animation, value: offen)
    }
}

extension Mass {
    /// Wie stark der Hintergrund unter einer Überlagerung abgedunkelt wird (Schwarz, 0–1).
    static let ueberlagerungSchleier: Double = 0.35
}
