import SwiftUI

/// Art eines Knopfs: Haupt (Akzent-Fläche, höchstens einer je Bildschirm) oder Neben (ruhige Füllung).
enum KnopfArt: Sendable {
    case haupt
    case neben
}

/// Knopf: Kapsel, 50 pt hoch, Beschriftung 17 halbfett. Zeigt den Druck und gibt Haptik (Haupt `mittel`, Neben `leicht`).
struct Knopf: View {
    let titel: String
    let symbol: String?
    let art: KnopfArt
    /// Schmaler Rand links und rechts: für mehrere Knöpfe nebeneinander (z. B. „Nochmal · Weiter · Merken“ in der Probe).
    let kompakt: Bool
    let aktion: () -> Void

    init(
        _ titel: String, symbol: String? = nil, art: KnopfArt = .haupt, kompakt: Bool = false,
        aktion: @escaping () -> Void
    ) {
        self.titel = titel
        self.symbol = symbol
        self.art = art
        self.kompakt = kompakt
        self.aktion = aktion
    }

    var body: some View {
        Taste(haptik: art == .haupt ? .mittel : .leicht, aktion: aktion) {
            HStack(spacing: Abstand.mittel) {
                if let symbol {
                    Image(systemName: symbol)
                        .accessibilityHidden(true)
                }
                Text(titel)
                    .multilineTextAlignment(.center)
            }
            .font(Schrift.knopf.font)
            .foregroundStyle(art == .haupt ? Farbe.aufAkzent.wert : Farbe.text.wert)
            .padding(.horizontal, kompakt ? Abstand.mittel : Abstand.gross)
            .frame(maxWidth: .infinity, minHeight: Mass.knopfHoehe)
            .background(art == .haupt ? Farbe.akzent.wert : Farbe.fuellung.wert, in: Capsule())
            .contentShape(Capsule())
        }
    }
}

/// Symbol-Knopf (D12): ein Kreis so hoch wie ein Knopf (50) in der ruhigen Füllung, darin nur ein Symbol. Er steht neben
/// einem Knopf (Tab Dreh: Probe und Geräte links und rechts von „Neues Video“); das Wort liest VoiceOver vor.
struct SymbolKnopf: View {
    let symbol: String
    let vorlesen: String
    let kennung: String
    let aktion: () -> Void

    var body: some View {
        Taste(haptik: .leicht, aktion: aktion) {
            Image(systemName: symbol)
                .font(Schrift.knopf.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Mass.knopfHoehe, height: Mass.knopfHoehe)
                .background(Farbe.fuellung.wert, in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel(vorlesen)
        .accessibilityIdentifier(kennung)
    }
}

/// Aktions-Leiste: schwebende Glas-Kapsel unten mit höchstens drei Knöpfen (z. B. im Dreh).
/// Die Seite hängt sie mit `safeAreaInset(edge: .bottom)` an ihre Liste; der Inhalt läuft darunter weich aus wie unter der Leiste unten.
struct AktionsLeiste<Inhalt: View>: View {
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        HStack(spacing: Abstand.mittel) {
            inhalt
        }
        .padding(Abstand.mittel)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, Abstand.seite)
        .padding(.bottom, Abstand.box)
        .weicherRand(.unten)
    }
}

/// Fuß-Leiste (D12): feste Knöpfe unten auf einer Seite. Sie stehen `Abstand.box` über der Tab-Leiste (bzw. dem Rand),
/// dahinter liegt der weiche Rand: Inhalt, der darunter rollt, blendet vor den Knöpfen aus. Die Seite hängt sie mit
/// `safeAreaInset(edge: .bottom, spacing: 0)` an und lässt unter ihrem Inhalt `Mass.platzUnten` frei.
struct FussLeiste<Inhalt: View>: View {
    /// Zusätzlicher Platz darunter (z. B. für die Tastatur in den Bildern der Anmeldung).
    var zusatzUnten: CGFloat = 0
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        inhalt
            .padding(.horizontal, Abstand.seite)
            .padding(.bottom, Abstand.box + zusatzUnten)
            .frame(maxWidth: .infinity)
            .weicherRand(.unten)
    }
}

