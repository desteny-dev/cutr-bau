import Foundation

// Auftrag D10, Dashboard: Der Rhythmus wird zusätzlich als Wochen- und als Monatsanzeige gezeigt (Umschalter Woche · Monat).
// In der Wochenanzeige steht jedes Format mit einem Ziel je Woche, in der Monatsanzeige mit einem Ziel je Monat. Ein Ziel im
// anderen Zeitraum wird umgerechnet: Woche → Monat mit den Tagen des Monats, Monat → Woche nur, wenn mindestens ein Video je
// Woche herauskommt (sonst bleibt die Zeile beim Monat: „1 im Monat“ ist ehrlicher als „1 je Woche“). Gezählt wird danach wie
// immer im Takt (`Takt.zeilen`); diese Datei rechnet nur die Ziele um. Der Vorschlag, welche Anzeige zuerst gilt, kommt aus
// `RhythmusAnsicht.passend`. Die Oberfläche rechnet nichts.

public enum RhythmusZeitraum {
    /// Rechnet ein Ziel in den Zeitraum `zeitraum` um. `tageImMonat` ist die Länge des Monats, in dem gezählt wird.
    /// - Woche → Monat: Anzahl × Tage ÷ 7, gerundet (3 je Woche im Dezember → 13).
    /// - Monat → Woche: Anzahl × 7 ÷ Tage, gerundet; ergibt das weniger als 1, bleibt das Ziel beim Monat.
    public static func ziel(_ ziel: TaktZiel, in zeitraum: Zeitraum, tageImMonat: Int) -> TaktZiel {
        guard ziel.zeitraum != zeitraum, tageImMonat > 0, ziel.anzahl > 0 else { return ziel }
        switch zeitraum {
        case .monat:
            return TaktZiel(anzahl: (ziel.anzahl * tageImMonat + 3) / 7, zeitraum: .monat)
        case .woche:
            let siebenfach = ziel.anzahl * 7
            guard siebenfach >= tageImMonat else { return ziel }
            return TaktZiel(anzahl: (siebenfach + tageImMonat / 2) / tageImMonat, zeitraum: .woche)
        }
    }

    /// Die Zeilen des Rhythmus in der Anzeige `zeitraum`: dieselben Zeilen wie `Takt.zeilen`, nur mit umgerechneten Zielen.
    /// Ein Ziel, das sich nicht umrechnen lässt (1 im Monat in der Wochenanzeige), bleibt beim eigenen Zeitraum.
    public static func zeilen(
        kanal: Kanal, formate: [Format], videos: [Video], jetzt: Zeitpunkt, zeitzone: TimeZone = Takt.standardZeitzone,
        plattform: Plattform? = nil, zeitraum: Zeitraum
    ) -> [TaktZeile] {
        let tage = Kalendertag(zeitpunkt: jetzt, zeitzone: zeitzone).tageImMonat
        let umgerechnet = formate.map { format -> Format in
            var kopie = format
            kopie.taktZiel = ziel(format.taktZiel, in: zeitraum, tageImMonat: tage)
            return kopie
        }
        var kanalKopie = kanal
        kanalKopie.taktEinzeln = kanal.taktEinzeln.map { ziel($0, in: zeitraum, tageImMonat: tage) }
        return Takt.zeilen(
            kanal: kanalKopie, formate: umgerechnet, videos: videos, jetzt: jetzt, zeitzone: zeitzone, plattform: plattform)
    }

    /// Der Vorschlag, mit welcher Anzeige der Rhythmus beginnt: Woche ab etwa 2 Videos je Woche, sonst Monat
    /// (die Regel steht in `RhythmusAnsicht.passend`).
    public static func vorschlag(zeilen: [TaktZeile]) -> Zeitraum {
        RhythmusAnsicht.passend(zeilen: zeilen) == .woche ? .woche : .monat
    }

    /// D12: So viele Plätze hat die Spalte der Kugeln im Rhythmus „Heute“: so viele wie die längste Reihe. Alle Reihen beginnen
    /// links in derselben Spalte, die gefüllten Kugeln zuerst. 0, wenn keine Zeile Kugeln hat.
    public static func kugelSpalten(zeilen: [TaktZeile]) -> Int {
        zeilen.compactMap { $0.kugeln?.count }.max() ?? 0
    }

    /// Die Wörter auf dem Umschalter.
    public static func wort(_ zeitraum: Zeitraum) -> String {
        switch zeitraum {
        case .woche: return "Woche"
        case .monat: return "Monat"
        }
    }

    /// Die Überschrift über den Zeilen: „Diese Woche · KW 51“ oder „Dezember“.
    public static func titel(_ zeitraum: Zeitraum, heute: Kalendertag) -> String {
        switch zeitraum {
        case .woche: return "Diese Woche · KW " + String(heute.montag.kalenderwoche.woche)
        case .monat: return KalenderText.monat(heute.monat)
        }
    }

    /// Eine Zeile unter den Zeilen, was bis zum Ende des Zeitraums noch fehlt: „Noch 3 Videos bis Sonntag“,
    /// „Noch 1 Video bis 31. Dezember“, „Ziel erreicht“. nil, wenn keine Zeile ein Ziel hat.
    /// Gezählt werden nur die Zeilen der Anzeige (Zeilen mit anderem Zeitraum, z. B. „1 im Monat“ in der Woche, zählen nicht).
    public static func rest(zeilen: [TaktZeile], zeitraum: Zeitraum, heute: Kalendertag) -> String? {
        let passende = zeilen.filter { $0.ziel > 0 && $0.zeitraum == zeitraum }
        guard !passende.isEmpty else { return nil }
        var fehlt = 0
        for zeile in passende { fehlt += max(0, zeile.ziel - zeile.erledigt) }
        if fehlt == 0 { return "Ziel erreicht" }
        let videos = fehlt == 1 ? "1 Video" : String(fehlt) + " Videos"
        let bis: String
        switch zeitraum {
        case .woche:
            bis = "Sonntag"
        case .monat:
            bis = String(heute.tageImMonat) + ". " + KalenderText.monat(heute.monat)
        }
        return "Noch " + videos + " bis " + bis
    }
}
