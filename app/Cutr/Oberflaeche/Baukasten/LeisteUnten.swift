import SwiftUI

/// Die vier Orte der App (Tabs): Dashboard · Archiv (intern `videos`) · Dreh · Kanal. Tabs sind Orte, keine Aktionen.
enum TabOrt: String, CaseIterable, Identifiable, Sendable {
    case dashboard
    case videos
    case dreh
    case kanal

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .videos: return "Archiv"
        case .dreh: return "Dreh"
        case .kanal: return "Kanal"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: return "chart.bar"
        case .videos: return "archivebox"
        case .dreh: return "video"
        case .kanal: return "person.crop.square"
        }
    }

    /// Kennung für die Vorführung (Bedien-Test).
    var kennung: String {
        switch self {
        case .dashboard: return Bedienkennung.tabDashboard
        case .videos: return Bedienkennung.tabVideos
        case .dreh: return Bedienkennung.tabDreh
        case .kanal: return Bedienkennung.tabKanal
        }
    }
}

/// Weicher Rand (Version 3): Oben und unten läuft der Inhalt unscharf und blasser in den Hintergrund aus.
/// Darüber schweben unten die Tab-Leiste und oben die Kanal-Pille und der Konto-Knopf; die Beschriftung auf dem Glas
/// bleibt lesbar, und es stehen keine halben Wörter neben dem Glas. Reicht bis zum Rand des Bildschirms, nimmt keine Tipps an.
/// Der Rand liegt als Hintergrund hinter dem Kopf bzw. der Leiste und ragt `Mass.randAuslauf` über deren Fläche hinaus.
struct WeicherRand: View {
    enum Seite {
        case oben
        case unten
    }

    let seite: Seite

    var body: some View {
        let grund = Farbe.hintergrund.wert
        let zumInhalt: UnitPoint = seite == .oben ? .bottom : .top
        let zumRand: UnitPoint = seite == .oben ? .top : .bottom
        ZStack {
            // Unschärfe: voll am Rand, nach innen ausgeblendet.
            Rectangle()
                .fill(.ultraThinMaterial)
                .mask(
                    LinearGradient(
                        stops: [
                            Gradient.Stop(color: .clear, location: 0),
                            Gradient.Stop(color: .black, location: 0.5),
                            Gradient.Stop(color: .black, location: 1)
                        ],
                        startPoint: zumInhalt,
                        endPoint: zumRand
                    )
                )
            // Ausblenden: der Hintergrund deckt am Rand fast ganz.
            LinearGradient(
                stops: [
                    Gradient.Stop(color: grund.opacity(0), location: 0),
                    Gradient.Stop(color: grund.opacity(0.75), location: 0.6),
                    Gradient.Stop(color: grund.opacity(0.95), location: 1)
                ],
                startPoint: zumInhalt,
                endPoint: zumRand
            )
        }
        .padding(seite == .oben ? .bottom : .top, -Mass.randAuslauf)
        .ignoresSafeArea(edges: seite == .oben ? .top : .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Für Glas-Leisten am unteren Rand (`LeisteUnten`, `AktionsLeiste`): legt den weichen Rand dahinter. Seiten rufen das nicht auf.
    func weicherRand(_ seite: WeicherRand.Seite) -> some View {
        background(alignment: seite == .oben ? .top : .bottom) {
            WeicherRand(seite: seite)
        }
    }
}

/// Leiste unten (Version 4): eine schwebende Glas-Kapsel mit den vier Tabs, mittig, gleich breite Plätze.
/// Kein ＋ daneben: Neues entsteht dort, wo es hingehört (Dreh: neues Video, Videos: neues Format, Kanal-Pille: Kanal hinzufügen).
/// Die Fläche des gewählten Tabs gleitet beim Wechsel hinüber (Bewegung `wechsel`, Haptik `auswahl`).
/// Eigener Baustein statt der System-Tab-Leiste, weil deren Beschriftung 10 pt hat (Regel: mindestens 13 pt).
struct LeisteUnten: View {
    @Binding var ort: TabOrt
    @ScaledMetric(relativeTo: .title3) private var symbolHoehe: CGFloat = 26
    @Namespace private var raum

    init(ort: Binding<TabOrt>) {
        self._ort = ort
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(TabOrt.allCases) { platz in
                tab(platz)
            }
        }
        .padding(Abstand.klein)
        .frame(maxWidth: Mass.leisteBreite, minHeight: Mass.leisteKapsel)
        .glassEffect(.regular.interactive(), in: .capsule)
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...Werte.groessteSchriftLeiste)
        .padding(.horizontal, Abstand.seite)
        .padding(.bottom, Abstand.klein)
        .weicherRand(.unten)
    }

    private func tab(_ platz: TabOrt) -> some View {
        let gewaehlt = platz == ort
        return Taste(haptik: gewaehlt ? nil : .auswahl, stil: .zeile, aktion: {
            Bewegung.mit(.wechsel) { ort = platz }
        }) {
            VStack(spacing: Abstand.winzig) {
                Image(systemName: gewaehlt ? platz.symbol + ".fill" : platz.symbol)
                    .font(Schrift.symbol.font)
                    // Gleiche Höhe für alle Symbole, damit die Beschriftungen auf einer Linie stehen.
                    .frame(height: symbolHoehe)
                Text(platz.titel)
                    .font(Schrift.beschriftung.font)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(gewaehlt ? Farbe.akzent.wert : Farbe.text.wert)
            .frame(maxWidth: .infinity, minHeight: Mass.leisteKapsel - 2 * Abstand.klein)
            .background {
                if gewaehlt {
                    Capsule()
                        .fill(Farbe.auswahl.wert)
                        .matchedGeometryEffect(id: "auswahl", in: raum)
                }
            }
            .contentShape(Capsule())
        }
        .accessibilityLabel(platz.titel)
        .accessibilityAddTraits(gewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(platz.kennung)
    }
}
