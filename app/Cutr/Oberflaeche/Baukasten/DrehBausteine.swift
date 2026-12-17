import SwiftUI
import DrehKern

// Auftrag D5, Punkt 6, D6, Punkt 6, und D8, Punkt 5: die Bausteine des Tabs Dreh als Arbeits-Dashboard.
// Die Bausteine rechnen nichts: Punkte je Tag (2 × 2, gewählt 3 × 3, „+N“ allein), fünf Stände, Verzug als Zusatz, Wochen- und
// Monatsfelder, verschobene Videos, Ring und Zahl je Format und alle Texte kommen aus dem Kern (`DrehUebersicht`, `FormatAktivitaet`,
// `FormatRing`, `RhythmusAnsicht`). Farben nur aus `Werte.swift`.

extension Mass {
    /// Höhe einer Spalte im Wochenstreifen (Wochentag, Zahl, Zeichen der Videos).
    static let wochenTagHoehe: CGFloat = 120
    /// Das Zeichen eines Videos im Wochenstreifen (drei nebeneinander passen in eine Spalte; das „!“ ist darauf noch zu lesen).
    static let wochenPunkt: CGFloat = 13
    /// Höhe eines Tags im Monat.
    static let monatsTagHoehe: CGFloat = 70
    /// Höhe der Zeile mit „Mo … So“ über dem Monat.
    static let kalenderKopfHoehe: CGFloat = 28
    /// Das kleine Zeichen unter der Zahl eines Tags (sichtbare Größe; die Tippfläche ist der ganze Tag).
    static let kleinPunkt: CGFloat = 12
    /// Der Kreis hinter der Zahl von heute.
    static let tagKreis: CGFloat = 32
    /// Das kleine rote Zeichen an der Zahl eines Tags im Verzug (dezent; das Video selbst trägt den roten Ring).
    static let verzugMarke: CGFloat = 7
    /// Der Ring eines Formats (Fläche des Zeichens, nicht die Tippfläche).
    static let formatRing: CGFloat = 64
    /// Strichstärke des Rings.
    static let formatRingDicke: CGFloat = 7
    /// Breite eines Platzes in der Reihe der Ringe (auf dem iPhone sind etwa vier zu sehen, der Rest liegt hinter dem Wischen).
    static let formatRingPlatz: CGFloat = 76
    /// Blasse Darstellung des ursprünglichen Tags eines verschobenen Videos.
    static let blass: Double = 0.4
    /// Strichstärke der Verbindung zum Post-Tag.
    static let verbindungDicke: CGFloat = 1.5
}

// MARK: - Gleich breite Reihe

/// Eine Reihe gleich breiter Kacheln: Jede ist so breit, als stünden `spalten` in der Reihe; eine Reihe mit weniger steht mittig.
/// So bekommt eine Reihe aus 2 Kacheln unter 3 Kacheln dieselbe Breite (5 → 3 + 2) und es bleibt keine einzelne Kachel am Rand.
struct GleichBreiteReihe: Layout {
    let spalten: Int
    let abstand: CGFloat

    private func kachelBreite(_ gesamt: CGFloat) -> CGFloat {
        let anzahl = CGFloat(max(spalten, 1))
        return max((gesamt - abstand * (anzahl - 1)) / anzahl, 0)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let gesamt = proposal.width ?? Mass.leisteBreite
        let breite = kachelBreite(gesamt)
        var hoehe: CGFloat = 0
        for ansicht in subviews {
            let groesse = ansicht.sizeThatFits(ProposedViewSize(width: breite, height: nil))
            hoehe = max(hoehe, groesse.height)
        }
        return CGSize(width: gesamt, height: hoehe)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let breite = kachelBreite(bounds.width)
        let anzahl = CGFloat(subviews.count)
        let belegt = anzahl * breite + abstand * max(anzahl - 1, 0)
        var links = bounds.minX + (bounds.width - belegt) / 2
        for ansicht in subviews {
            ansicht.place(
                at: CGPoint(x: links, y: bounds.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: breite, height: bounds.height))
            links += breite + abstand
        }
    }
}

