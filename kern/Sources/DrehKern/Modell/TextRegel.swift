import Foundation

/// Regeln für Wörter und Namen. Jede steht nur hier (Regel 34, Prüfung FP1 G9):
/// Text falten, Füllwörter, Dateiname ohne Endung. Die Kürzel-Prüfung steht bei `Format.istGueltigesKuerzel`.
public enum TextRegel {
    // MARK: Falten

    /// Vergleichs-Form eines Textes, die eine für Text-Abgleich, Material-Suche und Füllwörter:
    /// klein, Umlaute und Akzente weg (ä → a, é → e, ç → c, ñ → n), ß → ss, schräge Apostrophe (‘ ` ´) → ',
    /// danach ae/oe/ue → a/o/u. So werden „Müller“ und „Mueller“ beide „muller“, „Straße“ wird „strasse“.
    /// Beide Seiten eines Vergleichs laufen hier durch; darum schadet es nicht, dass „does“ zu „dos“ wird.
    public static func falten(_ text: String) -> String {
        var aus = ""
        // true, solange zuletzt ein a/o/u kam, dessen folgendes e noch wegfallen darf.
        var eFaelltWeg = false
        for z in text.lowercased() {
            let neu = faltung[z] ?? String(z)
            if neu == "e", eFaelltWeg {
                eFaelltWeg = false
                continue
            }
            aus += neu
            eFaelltWeg = neu == "a" || neu == "o" || neu == "u"
        }
        return aus
    }

    static let faltung: [Character: String] = [
        "ä": "a", "à": "a", "á": "a", "â": "a", "ã": "a", "å": "a",
        "ö": "o", "ò": "o", "ó": "o", "ô": "o", "õ": "o",
        "ü": "u", "ù": "u", "ú": "u", "û": "u",
        "é": "e", "è": "e", "ê": "e", "ë": "e",
        "í": "i", "ì": "i", "î": "i", "ï": "i",
        "ç": "c", "ñ": "n", "ß": "ss",
        "‘": "'", "`": "'", "´": "'",
    ]

    // MARK: Füllwörter

    /// Füllwörter (deutsch und englisch, gefaltet): Wörter ohne eigenen Inhalt. Sie werden nie Kurztitel und nie Tag.
    /// (Zögerlaute beim Sprechen wie „äh“ stehen bei `Normalisieren.istZoegerlaut`.)
    public static let fuellwoerter: Set<String> = [
        // deutsch
        "der", "die", "das", "den", "dem", "des", "ein", "eine", "einen", "einem", "einer", "eines",
        "und", "oder", "mit", "wie", "von", "vom", "zum", "zur", "fur", "auf", "aus", "bei", "nach",
        "ist", "mein", "meine", "dein", "deine", "ich", "wir", "was", "warum", "noch", "auch", "nicht",
        // englisch
        "the", "a", "an", "and", "how", "to", "of", "my", "in", "on", "at", "for", "with", "from",
        "is", "are", "your", "our", "this", "that", "what", "why", "when", "who", "its", "into", "not",
    ]

    /// Ist das Wort ein Füllwort? Groß/klein und Umlaute egal („Für“ = „fur“).
    public static func istFuellwort(_ wort: String) -> Bool {
        fuellwoerter.contains(falten(wort))
    }

    // MARK: Dateiname

    /// Dateiname ohne Endung („Feuer_mit_Holz.wav“ → „Feuer_mit_Holz“, „D12_S1.mp4“ → „D12_S1“).
    /// Endung = nach dem letzten Punkt 1 bis 5 Buchstaben oder Ziffern; sonst bleibt der Name ganz
    /// („Version 1.0 final“ hat keine Endung, „.hidden“ auch nicht).
    public static func ohneEndung(_ dateiname: String) -> String {
        guard let punkt = dateiname.lastIndex(of: "."), punkt != dateiname.startIndex else { return dateiname }
        let endung = dateiname[dateiname.index(after: punkt)...]
        guard (1...5).contains(endung.count), endung.allSatisfy({ $0.isLetter || $0.isNumber }) else { return dateiname }
        return String(dateiname[..<punkt])
    }
}
