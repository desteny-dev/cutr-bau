import Foundation

// Auftrag 11: Schnittstelle zum Server. Echte Fassung `ServerNetz` (Wege aus `server/WEGE.md`),
// Test-Fassung `TestNetz` (nachgestellter Server im Arbeitsspeicher mit festen Antworten).

/// Fehler beim Reden mit dem Server.
public enum NetzFehler: Error, Hashable, Sendable {
    /// Kein Netz, Zeitüberschreitung, Server nicht erreichbar: später noch einmal.
    case keinNetz(String)
    /// 5xx: der Server ist erreichbar, aber die Anfrage ging schief. Gilt wie `keinNetz`; bekommt derselbe Schritt es
    /// mehrmals hintereinander, während der Server sonst antwortet, wird er gemeldet und der Rest gesendet (FKA, H2).
    case serverFehler(status: Int, text: String)
    /// 401: keine oder abgelaufene Sitzung. Der Nutzer gilt als abgemeldet; die Daten auf dem Gerät bleiben.
    case abgemeldet
    /// Der Server lehnt die Anfrage ab (400, 403, 404, 405, 413). Noch einmal senden hilft nicht.
    case abgelehnt(status: Int, text: String)
    /// Die Antwort passt nicht zum erwarteten Format.
    case antwortUnlesbar(String)
}

extension NetzFehler {
    /// Text für „später noch einmal“ (`Sendeende.keinNetz`).
    public var spaeterText: String {
        switch self {
        case .keinNetz(let grund): return grund
        case .serverFehler(let status, let text): return "Server antwortet \(status): \(text)"
        case .abgemeldet: return "abgemeldet"
        case .abgelehnt(let status, let text): return "Server lehnt ab (\(status)): \(text)"
        case .antwortUnlesbar(let grund): return grund
        }
    }
}

/// Antwort auf `PUT` eines Dokuments.
public enum Schreibantwort: Hashable, Sendable {
    /// 200: gespeichert, neue Version.
    case gespeichert(version: Int)
    /// 409: gleichzeitig geändert. Version und Dokument des Servers (`nil`, wenn es dort keins gibt).
    case konflikt(version: Int, dokument: Dokument?)
}

/// Antwort auf `GET /stand?seit=`.
public struct ServerStand: Hashable, Sendable {
    public var seit: Int
    public var bis: Int
    public var dokumente: [Basis]
    public var auftraege: [AuftragStand]
    /// Die Post-Läufe, die sich seit `seit` geändert haben (VK4). Eine eigene Liste, kein `Dokument`: Läufe schreibt nur der Server.
    public var postlaeufe: [PostLauf]

    public init(seit: Int, bis: Int, dokumente: [Basis], auftraege: [AuftragStand], postlaeufe: [PostLauf] = []) {
        self.seit = seit
        self.bis = bis
        self.dokumente = dokumente
        self.auftraege = auftraege
        self.postlaeufe = postlaeufe
    }
}

/// Ein Satz des Servers zu einer Plattform (ein Hinweis, der das Posten sperrt).
public struct PlattformSatz: Hashable, Sendable {
    public var plattform: Plattform
    public var satz: String

    public init(plattform: Plattform, satz: String) {
        self.plattform = plattform
        self.satz = satz
    }
}

/// Antwort auf `POST /api/v1/videos/<id>/posten`.
public enum PostenAntwort: Hashable, Sendable {
    /// 200/201: die Läufe, die es für diese Freigabe jetzt gibt.
    case gestartet([PostLauf])
    /// 409: der Server posten nicht (Blatt nicht freigegeben, andere Version, sperrende Hinweise).
    case abgewiesen(satz: String, hinweise: [PlattformSatz])
}

/// Antwort auf `POST /api/v1/videos/<id>/posten/<plattform>/absagen`.
public enum AbsageAntwort: Hashable, Sendable {
    /// 200: abgesagt. `satz` ist der Hinweis des Servers (z. B. „Bitte bei YouTube nachsehen“), wenn es einen gibt.
    case abgesagt(PostLauf?, satz: String?)
    /// 409: Absagen geht jetzt nicht (online, wird veröffentlicht, neuer Versuch kommt). Der Satz sagt, warum.
    case nichtMoeglich(satz: String, lauf: PostLauf?)
}

/// Antwort auf `POST /api/v1/kanaele/<id>/verbindungen/<plattform>/start` (`schema/verbindung.schema.json`, `start`).
public struct VerbindungStart: Hashable, Sendable {
    /// Die Einmal-Adresse, die der Browser öffnet.
    public var adresse: String
    public var giltBis: Zeitpunkt

