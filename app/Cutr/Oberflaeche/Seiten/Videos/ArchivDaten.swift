import SwiftUI
import DrehKern

// Auftrag D6, Punkt 4 – das Archiv (Tab „Archiv“, früher „Videos“): Videos, Clips und Sounds. Jede Art hat ein festes Zeichen
// (Film, Kamera, Wellenform), überall gleich. Eigene Farben gibt es für die drei Arten nicht (Begründung: `design/VORGABE.md`,
// Abschnitt Farbreihe). Videos sind echte Daten (`AppZustand.archivVideos`); für Clips und Sounds gibt es im Modell noch nichts,
// darum stehen hier erfundene Einträge (`EntwurfBibliothek`). Reihenfolge, Filter und Texte kommen aus dem Kern (`Archiv`).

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

/// Erfundene Clips und Sounds, bis das Modell sie kennt (nur erfundene Namen, keine echten Aufnahmen).
enum EntwurfBibliothek {
    private static func eintrag(
        _ art: ArchivArt, _ titel: String, ort: String, taetigkeit: String? = nil, dauer: String, datum: String, tage: Int
    ) -> ArchivEintrag {
        ArchivEintrag(
            id: "entwurf_" + art.rawValue + "_" + titel, art: art, titel: titel, gruppe: ort, taetigkeit: taetigkeit,
            dauerText: dauer, datumText: datum,
            bezugszeit: Zeitpunkt(millisekunden: 1_790_000_000_000 - tage * 86_400_000))
    }

    static let clips: [ArchivEintrag] = [
        eintrag(.clips, "Brett längs", ort: "Werkstatt", taetigkeit: "Sägen", dauer: "0:14", datum: "8.12.", tage: 5),
        eintrag(.clips, "Zuschnitt", ort: "Werkstatt", taetigkeit: "Sägen", dauer: "0:22", datum: "6.12.", tage: 7),
        eintrag(.clips, "Kante glatt", ort: "Werkstatt", taetigkeit: "Schleifen", dauer: "0:09", datum: "4.12.", tage: 9),
        eintrag(.clips, "Erste Tomaten", ort: "Garten", taetigkeit: "Ernten", dauer: "0:31", datum: "1.12.", tage: 12),
        eintrag(.clips, "Landstraße", ort: "Unterwegs", taetigkeit: "Fahrt", dauer: "0:45", datum: "28.11.", tage: 15),
        eintrag(.clips, "Brücke", ort: "Unterwegs", taetigkeit: "Fahrt", dauer: "0:18", datum: "27.11.", tage: 16),
    ]

    static let sounds: [ArchivEintrag] = [
        eintrag(.sounds, "Ruhiger Takt", ort: "Musik", dauer: "2:40", datum: "10.12.", tage: 3),
        eintrag(.sounds, "Schlag", ort: "Effekte", dauer: "0:02", datum: "9.12.", tage: 4),
        eintrag(.sounds, "Wind im Hof", ort: "Atmo", dauer: "1:05", datum: "2.12.", tage: 11),
        eintrag(.sounds, "Ansage kurz", ort: "Stimme", dauer: "0:06", datum: "30.11.", tage: 13),
    ]

    /// Die Einträge einer Art ohne Videos (die kommen aus dem Zustand); neueste zuerst.
    static func eintraege(_ art: ArchivArt) -> [ArchivEintrag] {
        switch art {
        case .videos: return []
        case .clips: return Archiv.sortiert(clips)
        case .sounds: return Archiv.sortiert(sounds)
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
