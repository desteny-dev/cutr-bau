import SwiftUI
import DrehKern

/// Wohin man von einer Tab-Seite tiefer geht (Seite von rechts).
enum Ziel: Hashable {
    case konto
    /// Konto → „Claude verbinden“ (E01): MCP-Adresse, Anleitung, verbundene Clients.
    case claudeVerbinden
    case video(Kennung)
    /// Die Seite „Verlauf“: die ganze Zeitleiste der Zahlen.
    case verlauf
    /// Die Seite eines Formats; nil = „Einzeln“ (Videos ohne Format).
    case format(Kennung?)
    /// Die Seite „Kanal hinzufügen“ (früher ein Blatt).
    case kanalAnlegen
    /// Die Geräte (Kopplung): öffnet der Tab Dreh; die Aufnahme-Seite füllt den ganzen Bildschirm.
    case geraete
    /// Die Plan-Seite eines Videos (D10): Kapitel → Szene → Abschnitt mit Text, Dauer, Kamera-Wunsch und Stand.
    case plan(Kennung)
    /// Die Seite „Plan erstellen“ eines Videos (D10): Claude plant lassen, Sprech-Art wählen.
    case planErstellen(Kennung)
    /// Die Schnitt-Seite eines Videos (D11): Film ansehen, Stücke wählen, Take tauschen, Kamera wechseln, Stellen raus.
    case schneiden(Kennung)
    /// Die Take-Seiten eines Videos (DA14): Bibliothek, Vorschau, Bitte prüfen, Bewertung.
    case takes(Kennung)
    /// Die Liste „Bitte prüfen“ eines Videos (DA14); mit Knoten nur die Stellen dieser Szene oder dieses Kapitels.
    case takesPruefen(Kennung, Kennung?)
    /// Der Papierkorb des Kanals (E09): Videos, die man hineingelegt hat, mit „Zurückholen“.
    case papierkorb
}

/// Das App-Gerüst (Version 4): vier Orte (Dashboard, Videos, Dreh, Kanal), keine Seitentitel. Oben schweben links die Kanal-Pille
/// und rechts der Konto-Knopf, unten die Leiste mit den Tabs; der Inhalt läuft an beiden Rändern weich aus.
/// Ein ＋ gibt es nicht an der Leiste, sondern dort, wo etwas entsteht: Dreh (neues Video), Videos (neues Format),
/// Kanal-Pille (Kanal hinzufügen). Ein neues Video legt der Kern an (`NeuesVideo`) und öffnet gleich seine Seite.
/// Drei Arten, Neues zu öffnen: tiefer = Seite von rechts (`Ziel`),
/// bearbeiten = Blatt von unten (`.blatt`), drehen = Vollbild, dunkel (`.drehVollbild`).
/// D10: Die vier Tabs liegen als Seiten nebeneinander (`tabSeiten`). Wischen wechselt zum Nachbar-Tab; ein Tipp auf die Leiste
/// gleitet mit derselben Bewegung hin. Wischreihen in einer Seite (Ring-Reihe) haben Vorrang, weil sie selbst Rollflächen sind;
/// erst an ihrem Ende nimmt die Fläche der Tabs das Wischen. Ist eine Seite tiefer offen oder die Kanal-Pille auf, steht die
/// Fläche still. D12: Hinter der Leiste deckt der Hintergrund; der Inhalt blendet `Abstand.box` darüber aus (`WeicherRand`).
struct Geruest: View {
    @Environment(AppZustand.self) private var zustand
    @State private var ort: TabOrt
    /// Welcher Tab auf der Fläche der Tabs gerade steht (folgt dem Wischen; ein Tipp auf die Leiste setzt ihn mit Bewegung).
    @State private var seitenOrt: TabOrt?
    /// Der Weg in die Tiefe je Ort. Jeder Ort behält seinen Weg, wenn man den Tab wechselt.
    @State private var pfade: [TabOrt: [Ziel]]
    @State private var kanalOffen = false
    /// Gemessene Höhe der Leiste unten. So viel Platz bekommt jede Seite unter ihrem Inhalt,
    /// damit die letzte Zeile über der Leiste erreichbar ist (die Leiste wächst mit der Schrift).
    @State private var leisteHoehe: CGFloat = Mass.leisteHoehe
    /// E04: Der Dreh eines Videos, der gerade als Vollbild offen ist; nil = keiner.
    @State private var drehLauf: DrehLauf?
    /// Auftrag PE: Warum „Drehen“ gerade nicht aufging (Kern: `DrehEinstieg.hindernis`); die Nachfrage sagt es und behebt es.
    @State private var drehHindernis: DrehHindernis?
    @State private var hindernisOffen = false
    /// G2 (A10): Die Tastatur ist offen (die Leiste steht dann nicht auf ihr; Kern: `TabLeiste.sichtbar`).
    @State private var tastaturOffen = false
    /// D12: Ist irgendwo ein Blatt offen, ist alles dahinter abgedunkelt und unscharf, auch Kopf und Leiste (`OffeneBlaetter`).
    @State private var offeneBlaetter = OffeneBlaetter()
    @Environment(\.scenePhase) private var szene
    private let dashboard: DashboardAnfang
    private let dreh: DrehAnfang
    private let kanal: KanalAnfang
    private let videos: ArchivStart?
    /// Nur für die Bilder: Die Fläche steht mitten im Gleiten zum nächsten Tab (0–1 Anteil des Wegs); nil = steht.
    private let gleiten: CGFloat?

