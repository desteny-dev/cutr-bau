import Foundation

/// Der Kurztitel eines Videos im Kalender: ein Wort, höchstens 6 Zeichen.
public enum Kurztitel {
    /// Höchstens so viele Zeichen (Zeichen, wie man sie sieht: „ö“ ist eines).
    public static let hoechstens = 6

    /// Steht für einen Kurztitel, wenn es weder Feld noch Kürzel noch ein Wort im Titel gibt (nie ein leerer Text).
    public static let ersatz = "–"

    /// Gültig = nicht leer, kein Leerraum, höchstens 6 Zeichen.
    public static func istGueltig(_ text: String) -> Bool {
        !text.isEmpty && text.count <= hoechstens && !text.contains(where: { $0.isWhitespace })
    }

    /// Kurztitel für die Anzeige:
    /// 1. das Feld `kurztitel`, wenn es gültig ist;
    /// 2. sonst bei Videos einer Folge das Video-Kürzel („D13“; ein Short das seines Originals);
    /// 3. sonst das erste Wort des Titels aus 3 bis 6 Buchstaben, das kein Füllwort ist (`TextRegel.istFuellwort`);
    /// 4. sonst das erste Wort: bis 5 Zeichen ganz, länger die ersten 5 Zeichen und ein Punkt.
    /// - Parameters:
    ///   - formate: die Formate des Kanals (für das Kürzel).
    ///   - videos: die Videos des Kanals (ein Short trägt das Kürzel seines Originals).
    public static func anzeige(von video: Video, formate: [Format], videos: [Video]) -> String {
        if let feld = video.kurztitel, istGueltig(feld) { return feld }
        if let kuerzel = FolgeFarbe.kuerzel(von: video, formate: formate, videos: videos), !kuerzel.isEmpty {
            // Ein Kürzel mit sehr hoher Folge-Nummer ist länger als 6 Zeichen: gekürzt, nie breiter als ein Kurztitel.
            return String(kuerzel.prefix(hoechstens))
        }
        let woerter = video.titel.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        for wort in woerter {
            let rein = ohneSatzzeichen(wort)
            if (3...hoechstens).contains(rein.count),
               rein.allSatisfy({ $0.isLetter }),
               !TextRegel.istFuellwort(rein) {
                return rein
            }
        }
        guard let erstes = woerter.first else { return ersatz }
        let rein = ohneSatzzeichen(erstes)
        let wort = rein.isEmpty ? erstes : rein
        return wort.count <= 5 ? wort : String(wort.prefix(5)) + "."
    }

    /// Entfernt Satzzeichen und Symbole am Anfang und Ende eines Worts („Mould,“ → „Mould“, „·“ → „“).
    static func ohneSatzzeichen(_ wort: String) -> String {
        var rest = Substring(wort)
        while let erstes = rest.first, erstes.isPunctuation || erstes.isSymbol { rest = rest.dropFirst() }
        while let letztes = rest.last, letztes.isPunctuation || letztes.isSymbol { rest = rest.dropLast() }
        return String(rest)
    }
}