// MARK: - Formate mit Aktivität

/// Die Format-Übersicht oben im Tab Dreh (D8): eine waagerechte Reihe von Ringen, ein Ring je Format. Der Ring hat die Farbe des
/// Formats, beginnt oben bei 12 Uhr (feine Marke) und füllt sich nach dem Takt; in der Mitte steht „2/3“ (oder die Videos dieser
/// Woche), darunter der Name und das Zeichen für das Bildformat; das Format, das zuletzt gedreht wurde, trägt einen feinen Strich
/// in seiner Farbe. Etwa vier sind zu sehen, der Rest liegt hinter dem Wischen. Keine Buchstaben-Kästchen. Antippen öffnet das Format.
/// Füllung, Zahl, Bildformat und „zuletzt dran“ kommen aus dem Kern (`FormatAktivitaet`, `FormatRing`).
struct FormatUebersicht: View {
    let aktivitaeten: [FormatAktivitaet]
    let oeffne: (FormatAktivitaet) -> Void

    var body: some View {
        Karte {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Abstand.mittel) {
                    ForEach(aktivitaeten, id: \.formatId) { aktiv in
                        ring(aktiv)
                    }
                }
                .padding(.horizontal, Abstand.rand)
                .padding(.vertical, Abstand.normal)
            }
            .accessibilityIdentifier(Bedienkennung.drehTab("formate"))
        }
    }

    private func ring(_ aktiv: FormatAktivitaet) -> some View {
        Taste(haptik: .leicht, stil: .zeile, aktion: { oeffne(aktiv) }) {
            VStack(spacing: Abstand.klein) {
                ZStack {
                    Circle()
                        .inset(by: Mass.formatRingDicke / 2)
                        .stroke(Farbe.fuellung.wert, lineWidth: Mass.formatRingDicke)
                    Circle()
                        .inset(by: Mass.formatRingDicke / 2)
                        .trim(from: 0, to: CGFloat(aktiv.fuellung))
                        .stroke(aktiv.farbe.wert, style: StrokeStyle(lineWidth: Mass.formatRingDicke, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                    Text(aktiv.zahl)
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, Mass.formatRingDicke)
                }
                .overlay(alignment: .top) {
                    // Die feine Marke bei 12 Uhr: Hier beginnt der Ring.
                    Capsule()
                        .fill(Farbe.text.wert)
                        .frame(width: Mass.verzugRing, height: Mass.formatRingDicke + Abstand.klein)
                        .offset(y: -Abstand.winzig)
                }
                .frame(width: Mass.formatRing, height: Mass.formatRing)
                Text(aktiv.name)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                if let bildformat = aktiv.bildformat {
                    BildformatZeichen(bildformat: bildformat)
                }
                Capsule()
                    .fill(aktiv.zuletztMarke == nil ? Color.clear : aktiv.farbe.wert)
                    .frame(width: Mass.formatRing / 2, height: Mass.verzugRing * 2)
            }
            .frame(width: Mass.formatRingPlatz, alignment: .top)
            .frame(minHeight: Mass.tippMin, alignment: .top)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aktiv.vorlesetext)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(Bedienkennung.drehTab("format_" + (aktiv.formatId?.text ?? "einzeln")))
    }
}

// MARK: - Kopf mit Blättern

/// Kopf einer Zeitspanne: ‹ Titel › und „Heute“. Der Titel kommt aus dem Kern; die Pfeile blättern eine Woche, einen Monat
/// oder ein Jahr (`RhythmusAnsicht.geblaettert`). „Heute“ steht nur, wenn man nicht schon dort ist.
struct ZeitraumKopf: View {
    let titel: String
    /// Die kleine Zeile unter dem Titel (Woche: „7.–13. Dez.“); nil = keine, dann steht der Titel allein.
    var untertitel: String? = nil
    let istHeute: Bool
    /// Bildet aus der Stelle („zurueck“, „weiter“, „heute“) die Kennung des Orts: `Bedienkennung.drehTab` oder `Bedienkennung.rhythmus`.
    let kennungen: (String) -> String
    let zurueck: () -> Void
    let weiter: () -> Void
    let heute: () -> Void

