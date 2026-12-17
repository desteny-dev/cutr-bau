import SwiftUI
import DrehKern

/// Ein Kanal in der Auswahl der Pille (nur Kennung und Name; alles andere weiß die Pille nicht).
struct KanalEintrag: Identifiable, Hashable, Sendable {
    let id: Kennung
    let name: String
}

/// Kopf der Tab-Seiten (Version 3): oben schwebt links die Kanal-Pille, rechts der Konto-Knopf. Keine Seitentitel.
/// Die Pille zeigt nur den Namen des Kanals. Antippen öffnet sie an Ort und Stelle zur Auswahl: die anderen Kanäle,
/// darunter „Kanal hinzufügen“. Hinter dem Kopf liegt der weiche Rand (Unschärfe und Ausblenden), damit der Inhalt,
/// der darunter durchläuft, die Pille nicht stört.
struct KopfLeiste: View {
    /// Name des gewählten Kanals; nil, solange es keinen Kanal gibt (dann steht „Kanal“ da).
    let kanalName: String?
    /// Alle anderen Kanäle (der gewählte steht in der Pille).
    let andere: [KanalEintrag]
    let kontoBuchstabe: String
    @Binding var offen: Bool
    let waehle: (Kennung) -> Void
    let hinzufuegen: () -> Void
    let kontoOeffnen: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Abstand.normal) {
            KanalPille(
                kanalName: kanalName, andere: andere, offen: $offen,
                waehle: waehle, hinzufuegen: hinzufuegen)
            Spacer(minLength: Abstand.normal)
            KontoKnopf(buchstabe: kontoBuchstabe, aktion: kontoOeffnen)
        }
        .padding(.horizontal, Abstand.seite)
        // Die Pille sitzt oben fest: Ihre obere linke Ecke bleibt, wo sie ist, wenn die Liste aufgeht, und die Liste wächst
        // nach unten aus ihr heraus (Bau 11: In der Mitte ausgerichtet, rutschte die offene Pille nach oben).
        .padding(.top, (Mass.kopfPlatz - Mass.tippMin) / 2)
        // Der Kopf braucht immer gleich viel Platz; die offene Pille ragt darüber hinaus.
        .frame(maxWidth: .infinity, minHeight: Mass.kopfPlatz, maxHeight: Mass.kopfPlatz, alignment: .top)
        .zIndex(1)
        .dynamicTypeSize(...Werte.groessteSchriftLeiste)
        .background(alignment: .top) {
            WeicherRand(seite: .oben)
        }
    }
}

/// Kanal-Pille: Kapsel mit dem Namen und ⌄. Offen: eine Karte mit denselben Ecken, darin der Name oben (⌃),
/// die anderen Kanäle und „Kanal hinzufügen“. Antippen eines Kanals wählt ihn und schließt.
struct KanalPille: View {
    let kanalName: String?
    let andere: [KanalEintrag]
    @Binding var offen: Bool
    let waehle: (Kennung) -> Void
    let hinzufuegen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            kopfZeile
            if offen {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(andere) { kanal in
                        auswahlZeile(kanal)
                    }
                    hinzufuegenZeile
                }
                .transition(Bewegung.einblenden)
            }
        }
        .frame(minWidth: offen ? Mass.pilleOffenBreite : 0, alignment: .leading)
        .fixedSize()
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Radius.pille))
        .accessibilityElement(children: .contain)
    }

    private var kopfZeile: some View {
        Taste(haptik: .leicht, stil: .zeile, aktion: {
            Bewegung.mit(.aufklappen) { offen.toggle() }
        }) {
            HStack(spacing: Abstand.mittel) {
                HoechstBreite(breite: Mass.kanalNameBreite) {
                    Text(kanalName ?? "Kanal")
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                }
                Spacer(minLength: Abstand.klein)
                Image(systemName: "chevron.down")
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .rotationEffect(.degrees(offen ? Bewegung.pfeilDrehung : 0))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Abstand.rand)
            .frame(minHeight: Mass.tippMin)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: kanalName.map { "Kanal \($0)" } ?? "Kanal"))
        .accessibilityHint(offen ? "Auswahl schließen" : "Kanal wechseln")
        .accessibilityIdentifier(Bedienkennung.kanalWahl)
    }

    private func auswahlZeile(_ kanal: KanalEintrag) -> some View {
        Taste(haptik: .auswahl, stil: .zeile, aktion: {
            waehle(kanal.id)
        }) {
            HStack {
                Text(kanal.name)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                Spacer(minLength: Abstand.mittel)
            }
            .padding(.horizontal, Abstand.rand)
            .frame(minHeight: Mass.tippMin)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(Bedienkennung.kanal(kennung: kanal.id.text))
    }

    private var hinzufuegenZeile: some View {
        Taste(haptik: .leicht, stil: .zeile, aktion: hinzufuegen) {
            HStack(spacing: Abstand.mittel) {
                Image(systemName: "plus")
                    .accessibilityHidden(true)
                Text("Kanal hinzufügen")
                Spacer(minLength: Abstand.mittel)
            }
            .font(Schrift.zeilenTitel.font)
            .foregroundStyle(Farbe.akzent.wert)
            .padding(.horizontal, Abstand.rand)
            .frame(minHeight: Mass.tippMin)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(Bedienkennung.kanalHinzufuegen)
    }
}

/// Gibt seinem Inhalt höchstens `breite` Punkte: Ein kurzer Text bleibt so breit, wie er ist, ein langer wird abgeschnitten.
/// (Ein `frame(maxWidth:)` reicht dafür nicht: Unter `fixedSize` bekäme der Text trotzdem seine volle Breite.)
private struct HoechstBreite: Layout {
    let breite: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let teil = subviews.first else { return .zero }
        let vorschlag = ProposedViewSize(width: min(proposal.width ?? breite, breite), height: proposal.height)
        return teil.sizeThatFits(vorschlag)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let teil = subviews.first else { return }
        teil.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

/// Konto: Kreis mit dem ersten Buchstaben des Kontos. Öffnet die Seite „Konto“.
struct KontoKnopf: View {
    let buchstabe: String
    let aktion: () -> Void

    var body: some View {
        Taste(haptik: .leicht, aktion: aktion) {
            Text(buchstabe)
                .font(Schrift.zeilenTitel.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(Circle())
        }
        .dynamicTypeSize(...Werte.groessteSchriftLeiste)
        .accessibilityLabel("Konto")
        .accessibilityIdentifier(Bedienkennung.konto)
    }
}
