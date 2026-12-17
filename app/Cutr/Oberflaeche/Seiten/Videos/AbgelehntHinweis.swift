import SwiftUI

/// Der Satz zu einem Schritt, den der Server nicht übernommen hat (z. B. „Der Titel darf nicht leer sein.“), mit „Gelesen“.
/// Steht oben auf Dashboard und Videos, bis man ihn gelesen hat. Den Satz liefert der Server; was kein zeigbarer Satz ist,
/// kommt gar nicht erst hierher (`AnlegeSaetze.satz`). Ohne abgelehnten Schritt steht hier nichts.
struct AbgelehntHinweis: View {
    @Environment(AppZustand.self) private var zustand

    var body: some View {
        if !zustand.daten.abgelehnt.isEmpty {
            Karte {
                KartenBlock {
                    ForEach(zustand.daten.abgelehnt, id: \.self) { satz in
                        WarnZeile(satz)
                    }
                    TextVerweis("Gelesen", kennung: Bedienkennung.abgelehntGelesen) {
                        Task { await zustand.abgelehntGelesen() }
                    }
                    .padding(.leading, -Abstand.normal)
                }
            }
        }
    }
}
