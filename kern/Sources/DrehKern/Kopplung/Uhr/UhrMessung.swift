import Foundation

// Uhren-Abgleich zwischen Regie und Kamera-Gerät (Auftrag S02).
// Jedes Gerät hat seine eigene Uhr (ganze ms). „Regie-Uhr“ = Uhr der Regie, „Geräte-Uhr“ = Uhr des Kamera-Geräts.
// Versatz = Geräte-Uhr − Regie-Uhr. Ein- und Ausgaben sind ganze ms; innen wird mit Double gerechnet
// und am Ende halb aufwärts gerundet (−2,5 → −2, 2,5 → 3).

/// Eine Frage-Antwort-Messung der Uhren.
///
/// Die Regie schickt ihre Zeit `t0`, das Kamera-Gerät notiert die Ankunft `t1` und den Versand der Antwort `t2`
/// (eigene Uhr), die Regie notiert die Ankunft `t3`.
public struct UhrMessung: Hashable, Sendable {
    /// Regie-Uhr beim Senden der Frage.
    public var t0: Int
    /// Geräte-Uhr bei Ankunft der Frage.
    public var t1: Int
    /// Geräte-Uhr beim Senden der Antwort.
    public var t2: Int
    /// Regie-Uhr bei Ankunft der Antwort.
    public var t3: Int

    public init(t0: Int, t1: Int, t2: Int, t3: Int) {
        self.t0 = t0
        self.t1 = t1
        self.t2 = t2
        self.t3 = t3
    }

    /// Laufzeit hin und zurück ohne die Zeit im Gerät: (t3 − t0) − (t2 − t1).
    public var laufzeitMs: Int { (t3 - t0) - (t2 - t1) }

    /// Größter Betrag einer Uhr-Angabe (2⁴⁵ ms, über 1000 Jahre): Größere kommen nur aus kaputten Antworten.
    public static let hoechstWertMs = 1 << 45
    /// Längste Laufzeit, die zählt (10 s; Fragen verfallen schon nach 2 s).
    public static let hoechstLaufzeitMs = 10_000

    /// Ungültig sind Messungen mit negativer Laufzeit (und solche, bei denen eine Uhr rückwärts lief),
    /// mit einer Uhr-Angabe über `hoechstWertMs` und mit einer Laufzeit über `hoechstLaufzeitMs`.
    /// Die Grenzen werden vor jeder Rechnung geprüft: Eine kaputte Antwort kann nicht überlaufen (FP2 G6).
    public var gueltig: Bool {
        let grenze = UhrMessung.hoechstWertMs
        guard [t0, t1, t2, t3].allSatisfy({ $0 >= -grenze && $0 <= grenze }) else { return false }
        return t3 >= t0 && t2 >= t1 && laufzeitMs >= 0 && laufzeitMs <= UhrMessung.hoechstLaufzeitMs
    }

    /// Versatz = ((t1 − t0) + (t2 − t3)) ÷ 2, halb aufwärts gerundet.
    public var versatzMs: Int { UhrRechnung.halbAuf((t1 - t0) + (t2 - t3), geteiltDurch: 2) }

    /// Genauigkeit = Laufzeit ÷ 2, aufgerundet.
    public var genauigkeitMs: Int { UhrRechnung.aufgerundet(max(laufzeitMs, 0), geteiltDurch: 2) }

    /// Zeitpunkt der Messung auf der Regie-Uhr: Mitte zwischen t0 und t3, halb aufwärts.
    public var zeitMs: Int { UhrRechnung.halbAuf(t0 + t3, geteiltDurch: 2) }
}

/// Ein Stützpunkt: die beste Messung (kleinste Laufzeit) aus 8 aufeinanderfolgenden.
public struct UhrStuetzpunkt: Hashable, Sendable {
    /// Zeitpunkt auf der Regie-Uhr.
    public var zeitMs: Int
    public var versatzMs: Int
    public var genauigkeitMs: Int

    public init(zeitMs: Int, versatzMs: Int, genauigkeitMs: Int) {
        self.zeitMs = zeitMs
        self.versatzMs = versatzMs
        self.genauigkeitMs = genauigkeitMs
    }

    public init(_ messung: UhrMessung) {
        self.init(zeitMs: messung.zeitMs, versatzMs: messung.versatzMs, genauigkeitMs: messung.genauigkeitMs)
    }
}

/// Uhr eines Geräts zu einem Zeitpunkt: Versatz und Genauigkeit (füllt `uhr_versatz_ms` und `uhr_genauigkeit_ms` am Gerät).
public struct UhrStand: Hashable, Sendable {
    public var versatzMs: Int
    public var genauigkeitMs: Int

    public init(versatzMs: Int, genauigkeitMs: Int) {
        self.versatzMs = versatzMs
        self.genauigkeitMs = genauigkeitMs
    }
}

/// Eine Zeit mit ihrer Genauigkeit (ms). Genauigkeit `nil` = nicht gemessen.
public struct ZeitMitGenauigkeit: Hashable, Sendable {
    public var ms: Int
    public var genauigkeitMs: Int?

    public init(ms: Int, genauigkeitMs: Int?) {
        self.ms = ms
        self.genauigkeitMs = genauigkeitMs
    }
}

/// Rundungs-Regeln des Uhren-Abgleichs (eine Stelle).
enum UhrRechnung {
    /// Je angefangene 20 s Abstand zum nächsten Stützpunkt wird die Genauigkeit um 1 ms schlechter.
    static let abstandJeMs = 20_000

    /// Abrunden bei ganzzahliger Teilung (auch für negative Zahlen), Teiler > 0.
    static func abgerundet(_ zaehler: Int, geteiltDurch teiler: Int) -> Int {
        let q = zaehler / teiler
        return (zaehler % teiler != 0 && zaehler < 0) ? q - 1 : q
    }

    /// Aufrunden bei ganzzahliger Teilung, Teiler > 0.
    static func aufgerundet(_ zaehler: Int, geteiltDurch teiler: Int) -> Int {
        -abgerundet(-zaehler, geteiltDurch: teiler)
    }

    /// Ganzzahlig teilen, halb aufwärts gerundet, Teiler > 0.
    static func halbAuf(_ zaehler: Int, geteiltDurch teiler: Int) -> Int {
        abgerundet(2 * zaehler + teiler, geteiltDurch: 2 * teiler)
    }

    /// Double halb aufwärts auf ganze ms.
    static func halbAuf(_ wert: Double) -> Int {
        Int((wert + 0.5).rounded(.down))
    }

    /// Zuschlag für den Abstand zum nächsten Stützpunkt: 1 ms je angefangene 20 s.
    static func abstandZuschlag(_ abstandMs: Int) -> Int {
        aufgerundet(abs(abstandMs), geteiltDurch: abstandJeMs)
    }
}
