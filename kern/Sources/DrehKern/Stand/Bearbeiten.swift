import Foundation

// Auftrag E09: Kanal, Format und Video ändern; Video in den Papierkorb legen und zurückholen.
// Die Seiten zeichnen nur: Welche Auswahl es gibt, wie aus den Eingaben Schritte werden, welche Sätze gelten, steht hier.
// Aus einer Eingabe entstehen nur Schritte für Felder, die sich wirklich geändert haben. So überschreibt ein Speichern
// keine Felder, die jemand anderes (zum Beispiel Claude) inzwischen geändert hat (Regel „inzwischen geändert“).

/// Eine Sprache zur Auswahl.
public struct SprachWahl: Hashable, Sendable, Identifiable {
    public let kuerzel: String
    public let name: String
    public var id: String { kuerzel }
}

/// Was der Nutzer am Kanal ändern kann: Name, Sprache.
public struct KanalEingabe: Hashable, Sendable {
    public var name: String
    public var sprache: String

    public init(name: String, sprache: String) {
        self.name = name
        self.sprache = sprache
    }
}

/// Was der Nutzer am Format ändern kann: Name, Takt, Länge, Hoch/Quer.
public struct FormatEingabe: Hashable, Sendable {
    public var name: String
    public var takt: TaktZiel
    public var laengeMinuten: Int
    public var bildformat: Bildformat

    public init(name: String, takt: TaktZiel, laengeMinuten: Int, bildformat: Bildformat) {
        self.name = name
        self.takt = takt
        self.laengeMinuten = laengeMinuten
        self.bildformat = bildformat
    }
}

/// Was der Nutzer am Video ändern kann: Name, Termin, Sprech-Art.
public struct VideoEingabe: Hashable, Sendable {
    public var titel: String
    public var termin: Kalendertag?
    public var sprechArt: DrehTextModus

    public init(titel: String, termin: Kalendertag?, sprechArt: DrehTextModus) {
        self.titel = titel
        self.termin = termin
        self.sprechArt = sprechArt
    }
}

public enum Bearbeiten {
    // MARK: Auswahl

    /// Die Sprachen der Videos eines Kanals.
    public static let sprachen: [SprachWahl] = [
        SprachWahl(kuerzel: "de", name: "Deutsch"),
        SprachWahl(kuerzel: "en", name: "Englisch"),
    ]

    /// Das Wort für eine Sprache; eine unbekannte steht in Großbuchstaben („FR“).
    public static func sprachName(_ kuerzel: String) -> String {
        sprachen.first { $0.kuerzel == kuerzel }?.name ?? kuerzel.uppercased()
    }

    /// Die Sprachen zur Auswahl: die Liste und, falls der Kanal eine andere hat, auch sie (damit nichts still wegfällt).
    public static func sprachen(aktuell: String) -> [SprachWahl] {
        guard !sprachen.contains(where: { $0.kuerzel == aktuell }) else { return sprachen }
        return sprachen + [SprachWahl(kuerzel: aktuell, name: sprachName(aktuell))]
    }

    /// Wie viele Videos je Woche oder Monat zur Auswahl stehen.
    public static let taktAnzahlen: [Int] = Array(1...10)

    /// „2 Videos pro Woche“, „1 Video pro Monat“.
    public static func taktText(_ takt: TaktZiel) -> String {
        let video = takt.anzahl == 1 ? "Video" : "Videos"
        return String(takt.anzahl) + " " + video + " pro " + zeitraumWort(takt.zeitraum)
    }

    /// Das Wort für den Zeitraum: „Woche“, „Monat“.
    public static func zeitraumWort(_ zeitraum: Zeitraum) -> String {
        zeitraum == .woche ? "Woche" : "Monat"
    }

    /// Die Längen zur Auswahl, in Minuten.
    public static let laengenMinuten: [Int] = [1, 2, 3, 5, 6, 8, 10, 12, 15, 20, 30]

    /// Die Längen zur Auswahl: die Liste und, falls die Länge des Formats nicht darin steht, auch sie (der Größe nach).
    public static func laengenMinuten(aktuell: Int) -> [Int] {
        guard aktuell > 0, !laengenMinuten.contains(aktuell) else { return laengenMinuten }
        return (laengenMinuten + [aktuell]).sorted()
    }

    /// Länge in Minuten (aufgerundet auf volle Minuten; 0 ms ergibt 0).
    public static func minuten(ms: Int) -> Int {
        ms <= 0 ? 0 : (ms + 59_999) / 60_000
    }

    public static func ms(minuten: Int) -> Int {
        minuten * 60_000
    }

    /// „6 Min.“
    public static func laengeText(minuten: Int) -> String {
        String(minuten) + " Min."
    }

    /// Hoch oder quer; hat das Format das Quadrat, steht es auch zur Auswahl.
    public static func bildformate(aktuell: Bildformat) -> [Bildformat] {
        aktuell == .quadratisch ? [.hoch, .quer, .quadratisch] : [.hoch, .quer]
    }

