import SwiftUI
import DrehKern

// Auftrag D5, Punkt 6, D6, Punkt 6, und D8, Punkt 5: die Bausteine des Tabs Dreh als Arbeits-Dashboard.
// D9: Die Bausteine rechnen nichts: Punkte je Tag (immer 2 × 2, „+N“ allein), fünf Zeichen (Verzug ist eines davon), Wochen- und
// Monatsfelder, verschobene Videos, Ring und Zahl je Format und alle Texte kommen aus dem Kern (`DrehUebersicht`, `FormatAktivitaet`,
// `FormatRing`, `RhythmusAnsicht`). Farben nur aus `Werte.swift`.
// D10: Der Tab Dreh ist eine feste Fläche (`DrehFlaeche`): Wochenstreifen und Monat nehmen ihre Höhe von der Seite, die Liste des Tags
// hat knappe Zeilen von genau `DrehFlaeche.zeilenHoehe`. Im Ring steht die Zahl groß und darunter klein „von 3“ (`ringText`); das
// Zeichen Hochkant/Quer steht bei Formaten nicht mehr. Das Blatt „Neues Video“ zeigt die Felder aus `NeuesVideoFeld`.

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
    /// Das kleine rote Zeichen an der Zahl eines Tags im Verzug (dezent; das Video selbst trägt den roten Punkt).
    static let verzugMarke: CGFloat = 7
    /// Der Ring eines Formats (Fläche des Zeichens, nicht die Tippfläche). D12: größer, damit „von 3“ den Ring nicht berührt.
    static let formatRing: CGFloat = 78
    /// Strichstärke des Rings.
    static let formatRingDicke: CGFloat = 7
    /// Das Feld für Zahl und „von x“ im Ring: das Quadrat, das ganz in den inneren Kreis passt (Innen-Durchmesser 64 · 0,7).
    static let formatRingInnen: CGFloat = 44
    /// Breite eines Platzes in der Reihe der Ringe (auf dem iPhone sind gut drei zu sehen, der Rest liegt hinter dem Wischen).
    static let formatRingPlatz: CGFloat = 92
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

/// Die Format-Übersicht oben im Tab Dreh (D9, D10): oben der Kopf der Woche (‹ KW 51 › mit der Spanne), darunter eine waagerechte,
/// wischbare Reihe von Ringen, ein Ring je Format, für genau diese Woche. Der Ring hat die Farbe des Formats, sein Füll-Bogen beginnt
/// um 12 Uhr und hat runde Enden (das runde Ende ist die Marke des Anfangs); in der Mitte steht groß „2“ und klein „von 3“ (D10; D12: im Quadrat innerhalb des Rings, Name fett 17;
/// `FormatAktivitaet.ringText`), darunter der Name. Etwa vier sind zu sehen, der Rest liegt hinter dem Wischen; die Reihe läuft
/// an beiden Rändern weich aus (`.weicheKanten()`). Antippen öffnet das Format.
/// Füllung und Text kommen aus dem Kern (`FormatAktivitaet`, `FormatRing`).
struct FormatUebersicht<Kopf: View>: View {
    let aktivitaeten: [FormatAktivitaet]
    let kopf: Kopf
    let oeffne: (FormatAktivitaet) -> Void

    init(aktivitaeten: [FormatAktivitaet], @ViewBuilder kopf: () -> Kopf, oeffne: @escaping (FormatAktivitaet) -> Void) {
        self.aktivitaeten = aktivitaeten
        self.kopf = kopf()
        self.oeffne = oeffne
    }

