import SwiftUI
import DrehKern

/// Die Wurzel der Probe: baut die Abläufe mit der Ausrüstung des Geräts (echt auf dem iPhone, nachgebaut im Simulator).
/// Oben wählt man zwischen „Stimme messen“ (die Hör-Probe, VG1) und der Kopplung (VG2); beide teilen sich Kamera und Ausrüstung.
/// Als Seite im Tab Dreh geöffnet („Probe“ startet auf der Hör-Probe, „Geräte“ direkt auf der Kopplung).
struct ProbeWurzel: View {
    enum Seite: String, CaseIterable {
        case hoeren = "Stimme messen"
        case kopplung = "Kopplung"

        /// Kennung des Platzes im Schalter oben.
        var kennung: String {
            switch self {
            case .hoeren: return Bedienkennung.probeSeitenWahl + "_hoeren"
            case .kopplung: return Bedienkennung.probeSeitenWahl + "_kopplung"
            }
        }
    }

    /// Die beiden Abläufe (einmal gebaut).
    struct Proben {
        let hoeren: ProbeAblauf
        let kopplung: KopplungAblauf
    }

    @State private var proben = ProbeWurzel.neueProben()
    @State private var seite: Seite

    /// - Parameter seite: Auf welcher Seite die Probe startet („Geräte“ im Tab Dreh = `.kopplung`).
    init(seite: Seite = .hoeren) {
        self._seite = State(initialValue: seite)
    }

    var body: some View {
        VStack(spacing: Abstand.mittel) {
            if !wechselGesperrt {
                Schalter(
                    plaetze: Seite.allCases.map { eine in
                        SchalterPlatz(eine.rawValue, wert: eine, kennung: eine.kennung)
                    },
                    gewaehlt: $seite)
                    .padding(.horizontal, Abstand.rand)
                    .padding(.top, Abstand.mittel)
                    .accessibilityIdentifier(Bedienkennung.probeSeitenWahl)
            }
            switch seite {
            case .hoeren: ProbeSeite(ablauf: proben.hoeren)
            case .kopplung: KopplungSeite(ablauf: proben.kopplung)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Farbe.hintergrund.wert)
        .preferredColorScheme(Werte.drehModus)
    }

    /// Während einer Aufnahme bleibt man auf der Seite, auf der sie läuft; der Schalter oben ist dann weg.
    private var wechselGesperrt: Bool {
        switch proben.hoeren.phase {
        case .laeuft, .stoppt: return true
        default: return proben.kopplung.aufnahmeLaeuft || proben.kopplung.lauf != nil
        }
    }

    @MainActor
    private static func neueProben() -> Proben {
        let ausruestung = ProbeAusruestung.standard()
        let hoeren = ProbeAblauf(ausruestung: ausruestung, texte: { ProbeText.ausPaket($0) })
        let kopplung = KopplungAblauf(
            ausruestung: ausruestung, eigeneId: KopplungAblauf.geraeteKennung(),
            geraetName: "Cutr \(GeraetWerte.modell())",
            kameraVorbereiten: { [hoeren] in
                // Dieselbe Vorbereitung wie die Hör-Probe (nur einmal): Erlaubnisse, Ton, Format.
                await hoeren.vorbereiten()
                if case .fehler(let satz) = hoeren.phase { return satz }
                return nil
            })
        return Proben(hoeren: hoeren, kopplung: kopplung)
    }
}

/// Die Probe-Seite (Auftrag VG1, Aussehen seit D5). Seit G1 (A4/A5) ist sie **dieselbe Dreh-Seite** wie im echten Dreh und im
/// Katalog (`DrehSeitenAnsicht`): der Probe-Text als Plan mit Timeline, Text und Knöpfen; alle Einstellungen stehen im Menü
/// „Optionen“ (Text: Ablesen/Frei und Größe wie im Dreh; Probe: Sprache, woher der Ton kommt, Dauer). Über den Knöpfen steht
/// vor dem Start nur ein Satz: ein Fehler, die Vorbereitung oder (G2, A13) wozu die Seite da ist (`ProbeSeitenText.vorDemStart`).
struct ProbeSeite: View {
    @Bindable var ablauf: ProbeAblauf
    /// Nur für die Bilder: das Menü „Optionen“ ist offen.
    var menueOffen = false

    /// Schriftgrößen der drei Stufen (pt).
    static let schriftGroessen: [CGFloat] = [18, 24, 32]

    var body: some View {
        DrehSeitenAnsicht(
            eingabe: ablauf.seitenEingabe(),
            bild: AnyView(bild.accessibilityIdentifier(Bedienkennung.probeVorschau)),
            aktionen: aktionen,
            menueOffen: menueOffen)
            .task { await ablauf.vorbereiten() }
    }

