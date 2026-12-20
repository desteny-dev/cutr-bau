import Foundation

// Auftrag VK2: die Werte der Dreh-Steuerung (`DrehSteuerung`). Die Seiten (VA5, VA6) zeigen nur diese Werte und
// rechnen nichts: Zustand, Teil, Satz, Take-Nummer, Zeit, Bilanz und der Hinweis-Satz kommen fertig aus dem Kern.

/// In welcher Lage der Dreh gerade ist (so, wie die Seite sie zeigt).
public enum SteuerungsPhase: String, Hashable, Sendable, CaseIterable {
    /// Noch nichts gestartet.
    case bereit
    /// Der Countdown läuft; danach geht die Kamera an.
    case countdown
    /// Die Kamera läuft, ein Take läuft.
    case aufnahme
    /// Nach dem letzten Weiter: Der Dreh ist fertig, die Kamera läuft noch bis zum Ende der Rückgängig-Frist.
    case nachlauf
    /// Pause (von Hand, nach einem Abbruch der Kamera oder nach einem Neustart der App); die Kamera ist aus.
    case pause
    /// Der Dreh ist fertig, die Kamera ist aus.
    case fertig
    /// „In einem durch“ ist fertig, die Zuordnung der Takes wartet auf „Alles bestätigen“.
    case alleBestaetigen
}

/// Was die Steuerung wissen muss und nicht aus dem Dreh ablesen kann.
public struct SteuerungsEinstellungen: Hashable, Sendable {
    /// Dauer des Countdowns vor der Aufnahme (ms). 0 = sofort.
    public var countdownMs: Int
    /// Sprache für den Zuhörer (z. B. `en`) und den Abgleich.
    public var sprache: String
    /// Kürzel des Videos für die Clip-Namen (`D13`).
    public var videoKuerzel: String
    /// Buchstabe des Geräts im Clip-Namen (ein iPhone = Regie = D).
    public var geraet: KameraBuchstabe
    /// Ein Wort, das einen Take beendet (wie „Weiter“). nil = aus. Steht das Wort im Text des laufenden Teils,
    /// zählt es nicht als Ende.
    public var endWort: String?
    /// Freier Speicher unter diesem Wert (Bytes): Warnung (2 GB, wie `AUFTRAG_12`).
    public var speicherWarnBytes: Int
    /// Freier Speicher unter diesem Wert (Bytes): Der Clip endet (500 MB).
    public var speicherEndeBytes: Int
    /// „In einem durch“: Die Stimme darf bei der Zuordnung der Takes mithelfen (Auftrag VK7). Aus = die Vorschläge
    /// kommen nur aus den Knöpfen (Grund `ohne_stimme`).
    public var zuordnenAusStimme: Bool
    /// Dynamischer Dreh (DA10): Startwert des Schalters „Erkennung“. An = die Takes kommen aus der Stimme (Tipps sind sichere
    /// Grenzen); aus = nur aus den Tipps. Gilt für die nächste Aufnahme (`DrehSteuerung.erkennungSchalten`); bei den anderen Arten ohne Wirkung.
    public var erkennung: Bool

    public init(countdownMs: Int = 3000, sprache: String = "en", videoKuerzel: String = "D13",
                geraet: KameraBuchstabe = .d, endWort: String? = nil,
                speicherWarnBytes: Int = 2_000_000_000, speicherEndeBytes: Int = 500_000_000,
                zuordnenAusStimme: Bool = true, erkennung: Bool = true) {
        self.zuordnenAusStimme = zuordnenAusStimme
        self.erkennung = erkennung
        self.countdownMs = countdownMs
        self.sprache = sprache
        self.videoKuerzel = videoKuerzel
        self.geraet = geraet
        self.endWort = endWort
        self.speicherWarnBytes = speicherWarnBytes
        self.speicherEndeBytes = speicherEndeBytes
    }
}

/// Warum ein Befehl nicht ging (zusätzlich zu `DrehFehler` des Ablaufs).
public enum SteuerungsFehler: Error, Hashable, Sendable {
    /// Die Kamera wird gerade gestartet oder gestoppt.
    case beschaeftigt
    /// Der Countdown läuft.
    case countdownLaeuft
    /// „Von vorn“ gibt es nur bei „In einem durch“.
    case vonVornNurInEinemDurch
    /// Die Zuordnung der Takes gibt es nur nach „In einem durch“, solange sie auf „Alles bestätigen“ wartet (VK8).
    case keineZuordnung
    /// Diese Nummer gibt es in der Zuordnung nicht (VK8).
    case unbekannterVorschlag
    /// Dieser Teil gehört nicht zum Bereich des Drehs (VK8).
    case teilNichtImBereich
    /// Ein Take ist kürzer als 1 Sekunde (VK8).
    case takeZuKurz
    /// Ein Take reicht über seinen Clip hinaus oder liegt in keinem Clip (VK8).
    case ausserhalbDesClips
    /// „Alles bestätigen“ geht nicht, solange noch so viele unsichere Vorschläge offen sind (VK8).
    case nochOffen(Int)
    /// Das gibt es nur beim dynamischen Dreh (Tipps, Pillen, Schalter Erkennung; DA10).
    case nurDynamisch
    /// Diesen Bereich gibt es im Plan nicht (Pille, DA10).
    case unbekannterBereich

