import Foundation

// Rechnen mit ganzen Tagen für den Kalender. Nur ganze Zahlen (Tage seit 1.1.1970), keine
// Foundation-Kalender: So zählt ein Umstellungstag (23 oder 25 Stunden) immer als genau ein Tag.
// „Tag in Wien“, Uhrzeit und Wochentag stehen nur hier (Regel 34, Prüfung FP1 G8).

extension TimeZone {
    /// Versatz der Zeitzone zu UTC genau zu diesem Zeitpunkt, in ms (Wien: 1 h im Winter, 2 h im Sommer).
    func versatzMs(bei zeitpunkt: Zeitpunkt) -> Int {
        secondsFromGMT(for: zeitpunkt.datum) * 1000
    }
}

extension Zeitpunkt {
    /// Millisekunden seit 1.1.1970, wie sie in der Zeitzone auf der Uhr stehen (UTC + Versatz zu diesem Zeitpunkt).
    func ortsMs(in zeitzone: TimeZone) -> Int {
        millisekunden + zeitzone.versatzMs(bei: self)
    }
}

/// Eine Uhrzeit an einem Tag, so wie sie in der Zeitzone (Standard: Wien) auf der Uhr steht.
public struct Ortszeit: Hashable, Sendable {
    public var tag: Kalendertag
    public var stunde: Int
    public var minute: Int
    /// 0 = Montag … 6 = Sonntag (wie `Kalendertag.wochentag`).
    public var wochentag: Int

    /// „18:00“
    public var uhrzeit: String {
        Ziffern.text(stunde, 2) + ":" + Ziffern.text(minute, 2)
    }

    /// „Mo“ … „So“ (aus `KalenderText.wochentage`).
    public var wochentagName: String {
        KalenderText.wochentage[wochentag]
    }
}

extension Ortszeit {
    /// Tag, Uhrzeit und Wochentag eines Zeitpunkts in der Zeitzone.
    public init(zeitpunkt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone) {
        let tag = Kalendertag(zeitpunkt: zeitpunkt, zeitzone: zeitzone)
        let minuteDesTags = (zeitpunkt.ortsMs(in: zeitzone) - tag.tagNummer * 86_400_000) / 60_000
        self.init(tag: tag, stunde: minuteDesTags / 60, minute: minuteDesTags % 60, wochentag: tag.wochentag)
    }
}

extension Kalendertag {
    /// Der Tag, in den ein Zeitpunkt in der Zeitzone fällt. Der Versatz gilt genau zu diesem Zeitpunkt,
    /// darum stimmt es auch an den Tagen der Zeitumstellung (23:30 Wiener Zeit = derselbe Tag, 00:10 = der nächste).
    public init(zeitpunkt: Zeitpunkt, zeitzone: TimeZone) {
        self.init(tagNummer: Kalenderrechnung.abgerundet(zeitpunkt.ortsMs(in: zeitzone), 86_400_000))
    }

    /// Der Tag mit der Nummer `tagNummer` (Tage seit dem 1.1.1970).
    public init(tagNummer: Int) {
        let datum = Kalenderrechnung.datum(ausTagen: tagNummer)
        self.init(jahr: datum.jahr, monat: datum.monat, tag: datum.tag)
    }

    /// Tage seit dem 1.1.1970.
    public var tagNummer: Int {
        Kalenderrechnung.tageSeitEpoche(jahr: jahr, monat: monat, tag: tag)
    }

    /// Der Tag `tage` Tage später (negativ = früher).
    public func plus(tage: Int) -> Kalendertag {
        Kalendertag(tagNummer: tagNummer + tage)
    }

    /// Derselbe Tag `monate` Monate später (negativ = früher); gibt es ihn dort nicht, der letzte Tag des Monats.
    public func plus(monate: Int) -> Kalendertag {
        let index = jahr * 12 + (monat - 1) + monate
        let neuesJahr = Kalenderrechnung.abgerundet(index, 12)
        let neuerMonat = index - neuesJahr * 12 + 1
        let letzter = Kalenderrechnung.tageImMonat(jahr: neuesJahr, monat: neuerMonat)
        return Kalendertag(jahr: neuesJahr, monat: neuerMonat, tag: min(tag, letzter))
    }

