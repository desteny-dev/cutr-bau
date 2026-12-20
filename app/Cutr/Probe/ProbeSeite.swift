import SwiftUI
import DrehKern

/// Die Wurzel der Probe: baut die Abläufe mit der Ausrüstung des Geräts (echt auf dem iPhone, nachgebaut im Simulator).
/// Oben wählt man zwischen der Hör-Probe (VG1) und der Kopplung (VG2); beide teilen sich Kamera und Ausrüstung.
/// Als Seite im Tab Dreh geöffnet („Probe“ startet auf der Hör-Probe, „Geräte“ direkt auf der Kopplung).
struct ProbeWurzel: View {
    enum Seite: String, CaseIterable {
        case hoeren = "Hör-Probe"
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

/// Die Probe-Seite (Auftrag VG1, Aussehen seit D5): die Aufnahme-Seite (ohne Plan, also ohne Timeline) mit dem Probe-Text als Songtext.
/// Die Funktion ist dieselbe wie vorher (Auftrag VG1); geändert ist nur das Aussehen. Vor dem Start stehen hier der Weg (A oder B,
/// die Messgröße der Probe) und die Schrift-Größe; während des Durchgangs sieht man nur das Bild, den Text und die Knöpfe.
struct ProbeSeite: View {
    @Bindable var ablauf: ProbeAblauf

    /// Schriftgrößen der drei Stufen (pt).
    static let schriftGroessen: [CGFloat] = [18, 24, 32]

    var body: some View {
        AufnahmeSeite(daten: daten)
            .task { await ablauf.vorbereiten() }
    }

    // MARK: Teile

    private var daten: AufnahmeSeiteDaten {
        let stufe = min(max(ablauf.schriftStufe, 0), 2)
        var merkenAktion: (() -> Void)?
        if ablauf.phase == .laeuft {
            merkenAktion = { ablauf.merken() }
        }
        return AufnahmeSeiteDaten(
            ansicht: ablauf.aufnahmeAnsicht(),
            bild: AnyView(bild.accessibilityIdentifier(Bedienkennung.probeVorschau)),
            vorbereitung: AnyView(vorbereitung),
            jetztGroesse: Self.schriftGroessen[stufe],
            gesperrt: ablauf.aufnahmeGesperrt,
            merken: merkenAktion,
            kennung: { ProbeAblauf.aufnahmeKennung($0) },
            aktion: { knopf, _ in ablauf.aufnahmeAktion(knopf) },
            kameraWahl: { _ in })
    }

    @ViewBuilder
    private var bild: some View {
        switch ablauf.ausruestung.vorschau {
        case .kamera(let sitzung): KameraVorschau(sitzung: sitzung)
        case .testvideo: SimulatorVorschau()
        case .keine: AufnahmeBildPlatzhalter()
        }
    }

    /// Vor dem Start: Weg und Schrift-Größe, darunter der Satz zur Vorbereitung oder zu einem Fehler.
    private var vorbereitung: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            Schalter(
                plaetze: ProbeArt.allCases.map {
                    SchalterPlatz($0.titel, wert: $0, kennung: Bedienkennung.probeArtPlatz($0.rawValue))
                },
                gewaehlt: artWahl)
                .accessibilityIdentifier(Bedienkennung.probeArt)
            HStack(spacing: Abstand.mittel) {
                Schalter(
                    plaetze: ProbeSprache.allCases.map {
                        SchalterPlatz($0.name, wert: $0, kennung: Bedienkennung.probeSprachePlatz($0.code))
                    },
                    gewaehlt: spracheWahl)
                    .accessibilityIdentifier(Bedienkennung.probeSprache)
                Schalter(
                    plaetze: ZuhoerWeg.allCases.map {
                        SchalterPlatz("Weg \($0.rawValue)", wert: $0, kennung: Bedienkennung.probeWegPlatz($0.rawValue))
                    },
                    gewaehlt: $ablauf.weg)
                    .accessibilityIdentifier(Bedienkennung.probeWeg)
            }
            if ablauf.art.mitText {
                Schalter(
                    plaetze: [
                        SchalterPlatz("klein", wert: 0, kennung: Bedienkennung.probeSchriftPlatz(0)),
                        SchalterPlatz("mittel", wert: 1, kennung: Bedienkennung.probeSchriftPlatz(1)),
                        SchalterPlatz("groß", wert: 2, kennung: Bedienkennung.probeSchriftPlatz(2)),
                    ],
                    gewaehlt: $ablauf.schriftStufe)
                    .accessibilityIdentifier(Bedienkennung.probeSchrift)
            }
            anleitung
            if let status = ablauf.aufnahmeStatus {
                Text(status)
                    .font(Schrift.chip.font)
                    .foregroundStyle(Farbe.text.wert)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier(Bedienkennung.probeStatus)
            }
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

    private var artWahl: Binding<ProbeArt> {
        Binding(get: { ablauf.art }, set: { ablauf.waehlen(sprache: ablauf.sprache, art: $0) })
    }

    private var spracheWahl: Binding<ProbeSprache> {
        Binding(get: { ablauf.sprache }, set: { ablauf.waehlen(sprache: $0, art: ablauf.art) })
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