    /// Der Satz dazu für den Nutzer (nil: die Seite zeigt dafür keinen eigenen Satz).
    public var satz: String? {
        switch self {
        case .beschaeftigt, .countdownLaeuft, .nurDynamisch, .unbekannterBereich: return nil
        case .vonVornNurInEinemDurch: return SteuerungsSaetze.vonVornNurInEinemDurch
        case .keineZuordnung: return SteuerungsSaetze.keineZuordnung
        case .unbekannterVorschlag: return SteuerungsSaetze.unbekannterVorschlag
        case .teilNichtImBereich: return SteuerungsSaetze.teilNichtImBereich
        case .takeZuKurz: return SteuerungsSaetze.takeZuKurz
        case .ausserhalbDesClips: return SteuerungsSaetze.ausserhalbDesClips
        case .nochOffen(let zahl): return SteuerungsSaetze.nochPruefen(zahl)
        }
    }
}

/// Alles, was eine Dreh-Seite zeigt. Entsteht nur in `DrehSteuerung.ansicht()`.
public struct SteuerungsAnsicht: Hashable, Sendable {
    public var phase: SteuerungsPhase
    /// Stand des Schalters Ablesen/Frei (am Anfang der Wert aus dem Konto).
    public var textModus: DrehTextModus
    /// Der Teil, der dran ist (nil, solange nichts läuft).
    public var teilId: Kennung?
    /// Nummer des Teils zum Anzeigen („Teil 4“), Stelle im ganzen Plan ab 1.
    public var teilNummer: Int?
    /// Zahl der Teile im Dreh (ohne B-Roll).
    public var teilZahl: Int
    /// Der Satz, an dem die Stimme (oder der Tipp) gerade ist, ab 0; nil ohne Text.
    public var satz: Int?
    /// Zahl der Sätze des Teils, gegen die gehört wird (0 bei Stichworten, Handlung, Teilen ohne Text).
    public var satzZahl: Int
    /// So wird der Teil gerade gezeigt (Schalter im Dreh gewinnt, sonst die Angabe am Teil; FP1 M9).
    public var zeigt: DrehAnzeige?
    /// Wo die Stimme im Text ist (nil, wenn kein Teil Text hat).
    public var stelle: Stelle?
    /// Nummer des laufenden Takes im Teil.
    public var takeNummer: Int?
    /// Dreh-Zeit jetzt in ms (ab Ende des ersten Countdowns).
    public var zeitMs: Int
    /// `zeitMs` als „m:ss“.
    public var zeitText: String
    /// Rest des Countdowns in ms.
    public var countdownRestMs: Int?
    /// Wie lange Rückgängig noch geht (ms); nil, wenn es nichts rückgängig zu machen gibt.
    public var rueckgaengigRestMs: Int?
    /// Wie lange die Kamera im Nachlauf noch läuft (ms); nil außerhalb des Nachlaufs.
    public var nachlaufRestMs: Int?
    /// Die Kamera nimmt gerade auf.
    public var aufnahmeLaeuft: Bool
    /// Zahl der Clips dieses Drehs (bisher gestartete Aufnahmen).
    public var clipZahl: Int
    public var bilanz: Bilanz
    /// „1:30 aufgenommen · 4 Takes in 3 Teilen“
    public var bilanzText: String
    /// Ein Satz für den Nutzer (Abbruch, Warnung, Neustart); nil, wenn es nichts zu sagen gibt.
    public var hinweis: String?
    /// „In einem durch“: der wievielte Durchlauf des Bereichs (1, 2, …); jedes „Von vorn“ zählt einen weiter.
    /// Bei „Teil für Teil“ immer 1.
    public var durchlauf: Int
    /// „Teil 4–6 · 3 Teile“, bei Lücken „3 Teile“ (`DrehBereich.bereichText`); leer bei „Teil für Teil“.
    public var bereichText: String
    /// „Von vorn“ geht jetzt: nur „In einem durch“, nur während die Aufnahme läuft oder in der Pause.
    public var vonVornMoeglich: Bool
}

