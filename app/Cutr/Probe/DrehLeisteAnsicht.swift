import SwiftUI
import DrehKern

// Auftrag DR: die Leiste der Dreh-Seite (`plan/soll_dreh/soll_1` bis `soll_3`): in der Mitte der große Knopf, links und rechts höchstens
// je ein Knopf mit Wort. Sie steht immer an derselben Stelle. Der große Knopf wird im Augenblick des Tippens Stopp (oder wieder
// Aufnahme), auch wenn die Kamera noch arbeitet; bleibt die Wirkung aus, springt er zurück.

struct DrehLeisteDaten: Equatable, Sendable {
    var links: FilmKnopf?
    var rechts: FilmKnopf?
    var mitte: FilmMitte
    var wartet: Bool
    var leiste: BildRechteck
    var aufnahme: BildRechteck
    var linksPlatz: BildRechteck
    var rechtsPlatz: BildRechteck
    var faktor: Double
}

struct DrehLeisteAnsicht: View, Equatable {
    let daten: DrehLeisteDaten
    let knopf: (FilmKnopf) -> Void
    let mitte: (FilmMitte) -> Void

    /// Was der große Knopf schon zeigt, bevor die Kamera so weit ist: true = Stopp, false = Aufnahme; nil = was wirklich ist.
    @State private var vorab: Bool?

    nonisolated static func == (links: DrehLeisteAnsicht, rechts: DrehLeisteAnsicht) -> Bool { links.daten == rechts.daten }

    var body: some View {
        ZStack(alignment: .topLeading) {
            grund.platz(daten.leiste)
            seitenKnopf(daten.links).platz(daten.linksPlatz)
            seitenKnopf(daten.rechts).platz(daten.rechtsPlatz)
            grosserKnopf.platz(daten.aufnahme)
        }
        .onChange(of: daten.mitte) { vorab = nil }
        .task(id: vorab) {
            guard vorab != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            Bewegung.mit(.tipp) { vorab = nil }
        }
    }

    private var grund: some View {
        Capsule()
            .fill(Farbe.karte.wert.opacity(0.96))
            .overlay(Capsule().fill(Farbe.fuellung.wert))
            .overlay(Capsule().strokeBorder(Farbe.kartenKante.wert, lineWidth: 1))
            .accessibilityHidden(true)
    }

    // MARK: Seiten

    @ViewBuilder
    private func seitenKnopf(_ art: FilmKnopf?) -> some View {
        if let art {
            Taste(haptik: .leicht, aktion: { knopf(art) }) {
                VStack(spacing: Abstand.winzig) {
                    Image(systemName: Self.symbol(art))
                        .font(Schrift.dreh(20 * daten.faktor, .medium))
                        .foregroundStyle(Farbe.text.wert)
                        .frame(height: 26 * daten.faktor)
                        .accessibilityHidden(true)
                    Text(Self.wort(art))
                        .font(Schrift.dreh(11.5 * daten.faktor, .medium))
                        .foregroundStyle(Farbe.nebentext.wert)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(Self.wort(art))
            .accessibilityIdentifier(Bedienkennung.film("knopf_" + art.rawValue))
            .id(art)
            .transition(.opacity)
        } else {
            Color.clear
        }
    }

    static func wort(_ knopf: FilmKnopf) -> String {
        switch knopf {
        case .aufnahme: return "Aufnahme"
        case .stopp: return "Stopp"
        case .nochmal: return "Nochmal"
        case .weiter: return "Weiter"
        case .abspielen: return "Abspielen"
        case .anhalten: return "Anhalten"
        case .take: return "Take"
        case .uebergang: return "Übergang"
        case .bRoll: return "B-Roll"
        case .tempo: return "Tempo"
        }
    }

    static func symbol(_ knopf: FilmKnopf) -> String {
        switch knopf {
        case .aufnahme: return "record.circle"
        case .stopp: return "stop.fill"
        case .nochmal: return "arrow.counterclockwise"
        case .weiter: return "forward.end.fill"
        case .abspielen: return "play.fill"
        case .anhalten: return "pause.fill"
        case .take: return "rectangle.stack"
        case .uebergang: return "arrow.left.arrow.right"
        case .bRoll: return "film"
        case .tempo: return "speedometer"
        }
    }

    // MARK: Mitte

    private var alsStopp: Bool { vorab ?? (daten.mitte == .stopp) }

    private var dreht: Bool {
        daten.wartet || vorab != nil || daten.mitte == .kameraStartet || daten.mitte == .vorgemerkt
    }

    private var grosserKnopf: some View {
        Taste(haptik: .fest, aktion: tippen) {
            ZStack {
                Circle()
                    .strokeBorder(Farbe.text.wert, lineWidth: 3)
                    .frame(width: 55, height: 55)
                Rundung.rund(alsStopp ? 6 : 20)
                    .fill(Farbe.rot.wert)
                    .frame(width: alsStopp ? 22 : 40, height: alsStopp ? 22 : 40)
                    .opacity(daten.mitte == .kameraStartet ? 0.5 : 1)
                if dreht {
                    ProgressView()
                        .controlSize(alsStopp ? .mini : .regular)
                        .tint(Farbe.text.wert)
                }
            }
            .frame(width: CGFloat(daten.aufnahme.breite), height: CGFloat(daten.aufnahme.hoehe))
            .contentShape(Circle())
        }
        .accessibilityLabel(Self.mitteWort(daten.mitte))
        .accessibilityIdentifier(Bedienkennung.film("mitte_" + daten.mitte.rawValue))
    }

    private func tippen() {
        Bewegung.mit(.tipp) {
            switch daten.mitte {
            case .aufnahme: vorab = true
            case .stopp: vorab = false
            case .kameraStartet, .vorgemerkt: break
            }
        }
        mitte(daten.mitte)
    }

    static func mitteWort(_ mitte: FilmMitte) -> String {
        switch mitte {
        case .aufnahme: return "Aufnahme"
        case .kameraStartet: return "Aufnahme, sobald die Kamera bereit ist"
        case .vorgemerkt: return "Aufnahme vorgemerkt, tippen nimmt sie zurück"
        case .stopp: return "Stopp"
        }
    }
}
