import SwiftUI
import DrehKern

/// Wohin man von einer Tab-Seite tiefer geht (Seite von rechts).
enum Ziel: Hashable {
    case konto
    case video(Kennung)
    /// Die Seite „Verlauf“: die ganze Zeitleiste der Zahlen.
    case verlauf
    /// Die Seite eines Formats; nil = „Einzeln“ (Videos ohne Format).
    case format(Kennung?)
    /// Die Seite „Kanal hinzufügen“ (früher ein Blatt).
    case kanalAnlegen
    /// Die Probe (Hör-Probe) und die Geräte (Kopplung): beide öffnet der Tab Dreh; die Aufnahme-Seite füllt den ganzen Bildschirm.
    case probe
    case geraete

    /// Auf der Seite eines Videos und auf der Seite „Kanal hinzufügen“ (Tastatur, Hauptknopf) ist die Leiste mit den Tabs nicht zu sehen (Vorgabe §7).
    var zeigtLeiste: Bool {
        switch self {
        case .video, .kanalAnlegen, .probe, .geraete: return false
        default: return true
        }
    }
}

/// Das App-Gerüst (Version 4): vier Orte (Dashboard, Videos, Dreh, Kanal), keine Seitentitel. Oben schweben links die Kanal-Pille
/// und rechts der Konto-Knopf, unten die Leiste mit den Tabs; der Inhalt läuft an beiden Rändern weich aus.
/// Ein ＋ gibt es nicht an der Leiste, sondern dort, wo etwas entsteht: Dreh (neues Video), Videos (neues Format),
/// Kanal-Pille (Kanal hinzufügen). Ein neues Video legt der Kern an (`NeuesVideo`) und öffnet gleich seine Seite.
/// Drei Arten, Neues zu öffnen: tiefer = Seite von rechts (`Ziel`),
/// bearbeiten = Blatt von unten (`.blatt`), drehen = Vollbild, dunkel (`.drehVollbild`).
struct Geruest: View {
    @Environment(AppZustand.self) private var zustand
    @State private var ort: TabOrt
    /// Der Weg in die Tiefe je Ort. Jeder Ort behält seinen Weg, wenn man den Tab wechselt.
    @State private var pfade: [TabOrt: [Ziel]]
    @State private var kanalOffen = false
    /// Gemessene Höhe der Leiste unten. So viel Platz bekommt jede Seite unter ihrem Inhalt,
    /// damit die letzte Zeile über der Leiste erreichbar ist (die Leiste wächst mit der Schrift).
    @State private var leisteHoehe: CGFloat = Mass.leisteHoehe
    @Environment(\.scenePhase) private var szene
    private let dashboard: DashboardAnfang
    private let dreh: DrehAnfang
    private let kanal: KanalAnfang
    private let videos: ArchivStart?

    /// - Parameters:
    ///   - ort: der Tab, der beim Öffnen gewählt ist.
    ///   - pfad: Seiten, die in diesem Tab schon offen sind (für die Bilder).
    ///   - dashboard: Anfangs-Zustand der Seite Dashboard (für die Bilder).
    ///   - dreh: Anfangs-Zustand der Seite Dreh (für die Bilder).
    ///   - kanal: Anfangs-Zustand der Seite Kanal (für die Bilder).
    ///   - videos: Art und Filter, mit denen das Archiv startet (für die Bilder); nil = Videos, alle.
    ///   - kanalOffen: Die Kanal-Pille ist beim Öffnen aufgeklappt (für die Bilder).
    init(
        ort: TabOrt = .dashboard,
        pfad: [Ziel] = [],
        dashboard: DashboardAnfang = DashboardAnfang(),
        dreh: DrehAnfang = DrehAnfang(),
        kanal: KanalAnfang = KanalAnfang(),
        videos: ArchivStart? = nil,
        kanalOffen: Bool = false
    ) {
        _ort = State(initialValue: ort)
        _pfade = State(initialValue: [ort: pfad])
        _kanalOffen = State(initialValue: kanalOffen)
        self.dashboard = dashboard
        self.dreh = dreh
        self.kanal = kanal
        self.videos = videos
    }

    private var leisteSichtbar: Bool {
        pfade[ort]?.last?.zeigtLeiste ?? true
    }

    /// Kanal-Pille und Konto stehen nur auf den Seiten der Orte selbst; tiefer zeigt die Seite ihren Titel und „Zurück“.
    private var kopfSichtbar: Bool {
        (pfade[ort] ?? []).isEmpty
    }

    /// Wurzel der App (Auftrag VA1): erst die Anmeldung, wenn es kein Konto gibt, sonst gleich die App mit den gespeicherten Daten.
    /// Ohne `zustand.anmeldung` (Beispiel-Modus, Bilder) gibt es nie eine Anmeldung.
    var body: some View {
        wurzel
            .tint(Farbe.akzent.wert)
            .task { await zustand.anmeldung?.starten() }
            .onChange(of: szene) { _, neu in
                switch neu {
                case .active: zustand.anmeldung?.vordergrund()
                case .background: zustand.anmeldung?.hintergrund()
                default: break
                }
            }
    }

