import SwiftUI
import DrehKern

// Auftrag SN: die Timeline der Schnitt-Fläche. Oben die Bilder des Films, darunter die Marken (Pausen, herausgenommene Stellen).
// Der Zeiger steht fest in der Mitte, der Film läuft darunter: Ein Finger schiebt ihn, zwei Finger zoomen (der Zeiger bleibt in
// der Mitte). Antippen wählt ein Stück, eine Schnittstelle oder eine Pause; am gewählten Stück zieht man die Kanten (Apple Fotos).
// Sie rechnet nichts: Lage, Bilder, Rastpunkte und Grenzen kommen aus dem Kern (über `SchnittArbeit`).

struct SchnittTimeline: View {
    @Bindable var arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    /// Höhe der Bilder. Nachtrag FP2: Auf der Film-Seite wird die Timeline im Schnitt größer (sie bekommt den Platz des Textes).
    var bildHoehe: CGFloat = SchnittTimeline.grundBildHoehe

    /// Wo der gezogene Griff von „Stelle raus“ beim Anfassen stand; nil = keiner.
    @State private var griffAnfangMs: Int?
    /// Auftrag SL: Kante am Bildschirmrand – wo der Finger steht (x in der Timeline), wie weit er sich bewegt hat (ms) und der
    /// Lauf, der den Film unter der Kante weiterschiebt, solange der Finger am Rand bleibt.
    @State private var fingerX: CGFloat = 0
    @State private var fingerMs = 0
    @State private var randLauf: Task<Void, Never>?
    /// Linker Rand der Timeline auf dem Bildschirm (der Finger wird global gemessen).
    @State private var links: CGFloat = 0
    /// Auftrag WG: die gemessene Breite und ob der Start-Ausschnitt schon gesetzt ist (einmal, sobald es einen Film gibt).
    @State private var gemesseneBreite: CGFloat = 0
    @State private var startGesetzt = false

    /// Höhe der Bilder, wenn die Seite nichts anderes sagt.
    static let grundBildHoehe: CGFloat = 56
    /// So breit ist ein Vorschaubild etwa (der Kern macht daraus feste Stufen).
    static let bildBreite: CGFloat = 36
    /// Die Reihe der Marken unter den Bildern (Tippfläche).
    static let markenHoehe: CGFloat = Mass.tippMin
    /// Sichtbare Höhe einer Marke.
    static let marke: CGFloat = 8
    /// Breite der Kanten-Griffe am gewählten Stück.
    static let griffBreite: CGFloat = 14
    /// Der Kreis an einer Schnittstelle.
    static let naht: CGFloat = 26
    /// So weit laufen die Bilder links und rechts weich aus.
    static let weich: CGFloat = 28
    /// Auftrag SL: so viel Abstand halten die Kanten des gewählten Stücks zum Bildschirmrand (Griff und weicher Rand); im selben
    /// Streifen läuft der Film beim Ziehen einer Kante weiter.
    static var randAbstand: CGFloat { griffBreite + weich }
    /// Takt des Weiterlaufens am Rand (Sekunden).
    static let randTakt = 1.0 / 30
    static let zeigerBreite: CGFloat = 2
    static var grundHoehe: CGFloat { grundBildHoehe + markenHoehe }

    private var hoehe: CGFloat { bildHoehe + Self.markenHoehe }
    private var massstab: SchnittMassstab { arbeit.massstab }
    private var zeigerMs: Int { arbeit.zeigerMs }

