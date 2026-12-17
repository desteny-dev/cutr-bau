import Foundation
import DrehKern

/// Auftrag 11: der Speicher auf dem iPhone (Fassung von `Speicher` aus dem Kern).
/// Ordner `Application Support/Abgleich/`:
/// - `dokumente/<art>_<kennung>.json`: je Dokument eine Datei (Version und Dokument, wie der Server es bestätigt hat)
/// - `schlange.json`: wartende Schritte, „nicht übernommen“, Zähler
/// - `claude_auftraege.json`: die zuletzt geholten Claude-Aufträge
/// - `ereignisse/<dreh>.jsonl`: Ereignisse je Dreh, eine Zeile je Ereignis, es wird nur angehängt
/// Jede Datei wird ganz neu geschrieben (atomar); bricht die App mitten im Schreiben ab, bleibt die alte Fassung.
final class DateiSpeicher: Speicher, @unchecked Sendable {
    private let ordner: URL
    private let schloss = NSLock()
    private let dateien = FileManager.default

    /// `ordner` nil = `Application Support/Abgleich`.
    init(ordner: URL? = nil) throws {
        let ziel = try ordner ?? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Abgleich", isDirectory: true)
        self.ordner = ziel
        for unter in ["dokumente", "ereignisse"] {
            try FileManager.default.createDirectory(at: ziel.appendingPathComponent(unter, isDirectory: true),
                                                    withIntermediateDirectories: true)
        }
    }

    // MARK: Dokumente

    func basisAlle() throws -> [Basis] {
        try mitSchloss {
            let liste = try dateien.contentsOfDirectory(at: dokumentOrdner, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "json" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            return try liste.map { try Kodierung.lesen(Basis.self, aus: Data(contentsOf: $0)) }
        }
    }

    func basisSchreiben(_ basis: Basis) throws {
        let daten = try Kodierung.schreiben(basis)
        try mitSchloss { try schreiben(daten, nach: datei(basis.adresse)) }
    }

    func basisEntfernen(_ adresse: DokumentAdresse) throws {
        try mitSchloss {
            let ziel = datei(adresse)
            if dateien.fileExists(atPath: ziel.path) { try dateien.removeItem(at: ziel) }
        }
    }

    // MARK: Schlange und Claude-Aufträge

    func schlangeLesen() throws -> Schlange? {
        try mitSchloss {
            guard let daten = try lesenWennDa(schlangeDatei) else { return nil }
            return try Kodierung.lesen(Schlange.self, aus: daten)
        }
    }

    func schlangeSchreiben(_ schlange: Schlange) throws {
        let daten = try Kodierung.schreiben(schlange)
        try mitSchloss { try schreiben(daten, nach: schlangeDatei) }
    }

    func auftraegeLesen() throws -> [AuftragStand] {
        try mitSchloss {
            guard let daten = try lesenWennDa(auftragDatei) else { return [] }
            return try Kodierung.lesen([AuftragStand].self, aus: daten)
        }
    }

    func auftraegeSchreiben(_ auftraege: [AuftragStand]) throws {
        let daten = try Kodierung.schreiben(auftraege)
        try mitSchloss { try schreiben(daten, nach: auftragDatei) }
    }

    // MARK: Ereignisse

    func ereignisseAnhaengen(_ ereignisse: [Ereignis], dreh: Kennung) throws {
        guard !ereignisse.isEmpty else { return }
        let daten = try EreignisDatei.schreiben(ereignisse)
        try mitSchloss {
            let ziel = ereignisDatei(dreh)
            if !dateien.fileExists(atPath: ziel.path) {
                try schreiben(daten, nach: ziel)
                return
            }
            let griff = try FileHandle(forUpdating: ziel)
            defer { try? griff.close() }
            // Brach die App mitten in einer Zeile ab, wird die halbe Zeile erst entfernt (sie zählt beim Lesen ohnehin nicht).
            let ende = try griff.seekToEnd()
            if ende > 0 {
                try griff.seek(toOffset: ende - 1)
                if griff.readData(ofLength: 1) != Data([0x0A]) {
                    let alles = try Data(contentsOf: ziel)
                    let gut = alles.lastIndex(of: 0x0A).map { UInt64($0 - alles.startIndex + 1) } ?? 0
                    try griff.truncate(atOffset: gut)
                }
            }
            try griff.seekToEnd()
            try griff.write(contentsOf: daten)
            try griff.synchronize()
        }
    }

    func ereignisseLesen(dreh: Kennung) throws -> [Ereignis] {
        try mitSchloss {
            guard let daten = try lesenWennDa(ereignisDatei(dreh)) else { return [] }
            // Eine halb geschriebene letzte Zeile (App abgestürzt) wird übersprungen.
            return try EreignisDatei.lesen(daten).ereignisse
        }
    }

    func drehsMitEreignissen() throws -> [Kennung] {
        try mitSchloss {
            try dateien.contentsOfDirectory(at: ereignisOrdner, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "jsonl" }
                .compactMap { Kennung(text: $0.deletingPathExtension().lastPathComponent) }
                .sorted()
        }
    }

    // MARK: intern

    private var dokumentOrdner: URL { ordner.appendingPathComponent("dokumente", isDirectory: true) }
    private var ereignisOrdner: URL { ordner.appendingPathComponent("ereignisse", isDirectory: true) }
    private var schlangeDatei: URL { ordner.appendingPathComponent("schlange.json") }
    private var auftragDatei: URL { ordner.appendingPathComponent("claude_auftraege.json") }

    private func datei(_ adresse: DokumentAdresse) -> URL {
        dokumentOrdner.appendingPathComponent("\(adresse.art.rawValue)_\(adresse.id.text).json")
    }

    private func ereignisDatei(_ dreh: Kennung) -> URL {
        ereignisOrdner.appendingPathComponent("\(dreh.text).jsonl")
    }

    /// Fehlt die Datei: nil. Jeder andere Fehler (z. B. noch gesperrt nach dem Neustart) wird weitergegeben,
    /// damit nie eine leere Fassung über die echte geschrieben wird.
    private func lesenWennDa(_ datei: URL) throws -> Data? {
        guard dateien.fileExists(atPath: datei.path) else { return nil }
        return try Data(contentsOf: datei)
    }

    private func schreiben(_ daten: Data, nach ziel: URL) throws {
        try daten.write(to: ziel, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func mitSchloss<T>(_ arbeit: () throws -> T) rethrows -> T {
        schloss.lock()
        defer { schloss.unlock() }
        return try arbeit()
    }
}
