import Foundation

/// Was Claude tun soll.
public enum ClaudeAuftragArt: String, Codable, Hashable, Sendable, CaseIterable {
    case planErstellen = "plan_erstellen"
    case pruefen
    case kuerzen
}

/// Stand eines Claude-Auftrags.
public enum ClaudeAuftragStatus: String, Codable, Hashable, Sendable, CaseIterable {
    case offen
    case erledigt
    case vonHand = "von_hand"
}

/// Was Jonathan mit einem Vorschlag von Claude (bei „kürzen“ und „prüfen“) gemacht hat.
public enum VorschlagEntscheidung: String, Codable, Hashable, Sendable, CaseIterable {
    case uebernommen
    case verworfen
}

/// Ein Auftrag an Claude: Die App legt ihn an, Claude erledigt ihn über MCP.
public struct ClaudeAuftrag: Codable, Hashable, Sendable {
    public var id: Kennung
    public var schemaVersion: Int
    public var videoId: Kennung
    public var art: ClaudeAuftragArt
    /// Was der Nutzer dazu angegeben hat (frei).
    public var angaben: String
    public var status: ClaudeAuftragStatus
    public var angelegtAm: Zeitpunkt
    public var erledigtAm: Zeitpunkt?
    public var antwortText: String?
    /// Plan-Vorschlag von Claude (wird nicht gespeichert, bis Jonathan ihn übernimmt).
    public var vorschlag: Plan?
    public var vorschlagEntscheidung: VorschlagEntscheidung?

    public init(
        id: Kennung = Kennung(),
        schemaVersion: Int = Kodierung.schemaVersion,
        videoId: Kennung,
        art: ClaudeAuftragArt,
        angaben: String = "",
        status: ClaudeAuftragStatus = .offen,
        angelegtAm: Zeitpunkt,
        erledigtAm: Zeitpunkt? = nil,
        antwortText: String? = nil,
        vorschlag: Plan? = nil,
        vorschlagEntscheidung: VorschlagEntscheidung? = nil
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.videoId = videoId
        self.art = art
        self.angaben = angaben
        self.status = status
        self.angelegtAm = angelegtAm
        self.erledigtAm = erledigtAm
        self.antwortText = antwortText
        self.vorschlag = vorschlag
        self.vorschlagEntscheidung = vorschlagEntscheidung
    }

    enum CodingKeys: String, CodingKey {
        case id
        case schemaVersion = "schema_version"
        case videoId = "video_id"
        case art
        case angaben
        case status
        case angelegtAm = "angelegt_am"
        case erledigtAm = "erledigt_am"
        case antwortText = "antwort_text"
        case vorschlag
        case vorschlagEntscheidung = "vorschlag_entscheidung"
    }
}