    var body: some View {
        GeometryReader { geo in
            inhalt(breite: geo.size.width)
        }
        .frame(height: hoehe)
        .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).minX }, action: { links = $0 })
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { breite in
            gemesseneBreite = breite
            startAusschnitt()
        })
        .onChange(of: ansicht.film.dauerMs) { startAusschnitt() }
        // Auftrag FP2: dieselben Gesten wie die Dreh-Timeline (Baukasten `ZeitLeistenGesten`); der Maßstab gilt auf beiden Seiten.
        .zeitLeistenGesten(
            massstab: massstab, zeigerMs: zeigerMs, gesperrt: arbeit.zug != nil || griffAnfangMs != nil,
            zieht: { beginnt in
                if beginnt { arbeit.spieler.ziehenBeginnt() } else { arbeit.spieler.ziehenEndet() }
            },
            springen: { arbeit.springen(zuMs: $0) },
            zoomen: { arbeit.massstab = $0 })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.schneiden("timeline"))
    }

    /// Auftrag WG: Ein kurzer Film nutzt zu Beginn die Breite (Kern `SchnittAusschnitt.start`); danach zoomt nur der Nutzer.
    private func startAusschnitt() {
        let filmMs = ansicht.film.dauerMs
        guard !startGesetzt, gemesseneBreite > 0, filmMs > 0 else { return }
        startGesetzt = true
        let jetzt = SchnittAusschnitt(massstab: massstab, zeigerMs: zeigerMs)
        let neu = SchnittAusschnitt.start(gemerkt: massstab, zeigerMs: zeigerMs, filmMs: filmMs,
                                          breite: Double(gemesseneBreite), rand: Double(Self.randAbstand))
        if neu != jetzt { arbeit.zeige(neu) }
    }

    // MARK: Lage

    /// Wo eine Stelle des Films auf dem Bildschirm steht: der Zeiger in der Mitte (Baukasten `ZeitAchse`).
    private func x(_ ms: Int, _ breite: CGFloat) -> CGFloat {
        ZeitAchse(massstab: massstab, zeigerMs: zeigerMs, breite: breite).x(ms)
    }

    private func w(_ ms: Int) -> CGFloat {
        CGFloat(massstab.punkte(ms: max(ms, 0)))
    }

    /// Der sichtbare Teil des Films (ms), mit etwas Rand.
    private func sichtbar(_ breite: CGFloat) -> ClosedRange<Int> {
        ZeitAchse(massstab: massstab, zeigerMs: zeigerMs, breite: breite).sichtbar(rand: Self.griffBreite)
    }

    // MARK: Inhalt

    private func inhalt(breite: CGFloat) -> some View {
        let bereich = sichtbar(breite)
        let treffer = trefferZonen(breite)
        return ZStack(alignment: .topLeading) {
            // Auftrag SL: Ein Tipp ins Leere (nicht auf Stück, Naht, Marke oder Griff) hebt die Wahl auf.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { tippe(nil, breite: breite) }
                .accessibilityHidden(true)
            bilder(breite, bereich)
            stuecke(breite, bereich, treffer)
            marken(breite, bereich)
            rausFlaeche(breite)
            naehte(breite, bereich, treffer)
            auswahlRahmen(breite, treffer)
            zeiger(breite)
        }
        .frame(width: breite, height: hoehe, alignment: .topLeading)
        .clipped()
        .mask(ZeitLeistenKanten(weich: Self.weich))
    }

    /// Die Vorschaubilder, nur die sichtbaren.
    private func bilder(_ breite: CGFloat, _ bereich: ClosedRange<Int>) -> some View {
        ZeitLeistenBilder(film: ansicht.film, bilder: arbeit.bilder,
                          achse: ZeitAchse(massstab: massstab, zeigerMs: zeigerMs, breite: breite), bereich: bereich,
                          hoehe: bildHoehe, bildBreite: Self.bildBreite * bildHoehe / Self.grundBildHoehe)
    }

    // MARK: Treffer (Auftrag WG)

    /// Wo ein Tipp in der Bild-Zeile landet (Kern `SchnittTreffer`): Zonen ohne Überlappung, damit auch ein schmales Stück neben dem
    /// gewählten antippbar ist. Wird eine Kante gezogen, stehen die Griffe dort, wo der Rahmen gerade ist.
    private func trefferZonen(_ breite: CGFloat) -> SchnittTreffer {
        var gewaehlt: Int?
        if case .stueck(let teil) = arbeit.auswahl, arbeit.raus == nil {
            gewaehlt = ansicht.stuecke.firstIndex { $0.teilId == teil }
        }
        let stuecke = ansicht.stuecke.enumerated().map { (stelle, s) -> ClosedRange<Double> in
            let zug = stelle == gewaehlt && arbeit.zug?.teil == s.teilId ? arbeit.zug : nil
            let vonMs = s.filmVonMs - (zug?.seite == .anfang ? zug?.umMs ?? 0 : 0)
            let bisMs = s.filmBisMs + (zug?.seite == .ende ? zug?.umMs ?? 0 : 0)
            let von = Double(x(vonMs, breite))
            let bis = Double(x(bisMs, breite))
            return min(von, bis)...max(von, bis)
        }
        let naehte = ansicht.naehte.map { Double(x($0.filmMs, breite)) }
        return SchnittTreffer(stuecke: stuecke, naehte: naehte, gewaehlt: gewaehlt,
                              mindest: Double(Mass.tippMin), griff: Double(Self.griffBreite), naht: Double(Self.naht))
    }

    /// Die Tippfläche einer Zone (ohne Zone: `ersatz`, die sichtbare Lage); die Fläche ist durchsichtig, gezeichnet wird anderswo.
    private func trefferFlaeche(_ zone: SchnittTrefferZone?, ersatz: ClosedRange<CGFloat>) -> (x: CGFloat, breite: CGFloat) {
        guard let zone else { return (ersatz.lowerBound, max(ersatz.upperBound - ersatz.lowerBound, 1)) }
        return (CGFloat(zone.von), max(CGFloat(zone.breite), 1))
    }

    /// Die Stücke: eine feine Linie am Anfang, gestrichelt, wo die Aufnahme fehlt. Antippbar ist jedes über seine Zone (Kern
    /// `SchnittTreffer`); die Zeichnung selbst nimmt keine Tipps an.
    private func stuecke(_ breite: CGFloat, _ bereich: ClosedRange<Int>, _ treffer: SchnittTreffer) -> some View {
        let alle = Array(ansicht.stuecke.enumerated())
            .filter { $0.element.filmBisMs >= bereich.lowerBound && $0.element.filmVonMs <= bereich.upperBound }
        return ForEach(alle, id: \.element.teilId) { stelle in
            let s = stelle.element
            let gewaehlt = arbeit.auswahl == .stueck(s.teilId)
            let fehlt = ansicht.fehlt(teil: s.teilId)
            let links = x(s.filmVonMs, breite)
            let flaeche = trefferFlaeche(treffer.zone(.stueck(stelle.offset)), ersatz: links...(links + max(w(s.dauerMs), 1)))
            ZStack(alignment: .topLeading) {
                Color.clear
                ZStack(alignment: .leading) {
                    if fehlt {
                        Rectangle()
                            .strokeBorder(Farbe.nebentext.wert, style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strich, Mass.strichLuecke]))
                    } else {
                        Color.clear
                    }
                    Rectangle()
                        .fill(Farbe.hintergrund.wert)
                        .frame(width: Self.zeigerBreite / 2)
                }
                .frame(width: max(w(s.dauerMs), 1), height: bildHoehe)
                .offset(x: links - flaeche.x)
                .allowsHitTesting(false)
            }
            .frame(width: flaeche.breite, height: bildHoehe, alignment: .topLeading)
            .contentShape(Rectangle())
            .offset(x: flaeche.x)
            .onTapGesture { tippe(.stueck(s.teilId), breite: breite) }
            .accessibilityElement()
            .accessibilityLabel(s.name)
            .accessibilityValue(fehlt ? SchneidenInhalt.fehltWort : s.zeile)
            .accessibilityAddTraits(gewaehlt ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { tippe(.stueck(s.teilId), breite: breite) }
            .accessibilityIdentifier(Bedienkennung.schneiden("stueck_" + String(stelle.offset)))
        }
    }

    /// Ein Tipp: wählt (Kern `SchnittAuswahl.nachTipp`; nil = ins Leere). Bei einem Stück rückt die Timeline weich, bis beide
    /// Kanten mit Griff zu sehen sind (Kern `SchnittAusschnitt.passend`).
    private func tippe(_ ziel: SchnittAuswahl?, breite: CGFloat) {
        guard ziel != nil || arbeit.auswahl != .nichts else { return }
        Haptik.gib(.auswahl)
        arbeit.waehle(ziel)
        if let neu = arbeit.passenderAusschnitt(breite: Double(breite), rand: Double(Self.randAbstand)) {
            Bewegung.mit(.wechsel) { arbeit.zeige(neu) }
        }
    }

    /// Die Schnittstellen: ein kleiner Kreis mit dem Zeichen des Übergangs, mitten auf der Naht. Antippbar über ihre Zone (Kern
    /// `SchnittTreffer`): so breit wie der Kreis, außer wo ein schmales Stück oder ein Griff Vorrang hat.
    private func naehte(_ breite: CGFloat, _ bereich: ClosedRange<Int>, _ treffer: SchnittTreffer) -> some View {
        let alle = Array(ansicht.naehte.enumerated()).filter { bereich.contains($0.element.filmMs) }
        return ForEach(alle, id: \.element.teilId) { stelle in
            let n = stelle.element
            let gewaehlt = arbeit.auswahl == .schnittstelle(n.teilId)
            let mitte = x(n.filmMs, breite)
            let flaeche = trefferFlaeche(treffer.zone(.naht(stelle.offset)), ersatz: (mitte - Self.naht / 2)...(mitte + Self.naht / 2))
            ZStack(alignment: .topLeading) {
                Color.clear
                Image(systemName: n.art.symbol)
                    .font(Schrift.plakette.font)
                    .foregroundStyle(gewaehlt ? Farbe.aufAkzent.wert : Farbe.text.wert)
                    .frame(width: Self.naht, height: Self.naht)
                    .background(gewaehlt ? Farbe.akzent.wert : Farbe.karte.wert, in: Circle())
                    .overlay(Circle().strokeBorder(Farbe.kartenKante.wert, lineWidth: Mass.haarlinie))
                    .offset(x: mitte - Self.naht / 2 - flaeche.x, y: (bildHoehe - Self.naht) / 2)
                    .allowsHitTesting(false)
            }
            .frame(width: flaeche.breite, height: bildHoehe, alignment: .topLeading)
            .contentShape(Rectangle())
            .offset(x: flaeche.x)
            .onTapGesture {
                Haptik.gib(.auswahl)
                arbeit.waehle(.schnittstelle(n.teilId))
            }
            .accessibilityElement()
            .accessibilityLabel(SchnittText.naht(n.art))
            .accessibilityAddTraits(gewaehlt ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { arbeit.waehle(.schnittstelle(n.teilId)) }
            .accessibilityIdentifier(Bedienkennung.schneiden("naht_" + String(stelle.offset)))
        }
    }

    /// Unter den Bildern: die Pausen (raus: eine kurze gestrichelte Marke; bleibt: so lang wie sie ist) und die Stellen, die man
    /// selbst herausgenommen hat (Tippen holt sie zurück).
    private func marken(_ breite: CGFloat, _ bereich: ClosedRange<Int>) -> some View {
        let pausen = Array(ansicht.pausen.enumerated()).filter { bereich.contains($0.element.filmMs) }
        let stellen = Array(ansicht.stellen.enumerated()).filter { !$0.element.gestrichelt && bereich.contains($0.element.filmMs) }
        let oben = bildHoehe
        return ZStack(alignment: .topLeading) {
            ForEach(pausen, id: \.element.id) { stelle in
                let p = stelle.element
                let gewaehlt = arbeit.auswahl == .pause(teil: p.teilId, drehVonMs: p.drehVonMs)
                let lang = p.raus ? Self.marke : max(w(p.dauerMs), Self.marke)
                pauseMarke(raus: p.raus, gewaehlt: gewaehlt)
                    .frame(width: lang, height: Self.marke)
                    .frame(width: max(lang, Mass.tippMin), height: Self.markenHoehe, alignment: p.raus ? .center : .leading)
                    .contentShape(Rectangle())
                    .offset(x: x(p.filmMs, breite) - (p.raus ? max(lang, Mass.tippMin) / 2 : 0), y: oben)
                    .onTapGesture {
                        Haptik.gib(.auswahl)
                        arbeit.waehle(.pause(teil: p.teilId, drehVonMs: p.drehVonMs))
                    }
                    .accessibilityElement()
                    .accessibilityLabel(SchnittText.pauseVorlesen(raus: p.raus, ms: p.dauerMs))
                    .accessibilityAddTraits(gewaehlt ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { arbeit.waehle(.pause(teil: p.teilId, drehVonMs: p.drehVonMs)) }
                    .accessibilityIdentifier(Bedienkennung.schneiden("pause_" + String(stelle.offset)))
            }
            ForEach(stellen, id: \.element.id) { stelle in
                let s = stelle.element
                Image(systemName: "scissors")
                    .font(Schrift.plakette.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .frame(width: Mass.tippMin, height: Self.markenHoehe)
                    .contentShape(Rectangle())
                    .offset(x: x(s.filmMs, breite) - Mass.tippMin / 2, y: oben)
                    .onTapGesture { zurueckholen(s) }
                    .accessibilityElement()
                    .accessibilityLabel(SchnittText.stelleVorlesen(ms: s.dauerMs))
                    .accessibilityHint(SchnittText.zurueckholen)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { zurueckholen(s) }
                    .accessibilityIdentifier(Bedienkennung.schneiden("stelle_" + String(stelle.offset)))
            }
        }
    }

    private func pauseMarke(raus: Bool, gewaehlt: Bool) -> some View {
        ZStack {
            if raus {
                Capsule()
                    .strokeBorder(gewaehlt ? Farbe.akzent.wert : Farbe.nebentext.wert,
                                  style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strichLuecke, Mass.strichLuecke]))
            } else {
                Capsule()
                    .fill(gewaehlt ? Farbe.akzent.wert : Farbe.nebentext.wert)
            }
        }
    }

    private func zurueckholen(_ s: SchnittStelle) {
        Haptik.gib(.leicht)
        let id = s.id
        arbeit.aendern { a, jetzt in
            guard let jetzige = a.stellen.first(where: { $0.id == id }) else { return nil }
            return a.zurueckholen(jetzige, jetzt: jetzt)
        }
    }

    /// „Stelle raus“: die Strecke, die herausgeht, und ihre zwei Griffe.
    @ViewBuilder
    private func rausFlaeche(_ breite: CGFloat) -> some View {
        if let r = arbeit.raus {
            let links = x(r.vonMs, breite)
            let rechts = x(r.bisMs, breite)
            ZStack(alignment: .topLeading) {
                Farbe.akzent.wert.opacity(0.35)
                    .frame(width: max(rechts - links, 1), height: bildHoehe)
                    .offset(x: links)
                    .allowsHitTesting(false)
                rausGriff(anfang: true, r)
                    .offset(x: links - Mass.tippMin / 2)
                rausGriff(anfang: false, r)
                    .offset(x: rechts - Mass.tippMin / 2)
            }
        }
    }

    private func rausGriff(anfang: Bool, _ r: RausGriffe) -> some View {
        Capsule()
            .fill(Farbe.akzent.wert)
            .frame(width: Self.griffBreite / 2, height: bildHoehe)
            .frame(width: Mass.tippMin, height: bildHoehe)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { wert in
                        let anfangMs = griffAnfangMs ?? (anfang ? r.vonMs : r.bisMs)
                        if griffAnfangMs == nil { griffAnfangMs = anfangMs }
                        arbeit.rausGriff(anfang: anfang, ms: anfangMs + massstab.ms(punkte: Double(wert.translation.width)))
                    }
                    .onEnded { _ in
                        griffAnfangMs = nil
                        arbeit.rausGriffEndet()
                    })
            .accessibilityElement()
            .accessibilityLabel(anfang ? SchnittText.griffAnfang : SchnittText.griffEnde)
            .accessibilityValue(DauerText.uhr(ms: anfang ? r.vonMs : r.bisMs))
            .accessibilityAdjustableAction { richtung in
                let schritt = richtung == .increment ? SchnittText.schrittMs : -SchnittText.schrittMs
                arbeit.rausGriff(anfang: anfang, ms: (anfang ? r.vonMs : r.bisMs) + schritt)
                arbeit.rausGriffEndet()
            }
            .accessibilityIdentifier(Bedienkennung.schneiden(anfang ? "raus_griff_anfang" : "raus_griff_ende"))
    }

    /// Das gewählte Stück: ein Rahmen mit zwei Griffen. Wird eine Kante gezogen, folgt der Rahmen ihr (losgelassen ändert
    /// sich der Film).
    @ViewBuilder
    private func auswahlRahmen(_ breite: CGFloat, _ treffer: SchnittTreffer) -> some View {
        if case .stueck(let teil) = arbeit.auswahl, let s = ansicht.stueck(teil: teil), arbeit.raus == nil {
            let zug = arbeit.zug?.teil == teil ? arbeit.zug : nil
            let vonMs = s.filmVonMs - (zug?.seite == .anfang ? zug?.umMs ?? 0 : 0)
            let bisMs = s.filmBisMs + (zug?.seite == .ende ? zug?.umMs ?? 0 : 0)
            let links = x(vonMs, breite) - Self.griffBreite
            let rechts = x(bisMs, breite) + Self.griffBreite
            // Auftrag WG: Die Tippfläche eines Griffs ist seine Zone (Kern `SchnittTreffer`); sie ragt nicht mehr über ein
            // schmales Nachbar-Stück. Ohne Zone greift nur der sichtbare Griff.
            let anfang = trefferFlaeche(treffer.zone(.griff(.anfang)), ersatz: links...(links + Self.griffBreite))
            let ende = trefferFlaeche(treffer.zone(.griff(.ende)), ersatz: (rechts - Self.griffBreite)...rechts)
            ZStack(alignment: .topLeading) {
                Rundung.rund(Radius.vorschau)
                    .strokeBorder(Farbe.akzent.wert, lineWidth: Mass.auswahlRahmen)
                    .frame(width: max(rechts - links, Self.griffBreite * 2), height: bildHoehe)
                    .offset(x: links)
                    .allowsHitTesting(false)
                kantenGriff(teil: teil, seite: .anfang, breite: breite, sichtbarX: links - anfang.x, flaeche: anfang.breite)
                    .offset(x: anfang.x)
                kantenGriff(teil: teil, seite: .ende, breite: breite, sichtbarX: rechts - Self.griffBreite - ende.x, flaeche: ende.breite)
                    .offset(x: ende.x)
            }
        }
    }

    /// Ein Griff am gewählten Stück: sichtbar `griffBreite` breit an `sichtbarX` (gemessen ab dem linken Rand seiner Tippfläche),
    /// antippbar auf der ganzen Fläche (`flaeche` breit).
    private func kantenGriff(teil: Kennung, seite: RandSeite, breite: CGFloat, sichtbarX: CGFloat, flaeche: CGFloat) -> some View {
        let anfang = seite == .anfang
        let form = Rundung.ungleich(
            obenLinks: anfang ? Radius.vorschau : 0, untenLinks: anfang ? Radius.vorschau : 0,
            untenRechts: anfang ? 0 : Radius.vorschau, obenRechts: anfang ? 0 : Radius.vorschau)
        return ZStack(alignment: .topLeading) {
            Color.clear
            form
                .fill(Farbe.akzent.wert)
                .overlay {
                    Image(systemName: anfang ? "chevron.compact.left" : "chevron.compact.right")
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.aufAkzent.wert)
                }
                .frame(width: Self.griffBreite, height: bildHoehe)
                .offset(x: sichtbarX)
                .allowsHitTesting(false)
        }
        .frame(width: flaeche, height: bildHoehe, alignment: .topLeading)
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { wert in
                    if arbeit.zug == nil { arbeit.kanteBeginnt(teil: teil, seite: seite) }
                    fingerMs = massstab.ms(punkte: Double(wert.translation.width))
                    fingerX = wert.location.x - links
                    if arbeit.kanteZieht(bewegungMs: fingerMs) { Haptik.gib(.auswahl) }
                    randLaufen(breite: breite)
                }
                .onEnded { _ in
                    randLauf?.cancel()
                    randLauf = nil
                    arbeit.kanteEndet()
                })
        .accessibilityElement()
        .accessibilityLabel(anfang ? SchnittText.griffAnfang : SchnittText.griffEnde)
        .accessibilityAdjustableAction { richtung in
            let schritt = richtung == .increment ? SchnittText.schrittMs : -SchnittText.schrittMs
            arbeit.aendern { a, jetzt in a.kante(teil: teil, seite: seite, umMs: schritt, jetzt: jetzt) }
        }
        .accessibilityIdentifier(Bedienkennung.schneiden(anfang ? "kante_anfang" : "kante_ende"))
    }

    /// Auftrag SL: Steht der Finger mit der Kante am Bildschirmrand, läuft der Film unter ihr weiter (Tempo aus dem Kern:
    /// `SchnittAusschnitt.randSchub`), bis der Finger zurückgeht, loslässt oder die Kante an ihrer Grenze ist.
    private func randLaufen(breite: CGFloat) {
        guard randLauf == nil else { return }
        randLauf = Task { @MainActor in
            while !Task.isCancelled, arbeit.zug != nil {
                let schub = SchnittAusschnitt.randSchub(
                    fingerX: Double(fingerX), breite: Double(breite), rand: Double(Self.randAbstand))
                if schub != 0, arbeit.kanteAmRand(bewegungMs: fingerMs, schrittMs: massstab.ms(punkte: schub * Self.randTakt)) {
                    Haptik.gib(.auswahl)
                }
                try? await Task.sleep(for: .seconds(Self.randTakt))
            }
            // Abgebrochen hat ihn das Loslassen (das den Lauf schon freigibt); ein neuer Zug hat dann vielleicht schon einen
            // eigenen Lauf, den dieser nicht löschen darf.
            if !Task.isCancelled { randLauf = nil }
        }
    }

    /// Der Zeiger: fest in der Mitte.
    private func zeiger(_ breite: CGFloat) -> some View {
        ZeitLeistenZeiger(zeigerMs: zeigerMs, breite: breite, hoehe: bildHoehe + Self.marke,
                          kennung: Bedienkennung.schneiden("zeiger"), springen: { arbeit.springen(zuMs: $0) })
    }
}