    @ViewBuilder
    private var wurzel: some View {
        switch zustand.anmeldung?.phase ?? .app {
        case .start:
            Farbe.hintergrund.wert.ignoresSafeArea()
        case .anmelden:
            if let anmeldung = zustand.anmeldung {
                AnmeldeSeite(anmeldung: anmeldung)
            }
        case .app:
            appInhalt
        }
    }

    private var appInhalt: some View {
        ZStack {
            ForEach(TabOrt.allCases) { platz in
                let sichtbar = platz == ort
                TabStapel(
                    ort: platz,
                    pfad: pfad(platz),
                    dashboard: dashboard,
                    dreh: dreh,
                    kanal: kanal,
                    videos: videos,
                    platzUnten: leisteHoehe
                )
                .opacity(sichtbar ? 1 : 0)
                .allowsHitTesting(sichtbar)
                .accessibilityHidden(!sichtbar)
            }
        }
        .hinterUeberlagerung(kopfSichtbar && kanalOffen)
        // Die Schließ-Fläche und der Kopf sind zwei getrennte Überlagerungen: Läge die Fläche (sie reicht bis unter die
        // Statusleiste) im selben Stapel wie der Kopf, würde dieser mit hochgezogen (Bau 11: Pille in der Statusleiste).
        .overlay {
            if kopfSichtbar, kanalOffen {
                schliessFlaeche
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if kopfSichtbar {
                kopf
                    .transition(.opacity)
            }
        }
        .animation(Bewegung.wechsel.animation, value: kopfSichtbar)
        // Wurde ein Format hervorgehoben (langes Drücken), steht es unten über der Leiste, mit dem Knopf „Beenden“.
        .overlay(alignment: .bottom) {
            if let name = zustand.hervorhebungName, leisteSichtbar {
                HervorhebungsLeiste(
                    name: name, farbe: zustand.hervorhebungFarbe,
                    beenden: { Bewegung.mit(.wechsel) { zustand.loeseHervorhebung() } })
                    .padding(.bottom, leisteHoehe + Abstand.mittel)
                    .transition(Bewegung.vonUnten)
            }
        }
        // Die Leiste liegt über dem Inhalt. Dieser Rand kommt bei den Listen in den Navigations-Stapeln
        // nicht an (Bau 6: die letzte Zeile blieb unter der Leiste); den Platz gibt darum `TabStapel` weiter.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ZStack {
                if leisteSichtbar {
                    LeisteUnten(ort: wahl)
                        .onGeometryChange(for: CGFloat.self) { flaeche in
                            flaeche.size.height
                        } action: { hoehe in
                            leisteHoehe = hoehe
                        }
                        .transition(Bewegung.vonUnten)
                }
            }
            .animation(Bewegung.ueberlagerung.animation, value: leisteSichtbar)
        }
        .blatt(wert: blattZumAnlegen, titel: { $0.titel }) { blatt in
            switch blatt {
            case .kanal: EmptyView()
            case .format: FormatAnlegenBlatt()
            case .video(let formatId): VideoAnlegenBlatt(formatId: formatId)
            }
        }
        // „Kanal hinzufügen“ ist eine Seite (von rechts), kein Blatt: Der Zustand fragt, das Gerüst öffnet sie im Tab, in dem man ist.
        .onChange(of: zustand.anlegeBlatt) { _, neu in
            guard neu == .kanal else { return }
            zustand.anlegeBlatt = nil
            if pfade[ort]?.last != .kanalAnlegen {
                pfade[ort, default: []].append(.kanalAnlegen)
            }
        }
        // Ein neues Video öffnet gleich seine Seite (im Tab, in dem man gerade ist).
        .onChange(of: zustand.angelegtesVideo) { _, neu in
            guard let neu else { return }
            zustand.angelegtesVideo = nil
            pfade[ort, default: []].append(.video(neu))
        }
        .tint(Farbe.akzent.wert)
    }

    /// Das Blatt zum Anlegen; „Kanal hinzufügen“ ist kein Blatt, sondern eine Seite (`Ziel.kanalAnlegen`).
    private var blattZumAnlegen: Binding<AnlegeBlatt?> {
        Binding(
            get: { zustand.anlegeBlatt == .kanal ? nil : zustand.anlegeBlatt },
            set: { zustand.anlegeBlatt = $0 }
        )
    }

    /// Der gewählte Ort; ein Wechsel schließt die Kanal-Pille.
    private var wahl: Binding<TabOrt> {
        Binding(
            get: { ort },
            set: { neu in
                kanalOffen = false
                ort = neu
            }
        )
    }

    /// Ist die Pille offen, liegt hinter ihr eine leere Fläche über der ganzen Seite: Ein Tipp daneben schließt die Auswahl.
    private var schliessFlaeche: some View {
        Taste(haptik: nil, stil: .zeile, aktion: {
            Bewegung.mit(.aufklappen) { kanalOffen = false }
        }) {
            Color.clear
                .contentShape(Rectangle())
        }
        .ignoresSafeArea()
        .accessibilityLabel("Auswahl schließen")
        .accessibilityIdentifier(Bedienkennung.kanalZu)
    }

    /// Kanal-Pille und Konto.
    private var kopf: some View {
        ZStack(alignment: .top) {
            KopfLeiste(
                kanalName: zustand.gewaehlterKanal?.name,
                andere: zustand.kanaele
                    .filter { $0.id != zustand.gewaehlterKanal?.id }
                    .map { KanalEintrag(id: $0.id, name: $0.name) },
                kontoBuchstabe: zustand.kontoBuchstabe,
                offen: $kanalOffen,
                waehle: { id in
                    zustand.waehleKanal(id)
                    Bewegung.mit(.aufklappen) { kanalOffen = false }
                },
                hinzufuegen: {
                    Bewegung.mit(.aufklappen) { kanalOffen = false }
                    zustand.zeigeAnlegen(.kanal)
                },
                kontoOeffnen: {
                    kanalOffen = false
                    pfade[ort, default: []].append(.konto)
                }
            )
        }
    }

    private func pfad(_ platz: TabOrt) -> Binding<[Ziel]> {
        Binding(
            get: { pfade[platz] ?? [] },
            set: { pfade[platz] = $0 }
        )
    }
}

