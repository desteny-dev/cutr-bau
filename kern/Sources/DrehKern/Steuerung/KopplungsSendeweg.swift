import Foundation

// Auftrag VK3: Der Sendeweg der beiden Kopplungs-Steuerungen. Er schickt Nachrichten der Reihe nach über die Leitung.
// Ein Fehler beim Senden (Abriss, Strecke zu) ist hier kein Fehler: Die Abläufe senden alles, was nicht quittiert wird,
// von selbst noch einmal (Befehle der Regie, Ausgang der Kamera, `zustand` alle 2 s).

actor Sendeweg {
    private let leitung: any Leitung
    private var warteschlange: [(ziel: Gegenstelle, nachricht: Nachricht)] = []
    private var sendet = false

    init(leitung: any Leitung) {
        self.leitung = leitung
    }

    /// Hängt die Nachricht hinten an. Wer zuerst kommt, leert die Warteschlange; wer danach kommt, kehrt sofort zurück.
    func senden(_ nachricht: Nachricht, an ziel: Gegenstelle) async {
        warteschlange.append((ziel: ziel, nachricht: nachricht))
        guard !sendet else { return }
        sendet = true
        while !warteschlange.isEmpty {
            let naechste = warteschlange.removeFirst()
            try? await leitung.senden(naechste.nachricht, an: naechste.ziel, strecke: .befehle)
        }
        sendet = false
    }

    /// Nichts mehr zu senden (für Tests, die auf Ruhe warten).
    func ruhig() -> Bool {
        !sendet && warteschlange.isEmpty
    }
}
