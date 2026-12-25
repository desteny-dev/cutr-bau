import SwiftUI
import DrehKern

// Auftrag DR: die Info-Zone der Dreh-Seite (`plan/soll_dreh/soll_1` bis `soll_3`). Ein Blick sagt, wo man steht: das Kapitel klein, der
// Name groß in einer Zeile, darunter die Abschnitte, die Art und die Dauer; rechts das Take-Feld. „Neu“ steht nur da, wenn sich etwas
// ändert. Alle Plätze kommen aus dem Kern und zählen hier ab dem Anfang der Info-Zone: Schiebt ein Griff die Karte, wandert die
// Info-Zone nur und wird nicht neu gezeichnet.

struct DrehInfoDaten: Equatable, Sendable {
    var info: InfoZone
    var ton: Int
    var laeuft: Bool
    var takesOffen: Bool
    var mitPlan: Bool
    var kapitelZeile: BildRechteck?
    var nameZeile: BildRechteck
    var detailZeile: BildRechteck?
    var neuZeile: BildRechteck?
    var takeFeld: BildRechteck
    var faktor: Double
    var takeFaktor: Double

    init(info: InfoZone, ton: Int, laeuft: Bool, takesOffen: Bool, mitPlan: Bool, aufteilung a: DrehAufteilung) {
        let oben = Self.oben(a)
        self.info = info
        self.ton = ton
        self.laeuft = laeuft
        self.takesOffen = takesOffen
        self.mitPlan = mitPlan
        kapitelZeile = a.kapitelZeile.map { $0.hoeher(oben) }
        nameZeile = a.nameZeile.hoeher(oben)
        detailZeile = a.detailZeile.map { $0.hoeher(oben) }
        neuZeile = a.neuZeile.map { $0.hoeher(oben) }
        takeFeld = a.takeFeld.hoeher(oben)
        faktor = a.infoFaktor
        takeFaktor = a.takeFaktor
    }

    /// Wo die Info-Zone auf der Seite beginnt.
    static func oben(_ a: DrehAufteilung) -> Double { (a.kapitelZeile ?? a.nameZeile).y }
}

private extension BildRechteck {
    func hoeher(_ um: Double) -> BildRechteck { BildRechteck(x: x, y: y - um, breite: breite, hoehe: hoehe) }
}

struct DrehInfoKarte: View, Equatable {
    let daten: DrehInfoDaten
    let laufMs: () -> Int
    let takesUmschalten: () -> Void
    let nameSetzen: (String) -> Void

    @State private var name = ""
    @State private var schreibt = false
    @FocusState private var nameFokus: Bool

    nonisolated static func == (links: DrehInfoKarte, rechts: DrehInfoKarte) -> Bool { links.daten == rechts.daten }

