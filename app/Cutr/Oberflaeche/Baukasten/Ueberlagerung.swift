import SwiftUI

// Überlagerungen (Auftrag D4, Punkt 1): Was unter einem Blatt, einem Pop-up oder einer aufklappenden Liste liegt,
// wird leicht unscharf. Diese eine Stelle gibt es im Baukasten; Blatt und Kanal-Pille rufen sie auf.

extension View {
    /// Macht diese Ansicht leicht unscharf, solange darüber eine Überlagerung offen ist.
    /// Die Unschärfe kommt und geht mit der Bewegung `.ueberlagerung`.
    func hinterUeberlagerung(_ offen: Bool) -> some View {
        blur(radius: offen ? Mass.ueberlagerungUnscharf : 0)
            .animation(Bewegung.ueberlagerung.animation, value: offen)
    }
}
