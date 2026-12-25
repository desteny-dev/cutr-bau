import SwiftUI
import DrehKern

// Auftrag KB: das Kamera-Blatt (`plan/soll_dreh/soll_4`). Es beginnt unter dem Bild, das Bild bleibt also frei und scharf, und jede
// Änderung ist sofort darin zu sehen. Oben Auflösung und Bilder je Sekunde, dann Belichtung, Fokus, Weißabgleich, Stabilisierung;
// eine Zeile öffnet ihren Regler an Ort und Stelle, immer nur eine. Was angeboten wird und was ein Wert heißt, rechnet der Kern
// (`KameraBlattAnsicht`); hier wird nur gezeichnet.

struct KameraBlatt: View {
    let daten: KameraBlattDaten
    /// So viel ist unten vom Balken des iPhones belegt.
    let untenFrei: Double
    let schliessen: () -> Void

    /// Die eine offene Zeile (über alle Karten).
    @State private var offen: KameraFeld?
    @State private var mehrOffen: Bool
    /// Welchen Regler man je Zeile zuletzt gewählt hat („ISO“ oder „Zeit“); der Wert ändert sich erst beim Ziehen.
    @State private var wunsch: [KameraFeld: KameraReglerArt] = [:]
    /// So weit ist das Blatt nach unten gezogen.
    @State private var zug: CGFloat = 0
    /// Es geht gerade zu: Dann bleibt es, wo der Finger es losließ, statt noch einmal hochzufedern.
    @State private var schliesst = false
    @GestureState private var gefasst = false
    @ScaledMetric(relativeTo: .title2) private var titel: Double = 24

    /// - Parameter offen: welche Zeile zuerst offen steht.
    init(daten: KameraBlattDaten, untenFrei: Double, offen: KameraFeld = .belichtung, schliessen: @escaping () -> Void) {
        self.daten = daten
        self.untenFrei = untenFrei
        self.schliessen = schliessen
        _offen = State(initialValue: offen)
        _mehrOffen = State(initialValue: KameraGruppe.mehr.felder.contains(offen))
    }

    private var stand: KameraBlattStand { daten.stand }