    public init(adresse: String, giltBis: Zeitpunkt) {
        self.adresse = adresse
        self.giltBis = giltBis
    }
}

/// Was beim Trennen mit der Anmeldung bei der Plattform geschah.
public enum Widerruf: String, Codable, Hashable, Sendable {
    case ok
    case gescheitert
    case nichtMoeglich = "nicht_moeglich"
    case nichts
}

/// Antwort auf `DELETE /api/v1/kanaele/<id>/verbindungen/<plattform>`.
public struct VerbindungGetrennt: Hashable, Sendable {
    public var plattform: Plattform
    public var widerruf: Widerruf

    public init(plattform: Plattform, widerruf: Widerruf) {
        self.plattform = plattform
        self.widerruf = widerruf
    }
}

/// Antwort auf das Senden von Ereignissen.
public struct EreignisAntwort: Hashable, Sendable {
    public var neu: Int
    public var schonDa: Int

    public init(neu: Int, schonDa: Int) {
        self.neu = neu
        self.schonDa = schonDa
    }
}

/// Ein Claude-Auftrag mit seiner Version auf dem Server.
public struct AuftragStand: Codable, Hashable, Sendable {
    public var version: Int
    public var auftrag: ClaudeAuftrag

    public init(version: Int, auftrag: ClaudeAuftrag) {
        self.version = version
        self.auftrag = auftrag
    }

    enum CodingKeys: String, CodingKey {
        case version
        case auftrag = "dokument"
    }
}

/// Was die App an einem Claude-Auftrag setzen darf.
public enum AuftragAenderung: Hashable, Sendable {
    /// „Von Hand planen“ (nur bei offenem Auftrag).
    case vonHand
    /// Vorschlag übernommen oder verworfen (nur wenn Claude einen Vorschlag geschrieben hat).
    case entscheidung(VorschlagEntscheidung)
}

/// Antwort auf das Ändern eines Claude-Auftrags.
public enum AuftragAntwort: Hashable, Sendable {
    case gespeichert(AuftragStand)
    case konflikt(AuftragStand)
}

/// Der Server, wie der Abgleich ihn sieht.
public protocol Netz: Sendable {
    // Anmeldung
    /// Code per E-Mail anfordern.
    func codeAnfordern(email: String) async throws
    /// Mit dem Code anmelden; das Token wird in der Sitzung abgelegt.
    func anmelden(email: String, code: String) async throws
    /// Abmelden. Das Token wird auch dann vergessen, wenn der Server nicht erreichbar ist.
    func abmelden() async throws
    /// Gibt es ein Token?
    func istAngemeldet() async -> Bool

    // Daten
    func dokumentSchreiben(_ adresse: DokumentAdresse, basis: Int, dokument: Dokument) async throws -> Schreibantwort
    func standHolen(seit: Int) async throws -> ServerStand
    func ereignisseSenden(dreh: Kennung, _ ereignisse: [Ereignis]) async throws -> EreignisAntwort

    // Claude-Aufträge
    func auftragAnlegen(_ auftrag: ClaudeAuftrag) async throws -> AuftragStand
    func auftraegeHolen(nurOffene: Bool) async throws -> [AuftragStand]
    func auftragAendern(_ id: Kennung, basis: Int, _ aenderung: AuftragAenderung) async throws -> AuftragAntwort

    // Claude verbinden (E01)
    /// Die verbundenen Claude-Clients (`GET /api/v1/claude_verbindungen`).
    func claudeVerbindungenHolen() async throws -> [ClaudeVerbindung]
    /// Trennt einen Client endgültig (`DELETE /api/v1/claude_verbindungen/<id>`); seine Token gelten sofort nicht mehr.
    func claudeVerbindungTrennen(id: String) async throws

    // Zahlen (VK5)
    /// Die Zahlen eines Kanals (`GET /api/v1/kanaele/<id>/zahlen`, Format `schema/kanal_zahlen.schema.json`). Immer genau eines Kanals.
    func kanalZahlenHolen(kanal: Kennung) async throws -> KanalZahlen

    // Posten (VK4)
    /// Das Post-Blatt eines Videos (`GET /api/v1/videos/<id>/postblatt`); `nil`, wenn es noch keins gibt (404).
    func postblattHolen(video: Kennung) async throws -> Basis?
    /// Die Dateien eines Kanals (`GET /api/v1/dateien?kanal=`).
    func dateienHolen(kanal: Kennung) async throws -> [Datei]
    /// Posten (`POST …/posten`) mit der Version des freigegebenen Blatts.
    func postenStarten(video: Kennung, version: Int) async throws -> PostenAntwort
    /// Absagen (`POST …/posten/<plattform>/absagen`); nur YouTube und Instagram.
    func absagen(video: Kennung, plattform: Plattform) async throws -> AbsageAntwort

