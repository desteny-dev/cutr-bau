import Foundation
@testable import DrehKern

/// Zugriff auf die erfundene Beispiel-Sammlung `beispiele/material/` (erzeugt von `werkzeug/material_erzeugen.mjs`).
enum MaterialBeispiele {
    static let ordner: URL = Beispiele.ordner.deletingLastPathComponent().appendingPathComponent("material")

    /// Die Dinge = Ordner in `beispiele/material/`.
    static let dinge = ["material", "material_ordner", "dreh", "clip", "geraet"]

    static func dateien(_ ding: String) throws -> [URL] {
        try FileManager.default
            .contentsOfDirectory(at: ordner.appendingPathComponent(ding), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func alle<T: Decodable>(_ typ: T.Type, _ ding: String) throws -> [T] {
        try dateien(ding).map { try Kodierung.lesen(typ, aus: Data(contentsOf: $0)) }
    }

    static func material() throws -> [Material] { try alle(Material.self, "material") }
    static func ordnerListe() throws -> [MaterialOrdner] { try alle(MaterialOrdner.self, "material_ordner") }

    /// „Dieses iPhone“ (aus beispiele/day13) und das zweite iPhone der Sammlung.
    static func geraete() throws -> [Geraet] {
        try Beispiele.alle(Geraet.self, "geraet") + alle(Geraet.self, "geraet")
    }

    static func hier() throws -> Kennung { try Beispiele.lesen(Geraet.self, "geraet", "iphone").id }

    static func eintrag(_ name: String) throws -> Material {
        guard let m = try material().first(where: { $0.name == name }) else {
            throw BeispielFehler.fehlt(name)
        }
        return m
    }

    enum BeispielFehler: Error { case fehlt(String) }
}

/// Kleine, gültige Einträge zum Abwandeln. Alles erfunden.
enum MaterialProbe {
    static let kanal = Kennung()
    static let geraet = Kennung()

    static func sound(_ name: String = "Funkenflug", ms: Int = 1200, art: SoundArt? = .effekt, tags: [String] = [],
                      ki: [String] = [], ordner: Kennung? = nil, am: Int = 0) -> Material {
        Material(kanalId: kanal, bereich: .sounds, ordnerId: ordner, name: name, dateiname: "probe.wav", soundArt: art,
                 dauerMs: ms, groesseBytes: 1000, tags: tags, tagsKi: ki, liegtAuf: [.geraet(geraet)],
                 wellenform: Array(repeating: 50, count: 60), angelegtAm: Zeitpunkt(millisekunden: am))
    }

    static func bild(_ name: String = "Messer", breite: Int = 3024, hoehe: Int = 4032) -> Material {
        Material(kanalId: kanal, bereich: .bilder, name: name, dateiname: "probe.jpg", breite: breite, hoehe: hoehe,
                 groesseBytes: 1000, liegtAuf: [.pc], angelegtAm: Zeitpunkt(millisekunden: 0))
    }

    static func video(_ bereich: MaterialBereich = .bRoll, _ name: String = "Funken", ms: Int? = 6000,
                      breite: Int = 2160, hoehe: Int = 3840) -> Material {
        Material(kanalId: kanal, bereich: bereich, name: name, dateiname: "probe.mov", dauerMs: ms, breite: breite,
                 hoehe: hoehe, groesseBytes: 1000, liegtAuf: [.geraet(geraet)], angelegtAm: Zeitpunkt(millisekunden: 0))
    }
}
