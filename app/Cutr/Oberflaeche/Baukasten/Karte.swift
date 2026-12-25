import SwiftUI

// Ebene ②: Inhalt auf deckenden Karten. Eine Seite besteht aus Karten (`Karte`), eine Karte aus Zeilen (`Zeile`)
// oder aus einem freien Block (`KartenBlock`).
//
// Regel für Beschriftungen (VORGABE v4): Es gibt keine freistehende Überschrift über einer Karte. Wer eine Beschriftung
// braucht, trägt sie IN der Karte: klein (13 halbfett, Nebentext-Farbe) oben links, rechts höchstens eine Sache
// (Verweis, ＋ oder runder Knopf). Wo der Inhalt selbst sagt, was er ist, steht keine.

/// Karte: deckende Fläche mit Ecken 26 und Haarlinie, kein Schatten. Eine Sache je Karte.
/// Zwischen den Teilen (Zeilen, Blöcke) steht eine eingerückte Trennlinie (0,5 pt).
/// Mit `titel` steht oben in der Karte die kleine Beschriftung (`KartenKopf`).
struct Karte<Inhalt: View>: View {
    let titel: String?
    let verweis: String?
    let aktion: (() -> Void)?
    let plus: PlusZiel?
    let rund: RundZiel?
    let rechts: AnyView?
    let ecke: RundZiel?
    /// Titel so groß wie die Titel der Zahlen („Follower“, „Aufrufe“) statt der kleinen Beschriftung (D9: „Rhythmus“).
    let titelGross: Bool
    let inhalt: Inhalt

    /// - Parameters:
    ///   - titel: die kleine Beschriftung oben links; nil = keine.
    ///   - verweis: rechts ein Wort; mit `aktion` antippbar (Akzent), sonst Nebentext (z. B. „KW 50“).
    ///   - plus: ＋ rechts (legt etwas Neues an); statt des Verweises.
    ///   - rund: ein runder Knopf rechts (z. B. „Verlauf“); statt des Verweises.
    ///   - rechts: etwas Eigenes rechts (z. B. der Schalter Liste · Raster); statt des Verweises.
    ///   - ecke: ein runder Glas-Knopf oben rechts, sauber im Inneren der Karte (z. B. „Verlauf“).
    ///   - titelGross: der Titel in der Schrift der Zahlen-Titel (Zeilentitel, Text-Farbe) statt klein (Auftrag D9).
    init(
        _ titel: String? = nil,
        verweis: String? = nil,
        aktion: (() -> Void)? = nil,
        plus: PlusZiel? = nil,
        rund: RundZiel? = nil,
        rechts: AnyView? = nil,
        ecke: RundZiel? = nil,
        titelGross: Bool = false,
        @ViewBuilder inhalt: () -> Inhalt
    ) {
        self.titel = titel
        self.verweis = verweis
        self.aktion = aktion
        self.plus = plus
        self.rund = rund
        self.rechts = rechts
        self.ecke = ecke
        self.titelGross = titelGross
        self.inhalt = inhalt()
    }

    private var form: RoundedRectangle {
        Rundung.rund(Radius.karte)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let titel {
                KartenKopf(
                    titel: titel, verweis: verweis, aktion: aktion, plus: plus, rund: rund, rechts: rechts, gross: titelGross)
            }
            MitTrennlinien {
                inhalt
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Farbe.karte.wert, in: form)
        .overlay(alignment: .topTrailing) {
            if let ecke {
                EckKnopf(symbol: ecke.symbol, vorlesen: ecke.vorlesen, kennung: ecke.kennung, aktion: ecke.aktion)
                    .padding(Abstand.normal)
            }
        }
        .clipShape(form)
        .overlay {
            form
                .strokeBorder(Farbe.kartenKante.wert, lineWidth: Mass.haarlinie)
                .allowsHitTesting(false)
        }
        // Auftrag WG: Die Karte ist ein Behälter mit eigenen Elementen. Eine Kennung an der Karte gilt dann nur ihr, nicht jedem
        // Kind (sonst hießen Kopf, Eck-Knopf und Zeilen wie die Karte).
        .accessibilityElement(children: .contain)
    }
}

/// Die kleine Beschriftung oben in einer Karte, rechts höchstens ein Verweis, ein ＋ oder ein runder Knopf.
/// Die Zeile ist so hoch wie die Tippfläche (44), damit rechts nichts drückt.
struct KartenKopf: View {
    let titel: String
    let verweis: String?
    let aktion: (() -> Void)?
    let plus: PlusZiel?
    let rund: RundZiel?
    let rechts: AnyView?
    /// Titel in der Schrift der Zahlen-Titel (D9), sonst die kleine Beschriftung.
    var gross: Bool = false