    // MARK: Teile

    private var aktionen: DrehSeitenAktionen {
        var neu = DrehSeitenAktionen(
            knopf: { knopf, _ in ablauf.aufnahmeAktion(knopf) },
            merken: { ablauf.merken() },
            beenden: nil,
            textModus: { modus in ablauf.waehlen(art: ProbeArt.aus(textModus: modus, amStueck: ablauf.art.amStueck)) },
            schrift: { ablauf.schriftStufe = $0 })
        neu.probe = { AnyView(probeWahl) }
        neu.kennung = { ProbeAblauf.aufnahmeKennung($0) }
        return neu
    }

    @ViewBuilder
    private var bild: some View {
        switch ablauf.ausruestung.vorschau {
        case .kamera(let kamera): KameraVorschau(kamera: kamera)
        case .testvideo: SimulatorVorschau()
        case .keine: AufnahmeBildPlatzhalter()
        }
    }

    /// Der Teil „Probe“ im Menü: Sprache, woher der Ton für die Erkennung kommt, bei Frei die Dauer; darunter die drei Schritte.
    /// G2 (A13): Über jedem Schalter steht eine Frage, die Wege heißen „Kamera“ und „Mikrofon“ (Wörter: `ProbeSeitenText`).
    private var probeWahl: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            beschriftet(ProbeSeitenText.spracheFrage) {
                Schalter(
                    plaetze: ProbeSprache.allCases.map {
                        SchalterPlatz($0.name, wert: $0, kennung: Bedienkennung.probeSprachePlatz($0.code))
                    },
                    gewaehlt: spracheWahl)
                    .accessibilityIdentifier(Bedienkennung.probeSprache)
            }
            beschriftet(ProbeSeitenText.wegFrage) {
                Schalter(
                    plaetze: ZuhoerWeg.allCases.map {
                        SchalterPlatz($0.wort, wert: $0, kennung: Bedienkennung.probeWegPlatz($0.rawValue))
                    },
                    gewaehlt: wegWahl)
                    .accessibilityIdentifier(Bedienkennung.probeWeg)
                Nebentext(ProbeSeitenText.wegZeile)
            }
            if !ablauf.art.mitText {
                beschriftet(ProbeArt.dauerTitel) {
                    Schalter(
                        plaetze: [false, true].map {
                            SchalterPlatz(ProbeArt.dauerWort(amStueck: $0), wert: $0,
                                          kennung: Bedienkennung.probeArtPlatz($0 ? ProbeArt.lang.rawValue : ProbeArt.frei.rawValue))
                        },
                        gewaehlt: dauerWahl)
                        .accessibilityIdentifier(Bedienkennung.probeArt)
                }
            }
            anleitung
        }
    }

    private func beschriftet<Inhalt: View>(_ titel: String, @ViewBuilder inhalt: () -> Inhalt) -> some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            Text(titel)
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
                .fixedSize(horizontal: false, vertical: true)
            inhalt()
        }
    }

    /// Die drei Schritte der gewählten Art (Text aus dem Kern: `ProbeArt.anleitung`), nummeriert.
    private var anleitung: some View {
        let schritte = ablauf.art.anleitung
        return VStack(alignment: .leading, spacing: Abstand.klein) {
            ForEach(Array(schritte.enumerated()), id: \.offset) { nummer, text in
                Text("\(nummer + 1). \(text)")
                    .font(Schrift.chip.font)
                    .foregroundStyle(Farbe.text.wert)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(Bedienkennung.probeAnleitungSchritt(nummer + 1))
            }
        }
    }

    private var spracheWahl: Binding<ProbeSprache> {
        Binding(get: { ablauf.sprache }, set: { ablauf.waehlen(sprache: $0) })
    }

    private var wegWahl: Binding<ZuhoerWeg> {
        Binding(get: { ablauf.weg }, set: { ablauf.waehlen(weg: $0) })
    }

    private var dauerWahl: Binding<Bool> {
        Binding(get: { ablauf.art.amStueck },
                set: { ablauf.waehlen(art: ProbeArt.aus(textModus: ablauf.art.textModus, amStueck: $0)) })
    }

    // MARK: Hilfen

    static func zeitText(_ sekunden: Int) -> String {
        "\(Ziffer.zwei(sekunden / 60)):\(Ziffer.zwei(sekunden % 60))"
    }

    static func gbText(_ gb: Double) -> String {
        let zehntel = Int((gb * 10).rounded())
        return "\(zehntel / 10),\(zehntel % 10) GB"
    }
}
