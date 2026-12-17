import Foundation

/// Die Ereignis-Datei eines Drehs: eine Zeile JSON je Ereignis, jede Zeile endet mit einem Zeilenumbruch.
/// Es wird nur angehängt. Eine Zeile ohne Zeilenumbruch am Ende ist abgeschnitten (Absturz beim Schreiben).
/// FKA (M6): Vor dem Anhängen wird ein abgeschnittener Rest mit einem Zeilenumbruch abgetrennt (nicht gelöscht);
/// beim Lesen wird eine kaputte Zeile übersprungen und gezählt, die heilen Zeilen davor und danach zählen.
public enum EreignisDatei {
    public enum Fehler: Error, Hashable, Sendable {
        /// Eine vollständige Zeile ist kein gültiges Ereignis (Zeilennummer ab 1). Wird seit FKA nicht mehr geworfen.
        case zeileUngueltig(Int)
    }

    public struct Gelesen: Hashable, Sendable {
        public var ereignisse: [Ereignis]
        /// Die letzte Zeile war abgeschnitten und wurde übersprungen.
        public var abgeschnitten: Bool
        /// Vollständige Zeilen, die kein gültiges Ereignis sind (übersprungen).
        public var kaputteZeilen: Int

        public init(ereignisse: [Ereignis], abgeschnitten: Bool = false, kaputteZeilen: Int = 0) {
            self.ereignisse = ereignisse
            self.abgeschnitten = abgeschnitten
            self.kaputteZeilen = kaputteZeilen
        }

        /// Wie viele Zeilen nicht gelesen werden konnten (kaputt oder abgeschnitten). Bleibt gleich, wenn ein
        /// abgeschnittener Rest beim nächsten Anhängen abgetrennt wird (dann ist er eine kaputte Zeile).
        public var uebersprungen: Int { kaputteZeilen + (abgeschnitten ? 1 : 0) }
    }

    /// Eine Zeile zum Anhängen (JSON ohne Umbruch, Schlüssel sortiert, dann `\n`).
    public static func zeile(_ ereignis: Ereignis) throws -> Data {
        let kodierer = JSONEncoder()
        kodierer.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var daten = try kodierer.encode(ereignis)
        daten.append(0x0A)
        return daten
    }

    /// Mehrere Ereignisse als ganze Datei.
    public static func schreiben(_ ereignisse: [Ereignis]) throws -> Data {
        var daten = Data()
        for e in ereignisse { daten.append(try zeile(e)) }
        return daten
    }

    /// Was an eine vorhandene Datei angehängt wird. `letztesByte` ist das letzte Byte der Datei (`nil` = leer oder neu).
    /// Endet die Datei nicht mit einem Zeilenumbruch (abgeschnittener Rest), kommt zuerst ein Zeilenumbruch: so wird der
    /// Rest eine eigene (kaputte) Zeile und das erste neue Ereignis bleibt heil.
    public static func anhaengen(_ ereignisse: [Ereignis], letztesByte: UInt8?) throws -> Data {
        guard !ereignisse.isEmpty else { return Data() }
        var daten = Data()
        if let letztesByte, letztesByte != 0x0A { daten.append(0x0A) }
        daten.append(try schreiben(ereignisse))
        return daten
    }

    /// Liest eine Datei. Leere Zeilen zählen nicht; eine kaputte Zeile wird übersprungen und gezählt;
    /// eine abgeschnittene letzte Zeile wird übersprungen (`abgeschnitten`).
    public static func lesen(_ daten: Data) throws -> Gelesen {
        // Zeilen teilen: LF und CRLF gleich (`Zeilen`, D8F).
        let geteilt = Zeilen.teilen(daten: daten)
        var ereignisse: [Ereignis] = []
        var kaputt = 0
        let dekodierer = JSONDecoder()
        for zeile in geteilt.zeilen {
            if zeile.allSatisfy({ $0 == 0x20 || $0 == 0x09 }) { continue }
            if let ereignis = try? dekodierer.decode(Ereignis.self, from: zeile) {
                ereignisse.append(ereignis)
            } else {
                kaputt += 1
            }
        }
        let abgeschnitten = !geteilt.rest.allSatisfy({ $0 == 0x20 || $0 == 0x09 || $0 == 0x0D })
        return Gelesen(ereignisse: ereignisse, abgeschnitten: abgeschnitten, kaputteZeilen: kaputt)
    }
}
