import Foundation

// Auftrag 11: die Dokumente, die mit dem Server abgeglichen werden (Kanal, Format, Video, Plan, Dreh; Schnitt ab S24; Ort ab VS13).
// Jedes Dokument hat auf dem Server eine Versions-Nummer. Wer schreibt, nennt die Version, die er gelesen hat (`basis`).

/// Art eines abgeglichenen Dokuments (wie im Weg des Servers, siehe `server/WEGE.md`).
public enum DokumentArt: String, Codable, Hashable, Sendable, CaseIterable, Comparable {
    case kanal
    case format
    case video
    case plan
    case dreh
    /// Das Schnitt-Dokument eines Videos (Auftrag S24).
    case schnitt
    /// Das Post-Blatt eines Videos (Auftrag VK4; eigener Weg `/videos/<id>/postblatt`).
    case postblatt
    /// Ein Ort des Kontos (Auftrag VS13; eigener Weg `/orte/<id>`, gehört zum Konto, nicht zu einem Kanal).
    case ort

    public static func < (links: DokumentArt, rechts: DokumentArt) -> Bool {
        allCases.firstIndex(of: links)! < allCases.firstIndex(of: rechts)!
    }
}

/// Wo ein Dokument liegt: Art und Kennung. Beim Plan und beim Schnitt-Dokument ist die Kennung die des Videos
/// (ein Video hat genau einen Plan und höchstens ein Schnitt-Dokument).
public struct DokumentAdresse: Codable, Hashable, Sendable, Comparable, CustomStringConvertible {
    public var art: DokumentArt
    public var id: Kennung

    public init(_ art: DokumentArt, _ id: Kennung) {
        self.art = art
        self.id = id
    }

    public static func kanal(_ id: Kennung) -> DokumentAdresse { DokumentAdresse(.kanal, id) }
    public static func format(_ id: Kennung) -> DokumentAdresse { DokumentAdresse(.format, id) }
    public static func video(_ id: Kennung) -> DokumentAdresse { DokumentAdresse(.video, id) }
    /// Der Plan eines Videos.
    public static func plan(video id: Kennung) -> DokumentAdresse { DokumentAdresse(.plan, id) }
    public static func dreh(_ id: Kennung) -> DokumentAdresse { DokumentAdresse(.dreh, id) }
    /// Das Schnitt-Dokument eines Videos.
    public static func schnitt(video id: Kennung) -> DokumentAdresse { DokumentAdresse(.schnitt, id) }
    /// Das Post-Blatt eines Videos (ein Video hat höchstens ein Post-Blatt).
    public static func postblatt(video id: Kennung) -> DokumentAdresse { DokumentAdresse(.postblatt, id) }
    /// Ein Ort des Kontos.
    public static func ort(_ id: Kennung) -> DokumentAdresse { DokumentAdresse(.ort, id) }

    /// Weg auf dem Server (ohne `/api/v1`).
    public var weg: String {
        switch art {
        case .kanal: return "/kanaele/\(id.text)"
        case .format: return "/formate/\(id.text)"
        case .video: return "/videos/\(id.text)"
        case .plan: return "/videos/\(id.text)/plan"
        case .dreh: return "/drehs/\(id.text)"
        case .schnitt: return "/videos/\(id.text)/schnitt"
        case .postblatt: return "/videos/\(id.text)/postblatt"
        case .ort: return "/orte/\(id.text)"
        }
    }

    public var description: String { "\(art.rawValue):\(id.text)" }

    public static func < (links: DokumentAdresse, rechts: DokumentAdresse) -> Bool {
        (links.art, links.id) < (rechts.art, rechts.id)
    }
}

/// Ein abgeglichenes Dokument.
public enum Dokument: Hashable, Sendable {
    case kanal(Kanal)
    case format(Format)
    case video(Video)
    case plan(Plan)
    case dreh(Dreh)
    case schnitt(SchnittDokument)
    case postblatt(PostBlatt)
    case ort(Ort)

    public var art: DokumentArt {
        switch self {
        case .kanal: return .kanal
        case .format: return .format
        case .video: return .video
        case .plan: return .plan
        case .dreh: return .dreh
        case .schnitt: return .schnitt
        case .postblatt: return .postblatt
        case .ort: return .ort
        }
    }

    public var adresse: DokumentAdresse {
        switch self {
        case .kanal(let d): return .kanal(d.id)
        case .format(let d): return .format(d.id)
        case .video(let d): return .video(d.id)
        case .plan(let d): return .plan(video: d.videoId)
        case .dreh(let d): return .dreh(d.id)
        case .schnitt(let d): return .schnitt(video: d.videoId)
        case .postblatt(let d): return .postblatt(video: d.videoId)
        case .ort(let d): return .ort(d.id)
        }
    }

    /// Dasselbe Dokument mit dem Feld `version` (der Dreh hat keins; dort bleibt es unverändert).
    public func mitVersion(_ version: Int) -> Dokument {
        switch self {
        case .kanal(var d): d.version = version; return .kanal(d)
        case .format(var d): d.version = version; return .format(d)
        case .video(var d): d.version = version; return .video(d)
        case .plan(var d): d.version = version; return .plan(d)
        case .schnitt(var d): d.version = version; return .schnitt(d)
        case .postblatt(var d): d.version = version; return .postblatt(d)
        case .ort(var d): d.version = version; return .ort(d)
        case .dreh: return self
        }
    }