    private var info: InfoZone { daten.info }
    private var f: Double { daten.faktor }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                if let platz = daten.kapitelZeile { kapitel.platz(platz, ausrichtung: .leading) }
                nameZeile.platz(daten.nameZeile, ausrichtung: .leading)
                if let platz = daten.detailZeile { details.platz(platz, ausrichtung: .leading) }
                if let platz = daten.neuZeile {
                    neu.platz(platz, ausrichtung: .leading)
                        .transition(.opacity)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(Bedienkennung.film("info"))
            takeFeld.platz(daten.takeFeld)
        }
    }

    // MARK: Zeilen

    /// Zeile 1: das Kapitel mit seiner Nummer; ohne Plan „3 Stücke · 0:17“.
    private var kapitel: some View {
        HStack(spacing: Abstand.mittel * f) {
            if let nummer = info.ueberNummer {
                kreis(nummer, groesse: 11, radius: 10, deckung: 50)
                    .padding(.leading, 1)
            }
            Text(info.ueber ?? "")
                .font(Schrift.dreh(14 * f, .medium))
                .foregroundStyle(Farbe.nebentext.wert)
                .lineLimit(1)
        }
    }

    /// Zeile 2: der Name der Stelle, immer in einer Zeile. Ohne Plan ist es der Name des Videos: antippen und schreiben.
    @ViewBuilder
    private var nameZeile: some View {
        if daten.mitPlan {
            HStack(spacing: 10 * f) {
                if let nummer = info.nummer { kreis(nummer, groesse: 12.6, radius: 15, deckung: 50) }
                nameText
            }
            .accessibilityElement(children: .combine)
        } else if schreibt, !daten.laeuft {
            TextField("Name des Videos", text: $name)
                .font(Schrift.dreh(24 * f, .bold))
                .foregroundStyle(Farbe.text.wert)
                .tint(Farbe.text.wert)
                .submitLabel(.done)
                .focused($nameFokus)
                .onSubmit { nameFokus = false }
                .onAppear { nameFokus = true }
                .onChange(of: nameFokus) { _, hat in
                    guard !hat else { return }
                    nameSetzen(name)
                    schreibt = false
                }
                .accessibilityIdentifier(Bedienkennung.film("video_name"))
        } else {
            Taste(haptik: .leicht, stil: .zeile, aktion: {
                name = info.name
                schreibt = true
            }) {
                nameText
                    .frame(maxWidth: .infinity, minHeight: Mass.tippMin, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .disabled(daten.laeuft)
            .accessibilityLabel("Name des Videos: " + info.name)
            .accessibilityHint("Tippen zum Ändern")
            .accessibilityIdentifier(Bedienkennung.film("video_name"))
        }
    }

    private var nameText: some View {
        Text(info.name)
            .font(Schrift.dreh(24 * f, .bold))
            .foregroundStyle(Farbe.text.wert)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .truncationMode(.tail)
    }

    /// Zeile 3: Abschnitte, Art, Dauer. Ist es eng, geht zuerst das Wort der Art, dann ihr Zeichen, dann die Dauer.
    private var details: some View {
        ViewThatFits(in: .horizontal) {
            detailZeile(wort: true, zeichen: true, dauer: true)
            detailZeile(wort: false, zeichen: true, dauer: true)
            detailZeile(wort: false, zeichen: false, dauer: true)
            detailZeile(wort: false, zeichen: false, dauer: false)
        }
    }

    private func detailZeile(wort: Bool, zeichen: Bool, dauer: Bool) -> some View {
        HStack(spacing: 14 * f) {
            if !info.kreise.isEmpty { abschnitte }
            HStack(spacing: Abstand.mittel * f) {
                if zeichen, let symbol = info.artSymbol {
                    Image(systemName: symbol)
                        .font(Schrift.dreh(15 * f, .medium))
                        .foregroundStyle(Farbe.nebentext.wert)
                        .accessibilityHidden(wort)
                        .accessibilityLabel(info.art ?? "")
                }
                if wort, let art = info.art {
                    Text(art)
                        .font(Schrift.dreh(14 * f, .medium))
                        .foregroundStyle(Farbe.nebentext.wert)
                }
                if dauer { dauerText }
            }
            .lineLimit(1)
        }
    }

    /// Bereit: die geplante Dauer. Während der Aufnahme läuft davor die Zeit.
    @ViewBuilder
    private var dauerText: some View {
        HStack(spacing: Abstand.klein * f) {
            if daten.laeuft {
                DrehLaufZeit(ms: laufMs)
                    .font(Schrift.dreh(14 * f, .bold))
                    .foregroundStyle(Farbe.text.wert)
            }
            if let geplant = info.geplant {
                Text(daten.laeuft ? "/ " + geplant : geplant)
                    .font(Schrift.dreh(14 * f))
                    .foregroundStyle(Farbe.nebentext.wert)
            }
        }
        .fixedSize()
    }

    /// Die Abschnitte der Szene: hell der, der dran ist, mit grünem Haken die gedrehten. Gibt es mehr, laufen die Ränder weich aus.
    private var abschnitte: some View {
        HStack(spacing: 7 * f) {
            ForEach(info.kreise, id: \.bereichId) { kreis in abschnitt(kreis) }
        }
        .mask {
            // Etwas größer als die Kreise, damit die Haken nicht abgeschnitten werden.
            LinearGradient(
                stops: [
                    .init(color: Farbe.hintergrund.wert.opacity(info.weitereDavor ? 0.1 : 1), location: 0),
                    .init(color: Farbe.hintergrund.wert, location: 0.25),
                    .init(color: Farbe.hintergrund.wert, location: 0.75),
                    .init(color: Farbe.hintergrund.wert.opacity(info.weitereDanach ? 0.1 : 1), location: 1),
                ],
                startPoint: .leading, endPoint: .trailing)
                .padding(-Abstand.mittel)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Abschnitte")
        .accessibilityValue(info.kreise.map { kreis in
            kreis.buchstabe + (kreis.gedreht ? " gedreht" : "") + (kreis.istDran ? " dran" : "")
        }.joined(separator: ", "))
        .accessibilityIdentifier(Bedienkennung.film("abschnitte"))
    }

    private func abschnitt(_ kreis: InfoKreis) -> some View {
        let grund: Color = kreis.istDran ? Farbe.akzent.wert : KapitelFarbe.fuellung(daten.ton, prozent: kreis.gedreht ? 42 : 18)
        let schrift: Color = kreis.istDran ? Farbe.aufAkzent.wert : (kreis.gedreht ? Farbe.text.wert : Farbe.nebentext.wert)
        return Text(kreis.buchstabe)
            .font(Schrift.dreh(12.1 * f, .bold))
            .foregroundStyle(schrift)
            .frame(width: 22 * f, height: 22 * f)
            .background(grund, in: Circle())
            .overlay {
                // Soll: ein voller grüner Kreis (Radius 6), seine Mitte 8 rechts und 8 über der Mitte des Buchstabens.
                if kreis.gedreht {
                    Circle()
                        .fill(DrehFarbe.gruen.wert)
                        .overlay {
                            HakenForm()
                                .stroke(Farbe.hintergrund.wert, style: StrokeStyle(lineWidth: 1.6 * f, lineCap: .round, lineJoin: .round))
                        }
                        .frame(width: 12 * f, height: 12 * f)
                        .offset(x: 8 * f, y: -8 * f)
                }
            }
    }

    private func kreis(_ text: String, groesse: Double, radius: Double, deckung: Int) -> some View {
        Text(text)
            .font(Schrift.dreh(groesse * f, .bold))
            .foregroundStyle(Farbe.text.wert)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: 2 * radius * f, height: 2 * radius * f)
            .background(KapitelFarbe.fuellung(daten.ton, prozent: deckung), in: Circle())
    }

    /// Zeile 4: was hier neu ist (Ort, Kamera, Art).
    private var neu: some View {
        HStack(spacing: Abstand.normal * f) {
            Text("Neu")
                .font(Schrift.dreh(13 * f, .bold))
                .foregroundStyle(DrehFarbe.orange.wert)
            ForEach(info.neu, id: \.self) { eintrag in
                HStack(spacing: 6 * f) {
                    if eintrag.art == .kamera {
                        Text(String(eintrag.text.suffix(1)))
                            .font(Schrift.dreh(11 * f, .bold))
                            .foregroundStyle(Farbe.text.wert)
                            .frame(width: 20 * f, height: 20 * f)
                            .background(Farbe.fuellung.wert, in: Circle())
                            .accessibilityHidden(true)
                    } else {
                        Image(systemName: eintrag.art == .ort ? "mappin.and.ellipse" : (info.artSymbol ?? "sparkles"))
                            .font(Schrift.dreh(15 * f, .medium))
                            .foregroundStyle(Farbe.text.wert)
                            .accessibilityHidden(true)
                    }
                    Text(eintrag.text)
                        .font(Schrift.dreh(14 * f, .medium))
                        .foregroundStyle(Farbe.text.wert)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.film("info_neu"))
    }

    // MARK: Take-Feld

    /// Der Take, der als Nächstes kommt (oder gerade läuft). Antippen zeigt unten die Takes statt des Textes; während der Aufnahme ist
    /// es nur eine Anzeige mit rotem Punkt.
    private var takeFeld: some View {
        Taste(haptik: .auswahl, aktion: takesUmschalten) { takeInhalt }
            .disabled(daten.laeuft)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(daten.takesOffen ? [.isButton, .isSelected] : .isButton)
            .accessibilityLabel(info.take.stand)
            .accessibilityHint(daten.takesOffen ? "Zeigt wieder den Text" : "Zeigt die Takes")
            .accessibilityAction { if !daten.laeuft { takesUmschalten() } }
            .accessibilityIdentifier(Bedienkennung.film("takes"))
    }

    private var takeInhalt: some View {
        let t = daten.takeFaktor
        let offen = daten.takesOffen
        let form = Rundung.rund(Radius.pille)
        return ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                Text(info.take.wort)
                    .font(Schrift.dreh(13 * t, .semibold))
                    .foregroundStyle(offen ? Farbe.aufAkzent.wert.opacity(0.6) : Farbe.nebentext.wert)
                Text(String(info.take.nummer))
                    .font(Schrift.dreh(34 * t, .bold))
                    .foregroundStyle(offen ? Farbe.aufAkzent.wert : Farbe.text.wert)
                    .minimumScaleFactor(0.6)
            }
            .lineLimit(1)
            .padding(.leading, 16 * t)
            .padding(.top, 11 * t)
            if daten.laeuft {
                Circle()
                    .fill(Farbe.rot.wert)
                    .frame(width: 10 * t, height: 10 * t)
                    .offset(x: 63 * t, y: 16 * t)
            } else {
                Image(systemName: offen ? "chevron.down" : "chevron.right")
                    .font(Schrift.dreh(14 * t, .semibold))
                    .foregroundStyle(offen ? Farbe.aufAkzent.wert : Farbe.nebentext.wert)
                    .frame(width: 16 * t, height: 16 * t)
                    .offset(x: 60 * t, y: 40 * t)
            }
        }
        .frame(width: CGFloat(daten.takeFeld.breite), height: CGFloat(daten.takeFeld.hoehe), alignment: .topLeading)
        // Zweimal dieselbe Füllung: etwas heller als die Karte darunter (Soll-Bild).
        .background(offen ? Farbe.akzent.wert : Farbe.fuellung.wert, in: form)
        .background(offen ? Farbe.akzent.wert : Farbe.fuellung.wert, in: form)
        .contentShape(form)
    }
}

/// Der kleine Haken im grünen Kreis, gezeichnet auf 12 × 12 Punkten wie im Soll-Bild.
private struct HakenForm: Shape {
    func path(in rect: CGRect) -> Path {
        let e = rect.width / 12
        var weg = Path()
        weg.move(to: CGPoint(x: rect.midX - 3 * e, y: rect.midY + 0.2 * e))
        weg.addLine(to: CGPoint(x: rect.midX - 0.8 * e, y: rect.midY + 2.4 * e))
        weg.addLine(to: CGPoint(x: rect.midX + 3.2 * e, y: rect.midY - 2.4 * e))
        return weg
    }
}
