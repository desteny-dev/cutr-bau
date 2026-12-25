import SwiftUI
import DrehKern

// Auftrag SN: die Schnitt-Fläche, ein eigener Baustein (die Seite in der App und der Katalog zeigen genau sie). Oben groß der Film,
// darunter die Zeit mit Rückgängig und Wiederholen, die Timeline mit echten Bildern, eine Zeile zum Gewählten und nur die Symbole,
// die es für genau das Gewählte gibt (Kern `moeglichkeiten`). Sie rechnet nichts: Was gilt, kommt aus dem Kern, jede Änderung geht
// über `SchnittArbeit`.

struct SchnittFlaeche: View {
    @Bindable var arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    /// Breite durch Höhe des Bildes (Bildformat des Videos).
    let verhaeltnis: CGFloat
    /// Öffnet die Seite „Takes“ (alle Takes mit Vorschau).
    let alleTakes: () -> Void
    /// Nur Katalog und Bilder: das Blatt mit den Takes fest gezeichnet.
    var blattFest = false

    @Environment(\.openURL) private var oeffneAdresse
    @Environment(\.displayScale) private var displayScale
    /// Nachtrag FP2: auf der Film-Seite der Platz, den Bild und Griff im Dreh haben; nil = die Fläche teilt sich selbst auf.
    @Environment(\.schnittPlatz) private var platz

    /// So viel der Seite bleibt über einem fest gezeichneten Blatt sichtbar (Katalog).
    private static let blattAbstandOben: CGFloat = 120
    /// So breit ist ein Take im Raster mindestens.
    private static let rasterBreite: CGFloat = 104
    /// Die längere Seite eines Take-Bildes (Punkte; gelesen in Pixeln).
    private static let takeBildKante: CGFloat = 160
    /// Abgeschaltete Symbole.
    private static let blass: Double = 0.35
    /// Nachtrag FP2: so klein werden die Bilder der Timeline im Platz der Film-Seite höchstens.
    private static let kleinsteBilder: CGFloat = 40

    var body: some View {
        if blattFest {
            BlattVorschau(titel: takesTitel, abstandOben: Self.blattAbstandOben) {
                seite
            } inhalt: {
                takesInhalt
            }
        } else {
            seite
                .blatt(istOffen: $arbeit.takesOffen, titel: takesTitel) {
                    takesInhalt
                }
        }
    }

    @ViewBuilder
    private var seite: some View {
        if let platz {
            seiteImPlatz(platz)
                .background(Farbe.hintergrund.wert)
                .rueckgaengigHinweis($arbeit.hinweis) { _ in arbeit.rueckgaengig() }
        } else {
            VStack(spacing: Abstand.box) {
                grossesBild
                    .frame(maxWidth: .infinity, maxHeight: Mass.wiedergabeHoehe)
                VStack(spacing: Abstand.mittel) {
                    zeitZeile
                    SchnittTimeline(arbeit: arbeit, ansicht: ansicht)
                        .padding(.horizontal, -Abstand.seite)
                }
                unten
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Farbe.hintergrund.wert)
            .rueckgaengigHinweis($arbeit.hinweis) { _ in arbeit.rueckgaengig() }
        }
    }