    /// Die Wörter für die Sprech-Art: „Ablesen“, „Frei“.
    public static func sprechArtWort(_ art: DrehTextModus) -> String {
        art == .ablesen ? "Ablesen" : "Frei"
    }

    // MARK: Termin

    /// Der Termin nach einem Tipp auf ‹ oder ›: `tage` Tage weiter (negativ zurück), nie vor heute.
    /// Ohne Termin zählt ab heute.
    public static func termin(_ aktuell: Kalendertag?, um tage: Int, heute: Kalendertag) -> Kalendertag {
        let neu = (aktuell ?? heute).plus(tage: tage)
        return neu < heute ? heute : neu
    }

    /// Der Tipp auf ›: ohne Termin heute, sonst ein Tag später.
    public static func terminSpaeter(_ aktuell: Kalendertag?, heute: Kalendertag) -> Kalendertag {
        aktuell == nil ? heute : termin(aktuell, um: 1, heute: heute)
    }

    /// Gibt es einen früheren Tag als den Termin (der nicht vor heute liegt)? Sonst zeigt die Seite ‹ nicht.
    public static func kannFrueher(_ aktuell: Kalendertag?, heute: Kalendertag) -> Bool {
        guard let aktuell else { return false }
        return aktuell > heute
    }

    /// Der Tipp auf ‹: ein Tag früher, nie vor heute.
    public static func terminFrueher(_ aktuell: Kalendertag?, heute: Kalendertag) -> Kalendertag {
        termin(aktuell, um: -1, heute: heute)
    }

    /// Der Termin als Wort: „Heute“, „Morgen“, „Fr 24.12.“; ohne Termin „Kein Termin“.
    public static func terminText(_ termin: Kalendertag?, heute: Kalendertag) -> String {
        guard let termin else { return "Kein Termin" }
        return KalenderText.tag(termin, heute: heute)
    }

    // MARK: Eingaben lesen

    public static func eingabe(kanal: Kanal) -> KanalEingabe {
        KanalEingabe(name: kanal.name, sprache: kanal.spracheVideos)
    }

    public static func eingabe(format: Format) -> FormatEingabe {
        FormatEingabe(
            name: format.name, takt: format.taktZiel,
            laengeMinuten: minuten(ms: format.vorlage.zielLaengeMs), bildformat: format.vorlage.bildformat)
    }

    /// Die Eingabe zu einem Video; ohne eigene Sprech-Art gilt die Vorgabe des Kontos (`wirksamerDrehText`).
    public static func eingabe(video: Video, vorgabe: DrehTextModus) -> VideoEingabe {
        VideoEingabe(titel: video.titel, termin: video.termin, sprechArt: video.wirksamerDrehText(vorgabe: vorgabe))
    }

    // MARK: Schritte