    var body: some View {
        Karte {
            // Ein Teil der Karte (ohne Trennlinie zwischen Kopf und Ringen): Der Kopf gehört zu den Ringen.
            VStack(spacing: 0) {
                kopf
                    .padding(.horizontal, Abstand.normal)
                    .padding(.top, Abstand.normal)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: Abstand.mittel) {
                        ForEach(aktivitaeten, id: \.formatId) { aktiv in
                            ring(aktiv)
                        }
                    }
                    // So breit wie die weiche Kante: In Ruhe steht der erste Ring ganz im Klaren.
                    .padding(.horizontal, Mass.weicheKante)
                    .padding(.top, Abstand.mittel)
                    .padding(.bottom, Abstand.rand)
                }
                .weicheKanten()
                .accessibilityIdentifier(Bedienkennung.drehTab("formate"))
            }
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
                        .stroke(aktiv.farbe.wert, style: StrokeStyle(lineWidth: Mass.formatRingDicke, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(aktiv.ringText.gross)
                            .font(Schrift.zahl.font)
                            .foregroundStyle(Farbe.text.wert)
                            .contentTransition(.numericText())
                        Text(aktiv.ringText.klein)
                            .font(Schrift.beschriftung.font)
                            .foregroundStyle(Farbe.nebentext.wert)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    // D12: Zahl und „von x“ bleiben im Quadrat innerhalb des Rings und berühren ihn nie.
                    .frame(width: Mass.formatRingInnen, height: Mass.formatRingInnen)
                }
                .frame(width: Mass.formatRing, height: Mass.formatRing)
                .dynamicTypeSize(...Werte.groessteSchriftLeiste)
                // D12: Der Name ist der Titel des Rings – fett und größer (Zeilen-Titel 17).
                Text(aktiv.name)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity)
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
/// oder ein Jahr (`RhythmusAnsicht.geblaettert`). „Heute“ steht nur, wenn man nicht schon dort ist. D10: symmetrisch – ‹ und ›
/// je 44 pt außen, Titel und „Heute“ zusammen in der Mitte.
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
            HStack(spacing: Abstand.mittel) {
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
                            .minimumScaleFactor(0.8)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(untertitel.map { titel + ", " + $0 } ?? titel)
                .accessibilityAddTraits(.isHeader)
                if !istHeute {
                    Chip("Heute", gewaehlt: false, aktion: heute)
                        .fixedSize()
                        .accessibilityIdentifier(kennung)
                }
            }
            .frame(maxWidth: .infinity)
            RundKnopf(symbol: "chevron.right", vorlesen: "Weiter", kennung: kennungen("weiter"), aktion: weiter)
        }
    }
}

// MARK: - Wochenstreifen

/// Die Woche als Streifen Mo–So: Zahl des Tags (heute mit Kreis), darunter ein Zeichen je Video (Regel im Kern: `TagesPunkte`: bis 4
/// Videos in 2 × 2; ab 5 oben genau zwei und darunter allein „+N“). Auch der gewählte Tag bleibt bei 2 × 2 (Auftrag D9): alle Zeichen
/// stehen erst in der Liste des geöffneten Tags. Ein Video im Verzug ist ein roter Punkt; der Tag trägt dazu eine kleine rote Marke an
/// der Zahl (heute auch für einen älteren Verzug). Antippen wählt den Tag; trägt er die Marke, springt die Wahl zum Soll-Tag des Videos
/// im Verzug. Was die Zeichen bedeuten, steht im ⓘ-Pop-up der Seite, nicht hier.
struct WochenStreifen: View {
    let woche: DrehUebersicht.Woche
    let gewaehlt: Kalendertag
    /// Höhe einer Spalte (D10: im Tab Dreh knapper, damit die feste Fläche passt).
    var hoehe: CGFloat = Mass.wochenTagHoehe
    let waehle: (Kalendertag) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(woche.tage, id: \.tag) { feld in
                spalte(feld)
            }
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
                TagesPunkteAnsicht(punkte: feld.punkte(), groesse: Mass.wochenPunkt)
                Spacer(minLength: 0)
            }
            .padding(.top, Abstand.mittel)
            .frame(maxWidth: .infinity)
            .frame(height: hoehe)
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

// MARK: - Verzug und Zeichen

/// Die kleine rote Marke an der Zahl eines Tags, an dem ein Video im Verzug liegt (Woche und Monat; das Video selbst trägt den roten Punkt).
struct VerzugMarke: View {
    var body: some View {
        Circle()
            .fill(StandFarbe.verzug.wert)
            .frame(width: Mass.verzugMarke, height: Mass.verzugMarke)
            .accessibilityHidden(true)
    }
}

/// Die Zeichen eines Tags in Reihen, wie sie der Kern verteilt (`TagesPunkte`): ein Zeichen je Video (Verzug = roter Punkt),
/// verschobene Videos blass; ab 5 Videos steht „+N“ allein in der letzten Reihe. Der Baustein rechnet nichts.
struct TagesPunkteAnsicht: View {
    let punkte: DrehUebersicht.TagesPunkte
    let groesse: CGFloat