    var body: some View {
        HStack(spacing: Abstand.mittel) {
            Text(titel)
                .font(gross ? Schrift.zeilenTitel.font : Schrift.beschriftung.font)
                .foregroundStyle(gross ? Farbe.text.wert : Farbe.nebentext.wert)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Abstand.mittel)
            if let plus {
                PlusKnopf(vorlesen: plus.vorlesen, kennung: plus.kennung, aktion: plus.aktion)
            } else if let rund {
                RundKnopf(symbol: rund.symbol, vorlesen: rund.vorlesen, kennung: rund.kennung, aktion: rund.aktion)
            } else if let rechts {
                rechts
            } else if let verweis {
                verweisAnsicht(verweis)
            }
        }
        .padding(.leading, Abstand.rand)
        .padding(.trailing, Abstand.normal)
        .frame(minHeight: Mass.tippMin)
        .padding(.top, Abstand.klein)
        // Der Inhalt darunter hat selbst 16 Innenrand: ein Teil der Kopfzeile darf hineinragen.
        .padding(.bottom, -Abstand.mittel)
    }

    @ViewBuilder
    private func verweisAnsicht(_ text: String) -> some View {
        if let aktion {
            Taste(haptik: .leicht, aktion: aktion) {
                Text(text)
                    .font(Schrift.chip.font)
                    .foregroundStyle(Farbe.akzent.wert)
                    .padding(.horizontal, Abstand.normal)
                    .frame(minHeight: Mass.tippMin)
                    .contentShape(Rectangle())
            }
        } else {
            Text(text)
                .font(Schrift.chip.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .padding(.trailing, Abstand.normal)
        }
    }
}

/// Stellt Teile untereinander, dazwischen je eine Trennlinie.
struct MitTrennlinien<Inhalt: View>: View {
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        Group(subviews: inhalt) { teile in
            ForEach(teile) { teil in
                teil
                if teil.id != teile.last?.id {
                    Trennlinie()
                }
            }
        }
    }
}

/// Freier Inhalt in einer Karte (Zahl, Säulen, Knopf) mit dem Innenrand 16.
struct KartenBlock<Inhalt: View>: View {
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            inhalt
        }
        .padding(Abstand.rand)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Trennlinie zwischen zwei Zeilen einer Karte, links eingerückt.
struct Trennlinie: View {
    var body: some View {
        Rectangle()
            .fill(Farbe.trennlinie.wert)
            .frame(height: Mass.trennlinie)
            .padding(.leading, Mass.trennlinieEinzug)
            .accessibilityHidden(true)
    }
}

/// Zeile einer Karte: mindestens 52 pt hoch. Vorne z. B. Stand-Füllung oder Format-Punkt, darunter Nebentext,
/// hinten z. B. ein Wert oder der Zeilen-Pfeil. Das Bild vorne hat einen festen Platz (`Mass.bildPlatz`, siehe `StandFuellung`),
/// damit der Text in jeder Zeile an derselben Stelle beginnt.
struct Zeile<Vorne: View, Unten: View, Hinten: View>: View {
    let titel: String
    let vorne: Vorne
    let unten: Unten
    let hinten: Hinten

    init(
        _ titel: String,
        @ViewBuilder vorne: () -> Vorne = { EmptyView() },
        @ViewBuilder unten: () -> Unten = { EmptyView() },
        @ViewBuilder hinten: () -> Hinten = { EmptyView() }
    ) {
        self.titel = titel
        self.vorne = vorne()
        self.unten = unten()
        self.hinten = hinten()
    }

    var body: some View {
        HStack(spacing: Abstand.normal) {
            vorne
            VStack(alignment: .leading, spacing: Abstand.klein) {
                Text(titel)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                unten
            }
            Spacer(minLength: Abstand.mittel)
            hinten
        }
        .padding(.horizontal, Abstand.rand)
        .padding(.vertical, Abstand.normal)
        .frame(maxWidth: .infinity, minHeight: Mass.zeileMin, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Pfeil am Ende einer Zeile, die tiefer führt (Seite von rechts).
struct ZeilenPfeil: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(Schrift.beschriftung.font)
            .foregroundStyle(Farbe.nebentext.wert)
            .accessibilityHidden(true)
    }
}

/// Nebentext (13 pt) in der Nebentext-Farbe, z. B. „Heute · Geplant“.
struct Nebentext: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(Schrift.nebentext.font)
            .foregroundStyle(Farbe.nebentext.wert)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Beschriftung über einer Zahl (13 halbfett, Nebentext-Farbe), z. B. „Aufrufe · 7 Tage“.
struct Beschriftung: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(Schrift.beschriftung.font)
            .foregroundStyle(Farbe.nebentext.wert)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Marke: kleine ruhige Kapsel mit einem Wort (z. B. „Neu“).
struct KartenMarke: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(Schrift.beschriftung.font)
            .foregroundStyle(Farbe.nebentext.wert)
            .lineLimit(1)
            .padding(.horizontal, Mass.markeRandWaagrecht)
            .padding(.vertical, Mass.markeRandSenkrecht)
            .background(Farbe.fuellung.wert, in: Capsule())
    }
}

/// Was das ＋ in einer Karte tut: Vorlese-Text, Kennung (Vorführung) und Aktion.
struct PlusZiel {
    let vorlesen: String
    let kennung: String
    let aktion: () -> Void
}

