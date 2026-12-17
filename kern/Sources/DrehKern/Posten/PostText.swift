import Foundation

/// Der Text, den eine Plattform bekommt.
public struct PostText: Hashable, Sendable {
    /// nil bei Plattformen ohne Titel (Instagram, TikTok).
    public var titel: String?
    public var beschreibung: String

    public init(titel: String?, beschreibung: String) {
        self.titel = titel
        self.beschreibung = beschreibung
    }

    /// Zahl der Hashtags in Titel und Beschreibung.
    public var hashtags: Int {
        PostTexte.hashtags(in: titel ?? "") + PostTexte.hashtags(in: beschreibung)
    }
}

/// Text je Plattform (Auftrag P04, Punkt 4).
public enum PostTexte {
    /// YouTube und Pinterest kennen einen Titel, Instagram und TikTok nicht.
    public static func kenntTitel(_ plattform: Plattform) -> Bool {
        switch plattform {
        case .youtube, .pinterest: return true
        case .instagram, .tiktok: return false
        }
    }

    /// Text für eine Plattform:
    /// - YouTube, Pinterest: Titel und Beschreibung.
    /// - Instagram, TikTok: die Beschreibung; ist sie leer, der Titel.
    /// - Ein eigener Text der Plattform („Anpassen“) geht vor.
    public static func text(fuer plattform: Plattform, blatt: PostBlatt) -> PostText {
        let anpassen = blatt.zeile(plattform)?.anpassen
        let eigeneBeschreibung = nichtLeer(anpassen?.beschreibung)
        if kenntTitel(plattform) {
            return PostText(
                titel: nichtLeer(anpassen?.titel) ?? blatt.titel,
                beschreibung: eigeneBeschreibung ?? blatt.beschreibung)
        }
        if let eigeneBeschreibung { return PostText(titel: nil, beschreibung: eigeneBeschreibung) }
        let beschreibung = nichtLeer(blatt.beschreibung) ?? blatt.titel
        return PostText(titel: nil, beschreibung: beschreibung)
    }

    /// Zeichen, wie die Plattformen zählen: UTF-16-Einheiten (ein Emoji zählt 2).
    public static func zeichen(_ text: String) -> Int {
        text.utf16.count
    }

    /// Zahl der Hashtags: `#` am Wortanfang, gefolgt von mindestens einem Buchstaben, einer Ziffer oder `_`.
    public static func hashtags(in text: String) -> Int {
        var anzahl = 0
        var vorher: Character? = nil
        var index = text.startIndex
        while index < text.endIndex {
            let zeichen = text[index]
            let naechster = text.index(after: index)
            if zeichen == "#", !(vorher.map(istWortzeichen) ?? false),
               naechster < text.endIndex, istWortzeichen(text[naechster]) {
                anzahl += 1
            }
            vorher = zeichen
            index = naechster
        }
        return anzahl
    }

    private static func istWortzeichen(_ zeichen: Character) -> Bool {
        zeichen.isLetter || zeichen.isNumber || zeichen == "_"
    }

    /// Text ohne Leerraum an den Rändern leer → nil.
    static func nichtLeer(_ text: String?) -> String? {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }
}
