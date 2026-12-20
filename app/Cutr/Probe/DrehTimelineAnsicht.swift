import SwiftUI
import DrehKern

// Auftrag DA12: die freie Timeline der Dreh-Seite. Sie zeichnet, was der Kern baut: die Reihen Kapitel · Szene · Abschnitt aus
// `GrosseTimeline` (DA08), die Takes an den Pillen, den Zeiger und – wenn „Takes von selbst erkennen“ an ist – die Chips der Takes
// der laufenden Aufnahme (fest oder vorläufig, DA12 `ErkennungsAnzeige`). Zwei Finger zoomen um die Stelle zwischen den Fingern,
// ein Finger schiebt, ein Doppeltipp auf eine Pille füllt die Breite mit ihr. Beim Dreh läuft der Ausschnitt mit dem Zeiger mit;
// wer die Timeline berührt, schaut nur, und 3 s nach dem Loslassen läuft sie wieder mit (`TimelineMitlauf`). Die Ansicht rechnet
// nichts: Ausschnitt, Breiten, Zoom-Grenzen, Inhalt der Pille und Mitlaufen kommen aus dem Kern (`TimelineAusschnitt`,
// `PillenInhalt`, `TimelineMitlauf`).

/// Was die freie Timeline zum Zeichnen braucht.
struct DrehTimelineDaten {
    /// Die Timeline mit Zeiger und den Chips der Erkennung (Kern: `DrehSeite.timelineStand`).
    var stand: DrehTimelineStand
    /// Es wird aufgenommen: Der Ausschnitt läuft mit.
    var aufnahmeLaeuft: Bool
    /// „Takes von selbst erkennen“ ist an.
    var erkennungAn: Bool
    /// Ein Tipp auf eine Pille während der Aufnahme: Es geht dort weiter (Kern: `DrehSteuerung.pille`).
    var pille: (GrossePille) -> Void = { _ in }
    /// Nur für die Bilder: Punkte je Sekunde und die Stelle (ms) in der Mitte; nil = ganz herausgezoomt.
    var zoomPunkte: Double?
    var zoomUmMs: Int?
}

struct DrehTimelineAnsicht: View {
    let daten: DrehTimelineDaten
    /// Groß: Pillen mit Namen und Take-Zahl, Chips darunter. Klein: dünne Pillen.
    let gross: Bool
    /// Wo der Zeiger steht, wenn nicht aufgenommen wird (die Stelle, an der das Drehen beginnt).
    let ruhigerZeigerMs: Int?
    /// Der Kopf mit den drei Bereich-Pillen und dem Take (derselbe wie bei der Probe); nil = keiner.
    let kopf: AnyView?
    /// Ein Tipp auf eine Pille (die Seite entscheidet, was er tut).
    let pilleTipp: (GrossePille) -> Void

    @State private var breite: CGFloat = 300
    /// Was der Nutzer eingestellt hat (Zoom und Verschiebung); nil = noch nichts angefasst.
    @State private var ausschnitt: TimelineAusschnitt?
    @State private var mitlauf = TimelineMitlauf()
    @State private var zieht = false
    @State private var zoomt = false
    @State private var letzteZugweite: CGFloat = 0
    @State private var letzteVergroesserung: CGFloat = 1

    /// Die Uhr der Seite für das Mitlaufen (nur Abstände zählen).
    private var jetztMs: Int { Int(ProcessInfo.processInfo.systemUptime * 1000) }

