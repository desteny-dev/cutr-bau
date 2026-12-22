import Foundation
import UIKit
import DrehKern

/// Was das Gerät über sich sagt (Auftrag VG1): Akku, freier Speicher, Hitze, Modell, Uhr.
/// Die Stufen der Hitze sind die des Kerns (`Hitze`); die Zuordnung der Apple-Stufen steht nur hier.
enum GeraetWerte {

    /// Apple-Stufe → Stufe im Kern: nominal → normal, fair → warm, serious und critical → heiss.
    static func hitze(_ stufe: ProcessInfo.ThermalState) -> Hitze {
        switch stufe {
        case .nominal: return .normal
        case .fair: return .warm
        case .serious, .critical: return .heiss
        @unknown default: return .heiss
        }
    }

    static func hitzeJetzt() -> Hitze {
        hitze(ProcessInfo.processInfo.thermalState)
    }

    /// Freier Platz für Aufnahmen in Bytes (0, wenn das Gerät ihn nicht sagt).
    static func speicherFreiBytes() -> Int {
        let ort = URL(fileURLWithPath: NSHomeDirectory())
        guard let werte = try? ort.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let frei = werte.volumeAvailableCapacityForImportantUsage else { return 0 }
        return Int(frei)
    }

    /// G1 (A1): Der freie Platz, wie er zuletzt gemessen wurde (0 vor der ersten Messung). Liegt die Messung über 5 s
    /// zurück, wird abseits des Haupt-Fadens neu gemessen; der Aufrufer wartet nie auf das Dateisystem.
    static func speicherFreiGemerkt() -> Int {
        SpeicherMerker.geteilt.wert()
    }

    /// Akku in Prozent (0, wenn das Gerät ihn nicht sagt, z. B. im Simulator) und ob es lädt.
    @MainActor
    static func akku() -> (prozent: Int, laedt: Bool) {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let stand = UIDevice.current.batteryLevel
        let prozent = stand < 0 ? 0 : Int((stand * 100).rounded())
        let zustand = UIDevice.current.batteryState
        return (prozent, zustand == .charging || zustand == .full)
    }

    /// Modell wie `iPhone17,1` (im Simulator das nachgebildete Modell).
    static func modell() -> String {
        if let simuliert = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return simuliert
        }
        var info = utsname()
        uname(&info)
        return withUnsafePointer(to: &info.machine) { zeiger in
            zeiger.withMemoryRebound(to: CChar.self, capacity: Int(_SYS_NAMELEN)) { String(cString: $0) }
        }
    }

    /// Betriebssystem mit Version, z. B. `iOS 26.1`.
    @MainActor
    static func system() -> String {
        "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
    }

    /// Gleichmäßige Uhr in ms (läuft nie zurück, hängt nicht von der Uhrzeit ab). Dieselbe Uhr wie `TestKamera.echteUhr`.
    static let uhrMs: @Sendable () -> Int = TestKamera.echteUhr
}

/// Merkt den freien Platz (G1). Gesperrt mit einem NSLock, weil Haupt-Faden und Kamera-Warteschlange lesen.
final class SpeicherMerker: @unchecked Sendable {
    static let geteilt = SpeicherMerker()
    /// So lange gilt eine Messung (ms).
    static let gueltigMs = 5000

    private let sperre = NSLock()
    private var frei = 0
    private var gemessenUm: Int?
    private var misstGerade = false

    func wert() -> Int {
        let jetzt = GeraetWerte.uhrMs()
        sperre.lock()
        let alt = gemessenUm.map { jetzt - $0 >= Self.gueltigMs } ?? true
        let starten = alt && !misstGerade
        if starten { misstGerade = true }
        let ergebnis = frei
        sperre.unlock()
        if starten {
            Task.detached(priority: .utility) { [self] in
                let neu = GeraetWerte.speicherFreiBytes()
                // In async-Kontexten nur withLock (lock/unlock sind dort gesperrt, Mac-Bau 50639301519).
                sperre.withLock {
                    frei = neu
                    gemessenUm = GeraetWerte.uhrMs()
                    misstGerade = false
                }
            }
        }
        return ergebnis
    }
}