/// Ein Platz in einem Schalter.
struct SchalterPlatz<Wert: Hashable>: Identifiable {
    let wert: Wert
    let titel: String
    /// Mit Symbol zeigt der Platz nur das Symbol; der Titel bleibt der Vorlese-Text.
    let symbol: String?
    /// Kennung für die Vorführung (Bedien-Test).
    let kennung: String
    /// Was VoiceOver sagt, wenn es nicht der Titel ist („YouTube“ statt „YT“).
    let vorlesen: String?
    /// Mit Plattform zeigt der Platz das Zeichen dieser Plattform (Auftrag D5, Punkt 2); der Titel bleibt der Vorlese-Text.
    let plattform: PlattformArt?

    var id: Wert { wert }

    init(_ titel: String, wert: Wert, symbol: String? = nil, plattform: PlattformArt? = nil, vorlesen: String? = nil, kennung: String) {
        self.titel = titel
        self.wert = wert
        self.symbol = symbol
        self.plattform = plattform
        self.vorlesen = vorlesen
        self.kennung = kennung
    }
}

/// Schalter mit 2–3 Plätzen (z. B. Modus „Planen · Drehen“): Rinne in der ruhigen Füllung, der Daumen gleitet
/// zum gewählten Platz (Bewegung `wechsel`, Haptik `auswahl`).
struct Schalter<Wert: Hashable>: View {
    let plaetze: [SchalterPlatz<Wert>]
    @Binding var gewaehlt: Wert
    @Namespace private var raum

    init(plaetze: [SchalterPlatz<Wert>], gewaehlt: Binding<Wert>) {
        self.plaetze = plaetze
        self._gewaehlt = gewaehlt
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(plaetze) { platz in
                taste(fuer: platz)
            }
        }
        .padding(Abstand.winzig)
        .background(Farbe.fuellung.wert, in: Capsule())
        .frame(minHeight: Mass.tippMin)
        // Wie der System-Segment-Schalter: wächst nur bis zur größten normalen Schrift, sonst passen 3 Plätze nicht.
        .dynamicTypeSize(...Werte.groessteSchriftLeiste)
    }

    private func taste(fuer platz: SchalterPlatz<Wert>) -> some View {
        let istGewaehlt = platz.wert == gewaehlt
        return Taste(haptik: istGewaehlt ? nil : .auswahl, stil: .zeile, aktion: {
            Bewegung.mit(.wechsel) { gewaehlt = platz.wert }
        }) {
            inhalt(platz, gewaehlt: istGewaehlt)
                .font(Schrift.beschriftung.font)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(istGewaehlt ? Farbe.text.wert : Farbe.nebentext.wert)
                .padding(.horizontal, Abstand.normal)
                .frame(maxWidth: .infinity, minHeight: Mass.schalterHoehe - 2 * Abstand.winzig)
                .background {
                    if istGewaehlt {
                        Capsule()
                            .fill(Farbe.daumen.wert)
                            .matchedGeometryEffect(id: "daumen", in: raum)
                    }
                }
                // Tippfläche 44 hoch, auch wenn der Schalter nur 36 hoch aussieht.
                .padding(.vertical, Abstand.klein)
                .contentShape(Rectangle())
                .padding(.vertical, -Abstand.klein)
        }
        .accessibilityLabel(platz.vorlesen ?? platz.titel)
        .accessibilityAddTraits(istGewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(platz.kennung)
    }

    @ViewBuilder
    private func inhalt(_ platz: SchalterPlatz<Wert>, gewaehlt istGewaehlt: Bool) -> some View {
        if let art = platz.plattform {
            PlattformZeichen(art: art, groesse: Mass.plattformKlein + Abstand.klein, farbe: istGewaehlt ? Farbe.text.wert : Farbe.nebentext.wert)
        } else if let symbol = platz.symbol {
            Image(systemName: symbol)
        } else {
            Text(platz.titel)
        }
    }
}

