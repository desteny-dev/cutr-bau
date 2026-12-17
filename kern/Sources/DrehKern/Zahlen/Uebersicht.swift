import Foundation

// Die Übersicht auf Start (Auftrag D1): Aufrufe der letzten 7 Tage und Follower je Plattform.
// Die Oberfläche rechnet nichts: Summe, Säulen-Höhen, Veränderung und alle Texte kommen von hier.

/// Follower eines Kanals auf einer Plattform.
public struct FollowerStand: Hashable, Sendable {
    public var plattform: Plattform
    public var follower: Int
    /// Zuwachs in den letzten 7 Tagen (negativ = Rückgang); nil = unbekannt.
    public var zuwachs: Int?

    public init(plattform: Plattform, follower: Int, zuwachs: Int? = nil) {
        self.plattform = plattform
        self.follower = follower
        self.zuwachs = zuwachs
    }

    /// Im Kurz-Format: „12k“.
    public var followerText: String { ZahlenText.kurz(follower) }

    /// „+120“, „−8“, „±0“ bzw. „–“.
    public var zuwachsText: String { Uebersicht.vorzeichenText(zuwachs) }
}

/// Aufrufe eines Kanals an einem Tag (alle Plattformen zusammen).
public struct TagesAufrufe: Codable, Hashable, Sendable {
    public var tag: Kalendertag
    public var aufrufe: Int

    public init(tag: Kalendertag, aufrufe: Int) {
        self.tag = tag
        self.aufrufe = aufrufe
    }
}

/// Die rohen Zahlen der Übersicht, so wie sie der Server (oder das Beispiel) liefert.
public struct UebersichtZahlen: Hashable, Sendable {
    public var follower: [FollowerStand]
    /// Aufrufe je Tag, alle Plattformen zusammen, in beliebiger Reihenfolge; für die Veränderung zur Vorwoche 14 Tage.
    /// Nur noch der Ersatz für „Gesamt“, wenn es keine Zahlen je Plattform gibt (VK5): Sonst ist „Gesamt“ die Summe
    /// der Plattformen. `KanalZahlen.uebersicht` füllt dieses Feld nicht.
    public var tage: [TagesAufrufe]
    /// Aufrufe je Plattform (für den Filter auf Start, Auftrag D2). Ein Eintrag ohne Tage heißt: Diese Plattform
    /// liefert keine Tageswerte (die Sicht zeigt „–“, nicht „0“).
    public var plattformTage: [PlattformAufrufe]
    /// Follower je Plattform an einzelnen Tagen, für die Zeitleiste (Auftrag D3); darf fehlen.
    public var followerTage: [PlattformFollower]

    public init(
        follower: [FollowerStand] = [], tage: [TagesAufrufe] = [], plattformTage: [PlattformAufrufe] = [],
        followerTage: [PlattformFollower] = []
    ) {
        self.follower = follower
        self.tage = tage
        self.plattformTage = plattformTage
        self.followerTage = followerTage
    }
}

/// Eine Säule der Karte „Aufrufe · 7 Tage“.
public struct AufrufeSaeule: Hashable, Sendable {
    public var tag: Kalendertag
    /// „Mo“ … „So“
    public var wochentag: String
    public var aufrufe: Int
    /// Im Kurz-Format: „1,9k“.
    public var aufrufeText: String
    /// Höhe der Säule: 0 … 1000, der höchste Tag hat 1000.
    public var anteilPromille: Int
    public var istHeute: Bool
}

/// Die Karte „Aufrufe · 7 Tage“.
public struct AufrufeWoche: Hashable, Sendable {
    public var summe: Int
    /// Genau, mit Tausender-Punkt: „13.640“.
    public var summeText: String
    /// Immer 7 Säulen, der älteste Tag zuerst, die letzte ist heute.
    public var saeulen: [AufrufeSaeule]
    /// „+18 % zur Vorwoche“; nil, wenn es für die 7 Tage davor keine Zahlen gibt.
    public var veraenderungText: String?
}

/// Rechnungen für die Übersicht auf Start.
public enum Uebersicht {
    /// So viele Tage zeigt die Karte „Aufrufe“.
    public static let tage = 7

    /// Die letzten 7 Tage bis heute. Tage ohne Eintrag zählen 0, mehrere Einträge eines Tags werden addiert.
    /// Die Veränderung vergleicht die Summe mit den 7 Tagen davor.
    public static func aufrufe(_ eintraege: [TagesAufrufe], heute: Kalendertag) -> AufrufeWoche {
        var jeTag: [Kalendertag: Int] = [:]
        for eintrag in eintraege {
            jeTag[eintrag.tag, default: 0] += max(0, eintrag.aufrufe)
        }
        let anzahl = Uebersicht.tage
        let woche = (0..<anzahl).map { heute.plus(tage: $0 - (anzahl - 1)) }
        let werte = woche.map { jeTag[$0] ?? 0 }
        let hoechster = werte.max() ?? 0
        let summe = werte.reduce(0, +)
        var saeulen: [AufrufeSaeule] = []
        for (index, tag) in woche.enumerated() {
            let wert = werte[index]
            let anteil = hoechster > 0 ? (wert * 1000 + hoechster / 2) / hoechster : 0
            saeulen.append(AufrufeSaeule(
                tag: tag,
                wochentag: KalenderText.wochentage[tag.wochentag],
                aufrufe: wert,
                aufrufeText: ZahlenText.kurz(wert),
                anteilPromille: anteil,
                istHeute: tag == heute))
        }
        let vorwoche = (0..<anzahl).compactMap { jeTag[heute.plus(tage: $0 - (2 * anzahl - 1))] }
        return AufrufeWoche(
            summe: summe,
            summeText: ZahlenText.genau(summe),
            saeulen: saeulen,
            veraenderungText: veraenderungText(summe: summe, vorwoche: vorwoche))
    }

    /// „+18 % zur Vorwoche“, „−5 % zur Vorwoche“, „±0 % zur Vorwoche“; nil ohne Zahlen der Vorwoche oder bei Summe 0 dort.
    static func veraenderungText(summe: Int, vorwoche: [Int]) -> String? {
        let vorher = vorwoche.reduce(0, +)
        guard !vorwoche.isEmpty, vorher > 0 else { return nil }
        let promille = Double(summe - vorher) * 1000 / Double(vorher)
        let prozent = ZahlenText.prozentZahl(promille: promille)
        let vorzeichen = prozent > 0 ? "+" : (prozent < 0 ? "−" : "±")
        return vorzeichen + String(abs(prozent)) + " % zur Vorwoche"
    }

    /// Zahl mit Vorzeichen im Kurz-Format: „+120“, „−8“, „±0“; ohne Wert „–“.
    public static func vorzeichenText(_ zahl: Int?) -> String {
        guard let zahl else { return ZahlenText.fehlt }
        if zahl > 0 { return "+" + ZahlenText.kurz(zahl) }
        if zahl < 0 { return ZahlenText.kurz(zahl) }
        return "±0"
    }
}

extension ZahlenText {
    /// Genaue Zahl mit Tausender-Punkt: 13640 → „13.640“, 999 → „999“, −1200 → „−1.200“.
    public static func genau(_ zahl: Int) -> String {
        if zahl < 0 { return "−" + genau(-zahl) }
        let ziffern = Array(String(zahl))
        var text = ""
        for (index, ziffer) in ziffern.enumerated() {
            if index > 0 && (ziffern.count - index) % 3 == 0 {
                text.append(".")
            }
            text.append(ziffer)
        }
        return text
    }
}