/// Ein Ort mit eigenem Navigations-Stapel: Inhalt des Orts (ohne Titel und ohne Leiste oben; Kopf und Leiste legt das
/// Gerüst darüber), tiefer gehen nach rechts.
struct TabStapel: View {
    @Environment(AppZustand.self) private var zustand
    let ort: TabOrt
    @Binding var pfad: [Ziel]
    let dashboard: DashboardAnfang
    let dreh: DrehAnfang
    let kanal: KanalAnfang
    let videos: ArchivStart?
    /// Höhe der Leiste unten: so viel bleibt unter dem Inhalt jeder Seite frei, auf der die Leiste zu sehen ist.
    let platzUnten: CGFloat

    init(
        ort: TabOrt,
        pfad: Binding<[Ziel]>,
        dashboard: DashboardAnfang,
        dreh: DrehAnfang,
        kanal: KanalAnfang,
        videos: ArchivStart? = nil,
        platzUnten: CGFloat
    ) {
        self.ort = ort
        self._pfad = pfad
        self.dashboard = dashboard
        self.dreh = dreh
        self.kanal = kanal
        self.videos = videos
        self.platzUnten = platzUnten
    }

    var body: some View {
        NavigationStack(path: $pfad) {
            inhalt
                // Oben schwebt der Kopf (Kanal-Pille, Konto): Der Inhalt beginnt darunter und läuft beim Scrollen dahinter weg.
                .safeAreaPadding(.top, Mass.kopfPlatz)
                .safeAreaPadding(.bottom, platzUnten)
                .background(Farbe.hintergrund.wert)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Ziel.self) { ziel in
                    switch ziel {
                    case .konto:
                        KontoSeite()
                            .safeAreaPadding(.bottom, platzUnten)
                    case .video(let videoId):
                        // Hier ist die Leiste nicht zu sehen (`Ziel.zeigtLeiste`), also kein Platz dafür.
                        VideoSeite(videoId: videoId)
                    case .verlauf:
                        VerlaufSeite()
                            .safeAreaPadding(.bottom, platzUnten)
                    case .kanalAnlegen:
                        KanalAnlegenSeite()
                    case .probe:
                        ProbeWurzel(seite: .hoeren)
                    case .geraete:
                        ProbeWurzel(seite: .kopplung)
                    case .format(let formatId):
                        FormatSeite(
                            formatId: formatId, oeffne: { pfad.append($0) },
                            neuesVideo: { zustand.zeigeAnlegen(.video(formatId: formatId)) })
                            .safeAreaPadding(.bottom, platzUnten)
                    }
                }
        }
    }

    @ViewBuilder
    private var inhalt: some View {
        switch ort {
        case .dashboard:
            DashboardSeite(anfang: dashboard, oeffne: { pfad.append($0) })
        case .videos:
            VideosSeite(anfang: videos ?? ArchivStart(), oeffne: { pfad.append($0) })
        case .dreh:
            DrehSeite(anfang: dreh, oeffne: { pfad.append($0) })
        case .kanal:
            KanalSeite(anfang: kanal, oeffne: { pfad.append($0) })
        }
    }
}