    // Verbindungen (VK4)
    func verbindungenHolen(kanal: Kennung) async throws -> [Verbindung]
    func verbindungStarten(kanal: Kennung, plattform: Plattform) async throws -> VerbindungStart
    func verbindungTrennen(kanal: Kennung, plattform: Plattform) async throws -> VerbindungGetrennt

    // Claude sieht den Dreh (VS12)
    /// Was Claude zu den Takes eines Drehs empfohlen hat (`GET /api/v1/drehs/<id>/empfehlungen`). Ohne verbundenes Claude: leer.
    func claudeEmpfehlungenHolen(dreh: Kennung) async throws -> [ClaudeEmpfehlung]
}

extension Netz {
    /// Für Netze ohne Posten (z. B. Stellvertreter in Tests): es gibt es nicht. Die echten Fassungen (`ServerNetz`, `TestNetz`) überschreiben das.
    public func postblattHolen(video: Kennung) async throws -> Basis? {
        throw NetzFehler.keinNetz("Posten gibt es bei diesem Netz nicht.")
    }
    public func dateienHolen(kanal: Kennung) async throws -> [Datei] {
        throw NetzFehler.keinNetz("Posten gibt es bei diesem Netz nicht.")
    }
    public func postenStarten(video: Kennung, version: Int) async throws -> PostenAntwort {
        throw NetzFehler.keinNetz("Posten gibt es bei diesem Netz nicht.")
    }
    public func absagen(video: Kennung, plattform: Plattform) async throws -> AbsageAntwort {
        throw NetzFehler.keinNetz("Posten gibt es bei diesem Netz nicht.")
    }
    public func verbindungenHolen(kanal: Kennung) async throws -> [Verbindung] {
        throw NetzFehler.keinNetz("Verbindungen gibt es bei diesem Netz nicht.")
    }
    public func verbindungStarten(kanal: Kennung, plattform: Plattform) async throws -> VerbindungStart {
        throw NetzFehler.keinNetz("Verbindungen gibt es bei diesem Netz nicht.")
    }
    public func verbindungTrennen(kanal: Kennung, plattform: Plattform) async throws -> VerbindungGetrennt {
        throw NetzFehler.keinNetz("Verbindungen gibt es bei diesem Netz nicht.")
    }

    /// Für Netze ohne Claude-Verbindungen (z. B. Stellvertreter in Tests): es gibt sie nicht. Die echten Fassungen überschreiben das.
    public func claudeVerbindungenHolen() async throws -> [ClaudeVerbindung] {
        throw NetzFehler.keinNetz("Claude-Verbindungen gibt es bei diesem Netz nicht.")
    }

    public func claudeVerbindungTrennen(id: String) async throws {
        throw NetzFehler.keinNetz("Claude-Verbindungen gibt es bei diesem Netz nicht.")
    }

    /// Für Netze ohne Claude-Empfehlungen (z. B. Stellvertreter in Tests): es gibt keine. Die echten Fassungen überschreiben das.
    public func claudeEmpfehlungenHolen(dreh: Kennung) async throws -> [ClaudeEmpfehlung] {
        throw NetzFehler.keinNetz("Empfehlungen von Claude gibt es bei diesem Netz nicht.")
    }

    /// Für Netze ohne Zahlen (z. B. Stellvertreter in Tests): es gibt keine. Die echten Fassungen (`ServerNetz`, `TestNetz`) überschreiben das.
    public func kanalZahlenHolen(kanal: Kennung) async throws -> KanalZahlen {
        throw NetzFehler.keinNetz("Zahlen gibt es bei diesem Netz nicht.")
    }
}

/// Ablage für das Sitzungs-Token. Auf dem iPhone der Schlüsselbund (`app/Cutr/Module/Netz/Sitzung.swift`), nie eine Datei.
public protocol TokenAblage: Sendable {
    func lesen() -> String?
    func schreiben(_ token: String?)
}

/// Token-Ablage im Arbeitsspeicher (für Tests).
public final class TokenImSpeicher: TokenAblage, @unchecked Sendable {
    private let schloss = NSLock()
    private var token: String?

    public init(_ token: String? = nil) {
        self.token = token
    }

    public func lesen() -> String? {
        schloss.lock(); defer { schloss.unlock() }
        return token
    }

    public func schreiben(_ token: String?) {
        schloss.lock(); defer { schloss.unlock() }
        self.token = token
    }
}
