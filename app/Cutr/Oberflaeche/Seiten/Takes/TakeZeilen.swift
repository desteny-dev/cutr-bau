import SwiftUI
import DrehKern

// Auftrag DA14: die Zeilen der Take-Bibliothek. Eine Zeile sagt „Take 2“, wie lang er ist, was darin gesagt wird und wie er bewertet
// ist (◇ Empfehlung, ◆ deine Bewertung, getrennt). Links der Kreis „Bester Take“, der Rest der Zeile öffnet die Vorschau.
// Die Zeilen rechnen nichts: Texte, Marken und Bewertung kommen aus dem Kern (`TakeBibliothek`, `TakeBlick`).

/// Der Kreis links in der Zeile: dieser Take wird für seinen Bereich benutzt. Ein Tipp wählt ihn („Bester Take“).
struct WahlKreis: View {
    let gilt: Bool
    let kennung: String
    let aktion: () -> Void

    var body: some View {
        Taste(haptik: .auswahl, aktion: aktion) {
            Image(systemName: gilt ? "checkmark.circle.fill" : "circle")
                .font(Schrift.knopf.font)
                .foregroundStyle(gilt ? Farbe.akzent.wert : Farbe.nebentext.wert)
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(TakeSeitenText.besterTake)
        .accessibilityAddTraits(gilt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(kennung)
    }
}

/// Der Text einer Zeile: oben „Take 3 · Empfehlung“, darunter Dauer, Inhalt und Kamera, darunter die Bewertung (◇ und ◆ getrennt).
struct TakeTexte: View {
    let titel: String
    let unten: String
    let bewertung: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            Text(titel)
                .font(Schrift.zeilenTitel.font)
                .foregroundStyle(Farbe.text.wert)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Nebentext(unten)
            if let bewertung {
                Nebentext(bewertung)
            }
        }
    }
}

/// Eine Zeile eines Takes in der Bibliothek.
struct TakeZeileAnsicht: View {
    let zeile: TakeZeile
    let blick: TakeBlick?
    let waehlen: () -> Void
    let oeffnen: () -> Void

    private var titel: String { blick?.markeText ?? zeile.titel }

    private var unten: String {
        var teile = [zeile.dauerText, zeile.inhalt]
        if let kamera = zeile.kamera { teile.append(kamera) }
        return teile.filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
    }

    private var bewertung: String? {
        let beide = [blick?.empfehlung, blick?.nutzer].compactMap { $0 }
        return beide.isEmpty ? nil : beide.map { $0.kurzText }.joined(separator: "   ")
    }

    var body: some View {
        if let takeId = zeile.takeId {
            HStack(spacing: 0) {
                WahlKreis(gilt: zeile.gilt, kennung: Bedienkennung.takes("kreis_" + takeId.text), aktion: waehlen)
                    .padding(.leading, Abstand.normal)
                Taste(haptik: .leicht, stil: .zeile, aktion: oeffnen) {
                    HStack(spacing: Abstand.mittel) {
                        TakeTexte(titel: titel, unten: unten, bewertung: bewertung)
                        Spacer(minLength: Abstand.mittel)
                        ZeilenPfeil()
                    }
                    .padding(.horizontal, Abstand.normal)
                    .padding(.vertical, Abstand.normal)
                    .frame(maxWidth: .infinity, minHeight: Mass.zeileMin, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier(Bedienkennung.takes("zeile_" + takeId.text))
            }
        } else {
            Zeile(zeile.titel, unten: { Nebentext(unten) })
        }
    }
}

/// Ein Anlauf über mehrere Abschnitte (ein Take, der mehr als einen Bereich deckt): Kreis „gilt“ und die Angaben.
struct AnlaufAnsicht: View {
    let anlauf: AnlaufZeile
    let waehlen: () -> Void

    private var unten: String {
        [anlauf.dauerText, anlauf.inhalt].filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
    }

    var body: some View {
        HStack(spacing: 0) {
            if anlauf.waehlenTakeId != nil {
                WahlKreis(gilt: anlauf.gilt, kennung: Bedienkennung.takes("anlauf_" + anlauf.id), aktion: waehlen)
                    .padding(.leading, Abstand.normal)
            }
            TakeTexte(titel: anlauf.titel, unten: unten, bewertung: nil)
                .padding(.horizontal, Abstand.normal)
                .padding(.vertical, Abstand.normal)
                .frame(maxWidth: .infinity, minHeight: Mass.zeileMin, alignment: .leading)
        }
    }
}

/// Der Kopf eines Abschnitts über seinen Takes: Überschrift, wie viele Takes, welcher gilt und was empfohlen war.
struct BereichKopf: View {
    let bereich: BibliothekBereich
    let wahl: BereichsWahl?

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                Text(bereich.titel)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Abstand.mittel)
                if let anzahl = bereich.takesText {
                    Nebentext(anzahl)
                }
            }
            if let gilt = bereich.giltText {
                Nebentext(gilt)
            }
            if let empfehlung = wahl?.empfehlungText {
                Nebentext(empfehlung)
            }
        }
        .padding(.horizontal, Abstand.rand)
        .padding(.vertical, Abstand.normal)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// „Verworfene (2)“, eingeklappt; offen steht je Take eine Zeile mit „Zurückholen“.
struct VerworfenBlock: View {
    let zeilen: [VerworfenZeile]
    let zurueckholen: (VerworfenZeile) -> Void

    @State private var offen = false

    var body: some View {
        Aufklapper(TakeSeitenText.verworfene(zeilen.count), offen: $offen, kennung: Bedienkennung.takes("verworfene")) {
            ForEach(zeilen) { zeile in
                Zeile(zeile.text, hinten: {
                    Taste(haptik: .leicht, aktion: { zurueckholen(zeile) }) {
                        Text(TakeSeitenText.zurueckholen)
                            .font(Schrift.chip.font)
                            .foregroundStyle(Farbe.akzent.wert)
                            .padding(.horizontal, Abstand.normal)
                            .frame(minHeight: Mass.tippMin)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier(Bedienkennung.takes("zurueckholen_" + zeile.takeId.text))
                })
            }
        }
    }
}
