import SwiftUI
import DrehKern

// Auftrag D11: die Seite „Schneiden“ (Konzept DA 4.12, Plan SC1–SC3). Oben der Film (der Spieler aus E06), darunter die Reihen
// Kapitel · Stücke · Kamera mit dem Zeiger, darunter das gewählte Stück mit seinen Knöpfen. Jede Änderung rechnet den Film neu
// und ist 5 s rückgängig (dazu der Knopf ↶ oben an den Reihen, solange es etwas zurückzunehmen gibt). Unten fest: „Film sichern“.
// In der App (24.12.): der echte Rohschnitt zum Ansehen, die Takes und „Film sichern“ in Fotos (`rohschnittInhalt`).
// PLATZHALTER: Das Bearbeiten (Reihen, Blätter) zeigt nur der Katalog. Es rechnet im `SchnittModell` und speichert nichts;
// in die App kommt es, wenn es wirklich speichert.

/// Die Blätter der Schnitt-Seite.
enum SchnittBlatt: String, Identifiable, Hashable {
    case take
    case kamera
    case uebergang
    case stille

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .take: return SchnittText.take
        case .kamera: return SchnittText.kamera
        case .uebergang: return SchnittText.uebergang
        case .stille: return SchnittText.stille
        }
    }
}

/// Nur für Katalog und Bilder: ein festes Modell, ein offenes Blatt (fest gezeichnet), „Stelle raus“ und der Rückgängig-Hinweis.
struct SchnittVorgabe {
    var modell: SchnittModell
    var blatt: SchnittBlatt?
    var spanne: RausSpanne?
    /// Der Satz des Rückgängig-Hinweises; mit `vorher` steht auch der Knopf ↶ an den Reihen.
    var hinweis: String?
    var vorher: SchnittModell?

    init(modell: SchnittModell, blatt: SchnittBlatt? = nil, spanne: RausSpanne? = nil, hinweis: String? = nil, vorher: SchnittModell? = nil) {
        self.modell = modell
        self.blatt = blatt
        self.spanne = spanne
        self.hinweis = hinweis
        self.vorher = vorher
    }
}

/// Die Knöpfe des gewählten Stücks.
private enum StueckKnopf: String, Identifiable {
    case take
    case kamera
    case uebergang
    case teilen
    case raus

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .take: return SchnittText.take
        case .kamera: return SchnittText.kamera
        case .uebergang: return SchnittText.uebergang
        case .teilen: return SchnittText.hierTeilen
        case .raus: return SchnittText.stelleRaus
        }
    }

    var symbol: String {
        switch self {
        case .take: return "rectangle.stack"
        case .kamera: return "video"
        case .uebergang: return "arrow.left.arrow.right"
        case .teilen: return "rectangle.split.2x1"
        case .raus: return "scissors"
        }
    }
}

struct SchnittSeite: View {
    @Environment(AppZustand.self) private var zustand
    let videoId: Kennung
    private let vorgabe: SchnittVorgabe?
    private let oeffne: (Ziel) -> Void

    @State private var modell: SchnittModell?
    @State private var quelle: FilmQuelle?
    /// Die Fassungen vor jeder Änderung (die letzte zuerst zurück).
    @State private var verlauf: [SchnittModell]
    @State private var hinweis: RueckgaengigEintrag?
    @State private var blatt: SchnittBlatt?
    @State private var spanne: RausSpanne?
    @State private var sicherer = FilmSicherer()
    @Environment(\.openURL) private var oeffneAdresse

    /// So viel der Seite bleibt über einem fest gezeichneten Blatt sichtbar (Katalog).
    private static let blattAbstandOben: CGFloat = 120

    init(videoId: Kennung, vorgabe: SchnittVorgabe? = nil, oeffne: @escaping (Ziel) -> Void = { _ in }) {
        self.videoId = videoId
        self.vorgabe = vorgabe
        self.oeffne = oeffne
        _modell = State(initialValue: vorgabe?.modell)
        _verlauf = State(initialValue: vorgabe?.vorher.map { [$0] } ?? [])
        _hinweis = State(initialValue: vorgabe?.hinweis.map { RueckgaengigEintrag(text: $0) })
        _spanne = State(initialValue: vorgabe?.spanne)
    }