    var body: some View {
        VStack(spacing: Abstand.winzig) {
            ForEach(Array(punkte.reihen.enumerated()), id: \.offset) { _, reihe in
                HStack(spacing: Abstand.winzig) {
                    ForEach(reihe, id: \.eintrag.video.id) { punkt in
                        StandPunkt(zeichen: punkt.eintrag.zeichen, groesse: groesse)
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
    /// Höhe eines Tags (D10: im Tab Dreh knapper, damit die feste Fläche passt).
    var tagHoehe: CGFloat = Mass.monatsTagHoehe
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
                TagesPunkteAnsicht(punkte: tag.punkte(), groesse: Mass.kleinPunkt)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: tagHoehe)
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
            let oben = tagHoehe * CGFloat(reihe) + (Mass.tagKreis - Abstand.mittel) + Abstand.klein + Mass.kleinPunkt / 2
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
                let steuer = CGPoint(x: (von.x + nach.x) / 2, y: min(von.y, nach.y) - tagHoehe / 2)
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

/// Zeile eines Videos in der Liste des geöffneten Tags: Zeichen des Stands (Verzug = roter Punkt), Titel, darunter das Format
/// ausgeschrieben in seiner Farbe (`FormatMarke`), das Zeichen für das Bildformat und – nur wenn nötig – der Satz „Seit 10 Tagen
/// im Verzug“ bzw. „Geplant für 7.12.“ (`DrehEintrag.angabe`). D12: kein Kürzel und kein Stand-Wort; den Stand zeigt das
/// Zeichen vorn, VoiceOver liest ihn vor (`untertext`). Antippen öffnet das Video.
/// `knapp` (D10, Tab Dreh als feste Fläche): genau `DrehFlaeche.zeilenHoehe` hoch, Titel und Unterzeile je einzeilig.
struct DrehVideoZeile: View {
    let eintrag: DrehEintrag
    var knapp: Bool = false
    let oeffne: () -> Void

    var body: some View {
        Taste(haptik: .leicht, stil: .zeile, aktion: oeffne) {
            if knapp {
                knappeZeile
            } else {
                Zeile(
                    eintrag.video.titel,
                    vorne: { StandPunkt(zeichen: eintrag.zeichen) },
                    unten: { unterzeile },
                    hinten: { ZeilenPfeil() })
            }
        }
        .accessibilityValue(eintrag.untertext)
        .accessibilityIdentifier(Bedienkennung.video(kennung: eintrag.video.id.text))
    }

    private var unterzeile: some View {
        HStack(spacing: Abstand.mittel) {
            if let name = eintrag.formatName {
                FormatMarke(name: name, farbe: eintrag.formatFarbe ?? .grau)
            }
            BildformatZeichen(bildformat: eintrag.video.art.bildformat)
            if let angabe = eintrag.angabe {
                Nebentext(angabe)
            }
        }
    }

    /// Die knappe Zeile: gleiche Teile wie `Zeile`, aber feste Höhe, damit die Fläche weiß, wie viele passen.
    private var knappeZeile: some View {
        HStack(spacing: Abstand.normal) {
            StandPunkt(zeichen: eintrag.zeichen)
            VStack(alignment: .leading, spacing: Abstand.winzig) {
                Text(eintrag.video.titel)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                HStack(spacing: Abstand.mittel) {
                    if let name = eintrag.formatName {
                        FormatMarke(name: name, farbe: eintrag.formatFarbe ?? .grau)
                    }
                    BildformatZeichen(bildformat: eintrag.video.art.bildformat)
                    if let angabe = eintrag.angabe {
                        Text(angabe)
                            .font(Schrift.nebentext.font)
                            .foregroundStyle(Farbe.nebentext.wert)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: Abstand.mittel)
            ZeilenPfeil()
        }
        .padding(.horizontal, Abstand.rand)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: CGFloat(DrehFlaeche.zeilenHoehe))
        .dynamicTypeSize(...Werte.groessteSchriftLeiste)
        .contentShape(Rectangle())
    }
}

// MARK: - Neues Video: Feld wählen

/// Ein Feld im Blatt „Neues Video“ (D10, Felder aus dem Kern: `NeuesVideoFeld`). Ein Format: kleines Bild in seiner Farbe, darunter
/// Name und Kürzel. „Ohne Format“: dieselbe Box gestrichelt und ohne Farbe (klar anders als ein Format). „Neues Format“: Box in der
/// ruhigen Füllung mit ＋. Das gewählte Feld hat einen Rahmen im Akzent.
struct NeuesVideoFeldAnsicht: View {
    let feld: NeuesVideoFeld
    let gewaehlt: Bool
    let aktion: () -> Void

    private var form: RoundedRectangle {
        RoundedRectangle(cornerRadius: Radius.vorschau, style: .continuous)
    }

    private var seitenverhaeltnis: CGFloat {
        Mass.formatWahlBild.width / Mass.formatWahlBild.height
    }

    var body: some View {
        Taste(haptik: gewaehlt ? nil : .auswahl, aktion: aktion) {
            VStack(alignment: .leading, spacing: Abstand.klein) {
                bild
                    .frame(maxWidth: .infinity)
                    .overlay {
                        if gewaehlt {
                            form.strokeBorder(Farbe.akzent.wert, lineWidth: Mass.auswahlRahmen)
                        }
                    }
                VStack(alignment: .leading, spacing: 0) {
                    Text(feld.name)
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                    Text(feld.zeile)
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .lineLimit(1)
                }
                .minimumScaleFactor(0.8)
            }
            .frame(minHeight: Mass.tippMin, alignment: .top)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(feld.name + ", " + feld.zeile)
        .accessibilityAddTraits(gewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(Bedienkennung.neuesVideoFeld(feld.kennungTeil))
    }

    @ViewBuilder
    private var bild: some View {
        switch feld {
        case .format(_, _, _, let farbe):
            TitelBild(farbe: farbe, radius: Radius.vorschau, seitenverhaeltnis: seitenverhaeltnis)
        case .ohneFormat:
            form
                .strokeBorder(
                    Farbe.vorschauFigur.wert,
                    style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strich, Mass.strichLuecke]))
                .aspectRatio(seitenverhaeltnis, contentMode: .fit)
        case .neuesFormat:
            form
                .fill(Farbe.fuellung.wert)
                .aspectRatio(seitenverhaeltnis, contentMode: .fit)
                .overlay {
                    Image(systemName: "plus")
                        .font(Schrift.knopf.font)
                        .foregroundStyle(Farbe.akzent.wert)
                }
        }
    }
}

/// Die Wahl für ein neues Video (D10): die Felder als Raster (3 Spalten) – die Formate, „Ohne Format“ und „Neues Format“. Ein Feld,
/// das ein Video anlegt, wird gewählt; darunter erscheinen die zwei Wege „Direkt drehen“ und „Erst planen“. Beides führt zum
/// Blatt „Neues Video“; danach geht „Direkt drehen“ in den Tab Dreh, „Erst planen“ zu „Plan erstellen“ (E01). „Neues Format“ öffnet gleich das Anlegen eines Formats.
struct NeuesVideoWahl: View {
    @Environment(AppZustand.self) private var zustand
    @State private var formatPlatz: Int?
    /// Wie das nächste Blatt geöffnet wird. Im Blatt des Tabs Dreh schließt es erst sich selbst (zwei Blätter zugleich gehen nicht);
    /// nil = gleich `zustand.zeigeAnlegen` (Katalog).
    private let weiter: ((AnlegeBlatt) -> Void)?

    /// - Parameters:
    ///   - formatPlatz: das anfangs gewählte Feld (für die Bilder); nil = keins.
    ///   - weiter: öffnet das nächste Blatt; nil = `zustand.zeigeAnlegen`.
    init(formatPlatz: Int? = nil, weiter: ((AnlegeBlatt) -> Void)? = nil) {
        _formatPlatz = State(initialValue: formatPlatz)
        self.weiter = weiter
    }

    private var felder: [NeuesVideoFeld] { zustand.neuesVideoFelder }

    private var gewaehlt: NeuesVideoFeld? {
        guard let platz = formatPlatz, platz < felder.count, felder[platz].legtVideoAn else { return nil }
        return felder[platz]
    }

    private func oeffne(_ blatt: AnlegeBlatt) {
        if let weiter {
            weiter(blatt)
        } else {
            zustand.zeigeAnlegen(blatt)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.rand) {
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: Abstand.normal, alignment: .top), count: Mass.formatWahlSpalten),
                alignment: .leading, spacing: Abstand.normal
            ) {
                ForEach(Array(felder.enumerated()), id: \.offset) { platz, feld in
                    NeuesVideoFeldAnsicht(feld: feld, gewaehlt: formatPlatz == platz) {
                        if feld.legtVideoAn {
                            Bewegung.mit(.wechsel) { formatPlatz = platz }
                        } else {
                            oeffne(.format)
                        }
                    }
                }
            }
            if let wahl = gewaehlt {
                VStack(spacing: Abstand.mittel) {
                    // Auftrag E01: Die Wahl wirkt – sie bestimmt, welche Seite nach dem Anlegen aufgeht (`NeuesVideoWeg`).
                    Knopf(NeuesVideoWeg.direktDrehen.knopf, symbol: "video") {
                        oeffne(.video(formatId: wahl.formatId, weg: .direktDrehen))
                    }
                    .accessibilityIdentifier(Bedienkennung.drehTab(NeuesVideoWeg.direktDrehen.kennungTeil))
                    Knopf(NeuesVideoWeg.erstPlanen.knopf, symbol: "list.bullet", art: .neben) {
                        oeffne(.video(formatId: wahl.formatId, weg: .erstPlanen))
                    }
                    .accessibilityIdentifier(Bedienkennung.drehTab(NeuesVideoWeg.erstPlanen.kennungTeil))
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
            NeuesVideoWahl(formatPlatz: formatPlatz)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Abstand.seite)
        .padding(.top, Abstand.gross)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Farbe.hintergrund.wert)
    }
}
