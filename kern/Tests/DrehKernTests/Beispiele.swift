import Foundation
@testable import DrehKern

/// Zugriff auf die erfundenen Beispiel-Daten in `beispiele/day13/` (einzige Quelle für App und Server).
enum Beispiele {
    /// kern/Tests/DrehKernTests/Beispiele.swift → Repo → beispiele/day13
    static let ordner: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("beispiele")
        .appendingPathComponent("day13")

    /// Alle Dinge des Daten-Formats = Ordner in `beispiele/day13/`.
    static let dinge = [
        "nutzer", "kanal", "format", "video", "plan", "claude_auftrag",
        "geraet", "dreh", "ereignis", "clip", "transkript",
    ]

    /// Alle JSON-Dateien eines Dings, nach Namen sortiert.
    static func dateien(_ ding: String) throws -> [URL] {
        let verzeichnis = ordner.appendingPathComponent(ding)
        return try FileManager.default
            .contentsOfDirectory(at: verzeichnis, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func daten(_ ding: String, _ name: String) throws -> Data {
        try Data(contentsOf: ordner.appendingPathComponent(ding).appendingPathComponent(name + ".json"))
    }

    static func lesen<T: Decodable>(_ typ: T.Type, _ ding: String, _ name: String) throws -> T {
        try Kodierung.lesen(typ, aus: daten(ding, name))
    }

    static func alle<T: Decodable>(_ typ: T.Type, _ ding: String) throws -> [T] {
        try dateien(ding).map { try Kodierung.lesen(typ, aus: Data(contentsOf: $0)) }
    }

    /// Feste Form eines JSON-Texts (Schlüssel sortiert, ohne Leerraum), damit zwei Texte vergleichbar sind.
    static func kanonisch(_ daten: Data) throws -> Data {
        let objekt = try JSONSerialization.jsonObject(with: daten, options: [.fragmentsAllowed])
        return try JSONSerialization.data(withJSONObject: objekt, options: [.sortedKeys, .fragmentsAllowed])
    }

    /// JSON als Wörterbuch, um einzelne Felder zu ändern.
    static func woerterbuch(_ daten: Data) throws -> [String: Any] {
        (try JSONSerialization.jsonObject(with: daten)) as? [String: Any] ?? [:]
    }

    static func json(_ woerterbuch: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: woerterbuch, options: [.sortedKeys])
    }
}

/// Der Kanal Nathan am Mittwoch, 9.12.2026, so wie in `beispiele/day13/`.
struct Day13 {
    var kanal: Kanal
    var formate: [Format]
    var videos: [String: Video]
    var plaene: [String: Plan]

    static func laden() throws -> Day13 {
        var videos: [String: Video] = [:]
        for datei in try Beispiele.dateien("video") {
            videos[datei.deletingPathExtension().lastPathComponent] =
                try Kodierung.lesen(Video.self, aus: Data(contentsOf: datei))
        }
        var plaene: [String: Plan] = [:]
        for datei in try Beispiele.dateien("plan") {
            plaene[datei.deletingPathExtension().lastPathComponent] =
                try Kodierung.lesen(Plan.self, aus: Data(contentsOf: datei))
        }
        return Day13(
            kanal: try Beispiele.lesen(Kanal.self, "kanal", "nathan"),
            formate: try Beispiele.alle(Format.self, "format"),
            videos: videos,
            plaene: plaene)
    }

    var alleVideos: [Video] { videos.values.sorted { $0.id < $1.id } }

    func video(_ name: String) -> Video { videos[name]! }

    func format(_ kuerzel: String) -> Format { formate.first { $0.kuerzel == kuerzel }! }

    /// Name der Beispiel-Datei eines Videos (für lesbare Vergleiche).
    func name(_ video: Video) -> String {
        videos.first { $0.value.id == video.id }?.key ?? video.id.text
    }

    /// Mittwoch, 9.12.2026, 13:00 in Wien.
    static let jetzt = Zeitpunkt(text: "2026-12-09T12:00:00.000Z")!

    static let wien = TimeZone(identifier: "Europe/Vienna")!
    static let utc = TimeZone(secondsFromGMT: 0)!
}
