import SwiftUI
import UIKit
import DrehKern

/// Konto → „Fehlerbericht teilen“: Die Zeile zeigt sofort „Wird vorbereitet …“, dann geht Apples Teilen-Fenster auf.
///
/// Ursache dafür (Rundgang 25.12.): `ShareLink` zeigte nach dem Tipp mehrere Sekunden lang nichts, bis das Fenster kam. Apples Fenster
/// lässt sich nicht beschleunigen; darum zeichnet die App erst die Zeile neu, baut es danach und weiß durch Apples Meldung, wann es
/// offen ist. Das Protokoll hält beide Dauern fest („[teilen] …“).
@MainActor
@Observable
final class FehlerberichtTeilen {
    enum Stand: Equatable {
        case bereit, vorbereiten, gingNicht
    }

    private(set) var stand: Stand = .bereit

    /// Von hier aus geht das Fenster auf (`TeilenHalter`).
    @ObservationIgnored fileprivate weak var halter: UIViewController?
    /// Jeder Tipp ist ein Lauf; ein abgebrochener öffnet nichts mehr.
    @ObservationIgnored private var lauf = 0

    private static let kopieFristMs = 3_000
    private static let fensterFristMs = 15_000

    var unterText: String {
        switch stand {
        case .bereit: "Nur Technik, kein Bild, kein Ton"
        case .vorbereiten: "Wird vorbereitet …"
        case .gingNicht: "Ging nicht. Tippe noch einmal."
        }
    }

    func tippen() {
        guard stand != .vorbereiten else { return }
        stand = .vorbereiten
        lauf += 1
        let dieser = lauf
        let start = GeraetWerte.uhrMs()
        Task {
            let kopie = await Protokoll.geteilt.kopieZumTeilen(hoechstensMs: Self.kopieFristMs)
            Protokoll.schreib("teilen", "Kopie nach \(GeraetWerte.uhrMs() - start) ms " + (kopie == nil ? "nicht da" : "da"))
            // Apples Fenster hält den Haupt-Faden beim Bauen an: Vorher muss die Zeile mit dem Kreisel auf dem Bildschirm sein.
            try? await Task.sleep(for: .milliseconds(80))
            guard dieser == lauf else { return }
            guard let kopie else {
                stand = .gingNicht
                return
            }
            oeffnen(kopie, lauf: dieser, start: start)
        }
    }

    /// Die Seite ist weg: Das Fenster soll nicht über einer anderen aufgehen.
    func abbrechen() {
        lauf += 1
        stand = .bereit
    }

    private func oeffnen(_ datei: URL, lauf dieser: Int, start: Int) {
        guard let halter, halter.viewIfLoaded?.window != nil, halter.presentedViewController == nil else {
            Protokoll.schreib("teilen", "Fenster ging nicht auf: Seite nicht vorn")
            stand = .gingNicht
            return
        }
        let bauStart = GeraetWerte.uhrMs()
        let fenster = UIActivityViewController(activityItems: [datei], applicationActivities: nil)
        fenster.view.accessibilityIdentifier = Bedienkennung.kontoTeilenFenster
        fenster.popoverPresentationController?.sourceView = halter.view
        halter.present(fenster, animated: true) { [weak self] in
            Protokoll.schreib("teilen", "Fenster offen nach \(GeraetWerte.uhrMs() - start) ms")
            guard let self, dieser == self.lauf else { return }
            self.stand = .bereit
        }
        Protokoll.schreib("teilen", "Fenster gebaut in \(GeraetWerte.uhrMs() - bauStart) ms")
        Task {
            try? await Task.sleep(for: .milliseconds(Self.fensterFristMs))
            guard dieser == lauf, stand == .vorbereiten else { return }
            Protokoll.schreib("teilen", "Fenster nach \(Self.fensterFristMs) ms nicht offen")
            stand = .gingNicht
        }
    }
}

/// Unsichtbarer Halter: `UIActivityViewController` braucht einen Ort in der Seite, von dem aus er aufgeht.
struct TeilenHalter: UIViewControllerRepresentable {
    let teilen: FehlerberichtTeilen

    func makeUIViewController(context: Context) -> UIViewController {
        let halter = UIViewController()
        halter.view.backgroundColor = .clear
        halter.view.isUserInteractionEnabled = false
        teilen.halter = halter
        return halter
    }

    func updateUIViewController(_ halter: UIViewController, context: Context) {
        teilen.halter = halter
    }
}