    /// - Parameters:
    ///   - ort: der Tab, der beim Öffnen gewählt ist.
    ///   - pfad: Seiten, die in diesem Tab schon offen sind (für die Bilder).
    ///   - dashboard: Anfangs-Zustand der Seite Dashboard (für die Bilder).
    ///   - dreh: Anfangs-Zustand der Seite Dreh (für die Bilder).
    ///   - kanal: Anfangs-Zustand der Seite Kanal (für die Bilder).
    ///   - videos: Art und Filter, mit denen das Archiv startet (für die Bilder); nil = Videos, alle.
    ///   - kanalOffen: Die Kanal-Pille ist beim Öffnen aufgeklappt (für die Bilder).
    ///   - gleiten: Die Fläche der Tabs steht mitten im Gleiten zum rechten Nachbarn (für die Bilder).
    init(
        ort: TabOrt = .dashboard,
        pfad: [Ziel] = [],
        dashboard: DashboardAnfang = DashboardAnfang(),
        dreh: DrehAnfang = DrehAnfang(),
        kanal: KanalAnfang = KanalAnfang(),
        videos: ArchivStart? = nil,
        kanalOffen: Bool = false,
        gleiten: CGFloat? = nil
    ) {
        _ort = State(initialValue: ort)
        _seitenOrt = State(initialValue: ort)
        self.gleiten = gleiten
        _pfade = State(initialValue: [ort: pfad])
        _kanalOffen = State(initialValue: kanalOffen)
        self.dashboard = dashboard
        self.dreh = dreh
        self.kanal = kanal
        self.videos = videos
    }

    /// G2 (A10): Die Leiste steht auf allen Ebenen eines Tabs; weg ist sie nur im Vollbild-Dreh und bei offener Tastatur (Kern).
    private var leisteSichtbar: Bool {
        TabLeiste.sichtbar(drehVollbild: drehLauf != nil, tastaturOffen: tastaturOffen)
    }

    /// Platz unter dem Inhalt jeder Seite: die Höhe der Leiste, solange sie steht.
    private var platzUnten: CGFloat {
        tastaturOffen ? 0 : leisteHoehe
    }

    /// Kanal-Pille und Konto stehen nur auf den Seiten der Orte selbst; tiefer zeigt die Seite ihren Titel und „Zurück“.
    private var kopfSichtbar: Bool {
        (pfade[ort] ?? []).isEmpty
    }