    var body: some View {
        VStack(spacing: 0) {
            kopf
            if let ansicht = stand.ansicht {
                ScrollViewReader { leser in
                    ScrollView {
                        inhalt(ansicht)
                            .padding(.horizontal, Abstand.rand)
                            .padding(.bottom, CGFloat(untenFrei) + Abstand.rand)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                    // Die geöffnete Zeile ist immer ganz zu sehen.
                    .onChange(of: offen) { _, neu in
                        if let neu { Bewegung.mit(.aufklappen) { leser.scrollTo(neu) } }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            Self.form
                .fill(Farbe.karte.wert)
                .overlay(Self.form.strokeBorder(Farbe.kartenKante.wert, lineWidth: 1))
        }
        .contentShape(Self.form)
        .offset(y: zug)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_blatt"))
        .accessibilityAction(.escape) { schliessen() }
    }

    // MARK: Kopf

    private var kopf: some View {
        HStack(spacing: Abstand.normal) {
            Text("Kamera")
                .font(Schrift.dreh(titel, .bold))
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Taste(haptik: .leicht, aktion: schliessen) {
                Text("Fertig")
                    .font(Schrift.knopf.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .frame(minWidth: Mass.tippMin, minHeight: Mass.tippMin, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_blatt_zu"))
        }
        .padding(.horizontal, Abstand.gross)
        .padding(.top, Self.kopfOben)
        .padding(.bottom, Self.kopfUnten)
        .overlay(alignment: .top) {
            Capsule()
                .fill(Farbe.nebentext.wert.opacity(0.7))
                .frame(width: 36, height: 5)
                .padding(.top, 7.5)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        // Am Kopf nach unten ziehen schließt das Blatt, wie bei Apple.
        .simultaneousGesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .global)
                .updating($gefasst) { _, liegt, _ in liegt = true }
                .onChanged { wert in zug = max(0, wert.translation.height) }
                .onEnded { wert in
                    if wert.translation.height > Self.zuAb || wert.predictedEndTranslation.height > Self.zuMitSchwung {
                        schliesst = true
                        schliessen()
                    } else {
                        zurueck()
                    }
                })
        .onChange(of: gefasst) { _, jetzt in
            if !jetzt { zurueck() }
        }
    }

    private func zurueck() {
        guard zug != 0, !schliesst else { return }
        Bewegung.mit(.ueberlagerung) { zug = 0 }
    }

    // MARK: Inhalt

    private func inhalt(_ ansicht: KameraBlattAnsicht) -> some View {
        VStack(spacing: Self.luecke) {
            if let hinweis = ansicht.hinweis {
                Text(hinweis)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(DrehFarbe.orange.wert)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Abstand.mittel)
                    .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_hinweis"))
            }
            karte {
                if let wechseln = daten.seiteWechseln {
                    seitenZeile(wechseln)
                    linie
                }
                zeilen(ansicht.zeilen(.bild), inZeile: true)
            }
            karte { zeilen(ansicht.zeilen(.werte), inZeile: false) }
            allesAutomatisch(ansicht)
            mehr(ansicht.zeilen(.mehr))
        }
    }

    private func karte<Inhalt: View>(@ViewBuilder _ inhalt: () -> Inhalt) -> some View {
        VStack(spacing: 0) { inhalt() }
            .frame(maxWidth: .infinity)
            .background(Farbe.karteInnen.wert, in: Rundung.rund(Self.radius))
            .clipShape(Rundung.rund(Self.radius))
    }

    private var linie: some View {
        Farbe.kartenKante.wert
            .frame(height: 1)
            .padding(.leading, KameraZeile.textAb)
            .padding(.trailing, Abstand.normal)
            .accessibilityHidden(true)
    }

    private func zeilen(_ liste: [KameraBlattZeile], inZeile: Bool) -> some View {
        ForEach(Array(liste.enumerated()), id: \.element.feld) { nummer, zeile in
            VStack(spacing: 0) {
                if nummer > 0 { linie }
                KameraZeile(
                    zeile: zeile, stand: stand, inZeile: inZeile, offen: offen == zeile.feld,
                    wunsch: Binding(get: { wunsch[zeile.feld] }, set: { wunsch[zeile.feld] = $0 }),
                    tippen: { Bewegung.mit(.aufklappen) { offen = offen == zeile.feld ? nil : zeile.feld } })
            }
            .id(zeile.feld)
        }
    }

    /// Nur mit mehreren Kameras: Dann stehen im Bild deren Buchstaben statt „Wenden“.
    private func seitenZeile(_ wechseln: @escaping (KameraSeite) -> Void) -> some View {
        let plaetze = KameraSeite.allCases.map { seite in
            SchalterPlatz(DrehSeite.kameraWort(seite), wert: seite, kennung: Bedienkennung.aufnahme("kamera_" + seite.rawValue))
        }
        return KameraWahlZeile(
            symbol: "arrow.triangle.2.circlepath.camera", wort: "Kamera", je: 64, plaetze: plaetze,
            gewaehlt: Binding(get: { daten.seite }, set: { if $0 != daten.seite { wechseln($0) } }))
    }

    private func allesAutomatisch(_ ansicht: KameraBlattAnsicht) -> some View {
        Taste(haptik: .leicht, aktion: {
            Bewegung.mit(.wechsel) {
                wunsch = [:]
                stand.allesAutomatisch()
            }
        }) {
            Text("Alles wieder automatisch")
                .font(Schrift.text.font.weight(.medium))
                .foregroundStyle(Farbe.nebentext.wert)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Abstand.rand)
                .frame(maxWidth: .infinity, minHeight: KameraZeile.hoehe)
                .background(Farbe.karteInnen.wert, in: Rundung.rund(Self.radius))
                .contentShape(Rundung.rund(Self.radius))
        }
        // Regelt die Kamera schon alles selbst, hätte der Knopf keine Wirkung.
        .disabled(ansicht.allesAutomatisch)
        .opacity(ansicht.allesAutomatisch ? Mass.gesperrt : 1)
        .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_standard"))
    }

    /// Codec und Farbe: zu, bis man sie sucht.
    @ViewBuilder
    private func mehr(_ liste: [KameraBlattZeile]) -> some View {
        if !liste.isEmpty {
            karte {
                Taste(haptik: .leicht, stil: .zeile, aktion: { Bewegung.mit(.aufklappen) { mehrOffen.toggle() } }) {
                    HStack(spacing: Abstand.normal) {
                        KameraZeile.zeichen("ellipsis.circle")
                        Text("Mehr")
                            .font(Schrift.text.font)
                            .foregroundStyle(Farbe.text.wert)
                        Spacer(minLength: 0)
                        KameraZeile.pfeil(offen: mehrOffen)
                    }
                    .padding(.leading, KameraZeile.randLinks)
                    .padding(.trailing, Abstand.rand)
                    .frame(minHeight: KameraZeile.hoehe)
                    .contentShape(Rectangle())
                }
                .accessibilityValue(mehrOffen ? "offen" : "zu")
                .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_mehr"))
                if mehrOffen {
                    linie
                    zeilen(liste, inZeile: false)
                        .transition(Bewegung.einblenden)
                }
            }
        }
    }

    // MARK: Maße (Soll-Bild 4)

    private static let form = Rundung.ungleich(obenLinks: 38, obenRechts: 38)
    private static let radius: CGFloat = 24
    private static let luecke: CGFloat = 14
    private static let kopfOben: CGFloat = 17
    private static let kopfUnten: CGFloat = 5
    private static let zuAb: CGFloat = 80
    private static let zuMitSchwung: CGFloat = 200
}

// MARK: - Zeile

/// Eine Zeile des Blatts: Zeichen, Name, Wert. Auflösung und Bildrate wählt man gleich in der Zeile, die anderen klappen auf.
private struct KameraZeile: View {
    let zeile: KameraBlattZeile
    let stand: KameraBlattStand
    /// Die Werte stehen als Schalter in der Zeile.
    let inZeile: Bool
    let offen: Bool
    @Binding var wunsch: KameraReglerArt?
    /// Öffnet oder schließt diese Zeile.
    let tippen: () -> Void

    private var kannAuf: Bool { zeile.aufklappbar(inZeile: inZeile) }
    private var kennung: String { "kamera_" + zeile.feld.rawValue }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if inZeile, zeile.waehlbar {
                schalterZeile
            } else if kannAuf {
                Taste(haptik: .leicht, stil: .zeile, aktion: tippen) { wertZeile }
                    .accessibilityHint(offen ? "Schließt die Einstellung" : "Öffnet die Einstellung")
                    .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_zeile_" + zeile.feld.rawValue))
            } else {
                // Hier lässt sich gerade nichts wählen: nur der Wert, blasser, wenn die Aufnahme ihn festhält.
                wertZeile
                    .opacity(zeile.aenderbar ? 1 : Mass.gesperrt)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_zeile_" + zeile.feld.rawValue))
            }
            if offen, kannAuf {
                einstellung
                    .transition(Bewegung.einblenden)
            }
            if let grund = zeile.festGrund, offen || !kannAuf {
                Text(grund)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, Self.textAb)
                    .padding(.trailing, Abstand.rand)
                    .padding(.bottom, Abstand.normal)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Kopf der Zeile

    private var wertZeile: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Abstand.normal) {
                Self.zeichen(zeile.feld.symbol)
                name
                Spacer(minLength: Abstand.mittel)
                wert
                pfeilWennZu
            }
            // Sehr große Schrift: der Wert unter dem Namen.
            HStack(spacing: Abstand.normal) {
                Self.zeichen(zeile.feld.symbol)
                VStack(alignment: .leading, spacing: Abstand.winzig) {
                    name
                    wert.minimumScaleFactor(0.6)
                }
                Spacer(minLength: 0)
                pfeilWennZu
            }
            .padding(.vertical, Abstand.mittel)
        }
        .padding(.leading, Self.randLinks)
        .padding(.trailing, kannAuf && !offen ? Abstand.rand : Abstand.gross)
        .frame(maxWidth: .infinity, minHeight: Self.hoehe, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var name: some View {
        Text(zeile.feld.zeilenWort)
            .font(Schrift.text.font)
            .foregroundStyle(Farbe.text.wert)
            .lineLimit(1)
    }

    /// Gelb, wenn es nicht mehr so ist, wie die Kamera es selbst täte.
    private var wert: some View {
        Text(zeile.wert)
            .font(zeile.vonHand ? Schrift.zeilenTitel.font : Schrift.text.font)
            .foregroundStyle(zeile.vonHand ? BildFarbe.gewaehlt.wert : Farbe.nebentext.wert)
            .lineLimit(1)
    }

    /// Die offene Zeile hat keinen Pfeil (Soll-Bild 4).
    @ViewBuilder
    private var pfeilWennZu: some View {
        if kannAuf, !offen { Self.pfeil(offen: false) }
    }

    private var schalterZeile: some View {
        let kurz = zeile.kurzeWahl
        var plaetze = kurz.map { platz in
            SchalterPlatz(zeile.angebote[platz].wort, wert: platz, kennung: Bedienkennung.aufnahme(kennung + "_" + String(platz)))
        }
        if kurz.count < zeile.angebote.count {
            plaetze.append(SchalterPlatz(
                "…", wert: Self.weitere, vorlesen: "Weitere, " + zeile.feld.zeilenWort,
                kennung: Bedienkennung.aufnahme(kennung + "_weitere")))
        }
        return KameraWahlZeile(
            symbol: zeile.feld.symbol, wort: zeile.feld.zeilenWort, je: zeile.feld == .aufloesung ? 56 : 44, plaetze: plaetze,
            gewaehlt: Binding(get: { zeile.gewaehltIndex }, set: { platz in
                if platz == Self.weitere {
                    tippen()
                } else {
                    waehlen(platz)
                }
            }))
    }

    private func waehlen(_ platz: Int) {
        guard zeile.angebote.indices.contains(platz), !zeile.angebote[platz].gewaehlt else { return }
        stand.waehlen(zeile.angebote[platz], feld: zeile.feld)
    }

    // MARK: Aufgeklappt

    private var einstellung: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            if !zeile.segmente.isEmpty {
                Schalter(plaetze: zeile.segmente.map { segmentPlatz($0) }, gewaehlt: Binding(
                    get: { zeile.segment(wunsch: wunsch) }, set: { segmentWaehlen($0) }))
            }
            if let regler = zeile.offenerRegler(wunsch: wunsch) {
                KameraSkala(regler: regler, stand: stand)
                    .id(regler.art)
            }
            if !zeile.angebote.isEmpty { alleWerte }
        }
        .padding(.horizontal, Abstand.gross)
        .padding(.bottom, Abstand.normal)
    }

    private func segmentPlatz(_ segment: KameraSegment) -> SchalterPlatz<KameraSegment?> {
        switch segment {
        case .automatisch:
            return SchalterPlatz(zeile.automatisch?.wort ?? "", wert: segment, kennung: Bedienkennung.aufnahme(kennung + "_auto"))
        case .regler(let art):
            return SchalterPlatz(art.wort, wert: segment, kennung: Bedienkennung.aufnahme(kennung + "_" + art.rawValue))
        }
    }

    private func segmentWaehlen(_ segment: KameraSegment?) {
        switch segment {
        case .automatisch?:
            wunsch = nil
            if let automatisch = zeile.automatisch, !automatisch.gewaehlt { stand.waehlen(automatisch, feld: zeile.feld) }
        case .regler(let art)?:
            // Der Wert bleibt, bis man zieht: Nur die Skala wechselt.
            wunsch = art
        case nil:
            break
        }
    }

    /// Alle Werte zur Wahl; blasser, was nur mit einer Anpassung an anderer Stelle geht.
    private var alleWerte: some View {
        FlowReihe(abstand: Abstand.mittel, mittig: false) {
            ForEach(Array(zeile.angebote.enumerated()), id: \.offset) { nummer, angebot in
                Chip(angebot.wort, gewaehlt: angebot.gewaehlt) { waehlen(nummer) }
                    .opacity(angebot.passt || angebot.gewaehlt ? 1 : 0.6)
                    .accessibilityHint(angebot.passt || angebot.gewaehlt ? "" : "Passt dafür etwas anderes an")
                    .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_wahl_" + zeile.feld.rawValue + "_" + String(nummer)))
            }
        }
    }

    // MARK: Bausteine

    static func zeichen(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(Schrift.dreh(17))
            .foregroundStyle(Farbe.nebentext.wert)
            .frame(width: 20)
            .accessibilityHidden(true)
    }

    static func pfeil(offen: Bool) -> some View {
        Image(systemName: "chevron.down")
            .font(Schrift.dreh(13, .semibold))
            .foregroundStyle(Farbe.nebentext.wert)
            .rotationEffect(.degrees(offen ? Bewegung.pfeilDrehung : 0))
            .accessibilityHidden(true)
    }

    static let hoehe: CGFloat = 50
    static let randLinks: CGFloat = 14
    /// Hier beginnt der Text jeder Zeile (Rand, Zeichen 20, Abstand).
    static let textAb: CGFloat = randLinks + 20 + Abstand.normal
    private static let weitere = -1
}

/// Eine Zeile mit einem Schalter rechts; bei großer Schrift steht er darunter.
private struct KameraWahlZeile<Wert: Hashable>: View {
    let symbol: String
    let wort: String
    /// So breit ist ein Platz bei normaler Schrift.
    let je: CGFloat
    let plaetze: [SchalterPlatz<Wert>]
    let gewaehlt: Binding<Wert>

