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

/// Weicher Rand (Version 4, D12): Hinter dem Kopf und hinter der Tab-Leiste deckt der Hintergrund ganz; davor läuft der Inhalt
/// auf genau `Mass.randAuslauf` (= `Abstand.box`, der Abstand zwischen Boxen) in den Hintergrund aus. So ist das Ausblenden auf der
/// Höhe von Kopf und Leiste schon fertig (Rückmeldung 20.12.: bis D11 deckte er unten nur zu 70 %, und man sah Text halb unter der
/// Leiste). Eine Box, die mit `Abstand.box` Luft über der Leiste steht, bleibt ganz klar; nur Inhalt, der darunter rollt, blendet aus.
/// Nie heller (kein Material). Die Unschärfe beim Rollen gibt der weiche Rand des Systems dazu (`scrollEdgeEffectStyle(.soft)`).
/// Reicht bis zum Rand des Bildschirms, nimmt keine Tipps an. Die eine Stelle für alle festen Leisten oben und unten
/// (Kopf, Tab-Leiste, Knopf-Leisten der Seiten): sie rufen `.weicherRand(...)` auf.
struct WeicherRand: View {
    enum Seite {
        case oben
        case unten
    }

    let seite: Seite

    var body: some View {
        VStack(spacing: 0) {
            if seite == .unten { auslauf }
            Farbe.hintergrund.wert
            if seite == .oben { auslauf }
        }
        .padding(seite == .oben ? .bottom : .top, -Mass.randAuslauf)
        .ignoresSafeArea(edges: seite == .oben ? .top : .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Der Übergang vor der Leiste: an der Leiste deckend, zum Inhalt hin durchsichtig.
    private var auslauf: some View {
        let grund = Farbe.hintergrund.wert
        return LinearGradient(
            colors: [grund.opacity(0), grund],
            startPoint: seite == .oben ? .bottom : .top,
            endPoint: seite == .oben ? .top : .bottom
        )
        .frame(height: Mass.randAuslauf)
    }
}

extension View {
    /// Für feste Leisten am Rand (Tab-Leiste, Knopf-Leisten unten, Kopf): legt den weichen Rand dahinter.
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