    /// Auftrag WG: Wo man gerade ist, für das Protokoll: der Tab (oder die Anmeldung) und die Seiten darüber. Die Namen sind die der
    /// Fälle von `Ziel`; Werte darin (Kennungen) lässt der Kern weg (`Stillstand.seite`). Die Film-Seite meldet sich selbst.
    private var protokollSeite: ProtokollSeite {
        if zustand.geraete.rolle == .kamera { return ProtokollSeite(ort: "kamera", tiefe: []) }
        switch zustand.anmeldung?.phase ?? .app {
        case .start:
            return ProtokollSeite(ort: "start", tiefe: [])
        case .anmelden:
            return ProtokollSeite(ort: "anmelden", tiefe: [String(describing: zustand.anmeldung?.schritt ?? .email)])
        case .app:
            var tiefe = (pfade[ort] ?? []).map { String(describing: $0) }
            if let blatt = zustand.anlegeBlatt { tiefe.append(String(describing: blatt)) }
            if kanalOffen { tiefe.append("kanalwahl") }
            return ProtokollSeite(ort: ort.rawValue, tiefe: tiefe)
        }
    }

    /// Wurzel der App (Auftrag VA1): erst die Anmeldung, wenn es kein Konto gibt, sonst gleich die App mit den gespeicherten Daten.
    /// Ohne `zustand.anmeldung` (Beispiel-Modus, Bilder) gibt es nie eine Anmeldung.
    var body: some View {
        wurzel
            .tint(Farbe.akzent.wert)
            // Auftrag WG: Steht der Haupt-Faden still, nennt das Protokoll die Seite, die letzte Berührung und ob die App aktiv war.
            .background(BedienSpur())
            .onChange(of: protokollSeite, initial: true) { _, neu in
                Protokoll.seite(ort: neu.ort, tiefe: neu.tiefe)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                Protokoll.aktiv(false)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                Protokoll.aktiv(true)
            }
            .task { await zustand.anmeldung?.starten() }
            .task { await zustand.geraete.appStart() }
            // Auftrag E05: Nach dem Wechsel der Rolle steht hier eine andere Wurzel; der Hinweis „Rückgängig“ hängt darum hier.
            .rueckgaengigHinweis(Binding(get: { zustand.geraete.rueckgaengig }, set: { zustand.geraete.rueckgaengig = $0 })) { _ in
                Task { await zustand.geraete.rolleZurueck() }
            }
            // Auftrag E09: Ein Video in den Papierkorb gelegt oder zurückgeholt: 5 Sekunden „Rückgängig“.
            .rueckgaengigHinweis(Binding(get: { zustand.papierkorbHinweis }, set: { zustand.papierkorbHinweis = $0 })) { _ in
                Task { await zustand.papierkorbRueckgaengig() }
            }
            .onChange(of: szene) { _, neu in
                switch neu {
                case .active: zustand.anmeldung?.vordergrund()
                case .background: zustand.anmeldung?.hintergrund()
                default: break
                }
            }
    }

    /// Auftrag E05: Ist dieses iPhone Kamera, zeigt es nur die Seite „Geräte“ der Kamera (ohne Anmeldung).
    @ViewBuilder
    private var wurzel: some View {
        if zustand.geraete.rolle == .kamera {
            GeraeteKameraSeite(dienst: zustand.geraete)
        } else {
            switch zustand.anmeldung?.phase ?? .app {
            case .start:
                Farbe.hintergrund.wert.ignoresSafeArea()
            case .anmelden:
                if let anmeldung = zustand.anmeldung {
                    AnmeldeSeite(anmeldung: anmeldung, kameraWerden: {
                        Task { await zustand.geraete.rolleWechseln(.kamera) }
                    })
                }
            case .app:
                appInhalt
            }
        }
    }