    private var zeilenHoehe: CGFloat { gross ? Mass.tippMin : Mass.stelleDuenn }

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            if let kopf {
                kopf
            }
            if daten.aufnahmeLaeuft {
                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                    reihen
                }
            } else {
                reihen
            }
            if gross, !daten.stand.anzeige.chips.isEmpty {
                chips
            }
        }
        .padding(Abstand.normal)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.karte, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.aufnahme(gross ? "timeline_gross" : "timeline"))
        .onChange(of: daten.aufnahmeLaeuft) { _, laeuft in
            if laeuft { mitlauf.zuruecksetzen() }
        }
    }

    // MARK: Ausschnitt (alles Rechnen im Kern)

    /// Der Ausschnitt ohne Mitlaufen: was der Nutzer eingestellt hat, sonst ganz herausgezoomt (für die Bilder: der Zoom aus den Daten).
    private func basis(_ breitePt: Double) -> TimelineAusschnitt {
        let gesamt = daten.stand.timeline.gesamtMs
        if let ausschnitt { return ausschnitt.angepasst(gesamtMs: gesamt, breitePt: breitePt) }
        var neu = TimelineAusschnitt(gesamtMs: gesamt, breitePt: breitePt)
        if let punkte = daten.zoomPunkte {
            neu = neu.gezoomt(auf: punkte, fokusPt: 0)
            if let ms = daten.zoomUmMs {
                neu = neu.zeigend(ms: ms, anteil: TimelineMass.mitlaufZeigerAnteil)
            }
        }
        return neu
    }

    /// Der Ausschnitt, den die Seite jetzt zeigt (beim Mitlaufen mit dem Zeiger in der Mitte).
    private func gezeigt(_ breitePt: Double, jetzt: Int) -> TimelineAusschnitt {
        mitlauf.ausschnitt(
            basis(breitePt), zeigerMs: daten.stand.zeigerMs, jetztMs: jetzt, aufnahmeLaeuft: daten.aufnahmeLaeuft)
    }

    private var zeigerMs: Int? { daten.stand.zeigerMs ?? ruhigerZeigerMs }

    // MARK: Reihen

    private var reihen: some View {
        let jetzt = jetztMs
        let sicht = gezeigt(Double(breite), jetzt: jetzt)
        let aktiv = zeigerMs.map { daten.stand.timeline.aktiv(bei: $0) } ?? []
        return VStack(alignment: .leading, spacing: Abstand.klein) {
            ForEach(Array(daten.stand.timeline.reihen.enumerated()), id: \.offset) { _, reihe in
                if !reihe.pillen.isEmpty {
                    zeile(reihe, sicht: sicht, aktiv: aktiv)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topLeading) { zeiger(sicht: sicht) }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { breite = $0 })
        .contentShape(Rectangle())
        .simultaneousGesture(ziehen)
        .simultaneousGesture(zoomen)
    }

    private func zeile(_ reihe: GrosseReihe, sicht: TimelineAusschnitt, aktiv: Set<Kennung>) -> some View {
        ZStack(alignment: .leading) {
            ForEach(reihe.sichtbar(in: sicht), id: \.id) { pille in
                pilleAnsicht(pille, sicht: sicht, aktiv: aktiv.contains(pille.id))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: zeilenHoehe)
        .clipped()
    }

    private func pilleAnsicht(_ pille: GrossePille, sicht: TimelineAusschnitt, aktiv: Bool) -> some View {
        let abstand = Double(Abstand.winzig)
        let breitePt = max(Double(Mass.zeigerBreite) * 2, sicht.breite(vonMs: pille.vonMs, bisMs: pille.bisMs) - abstand)
        let x = sicht.x(ms: Double(pille.vonMs))
        let vorlaeufig = daten.stand.anzeige.vorlaeufigePillen.contains(pille.id)
        let form = RoundedRectangle(cornerRadius: gross ? Radius.plakette : zeilenHoehe / 2, style: .continuous)
        let rand = aktiv ? Farbe.text.wert : pille.stand.randFarbe
        let strich = StrokeStyle(lineWidth: gross ? Mass.auswahlRahmen : 1, dash: vorlaeufig ? [5, 4] : [])
        return ZStack(alignment: .leading) {
            form.fill(KapitelFarbe.fuellung(pille.farbe, ebene: pille.ebene))
            if gross {
                inhalt(pille.inhalt(breitePt: breitePt))
                    .padding(.horizontal, Abstand.klein)
            }
        }
        .frame(width: CGFloat(breitePt), height: zeilenHoehe)
        .opacity(gross || !vorlaeufig ? 1 : 0.6)
        .overlay { form.strokeBorder(rand, style: strich) }
        .overlay(alignment: .topLeading) {
            if gross && pille.zeigtSollMarke {
                // Das Soll-Ende der Pille (Plan), wenn sie kürzer oder länger gedreht wurde.
                Rectangle()
                    .fill(Farbe.nebentext.wert)
                    .frame(width: Mass.zeigerBreite, height: zeilenHoehe / 2)
                    .offset(x: CGFloat(sicht.x(ms: Double(pille.sollEndeMs)) - x))
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .offset(x: CGFloat(x))
        .onTapGesture(count: 2) { fuellen(pille) }
        .onTapGesture { pilleTipp(pille) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(vorlesen(pille, vorlaeufig: vorlaeufig))
        .accessibilityAddTraits(aktiv ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction { pilleTipp(pille) }
        .accessibilityIdentifier(Bedienkennung.aufnahme("stelle_" + pille.id.text))
    }

    @ViewBuilder
    private func inhalt(_ was: PillenInhalt) -> some View {
        switch was {
        case .leer:
            EmptyView()
        case .nummer(let nummer):
            Text(nummer)
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
        case .name(let name):
            Text(name)
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
        case .nameMitTakes(let name, let takes):
            HStack(spacing: Abstand.klein) {
                Text(name)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                Text(String(takes))
                    .font(Schrift.chip.font)
                    .foregroundStyle(Farbe.text.wert)
                    .padding(.horizontal, Abstand.klein)
                    .background(Farbe.fuellung.wert, in: Capsule())
            }
        }
    }

    private func vorlesen(_ pille: GrossePille, vorlaeufig: Bool) -> String {
        var teile = [pille.nummer + " " + pille.name, pille.stand.wort]
        if pille.takes > 0 { teile.append(String(pille.takes) + " Takes") }
        if vorlaeufig { teile.append(DrehSeite.vorlaeufigWort) }
        return teile.joined(separator: ", ")
    }

    // MARK: Zeiger

    /// Die senkrechte Linie durch alle Reihen, wenn die Stelle im sichtbaren Teil liegt.
    @ViewBuilder
    private func zeiger(sicht: TimelineAusschnitt) -> some View {
        if let ms = zeigerMs {
            let x = sicht.x(ms: Double(ms))
            if x >= 0 && x <= sicht.breitePt {
                Rectangle()
                    .fill(Farbe.text.wert)
                    .frame(width: Mass.zeigerBreite)
                    .offset(x: CGFloat(x) - Mass.zeigerBreite / 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    // MARK: Chips der Erkennung

    /// Die Takes der laufenden Aufnahme: fest (Haken) oder vorläufig (gestrichelt), mit dem Namen der Stelle.
    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Abstand.klein) {
                ForEach(daten.stand.anzeige.chips, id: \.takeId) { chip in
                    chipAnsicht(chip)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .accessibilityIdentifier(Bedienkennung.aufnahme("erkennung_chips"))
    }

    private func chipAnsicht(_ chip: ErkennungsChip) -> some View {
        HStack(spacing: Abstand.klein) {
            Image(systemName: chip.fest ? "checkmark.circle.fill" : "circle.dotted")
                .font(Schrift.symbol.font)
                .foregroundStyle(chip.fest ? StandFarbe.erledigt.wert : StandFarbe.dran.wert)
                .accessibilityHidden(true)
            Text(chip.name)
                .font(Schrift.chip.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
            Text(chip.wort)
                .font(Schrift.nebentext.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .lineLimit(1)
        }
        .padding(.horizontal, Abstand.mittel)
        .padding(.vertical, Abstand.klein)
        .background(Farbe.fuellung.wert, in: Capsule())
        .overlay {
            Capsule().strokeBorder(
                chip.fest ? StandFarbe.erledigt.wert : StandFarbe.dran.wert,
                style: StrokeStyle(lineWidth: 1, dash: chip.fest ? [] : [4, 3]))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chip.name + ", " + chip.wort)
        .accessibilityIdentifier(Bedienkennung.aufnahme("chip_" + chip.takeId.text))
    }

    // MARK: Gesten

    /// Eine Berührung beginnt: Der Ausschnitt, den man gerade sieht, bleibt stehen, und das Mitlaufen pausiert.
    private func beruehrungBeginnt() {
        if !zieht && !zoomt {
            ausschnitt = gezeigt(Double(breite), jetzt: jetztMs)
            mitlauf.beruehrungBeginnt()
        }
    }

    private func beruehrungEndet() {
        if !zieht && !zoomt {
            mitlauf.beruehrungEndet(jetztMs: jetztMs)
        }
    }

    /// Ein Finger schiebt den Ausschnitt nach links oder rechts.
    private var ziehen: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { wert in
                if !zieht {
                    beruehrungBeginnt()
                    zieht = true
                    letzteZugweite = 0
                }
                let schritt = wert.translation.width - letzteZugweite
                letzteZugweite = wert.translation.width
                ausschnitt = basis(Double(breite)).gescrollt(um: Double(-schritt))
            }
            .onEnded { _ in
                zieht = false
                beruehrungEndet()
            }
    }

    /// Zwei Finger zoomen um die Stelle, an der sie beginnen.
    private var zoomen: some Gesture {
        MagnifyGesture()
            .onChanged { wert in
                if !zoomt {
                    beruehrungBeginnt()
                    zoomt = true
                    letzteVergroesserung = 1
                }
                let faktor = wert.magnification / letzteVergroesserung
                letzteVergroesserung = wert.magnification
                let fokus = Double(wert.startAnchor.x) * Double(breite)
                ausschnitt = basis(Double(breite)).gezoomt(faktor: Double(faktor), fokusPt: fokus)
            }
            .onEnded { _ in
                zoomt = false
                letzteVergroesserung = 1
                beruehrungEndet()
            }
    }

    /// Doppeltipp auf eine Pille: Sie füllt die Breite.
    private func fuellen(_ pille: GrossePille) {
        let jetzt = jetztMs
        ausschnitt = gezeigt(Double(breite), jetzt: jetzt).gefuellt(vonMs: pille.vonMs, bisMs: pille.bisMs)
        mitlauf.beruehrungBeginnt()
        mitlauf.beruehrungEndet(jetztMs: jetzt)
    }
}
