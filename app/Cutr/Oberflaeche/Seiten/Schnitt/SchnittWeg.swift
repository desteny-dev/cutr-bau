import SwiftUI

// Auftrag D11, Wege: Von „Takes“ und „Bitte prüfen“ führt ein Knopf in den Schnitt (zurück geht es mit dem Pfeil oben links).

/// „Im Schnitt ansehen“: der Weg von den Take-Seiten in die Schnitt-Seite; ohne Ziel kein Knopf (kein Knopf ohne Wirkung).
struct SchnittWeg: View {
    let schnitt: (() -> Void)?

    var body: some View {
        if let schnitt {
            Knopf(SchnittText.imSchnitt, symbol: "film", art: .neben, aktion: schnitt)
                .accessibilityIdentifier(Bedienkennung.takes("schnitt"))
        }
    }
}