    /// Nachtrag FP2, auf der Film-Seite: Bild und Griff stehen, wo sie im Dreh stehen, und sind so groß; darunter füllen die Zeit,
    /// die (größere) Timeline und die Möglichkeiten des Gewählten den Platz, den im Dreh Text, Timeline und Leiste haben.
    private func seiteImPlatz(_ platz: SchnittPlatz) -> some View {
        VStack(spacing: 0) {
            grossesBild
                .frame(maxWidth: .infinity)
                .frame(height: platz.bild)
                .background(Color.black, in: Rundung.rund(Radius.kachelBild))
            ZStack {
                if platz.griff {
                    // Der Griff des Dreh an derselben Stelle; die Höhen zieht man im Dreh.
                    Capsule()
                        .fill(Farbe.nebentext.wert.opacity(Self.blass))
                        .frame(width: Mass.aufnahmeGriffStrich.width, height: Mass.aufnahmeGriffStrich.height)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: platz.luecke)
            VStack(spacing: Abstand.mittel) {
                zeitZeile
                GeometryReader { geo in
                    SchnittTimeline(arbeit: arbeit, ansicht: ansicht,
                                    bildHoehe: max(Self.kleinsteBilder, geo.size.height - SchnittTimeline.markenHoehe))
                }
                .frame(minHeight: Self.kleinsteBilder + SchnittTimeline.markenHoehe)
                unten
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var gewaehltesStueck: SchnittAnsichtStueck? {
        guard case .stueck(let teil) = arbeit.auswahl else { return nil }
        return ansicht.stueck(teil: teil)
    }

    // MARK: Großes Bild

    /// Der Film. Wird eine Kante oder ein Griff gezogen, zeigt er genau das Bild an dieser Stelle.
    private var grossesBild: some View {
        let spieler = arbeit.spieler
        let kante = Mass.wiedergabeHoehe * displayScale
        return ZStack {
            if let player = spieler.player, spieler.hatBild {
                SpielerFlaeche(player: player)
            } else if let bilder = arbeit.bilder, let bild = ansicht.film.bild(beiMs: arbeit.zeigerMs) {
                FilmBildKachel(bild: bild, bilder: bilder, kante: kante)
            } else {
                AufnahmeBildPlatzhalter()
            }
            if let bilder = arbeit.bilder, let vorschau = arbeit.vorschauBild {
                FilmBildKachel(bild: vorschau, bilder: bilder, kante: kante, genau: true)
            }
            if arbeit.vorschauBild == nil, ansicht.film.fehltBei(ms: arbeit.zeigerMs) {
                Farbe.karte.wert
                Text(SchneidenInhalt.fehltWort)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.text.wert)
            }
            if arbeit.zug == nil, arbeit.raus == nil, !spieler.laeuft, !spieler.hatBild {
                Image(systemName: "play.fill")
                    .font(Schrift.plus.font)
                    .foregroundStyle(Farbe.text.wert)
                    .accessibilityHidden(true)
            }
        }
        .aspectRatio(verhaeltnis, contentMode: .fit)
        .overlay(alignment: .top) { kantenHinweis }
        .clipShape(Rundung.rund(Radius.kachelBild))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { spieler.umschalten() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spieler.laeuft ? SchnittText.anhalten : SchnittMoeglichkeit.abspielen.wort)
        .accessibilityValue(SchnittText.zeit(arbeit.zeigerMs, von: ansicht.dauerMs))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { spieler.umschalten() }
        .accessibilityIdentifier(Bedienkennung.schneiden("film"))
    }

    /// Solange eine Kante gezogen wird: welche und um wie viel.
    @ViewBuilder
    private var kantenHinweis: some View {
        if let z = arbeit.zug {
            Text(SchnittText.kantenHinweis(z.seite, umMs: z.umMs))
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
                .padding(.horizontal, Abstand.normal)
                .padding(.vertical, Abstand.klein)
                .background(Farbe.karte.wert, in: Capsule())
                .padding(.top, Abstand.normal)
                .accessibilityIdentifier(Bedienkennung.schneiden("kante_hinweis"))
        }
    }

    // MARK: Zeit, Rückgängig, Wiederholen

    private var zeitZeile: some View {
        HStack(spacing: Abstand.mittel) {
            Text(SchnittText.zeit(arbeit.zeigerMs, von: ansicht.dauerMs))
                .font(Schrift.nebentext.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .accessibilityIdentifier(Bedienkennung.schneiden("zeit"))
            Spacer(minLength: Abstand.mittel)
            kleinerKnopf("arrow.uturn.backward", SchnittText.rueckgaengig, aktiv: arbeit.bearbeitung?.kannRueckgaengig ?? false,
                         kennung: Bedienkennung.schneiden("rueckgaengig")) { arbeit.rueckgaengig() }
            kleinerKnopf("arrow.uturn.forward", SchnittText.wiederholen, aktiv: arbeit.bearbeitung?.kannWiederholen ?? false,
                         kennung: Bedienkennung.schneiden("wiederholen")) { arbeit.wiederholen() }
        }
    }

    private func kleinerKnopf(_ symbol: String, _ wort: String, aktiv: Bool, kennung: String,
                              aktion: @escaping () -> Void) -> some View {
        Taste(haptik: .leicht, aktion: aktion) {
            Image(systemName: symbol)
                .font(Schrift.symbol.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .contentShape(Rectangle())
        }
        .disabled(!aktiv)
        .opacity(aktiv ? 1 : Self.blass)
        .accessibilityLabel(wort)
        .accessibilityIdentifier(kennung)
    }

    // MARK: Unter der Timeline

    @ViewBuilder
    private var unten: some View {
        switch arbeit.werkzeug {
        case .keins:
            VStack(spacing: Abstand.normal) {
                auswahlZeile
                symbolLeiste
                sichernZeile
            }
        case .kamera:
            kameraWahl
        case .bewerten:
            bewertenWahl
        case .raus:
            rausWahl
        }
    }

    /// Was gewählt ist, in einer Zeile.
    @ViewBuilder
    private var auswahlZeile: some View {
        switch arbeit.auswahl {
        case .nichts:
            if !ansicht.film.fehlende.isEmpty {
                WarnZeile(FilmSichernText.fehlen(ansicht.film.fehlende.count))
            }
        case .stueck(let teil):
            if let s = ansicht.stueck(teil: teil) {
                VStack(spacing: Abstand.klein) {
                    Text(s.name)
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                    Nebentext(ansicht.stueckZeile(teil: teil))
                }
                .multilineTextAlignment(.center)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(Bedienkennung.schneiden("gewaehlt"))
            }
        case .schnittstelle(let teil):
            if let n = ansicht.naehte.first(where: { $0.teilId == teil }) {
                Text(SchnittText.naht(n.art))
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .accessibilityIdentifier(Bedienkennung.schneiden("gewaehlt"))
            }
        case .pause(let teil, let von):
            if let p = ansicht.pause(teil: teil, drehVonMs: von) {
                VStack(spacing: Abstand.klein) {
                    Text(SchnittText.pause(ansicht.stueck(teil: teil)?.name ?? "", ms: p.dauerMs))
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                    Nebentext(SchnittText.stilleZeile(an: ansicht.stilleAn, anzahl: ansicht.stilleAnzahl, ms: ansicht.stilleMs))
                }
                .multilineTextAlignment(.center)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(Bedienkennung.schneiden("gewaehlt"))
            }
        }
    }

    /// Nur die Symbole für genau das Gewählte.
    private var symbolLeiste: some View {
        HStack(alignment: .top, spacing: Abstand.normal) {
            ForEach(arbeit.moeglichkeiten, id: \.self) { m in
                symbolKnopf(m)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.schneiden("leiste"))
    }

    private func symbolKnopf(_ m: SchnittMoeglichkeit) -> SchnittSymbolKnopf {
        let spieler = arbeit.spieler
        switch m {
        case .abspielen:
            return SchnittSymbolKnopf(
                symbol: spieler.laeuft ? "pause.fill" : m.symbol, wort: spieler.laeuft ? SchnittText.anhalten : m.wort,
                aktiv: !ansicht.film.istLeer, kennung: Bedienkennung.schneiden("abspielen")) { spieler.umschalten() }
        case .sichern:
            let quelle = arbeit.quelle
            return SchnittSymbolKnopf(
                symbol: m.symbol, wort: m.wort, aktiv: arbeit.sicherer.stand == .bereit && !ansicht.film.istLeer,
                kennung: Bedienkennung.schneiden("sichern")) { arbeit.sicherer.sichern(quelle) }
        case .takes:
            return SchnittSymbolKnopf(symbol: m.symbol, wort: m.wort, kennung: Bedienkennung.schneiden("takes")) {
                arbeit.takesOffen = true
            }
        case .raus:
            return SchnittSymbolKnopf(symbol: m.symbol, wort: m.wort, kennung: Bedienkennung.schneiden("stelle_raus")) {
                arbeit.rausBeginnt()
            }
        case .kamera:
            return SchnittSymbolKnopf(symbol: m.symbol, wort: m.wort, kennung: Bedienkennung.schneiden("kamera")) {
                arbeit.werkzeug = .kamera
            }
        case .bewerten:
            return SchnittSymbolKnopf(symbol: m.symbol, wort: m.wort, kennung: Bedienkennung.schneiden("bewerten")) {
                arbeit.werkzeug = .bewerten
            }
        case .uebergang(let art):
            let teil = arbeit.auswahl.teil
            let jetzt = ansicht.naehte.first { $0.teilId == teil }?.art
            return SchnittSymbolKnopf(
                symbol: m.symbol, wort: m.wort, gewaehlt: jetzt == art,
                kennung: Bedienkennung.schneiden("uebergang_" + art.rawValue)) {
                guard let teil, jetzt != art else { return }
                arbeit.aendern { a, zeit in a.uebergang(teil: teil, art, jetzt: zeit) }
            }
        case .pause:
            let raus = pauseRaus
            return SchnittSymbolKnopf(
                symbol: m.symbol, wort: raus ? SchnittTexte.pauseRaus : SchnittTexte.pauseBleibt, gewaehlt: raus,
                kennung: Bedienkennung.schneiden("pause_umschalten")) { pauseUmschalten() }
        case .stilleUeberall:
            let an = ansicht.stilleAn
            return SchnittSymbolKnopf(
                symbol: m.symbol, wort: m.wort, gewaehlt: an, kennung: Bedienkennung.schneiden("alle_pausen")) {
                arbeit.aendern { a, _ in a.stille(raus: !an) }
            }
        }
    }

    private var pauseRaus: Bool {
        guard case .pause(let teil, let von) = arbeit.auswahl else { return false }
        return ansicht.pause(teil: teil, drehVonMs: von)?.raus ?? false
    }

    private func pauseUmschalten() {
        guard case .pause(let teil, let von) = arbeit.auswahl else { return }
        arbeit.aendern { a, jetzt in
            guard let p = a.pause(teil: teil, drehVonMs: von) else { return nil }
            return a.pauseUmschalten(p, jetzt: jetzt)
        }
    }

    // MARK: Werkzeuge

    private func werkzeugKopf(_ titel: String) -> some View {
        HStack(spacing: Abstand.mittel) {
            Beschriftung(titel)
            Spacer(minLength: Abstand.mittel)
            Taste(haptik: .leicht, aktion: { arbeit.werkzeug = .keins }) {
                Image(systemName: "xmark")
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .frame(width: Mass.tippMin, height: Mass.tippMin)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(SchnittText.schliessen)
            .accessibilityIdentifier(Bedienkennung.schneiden("werkzeug_zu"))
        }
    }

    /// Die Kameras als Buchstaben. Steht der Zeiger im Stück, gilt die Wahl ab dort (Kern teilt), sonst für das ganze Stück.
    @ViewBuilder
    private var kameraWahl: some View {
        if let s = gewaehltesStueck {
            let zeiger = arbeit.zeigerMs
            let ab: Int? = zeiger > s.filmVonMs && zeiger < s.filmBisMs ? zeiger : nil
            let teil = s.teilId
            VStack(spacing: Abstand.normal) {
                werkzeugKopf(SchnittMoeglichkeit.kamera.wort)
                HStack(spacing: Abstand.normal) {
                    ForEach(ansicht.kamerasMitBild(teil: teil, filmMs: ab), id: \.buchstabe) { k in
                        Taste(haptik: .auswahl, aktion: {
                            guard !k.gewaehlt else { return }
                            let b = k.buchstabe
                            arbeit.aendern { a, jetzt in a.kamera(teil: teil, buchstabe: b, filmMs: ab, jetzt: jetzt) }
                        }) {
                            Text(k.buchstabe.rawValue)
                                .font(Schrift.knopf.font)
                                .foregroundStyle(k.gewaehlt ? Farbe.aufAkzent.wert : Farbe.text.wert)
                                .frame(width: Mass.knopfHoehe, height: Mass.knopfHoehe)
                                .background(k.gewaehlt ? Farbe.akzent.wert : Farbe.fuellung.wert, in: Circle())
                                .contentShape(Circle())
                        }
                        .accessibilityLabel(SchnittText.kameraVorlesen(k.buchstabe))
                        .accessibilityAddTraits(k.gewaehlt ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier(Bedienkennung.schneiden("kamera_" + k.buchstabe.rawValue))
                    }
                }
            }
        }
    }

    /// gut · teils gut · schlecht für den Take im Stück (◇ Empfehlung, ◆ deine).
    @ViewBuilder
    private var bewertenWahl: some View {
        if let s = gewaehltesStueck, let takeId = s.takeId {
            let blick = ansicht.takes(teil: s.teilId).first { $0.takeId == takeId }?.blick
            let deine = blick?.nutzer?.wert
            VStack(spacing: Abstand.normal) {
                werkzeugKopf(SchnittText.bewertung)
                HStack(spacing: Abstand.mittel) {
                    ForEach(AufnahmeBewertung.allCases, id: \.self) { wert in
                        Chip(SchnittText.bewertungsPlatz(wert, empfehlung: blick?.empfehlung?.wert, deine: deine),
                             gewaehlt: deine == wert) {
                            guard deine != wert else { return }
                            arbeit.aendern { a, jetzt in a.bewerte(takeId: takeId, wert: wert, jetzt: jetzt) }
                        }
                        .accessibilityIdentifier(Bedienkennung.schneiden("bewertung_" + wert.rawValue))
                    }
                }
            }
        }
    }

    /// „Stelle raus“: Die zwei Griffe stehen auf der Timeline; hier steht, was herausgeht.
    @ViewBuilder
    private var rausWahl: some View {
        if let r = arbeit.raus {
            VStack(spacing: Abstand.normal) {
                Text(SchnittText.rausSpanne(vonMs: r.vonMs, bisMs: r.bisMs))
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .accessibilityIdentifier(Bedienkennung.schneiden("raus_spanne"))
                HStack(spacing: Abstand.mittel) {
                    Knopf(SchnittText.abbrechen, art: .neben, kompakt: true) { arbeit.rausAbbrechen() }
                        .accessibilityIdentifier(Bedienkennung.schneiden("raus_abbrechen"))
                    Knopf(SchnittText.raus, symbol: "scissors", kompakt: true) { arbeit.rausBestaetigt() }
                        .accessibilityIdentifier(Bedienkennung.schneiden("raus"))
                }
            }
        }
    }

    // MARK: Film sichern

    /// Nach dem Tipp auf „Film sichern“: der Fortschritt, dann der Weg in Fotos. Gesichert wird genau der Film im Spieler.
    @ViewBuilder
    private var sichernZeile: some View {
        let sicherer = arbeit.sicherer
        switch sicherer.stand {
        case .bereit:
            EmptyView()
        case .baut:
            VStack(spacing: Abstand.mittel) {
                ProgressView(value: sicherer.fortschritt)
                    .tint(Farbe.akzent.wert)
                Nebentext(FilmSichernText.bildschirmBleibt)
                Knopf(FilmSichernText.abbrechen, art: .neben) { sicherer.abbrechen() }
                    .accessibilityIdentifier(Bedienkennung.filmSichern("abbrechen"))
            }
        case .fertig:
            VStack(spacing: Abstand.mittel) {
                Nebentext(FilmSichernText.fertigSatz)
                Knopf(FilmSichernText.inFotos, symbol: "photo.on.rectangle", art: .neben) {
                    if let adresse = URL(string: FilmSichernText.fotosAdresse) { oeffneAdresse(adresse) }
                }
                .accessibilityIdentifier(Bedienkennung.filmSichern("fotos"))
            }
        case .fehler(let satz):
            let quelle = arbeit.quelle
            VStack(spacing: Abstand.mittel) {
                WarnZeile(satz)
                Knopf(FilmSichernText.nochmal, art: .neben) { sicherer.sichern(quelle) }
                    .accessibilityIdentifier(Bedienkennung.filmSichern("nochmal"))
            }
        }
    }

    // MARK: Takes

    private var takesTitel: String {
        gewaehltesStueck.map { SchnittText.takesFuer($0.name) } ?? SchnittMoeglichkeit.takes.wort
    }

    /// Die Takes des gewählten Stücks mit Bildern, als Raster oder Liste. Ein Tipp nimmt den Take (das Blatt geht zu).
    @ViewBuilder
    private var takesInhalt: some View {
        if let s = gewaehltesStueck {
            let zeilen = ansicht.takes(teil: s.teilId)
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.box) {
                    HStack(spacing: Abstand.mittel) {
                        Spacer(minLength: 0)
                        AnsichtWahl(gewaehlt: $arbeit.takeAnsicht,
                                    kennungListe: Bedienkennung.schneiden("takes_liste"),
                                    kennungRaster: Bedienkennung.schneiden("takes_raster"))
                    }
                    if arbeit.takeAnsicht == .raster {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.rasterBreite), spacing: Abstand.mittel)],
                                  alignment: .leading, spacing: Abstand.normal) {
                            ForEach(zeilen, id: \.wahl) { z in
                                takeKachel(z, teil: s.teilId)
                            }
                        }
                    } else {
                        Karte {
                            ForEach(zeilen, id: \.wahl) { z in
                                takeZeile(z, teil: s.teilId)
                            }
                        }
                    }
                    Knopf(SchnittText.alleTakes, symbol: "rectangle.stack", art: .neben) {
                        arbeit.takesOffen = false
                        alleTakes()
                    }
                    .accessibilityIdentifier(Bedienkennung.schneiden("alle_takes"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, Mass.platzUnten)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func nimm(_ z: SchnittTakeZeile, teil: Kennung) {
        arbeit.takesOffen = false
        guard !z.wahl.gewaehlt else { return }
        let drehId = z.wahl.drehId
        let nummer = z.wahl.nummer
        arbeit.aendern { a, jetzt in a.tausche(teil: teil, drehId: drehId, nummer: nummer, jetzt: jetzt) }
    }

    private func takeBild(_ z: SchnittTakeZeile, teil: Kennung) -> some View {
        ZStack {
            if let bilder = arbeit.bilder, let bild = ansicht.takeBild(teil: teil, drehId: z.wahl.drehId, nummer: z.wahl.nummer) {
                FilmBildKachel(bild: bild, bilder: bilder, kante: Self.takeBildKante * displayScale)
            } else {
                AufnahmeBildPlatzhalter()
            }
        }
    }

    /// „◇ gut   ◆ teils gut“ (Empfehlung und deine, getrennt); nil, wenn es keine gibt.
    private func bewertungText(_ z: SchnittTakeZeile) -> String? {
        let beide = [z.blick?.empfehlung, z.blick?.nutzer].compactMap { $0 }
        return beide.isEmpty ? nil : beide.map { $0.kurzText }.joined(separator: "   ")
    }

    private func takeKachel(_ z: SchnittTakeZeile, teil: Kennung) -> some View {
        let gewaehlt = z.wahl.gewaehlt
        return Taste(haptik: .auswahl, aktion: { nimm(z, teil: teil) }) {
            VStack(alignment: .leading, spacing: Abstand.klein) {
                takeBild(z, teil: teil)
                    .aspectRatio(verhaeltnis, contentMode: .fit)
                    .clipShape(Rundung.rund(Radius.kachelBild))
                    .overlay {
                        if gewaehlt {
                            Rundung.rund(Radius.kachelBild)
                                .strokeBorder(Farbe.akzent.wert, lineWidth: Mass.auswahlRahmen)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if gewaehlt {
                            Image(systemName: "checkmark.circle.fill")
                                .font(Schrift.symbol.font)
                                .foregroundStyle(Farbe.akzent.wert, Farbe.aufAkzent.wert)
                                .padding(Abstand.mittel)
                        }
                    }
                TakeTexte(titel: SchnittText.take(z.wahl.nummer),
                          unten: SchnittText.takeUnten(dauerMs: z.wahl.dauerMs, inhalt: z.inhalt),
                          bewertung: bewertungText(z))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(gewaehlt ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(Bedienkennung.schneiden("take_" + String(z.wahl.nummer)))
    }

    private func takeZeile(_ z: SchnittTakeZeile, teil: Kennung) -> some View {
        let gewaehlt = z.wahl.gewaehlt
        return Taste(haptik: .auswahl, stil: .zeile, aktion: { nimm(z, teil: teil) }) {
            HStack(spacing: Abstand.normal) {
                takeBild(z, teil: teil)
                    .frame(width: Mass.bildPlatz.width, height: Mass.bildPlatz.height)
                    .clipShape(Rundung.rund(Radius.vorschau))
                TakeTexte(titel: SchnittText.take(z.wahl.nummer),
                          unten: SchnittText.takeUnten(dauerMs: z.wahl.dauerMs, inhalt: z.inhalt),
                          bewertung: bewertungText(z))
                Spacer(minLength: Abstand.mittel)
                if gewaehlt {
                    Image(systemName: "checkmark")
                        .font(Schrift.knopf.font)
                        .foregroundStyle(Farbe.akzent.wert)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Abstand.normal)
            .padding(.vertical, Abstand.normal)
            .frame(maxWidth: .infinity, minHeight: Mass.zeileMin, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(gewaehlt ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(Bedienkennung.schneiden("take_" + String(z.wahl.nummer)))
    }
}

/// Ein Symbol der Leiste unter der Timeline: ein Kreis so groß wie ein Knopf, darunter das Wort. Gewählt (Übergang, der gilt;
/// Pause raus) = Akzent-Fläche.
private struct SchnittSymbolKnopf: View {
    let symbol: String
    let wort: String
    var gewaehlt = false
    var aktiv = true
    let kennung: String
    let aktion: () -> Void

    /// So breit ist ein Platz mindestens (das Wort darunter darf etwas breiter sein als der Kreis).
    private static let breite: CGFloat = 64
    private static let blass: Double = 0.35

    var body: some View {
        Taste(haptik: .leicht, aktion: aktion) {
            VStack(spacing: Abstand.klein) {
                Image(systemName: symbol)
                    .font(Schrift.knopf.font)
                    .foregroundStyle(gewaehlt ? Farbe.aufAkzent.wert : Farbe.text.wert)
                    .frame(width: Mass.knopfHoehe, height: Mass.knopfHoehe)
                    .background(gewaehlt ? Farbe.akzent.wert : Farbe.fuellung.wert, in: Circle())
                Text(wort)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(minWidth: Self.breite)
            .contentShape(Rectangle())
        }
        .disabled(!aktiv)
        .opacity(aktiv ? 1 : Self.blass)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(wort)
        .accessibilityAddTraits(gewaehlt ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(kennung)
    }
}

/// Nachtrag FP2: Auf der Film-Seite sitzen Bild und Griff im Schnitt an denselben Plätzen und in denselben Größen wie im Dreh. Die
/// Film-Seite gibt der Schnitt-Fläche dafür den Platz mit (über die Umgebung, weil die Schnitt-Seite als fertige Ansicht hereinkommt).
struct SchnittPlatz: Equatable {
    /// Die Höhe des Bildes (wie im Dreh).
    var bild: CGFloat
    /// Der Abstand unter dem Bild (mit Plan die Lücke des Griffs, ohne Plan der Abstand zur Reihe).
    var luecke: CGFloat
    /// Mit Plan: der Griff in der Lücke.
    var griff: Bool
}

extension EnvironmentValues {
    @Entry var schnittPlatz: SchnittPlatz? = nil
}