    @ScaledMetric(relativeTo: .footnote) private var mass: CGFloat = 1

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Abstand.normal) {
                KameraZeile.zeichen(symbol)
                name
                Spacer(minLength: Abstand.mittel)
                schalter
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Abstand.normal) {
                    KameraZeile.zeichen(symbol)
                    name.minimumScaleFactor(0.7)
                }
                Schalter(plaetze: plaetze, gewaehlt: gewaehlt)
            }
            .padding(.vertical, Abstand.klein)
        }
        .padding(.leading, KameraZeile.randLinks)
        .padding(.trailing, Abstand.normal)
        .frame(maxWidth: .infinity, minHeight: KameraZeile.hoehe, alignment: .leading)
    }

    private var name: some View {
        Text(wort)
            .font(Schrift.text.font)
            .foregroundStyle(Farbe.text.wert)
            .lineLimit(1)
    }

    private var schalter: some View {
        // Der Schalter selbst wächst nur bis zur größten normalen Schrift; breiter muss er dann auch nicht sein.
        Schalter(plaetze: plaetze, gewaehlt: gewaehlt)
            .frame(width: je * CGFloat(plaetze.count) * min(max(mass, 1), 1.45))
    }
}

// MARK: - Skala

/// Das Lineal eines Reglers: Die Striche stehen, der gelbe Zeiger wandert mit dem Finger. Man zieht, ohne den Zeiger treffen zu müssen.
private struct KameraSkala: View {
    let regler: KameraRegler
    let stand: KameraBlattStand

