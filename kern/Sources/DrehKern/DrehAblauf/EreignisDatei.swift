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

    /// Eine Zeile zum Anhängen (JSON ohne Umbruch, Schlüssel sortiert, dann Zeilenumbruch; `ZeilenDatei`).
    public static func zeile(_ ereignis: Ereignis) throws -> Data {
        try ZeilenDatei.zeile(ereignis)
    }

    /// Mehrere Ereignisse als ganze Datei.
    public static func schreiben(_ ereignisse: [Ereignis]) throws -> Data {
        try ZeilenDatei.schreiben(ereignisse)
    }

    /// Was an eine vorhandene Datei angehängt wird. `letztesByte` ist das letzte Byte der Datei (`nil` = leer oder neu).
    /// Endet die Datei nicht mit einem Zeilenumbruch (abgeschnittener Rest), kommt zuerst ein Zeilenumbruch: so wird der
    /// Rest eine eigene (kaputte) Zeile und das erste neue Ereignis bleibt heil.
    public static func anhaengen(_ ereignisse: [Ereignis], letztesByte: UInt8?) throws -> Data {
        try ZeilenDatei.anhaengen(ereignisse, letztesByte: letztesByte)
    }

    /// Liest eine Datei. Leere Zeilen zählen nicht; eine kaputte Zeile wird übersprungen und gezählt;
    /// eine abgeschnittene letzte Zeile wird übersprungen (`abgeschnitten`).
    public static func lesen(_ daten: Data) throws -> Gelesen {
        let gelesen = ZeilenDatei.lesen(Ereignis.self, aus: daten)
        return Gelesen(ereignisse: gelesen.werte, abgeschnitten: gelesen.abgeschnitten, kaputteZeilen: gelesen.kaputteZeilen)
    }
}