/// Die Sätze der Steuerung, an einer Stelle.
public enum SteuerungsSaetze {
    public static let vonVornNurInEinemDurch = "Von vorn gibt es nur bei „In einem durch“."

    // MARK: Zuordnung (VK8)

    public static let keineZuordnung = "Zuordnen gibt es nur nach „In einem durch“, wenn der Dreh fertig ist."
    public static let unbekannterVorschlag = "Diesen Vorschlag gibt es nicht."
    public static let teilNichtImBereich = "Dieser Teil gehört nicht zu diesem Dreh."
    public static let takeZuKurz = "Ein Take muss mindestens 1 Sekunde lang sein."
    public static let ausserhalbDesClips = "Ein Take muss innerhalb eines Clips liegen."
    public static let keinTakeGefunden = "Kein Take gefunden."

    /// Der Satz zu einem Grund, warum ein Vorschlag unsicher ist.
    public static func grund(_ grund: UnsicherGrund) -> String {
        switch grund {
        case .abdeckungNiedrig: return "Nur ein Teil des Textes wurde erkannt."
        case .grenzeUnklar: return "Anfang oder Ende ist nicht sicher."
        case .widerspruchKnopf: return "Du hast hier „Weiter“ gedrückt, der Text passt aber zu einem anderen Teil."
        case .ohneText: return "Dieser Teil hat keinen Text. Die Grenzen kommen von deinen Knöpfen."
        case .ohneStimme: return "Ohne Spracherkennung. Die Grenzen kommen von deinen Knöpfen."
        }
    }

    /// „7 Takes für 5 Teile · 2 prüfen“ · „1 Take für 1 Teil · alles sicher“.
    public static func zuordnungKopf(takes: Int, teile: Int, pruefen: Int) -> String {
        let t = String(takes) + (takes == 1 ? " Take" : " Takes")
        let rest = pruefen == 0 ? "alles sicher" : String(pruefen) + " prüfen"
        return t + " für " + DrehBereichSaetze.teile(teile) + " · " + rest
    }

    /// „Noch 2 Vorschläge prüfen.“ · „Noch 1 Vorschlag prüfen.“
    public static func nochPruefen(_ zahl: Int) -> String {
        "Noch " + String(zahl) + (zahl == 1 ? " Vorschlag" : " Vorschläge") + " prüfen."
    }

    /// „Aufnahme gestoppt: Speicher voll“
    public static func abbruch(_ grund: KameraAbbruch) -> String {
        switch grund {
        case .anruf: return "Aufnahme gestoppt: Anruf"
        case .speicherVoll: return "Aufnahme gestoppt: Speicher voll"
        case .hitze: return "Aufnahme gestoppt: Gerät zu heiß"
        case .hintergrund: return "Aufnahme gestoppt: App im Hintergrund"
        }
    }

    /// „Wenig Speicher: noch 1,5 GB frei“ (eine Nachkommastelle, abgerundet).
    public static func wenigSpeicher(freiBytes: Int) -> String {
        let zehntel = max(0, freiBytes) / 100_000_000
        let ganz = String(zehntel / 10)
        let rest = String(zehntel % 10)
        return "Wenig Speicher: noch " + ganz + "," + rest + " GB frei"
    }

    /// Nach dem Neustart der App, wenn eine Aufnahme offen war.
    public static let neuGestartet = "App neu gestartet: Die Aufnahme endet am letzten Knopf"

    public static func kameraStartetNicht(_ fehler: Error) -> String {
        guard let f = fehler as? KameraFehlerMeldung else { return "Aufnahme nicht gestartet" }
        switch f {
        case .laeuftSchon: return "Aufnahme nicht gestartet: Die Kamera läuft schon"
        case .keineKamera: return "Aufnahme nicht gestartet: Keine Kamera oder keine Erlaubnis"
        case .sonstiges(let satz): return "Aufnahme nicht gestartet: " + satz
        case .laeuftNicht, .dateinameUngueltig: return "Aufnahme nicht gestartet"
        }
    }

    public static let clipNichtBeendet = "Der Clip konnte nicht abgeschlossen werden"

    public static func mitlesenAus(_ fehler: Error) -> String {
        guard let f = fehler as? ZuhoererFehler else { return "Mitlesen aus" }
        switch f {
        case .hoertSchon: return "Mitlesen aus: Es hört schon jemand zu"
        case .spracheFehlt(let sprache): return "Mitlesen aus: Sprache " + sprache + " fehlt auf dem Gerät"
        case .keineErlaubnis: return "Mitlesen aus: Keine Erlaubnis für Mikrofon und Spracherkennung"
        case .sonstiges(let satz): return "Mitlesen aus: " + satz
        }
    }
}
