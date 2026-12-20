import SwiftUI
import DrehKern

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

/// Weicher Rand (Version 3, D10 ohne Material): Oben und unten blendet der Inhalt in den Hintergrund aus, nie heller (Material hellte
/// im Dunkeln auf). Unten bleibt der Auslauf leicht: Der Inhalt läuft sichtbar unter der Tab-Leiste weiter, die Glas-Kapsel macht
/// ihn dort unscharf (D10: durchscheinende Leiste). Oben deckt er stärker, damit neben Kanal-Pille und Konto keine halben Wörter
/// stehen. Die Unschärfe beim Rollen gibt der weiche Rand des Systems dazu (`scrollEdgeEffectStyle(.soft)` in `TabStapel`).
/// Reicht bis zum Rand des Bildschirms, nimmt keine Tipps an. Liegt hinter dem Kopf bzw. der Leiste und ragt `Mass.randAuslauf`
/// über deren Fläche hinaus.
struct WeicherRand: View {
    enum Seite {
        case oben
        case unten
    }

    let seite: Seite

    private var stufen: [Gradient.Stop] {
        let grund = Farbe.hintergrund.wert
        switch seite {
        case .oben:
            return [
                Gradient.Stop(color: grund.opacity(0), location: 0),
                Gradient.Stop(color: grund.opacity(0.75), location: 0.6),
                Gradient.Stop(color: grund.opacity(0.95), location: 1),
            ]
        case .unten:
            return [
                Gradient.Stop(color: grund.opacity(0), location: 0),
                Gradient.Stop(color: grund.opacity(Mass.randUntenMitte), location: 0.6),
                Gradient.Stop(color: grund.opacity(Mass.randUntenRand), location: 1),
            ]
        }
    }

    var body: some View {
        LinearGradient(
            stops: stufen,
            startPoint: seite == .oben ? .bottom : .top,
            endPoint: seite == .oben ? .top : .bottom
        )
        .padding(seite == .oben ? .bottom : .top, -Mass.randAuslauf)
        .ignoresSafeArea(edges: seite == .oben ? .top : .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension Mass {
    /// Unterer Rand (D10): so stark deckt der Hintergrund in der Mitte des Auslaufs und ganz am Rand. Leicht, damit der Inhalt
    /// unter der Tab-Leiste zu sehen bleibt.
    static let randUntenMitte: Double = 0.3
    static let randUntenRand: Double = 0.7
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
    /// G2 (A10): wie viele Seiten im gewählten Tab über der Grundansicht offen sind.
    let tiefe: Int
    /// G2 (A10): Ein Tipp auf den schon gewählten Tab, der tiefer ist als die Grundansicht: zurück zur Grundansicht des Tabs.
    let zurGrundansicht: () -> Void
    @ScaledMetric(relativeTo: .title3) private var symbolHoehe: CGFloat = 26
    @Namespace private var raum

    init(ort: Binding<TabOrt>, tiefe: Int = 0, zurGrundansicht: @escaping () -> Void = {}) {
        self._ort = ort
        self.tiefe = tiefe
        self.zurGrundansicht = zurGrundansicht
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
            switch TabLeiste.tipp(gewaehlt: gewaehlt, tiefe: tiefe) {
            case .wechseln: Bewegung.mit(.wechsel) { ort = platz }
            case .zurGrundansicht: zurGrundansicht()
            case .nichts: break
            }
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
