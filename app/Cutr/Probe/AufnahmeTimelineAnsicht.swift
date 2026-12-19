import SwiftUI
import DrehKern

// Die Timeline der Aufnahme-Seite (Auftrag D8, Punkt 7): drei Ebenen Kapitel → Szene → Abschnitt (die dritte nur, wenn es Abschnitte
// gibt), ein Zeiger läuft senkrecht durch alle. Klein sind es dünne Pillen in der Farbe des Kapitels, die Stelle am Zeiger ist voll,
// die anderen blass. Groß sind es große Pillen mit Namen: Füllung = Farbe des Kapitels, Rand = Stand (grün fertig, orange in Arbeit,
// grau offen), weißer Rand = dort steht der Zeiger. Darunter steht der Bereich mit den Takes und der Wahl, was als Nächstes gedreht
// wird (`AufnahmeDetail`). Die Ansicht rechnet nichts: alle Stellen, Zeiten, Stände und Namen baut der Kern (`AufnahmeStellenBau`).

extension Mass {
    /// Höhe einer dünnen Pille in der kleinen Timeline.
    static let stelleDuenn: CGFloat = 8
}

extension AufnahmeStellenStand {
    /// Der Rand der Pille in der großen Timeline: Grün = fertig, Orange = in Arbeit, Grau = offen (die Töne des Stands, `StandFarbe`).
    var randFarbe: Color {
        switch self {
        case .fertig: return StandFarbe.erledigt.wert
        case .inArbeit: return StandFarbe.dran.wert
        case .offen: return StandFarbe.offen.wert
        }
    }
}

/// Der sichtbare Ausschnitt in Promille (Gleichheit für `@State`).
private struct AufnahmeAusschnitt: Equatable {
    var von: Int
    var bis: Int
}

// MARK: - Klein

/// Die kleine Timeline: dünne Pillen je Ebene und der Zeiger durch alle Ebenen. Die Stelle am Zeiger ist voll, die anderen blass.
/// Ein Tipp auf den Bereich macht ihn groß (das tut die Seite).
struct AufnahmeStellenKlein: View {
    let timeline: AufnahmeStellenTimeline
    @State private var breite: CGFloat = 300

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            // Der Kopf der Timeline (D9) und rechts die Zeit, in einer Zeile: Der kleine Bereich wird nicht höher.
            HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                AufnahmeTimelineKopf(timeline: timeline)
                Spacer(minLength: Abstand.mittel)
                Text("\(timeline.zeigerText) / \(timeline.gesamtText)")
                    .font(Schrift.beschriftung.font.monospacedDigit())
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityIdentifier(Bedienkennung.aufnahme("timeline_zeit"))
            }
            VStack(alignment: .leading, spacing: Abstand.klein) {
                ForEach(Array(timeline.ebenen.enumerated()), id: \.offset) { _, ebene in
                    zeile(ebene)
                }
            }
            .overlay(alignment: .topLeading) {
                Rectangle()
                    .fill(Farbe.text.wert)
                    .frame(width: Mass.zeigerBreite)
                    .offset(x: breite * CGFloat(timeline.zeigerPromille) / 1000 - Mass.zeigerBreite / 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { breite = $0 })
        }
        .padding(Abstand.normal)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.karte, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.aufnahme("timeline"))
    }

    private func zeile(_ ebene: [AufnahmeStelle]) -> some View {
        ZStack(alignment: .leading) {
            ForEach(ebene, id: \.id) { stelle in
                let anteil = CGFloat(stelle.bisPromille - stelle.vonPromille) / 1000
                Capsule()
                    .fill(KapitelFarbe.wert(stelle.knoten.farbe).opacity(stelle.aktiv ? 1 : 0.4))
                    .frame(width: max(Mass.stelleDuenn, breite * anteil - Abstand.winzig), height: Mass.stelleDuenn)
                    .offset(x: breite * CGFloat(stelle.vonPromille) / 1000)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Mass.stelleDuenn)
    }
}

// MARK: - Kopf

/// Der Kopf der Timeline (D9): „Kapitel 1 · Szene 2 · Abschnitt 1 · Take 3“ fett, auf einer Kapsel in der Farbe der Stelle am Zeiger
/// (die Füllung der Pillen, `KapitelFarbe.fuellung`, darauf Text in der Textfarbe ≥ 4,5 : 1). Er steht unter dem Video, oben in der
/// Timeline; ohne Plan (die Probe) über dem Text, dann in der neutralen Füllung. Text und Ton kommen vom Kern.
struct AufnahmeTimelineKopf: View {
    let text: String
    /// Der Ton der Stelle (`AufnahmeStellenTimeline.kopfFarbe`); nil = neutrale Füllung.
    let ton: Int?