    var body: some View {
        if let fest = vorgabe?.blatt {
            // Das Blatt fest unten gezeichnet (der Bilder-Test zeichnet das System-Blatt nicht).
            BlattVorschau(titel: fest.titel, abstandOben: Self.blattAbstandOben) {
                seite
            } inhalt: {
                blattInhalt(fest)
            }
        } else {
            seite
        }
    }

    private var seite: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.box) {
                if let modell {
                    if modell.stuecke.isEmpty {
                        leer
                    } else if vorgabe == nil {
                        rohschnittInhalt
                    } else {
                        inhalt(modell)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .rueckgaengigHinweis($hinweis) { _ in zurueck() }
        .safeAreaInset(edge: .bottom, spacing: 0) { unten }
        .background(Farbe.hintergrund.wert)
        .navigationTitle(SchneidenEinstieg.titel)
        .navigationBarTitleDisplayMode(.inline)
        .blatt(wert: $blatt, titel: { $0.titel }) { art in
            blattInhalt(art)
        }
        .onChange(of: modell?.gewaehlt) { _, _ in spanne = nil }
        .task { laden() }
    }

    // MARK: Laden

    private func laden() {
        // Jedes Mal neu, wenn die Seite kommt: Auf „Takes“ kann sich geändert haben, welcher Take gilt.
        guard vorgabe == nil else { return }
        guard let video = zustand.video(kennung: videoId) else {
            modell = SchnittModell.aus(film: .leer)
            return
        }
        let geladen = zustand.filmQuelle(von: video)
        guard geladen.film != quelle?.film else { return }
        quelle = geladen
        sicherer.zuruecksetzen()
        modell = SchnittModell.aus(film: geladen.film)
    }

    /// Breite durch Höhe des Bildes: das Bildformat des Videos (Kern).
    private var verhaeltnis: CGFloat {
        zustand.video(kennung: videoId)?.art.bildformat.seitenverhaeltnis ?? Bildformat.quer.seitenverhaeltnis
    }

    // MARK: Ändern und zurück

    /// Eine Änderung am Film: die Fassung davor merken, den Hinweis zeigen (5 s rückgängig).
    private func aendern(_ aenderung: (inout SchnittModell) -> String) {
        guard var neu = modell else { return }
        let vorher = neu
        let text = aenderung(&neu)
        guard !text.isEmpty, neu != vorher else { return }
        verlauf.append(vorher)
        Bewegung.mit(.wechsel) { modell = neu }
        hinweis = RueckgaengigEintrag(text: text)
    }

    /// Zeiger und Wahl: keine Änderung am Film, darum nichts rückgängig zu machen.
    private func bewegen(_ schritt: (inout SchnittModell) -> Void) {
        guard var neu = modell else { return }
        schritt(&neu)
        modell = neu
    }

    private func zurueck() {
        guard let letzte = verlauf.popLast() else { return }
        Bewegung.mit(.wechsel) { modell = letzte }
        spanne = nil
    }

    // MARK: Leer

    /// Noch nichts gedreht, das gilt: Die leere Stelle ist der Eingang zum Drehen.
    private var leer: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            Eingang(DrehEinstieg.knopf, symbol: "video", kennung: Bedienkennung.schneiden("drehen")) {
                zustand.drehWunsch = videoId
            }
            Nebentext(SchneidenInhalt.leerWort)
                .accessibilityIdentifier(Bedienkennung.schneiden("leer"))
        }
    }

    // MARK: Der Rohschnitt in der App

    /// Der Film, wie er gesichert wird, und der Weg zu den Takes.
    @ViewBuilder
    private var rohschnittInhalt: some View {
        if let quelle {
            Karte {
                WiedergabeAnsicht(quelle: quelle, seitenverhaeltnis: verhaeltnis)
                    .id(quelle.film)
                    .padding(Abstand.normal)
            }
            .accessibilityIdentifier(Bedienkennung.schneiden("film"))
            if !quelle.film.fehlende.isEmpty {
                WarnZeile(FilmSichernText.fehlen(quelle.film.fehlende.count))
            }
            Knopf(SchnittText.alleTakes, symbol: "rectangle.stack", art: .neben) { oeffne(.takes(videoId)) }
                .accessibilityIdentifier(Bedienkennung.schneiden("alle_takes"))
        }
    }

    /// Unten: sichern, der Fortschritt, dann der Weg in Fotos.
    private func sichernLeiste(_ quelle: FilmQuelle) -> some View {
        FussLeiste {
            VStack(alignment: .leading, spacing: Abstand.mittel) {
                switch sicherer.stand {
                case .bereit:
                    Knopf(SchnittText.filmSichern, symbol: "square.and.arrow.down") { sicherer.sichern(quelle) }
                        .accessibilityIdentifier(Bedienkennung.schneiden("sichern"))
                case .baut:
                    ProgressView(value: sicherer.fortschritt)
                        .tint(Farbe.akzent.wert)
                    Nebentext(FilmSichernText.bildschirmBleibt)
                    Knopf(FilmSichernText.abbrechen, art: .neben) { sicherer.abbrechen() }
                        .accessibilityIdentifier(Bedienkennung.filmSichern("abbrechen"))
                case .fertig:
                    Nebentext(FilmSichernText.fertigSatz)
                    Knopf(FilmSichernText.inFotos, symbol: "photo.on.rectangle") {
                        if let adresse = URL(string: FilmSichernText.fotosAdresse) { oeffneAdresse(adresse) }
                    }
                    .accessibilityIdentifier(Bedienkennung.filmSichern("fotos"))
                case .fehler(let satz):
                    WarnZeile(satz)
                    Knopf(FilmSichernText.nochmal) { sicherer.sichern(quelle) }
                        .accessibilityIdentifier(Bedienkennung.filmSichern("nochmal"))
                }
            }
        }
    }

    // MARK: Inhalt

    @ViewBuilder
    private func inhalt(_ m: SchnittModell) -> some View {
        Karte {
            spieler(m)
                .padding(Abstand.normal)
        }
        reihenKarte(m)
        if let s = m.gewaehltesStueck, let lage = m.lage(s.id) {
            if let spanne {
                rausKarte(spanne)
            } else {
                stueckKarte(s, lage)
            }
        }
    }

    @ViewBuilder
    private func spieler(_ m: SchnittModell) -> some View {
        if let quelle {
            WiedergabeAnsicht(quelle: quelle, startMs: m.zeigerMs, seitenverhaeltnis: verhaeltnis, mitStreifen: false)
        } else {
            WiedergabeAnsicht(still: m.film, positionMs: m.zeigerMs, seitenverhaeltnis: verhaeltnis, mitStreifen: false)
                .id(m.filmFassung)
        }
    }

    private func reihenKarte(_ m: SchnittModell) -> some View {
        Karte(SchnittText.dauer(m.dauerMs, ziel: m.zielMs), ecke: rueckgaengigZiel) {
            KartenBlock {
                SchnittReihen(
                    modell: m,
                    spanne: spanne,
                    zeiger: { ms in bewegen { $0.zeiger(ms) } },
                    waehle: { id in bewegen { $0.waehle(id) } },
                    kamera: { _, ms in
                        bewegen { $0.zeiger(ms) }
                        blatt = .kamera
                    },
                    kante: { vorne, um in aendern { $0.kante(vorne: vorne, um: um) } },
                    zurueckholen: { id in aendern { $0.zurueckholen(id) } },
                    neueSpanne: { neu in spanne = neu })
            }
            Taste(haptik: .leicht, stil: .zeile, aktion: { blatt = .stille }) {
                Zeile(SchnittText.stille, unten: {
                    Nebentext(SchnittText.stilleZeile(an: m.stilleRaus, anzahl: m.stilleAnzahl, ms: m.stilleMs))
                }, hinten: {
                    ZeilenPfeil()
                })
            }
            .accessibilityIdentifier(Bedienkennung.schneiden("stille"))
        }
        .accessibilityIdentifier(Bedienkennung.schneiden("reihen"))
    }

    /// ↶ oben an den Reihen: nimmt die letzte Änderung zurück, auch nach den 5 s des Hinweises. Nur da, wenn es etwas gibt.
    private var rueckgaengigZiel: RundZiel? {
        guard !verlauf.isEmpty else { return nil }
        return RundZiel(
            symbol: "arrow.uturn.backward", vorlesen: SchnittText.rueckgaengig,
            kennung: Bedienkennung.schneiden("rueckgaengig"), aktion: { zurueck() })
    }

    // MARK: Gewähltes Stück

    private func stueckKarte(_ s: SchnittStueck, _ lage: StueckLage) -> some View {
        Karte(SchnittText.stueckTitel(s)) {
            KartenBlock {
                Nebentext(SchnittText.stueckZeile(s, laengeMs: lage.bisMs - lage.vonMs))
                if let take = s.take {
                    ForEach(Array(take.bewertungen.enumerated()), id: \.offset) { stelle in
                        Text(stelle.element.text)
                            .font(Schrift.text.font)
                            .foregroundStyle(stelle.element.vomNutzer ? Farbe.text.wert : Farbe.nebentext.wert)
                    }
                }
                knoepfe(s)
            }
        }
        .accessibilityIdentifier(Bedienkennung.schneiden("stueck"))
    }

    /// Je zwei Knöpfe nebeneinander. „Kamera“ und „Hier teilen“ nur, wenn das Stück mehr als eine Kamera hat.
    private func knoepfe(_ s: SchnittStueck) -> some View {
        var alle: [StueckKnopf] = [.take]
        if s.kameras.count > 1 { alle.append(.kamera) }
        alle.append(.uebergang)
        if s.kameras.count > 1 { alle.append(.teilen) }
        alle.append(.raus)
        let reihen = stride(from: 0, to: alle.count, by: 2).map { anfang in Array(alle[anfang..<min(anfang + 2, alle.count)]) }
        return VStack(spacing: Abstand.mittel) {
            ForEach(Array(reihen.enumerated()), id: \.offset) { reihe in
                HStack(spacing: Abstand.mittel) {
                    ForEach(reihe.element) { knopf in
                        Knopf(knopf.titel, symbol: knopf.symbol, art: .neben, kompakt: true) { tippe(knopf, s) }
                            .accessibilityIdentifier(Bedienkennung.schneiden("knopf_" + knopf.rawValue))
                    }
                }
            }
        }
    }

    private func tippe(_ knopf: StueckKnopf, _ s: SchnittStueck) {
        switch knopf {
        case .take:
            // Ohne Takes zur Wahl (Film aus dem Rohschnitt) liegen sie auf der Seite „Takes“.
            if s.takes.isEmpty { oeffne(.takes(videoId)) } else { blatt = .take }
        case .kamera: blatt = .kamera
        case .uebergang: blatt = .uebergang
        case .teilen: aendern { $0.teilen() }
        case .raus: spanne = modell?.rausAnfang
        }
    }

    /// „Stelle raus“: die zwei Griffe stehen im Stück, hier steht, was herausgeht.
    private func rausKarte(_ spanne: RausSpanne) -> some View {
        Karte(SchnittText.stelleRaus) {
            KartenBlock {
                Nebentext(SchnittText.rausSpanne(vonMs: spanne.vonMs, bisMs: spanne.bisMs))
                HStack(spacing: Abstand.mittel) {
                    Knopf(SchnittText.abbrechen, art: .neben, kompakt: true) { self.spanne = nil }
                        .accessibilityIdentifier(Bedienkennung.schneiden("raus_abbrechen"))
                    Knopf(SchnittText.raus, symbol: "scissors", kompakt: true) {
                        aendern { $0.raus(vonMs: spanne.vonMs, bisMs: spanne.bisMs) }
                        self.spanne = nil
                    }
                    .accessibilityIdentifier(Bedienkennung.schneiden("raus"))
                }
            }
        }
        .accessibilityIdentifier(Bedienkennung.schneiden("raus_karte"))
    }

    // MARK: Unten

    @ViewBuilder
    private var unten: some View {
        if vorgabe == nil {
            if let quelle, !quelle.film.istLeer { sichernLeiste(quelle) }
        } else if let modell, !modell.stuecke.isEmpty, spanne == nil {
            FussLeiste {
                Knopf(SchnittText.filmSichern, symbol: "square.and.arrow.down") { oeffne(.filmSichern(videoId)) }
                    .accessibilityIdentifier(Bedienkennung.schneiden("sichern"))
            }
        }
    }

    // MARK: Blätter

    @ViewBuilder
    private func blattInhalt(_ art: SchnittBlatt) -> some View {
        if let m = modell {
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.box) {
                    switch art {
                    case .take: takeBlatt(m)
                    case .kamera: kameraBlatt(m)
                    case .uebergang: uebergangBlatt(m)
                    case .stille: stilleBlatt(m)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, Mass.platzUnten)
            }
            .scrollIndicators(.hidden)
        }
    }

    /// „Take“: alle Takes dieses Stücks, der Kreis wählt; darunter die Bewertung des gewählten (◇ Empfehlung, ◆ deine).
    @ViewBuilder
    private func takeBlatt(_ m: SchnittModell) -> some View {
        if let s = m.gewaehltesStueck {
            Beschriftung(SchnittText.takesFuer(s.name))
            Karte {
                ForEach(s.takes) { take in
                    takeZeile(take, gilt: take.nummer == s.takeNummer)
                }
            }
            if let take = s.take {
                Beschriftung(SchnittText.bewertung)
                ScrollView(.horizontal) {
                    HStack(spacing: Abstand.mittel) {
                        ForEach(AufnahmeBewertung.allCases, id: \.self) { wert in
                            Chip(
                                SchnittText.bewertungsPlatz(wert, empfehlung: take.empfehlung, deine: take.deine),
                                gewaehlt: take.deine == wert
                            ) {
                                aendern { $0.bewerte(wert) }
                            }
                            .accessibilityIdentifier(Bedienkennung.schneiden("bewertung_" + wert.rawValue))
                        }
                    }
                }
                .scrollIndicators(.hidden)
                ForEach(Array(take.bewertungen.enumerated()), id: \.offset) { stelle in
                    Nebentext(stelle.element.text)
                }
            }
            Knopf(SchnittText.alleTakes, symbol: "rectangle.stack", art: .neben) {
                blatt = nil
                oeffne(.takes(videoId))
            }
            .accessibilityIdentifier(Bedienkennung.schneiden("alle_takes"))
        }
    }

    private func takeZeile(_ take: SchnittTake, gilt: Bool) -> some View {
        HStack(spacing: 0) {
            WahlKreis(gilt: gilt, kennung: Bedienkennung.schneiden("take_kreis_" + String(take.nummer))) {
                aendern { $0.tausche(take: take.nummer) }
            }
            .padding(.leading, Abstand.normal)
            Taste(haptik: .auswahl, stil: .zeile, aktion: { aendern { $0.tausche(take: take.nummer) } }) {
                HStack(spacing: Abstand.mittel) {
                    TakeTexte(titel: take.titel, unten: SchnittText.takeZeile(take), bewertung: take.bewertungKurz)
                    Spacer(minLength: Abstand.mittel)
                }
                .padding(.horizontal, Abstand.normal)
                .padding(.vertical, Abstand.normal)
                .frame(maxWidth: .infinity, minHeight: Mass.zeileMin, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(gilt ? [.isSelected, .isButton] : .isButton)
            .accessibilityIdentifier(Bedienkennung.schneiden("take_" + String(take.nummer)))
        }
    }

    /// „Kamera“: welche Kamera zu sehen ist, für das Stück oder (nach „Hier teilen“) für den Teil am Zeiger.
    @ViewBuilder
    private func kameraBlatt(_ m: SchnittModell) -> some View {
        if let s = m.gewaehltesStueck {
            Nebentext(SchnittText.kameraGilt(stueck: s.name, abMs: m.teilAnfangMs))
            HStack(spacing: Abstand.mittel) {
                ForEach(Array(s.kameras.enumerated()), id: \.offset) { stelle in
                    Chip(SchnittText.kameraWahl(stelle.element, regie: stelle.offset == 0), gewaehlt: m.kameraAmZeiger == stelle.element) {
                        aendern { $0.kamera(stelle.element) }
                    }
                    .accessibilityIdentifier(Bedienkennung.schneiden("kamera_wahl_" + stelle.element.rawValue))
                }
            }
            Knopf(SchnittText.hierTeilen, symbol: StueckKnopf.teilen.symbol, art: .neben) {
                aendern { $0.teilen() }
            }
            .accessibilityIdentifier(Bedienkennung.schneiden("kamera_teilen"))
        }
    }

    /// „Übergang“: wie das gewählte Stück beginnt.
    @ViewBuilder
    private func uebergangBlatt(_ m: SchnittModell) -> some View {
        if let s = m.gewaehltesStueck {
            Nebentext(SchnittText.uebergangFrage(s.name))
            HStack(spacing: Abstand.mittel) {
                ForEach(SchnittUebergang.allCases) { art in
                    Chip(art.wort, gewaehlt: s.uebergang == art) {
                        aendern { $0.uebergang(art) }
                    }
                    .accessibilityIdentifier(Bedienkennung.schneiden("uebergang_" + art.rawValue))
                }
            }
        }
    }

    /// „Stille“: Pausen überspringen an oder aus; jede gerechnete Pause einzeln raus oder im Film.
    @ViewBuilder
    private func stilleBlatt(_ m: SchnittModell) -> some View {
        HStack(spacing: Abstand.mittel) {
            Chip(SchnittText.stilleRausWort, gewaehlt: m.stilleRaus) {
                aendern { $0.stille(raus: true) }
            }
            .accessibilityIdentifier(Bedienkennung.schneiden("stille_an"))
            Chip(SchnittText.stilleBleibtWort, gewaehlt: !m.stilleRaus) {
                aendern { $0.stille(raus: false) }
            }
            .accessibilityIdentifier(Bedienkennung.schneiden("stille_aus"))
        }
        Nebentext(SchnittText.stilleZeile(an: m.stilleRaus, anzahl: m.stilleAnzahl, ms: m.stilleMs))
        if m.stilleRaus, !m.pausen.isEmpty {
            Karte {
                ForEach(m.pausen) { pause in
                    Zeile(SchnittText.pause(m.stueck(pause.stueckId)?.name ?? "", ms: pause.dauerMs), hinten: {
                        HStack(spacing: Abstand.klein) {
                            Chip(SchnittText.raus, gewaehlt: pause.gilt) {
                                if !pause.gilt { aendern { $0.pauseUmschalten(pause.id) } }
                            }
                            .accessibilityIdentifier(Bedienkennung.schneiden("pause_raus_" + String(pause.id)))
                            Chip(SchnittText.bleibt, gewaehlt: !pause.gilt) {
                                if pause.gilt { aendern { $0.pauseUmschalten(pause.id) } }
                            }
                            .accessibilityIdentifier(Bedienkennung.schneiden("pause_bleibt_" + String(pause.id)))
                        }
                    })
                }
            }
        }
    }
}
