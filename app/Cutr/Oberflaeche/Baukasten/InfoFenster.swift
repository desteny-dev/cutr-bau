import SwiftUI
import DrehKern

// Erklärungen nicht in die Hauptansicht (Auftrag D9, Grundregel 2): Was ein Zeichen bedeutet (Ring, Punkt, Farbe), steht hinter
// einem kleinen ⓘ-Knopf (`InfoKnopf`). Er öffnet ein Pop-up (`.infoFenster`) mit einer Liste von oben nach unten: Zeichen und
// kurze Bedeutung, in der Reihenfolge des Ablaufs. Die Liste der Stände ist `StandLegende` (Wörter und Reihenfolge aus dem Kern).

/// Der kleine ⓘ-Knopf (Tippfläche 44 × 44). Öffnet und schließt das Pop-up. Mit `raum` wächst das Pop-up aus dem Knopf
/// (D10, wie bei `PopupPille`): Die Fläche des Knopfs und die Karte teilen sich `matchedGeometryEffect`.
struct InfoKnopf: View {
    @Binding var offen: Bool
    /// Was VoiceOver sagt („Was die Zeichen bedeuten“).
    var vorlesetext: String = "Was die Zeichen bedeuten"
    let kennung: String
    /// Namensraum, in dem das Pop-up aus dem Knopf wächst; nil = das Pop-up kommt von unten.
    var raum: Namespace.ID? = nil

    var body: some View {
        Taste(haptik: .leicht, aktion: {
            Bewegung.mit(.ueberlagerung) { offen.toggle() }
        }) {
            Image(systemName: "info.circle")
                .font(Schrift.knopf.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .background {
                    if let raum, !offen {
                        Circle()
                            .fill(Color.clear)
                            .matchedGeometryEffect(id: kennung, in: raum)
                    }
                }
                .contentShape(Circle())
        }
        .accessibilityLabel(vorlesetext)
        .accessibilityIdentifier(kennung)
    }
}

extension View {
    /// Zeigt über dieser Ansicht das Pop-up des ⓘ-Knopfs (Grund unscharf und abgedunkelt; ein Tipp daneben oder auf ✕ schließt).
    /// - Parameters:
    ///   - raum: mit `wachsenAus` zusammen: Das Pop-up wächst aus dem Knopf bzw. der Pille mit dieser Kennung (D10).
    ///   - wachsenAus: die Kennung des Knopfs (`InfoKnopf.kennung`) bzw. der Pille (`PopupPille.kennung`).
    func infoFenster<Inhalt: View>(
        offen: Binding<Bool>, titel: String, raum: Namespace.ID? = nil, wachsenAus: String? = nil,
        @ViewBuilder inhalt: @escaping () -> Inhalt
    ) -> some View {
        modifier(InfoFensterStil(offen: offen, titel: titel, raum: raum, wachsenAus: wachsenAus, inhalt: inhalt))
    }
}

/// Das Pop-up: eine Karte oben auf der Seite, Titel und ✕, darunter die Liste.
struct InfoFensterStil<Inhalt: View>: ViewModifier {
    @Binding var offen: Bool
    let titel: String
    let raum: Namespace.ID?
    let wachsenAus: String?
    let inhalt: () -> Inhalt

    /// Wächst das Pop-up aus einer Pille oder einem Knopf? Dann blendet der Inhalt nur ein, die Karte selbst wächst.
    private var waechst: Bool { raum != nil && wachsenAus != nil }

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
                            .transition(waechst ? Bewegung.einblenden : Bewegung.vonUnten)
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
        .background {
            if let raum, let wachsenAus {
                form.fill(Farbe.karte.wert)
                    .matchedGeometryEffect(id: wachsenAus, in: raum)
            } else {
                form.fill(Farbe.karte.wert)
            }
        }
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