    private var appInhalt: some View {
        tabSeiten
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
                    // R13: Ist ein Pop-up der Seite offen, dunkelt auch der Kopf ab (der Fokus liegt auf dem Pop-up).
                    .hinterUeberlagerung(offeneBlaetter.irgendeinPopup)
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
                    .padding(.bottom, leisteHoehe + Abstand.box)
                    .transition(Bewegung.vonUnten)
            }
        }
        // Die Leiste liegt über dem Inhalt. Dieser Rand kommt bei den Listen in den Navigations-Stapeln
        // nicht an (Bau 6: die letzte Zeile blieb unter der Leiste); den Platz gibt darum `TabStapel` weiter.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ZStack {
                if leisteSichtbar {
                    LeisteUnten(ort: wahl, tiefe: tabTiefe, zurGrundansicht: zurGrundansicht)
                        // R13: Die Leiste dunkelt ab, solange ein Pop-up oder die Kanal-Pille offen ist (bei einem Blatt tut das schon
                        // der ganze Inhalt; bei der Kanal-Pille bleibt der Kopf scharf: dort liegt der Fokus).
                        .hinterUeberlagerung(offeneBlaetter.irgendeinPopup || (kopfSichtbar && kanalOffen))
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
        .hinterUeberlagerung(offeneBlaetter.irgendeins)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            tastaturOffen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            tastaturOffen = false
        }
        .blatt(wert: blattZumAnlegen, titel: { $0.titel }) { blatt in
            switch blatt {
            case .kanal: EmptyView()
            case .format: FormatAnlegenBlatt()
            case .video(let formatId, let weg, let termin): VideoAnlegenBlatt(formatId: formatId, weg: weg, termin: termin)
            case .kanalAendern(let id):
                if let kanal = zustand.kanaele.first(where: { $0.id == id }) { KanalAendernBlatt(kanal: kanal) }
            case .formatAendern(let id):
                if let format = zustand.formate.first(where: { $0.id == id }) { FormatAendernBlatt(format: format) }
            case .videoAendern(let id):
                if let video = zustand.video(kennung: id) {
                    VideoAendernBlatt(video: video, vorgabe: zustand.sprechArtVorgabe)
                }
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
        // Auftrag E01: Wohin es danach geht, entscheidet die Wahl „Direkt drehen“ oder „Erst planen“ (`NachAnlegen`, Kern).
        .onChange(of: zustand.angelegtesVideo) { _, neu in
            guard let neu else { return }
            let weg = zustand.angelegtesVideoWeg
            zustand.angelegtesVideo = nil
            zustand.angelegtesVideoWeg = .videoSeite
            switch weg {
            case .videoSeite:
                pfade[ort, default: []].append(.video(neu))
            case .planErstellen:
                // Die Seite des Videos liegt darunter: „Zurück“ führt dorthin.
                pfade[ort, default: []].append(contentsOf: [.video(neu), .planErstellen(neu)])
            case .dreh:
                geheZumDreh(neu)
            }
        }
        // „Drehen“ auf der Seite eines Videos: Tab Dreh, darüber die Dreh-Seite des Videos (E04).
        .onChange(of: zustand.drehWunsch) { _, neu in
            guard let neu else { return }
            zustand.drehWunsch = nil
            geheZumDreh(neu)
        }
        // Auftrag OP: „Stück dazufilmen“: dieselbe Dreh-Seite, aber jede Aufnahme wird ein neues Stück im Plan.
        .onChange(of: zustand.dazufilmenWunsch) { _, neu in
            guard let neu else { return }
            zustand.dazufilmenWunsch = nil
            geheZumDreh(neu, dazu: true)
        }
        // Auftrag WG: „Schneiden“ öffnet die Film-Seite direkt im Schnitt.
        .onChange(of: zustand.schnittWunsch) { _, neu in
            guard let neu else { return }
            zustand.schnittWunsch = nil
            geheZumDreh(neu, schnitt: true)
        }
        .bestaetigung(
            istOffen: $hindernisOffen, titel: DrehEinstieg.knopf, text: drehHindernis?.satz ?? "",
            bestaetigenTitel: drehHindernis?.knopf ?? "", kennung: Bedienkennung.drehTab("hindernis"),
            bestaetigen: hindernisBeheben)
        .drehVollbild(istOffen: Binding(get: { drehLauf != nil }, set: { offen in if !offen { drehLauf = nil } })) {
            if let drehLauf {
                FilmLaufSeite(lauf: drehLauf, oeffne: { ziel in pfade[ort, default: []].append(ziel) })
            }
        }
        .environment(offeneBlaetter)
        .tint(Farbe.akzent.wert)
    }

    /// G2 (A10): Ein Tipp auf den gewählten Tab führt zurück zu seiner Grundansicht (Kern: `TabLeiste.tipp`).
    private func zurGrundansicht() {
        Bewegung.mit(.wechsel) { pfade[ort] = [] }
        // Auftrag PE: Im Archiv schließen auch die offenen Ordner (sie liegen in der Seite, nicht im Stapel).
        if ort == .videos { zustand.archivZurWurzel += 1 }
    }

    /// Wie tief der gewählte Tab über seiner Grundansicht steht: Seiten im Stapel, im Archiv dazu die offenen Ordner (Auftrag PE).
    private var tabTiefe: Int {
        let seiten = pfade[ort]?.count ?? 0
        return ort == .videos ? seiten + zustand.archivOrdnerTiefe : seiten
    }

    /// Wechselt in den Tab Dreh und zeigt dort den Tag des Videos (Kern: `DrehEinstieg.tag`). E04: Mit Konto und Plan geht
    /// darüber gleich die Dreh-Seite des Videos auf (im Beispiel-Modus gibt es keinen Aufnahme-Dienst, dort bleibt der Tab).
    /// Auftrag OP: `dazu` – jede Aufnahme wird ein neues Stück (`DrehLauf.machen(dazu:)`).
    /// Auftrag WG: `schnitt` – die Film-Seite geht gleich im Schnitt auf.
    private func geheZumDreh(_ videoId: Kennung, dazu: Bool = false, schnitt: Bool = false) {
        if let video = zustand.daten.videos.first(where: { $0.id == videoId }) {
            zustand.waehle(drehTag: DrehEinstieg.tag(video: video, heute: zustand.heute))
        }
        kanalOffen = false
        ort = .dreh
        guard drehLauf == nil else { return }
        if let lauf = DrehLauf.machen(videoId: videoId, zustand: zustand, dazu: dazu) {
            lauf.schliessen = { drehLauf = nil }
            if schnitt { lauf.modusWechseln(.schnitt) }
            drehLauf = lauf
        } else if let hindernis = DrehEinstieg.hindernis(
            angemeldet: zustand.anmeldung?.takt != nil,
            videoDa: zustand.daten.videos.contains { $0.id == videoId })
        {
            // Auftrag PE: nicht still nichts tun, sondern sagen, was fehlt.
            drehHindernis = hindernis
            hindernisOffen = true
        }
    }

    /// Auftrag PE: Der Knopf der Nachfrage behebt, was zum Drehen fehlt.
    private func hindernisBeheben() {
        switch drehHindernis {
        case .ohneKonto: pfade[ort, default: []].append(.konto)
        case .videoFehlt:
            pfade[.videos] = []
            ort = .videos
        case nil: break
        }
        drehHindernis = nil
    }

    /// Ein Tab mit seinem Navigations-Stapel.
    private func stapel(_ platz: TabOrt) -> some View {
        TabStapel(
            ort: platz,
            pfad: pfad(platz),
            dashboard: dashboard,
            dreh: dreh,
            kanal: kanal,
            videos: videos,
            platzUnten: platzUnten
        )
        .accessibilityHidden(platz != ort)
    }

    /// Die Fläche der Tabs (D10): vier Seiten nebeneinander, blättert seitenweise. Am Anfang steht sie beim gewählten Tab
    /// (`defaultScrollAnchor`: der Anteil des Wegs ist die Stelle des Tabs, das trifft genau eine Seite). Wischen setzt
    /// `seitenOrt` und damit den Tab; ein Tipp auf die Leiste setzt `ort`, die Fläche gleitet mit der Bewegung `wechsel` hin.
    @ViewBuilder
    private var tabSeiten: some View {
        if let gleiten {
            gleitBild(gleiten)
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(TabOrt.allCases, id: \.self) { platz in
                        stapel(platz)
                            .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $seitenOrt)
            .defaultScrollAnchor(Self.anker(ort), for: .initialOffset)
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            // Tiefer in einem Tab (Zurück wischt von links) und bei offener Kanal-Pille steht die Fläche still.
            .scrollDisabled(!kopfSichtbar || kanalOffen)
            .onChange(of: seitenOrt) { _, neu in
                guard let neu, neu != ort else { return }
                kanalOffen = false
                ort = neu
            }
            .onChange(of: ort) { _, neu in
                guard seitenOrt != neu else { return }
                Bewegung.mit(.wechsel) { seitenOrt = neu }
            }
            .accessibilityIdentifier(Bedienkennung.tabSeiten)
        }
    }

    /// Anfangs-Stelle der Fläche für einen Tab: Anteil des Wegs von der ersten bis zur letzten Seite.
    private static func anker(_ platz: TabOrt) -> UnitPoint {
        let alle = TabOrt.allCases
        let stelle = alle.firstIndex(of: platz) ?? 0
        let letzte = max(alle.count - 1, 1)
        return UnitPoint(x: CGFloat(stelle) / CGFloat(letzte), y: 0)
    }

    /// Für die Bilder: die Fläche mitten im Gleiten vom gewählten Tab zum rechten Nachbarn (ohne Rollfläche, damit das Bild fest ist).
    private func gleitBild(_ anteil: CGFloat) -> some View {
        GeometryReader { flaeche in
            let stelle = CGFloat(TabOrt.allCases.firstIndex(of: ort) ?? 0)
            HStack(spacing: 0) {
                ForEach(TabOrt.allCases, id: \.self) { platz in
                    stapel(platz)
                        .frame(width: flaeche.size.width)
                }
            }
            .offset(x: -flaeche.size.width * (stelle + anteil))
        }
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
                // D10: Rollflächen laufen oben unter dem Kopf und unten unter der Leiste unscharf aus (weicher Rand des Systems).
                .scrollEdgeEffectStyle(.soft, for: .vertical)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Ziel.self) { ziel in
                    // G2 (A10): Die Leiste steht auf jeder Seite des Tabs; darum lässt jede Seite den Platz dafür unten frei.
                    seite(ziel)
                        .safeAreaPadding(.bottom, platzUnten)
                }
        }
    }

    @ViewBuilder
    private func seite(_ ziel: Ziel) -> some View {
        switch ziel {
        case .konto:
            KontoSeite(oeffne: { pfad.append($0) })
        case .claudeVerbinden:
            ClaudeVerbindenSeite()
        case .video(let videoId):
            VideoSeite(videoId: videoId, oeffne: { pfad.append($0) })
        case .verlauf:
            VerlaufSeite()
        case .kanalAnlegen:
            KanalAnlegenSeite()
        case .geraete:
            GeraeteSeite(dienst: zustand.geraete)
        case .plan(let videoId):
            PlanSeiteAnsicht(videoId: videoId, oeffne: { pfad.append($0) })
        case .planErstellen(let videoId):
            PlanErstellenSeite(videoId: videoId, oeffne: { pfad.append($0) })
        case .schneiden(let videoId):
            SchnittSeite(videoId: videoId, oeffne: { pfad.append($0) })
        case .takes(let videoId):
            TakesSeite(videoId: videoId, oeffne: { pfad.append($0) })
        case .takesPruefen(let videoId, let knotenId):
            TakesPruefenSeite(videoId: videoId, knotenId: knotenId, oeffne: { pfad.append($0) })
        case .papierkorb:
            PapierkorbSeite()
        case .format(let formatId):
            FormatSeite(
                formatId: formatId, oeffne: { pfad.append($0) },
                neuesVideo: { zustand.zeigeAnlegen(.video(formatId: formatId)) })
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
            DrehTabSeite(anfang: dreh, oeffne: { pfad.append($0) })
        case .kanal:
            KanalSeite(anfang: kanal, oeffne: { pfad.append($0) })
        }
    }
}
