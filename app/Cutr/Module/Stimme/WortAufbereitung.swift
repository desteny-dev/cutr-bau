import Foundation
import DrehKern

// Aus dem, was die Spracherkennung liefert, werden `Wort`-Werte des Kerns (Auftrag VG1). Die Regel steht seit G1 im Kern
// (`WortZeiten`), hier nur der alte Name für die Aufrufer.

enum WortBildner {
    /// Teilt ein Stück Text (ein Lauf der Erkennung, meist ein Wort, manchmal mehrere) in Wörter. Die Zeit `vonMs`…`bisMs`
    /// wird gleichmäßig auf die Wörter verteilt. Leere Stücke ergeben nichts.
    static func woerter(text: String, vonMs: Int, bisMs: Int) -> [Wort] {
        WortZeiten.verteilen(text: text, vonMs: vonMs, bisMs: bisMs)
    }
}