/// Glas-Fläche eines Wahl-Knopfs (Version 7, Auftrag D6, Punkt 1): Gewählt = volle Akzent-Fläche, sonst Glas wie die Kopf-Knöpfe.
struct GlasWahlFlaeche<Form: Shape>: ViewModifier {
    let gewaehlt: Bool
    let form: Form

    func body(content: Content) -> some View {
        content
            .background { form.fill(gewaehlt ? Farbe.akzent.wert : Color.clear) }
            .glassEffect(gewaehlt ? Glass.identity : Glass.regular.interactive(), in: form)
    }
}

extension View {
    func glasWahl<Form: Shape>(gewaehlt: Bool, form: Form) -> some View {
        modifier(GlasWahlFlaeche(gewaehlt: gewaehlt, form: form))
    }
}

/// Wahl mit 2–3 Wörtern als Glas-Kapseln (z. B. „Aufrufe · Follower“): Jeder Platz ist eine eigene Kapsel, so hoch wie die
/// Kopf-Knöpfe (`Mass.tippMin`), gleich breit; der gewählte Platz ist eine Akzent-Fläche. Bewegung `wechsel`, Haptik `auswahl`.
struct GlasSchalter<Wert: Hashable>: View {
    let plaetze: [SchalterPlatz<Wert>]
    @Binding var gewaehlt: Wert

    init(plaetze: [SchalterPlatz<Wert>], gewaehlt: Binding<Wert>) {
        self.plaetze = plaetze
        self._gewaehlt = gewaehlt
    }

    var body: some View {
        HStack(spacing: Abstand.mittel) {
            ForEach(plaetze) { platz in
                taste(platz)
            }
        }
        .dynamicTypeSize(...Werte.groessteSchriftLeiste)
    }

    private func taste(_ platz: SchalterPlatz<Wert>) -> some View {
        let istGewaehlt = platz.wert == gewaehlt
        return Taste(haptik: istGewaehlt ? nil : .auswahl, aktion: {
            Bewegung.mit(.wechsel) { gewaehlt = platz.wert }
        }) {
            Text(platz.titel)
                .font(Schrift.zeilenTitel.font)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(istGewaehlt ? Farbe.aufAkzent.wert : Farbe.text.wert)
                .padding(.horizontal, Abstand.normal)
                .frame(maxWidth: .infinity, minHeight: Mass.tippMin)
                .glasWahl(gewaehlt: istGewaehlt, form: Capsule())
                .contentShape(Capsule())
        }
        .accessibilityLabel(platz.vorlesen ?? platz.titel)
        .accessibilityAddTraits(istGewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(platz.kennung)
    }
}

/// Filter-Chip: sichtbar 36 pt hoch, Tippfläche 44 pt. Gewählt = Akzent-Fläche, sonst ruhige Füllung.
/// Die Wirkung läuft mit der Bewegung `wechsel`, dazu Haptik `auswahl`.
struct Chip: View {
    let titel: String
    let gewaehlt: Bool
    let aktion: () -> Void

    init(_ titel: String, gewaehlt: Bool, aktion: @escaping () -> Void) {
        self.titel = titel
        self.gewaehlt = gewaehlt
        self.aktion = aktion
    }

    var body: some View {
        Taste(haptik: .auswahl, aktion: {
            Bewegung.mit(.wechsel) { aktion() }
        }) {
            Text(titel)
                .font(Schrift.chip.font)
                .lineLimit(1)
                .foregroundStyle(gewaehlt ? Farbe.aufAkzent.wert : Farbe.text.wert)
                .padding(.horizontal, Abstand.rand)
                .frame(minHeight: Mass.chipHoehe)
                .background(gewaehlt ? Farbe.akzent.wert : Farbe.fuellung.wert, in: Capsule())
                .frame(minHeight: Mass.tippMin)
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(gewaehlt ? [.isSelected, .isButton] : .isButton)
    }
}