    init(text: String, ton: Int?) {
        self.text = text
        self.ton = ton
    }

    init(timeline: AufnahmeStellenTimeline) {
        self.init(text: timeline.kopf, ton: timeline.kopfFarbe)
    }

    var body: some View {
        if !text.isEmpty {
            Text(text)
                .font(Schrift.abschnitt.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, Abstand.normal)
                .padding(.vertical, Abstand.winzig)
                .background(fuellung, in: Capsule())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(Bedienkennung.aufnahme("timeline_kopf"))
        }
    }

    private var fuellung: Color {
        if let ton { return KapitelFarbe.fuellung(ton) }
        return Farbe.fuellung.wert
    }
}

// MARK: - Groß

/// Die große Timeline: große Pillen mit Namen; der Zeiger lässt sich ziehen; Zoom 1×, 2×, 4×.
struct AufnahmeStellenGross: View {
    let timeline: AufnahmeStellenTimeline
    let zoom: Int
    /// Die Stelle wurde angetippt (der Zeiger springt an ihren Anfang).
    let stelleTipp: (AufnahmeStelle) -> Void
    /// Der Zeiger wird gezogen: die Stelle in Promille der ganzen Länge.
    let zeigerZiehen: (Int) -> Void
    let zoomWechsel: () -> Void