/// Ein Bild aus einer Datei (Kern `SchnittBild`), gelesen von `FilmBilder`. Solange es lädt (oder ohne Datei), die ruhige Fläche;
/// kommt ein neues Bild, bleibt das alte stehen, bis das neue da ist (kein Flackern beim Ziehen).
struct FilmBildKachel: View {
    let bild: SchnittBild?
    let bilder: FilmBilder?
    /// Die längere Seite in Pixeln.
    let kante: CGFloat
    /// Genau an der Stelle (Bild an der Kante) statt in der Nähe.
    var genau = false

    @State private var geladen: FilmBildDaten?

    /// Beim Ziehen kommen viele Wünsche hintereinander: erst lesen, wenn der Finger so lange an einer Stelle bleibt.
    private static let ruheMs = 60

    var body: some View {
        ZStack {
            // Genau (über dem Film): durchsichtig, bis das Bild da ist; sonst die ruhige Fläche.
            if genau { Color.clear } else { Farbe.vorschau.wert }
            if let geladen {
                Image(decorative: geladen.bild, scale: 1)
                    .resizable()
                    .scaledToFill()
            }
        }
        .clipped()
        .task(id: bild) {
            guard let bild, let bilder else {
                geladen = nil
                return
            }
            if genau {
                try? await Task.sleep(for: .milliseconds(Self.ruheMs))
                if Task.isCancelled { return }
            }
            let neu = await bilder.bild(bild, kante: kante, genau: genau)
            if !Task.isCancelled, let neu { geladen = neu }
        }
    }
}
