import SwiftUI
import DrehKern

// Erklärungen nicht in die Hauptansicht (Auftrag D9, Grundregel 2): Was ein Zeichen bedeutet (Ring, Punkt, Farbe), steht hinter
// einem kleinen ⓘ-Knopf (`InfoKnopf`). Er öffnet ein Pop-up (`.infoFenster`) mit einer Liste von oben nach unten: Zeichen und
// kurze Bedeutung, in der Reihenfolge des Ablaufs. Die Liste der Stände ist `StandLegende` (Wörter und Reihenfolge aus dem Kern).

/// Der kleine ⓘ-Knopf (Tippfläche 44 × 44). Öffnet und schließt das Pop-up.
struct InfoKnopf: View {
    @Binding var offen: Bool
    /// Was VoiceOver sagt („Was die Zeichen bedeuten“).
    var vorlesetext: String = "Was die Zeichen bedeuten"
    let kennung: String

    var body: some View {
        Taste(haptik: .leicht, aktion: {
            Bewegung.mit(.ueberlagerung) { offen.toggle() }
        }) {
            Image(systemName: "info.circle")
                .font(Schrift.knopf.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .contentShape(Circle())
        }
        .accessibilityLabel(vorlesetext)
        .accessibilityIdentifier(kennung)
    }
}

extension View {
    /// Zeigt über dieser Ansicht das Pop-up des ⓘ-Knopfs (Grund leicht unscharf; ein Tipp daneben oder auf ✕ schließt).
    func infoFenster<Inhalt: View>(
        offen: Binding<Bool>, titel: String, @ViewBuilder inhalt: @escaping () -> Inhalt
    ) -> some View {
        modifier(InfoFensterStil(offen: offen, titel: titel, inhalt: inhalt))
    }
}

/// Das Pop-up: eine Karte oben auf der Seite, Titel und ✕, darunter die Liste.
struct InfoFensterStil<Inhalt: View>: ViewModifier {
    @Binding var offen: Bool
    let titel: String
    let inhalt: () -> Inhalt

    private var form: RoundedRectangle {
        RoundedRectangle(cornerRadius: Radius.karte, style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .hinterUeberlagerung(offen)
            .overlay(alignment: .top) {
                if offen {
                    ZStack(alignment: .top) {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { schliessen() }
                            .accessibilityHidden(true)
                        fenster
                            .padding(.horizontal, Abstand.seite)
                            .padding(.top, Mass.infoFensterOben)
                            .transition(Bewegung.vonUnten)
                    }
                }
            }
    }

    private var fenster: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            HStack(spacing: Abstand.normal) {
                Text(titel)
                    .font(Schrift.abschnitt.font)
                    .foregroundStyle(Farbe.text.wert)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Abstand.mittel)
                Taste(haptik: .leicht, aktion: schliessen) {
                    Image(systemName: "xmark")
                        .font(Schrift.knopf.font)
                        .foregroundStyle(Farbe.text.wert)
                        .frame(width: Mass.tippMin, height: Mass.tippMin)
                        .contentShape(Circle())
                }
                .accessibilityLabel("Schließen")
                .accessibilityIdentifier(Bedienkennung.infoZu)
            }
            inhalt()
        }
        .padding(.leading, Abstand.rand)
        .padding(.trailing, Abstand.mittel)
        .padding(.vertical, Abstand.normal)
        .background(Farbe.karte.wert, in: form)
        .overlay { form.strokeBorder(Farbe.kartenKante.wert, lineWidth: Mass.haarlinie) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private func schliessen() {
        Bewegung.mit(.ueberlagerung) { offen = false }
    }
}

/// Die Liste der Stände im ⓘ-Pop-up: je Zeile das Zeichen, das Wort und die kurze Bedeutung, in der Reihenfolge des Ablaufs
/// (geplant → in Bearbeitung → fertig → online, Verzug). Reihenfolge, Wörter und Bedeutungen kommen aus dem Kern
/// (`DrehUebersicht.legende`, `DrehZeichen.wort`, `DrehZeichen.bedeutung`).
struct StandLegende: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            ForEach(DrehUebersicht.legende, id: \.self) { zeichen in
                HStack(alignment: .center, spacing: Abstand.normal) {
                    StandPunkt(zeichen: zeichen)
                        .frame(width: Mass.tippMin)
                    VStack(alignment: .leading, spacing: Abstand.winzig) {
                        Text(zeichen.wort)
                            .font(Schrift.zeilenTitel.font)
                            .foregroundStyle(Farbe.text.wert)
                        Text(zeichen.bedeutung)
                            .font(Schrift.nebentext.font)
                            .foregroundStyle(Farbe.nebentext.wert)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.bottom, Abstand.mittel)
    }
}

extension Mass {
    /// Abstand des Pop-ups vom oberen Rand der Seite (unter dem Kopf).
    static let infoFensterOben: CGFloat = 104
}
