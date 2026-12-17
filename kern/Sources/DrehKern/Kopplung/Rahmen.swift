import Foundation

// Nachrichten auf der Leitung als Rahmen (Stufe 1, S01):
//   4 Bytes Länge des Kopfes (ohne Vorzeichen, höchstwertiges Byte zuerst)
//   Kopf als JSON (Nachricht.kopfJSON, enthält `anhang_bytes`, wenn es einen Anhang gibt)
//   Anhang, genau `anhang_bytes` lang.
// Ein Rahmen ist höchstens 4 MB groß (4 + Kopf + Anhang ≤ 4 194 304 Bytes).

/// Schreiben eines Rahmens.
public enum Rahmen {
    /// Größter erlaubter Rahmen: 4 MB = 4 194 304 Bytes, die 4 Längen-Bytes eingeschlossen.
    public static let hoechstBytes = 4 * 1024 * 1024
    static let laengeBytes = 4

    /// Die Nachricht als Rahmen.
    public static func schreiben(_ nachricht: Nachricht) throws -> Data {
        let kopf = try nachricht.kopfJSON()
        let groesse = laengeBytes + kopf.count + nachricht.anhang.count
        guard groesse <= hoechstBytes else { throw NachrichtFehler.rahmenZuGross(groesse) }
        var daten = Data(capacity: groesse)
        let n = UInt32(kopf.count)
        daten.append(contentsOf: [UInt8(n >> 24 & 0xFF), UInt8(n >> 16 & 0xFF), UInt8(n >> 8 & 0xFF), UInt8(n & 0xFF)])
        daten.append(kopf)
        daten.append(nachricht.anhang)
        return daten
    }
}

/// Liest Rahmen aus Bytes, die in beliebigen Stücken ankommen, und liefert ganze Nachrichten.
///
/// - Unbekannte Art: wird übersprungen (samt Anhang), die Art steht in `uebersprungen`.
/// - Bekannte Art mit falschen Daten: der Rahmen wird verworfen, `naechste()` meldet `datenKaputt`; danach geht es weiter.
/// - Anderes `v`, unlesbarer Kopf, Rahmen über 4 MB: der Leser bleibt stehen und meldet diesen Fehler bei jedem
///   weiteren Aufruf (der Strom ist nicht mehr sicher in Rahmen zu teilen; die Kopplung wird neu aufgebaut).
public struct NachrichtenLeser: Sendable {
    private var puffer: [UInt8] = []
    private var lesestelle = 0
    /// Gelesener Kopf, dessen Anhang noch nicht ganz da ist.
    private var offen: (kopf: Data, probe: KopfProbe, anhangBytes: Int)?
    /// Gesetzt, sobald der Strom kaputt ist.
    public private(set) var fehler: NachrichtFehler?
    /// Arten, die übersprungen wurden (in der Reihenfolge des Eintreffens).
    public private(set) var uebersprungen: [String] = []
    /// Arten der Nachrichten mit kaputten Daten, die `lesen` weggelassen hat (in der Reihenfolge des Eintreffens).
    public private(set) var kaputt: [String] = []

    public init() {}

    /// Bytes, die angekommen, aber noch keine ganze Nachricht sind.
    public var wartendeBytes: Int { puffer.count - lesestelle }

    /// Neue Bytes von der Leitung anhängen.
    public mutating func dazu(_ daten: Data) {
        puffer.append(contentsOf: daten)
    }

    /// Die nächste ganze Nachricht oder nil, wenn noch Bytes fehlen.
    public mutating func naechste() throws -> Nachricht? {
        while true {
            if let f = fehler { throw f }
            if offen == nil {
                guard wartendeBytes >= Rahmen.laengeBytes else { return nil }
                var laenge = 0
                for i in 0..<Rahmen.laengeBytes { laenge = laenge << 8 | Int(puffer[lesestelle + i]) }
                guard Rahmen.laengeBytes + laenge <= Rahmen.hoechstBytes else {
                    return try stehenBleiben(.rahmenZuGross(Rahmen.laengeBytes + laenge))
                }
                guard wartendeBytes >= Rahmen.laengeBytes + laenge else { return nil }
                let anfang = lesestelle + Rahmen.laengeBytes
                let kopf = Data(puffer[anfang..<(anfang + laenge)])
                guard let probe = try? JSONDecoder().decode(KopfProbe.self, from: kopf) else {
                    return try stehenBleiben(.kopfKaputt)
                }
                guard probe.v == Nachricht.version else { return try stehenBleiben(.versionPasstNicht(probe.v)) }
                let anhangBytes = probe.anhangBytes ?? 0
                guard anhangBytes >= 0 else { return try stehenBleiben(.kopfKaputt) }
                let groesse = Rahmen.laengeBytes + laenge + anhangBytes
                guard groesse <= Rahmen.hoechstBytes else { return try stehenBleiben(.rahmenZuGross(groesse)) }
                lesestelle = anfang + laenge
                offen = (kopf, probe, anhangBytes)
            }
            guard let o = offen, wartendeBytes >= o.anhangBytes else { return nil }
            let anhang = Data(puffer[lesestelle..<(lesestelle + o.anhangBytes)])
            lesestelle += o.anhangBytes
            offen = nil
            aufraeumen()
            guard NachrichtArt(rawValue: o.probe.art) != nil else {
                uebersprungen.append(o.probe.art)
                continue
            }
            var nachricht: Nachricht
            do {
                nachricht = try JSONDecoder().decode(Nachricht.self, from: o.kopf)
            } catch {
                throw NachrichtFehler.datenKaputt(o.probe.art)
            }
            nachricht.anhang = anhang
            return nachricht
        }
    }

    /// Bytes anhängen und alle ganzen Nachrichten holen. Eine Nachricht mit kaputten Daten hält die übrigen nicht auf:
    /// Sie fällt weg, ihre Art kommt nach `kaputt` (FP2 M10). Fehler, die die Leitung stehen lassen, werden geworfen.
    public mutating func lesen(_ daten: Data) throws -> [Nachricht] {
        dazu(daten)
        var ergebnis: [Nachricht] = []
        while true {
            do {
                guard let n = try naechste() else { break }
                ergebnis.append(n)
            } catch NachrichtFehler.datenKaputt(let art) {
                kaputt.append(art)
            }
        }
        return ergebnis
    }

    private mutating func stehenBleiben(_ f: NachrichtFehler) throws -> Nachricht? {
        fehler = f
        puffer = []
        lesestelle = 0
        offen = nil
        throw f
    }

    /// Gelesene Bytes vorne abschneiden, wenn sie mehr als die Hälfte des Puffers sind.
    private mutating func aufraeumen() {
        if lesestelle == puffer.count {
            puffer.removeAll(keepingCapacity: true)
            lesestelle = 0
        } else if lesestelle > 65_536, lesestelle * 2 > puffer.count {
            puffer.removeFirst(lesestelle)
            lesestelle = 0
        }
    }
}
