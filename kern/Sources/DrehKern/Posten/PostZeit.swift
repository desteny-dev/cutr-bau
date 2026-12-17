import Foundation

/// Zeit fürs Posten (Auftrag P04, Punkt 7): „Jetzt“ oder ein Zeitpunkt, frühestens 15 min in der Zukunft.
/// Eingabe und Anzeige in Europe/Vienna, gespeichert wie alle Zeitpunkte (UTC). Je Plattform abweichbar.
public enum PostZeit {
    /// Ein geplanter Zeitpunkt liegt mindestens so weit in der Zukunft (PLAN_POSTEN 6).
    public static let mindestVorlaufMs = 15 * 60_000

    /// Wann eine Plattform postet: ihr eigener Zeitpunkt, sonst der des Blatts; nil = „Jetzt“.
    public static func zeitpunkt(fuer plattform: Plattform, blatt: PostBlatt) -> Zeitpunkt? {
        blatt.zeile(plattform)?.zeitpunkt ?? blatt.zeitpunkt
    }

    /// Frühester Zeitpunkt, der geplant werden darf.
    public static func fruehester(jetzt: Zeitpunkt) -> Zeitpunkt {
        Zeitpunkt(millisekunden: jetzt.millisekunden + mindestVorlaufMs)
    }

    /// nil = „Jetzt“ ist immer erlaubt; sonst frühestens 15 min ab jetzt.
    public static func istErlaubt(_ zeitpunkt: Zeitpunkt?, jetzt: Zeitpunkt) -> Bool {
        guard let zeitpunkt else { return true }
        return zeitpunkt >= fruehester(jetzt: jetzt)
    }

    /// Satz, wenn der Zeitpunkt zu früh ist; nil, wenn er passt.
    public static func satzZuFrueh(_ zeitpunkt: Zeitpunkt?, jetzt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone) -> String? {
        guard let zeitpunkt, !istErlaubt(zeitpunkt, jetzt: jetzt) else { return nil }
        let frueh = fruehester(jetzt: jetzt)
        return "Geplant werden kann frühestens 15 min ab jetzt (" + text(frueh, jetzt: jetzt, zeitzone: zeitzone)
            + "), gewählt ist " + text(zeitpunkt, jetzt: jetzt, zeitzone: zeitzone) + "."
    }

    /// Zeitpunkt aus Tag und Uhrzeit in der Zeitzone (Eingabe).
    /// Eine Uhrzeit, die es wegen der Umstellung auf Sommerzeit nicht gibt (Wien, 2:30 am letzten Sonntag im März),
    /// rückt um die Lücke vor (3:30). Eine doppelte Uhrzeit (2:30 am letzten Sonntag im Oktober) gilt beim ersten Mal (Sommerzeit).
    /// nil bei ungültiger Stunde oder Minute.
    public static func zeitpunkt(tag: Kalendertag, stunde: Int, minute: Int, zeitzone: TimeZone = Takt.standardZeitzone) -> Zeitpunkt? {
        guard (0...23).contains(stunde), (0...59).contains(minute) else { return nil }
        let wand = tag.tagNummer * 86_400_000 + (stunde * 60 + minute) * 60_000
        // Versatz 12 h vorher und nachher: Umstellungen liegen nie näher als einen Tag beieinander.
        let versatzVorher = zeitzone.versatzMs(bei: Zeitpunkt(millisekunden: wand - 43_200_000))
        let versatzNachher = zeitzone.versatzMs(bei: Zeitpunkt(millisekunden: wand + 43_200_000))
        let kandidaten = [wand - versatzVorher, wand - versatzNachher]
            .map { Zeitpunkt(millisekunden: $0) }
            .filter { $0.ortsMs(in: zeitzone) == wand }
        if let erster = kandidaten.min() { return erster }
        // Lücke: mit dem Versatz davor gerechnet landet die Zeit um die Lücke später.
        return Zeitpunkt(millisekunden: wand - versatzVorher)
    }

    /// Ortszeit eines Zeitpunkts in der Zeitzone (Anzeige); gerechnet von `Ortszeit(zeitpunkt:zeitzone:)`.
    public static func ortszeit(_ zeitpunkt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone) -> Ortszeit {
        Ortszeit(zeitpunkt: zeitpunkt, zeitzone: zeitzone)
    }

    /// Anzeige: „Heute 18:00“, „Morgen 18:00“, „Fr 18:00“ (die nächsten 6 Tage), sonst „Fr 24.12. 18:00“.
    public static func text(_ zeitpunkt: Zeitpunkt, jetzt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone) -> String {
        let ziel = ortszeit(zeitpunkt, zeitzone: zeitzone)
        let heute = ortszeit(jetzt, zeitzone: zeitzone)
        return KalenderText.tag(ziel.tag, heute: heute.tag) + " " + ziel.uhrzeit
    }
}
