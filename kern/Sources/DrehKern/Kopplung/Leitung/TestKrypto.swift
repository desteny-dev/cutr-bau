import Foundation

/// Nachgestellte Krypto für die Tests im Kern: deterministisch, ohne Zufall des Systems.
/// **Keine Sicherheit.** Sie prüft nur, dass das Protokoll richtig verdrahtet ist (richtige Felder, richtige Reihenfolge,
/// Zähler, Strecken, Sperre). Die echte Krypto (CryptoKit) läuft in der App und wird dort getestet (`KopplungProbeTests`).
public final class TestKrypto: KoppelKrypto, @unchecked Sendable {
    private let schloss = NSLock()
    private var zustand: UInt64

    public init(seed: UInt64) {
        zustand = seed &+ 0x9E37_79B9_7F4A_7C15
    }

    private func naechsteZahl() -> UInt64 {
        schloss.lock()
        defer { schloss.unlock() }
        zustand = zustand &+ 0x9E37_79B9_7F4A_7C15
        return Self.mischen(zustand)
    }

    private static func mischen(_ eingabe: UInt64) -> UInt64 {
        var x = eingabe
        x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
        x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
        return x ^ (x >> 31)
    }

    /// Eine feste, aber wild aussehende Folge von `laenge` Bytes aus der Eingabe.
    static func falten(_ eingabe: Data, laenge: Int) -> Data {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for b in eingabe { h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01B3 }
        var ausgabe: [UInt8] = []
        var z = h
        while ausgabe.count < laenge {
            z = z &+ 0x9E37_79B9_7F4A_7C15
            let x = mischen(z)
            for i in 0..<8 { ausgabe.append(UInt8((x >> UInt64(i * 8)) & 0xFF)) }
        }
        return Data(ausgabe.prefix(laenge))
    }

    private static func zaehlerBytes(_ zaehler: UInt64) -> Data {
        var d = Data()
        for i in 0..<8 { d.append(UInt8((zaehler >> UInt64(56 - i * 8)) & 0xFF)) }
        return d
    }

    public func zufall(_ anzahl: Int) -> Data {
        var ausgabe: [UInt8] = []
        while ausgabe.count < anzahl {
            let x = naechsteZahl()
            for i in 0..<8 { ausgabe.append(UInt8((x >> UInt64(i * 8)) & 0xFF)) }
        }
        return Data(ausgabe.prefix(anzahl))
    }

    public func schluesselpaar() -> (privat: Data, oeffentlich: Data) {
        let privat = zufall(32)
        return (privat, privat)
    }

    public func gemeinsam(privat: Data, fremderOeffentlicher: Data) throws -> Data {
        guard privat.count == 32, fremderOeffentlicher.count == 32 else { throw KoppelKryptoFehler.schluesselUngueltig }
        let a = Array(privat)
        let b = Array(fremderOeffentlicher)
        var ergebnis: [UInt8] = []
        for i in 0..<32 { ergebnis.append(a[i] ^ b[i]) }
        return Data(ergebnis)
    }

    public func hmac(schluessel: Data, daten: Data) -> Data {
        Self.falten(Felder.packen([Data("hmac".utf8), schluessel, daten]), laenge: 32)
    }

    public func ableiten(geheim: Data, salz: Data, info: Data, laenge: Int) -> Data {
        Self.falten(Felder.packen([Data("hkdf".utf8), geheim, salz, info]), laenge: laenge)
    }

    public func versiegeln(schluessel: Data, zaehler: UInt64, zusatz: Data, klartext: Data) throws -> Data {
        let z = Self.zaehlerBytes(zaehler)
        let strom = Array(Self.falten(Felder.packen([Data("strom".utf8), schluessel, z]), laenge: klartext.count))
        var chiffre: [UInt8] = []
        for (i, b) in klartext.enumerated() { chiffre.append(b ^ strom[i]) }
        let marke = Self.falten(Felder.packen([Data("marke".utf8), schluessel, z, zusatz, Data(chiffre)]), laenge: 16)
        return Data(chiffre) + marke
    }

    public func oeffnen(schluessel: Data, zaehler: UInt64, zusatz: Data, chiffre: Data) throws -> Data {
        guard chiffre.count >= 16 else { throw KoppelKryptoFehler.oeffnenFehlgeschlagen }
        let bytes = Array(chiffre)
        let inhalt = Data(bytes[0..<(bytes.count - 16)])
        let marke = Data(bytes[(bytes.count - 16)...])
        let z = Self.zaehlerBytes(zaehler)
        let erwartet = Self.falten(Felder.packen([Data("marke".utf8), schluessel, z, zusatz, inhalt]), laenge: 16)
        guard KonstanteZeit.gleich(erwartet, marke) else { throw KoppelKryptoFehler.oeffnenFehlgeschlagen }
        let strom = Array(Self.falten(Felder.packen([Data("strom".utf8), schluessel, z]), laenge: inhalt.count))
        var klar: [UInt8] = []
        for (i, b) in inhalt.enumerated() { klar.append(b ^ strom[i]) }
        return Data(klar)
    }
}
