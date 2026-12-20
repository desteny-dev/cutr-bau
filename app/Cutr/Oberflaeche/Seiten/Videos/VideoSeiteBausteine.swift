import SwiftUI
import DrehKern

// Gemeinsame Bausteine der Video-Seite (Auftrag D5, Punkt 9, und D8, Punkt 6): die Stand-Reihe, die Angaben der Karte, die
// Mini-Timeline des Plans, die Beschreibung des Posts und die Hook-Kurve.
// Die Teile rechnen nichts: Alles kommt fertig aus dem Kern (`VideoSeiteInhalt`). Farben, Schriften und Maße nur aus `Werte.swift`
// (hier nur die wenigen eigenen Maße unten).

extension Mass {
    /// Höhe der Hook-Kurve.
    static let videoSeiteHookHoehe: CGFloat = 72
    /// Strichstärke der Hook-Kurve.
    static let videoSeiteKurvenLinie: CGFloat = 2
    /// Breite des Bilds im Kopf, wenn das Video hoch ist.
    static let videoSeiteBild: CGFloat = 80
    /// Breite des Bilds im Kopf, wenn das Video quer ist (klein, neben dem Titel).
    static let videoSeiteBildBreit: CGFloat = 132
    /// Breite des Platzes vorn in einer Szene des Plans (Zeichen des Stands).
    static let timelineZeichenPlatz: CGFloat = 22
    /// Platz der Nummer einer Szene im Plan (zweistellig, rechtsbündig; D9).
    static let planNummerBreite: CGFloat = 20
    /// Breite des Strichs, der die Länge einer Szene zeigt (die längste füllt ihn; D9).
    static let planStrichBreite: CGFloat = 64
    /// Wie weit die Mitte des Stand-Zeichens unter der Grundlinie des Namens liegt, damit beide auf einer Höhe wirken.
    static let planZeichenVersatz: CGFloat = 5
}

extension VideoKartenArt {
    /// Die kleine Beschriftung oben in der Karte.
    var kartenTitel: String {
        switch self {
        case .plan: return "Plan"
        case .material: return "Material"
        case .zahlen: return "Zahlen"
        }
    }
}

// MARK: - Stand-Reihe

/// Die Stand-Reihe: fünf Punkte auf einer Linie (Geplant · Gedreht · Im Schnitt · Fertig · Online), darunter das Wort.
/// Erledigt = grünes Häkchen, gerade dran = oranger Ring, offen = leerer Kreis (`StandPunkt`).
/// Mit `mitZeit` steht unter dem Wort der Tag, an dem die Stufe geschafft wurde, soweit die Daten ihn kennen.
struct VideoStandReihe: View {
    let stufen: [VideoStufe]
    var mitZeit = true

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(stufen.enumerated()), id: \.offset) { stelle, stufe in
                VideoStandSpalte(
                    stufe: stufe,
                    links: stelle > 0 ? verbindung(von: stelle - 1, bis: stelle) : nil,
                    rechts: stelle + 1 < stufen.count ? verbindung(von: stelle, bis: stelle + 1) : nil,
                    mitZeit: mitZeit)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.videoSeite("stand"))
    }

    /// Grün zwischen zwei geschafften Stufen, sonst die ruhige Füllung.
    private func verbindung(von: Int, bis: Int) -> Color {
        stufen[bis].zeichen == .erledigt ? StandFarbe.erledigt.wert : Farbe.fuellung.wert
    }
}

private struct VideoStandSpalte: View {
    let stufe: VideoStufe
    /// Farbe der Linie links des Punkts; nil in der ersten Spalte (dort ist keine).
    let links: Color?
    /// Farbe der Linie rechts des Punkts; nil in der letzten Spalte.
    let rechts: Color?
    let mitZeit: Bool