/// Was ein runder Knopf in einer Karte tut (z. B. „Verlauf“).
struct RundZiel {
    let symbol: String
    let vorlesen: String
    let kennung: String
    let aktion: () -> Void
}

/// ＋ oben in einer Karte: legt etwas Neues dort an, wo es hingehört.
struct PlusKnopf: View {
    let vorlesen: String
    let kennung: String
    let aktion: () -> Void

    var body: some View {
        RundKnopf(symbol: "plus", vorlesen: vorlesen, kennung: kennung, aktion: aktion)
    }
}

/// Runder Knopf: sichtbar ein Kreis von 36 pt in der ruhigen Füllung, die Tippfläche ist 44 × 44.
struct RundKnopf: View {
    let symbol: String
    let vorlesen: String
    let kennung: String
    let aktion: () -> Void

    var body: some View {
        Taste(haptik: .mittel, aktion: aktion) {
            Image(systemName: symbol)
                .font(Schrift.knopf.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Mass.plusKnopf, height: Mass.plusKnopf)
                .background(Farbe.fuellung.wert, in: Circle())
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(vorlesen)
        .accessibilityIdentifier(kennung)
    }
}

/// Knopf oben rechts in einer Karte: ein runder Glas-Kreis (wie das ✕ im Blatt), 44 × 44, mit Abstand zum Rand im Inneren der
/// Karte (nicht in die Ecke geschnitten). Die Karte setzt den Abstand (`Abstand.normal`).
struct EckKnopf: View {
    let symbol: String
    let vorlesen: String
    let kennung: String
    let aktion: () -> Void

    var body: some View {
        Taste(haptik: .mittel, aktion: aktion) {
            Image(systemName: symbol)
                .font(Schrift.knopf.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .contentShape(Circle())
        }
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(vorlesen)
        .accessibilityIdentifier(kennung)
    }
}

/// Eingang: eine leere Stelle, die zeigt, was hier entsteht, und es beim Antippen anlegt.
/// Steht dort, wo sonst ein Hinweis-Satz stünde. Der gestrichelte Rand heißt überall „noch nicht da“ (wie Stand „Geplant“).
struct Eingang: View {
    let titel: String
    let symbol: String
    /// Kennung für die Vorführung (Bedien-Test).
    let kennung: String
    let aktion: () -> Void

    init(_ titel: String, symbol: String = "plus", kennung: String, aktion: @escaping () -> Void) {
        self.titel = titel
        self.symbol = symbol
        self.kennung = kennung
        self.aktion = aktion
    }

    private var form: RoundedRectangle {
        Rundung.rund(Radius.karte)
    }

    var body: some View {
        Taste(haptik: .leicht, aktion: aktion) {
            HStack(spacing: Abstand.mittel) {
                Image(systemName: symbol)
                    .accessibilityHidden(true)
                Text(titel)
                    .multilineTextAlignment(.center)
            }
            .font(Schrift.knopf.font)
            .foregroundStyle(Farbe.akzent.wert)
            .padding(.horizontal, Abstand.rand)
            .frame(maxWidth: .infinity, minHeight: Mass.eingangHoehe)
            .overlay {
                form.strokeBorder(
                    Farbe.vorschauFigur.wert,
                    style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strich, Mass.strichLuecke])
                )
            }
            .contentShape(form)
        }
        .accessibilityIdentifier(kennung)
    }
}

/// Aufklapp-Zeile in einer Karte: Titel und Pfeil; Antippen zeigt die Zeilen darunter (Bewegung `aufklappen`),
/// der Pfeil dreht mit. Zwischen den Zeilen stehen Trennlinien wie in der Karte.
struct Aufklapper<Inhalt: View>: View {
    let titel: String
    @Binding var offen: Bool
    /// Kennung für die Vorführung (Bedien-Test).
    let kennung: String
    let inhalt: Inhalt

    init(_ titel: String, offen: Binding<Bool>, kennung: String, @ViewBuilder inhalt: () -> Inhalt) {
        self.titel = titel
        self._offen = offen
        self.kennung = kennung
        self.inhalt = inhalt()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Taste(haptik: .leicht, stil: .zeile, aktion: {
                Bewegung.mit(.aufklappen) { offen.toggle() }
            }) {
                HStack(spacing: Abstand.normal) {
                    Text(titel)
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                    Spacer(minLength: Abstand.mittel)
                    Image(systemName: "chevron.down")
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .rotationEffect(.degrees(offen ? Bewegung.pfeilDrehung : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Abstand.rand)
                .frame(maxWidth: .infinity, minHeight: Mass.zeileMin, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier(kennung)
            .accessibilityValue(offen ? "offen" : "zu")
            if offen {
                VStack(alignment: .leading, spacing: 0) {
                    Trennlinie()
                    MitTrennlinien {
                        inhalt
                    }
                }
                .transition(Bewegung.einblenden)
            }
        }
    }
}