    /// Im Papierkorb (Kanal, Format, Video, Plan, Schnitt, Post-Blatt, Ort); ein Dreh ist nie im Papierkorb.
    public var imPapierkorb: Bool {
        switch self {
        case .kanal(let d): return d.imPapierkorb
        case .format(let d): return d.imPapierkorb
        case .video(let d): return d.imPapierkorb
        case .plan(let d): return d.imPapierkorb
        case .schnitt(let d): return d.imPapierkorb
        case .postblatt(let d): return d.geloeschtAm != nil
        case .ort(let d): return d.geloeschtAm != nil
        case .dreh: return false
        }
    }

    public var kanal: Kanal? { if case .kanal(let d) = self { return d } else { return nil } }
    public var format: Format? { if case .format(let d) = self { return d } else { return nil } }
    public var video: Video? { if case .video(let d) = self { return d } else { return nil } }
    public var plan: Plan? { if case .plan(let d) = self { return d } else { return nil } }
    public var dreh: Dreh? { if case .dreh(let d) = self { return d } else { return nil } }
    public var schnitt: SchnittDokument? { if case .schnitt(let d) = self { return d } else { return nil } }
    public var postblatt: PostBlatt? { if case .postblatt(let d) = self { return d } else { return nil } }
    public var ort: Ort? { if case .ort(let d) = self { return d } else { return nil } }

    /// Das Dokument als JSON nach `schema/` (so geht es an den Server).
    public func json() throws -> Data {
        switch self {
        case .kanal(let d): return try Kodierung.schreiben(d)
        case .format(let d): return try Kodierung.schreiben(d)
        case .video(let d): return try Kodierung.schreiben(d)
        case .plan(let d): return try Kodierung.schreiben(d)
        case .dreh(let d): return try Kodierung.schreiben(d)
        case .schnitt(let d): return try Kodierung.schreiben(d)
        case .postblatt(let d): return try Kodierung.schreiben(d)
        case .ort(let d): return try Kodierung.schreiben(d)
        }
    }

    /// Liest ein Dokument der angegebenen Art aus JSON.
    public static func lesen(_ art: DokumentArt, aus daten: Data) throws -> Dokument {
        switch art {
        case .kanal: return .kanal(try Kodierung.lesen(Kanal.self, aus: daten))
        case .format: return .format(try Kodierung.lesen(Format.self, aus: daten))
        case .video: return .video(try Kodierung.lesen(Video.self, aus: daten))
        case .plan: return .plan(try Kodierung.lesen(Plan.self, aus: daten))
        case .dreh: return .dreh(try Kodierung.lesen(Dreh.self, aus: daten))
        case .schnitt: return .schnitt(try Kodierung.lesen(SchnittDokument.self, aus: daten))
        case .postblatt: return .postblatt(try Kodierung.lesen(PostBlatt.self, aus: daten))
        case .ort: return .ort(try Kodierung.lesen(Ort.self, aus: daten))
        }
    }
}

extension Dokument: Codable {
    enum CodingKeys: String, CodingKey {
        case art
        case dokument
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(DokumentArt.self, forKey: .art) {
        case .kanal: self = .kanal(try c.decode(Kanal.self, forKey: .dokument))
        case .format: self = .format(try c.decode(Format.self, forKey: .dokument))
        case .video: self = .video(try c.decode(Video.self, forKey: .dokument))
        case .plan: self = .plan(try c.decode(Plan.self, forKey: .dokument))
        case .dreh: self = .dreh(try c.decode(Dreh.self, forKey: .dokument))
        case .schnitt: self = .schnitt(try c.decode(SchnittDokument.self, forKey: .dokument))
        case .postblatt: self = .postblatt(try c.decode(PostBlatt.self, forKey: .dokument))
        case .ort: self = .ort(try c.decode(Ort.self, forKey: .dokument))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(art, forKey: .art)
        switch self {
        case .kanal(let d): try c.encode(d, forKey: .dokument)
        case .format(let d): try c.encode(d, forKey: .dokument)
        case .video(let d): try c.encode(d, forKey: .dokument)
        case .plan(let d): try c.encode(d, forKey: .dokument)
        case .dreh(let d): try c.encode(d, forKey: .dokument)
        case .schnitt(let d): try c.encode(d, forKey: .dokument)
        case .postblatt(let d): try c.encode(d, forKey: .dokument)
        case .ort(let d): try c.encode(d, forKey: .dokument)
        }
    }
}

/// Der zuletzt vom Server bestätigte Stand eines Dokuments: die Version und das Dokument in dieser Version.
/// Auf ihn werden die wartenden Schritte angewendet; seine Version ist die `basis` beim nächsten Senden.
public struct Basis: Codable, Hashable, Sendable {
    public var version: Int
    public var dokument: Dokument

    public init(version: Int, dokument: Dokument) {
        self.version = version
        self.dokument = dokument
    }

    public var adresse: DokumentAdresse { dokument.adresse }
}
