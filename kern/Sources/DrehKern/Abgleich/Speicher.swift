import Foundation

// Auftrag 11: Schnittstelle zum Speicher auf dem Gerät. Echte Fassung in `app/Cutr/Module/Speicher/` (je Dokument eine
// JSON-Datei, die Schlange als Datei, Ereignisse je Dreh als Zeilen-Datei), Test-Fassung `SpeicherImArbeitsspeicher`.

/// Was auf dem Gerät liegt. Jede Funktion schreibt sofort (übersteht einen Neustart der App).
public protocol Speicher: Sendable {
    /// Alle bestätigten Dokumente (Basis), je Dokument eine Datei.
    func basisAlle() throws -> [Basis]
    func basisSchreiben(_ basis: Basis) throws
    /// Entfernt die lokale Kopie eines Dokuments, das der Server nicht (mehr) kennt. Wartende Schritte bleiben in der Schlange.
    func basisEntfernen(_ adresse: DokumentAdresse) throws

    /// Die Schlange (wartende Schritte, „nicht übernommen“, Zähler). `nil` = noch nie geschrieben.
    func schlangeLesen() throws -> Schlange?
    func schlangeSchreiben(_ schlange: Schlange) throws

    /// Die zuletzt geholten Claude-Aufträge.
    func auftraegeLesen() throws -> [AuftragStand]
    func auftraegeSchreiben(_ auftraege: [AuftragStand]) throws

    /// Hängt Ereignisse an die Ereignis-Datei des Drehs an (nur anhängen, nie ändern). Die Bytes kommen aus
    /// `EreignisDatei.anhaengen(_:letztesByte:)` (trennt einen abgeschnittenen Rest ab).
    func ereignisseAnhaengen(_ ereignisse: [Ereignis], dreh: Kennung) throws
    /// Alle Ereignisse eines Drehs in Datei-Reihenfolge.
    func ereignisseLesen(dreh: Kennung) throws -> [Ereignis]
    /// Die Ereignis-Datei eines Drehs mit Zählung der übersprungenen Zeilen (`EreignisDatei.lesen`).
    func ereignisDateiLesen(dreh: Kennung) throws -> EreignisDatei.Gelesen
    /// Drehs, zu denen es eine Ereignis-Datei gibt.
    func drehsMitEreignissen() throws -> [Kennung]

    /// Die zuletzt geholten Zahlen eines Kanals (VK5); `nil` = noch nie geholt. Je Kanal eigene Zahlen, nie gemischt.
    func kanalZahlenLesen(kanal: Kennung) throws -> KanalZahlen?
    func kanalZahlenSchreiben(_ zahlen: KanalZahlen) throws

    /// Die zuletzt geholten Post-Läufe und Dateien (VK4). Leer, wenn noch nie etwas gespeichert wurde.
    func postAblageLesen() throws -> PostAblage
    func postAblageSchreiben(_ ablage: PostAblage) throws
}

/// Was der Abgleich von den Posten auf dem Gerät hält: die Post-Läufe (alle Videos) und die Dateien je Kanal.
/// Beides kommt nur vom Server und wird nie auf dem Gerät geändert, darum kein Schritt und keine Basis-Version.
public struct PostAblage: Codable, Hashable, Sendable {
    public var laeufe: [PostLauf]
    public var dateien: [KanalDateien]

    public init(laeufe: [PostLauf] = [], dateien: [KanalDateien] = []) {
        self.laeufe = laeufe
        self.dateien = dateien
    }

    /// Die Dateien eines Kanals (leer, wenn nie geholt).
    public func dateien(kanal: Kennung) -> [Datei] {
        dateien.first { $0.kanalId == kanal }?.dateien ?? []
    }

    /// Setzt die Dateien eines Kanals (ersetzt die früheren).
    public mutating func setzen(dateien neu: [Datei], kanal: Kennung) {
        dateien.removeAll { $0.kanalId == kanal }
        dateien.append(KanalDateien(kanalId: kanal, dateien: neu))
    }
}

/// Die Dateien eines Kanals, wie der Server sie zuletzt lieferte.
public struct KanalDateien: Codable, Hashable, Sendable {
    public var kanalId: Kennung
    public var dateien: [Datei]

    public init(kanalId: Kennung, dateien: [Datei]) {
        self.kanalId = kanalId
        self.dateien = dateien
    }
}

extension Speicher {
    /// Für Speicher ohne Ablage der Kanal-Zahlen (z. B. die Datei-Fassung der App, bis ein VA-Auftrag sie anlegt): nichts da, nichts gemerkt.
    public func kanalZahlenLesen(kanal: Kennung) throws -> KanalZahlen? { nil }
    public func kanalZahlenSchreiben(_ zahlen: KanalZahlen) throws {}

