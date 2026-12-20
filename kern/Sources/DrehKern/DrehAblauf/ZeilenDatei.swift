import Foundation

/// Auftrag E03: eine Datei mit einer Zeile JSON je Eintrag (Ereignisse, Clips, gehörte Wörter). Jede Zeile endet mit einem
/// Zeilenumbruch, es wird nur angehängt. Die Regeln stehen hier einmal; `EreignisDatei` nutzt sie für Ereignisse.
/// - Anhängen: Endet die Datei nicht mit einem Zeilenumbruch (abgeschnittener Rest nach einem Absturz), kommt zuerst einer;
///   so wird der Rest eine eigene (kaputte) Zeile und der erste neue Eintrag bleibt heil.
/// - Lesen: LF und CRLF gleich; leere Zeilen zählen nicht; eine kaputte Zeile wird übersprungen und gezählt; eine
///   abgeschnittene letzte Zeile wird übersprungen (`abgeschnitten`).
public enum ZeilenDatei {
    public struct Gelesen<Wert> {
        public var werte: [Wert]
        /// Die letzte Zeile war abgeschnitten und wurde übersprungen.
        public var abgeschnitten: Bool
        /// Vollständige Zeilen, die kein gültiger Eintrag sind (übersprungen).
        public var kaputteZeilen: Int

        public init(werte: [Wert], abgeschnitten: Bool, kaputteZeilen: Int) {
            self.werte = werte
            self.abgeschnitten = abgeschnitten
            self.kaputteZeilen = kaputteZeilen
        }

        /// Wie viele Zeilen nicht gelesen werden konnten (kaputt oder abgeschnitten).
        public var uebersprungen: Int { kaputteZeilen + (abgeschnitten ? 1 : 0) }
    }

    /// Eine Zeile (JSON ohne Umbruch, Schlüssel sortiert, dann `\n`).
    public static func zeile<Wert: Encodable>(_ wert: Wert) throws -> Data {
        let kodierer = JSONEncoder()
        kodierer.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var daten = try kodierer.encode(wert)
        daten.append(0x0A)
        return daten
    }

    /// Mehrere Einträge als ganze Datei.
    public static func schreiben<Wert: Encodable>(_ werte: [Wert]) throws -> Data {
        var daten = Data()
        for wert in werte { daten.append(try zeile(wert)) }
        return daten
    }

    /// Was an eine vorhandene Datei angehängt wird. `letztesByte` ist das letzte Byte der Datei (`nil` = leer oder neu).
    public static func anhaengen<Wert: Encodable>(_ werte: [Wert], letztesByte: UInt8?) throws -> Data {
        guard !werte.isEmpty else { return Data() }
        var daten = Data()
        if let letztesByte, letztesByte != 0x0A { daten.append(0x0A) }
        daten.append(try schreiben(werte))
        return daten
    }

    /// Liest eine Datei.
    public static func lesen<Wert: Decodable>(_ typ: Wert.Type, aus daten: Data) -> Gelesen<Wert> {
        let geteilt = Zeilen.teilen(daten: daten)
        var werte: [Wert] = []
        var kaputt = 0
        let dekodierer = JSONDecoder()
        for zeile in geteilt.zeilen {
            if zeile.allSatisfy({ $0 == 0x20 || $0 == 0x09 }) { continue }
            if let wert = try? dekodierer.decode(typ, from: zeile) {
                werte.append(wert)
            } else {
                kaputt += 1
            }
        }
        let abgeschnitten = !geteilt.rest.allSatisfy({ $0 == 0x20 || $0 == 0x09 || $0 == 0x0D })
        return Gelesen(werte: werte, abgeschnitten: abgeschnitten, kaputteZeilen: kaputt)
    }

    /// Hängt Einträge an eine Datei auf dem Gerät an (legt sie an, wenn es sie nicht gibt). Schreibt nur ans Ende: Was schon
    /// in der Datei steht, bleibt, auch wenn die App mitten im Schreiben abbricht.
    public static func anhaengen<Wert: Encodable>(_ werte: [Wert], an datei: URL) throws {
        guard !werte.isEmpty else { return }
        let dateien = FileManager.default
        if !dateien.fileExists(atPath: datei.path) {
            try dateien.createDirectory(at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
            try anhaengen(werte, letztesByte: nil).write(to: datei)
            return
        }
        let griff = try FileHandle(forUpdating: datei)
        defer { try? griff.close() }
        let ende = try griff.seekToEnd()
        var letztes: UInt8?
        if ende > 0 {
            try griff.seek(toOffset: ende - 1)
            letztes = try griff.read(upToCount: 1)?.first
            try griff.seek(toOffset: ende)
        }
        try griff.write(contentsOf: anhaengen(werte, letztesByte: letztes))
    }

    /// Liest eine Datei auf dem Gerät; gibt es sie nicht, ist sie leer.
    public static func lesen<Wert: Decodable>(_ typ: Wert.Type, datei: URL) throws -> Gelesen<Wert> {
        guard FileManager.default.fileExists(atPath: datei.path) else {
            return Gelesen(werte: [], abgeschnitten: false, kaputteZeilen: 0)
        }
        return lesen(typ, aus: try Data(contentsOf: datei))
    }
}
