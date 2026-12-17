import Foundation
import DrehKern

/// Wie man zur Probe-Seite kommt, ohne neu zu bauen (Auftrag VG1): der Schalter „Probe-Seite zeigen“ in den iOS-Einstellungen
/// unter „Cutr“ (`Settings.bundle`) oder das Start-Argument `-probe`.
enum ProbeEinstieg {
    /// Schlüssel des Schalters in `Settings.bundle/Root.plist`.
    static let schluessel = "probe_zeigen"
    static let argument = "-probe"

    static func zeigen(argumente: [String] = ProcessInfo.processInfo.arguments, einstellungen: UserDefaults = .standard) -> Bool {
        argumente.contains(argument) || einstellungen.bool(forKey: schluessel)
    }
}