    /// Wo der Zeiger beim Anfassen stand und jetzt steht (0…1); nil = kein Finger.
    @State private var start: Double?
    @State private var jetzt: Double?
    @GestureState private var gefasst = false

    var body: some View {
        VStack(spacing: Abstand.klein) {
            GeometryReader { geo in
                striche
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 6, coordinateSpace: .global)
                            .updating($gefasst) { _, liegt, _ in liegt = true }
                            .onChanged { wert in ziehen(Double(wert.translation.width), breite: Double(geo.size.width)) }
                            .onEnded { _ in loslassen() })
            }
            .frame(height: Mass.tippMin)
            if regler.art.vonHand {
                HStack {
                    Text(regler.vonWort)
                    Spacer(minLength: Abstand.mittel)
                    Text(regler.bisWort)
                }
                .font(Schrift.nebentext.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityHidden(true)
            }
        }
        .onChange(of: gefasst) { _, liegt in
            if !liegt { loslassen() }
        }
        .onDisappear { loslassen() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(regler.art.wort)
        .accessibilityValue(regler.wert)
        .accessibilityAdjustableAction { richtung in
            switch richtung {
            case .increment: stand.regeln(regler.art, anteil: regler.schritt(mehr: true))
            case .decrement: stand.regeln(regler.art, anteil: regler.schritt(mehr: false))
            @unknown default: break
            }
        }
        .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_regler_" + regler.art.rawValue))
    }