    var body: some View {
        VStack(spacing: Abstand.klein) {
            HStack(spacing: 0) {
                linie(links)
                StandPunkt(Self.art(stufe.zeichen))
                linie(rechts)
            }
            Text(stufe.wort)
                .font(Schrift.nebentext.font)
                .foregroundStyle(stufe.zeichen == .offen ? Farbe.nebentext.wert : Farbe.text.wert)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if mitZeit, let zeit = stufe.zeitText {
                Text(zeit)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(vorlesen)
    }

    private func linie(_ farbe: Color?) -> some View {
        Rectangle()
            .fill(farbe ?? Color.clear)
            .frame(height: Mass.standPunktRand)
            .frame(maxWidth: .infinity)
    }

    private var vorlesen: String {
        let art = Self.art(stufe.zeichen).wort
        if let zeit = stufe.zeitText { return "\(stufe.wort), \(art), \(zeit)" }
        return "\(stufe.wort), \(art)"
    }

    static func art(_ zeichen: StufenZeichen) -> StandPunktArt {
        switch zeichen {
        case .erledigt: return .erledigt
        case .dran: return .dran
        case .offen: return .offen
        }
    }
}

/// Eine Angabe als Kachel: oben die Beschriftung, darunter der Wert groß; fehlt er, steht darunter der Satz, was fehlt.
struct VideoFaktKachel: View {
    let fakt: VideoFakt
    let stelle: Int

    var body: some View {
        Karte {
            KartenBlock {
                Beschriftung(fakt.titel)
                Text(fakt.wert)
                    .font(Schrift.zahl.font)
                    .foregroundStyle(fakt.fehlt ? Farbe.nebentext.wert : Farbe.text.wert)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if fakt.fehlt, let satz = fakt.satz {
                    Nebentext(satz)
                }
            }
            // G2 (A12): Die Kachel füllt die Höhe ihrer Zeile aus (der Inhalt steht oben), so sind beide gleich hoch.
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(fakt.titel)
        .accessibilityValue(fakt.fehlt ? (fakt.satz ?? "keine Angabe") : fakt.wert)
        .accessibilityIdentifier(Bedienkennung.videoSeite("fakt_\(stelle)"))
    }
}

// MARK: - Plan als Liste

/// Der Plan (geplant und im Dreh) als Liste von oben nach unten (Auftrag D9: auf einen Blick, was nacheinander kommt, wie lang es
/// ist, wo man steht). Je Kapitel ein Kopf (Farbpunkt, Name, Zeit), darunter seine Szenen mit Nummer: vorn der Stand (Haken =
/// gedreht, orange Ring = als Nächstes dran, grauer Ring = offen, nichts = ohne Dreh), dann Name und Dauer, darunter „von–bis“
/// und ein Strich, so lang wie die Szene im Vergleich zur längsten. Die Szene, die dran ist, trägt einen orangen Rahmen und das
/// Wort „Als Nächstes“. D10: Vom Plan zeigt die Video-Seite nur Gliederung und Thema (kein ausgeschriebener Text); der Pfeil im
/// Kopf sagt, dass ein Tipp auf die Karte die Plan-Seite öffnet. Namen, Zeiten, Längen, Stand und Thema kommen aus dem Kern
/// (`VideoSeiteTimeline`); der Baustein rechnet nichts.
struct VideoTimelineBlock: View {
    let timeline: VideoSeiteTimeline

    var body: some View {
        KartenBlock {
            HStack {
                Beschriftung("Plan")
                Spacer(minLength: Abstand.mittel)
                Beschriftung(timeline.laengeText)
                ZeilenPfeil()
            }
            ForEach(timeline.kapitel, id: \.id) { kapitel in
                kapitelBlock(kapitel)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.videoSeite("timeline"))
    }

    private func kapitelBlock(_ kapitel: VideoSeiteKapitel) -> some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            HStack(spacing: Abstand.mittel) {
                Circle()
                    .fill(KapitelFarbe.wert(kapitel.farbe))
                    .frame(width: Abstand.mittel, height: Abstand.mittel)
                    .frame(width: Mass.timelineZeichenPlatz)
                Text(kapitel.name)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                Spacer(minLength: Abstand.mittel)
                Text(kapitel.zeitText)
                    .font(Schrift.nebentext.font)
                    .monospacedDigit()
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(1)
            }
            .padding(.horizontal, Abstand.mittel)
            .accessibilityElement(children: .combine)
            ForEach(kapitel.szenen, id: \.id) { szene in
                szeneZeile(szene)
            }
        }
    }

    private func szeneZeile(_ szene: VideoSeiteSzene) -> some View {
        let dran = szene.stand == .dran
        return HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
            SzenenStandZeichen(stand: szene.stand)
                .frame(width: Mass.timelineZeichenPlatz, height: Mass.timelineZeichenPlatz)
                .alignmentGuide(.firstTextBaseline) { mass in mass[VerticalAlignment.center] + Mass.planZeichenVersatz }
            Text(String(szene.nummer))
                .font(Schrift.zeilenTitel.font)
                .monospacedDigit()
                .foregroundStyle(Farbe.nebentext.wert)
                .frame(minWidth: Mass.planNummerBreite, alignment: .trailing)
            VStack(alignment: .leading, spacing: Abstand.winzig) {
                HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                    Text(szene.name)
                        .font(dran ? Schrift.zeilenTitel.font : Schrift.text.font)
                        .foregroundStyle(Farbe.text.wert)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: Abstand.mittel)
                    Text(szene.dauerText)
                        .font(Schrift.zeilenTitel.font)
                        .monospacedDigit()
                        .foregroundStyle(Farbe.text.wert)
                        .fixedSize()
                }
                HStack(alignment: .center, spacing: Abstand.mittel) {
                    Text(szene.zeitText)
                        .font(Schrift.nebentext.font)
                        .monospacedDigit()
                        .foregroundStyle(Farbe.nebentext.wert)
                        .fixedSize()
                    if dran {
                        Text(szene.stand.wort)
                            .font(Schrift.beschriftung.font)
                            .foregroundStyle(StandFarbe.dran.wert)
                            .lineLimit(1)
                    }
                    Spacer(minLength: Abstand.mittel)
                    PlanDauerStrich(anteil: szene.laengenAnteil, ton: szene.farbe)
                }
                if let thema = szene.thema {
                    Text(thema)
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
                if let abschnitte = szene.abschnittText {
                    Text(abschnitte)
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
            }
        }
        .padding(Abstand.mittel)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            if dran {
                RoundedRectangle(cornerRadius: Radius.kachelBild, style: .continuous)
                    .strokeBorder(StandFarbe.dran.wert, lineWidth: Mass.auswahlRahmen)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(vorlesen(szene))
        .accessibilityIdentifier(Bedienkennung.videoSeite("szene_" + String(szene.nummer)))
    }

    private func vorlesen(_ szene: VideoSeiteSzene) -> String {
        var teile = [String(szene.nummer), szene.name, szene.dauerText, szene.zeitText, szene.stand.wort]
        if let thema = szene.thema { teile.append(thema) }
        if let abschnitte = szene.abschnittText { teile.append(abschnitte) }
        return teile.joined(separator: ", ")
    }
}

/// Das Zeichen des Stands einer Szene (Video-Seite und Plan-Seite, eine Stelle): Haken = gedreht, oranger Ring = dran,
/// grauer Ring = offen; ohne Dreh (B-Roll) bleibt der Platz leer.
struct SzenenStandZeichen: View {
    let stand: VideoSeiteSzenenStand

    var body: some View {
        switch stand {
        case .gedreht: StandPunkt(.erledigt)
        case .dran: StandPunkt(.dran)
        case .offen: StandPunkt(.offen)
        case .ohneDreh: Color.clear
        }
    }
}

/// Der Strich hinter „von–bis“: so lang wie die Szene im Vergleich zur längsten (`VideoSeiteSzene.laengenAnteil`), in der Farbe
/// des Kapitels, auf der ruhigen Füllung. Alle Striche beginnen an derselben Stelle, darum vergleicht das Auge die Längen.
struct PlanDauerStrich: View {
    let anteil: Double
    let ton: Int

    var body: some View {
        Capsule()
            .fill(Farbe.fuellung.wert)
            .frame(width: Mass.planStrichBreite, height: Mass.taktBalken)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(KapitelFarbe.wert(ton))
                    .frame(width: max(Mass.taktBalken, Mass.planStrichBreite * CGFloat(anteil)), height: Mass.taktBalken)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Beschreibung des Posts

/// Die Beschreibung des Posts (online): Titel, Beschreibung, Hashtags und die Links der Posts, so wie sie im Post-Blatt stehen.
/// Alles kommt aus dem Kern (`VideoPostBeschreibung`); was fehlt, steht nicht da.
struct VideoBeschreibungBlock: View {
    let beschreibung: VideoPostBeschreibung

    var body: some View {
        KartenBlock {
            Beschriftung("Beschreibung")
            if let titel = beschreibung.titel {
                Text(titel)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let text = beschreibung.text {
                Text(text)
                    .font(Schrift.text.font)
                    .foregroundStyle(Farbe.text.wert)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !beschreibung.hashtags.isEmpty {
                Nebentext(beschreibung.hashtags.joined(separator: " "))
            }
            ForEach(beschreibung.links, id: \.adresse) { link in
                HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                    Beschriftung(link.name)
                    Text(link.adresse)
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.videoSeite("beschreibung"))
    }
}

/// Die Teile, die noch keinen brauchbaren Take haben. Mit `warnt` steht das „!“ davor (Material: es muss nachgedreht werden).
struct VideoFehltBlock: View {
    let titel: [String]
    var warnt = false

    private var satz: String {
        "Fehlt: " + titel.joined(separator: ", ")
    }

    var body: some View {
        KartenBlock {
            if warnt {
                WarnZeile(satz)
            } else {
                Beschriftung("Fehlt")
                Text(titel.joined(separator: ", "))
                    .font(Schrift.text.font)
                    .foregroundStyle(Farbe.text.wert)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.videoSeite("fehlt"))
    }
}

// MARK: - Hook-Kurve

/// Die Hook-Kurve: wie viele Zuschauer in den ersten Sekunden bleiben. Ohne Kurve steht dort „–“.
struct VideoHookBlock: View {
    let kurve: HookKurve?

    var body: some View {
        KartenBlock {
            Beschriftung("Hook")
            if let kurve {
                HookKurveBild(kurve: kurve)
            } else {
                Text(ZahlenText.fehlt)
                    .font(Schrift.zahl.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .accessibilityLabel("Hook-Kurve: keine Angabe")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.videoSeite("hook"))
    }
}

struct HookKurveBild: View {
    let kurve: HookKurve

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            HookLinie(hoehen: kurve.hoehen)
                .stroke(
                    Farbe.akzent.wert,
                    style: StrokeStyle(lineWidth: Mass.videoSeiteKurvenLinie, lineCap: .round, lineJoin: .round))
                .frame(height: Mass.videoSeiteHookHoehe)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Farbe.trennlinie.wert)
                        .frame(height: Mass.haarlinie)
                }
            Nebentext(kurve.text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hook-Kurve: \(kurve.text)")
    }
}

/// Der Linienzug der Hook-Kurve: links der Anfang des Videos, die Höhen kommen aus dem Kern (0 bis 1).
private struct HookLinie: Shape {
    let hoehen: [Double]

    func path(in rect: CGRect) -> Path {
        var pfad = Path()
        guard hoehen.count >= 2 else { return pfad }
        let flaeche = rect.insetBy(dx: 0, dy: Mass.videoSeiteKurvenLinie)
        let schritte = CGFloat(hoehen.count - 1)
        for (stelle, hoehe) in hoehen.enumerated() {
            let anteil = CGFloat(min(max(hoehe, 0), 1))
            let x = flaeche.minX + flaeche.width * CGFloat(stelle) / schritte
            let y = flaeche.maxY - flaeche.height * anteil
            let punkt = CGPoint(x: x, y: y)
            if stelle == 0 {
                pfad.move(to: punkt)
            } else {
                pfad.addLine(to: punkt)
            }
        }
        return pfad
    }
}
