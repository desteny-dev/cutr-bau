import Foundation

// Die Zahlen eines Kanals für die Start-Seite (Auftrag VK5; Format: schema/kanal_zahlen.schema.json).
// Der Server sammelt (Auftrag VS6); gerechnet wird nur hier im Kern. Immer genau ein Kanal: Zahlen eines zweiten Kanals
// kommen nie dazu. Was eine Plattform nicht liefert, fehlt (nil) – nie 0 als Ersatz; die Sicht zeigt dafür „–“.

/// Follower einer Plattform jetzt.
public struct FollowerWert: Codable, Hashable, Sendable {
    public var anzahl: Int
    /// Zuwachs in den letzten 7 Tagen (negativ = Rückgang); nil = unbekannt.
    public var zuwachs7Tage: Int?

    public init(anzahl: Int, zuwachs7Tage: Int? = nil) {
        self.anzahl = anzahl
        self.zuwachs7Tage = zuwachs7Tage
    }

    enum CodingKeys: String, CodingKey {
        case anzahl
        case zuwachs7Tage = "zuwachs_7_tage"
    }
}

/// Was eine Plattform eines Kanals liefert. Jedes Feld darf fehlen.
public struct PlattformZahlen: Codable, Hashable, Sendable {
    public var plattform: Plattform
    /// nil = die Plattform liefert keine Follower.
    public var follower: FollowerWert?
    /// Aufrufe je Tag (alle Videos des Kanals auf dieser Plattform); nil = keine Tageswerte.
    public var aufrufeTage: [TagesAufrufe]?
    /// Follower am Ende einzelner Tage; nil = kein Verlauf.
    public var followerTage: [TagesFollower]?

    public init(
        plattform: Plattform, follower: FollowerWert? = nil,
        aufrufeTage: [TagesAufrufe]? = nil, followerTage: [TagesFollower]? = nil
    ) {
        self.plattform = plattform
        self.follower = follower
        self.aufrufeTage = aufrufeTage
        self.followerTage = followerTage
    }

    enum CodingKeys: String, CodingKey {
        case plattform
        case follower
        case aufrufeTage = "aufrufe_tage"
        case followerTage = "follower_tage"
    }
}

/// Die ganze Antwort für einen Kanal (`GET /api/v1/kanaele/<id>/zahlen`).
public struct KanalZahlen: Codable, Hashable, Sendable {
    public var kanalId: Kennung
    /// Zeit des Abrufs am Server.
    public var stand: Zeitpunkt
    /// Ein Eintrag je verbundene Plattform; bei zwei Einträgen derselben Plattform zählt der letzte.
    public var plattformen: [PlattformZahlen]

    public init(kanalId: Kennung, stand: Zeitpunkt, plattformen: [PlattformZahlen]) {
        self.kanalId = kanalId
        self.stand = stand
        self.plattformen = plattformen
    }

    enum CodingKeys: String, CodingKey {
        case kanalId = "kanal_id"
        case stand
        case plattformen
    }

    /// Die rohen Zahlen der Start-Seite. Jede Plattform der Antwort steht in der Auswahl, auch ohne Zahlen (dann „–“).
    /// „Gesamt“ hat keine eigene Liste: Die Sicht rechnet es als Summe der Plattformen (`UebersichtZahlen.aufrufeTage(fuer:)`).
    public var uebersicht: UebersichtZahlen {
        var jePlattform: [Plattform: PlattformZahlen] = [:]
        for eintrag in plattformen { jePlattform[eintrag.plattform] = eintrag }
        var follower: [FollowerStand] = []
        var plattformTage: [PlattformAufrufe] = []
        var followerTage: [PlattformFollower] = []
        for plattform in Plattform.allCases {
            guard let eintrag = jePlattform[plattform] else { continue }
            if let wert = eintrag.follower {
                follower.append(FollowerStand(plattform: plattform, follower: wert.anzahl, zuwachs: wert.zuwachs7Tage))
            }
            // Ein Eintrag ohne Tage heißt: keine Tageswerte („–“); er hält die Plattform in der Auswahl.
            plattformTage.append(PlattformAufrufe(plattform: plattform, tage: eintrag.aufrufeTage ?? []))
            if let tage = eintrag.followerTage {
                followerTage.append(PlattformFollower(plattform: plattform, tage: tage))
            }
        }
        return UebersichtZahlen(follower: follower, tage: [], plattformTage: plattformTage, followerTage: followerTage)
    }
}