    @State private var breite: CGFloat = 300
    @State private var ziehAusschnitt: AufnahmeAusschnitt?

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            // Der Kopf der Timeline (D9): über Zeit und Zoom.
            AufnahmeTimelineKopf(timeline: timeline)
            HStack(spacing: Abstand.mittel) {
                Text("\(timeline.zeigerText) / \(timeline.gesamtText)")
                    .font(Schrift.beschriftung.font.monospacedDigit())
                    .foregroundStyle(Farbe.text.wert)
                    .accessibilityIdentifier(Bedienkennung.aufnahme("timeline_zeit"))
                Spacer(minLength: Abstand.mittel)
                zoomKnopf
            }
            VStack(alignment: .leading, spacing: Abstand.klein) {
                ForEach(Array(timeline.ebenen.enumerated()), id: \.offset) { _, ebene in
                    zeile(ebene)
                }
            }
            .overlay(alignment: .topLeading) { zeiger }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { breite = $0 })
            .simultaneousGesture(ziehen)
        }
        .padding(Abstand.normal)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.karte, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.aufnahme("timeline_gross"))
    }

    private var zoomKnopf: some View {
        Taste(haptik: .auswahl, aktion: zoomWechsel) {
            HStack(spacing: Abstand.klein) {
                Image(systemName: "plus.magnifyingglass")
                    .font(Schrift.symbol.font)
                Text(AufnahmeZoom.text(zoom))
                    .font(Schrift.chip.font)
            }
            .foregroundStyle(Farbe.text.wert)
            .padding(.horizontal, Abstand.normal)
            .frame(minHeight: Mass.tippMin)
            .contentShape(Capsule())
        }
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityLabel("Zoom \(AufnahmeZoom.text(zoom))")
        .accessibilityIdentifier(Bedienkennung.aufnahme("zoom"))
    }

    private var ausschnitt: (von: Int, bis: Int) {
        if let frei = ziehAusschnitt { return (frei.von, frei.bis) }
        return AufnahmeZoom.ausschnitt(stufe: zoom, zeigerPromille: timeline.zeigerPromille)
    }

    private func zeile(_ ebene: [AufnahmeStelle]) -> some View {
        ZStack(alignment: .leading) {
            ForEach(ebene, id: \.id) { stelle in
                if let spanne = AufnahmeZoom.spanne(
                    vonPromille: stelle.vonPromille, bisPromille: stelle.bisPromille, ausschnitt: ausschnitt)
                {
                    let anteil = CGFloat(spanne.bis - spanne.von)
                    pille(stelle)
                        .frame(width: max(Mass.zeigerBreite * 2, breite * anteil - Abstand.winzig), height: Mass.tippMin)
                        .offset(x: breite * CGFloat(spanne.von))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Mass.tippMin)
    }

    /// Eine Pille: Füllung = Farbe des Kapitels, Rand = Stand, weißer Rand = aktiv. Ein festgehaltener Take trägt ein Schloss
    /// (Szene und Abschnitte); eine Szene mit mehr Zeit trägt „+0:05“.
    private func pille(_ stelle: AufnahmeStelle) -> some View {
        let form = RoundedRectangle(cornerRadius: Radius.plakette, style: .continuous)
        return Taste(haptik: .auswahl, aktion: { stelleTipp(stelle) }) {
            HStack(spacing: Abstand.klein) {
                Text(stelle.name)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                if stelle.fixiert && stelle.ebene == .szene {
                    Image(systemName: "lock.fill")
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.text.wert)
                        .accessibilityHidden(true)
                }
                if let zusatz = stelle.zugabeText {
                    Text(zusatz)
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, Abstand.mittel)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(KapitelFarbe.fuellung(stelle.knoten.farbe), in: form)
            .overlay {
                form.strokeBorder(
                    stelle.aktiv ? Farbe.text.wert : stelle.stand.randFarbe,
                    lineWidth: stelle.aktiv ? Mass.auswahlRahmen * 1.5 : Mass.auswahlRahmen)
            }
            .overlay {
                if stelle.gewaehlt && stelle.ebene == .szene {
                    form.inset(by: Mass.auswahlRahmen * 2)
                        .strokeBorder(Farbe.akzent.wert.opacity(0.6), lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(vorlesen(stelle))
        .accessibilityAddTraits(stelle.aktiv ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(Bedienkennung.aufnahme("stelle_" + stelle.id))
    }

    private func vorlesen(_ stelle: AufnahmeStelle) -> String {
        var teile = [stelle.ebene.wort, stelle.name, stelle.stand.wort]
        if stelle.fixiert { teile.append("Take festgehalten") }
        return teile.joined(separator: ", ")
    }

    // MARK: Zeiger

    /// Die senkrechte weiße Linie durch alle Ebenen.
    @ViewBuilder
    private var zeiger: some View {
        if let spanne = AufnahmeZoom.spanne(
            vonPromille: timeline.zeigerPromille, bisPromille: timeline.zeigerPromille, ausschnitt: ausschnitt)
        {
            Rectangle()
                .fill(Farbe.text.wert)
                .frame(width: Mass.zeigerBreite)
                .offset(x: breite * CGFloat(spanne.von) - Mass.zeigerBreite / 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Ziehen bewegt den Zeiger. Der Ausschnitt bleibt dabei stehen und springt erst beim Loslassen.
    private var ziehen: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { wert in
                let fest = ziehAusschnitt ?? AufnahmeAusschnitt(von: ausschnitt.von, bis: ausschnitt.bis)
                ziehAusschnitt = fest
                let anteil = breite > 0 ? Double(wert.location.x / breite) : 0
                zeigerZiehen(AufnahmeZoom.promille(anteil: anteil, ausschnitt: (fest.von, fest.bis)))
            }
            .onEnded { _ in ziehAusschnitt = nil }
    }
}

// MARK: - Eine Zelle (feste Größe)

/// Eine Zelle in den Rastern der Aufnahme (Wahl, Takes-Pop-up, Bildhilfen): immer gleich hoch, füllt ihre Spalte, der Text steht auf
/// einer Zeile und bricht nie um. Gewählt = Rahmen in der Akzentfarbe und volle Füllung.
struct AufnahmeZelle: View {
    let text: String
    var symbol: String?
    var gewaehlt = false
    var kennung: String
    var aktion: (() -> Void)?

    var body: some View {
        if let aktion {
            Taste(haptik: .auswahl, aktion: aktion) { inhalt }
                .accessibilityLabel(text)
                .accessibilityAddTraits(gewaehlt ? [.isSelected, .isButton] : .isButton)
                .accessibilityIdentifier(kennung)
        } else {
            inhalt
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(kennung)
        }
    }

    private var inhalt: some View {
        HStack(spacing: Abstand.klein) {
            if let symbol {
                Image(systemName: symbol)
                    .font(Schrift.symbol.font)
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(Schrift.chip.font)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundStyle(Farbe.text.wert)
        .padding(.horizontal, Abstand.mittel)
        .frame(maxWidth: .infinity)
        .frame(height: Mass.tippMin)
        .background(gewaehlt ? Farbe.auswahl.wert : Farbe.fuellung.wert, in: RoundedRectangle(cornerRadius: Radius.plakette, style: .continuous))
        .overlay {
            if gewaehlt {
                RoundedRectangle(cornerRadius: Radius.plakette, style: .continuous)
                    .strokeBorder(Farbe.akzent.wert, lineWidth: Mass.auswahlRahmen)
            }
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Der Bereich unter der großen Timeline

/// Unter der großen Timeline: die Szene am Zeiger mit ihren Takes (einen wählen, „gut“ / „teils gut“ / „schlecht“ setzen), ein Knopf
/// für Von–bis, mehr Zeit und Fixieren (Pop-up), und die Wahl, was als Nächstes gedreht wird: Nur diese Szene · Ab hier · Bereich ·
/// Alles am Stück. Die Wahl wird hier eingestellt, nicht in der Pille über dem Aufnahme-Knopf.
struct AufnahmeDetail: View {
    let szene: AufnahmeSzeneInfo
    let kopf: String
    let stelle: AufnahmeStelle?
    let auswahl: AufnahmeAuswahl
    /// „Alles am Stück · 4 Szenen · 1:56“ (vom Kern).
    let auswahlText: String
    let takeWaehlen: (Int) -> Void
    let bewerten: (AufnahmeBewertung) -> Void
    let wahl: (AufnahmeAuswahl.Art) -> Void
    let takeEinstellungen: () -> Void

    private let spalten = [GridItem(.flexible(), spacing: Abstand.mittel), GridItem(.flexible(), spacing: Abstand.mittel)]

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            kopfBlock
            takesBlock
            wahlBlock
        }
        .padding(Abstand.normal)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.karte, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.aufnahme("detail"))
    }

    private var kopfBlock: some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            Text(szene.titel)
                .font(Schrift.zeilenTitel.font)
                .foregroundStyle(Farbe.text.wert)
                .fixedSize(horizontal: false, vertical: true)
            Text([kopf, szene.dauerText, szene.takesText].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(Schrift.nebentext.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Takes

    @ViewBuilder
    private var takesBlock: some View {
        if !szene.takes.isEmpty {
            VStack(alignment: .leading, spacing: Abstand.mittel) {
                ForEach(szene.takes, id: \.nummer) { take in
                    takeZeile(take)
                }
                LazyVGrid(columns: spalten, spacing: Abstand.mittel) {
                    ForEach(AufnahmeBewertung.allCases, id: \.self) { art in
                        AufnahmeZelle(
                            text: art.wort, gewaehlt: szene.bewertung == art,
                            kennung: Bedienkennung.aufnahme("bewertung_" + art.rawValue), aktion: { bewerten(art) })
                    }
                    AufnahmeZelle(
                        text: "Von–bis · Zeit", symbol: "slider.horizontal.3",
                        kennung: Bedienkennung.aufnahme("take_einstellungen"), aktion: takeEinstellungen)
                }
            }
        }
    }

    /// Eine Zeile je Take, alle gleich hoch: „Take 2 · 0:15“ und die Bewertung; der Take, der gilt, hat den Rahmen.
    private func takeZeile(_ take: AufnahmeTakeZeile) -> some View {
        Taste(haptik: .auswahl, aktion: { takeWaehlen(take.nummer) }) {
            HStack(spacing: Abstand.mittel) {
                Text("Take \(take.nummer)")
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                Text(take.dauerText)
                    .font(Schrift.nebentext.font.monospacedDigit())
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let bewertung = take.bewertung {
                    AufnahmeBewertungsZeichen(bewertung: bewertung)
                }
            }
            .padding(.horizontal, Abstand.mittel)
            .frame(maxWidth: .infinity)
            .frame(height: Mass.tippMin)
            .background(
                take.gewaehlt ? Farbe.auswahl.wert : Farbe.fuellung.wert,
                in: RoundedRectangle(cornerRadius: Radius.plakette, style: .continuous))
            .overlay {
                if take.gewaehlt {
                    RoundedRectangle(cornerRadius: Radius.plakette, style: .continuous)
                        .strokeBorder(Farbe.akzent.wert, lineWidth: Mass.auswahlRahmen)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(take.bewertung.map { "Take \(take.nummer), \($0.wort)" } ?? "Take \(take.nummer)")
        .accessibilityAddTraits(take.gewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(Bedienkennung.aufnahme("take_" + String(take.nummer)))
    }

    // MARK: Was als Nächstes gedreht wird

    private var wahlBlock: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            Text("Als Nächstes drehen")
                .font(Schrift.nebentext.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: spalten, spacing: Abstand.mittel) {
                ForEach(AufnahmeAuswahl.Art.allCases, id: \.self) { art in
                    AufnahmeZelle(
                        text: art.wort, gewaehlt: auswahl.art == art,
                        kennung: Bedienkennung.aufnahme("wahl_" + art.rawValue), aktion: { wahl(art) })
                }
            }
            Text(auswahlText)
                .font(Schrift.nebentext.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityIdentifier(Bedienkennung.aufnahme("wahl_text"))
        }
    }
}

// MARK: - Das Pop-up zum Take: Von–bis, mehr Zeit, Fixieren

/// Das Pop-up zum Take, der gilt: alles in einem festen Raster aus gleich großen Zellen (zwei Spalten, jede Zelle gleich hoch, nichts
/// bricht um). Oben die beiden Werte „Von“ und „Bis“, darunter je Wert ein Schritt zurück und vor (eine Sekunde), dann die Zeit der
/// Szene („mehr“ und „weniger“, in Schritten) und „Fixieren“. Die Zahlen und Grenzen kommen vom Kern (`AufnahmeTakes`, `AufnahmeZugabe`).
struct AufnahmeTakesPopup: View {
    let szene: AufnahmeSzeneInfo
    let take: AufnahmeTakeEingabe?
    /// Die Zugabe der Szene in Millisekunden.
    let zugabeMs: Int
    let kante: (AufnahmeTakeKante, Int) -> Void
    let mehrZeit: (Int) -> Void
    let fixieren: () -> Void
    let schliessen: () -> Void

    private let spalten = [GridItem(.flexible(), spacing: Abstand.mittel), GridItem(.flexible(), spacing: Abstand.mittel)]

    var body: some View {
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { schliessen() }
                .accessibilityHidden(true)
            karte
                .frame(maxWidth: Mass.aufnahmeInfoBreite)
                .padding(.horizontal, Abstand.seite)
                .padding(.vertical, Abstand.gross)
                .transition(Bewegung.vonUnten)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.aufnahme("take_popup"))
    }

    private var karte: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            HStack(spacing: Abstand.mittel) {
                Text(take.map { "Take \($0.nummer) · " + szene.titel } ?? szene.titel)
                    .font(Schrift.abschnitt.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Abstand.mittel)
                Taste(haptik: .leicht, aktion: schliessen) {
                    Image(systemName: "xmark")
                        .font(Schrift.symbol.font)
                        .foregroundStyle(Farbe.text.wert)
                        .frame(width: Mass.tippMin, height: Mass.tippMin)
                        .contentShape(Circle())
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Schließen")
                .accessibilityIdentifier(Bedienkennung.aufnahme("take_popup_zu"))
            }
            LazyVGrid(columns: spalten, spacing: Abstand.mittel) {
                AufnahmeZelle(text: "Von " + (take.map { DauerText.uhr(ms: $0.vonMs) } ?? "–"), kennung: Bedienkennung.aufnahme("take_von"))
                AufnahmeZelle(text: "Bis " + (take.map { DauerText.uhr(ms: $0.endeMs) } ?? "–"), kennung: Bedienkennung.aufnahme("take_bis"))
                schritt("Von −1 s", "minus", .von, -1)
                schritt("Bis −1 s", "minus", .bis, -1)
                schritt("Von +1 s", "plus", .von, 1)
                schritt("Bis +1 s", "plus", .bis, 1)
                AufnahmeZelle(
                    text: zugabeText, symbol: "plus.circle", kennung: Bedienkennung.aufnahme("mehr_zeit"),
                    aktion: { mehrZeit(AufnahmeZugabe.schrittMs) })
                AufnahmeZelle(
                    text: "Weniger Zeit", symbol: "minus.circle", kennung: Bedienkennung.aufnahme("weniger_zeit"),
                    aktion: { mehrZeit(-AufnahmeZugabe.schrittMs) })
                AufnahmeZelle(
                    text: take?.fixiert == true ? "Fixiert" : "Fixieren", symbol: take?.fixiert == true ? "lock.fill" : "lock",
                    gewaehlt: take?.fixiert == true, kennung: Bedienkennung.aufnahme("fixieren"), aktion: fixieren)
                AufnahmeZelle(text: "Fertig", kennung: Bedienkennung.aufnahme("take_popup_fertig"), aktion: schliessen)
            }
        }
        .padding(Abstand.rand)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.karte, style: .continuous))
        .accessibilityAddTraits(.isModal)
    }

    private var zugabeText: String {
        ["Mehr Zeit", AufnahmeZugabe.text(ms: zugabeMs)].compactMap { $0 }.joined(separator: " ")
    }

    private func schritt(_ text: String, _ symbol: String, _ seite: AufnahmeTakeKante, _ schritte: Int) -> some View {
        AufnahmeZelle(
            text: text, symbol: symbol, kennung: Bedienkennung.aufnahme("kante_" + seite.rawValue + (schritte < 0 ? "_minus" : "_plus")),
            aktion: { kante(seite, schritte) })
    }
}
