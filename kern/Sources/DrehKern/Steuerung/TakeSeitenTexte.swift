import Foundation

// Auftrag DA14: die festen Texte der Take-Seiten (Bibliothek, Vorschau, Bitte prüfen). Die Oberfläche schreibt keine eigenen Sätze:
// Was ein Knopf heißt und was der Rückgängig-Hinweis sagt, steht hier, einmal.

public enum TakeSeitenText {
    /// Die Seite und die Karte auf der Seite des Videos.
    public static let titel = "Takes"
    /// Eine Zeile unter dem Titel auf der Karte am Video.
    public static let einstieg = "Alle Takes, Bitte prüfen, Bewertung"

    public static let besterTake = "Bester Take"
    public static let verwerfen = "Verwerfen"
    public static let zurueckholen = "Zurückholen"
    public static let zurueckAufErkannt = "Zurück auf erkannt"
    public static let weg = "Weg"
    public static let alleWeg = "Alle weg"
    public static let kamera = "Kamera"
    public static let bewertung = "Bewertung"
    public static let unklar = "Unklar"
    public static let planErstellen = "Plan erstellen"
    /// Der Titel der Seite „Bitte prüfen“ (am ganzen Video).
    public static let pruefenTitel = "Bitte prüfen"
    /// Der Titel des Blatts mit der Vorschau eines Takes.
    public static let vorschau = "Vorschau"
    /// So weit rückt ein Griff, wenn man ihn mit VoiceOver anpasst (ms).
    public static let griffSchrittMs = 1000
    /// Was VoiceOver zu den zwei Griffen und den zwei Pfeilen der Vorschau sagt.
    public static let griffAnfang = "Anfang"
    public static let griffEnde = "Ende"
    public static let vorigerTake = "Voriger Take"
    public static let naechsterTake = "Nächster Take"

    /// „Bitte prüfen (3)“ am Knopf der Bibliothek.
    public static func pruefen(_ anzahl: Int) -> String { "Bitte prüfen (" + String(anzahl) + ")" }

    /// „Verworfene (2)“: die Zeilen der verworfenen Takes, eingeklappt.
    public static func verworfene(_ anzahl: Int) -> String { "Verworfene (" + String(anzahl) + ")" }

    /// Was der Rückgängig-Hinweis nach einem Tipp sagt.
    public static func aenderung(_ art: EreignisArt) -> String {
        switch art {
        case .besterTake: return "Bester Take gewählt"
        case .takeBewertet: return "Bewertung geändert"
        case .takeGrenzen: return "Griffe gezogen"
        case .takeVerworfen: return "Take verworfen"
        case .takeKamera: return "Kamera gewählt"
        case .pruefenGeloest: return "Stück zugeordnet"
        default: return "Geändert"
        }
    }

    /// Nach „Zurückholen“ (dieselbe Art Ereignis wie Verwerfen).
    public static let zurueckgeholt = "Take zurückgeholt"

    /// Für `[ Alle weg ]`: ein Hinweis für alle Stücke zusammen.
    public static let alleWegGeaendert = "Alle weggelegt"
}

extension BewertungsPlatz {
    /// Was auf dem Platz der Dreier-Wahl steht: „◆ gut“ (deine Wahl), „◇ teils gut“ (Empfehlung), beide: „◆◇ gut“; sonst „schlecht“.
    public var beschriftung: String {
        let deine = gewaehlt ? TakeBewertung(wert: wert, vomNutzer: true).zeichen : ""
        let empfehlung = empfohlen ? TakeBewertung(wert: wert, vomNutzer: false).zeichen : ""
        let zeichen = deine + empfehlung
        return zeichen.isEmpty ? text : zeichen + " " + text
    }
}

extension KameraEintrag {
    /// „Kam. B“, mit „ · Plan“, wenn so im Plan steht.
    public var beschriftung: String {
        "Kam. " + buchstabe.rawValue + (plan ? " \u{00B7} Plan" : "")
    }

    /// „Kam. B fehlt“: die Kamera hat den Take nicht ganz.
    public var fehltText: String { "Kam. " + buchstabe.rawValue + " fehlt" }
}

extension PruefKnopf {
    /// „gehört zu 1.1 b“.
    public var beschriftung: String { "gehört zu " + text }
}

extension TakeBewertung {
    /// „◆ gut“ / „◇ gut“ in der Zeile eines Takes; eine Empfehlung von Claude sagt es dazu: „◇ Claude empfiehlt: gut“ (VS12).
    public var kurzText: String {
        if !vomNutzer && quelle == .ki {
            // „empfiehlt: schlecht“ klänge widersprüchlich; eine Warnung steht darum nur als „Claude: …“.
            return zeichen + (wert == .gut ? " Claude empfiehlt: " : " Claude: ") + wert.wort
        }
        return zeichen + " " + wert.wort
    }
}
