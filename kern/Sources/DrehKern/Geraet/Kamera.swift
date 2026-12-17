import Foundation

// Auftrag VG1: die Schnittstelle zur Kamera des Geräts (Frontkamera). Der Kern kennt nur diese Schnittstelle;
// die echte Fassung (`EchteKamera`, AVFoundation) steht in der App, die Test-Fassung (`TestKamera`) hier im Kern,
// damit die Dreh-Steuerung (VK2, VG3) auf Linux ohne Gerät geprüft werden kann.
// Das Vorschau-Bild gehört nicht dazu: Es ist eine Ansicht der App.

/// Warum eine Aufnahme von selbst endete.
public enum KameraAbbruch: String, Codable, Hashable, Sendable, CaseIterable {
    /// Ein Anruf (oder etwas Gleiches) hat die Kamera oder das Mikrofon übernommen.
    case anruf
    /// Der freie Speicher ist aufgebraucht.
    case speicherVoll = "speicher_voll"
    /// Das Gerät ist zu heiß, das System nimmt die Kamera weg.
    case hitze
    /// Die App ist in den Hintergrund gegangen.
    case hintergrund
}

/// Was das Gerät vorn wirklich kann und was gewählt ist (Auflösung und Bildrate der Aufnahme).
public struct KameraFormat: Codable, Hashable, Sendable {
    public var breite: Int
    public var hoehe: Int
    /// Bilder je Sekunde (feste Rate, ganze Zahl).
    public var bildrate: Int
    /// Kurzer Name des Codecs, z. B. `hevc`.
    public var codec: String
    /// Ziel erreicht (4K, 25 Bilder/s, HEVC)? Sonst ist es das Beste, was das Gerät vorn kann.
    public var istZiel: Bool

    public init(breite: Int, hoehe: Int, bildrate: Int, codec: String, istZiel: Bool) {
        self.breite = breite
        self.hoehe = hoehe
        self.bildrate = bildrate
        self.codec = codec
        self.istZiel = istZiel
    }

    /// Das Ziel der Aufnahme (BESCHLOSSEN.md, Aufnahme): 4K, 25 Bilder/s, HEVC.
    public static let zielBreite = 3840
    public static let zielHoehe = 2160
    public static let zielBildrate = 25
    public static let zielCodec = "hevc"

    /// Kurz für die Anzeige, z. B. „3840×2160 · 25 Bilder/s · hevc“.
    public var kurz: String {
        "\(breite)×\(hoehe) · \(bildrate) Bilder/s · \(codec)"
    }

    enum CodingKeys: String, CodingKey {
        case breite
        case hoehe
        case bildrate
        case codec
        case istZiel = "ist_ziel"
    }
}

/// Was die Kamera über sich und das Gerät meldet.
public struct KameraZustand: Codable, Hashable, Sendable {
    /// Akku 0–100 %.
    public var akkuProzent: Int
    public var laedt: Bool
    public var speicherFreiBytes: Int
    /// Wie warm das Gerät ist (Stufen wie bei Apple; dieselben wie in der Kopplung).
    public var hitze: Hitze
    /// Bilder, die das Gerät nicht in die Datei schreiben konnte. Die genaue Zahl steht nach `stoppen()` fest.
    public var verloreneBilder: Int
    /// Nimmt die Kamera gerade auf?
    public var nimmtAuf: Bool

    public init(akkuProzent: Int, laedt: Bool, speicherFreiBytes: Int, hitze: Hitze, verloreneBilder: Int, nimmtAuf: Bool) {
        self.akkuProzent = akkuProzent
        self.laedt = laedt
        self.speicherFreiBytes = speicherFreiBytes
        self.hitze = hitze
        self.verloreneBilder = verloreneBilder
        self.nimmtAuf = nimmtAuf
    }

    enum CodingKeys: String, CodingKey {
        case akkuProzent = "akku_prozent"
        case laedt
        case speicherFreiBytes = "speicher_frei_bytes"
        case hitze
        case verloreneBilder = "verlorene_bilder"
        case nimmtAuf = "nimmt_auf"
    }
}

/// Die fertige Aufnahme: was `Kamera.stoppen()` liefert.
public struct KameraClip: Codable, Hashable, Sendable {
    /// Wo die Datei liegt.
    public var datei: URL
    /// Wann das erste Bild aufgenommen wurde (Uhrzeit).
    public var start: Zeitpunkt
    /// Dauer der Aufnahme in ms.
    public var dauerMs: Int
    /// Bilder je Sekunde.
    public var bildrate: Int
    /// Das erste Bild auf der gleichmäßigen Uhr des Geräts in ms (nie die Uhrzeit): damit rechnet die Dreh-Steuerung
    /// (`KameraAblauf`, `erstesBildMs`) die Dreh-Zeit. 0, wenn die Fassung keine solche Uhr hat.
    public var erstesBildMs: Int

    public init(datei: URL, start: Zeitpunkt, dauerMs: Int, bildrate: Int, erstesBildMs: Int = 0) {
        self.datei = datei
        self.start = start
        self.dauerMs = dauerMs
        self.bildrate = bildrate
        self.erstesBildMs = erstesBildMs
    }

    enum CodingKeys: String, CodingKey {
        case datei
        case start
        case dauerMs = "dauer_ms"
        case bildrate
        case erstesBildMs = "erstes_bild_ms"
    }
}

/// Fehler beim Starten oder Stoppen.
public enum KameraFehlerMeldung: Error, Hashable, Sendable {
    /// Es läuft schon eine Aufnahme.
    case laeuftSchon
    /// Es läuft keine Aufnahme.
    case laeuftNicht
    /// Der Dateiname ist leer oder enthält einen Ordner-Teil.
    case dateinameUngueltig
    /// Das Gerät hat die Kamera nicht (oder keine Erlaubnis).
    case keineKamera
    /// Sonstiges, mit einem Satz.
    case sonstiges(String)
}

/// Die Kamera des Geräts. Alle Fassungen (echt, Simulator, Test) halten sich an diese Regeln:
/// - `starten` beginnt eine Aufnahme in eine Datei dieses Namens (im Ordner der Fassung). Läuft schon eine, kommt `laeuftSchon`.
/// - `stoppen` beendet sie und liefert den Clip. Endete die Aufnahme vorher von selbst (`abbrueche`), liefert `stoppen`
///   trotzdem den Clip bis zum Abbruch: Was aufgenommen ist, geht nicht verloren.
/// - `zustand` darf jederzeit gefragt werden, auch ohne Aufnahme.
/// - `abbrueche` meldet jeden Abbruch, der nach dem Aufruf passiert, genau einmal.
public protocol Kamera: Sendable {
    /// Format, das die Aufnahme hat oder haben wird (was das Gerät vorn wirklich kann).
    func format() async -> KameraFormat
    func starten(dateiname: String) async throws
    func stoppen() async throws -> KameraClip
    func zustand() async -> KameraZustand
    func abbrueche() async -> AsyncStream<KameraAbbruch>
}

/// Prüft einen Dateinamen: nicht leer, ohne `/`, `\` und Doppelpunkt, nicht nur Punkte.
public enum KameraDateiname {
    public static func gueltig(_ name: String) -> Bool {
        if name.isEmpty { return false }
        if name.contains("/") || name.contains("\\") || name.contains(":") { return false }
        return !name.allSatisfy { $0 == "." }
    }
}
