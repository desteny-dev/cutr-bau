// Auftrag RG: Start-Schalter für den Rundgang (XCUITest `app/CutrRundgang`, `app/ci.sh rundgang`).
// Die ganze Datei steht in `#if DEBUG`: Im Release-Bau (TestFlight) gibt es weder die Schalter noch den nachgebauten
// Server (`werkzeug/vor_push.mjs` prüft, dass jedes „Rundgang“ in app/Cutr in einem `#if DEBUG` steht, und app/project.yml
// setzt DEBUG nur in der Debug-Konfiguration).
//
//   -rundgang         örtliches Test-Konto am nachgebauten Server (`RundgangNetz` im Kern), sonst alles echter Code
//   -rundgang-frisch  vorher den Speicher der App leeren (Dateien, Einstellungen, Schlüsselbund) – wie neu installiert
//   -rundgang-vorbereitet  der erste Stand bringt einen fertigen Anfang (Kanal, Format, Video mit Plan; Auftrag RG2)
//   -rundgang-zahlen  erfundene Kanal-Zahlen (`BeispielDaten`), damit die Seite Verlauf erreichbar ist: Echte Zahlen holt die App
//                     noch nicht, ohne Zahlen fehlt der Knopf „Verlauf“ (Auftrag UE)
//
// Die Rechte (Fotos) erteilt `app/ci.sh rundgang` mit `xcrun simctl privacy`; Kamera und Mikrofon nimmt der Simulator
// ohnehin nicht (SimulatorKamera, TestZuhoerer in `AufnahmeAusruestung`).
#if DEBUG
import Foundation
import Security
import DrehKern

enum RundgangStart {
    static let schalter = "-rundgang"
    static let frischSchalter = "-rundgang-frisch"
    static let vorbereitetSchalter = "-rundgang-vorbereitet"
    static let zahlenSchalter = "-rundgang-zahlen"
    /// Adresse, die nie ins Netz geht: Der nachgebaute Server antwortet im Arbeitsspeicher.
    static let adresse = URL(string: "https://rundgang.beispiel.test")!
    /// Eigener Eintrag im Schlüsselbund, damit ein echtes Token nie berührt wird.
    static let sitzungDienst = "app.cutr.sitzung.rundgang"

    static var aktiv: Bool {
        let argumente = ProcessInfo.processInfo.arguments
        return argumente.contains(schalter) || argumente.contains(frischSchalter)
    }

    /// Der Zustand für den Rundgang; mit `-rundgang-frisch` vorher alles leeren.
    @MainActor
    static func zustand() -> AppZustand {
        if ProcessInfo.processInfo.arguments.contains(frischSchalter) {
            speicherLeeren()
        }
        NSLog("%@", "CUTR_RUNDGANG an")
        let app = AppZustand.geraet(umgebung: .rundgang)
        if ProcessInfo.processInfo.arguments.contains(zahlenSchalter) {
            app.uebernehmen(uebersicht: BeispielDaten.uebersicht(heute: app.heute))
        }
        return app
    }

    /// Wie neu installiert: Application Support, Documents, Caches, die Einstellungen der App und ihr Schlüsselbund.
    private static func speicherLeeren() {
        let dateien = FileManager.default
        let orte: [FileManager.SearchPathDirectory] = [.applicationSupportDirectory, .documentDirectory, .cachesDirectory]
        for ort in orte {
            guard let ordner = dateien.urls(for: ort, in: .userDomainMask).first,
                  let inhalt = try? dateien.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)
            else { continue }
            for eintrag in inhalt { try? dateien.removeItem(at: eintrag) }
        }
        if let kennung = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: kennung)
        }
        for klasse in [kSecClassGenericPassword, kSecClassInternetPassword, kSecClassKey, kSecClassCertificate] {
            SecItemDelete([kSecClass as String: klasse] as CFDictionary)
        }
        NSLog("%@", "CUTR_RUNDGANG Speicher geleert")
    }
}

extension AnmeldeUmgebung {
    /// Rundgang: feste Adresse, Test-Konto am nachgebauten Server, Daten im echten Speicher der App (überstehen den Neustart).
    static var rundgang: AnmeldeUmgebung {
        AnmeldeUmgebung(
            adresse: { RundgangStart.adresse },
            adresseMerken: { _ in },
            email: { UserDefaults.standard.string(forKey: AnmeldeUmgebung.emailSchluessel) },
            emailMerken: { UserDefaults.standard.set($0, forKey: AnmeldeUmgebung.emailSchluessel) },
            dienstBauen: { _ in try AnmeldeUmgebung.rundgangDienst() },
            hatNetz: { true },
            dienstAbseits: { _ in try AnmeldeUmgebung.rundgangDienst() }
        )
    }

    /// Auftrag WG: wie auf dem iPhone abseits des Haupt-Fadens gebaut (`dienstAbseits`), damit der Rundgang dasselbe misst.
    private static func rundgangDienst() throws -> AbgleichDienst {
        let vorbereiten = ProcessInfo.processInfo.arguments.contains(RundgangStart.vorbereitetSchalter)
        let netz = RundgangNetz(sitzung: Sitzung(dienst: RundgangStart.sitzungDienst), vorbereiten: vorbereiten)
        return try AbgleichDienst(speicher: try DateiSpeicher(), netz: netz)
    }
}
#endif
