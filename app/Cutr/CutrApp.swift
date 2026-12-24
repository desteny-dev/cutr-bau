import SwiftUI
import Foundation
import DrehKern // Kern-Paket ist eingebunden (Auftrag 01, Punkt 7)

/// Einstieg der App. Beim Start steht im Log genau eine Zeile `CUTR_START ok <version>`;
/// der Bau-Ablauf (app/ci.sh start) wartet auf sie.
@main
struct CutrApp: App {
    /// Gewählter Kanal und Daten. Bis der Abgleich (Auftrag 11) angeschlossen ist, leer.
    @State private var zustand = CutrApp.startZustand()

    init() {
        NSLog("%@", "CUTR_START ok \(AppVersion.text)")
        Protokoll.geteilt.beginnen()
    }

    var body: some Scene {
        WindowGroup {
            if ProbeEinstieg.zeigen() {
                ProbeWurzel()
            } else {
                Geruest()
                    .environment(zustand)
            }
        }
    }

    /// Mit dem Start-Argument `-beispiel` (Vorführung, `app/ci.sh video`) zeigt die App die erfundenen Beispiel-Daten.
    /// Im Debug-Bau startet `-rundgang` den Rundgang (`Module/Rundgang/RundgangStart.swift`); im Release-Bau fehlt der Zweig.
    @MainActor
    private static func startZustand() -> AppZustand {
        #if DEBUG
        if RundgangStart.aktiv {
            return RundgangStart.zustand()
        }
        #endif
        if ProcessInfo.processInfo.arguments.contains("-beispiel") {
            return AppZustand.beispiel()
        }
        return AppZustand.geraet()
    }
}

/// Versions-Nummer aus dem Bau (MARKETING_VERSION und Build-Nummer aus app/project.yml bzw. TestFlight).
enum AppVersion {
    static var text: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let bau = info["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(bau))"
    }
}