    private var striche: some View {
        let anteil = jetzt ?? regler.anteil
        return Canvas { zeichnung, groesse in
            let unten = (groesse.height + 24) / 2
            let weite = groesse.width - Self.zeiger
            for nummer in 0...KameraRegler.teile {
                let gross = nummer % 10 == 0
                let hoch: CGFloat = gross ? 24 : 18
                let x = Self.zeiger / 2 + weite * CGFloat(nummer) / CGFloat(KameraRegler.teile)
                let balken = CGRect(x: x - 0.75, y: unten - hoch, width: 1.5, height: hoch)
                zeichnung.fill(Path(balken), with: .color(Farbe.nebentext.wert.opacity(gross ? 1 : 0.6)))
            }
            let mitte = Self.zeiger / 2 + weite * CGFloat(min(max(anteil, 0), 1))
            let marke = CGRect(x: mitte - Self.zeiger / 2, y: (groesse.height - 34) / 2, width: Self.zeiger, height: 34)
            zeichnung.fill(Path(marke), with: .color(BildFarbe.gewaehlt.wert))
        }
        // Bei „Automatisch“ zeigt die Skala nur, wo die Kamera gerade steht.
        .opacity(regler.gilt || jetzt != nil || !regler.art.vonHand ? 1 : 0.7)
    }

    private func ziehen(_ weg: Double, breite: Double) {
        if start == nil {
            start = regler.anteil
            BildZaehler.beginnt("Regler Kamera")
        }
        let neu = regler.gezogen(von: start ?? regler.anteil, weg: weg, breite: breite)
        guard neu != jetzt else { return }
        if KameraRegler.strich(neu) != KameraRegler.strich(jetzt ?? start ?? neu) { Haptik.gib(.auswahl) }
        jetzt = neu
        stand.regeln(regler.art, anteil: neu)
    }

    private func loslassen() {
        guard start != nil else { return }
        start = nil
        jetzt = nil
        BildZaehler.endet()
    }

    /// Breite des gelben Zeigers.
    private static let zeiger: CGFloat = 3
}
