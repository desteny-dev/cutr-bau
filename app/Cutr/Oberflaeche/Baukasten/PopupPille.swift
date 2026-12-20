import SwiftUI

// Pop-ups aus Pillen (Auftrag D10, ganze App Punkt 5): Eine Pille, die eine Auswahl öffnet (z. B. der Ort-Filter im Archiv),
// wächst beim Tippen zum Pop-up; der Hintergrund wird unscharf und abgedunkelt (`hinterUeberlagerung`). Die Fläche der Pille und
// die Karte des Pop-ups teilen sich einen `matchedGeometryEffect`: Die Karte beginnt dort, wo die Pille war, und wächst auf ihre
// volle Größe; der Inhalt blendet ein. Schließen geht den Weg zurück in die Pille. Das Pop-up selbst ist dasselbe wie beim ⓘ
// (`.infoFenster(..., raum:, wachsenAus:)`): eine Stelle für Titel, ✕, Tipp daneben und die Abdunklung.
//
// So benutzt man es:
//     @Namespace private var raum
//     PopupPille(offen: $offen, raum: raum, kennung: Bedienkennung.popupPille("archiv_ort"), vorlesen: "Ort wählen") { Text("Alle Orte") }
//     … und an der Seite: .pillenPopup(offen: $offen, titel: "Ort", raum: raum, kennung: Bedienkennung.popupPille("archiv_ort")) { Liste }

/// Die Pille, aus der ein Pop-up wächst: Kapsel auf der ruhigen Füllung, mindestens 44 pt hoch.
struct PopupPille<Inhalt: View>: View {
    @Binding var offen: Bool
    let raum: Namespace.ID
    /// Kennung der Pille; zugleich die Kennung, unter der Pille und Pop-up zusammengehören.
    let kennung: String
    /// Was VoiceOver sagt („Ort wählen, Alle Orte“).
    let vorlesen: String
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        Taste(haptik: .leicht, aktion: {
            Bewegung.mit(.ueberlagerung) { offen = true }
        }) {
            inhalt
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .padding(.horizontal, Abstand.normal)
                .frame(minHeight: Mass.tippMin)
                .background {
                    // Offen gehört die Fläche dem Pop-up: hier nur ein Platzhalter, damit die Reihe nicht springt.
                    if !offen {
                        Capsule()
                            .fill(Farbe.fuellung.wert)
                            .matchedGeometryEffect(id: kennung, in: raum)
                    }
                }
                .contentShape(Capsule())
        }
        .accessibilityLabel(vorlesen)
        .accessibilityAddTraits(offen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(kennung)
    }
}

extension View {
    /// Das Pop-up, das aus einer `PopupPille` wächst (gleicher `raum`, gleiche `kennung`). An die ganze Seite hängen, damit
    /// Unschärfe und Abdunklung die ganze Seite decken.
    func pillenPopup<Inhalt: View>(
        offen: Binding<Bool>, titel: String, raum: Namespace.ID, kennung: String,
        @ViewBuilder inhalt: @escaping () -> Inhalt
    ) -> some View {
        infoFenster(offen: offen, titel: titel, raum: raum, wachsenAus: kennung, inhalt: inhalt)
    }
}