    /// Für Speicher ohne Ablage der Posten (z. B. die Datei-Fassung der App, bis ein VA-Auftrag sie anlegt): nichts da, nichts gemerkt.
    public func postAblageLesen() throws -> PostAblage { PostAblage() }
    public func postAblageSchreiben(_ ablage: PostAblage) throws {}

    /// Für Speicher, die nur `ereignisseLesen` kennen: keine Zählung übersprungener Zeilen.
    public func ereignisDateiLesen(dreh: Kennung) throws -> EreignisDatei.Gelesen {
        EreignisDatei.Gelesen(ereignisse: try ereignisseLesen(dreh: dreh))
    }
}

/// Speicher im Arbeitsspeicher (Test-Fassung). Mehrere `AbgleichDienst`e können ihn nacheinander benutzen
/// (so prüfen die Tests einen Neustart der App). Alles wird als JSON abgelegt, wie in den Dateien.
public final class SpeicherImArbeitsspeicher: Speicher, @unchecked Sendable {
    private let schloss = NSLock()
    private var basen: [DokumentAdresse: Data] = [:]
    private var schlange: Data?
    private var auftraege: Data?
    private var ereignisse: [Kennung: Data] = [:]
    private var kanalZahlen: [Kennung: Data] = [:]
    private var postAblage: Data?
    /// Wie oft die Schlange geschrieben wurde (für Tests).
    public private(set) var schlangeGeschrieben = 0

    public init() {}

    private func mitSchloss<T>(_ arbeit: () throws -> T) rethrows -> T {
        schloss.lock(); defer { schloss.unlock() }
        return try arbeit()
    }

    public func basisAlle() throws -> [Basis] {
        try mitSchloss { try basen.keys.sorted().map { try Kodierung.lesen(Basis.self, aus: basen[$0]!) } }
    }

    public func basisSchreiben(_ basis: Basis) throws {
        let daten = try Kodierung.schreiben(basis)
        mitSchloss { basen[basis.adresse] = daten }
    }

    public func basisEntfernen(_ adresse: DokumentAdresse) throws {
        mitSchloss { basen[adresse] = nil }
    }

    public func schlangeLesen() throws -> Schlange? {
        try mitSchloss { try schlange.map { try Kodierung.lesen(Schlange.self, aus: $0) } }
    }

    public func schlangeSchreiben(_ neu: Schlange) throws {
        let daten = try Kodierung.schreiben(neu)
        mitSchloss {
            schlange = daten
            schlangeGeschrieben += 1
        }
    }

    public func auftraegeLesen() throws -> [AuftragStand] {
        try mitSchloss { try auftraege.map { try Kodierung.lesen([AuftragStand].self, aus: $0) } ?? [] }
    }

    public func auftraegeSchreiben(_ neu: [AuftragStand]) throws {
        let daten = try Kodierung.schreiben(neu)
        mitSchloss { auftraege = daten }
    }

    public func ereignisseAnhaengen(_ neu: [Ereignis], dreh: Kennung) throws {
        try mitSchloss {
            let daten = try EreignisDatei.anhaengen(neu, letztesByte: ereignisse[dreh]?.last)
            ereignisse[dreh, default: Data()].append(daten)
        }
    }

    public func ereignisseLesen(dreh: Kennung) throws -> [Ereignis] {
        try ereignisDateiLesen(dreh: dreh).ereignisse
    }

    public func ereignisDateiLesen(dreh: Kennung) throws -> EreignisDatei.Gelesen {
        guard let daten = mitSchloss({ ereignisse[dreh] }) else { return EreignisDatei.Gelesen(ereignisse: []) }
        return try EreignisDatei.lesen(daten)
    }

    /// Nur für Tests: hängt rohe Bytes an (z. B. eine halbe Zeile wie nach einem Absturz beim Schreiben).
    public func ereignisseRohAnhaengen(_ daten: Data, dreh: Kennung) {
        mitSchloss { ereignisse[dreh, default: Data()].append(daten) }
    }

    public func drehsMitEreignissen() throws -> [Kennung] {
        mitSchloss { ereignisse.keys.sorted() }
    }

    public func kanalZahlenLesen(kanal: Kennung) throws -> KanalZahlen? {
        try mitSchloss { try kanalZahlen[kanal].map { try Kodierung.lesen(KanalZahlen.self, aus: $0) } }
    }

    public func kanalZahlenSchreiben(_ zahlen: KanalZahlen) throws {
        let daten = try Kodierung.schreiben(zahlen)
        mitSchloss { kanalZahlen[zahlen.kanalId] = daten }
    }

    public func postAblageLesen() throws -> PostAblage {
        try mitSchloss { try postAblage.map { try Kodierung.lesen(PostAblage.self, aus: $0) } ?? PostAblage() }
    }

    public func postAblageSchreiben(_ ablage: PostAblage) throws {
        let daten = try Kodierung.schreiben(ablage)
        mitSchloss { postAblage = daten }
    }
}