    private static func getrimmt(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Die Schritte, die den Kanal von `alt` zur Eingabe bringen; nur für Felder, die sich ändern.
    public static func schritte(kanal alt: Kanal, eingabe: KanalEingabe) -> [Schritt] {
        var liste: [Schritt] = []
        let name = getrimmt(eingabe.name)
        if name != alt.name { liste.append(Schritt(.kanalAendern(kanal: alt.id, feld: .name(name)))) }
        if eingabe.sprache != alt.spracheVideos {
            liste.append(Schritt(.kanalAendern(kanal: alt.id, feld: .spracheVideos(eingabe.sprache))))
        }
        return liste
    }

    /// Die Schritte, die das Format von `alt` zur Eingabe bringen; nur für Felder, die sich ändern.
    /// Die Länge zählt in vollen Minuten: Bleibt die Minuten-Zahl gleich, bleibt die genaue Länge des Formats, wie sie ist.
    public static func schritte(format alt: Format, eingabe: FormatEingabe) -> [Schritt] {
        var liste: [Schritt] = []
        let name = getrimmt(eingabe.name)
        if name != alt.name { liste.append(Schritt(.formatAendern(format: alt.id, feld: .name(name)))) }
        if eingabe.takt != alt.taktZiel { liste.append(Schritt(.formatAendern(format: alt.id, feld: .taktZiel(eingabe.takt)))) }
        let laengeAendert = eingabe.laengeMinuten != minuten(ms: alt.vorlage.zielLaengeMs)
        if laengeAendert || eingabe.bildformat != alt.vorlage.bildformat {
            let laenge = laengeAendert ? ms(minuten: eingabe.laengeMinuten) : alt.vorlage.zielLaengeMs
            // Von der alten Vorlage ausgehen, damit Kamera-Vorgabe und unbekannte Felder (PF1) erhalten bleiben.
            var vorlage = alt.vorlage
            vorlage.bildformat = eingabe.bildformat
            vorlage.zielLaengeMs = laenge
            liste.append(Schritt(.formatAendern(format: alt.id, feld: .vorlage(vorlage))))
        }
        return liste
    }

    /// Die Schritte, die das Video von `alt` zur Eingabe bringen; nur für Felder, die sich ändern.
    /// Die Sprech-Art wird nur gesetzt, wenn sie von der wirksamen abweicht (sonst bleibt „es gilt die Vorgabe“).
    public static func schritte(video alt: Video, eingabe: VideoEingabe, vorgabe: DrehTextModus) -> [Schritt] {
        var liste: [Schritt] = []
        let titel = getrimmt(eingabe.titel)
        if titel != alt.titel { liste.append(Schritt(.videoAendern(video: alt.id, feld: .titel(titel)))) }
        if eingabe.termin != alt.termin { liste.append(Schritt(.videoAendern(video: alt.id, feld: .termin(eingabe.termin)))) }
        if eingabe.sprechArt != alt.wirksamerDrehText(vorgabe: vorgabe) {
            liste.append(Schritt(.videoAendern(video: alt.id, feld: .drehText(eingabe.sprechArt))))
        }
        return liste
    }

    // MARK: Prüfen

    /// Die Sätze, die sagen, was an der Eingabe nicht geht (leer = in Ordnung). Dieselben Regeln wie beim Server (`Dokument.maengel`);
    /// die Schritte werden dazu auf das alte Dokument angewendet.
    public static func saetze(_ schritte: [Schritt], auf alt: Dokument) -> [String] {
        var dokument = alt
        for schritt in schritte {
            guard case .neu(let neu) = schritt.anwenden(auf: dokument) else { return [] }
            dokument = neu
        }
        return dokument.maengel.map(\.text)
    }

    public static func saetze(kanal alt: Kanal, eingabe: KanalEingabe) -> [String] {
        saetze(schritte(kanal: alt, eingabe: eingabe), auf: .kanal(alt))
    }

    public static func saetze(format alt: Format, eingabe: FormatEingabe) -> [String] {
        saetze(schritte(format: alt, eingabe: eingabe), auf: .format(alt))
    }

    public static func saetze(video alt: Video, eingabe: VideoEingabe, vorgabe: DrehTextModus) -> [String] {
        saetze(schritte(video: alt, eingabe: eingabe, vorgabe: vorgabe), auf: .video(alt))
    }
}

/// Die Wörter zum Papierkorb: was passiert, wenn man ein Video hineinlegt oder zurückholt.
public enum PapierkorbText {
    /// Der Knopf auf der Seite des Videos.
    public static let knopf = "In den Papierkorb"
    /// Der Satz unter dem Knopf: sagt, was passiert und dass nichts verloren geht.
    public static let erklaerung = "Das Video verschwindet aus deinen Listen. Nichts wird gelöscht: Im Papierkorb kannst du es zurückholen."
    /// Der Name der Liste.
    public static let liste = "Papierkorb"
    /// Der Knopf neben einem Video im Papierkorb.
    public static let zurueckholen = "Zurückholen"
    /// Der Satz in der leeren Liste.
    public static let leer = "Im Papierkorb liegt nichts."

    /// Die Zahl unter „Papierkorb“ auf der Seite Videos („1 Video“, „3 Videos“).
    public static func anzahlText(_ anzahl: Int) -> String {
        anzahl == 1 ? "1 Video" : "\(anzahl) Videos"
    }

    /// Der Hinweis mit „Rückgängig“ nach dem Hineinlegen.
    public static func hineingelegt(_ titel: String) -> String {
        "„\(titel)“ liegt jetzt im Papierkorb."
    }

    /// Der Hinweis mit „Rückgängig“ nach dem Zurückholen.
    public static func zurueckgeholt(_ titel: String) -> String {
        "„\(titel)“ ist wieder in deinen Videos."
    }

    /// Wie lange es im Papierkorb liegt, in Worten („seit heute“, „seit gestern“, „seit 3 Tagen“).
    public static func seit(_ am: Zeitpunkt, heute: Kalendertag, zeitzone: TimeZone = Takt.standardZeitzone) -> String {
        let tag = Kalendertag(zeitpunkt: am, zeitzone: zeitzone)
        let tage = max(0, heute.tagNummer - tag.tagNummer)
        switch tage {
        case 0: return "seit heute"
        case 1: return "seit gestern"
        default: return "seit \(tage) Tagen"
        }
    }

    /// Die Videos des Kanals im Papierkorb, zuletzt hineingelegte zuerst.
    public static func videos(_ alle: [Video], kanalId: Kennung?) -> [Video] {
        alle.filter { $0.kanalId == kanalId && $0.geloeschtAm != nil }
            .sorted { ($0.geloeschtAm ?? $0.angelegtAm) > ($1.geloeschtAm ?? $1.angelegtAm) }
    }

    /// Der Schritt „in den Papierkorb“.
    public static func hineinlegen(_ video: Video, am: Zeitpunkt) -> Schritt {
        Schritt(.inPapierkorb(.video(video.id), am: am))
    }

    /// Der Schritt „zurückholen“.
    public static func holen(_ video: Video) -> Schritt {
        Schritt(.ausPapierkorb(.video(video.id)))
    }
}
