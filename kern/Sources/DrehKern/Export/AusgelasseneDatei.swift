import Foundation

// Einzelne Mängel halten die Übergabe aus (FK3C, Befund FP3 M5): ein Clip, der fehlt, falsch heißt oder kürzer als ein
// Bild ist, bleibt aus der Mappe draußen und wird im Bericht genannt. Braucht ihn ein Teil, wird der Teil „FEHLT“,
// braucht ihn eine Kamera in einem Teil, steht dort „<B> fehlt: …“. Die Mappe entsteht trotzdem.
// Die Regeln dazu stehen nur hier; Mappe, Geräte-Ordner, App und `drehkern-export` rufen sie auf.

/// Ein Clip, den die Übergabe ausgelassen hat, und warum.
public struct AusgelasseneDatei: Hashable, Sendable {
    public enum Grund: String, Hashable, Sendable {
        /// Die Datei liegt nicht da (weder im Clip-Ordner noch schon in der Mappe).
        case fehlt
        /// Der Name folgt nicht der Regel `<Kürzel>_L<dd>_<A–D>_<nnn>.mov` oder trägt ein anderes Kürzel.
        case nameFalsch = "name_falsch"
        /// Der Clip ist kürzer als ein Bild.
        case zuKurz = "zu_kurz"

        /// Kurz für den Bericht: „fehlt“, „heißt falsch“, „kürzer als ein Bild“.
        public var text: String {
            switch self {
            case .fehlt: return "fehlt"
            case .nameFalsch: return "heißt falsch"
            case .zuKurz: return "kürzer als ein Bild"
            }
        }
    }

    public var name: String
    public var grund: Grund

    public init(name: String, grund: Grund) {
        self.name = name
        self.grund = grund
    }

    /// Eine Zeile für den Bericht: „D13_L02_B_001.mov: fehlt“.
    public var satz: String { name + ": " + grund.text }

    /// Der Grund, warum ein Clip des Videos nicht in die Übergabe kommt; nil = er kommt hinein.
    /// Die eine Stelle für diese Regel (Mappe und Geräte-Ordner). Ob die Datei da liegt, weiß der Kern nicht;
    /// das sagt der Aufrufer mit `fehlendeDateien`.
    public static func grund(clip: Clip, kuerzel: String) -> Grund? {
        guard let name = Clipname(text: clip.dateiname), name.videoKuerzel == kuerzel else { return .nameFalsch }
        if clip.bildrate > 0, Bilder.ganze(ms: clip.dauerMs, bildrate: clip.bildrate) < 1 { return .zuKurz }
        return nil
    }

    /// Teilt die Clips in die, die hineinkommen, und die ausgelassenen (Reihenfolge bleibt).
    /// `fehlendeDateien`: Dateinamen, die der Aufrufer nicht gefunden hat.
    static func aussortieren(
        _ clips: [Clip], kuerzel: String, fehlendeDateien: Set<String>
    ) -> (brauchbar: [Clip], ausgelassen: [AusgelasseneDatei]) {
        var brauchbar: [Clip] = []
        var ausgelassen: [AusgelasseneDatei] = []
        for clip in clips {
            if let grund = grund(clip: clip, kuerzel: kuerzel) {
                ausgelassen.append(AusgelasseneDatei(name: clip.dateiname, grund: grund))
            } else if fehlendeDateien.contains(clip.dateiname) {
                ausgelassen.append(AusgelasseneDatei(name: clip.dateiname, grund: .fehlt))
            } else {
                brauchbar.append(clip)
            }
        }
        return (brauchbar, ausgelassen)
    }

    /// Der Satz für `LIESMICH.txt` und den Bericht: alle ausgelassenen Dateien in einer Zeile; leer, wenn keine.
    public static func bericht(_ liste: [AusgelasseneDatei]) -> String {
        guard !liste.isEmpty else { return "" }
        return "Ausgelassen (nicht in der Timeline): " + liste.map(\.satz).joined(separator: "; ")
    }
}
