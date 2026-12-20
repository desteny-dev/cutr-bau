import SwiftUI
import DrehKern

// Auftrag D6, Punkt 4 – das Archiv (Tab „Archiv“, früher „Videos“): Videos, Clips und Sounds. Jede Art hat ein festes Zeichen
// (Film, Kamera, Wellenform), überall gleich. Eigene Farben gibt es für die drei Arten nicht (Begründung: `design/VORGABE.md`,
// Abschnitt Farbreihe). Videos sind echte Daten (`AppZustand.archivVideos`); für Clips und Sounds gibt es im Modell noch nichts,
// darum sind sie leer (E09). Reihenfolge, Filter und Texte kommen aus dem Kern (`Archiv`).

extension ArchivArt {
    /// Das feste Zeichen der Art: im Archiv und überall, wo ein Video, ein Clip oder ein Sound steht.
    var symbol: String {
        switch self {
        case .videos: return "film"
        case .clips: return "video"
        case .sounds: return "waveform"
        }
    }
}

/// Womit das Archiv startet (für die Bilder): Art, Suchtext, Ort-Filter und Weg durch die Ordner. Normal: Videos, ganz oben.
/// D9: Es gibt nur noch die Ordner-Ansicht (keine Sicht zum Wählen, keine Chips).
struct ArchivStart: Hashable {
    var art: ArchivArt = .videos
    /// Der Text in der Suchleiste; leer = keine Suche (die Ordner stehen da).
    var suche: String = ""
    /// Nur Clips: der gewählte Ort; nil = alle Orte.
    var ort: String? = nil
    /// Nur Clips: Das Pop-up der Orte ist offen (D10; bis D9 eine aufgeklappte Liste).
    var ortOffen: Bool = false
    /// Der Weg durch die Ordner; leer = ganz oben.
    var pfad: [ArchivSchritt] = []
    /// Liste oder Kacheln (D10): gilt für Videos, Clips und Sounds gleich.
    var darstellung: ArchivDarstellung = .start
}