    /// Wochentag: 0 = Montag … 6 = Sonntag.
    public var wochentag: Int {
        // 1.1.1970 war ein Donnerstag.
        ((tagNummer + 3) % 7 + 7) % 7
    }

    /// Der Montag der Woche, in der der Tag liegt (die Woche geht von Montag bis Sonntag).
    public var montag: Kalendertag {
        plus(tage: -wochentag)
    }

    /// Kalenderwoche nach ISO 8601: Die Woche gehört zu dem Jahr, in dem ihr Donnerstag liegt.
    public var kalenderwoche: (woche: Int, jahr: Int) {
        let donnerstag = montag.plus(tage: 3)
        let ersterJanuar = Kalendertag(jahr: donnerstag.jahr, monat: 1, tag: 1)
        return ((donnerstag.tagNummer - ersterJanuar.tagNummer) / 7 + 1, donnerstag.jahr)
    }

    /// Anzahl der Tage im Monat dieses Tags.
    public var tageImMonat: Int {
        Kalenderrechnung.tageImMonat(jahr: jahr, monat: monat)
    }

    /// Der erste Tag des Monats.
    public var monatsErster: Kalendertag {
        Kalendertag(jahr: jahr, monat: monat, tag: 1)
    }
}

/// Feste deutsche Wörter des Kalenders (nicht aus den Spracheinstellungen des Geräts).
public enum KalenderText {
    /// Januar … Dezember (Index 0 = Januar).
    public static let monate = [
        "Januar", "Februar", "März", "April", "Mai", "Juni",
        "Juli", "August", "September", "Oktober", "November", "Dezember",
    ]
    /// Kurzform im Kopf der Woche: „Jan.“ … „Dez.“; kurze Namen ohne Punkt.
    public static let monateKurz = [
        "Jan.", "Feb.", "März", "Apr.", "Mai", "Juni",
        "Juli", "Aug.", "Sep.", "Okt.", "Nov.", "Dez.",
    ]
    /// Mo … So (Index 0 = Montag).
    public static let wochentage = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]

    /// Eingang an einem leeren Tag heute oder in der Zukunft.
    public static let neuesVideo = "＋ Video für diesen Tag"
    /// Ein leerer Tag in der Vergangenheit.
    public static let nichts = "Nichts an diesem Tag"

    public static func monat(_ monat: Int) -> String { monate[monat - 1] }
    public static func monatKurz(_ monat: Int) -> String { monateKurz[monat - 1] }

    /// Kopf der Woche: „KW 50 · 7.–13. Dez.“, über den Monatswechsel „KW 53 · 28. Dez. – 3. Jan.“.
    public static func wochenKopf(montag: Kalendertag, sonntag: Kalendertag, kalenderwoche: Int) -> String {
        woche(kalenderwoche) + " · " + wochenSpanne(montag: montag, sonntag: sonntag)
    }

    /// Die Tage der Woche allein: „7.–13. Dez.“, über den Monatswechsel „28. Dez. – 3. Jan.“ (klein unter „KW 50“).
    public static func wochenSpanne(montag: Kalendertag, sonntag: Kalendertag) -> String {
        if montag.monat == sonntag.monat {
            return "\(montag.tag).–\(sonntag.tag). \(monatKurz(sonntag.monat))"
        }
        return "\(montag.tag). \(monatKurz(montag.monat)) – \(sonntag.tag). \(monatKurz(sonntag.monat))"
    }

    /// Kopf des Monats: „Dezember 2026“.
    public static func monatsKopf(jahr: Int, monat: Int) -> String {
        "\(self.monat(monat)) \(jahr)"
    }
}