    var body: some View {
        let kennung = kennungen("heute")
        return HStack(spacing: Abstand.klein) {
            RundKnopf(symbol: "chevron.left", vorlesen: "Zurück", kennung: kennungen("zurueck"), aktion: zurueck)
            VStack(spacing: 0) {
                Text(titel)
                    .font((untertitel == nil ? Schrift.zeilenTitel : Schrift.abschnitt).font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let untertitel {
                    Text(untertitel)
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(untertitel.map { titel + ", " + $0 } ?? titel)
            .accessibilityAddTraits(.isHeader)
            RundKnopf(symbol: "chevron.right", vorlesen: "Weiter", kennung: kennungen("weiter"), aktion: weiter)
            if !istHeute {
                Chip("Heute", gewaehlt: false, aktion: heute)
                    .accessibilityIdentifier(kennung)
            }
        }
    }
}

// MARK: - Wochenstreifen

/// Die Woche als Streifen Mo–So: Zahl des Tags (heute mit Kreis), darunter ein Zeichen je Video (Regel im Kern: `TagesPunkte`: bis 4
/// Videos in 2 × 2; ab 5 oben genau zwei und darunter allein „+N“; der gewählte Tag bis 3 × 3, ab 10 zwei Reihen mit drei und „+N“).
/// Ein Video im Verzug zeigt weiter seinen Stand und trägt einen feinen roten Ring; der Tag trägt dazu eine kleine rote Marke an der
/// Zahl (heute auch für einen älteren Verzug). Antippen wählt den Tag; trägt er die Marke, springt die Wahl zum Soll-Tag des Videos
/// im Verzug. Unter dem Streifen steht einmal klein die Legende der fünf Stände und des Verzugs.
struct WochenStreifen: View {
    let woche: DrehUebersicht.Woche
    let gewaehlt: Kalendertag
    let waehle: (Kalendertag) -> Void
    /// Die Legende unter dem Streifen (nur im Tab Dreh).
    var mitLegende: Bool = false

    var body: some View {
        VStack(spacing: Abstand.normal) {
            HStack(spacing: 0) {
                ForEach(woche.tage, id: \.tag) { feld in
                    spalte(feld)
                }
            }
            if mitLegende { StaendeLegende() }
        }
        .dynamicTypeSize(...Werte.groessteSchriftLeiste)
    }

    private func spalte(_ feld: DrehUebersicht.TagesFeld) -> some View {
        let istGewaehlt = feld.tag == gewaehlt
        return Taste(haptik: .auswahl, stil: .zeile, aktion: {
            Bewegung.mit(.wechsel) { waehle(feld.verzugSprung ?? feld.tag) }
        }) {
            VStack(spacing: Abstand.klein) {
                Text(feld.wochentag)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                zahl(feld)
                TagesPunkteAnsicht(punkte: feld.punkte(gewaehlt: istGewaehlt), groesse: Mass.wochenPunkt)
                Spacer(minLength: 0)
            }
            .padding(.top, Abstand.mittel)
            .frame(maxWidth: .infinity)
            .frame(height: Mass.wochenTagHoehe)
            .background(
                istGewaehlt ? Farbe.fuellung.wert : Color.clear,
                in: RoundedRectangle(cornerRadius: Radius.kachelBild, style: .continuous))
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(vorlesen(feld))
        .accessibilityAddTraits(istGewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(Bedienkennung.drehTab("tag_" + String(feld.tag.tag)))
    }

    private func zahl(_ feld: DrehUebersicht.TagesFeld) -> some View {
        Text(feld.zahl)
            .font(Schrift.chip.font)
            .foregroundStyle(feld.istHeute ? Farbe.aufAkzent.wert : Farbe.text.wert)
            .frame(width: Mass.tagKreis, height: Mass.tagKreis)
            .background {
                if feld.istHeute { Circle().fill(Farbe.akzent.wert) }
            }
            .overlay(alignment: .topTrailing) {
                if feld.hatVerzug { VerzugMarke().offset(x: Abstand.klein, y: Abstand.klein) }
            }
    }

    private func vorlesen(_ feld: DrehUebersicht.TagesFeld) -> String {
        var teile = [KalenderText.wochentageLang[feld.tag.wochentag] + " " + String(feld.tag.tag) + "."]
        if feld.istHeute { teile.append("heute") }
        teile.append(feld.eintraege.isEmpty ? "nichts" : String(feld.eintraege.count) + " Videos")
        if feld.hatVerzug { teile.append("im Verzug") }
        return teile.joined(separator: ", ")
    }
}

// MARK: - Legende

/// Die Legende der fünf Stände und des Verzugs, einmal, klein: Zeichen und Wort in einer Zeile (bricht um, wenn der Platz nicht reicht).
/// Die Reihenfolge und die Wörter kommen aus dem Kern (`DrehUebersicht.legende`, `DrehZeichen.wort`, `DrehUebersicht.verzugWort`).
struct StaendeLegende: View {
    var body: some View {
        FlowReihe(abstand: Abstand.mittel) {
            ForEach(DrehUebersicht.legende, id: \.self) { zeichen in
                eintrag(wort: zeichen.wort) { StandPunkt(zeichen: zeichen, groesse: Mass.wochenPunkt) }
            }
            eintrag(wort: DrehUebersicht.verzugWort) {
                StandPunkt(zeichen: .geplant, verzug: true, groesse: Mass.wochenPunkt)
            }
        }
        .accessibilityIdentifier(Bedienkennung.drehTab("legende"))
    }

    private func eintrag<Zeichen: View>(wort: String, @ViewBuilder zeichen: () -> Zeichen) -> some View {
        HStack(spacing: Abstand.klein) {
            zeichen()
            Text(wort)
                .font(Schrift.nebentext.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Die kleine rote Marke an der Zahl eines Tags, an dem ein Video im Verzug liegt (der Verzug ist ein Zusatz, kein Stand).
struct VerzugMarke: View {
    var body: some View {
        Circle()
            .fill(StandFarbe.verzug.wert)
            .frame(width: Mass.verzugMarke, height: Mass.verzugMarke)
            .accessibilityHidden(true)
    }
}

/// Die Zeichen eines Tags in Reihen, wie sie der Kern verteilt (`TagesPunkte`): ein Zeichen je Video, ein Video im Verzug mit rotem
/// Ring, verschobene Videos blass; ab 5 Videos steht „+N“ allein in der letzten Reihe. Der Baustein rechnet nichts.
struct TagesPunkteAnsicht: View {
    let punkte: DrehUebersicht.TagesPunkte
    let groesse: CGFloat

    var body: some View {
        VStack(spacing: Abstand.winzig) {
            ForEach(Array(punkte.reihen.enumerated()), id: \.offset) { _, reihe in
                HStack(spacing: Abstand.winzig) {
                    ForEach(reihe, id: \.eintrag.video.id) { punkt in
                        StandPunkt(zeichen: punkt.eintrag.zeichen, verzug: punkt.eintrag.imVerzug, groesse: groesse)
                            .opacity(punkt.istBlass ? Mass.blass : 1)
                    }
                }
                .frame(height: groesse)
            }
            if let mehr = punkte.mehrText {
                Text(mehr)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(height: groesse)
            }
        }
    }
}

/// Reiht Kinder von links nach rechts und bricht in die nächste Zeile um, wenn die Breite nicht reicht (mittig je Zeile).
struct FlowReihe: Layout {
    let abstand: CGFloat

    private struct Linie { var stellen: [Int] = []; var breite: CGFloat = 0; var hoehe: CGFloat = 0 }

    private func zeilen(_ subviews: Subviews, breite: CGFloat) -> [Linie] {
        var liste: [Linie] = [Linie()]
        for stelle in subviews.indices {
            let groesse = subviews[stelle].sizeThatFits(.unspecified)
            let noetig = (liste[liste.count - 1].stellen.isEmpty ? 0 : abstand) + groesse.width
            if liste[liste.count - 1].breite + noetig > breite, !liste[liste.count - 1].stellen.isEmpty {
                liste.append(Linie())
            }
            let letzte = liste.count - 1
            liste[letzte].breite += (liste[letzte].stellen.isEmpty ? 0 : abstand) + groesse.width
            liste[letzte].hoehe = max(liste[letzte].hoehe, groesse.height)
            liste[letzte].stellen.append(stelle)
        }
        return liste
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let breite = proposal.width ?? Mass.leisteBreite
        let liste = zeilen(subviews, breite: breite)
        let hoehe = liste.reduce(CGFloat(0)) { $0 + $1.hoehe } + abstand * CGFloat(max(liste.count - 1, 0))
        return CGSize(width: breite, height: hoehe)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var oben = bounds.minY
        for zeile in zeilen(subviews, breite: bounds.width) {
            var links = bounds.minX + (bounds.width - zeile.breite) / 2
            for stelle in zeile.stellen {
                let groesse = subviews[stelle].sizeThatFits(.unspecified)
                subviews[stelle].place(at: CGPoint(x: links, y: oben), anchor: .topLeading, proposal: ProposedViewSize(groesse))
                links += groesse.width + abstand
            }
            oben += zeile.hoehe + abstand
        }
    }
}

// MARK: - Monat

/// Der Monat als Kalender: je Tag die Zahl und ein Zeichen je Video. Ein verschobenes Video steht an seinem ursprünglichen Tag
/// blass; eine sanfte gestrichelte Linie führt zum Tag, an dem es gepostet wurde. Antippen wählt den Tag.
struct MonatsKalender: View {
    let monat: DrehUebersicht.Monat
    let gewaehlt: Kalendertag
    let waehle: (Kalendertag) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { stelle in
                    Text(KalenderText.wochentage[stelle])
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: Mass.kalenderKopfHoehe)
            .accessibilityHidden(true)
            VStack(spacing: 0) {
                ForEach(Array(monat.wochen.enumerated()), id: \.offset) { _, woche in
                    HStack(spacing: 0) {
                        ForEach(woche, id: \.tag) { tag in
                            zelle(tag)
                        }
                    }
                }
            }
            .overlay { verbindungen }
        }
        .dynamicTypeSize(...Werte.groessteSchriftLeiste)
    }

    private func zelle(_ tag: DrehUebersicht.MonatsTag) -> some View {
        let istGewaehlt = tag.tag == gewaehlt
        return Taste(haptik: .auswahl, stil: .zeile, aktion: {
            Bewegung.mit(.wechsel) { waehle(tag.tag) }
        }) {
            VStack(spacing: Abstand.klein) {
                Text(tag.zahl)
                    .font(Schrift.chip.font)
                    .foregroundStyle(tag.istHeute ? Farbe.aufAkzent.wert : Farbe.text.wert)
                    .frame(width: Mass.tagKreis - Abstand.mittel, height: Mass.tagKreis - Abstand.mittel)
                    .background {
                        if tag.istHeute { Circle().fill(Farbe.akzent.wert) }
                    }
                    .overlay(alignment: .topTrailing) {
                        if tag.fehlt > 0 { VerzugMarke().offset(x: Abstand.klein, y: Abstand.klein) }
                    }
                TagesPunkteAnsicht(punkte: tag.punkte(gewaehlt: istGewaehlt), groesse: Mass.kleinPunkt)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: Mass.monatsTagHoehe)
            .background(
                istGewaehlt ? Farbe.fuellung.wert : Color.clear,
                in: RoundedRectangle(cornerRadius: Radius.kachelBild, style: .continuous))
            .opacity(tag.gehoertZuAnderemMonat ? Mass.blass : 1)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(vorlesen(tag))
        .accessibilityAddTraits(istGewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(Bedienkennung.drehTab("monat_tag_" + String(tag.tag.monat) + "_" + String(tag.tag.tag)))
    }

    private func vorlesen(_ tag: DrehUebersicht.MonatsTag) -> String {
        var teile = [String(tag.tag.tag) + ". " + KalenderText.monat(tag.tag.monat)]
        if tag.istHeute { teile.append("heute") }
        teile.append(tag.eintraege.isEmpty ? "nichts" : String(tag.eintraege.count) + " Videos")
        if tag.fehlt > 0 { teile.append("im Verzug") }
        if !tag.verschobene.isEmpty { teile.append("ein Video verschoben") }
        return teile.joined(separator: ", ")
    }

    // MARK: Verbindungen

    /// Die Mitte der Zeichen-Zeile eines Tags im Kalender; nil, wenn der Tag nicht sichtbar ist.
    private func punktPlatz(_ tag: Kalendertag, groesse: CGSize) -> CGPoint? {
        for (reihe, woche) in monat.wochen.enumerated() {
            guard let spalte = woche.firstIndex(where: { $0.tag == tag }) else { continue }
            let breite = groesse.width / 7
            let links = breite * (CGFloat(spalte) + 0.5)
            let oben = Mass.monatsTagHoehe * CGFloat(reihe) + (Mass.tagKreis - Abstand.mittel) + Abstand.klein + Mass.kleinPunkt / 2
            return CGPoint(x: links, y: oben)
        }
        return nil
    }

    private var verbindungen: some View {
        Canvas { zeichnung, groesse in
            for verbindung in monat.verbindungen {
                guard let von = punktPlatz(verbindung.von, groesse: groesse),
                    let nach = punktPlatz(verbindung.nach, groesse: groesse)
                else { continue }
                var weg = Path()
                weg.move(to: von)
                let steuer = CGPoint(x: (von.x + nach.x) / 2, y: min(von.y, nach.y) - Mass.monatsTagHoehe / 2)
                weg.addQuadCurve(to: nach, control: steuer)
                zeichnung.stroke(
                    weg, with: .color(Farbe.nebentext.wert.opacity(0.6)),
                    style: StrokeStyle(lineWidth: Mass.verbindungDicke, lineCap: .round, dash: [Mass.strich, Mass.strichLuecke]))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Video am Tag

/// Zeile eines Videos unter dem Streifen oder dem Kalender: Zeichen des Stands (bei Verzug mit rotem Ring), Titel, Folge-Kürzel in
/// der Farbe des Formats, das Zeichen für das Bildformat, darunter der Satz („seit 10 Tagen im Verzug“). Antippen öffnet das Video.
struct DrehVideoZeile: View {
    let eintrag: DrehEintrag
    let oeffne: () -> Void

    var body: some View {
        Taste(haptik: .leicht, stil: .zeile, aktion: oeffne) {
            Zeile(
                eintrag.video.titel,
                vorne: { StandPunkt(zeichen: eintrag.zeichen, verzug: eintrag.imVerzug) },
                unten: {
                    HStack(spacing: Abstand.mittel) {
                        if let folge = eintrag.folge {
                            FolgePlakette(plakette: folge, farbe: eintrag.formatFarbe ?? .grau)
                        }
                        BildformatZeichen(bildformat: eintrag.video.art.bildformat)
                        Nebentext(eintrag.untertext)
                    }
                },
                hinten: { ZeilenPfeil() })
        }
        .accessibilityIdentifier(Bedienkennung.video(kennung: eintrag.video.id.text))
    }
}

// MARK: - Neues Video: Format wählen

/// Ein Platz in der Format-Auswahl: kleines Bild, darunter der Name; das gewählte hat einen Rahmen im Akzent.
struct FormatWahlPlatz: View {
    let name: String
    let kennung: String
    let farbe: FormatFarbe
    let gewaehlt: Bool
    /// Breite des Bilds; nil = so breit wie die Spalte.
    var breite: CGFloat? = Mass.formatWahlBild.width
    let aktion: () -> Void

    var body: some View {
        Taste(haptik: gewaehlt ? nil : .auswahl, aktion: aktion) {
            VStack(alignment: .leading, spacing: Abstand.klein) {
                TitelBild(
                    farbe: farbe, radius: Radius.vorschau,
                    seitenverhaeltnis: Mass.formatWahlBild.width / Mass.formatWahlBild.height
                )
                .frame(minWidth: breite, maxWidth: breite ?? .infinity)
                .overlay {
                    if gewaehlt {
                        RoundedRectangle(cornerRadius: Radius.vorschau, style: .continuous)
                            .strokeBorder(Farbe.akzent.wert, lineWidth: Mass.auswahlRahmen)
                    }
                }
                Text(name)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(gewaehlt ? Farbe.text.wert : Farbe.nebentext.wert)
                    .lineLimit(1)
                    .frame(minWidth: breite, maxWidth: breite ?? .infinity, alignment: .leading)
            }
            .frame(minHeight: Mass.tippMin, alignment: .top)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(gewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(kennung)
    }
}

/// Die Wahl für ein neues Video: Formate als Raster (3 Spalten), darunter die zwei Wege „Direkt drehen“ und „Erst planen“.
/// Beides führt heute zum Blatt „Neues Video“ und dann zur Seite des Videos (ein eigenes Drehen aus dem Tab gibt es noch nicht).
struct NeuesVideoWahl: View {
    @Environment(AppZustand.self) private var zustand
    @State private var formatPlatz: Int?

    init(formatPlatz: Int? = nil) {
        _formatPlatz = State(initialValue: formatPlatz)
    }

    private var plaetze: [(name: String, formatId: Kennung?)] { zustand.neuesVideoPlaetze }

    private var gewaehlt: (name: String, formatId: Kennung?)? {
        guard let platz = formatPlatz, platz < plaetze.count else { return nil }
        return plaetze[platz]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.rand) {
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: Abstand.normal, alignment: .top), count: Mass.formatWahlSpalten),
                alignment: .leading, spacing: Abstand.normal
            ) {
                ForEach(Array(plaetze.enumerated()), id: \.offset) { platz, eintrag in
                    FormatWahlPlatz(
                        name: eintrag.name, kennung: Bedienkennung.drehFormat(kennung: eintrag.formatId?.text),
                        farbe: zustand.formatFarbe(eintrag.formatId), gewaehlt: formatPlatz == platz, breite: nil,
                        aktion: { Bewegung.mit(.wechsel) { formatPlatz = platz } })
                }
            }
            if let wahl = gewaehlt {
                VStack(spacing: Abstand.mittel) {
                    Knopf("Direkt drehen", symbol: "video") {
                        zustand.zeigeAnlegen(.video(formatId: wahl.formatId))
                    }
                    .accessibilityIdentifier(Bedienkennung.drehTab("direkt"))
                    Knopf("Erst planen", symbol: "list.bullet", art: .neben) {
                        zustand.zeigeAnlegen(.video(formatId: wahl.formatId))
                    }
                    .accessibilityIdentifier(Bedienkennung.drehTab("erst_planen"))
                }
            }
        }
    }
}

/// Das Blatt „Neues Video“ als ganze Seite (für den Katalog): Titel und die Wahl.
struct NeuesVideoWahlBlatt: View {
    let formatPlatz: Int?

    init(formatPlatz: Int? = nil) {
        self.formatPlatz = formatPlatz
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.rand) {
            Text("Neues Video")
                .font(Schrift.abschnitt.font)
                .foregroundStyle(Farbe.text.wert)
                .accessibilityAddTraits(.isHeader)
            Nebentext("In welchem Format?")
            NeuesVideoWahl(formatPlatz: formatPlatz)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Abstand.seite)
        .padding(.top, Abstand.gross)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Farbe.hintergrund.wert)
    }
}
