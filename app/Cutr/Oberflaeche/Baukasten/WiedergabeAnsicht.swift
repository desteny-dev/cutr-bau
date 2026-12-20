@preconcurrency import AVFoundation
import SwiftUI
import UIKit
import DrehKern

// Auftrag E06: Der Spieler, den zwei Seiten benutzen: die Dreh-Seite (ein Take, mit „Live“ zurück) und „Schneiden“ (der Rohschnitt
// als ein Film). Die Ansicht zeichnet nur: Welche Datei, welche Stelle, wo ein Schnitt liegt, was fehlt, kommt aus dem Kern
// (`Film`, `FilmQuelle`); der Spieler (`FilmSpieler`) legt die Stücke ab und meldet die Stelle zurück.
// Aussehen: nur Bausteine und Werte des Baukastens; die Tippflächen sind mindestens 44 × 44 pt.

/// Die Fläche, auf der AVFoundation den Film zeichnet.
struct SpielerFlaeche: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> SpielerAnsicht {
        let ansicht = SpielerAnsicht()
        ansicht.backgroundColor = .black
        ansicht.ebene.player = player
        ansicht.ebene.videoGravity = .resizeAspect
        return ansicht
    }

    func updateUIView(_ ansicht: SpielerAnsicht, context: Context) {
        if ansicht.ebene.player !== player { ansicht.ebene.player = player }
    }

    final class SpielerAnsicht: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var ebene: AVPlayerLayer {
            // layerClass garantiert den Typ.
            layer as! AVPlayerLayer
        }
    }
}

/// Der Film mit seinen Knöpfen: Bild, darunter Abspielen · (Schnitt zurück · vor) · Regler · Zeit, und bei mehreren Stücken der
/// Streifen mit den Schnitten. Mit `live` steht rechts der Knopf „Live“ (zurück zur Kamera).
struct WiedergabeAnsicht: View {
    @State private var spieler: FilmSpieler
    private let quelle: FilmQuelle?
    private let startMs: Int
    private let seitenverhaeltnis: CGFloat?
    private let live: (() -> Void)?

    /// Ein Film von der Platte.
    /// - Parameters:
    ///   - startMs: wo der Zeiger zuerst steht (ms im Film).
    ///   - seitenverhaeltnis: Breite durch Höhe des Bildes; nil = das Bild füllt den Platz, den die Ansicht bekommt.
    ///   - live: „Live“ zurück zur Kamera; nil = der Knopf steht nicht da (kein Knopf ohne Wirkung).
    init(quelle: FilmQuelle, startMs: Int = 0, seitenverhaeltnis: CGFloat? = 16.0 / 9.0, live: (() -> Void)? = nil,
         mitStreifen: Bool = true) {
        _spieler = State(initialValue: FilmSpieler())
        self.quelle = quelle
        self.startMs = startMs
        self.seitenverhaeltnis = seitenverhaeltnis
        self.live = live
        self.mitStreifen = mitStreifen
    }

    /// Nur ein Zustand zum Zeigen (Bilder und Katalog): ohne Spieler, die ruhige Fläche mit dem Abspiel-Zeichen.
    init(still film: Film, positionMs: Int = 0, laeuft: Bool = false, seitenverhaeltnis: CGFloat? = 16.0 / 9.0,
         live: (() -> Void)? = nil, mitStreifen: Bool = true) {
        _spieler = State(initialValue: FilmSpieler(still: film, positionMs: positionMs, laeuft: laeuft))
        quelle = nil
        startMs = positionMs
        self.seitenverhaeltnis = seitenverhaeltnis
        self.live = live
        self.mitStreifen = mitStreifen
    }

    /// Der Streifen unter dem Bild; die Schnitt-Seite (D11) zeigt statt dessen ihre Reihen Kapitel · Stücke · Kamera.
    private let mitStreifen: Bool

    var body: some View {
        VStack(spacing: Abstand.normal) {
            bild
            if mitStreifen, spieler.film.stuecke.count > 1 {
                WiedergabeStreifen(spieler: spieler)
            }
            steuerung
        }
        .task {
            guard let quelle else { return }
            await spieler.laden(quelle)
            if startMs > 0 { spieler.springen(zuMs: startMs) }
        }
        .onChange(of: startMs) { _, neu in spieler.springen(zuMs: neu) }
        .onDisappear { spieler.anhalten() }
    }

    // MARK: Bild

    private var bild: some View {
        Taste(haptik: nil, stil: .zeile, aktion: { spieler.umschalten() }) {
            ZStack {
                if spieler.hatBild, let player = spieler.player {
                    SpielerFlaeche(player: player)
                } else {
                    AufnahmeBildPlatzhalter()
                }
                if spieler.film.fehltBei(ms: spieler.positionMs) {
                    Farbe.karte.wert
                    Text(SchneidenInhalt.fehltWort)
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.text.wert)
                }
                if !spieler.laeuft {
                    Image(systemName: "play.fill")
                        .font(Schrift.plus.font)
                        .foregroundStyle(Farbe.text.wert)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: seitenverhaeltnis == nil ? .infinity : Mass.wiedergabeHoehe)
            .modifier(SeitenverhaeltnisWahl(wert: seitenverhaeltnis))
            .clipShape(RoundedRectangle(cornerRadius: Radius.kachelBild, style: .continuous))
            .contentShape(Rectangle())
        }
        .accessibilityLabel(spieler.laeuft ? "Anhalten" : "Abspielen")
        .accessibilityIdentifier(Bedienkennung.wiedergabe("bild"))
    }

    // MARK: Steuerung

    private var steuerung: some View {
        HStack(spacing: Abstand.mittel) {
            if !spieler.film.schnitte.isEmpty {
                symbolKnopf("backward.end.fill", name: "Zurück zum Schnitt", kennung: Bedienkennung.wiedergabe("zurueck")) { spieler.zumVorherigenSchnitt() }
            }
            symbolKnopf(spieler.laeuft ? "pause.fill" : "play.fill", name: spieler.laeuft ? "Anhalten" : "Abspielen", kennung: Bedienkennung.wiedergabe("spielen")) {
                spieler.umschalten()
            }
            if !spieler.film.schnitte.isEmpty {
                symbolKnopf("forward.end.fill", name: "Vor zum nächsten Schnitt", kennung: Bedienkennung.wiedergabe("weiter")) { spieler.zumNaechstenSchnitt() }
            }
            Slider(
                value: Binding(get: { Double(spieler.positionMs) }, set: { spieler.springen(zuMs: Int($0)) }),
                in: 0...Double(max(1, spieler.film.dauerMs)),
                onEditingChanged: { aktiv in
                    if aktiv { spieler.ziehenBeginnt() } else { spieler.ziehenEndet() }
                }
            )
            .tint(Farbe.akzent.wert)
            .disabled(!spieler.bereit)
            .accessibilityLabel("Stelle im Film")
            .accessibilityIdentifier(Bedienkennung.wiedergabe("regler"))
            Text(spieler.film.zeitText(positionMs: spieler.positionMs))
                .font(Schrift.beschriftung.font.monospacedDigit())
                .foregroundStyle(Farbe.nebentext.wert)
                .lineLimit(1)
                .fixedSize()
                .accessibilityIdentifier(Bedienkennung.wiedergabe("zeit"))
            if let live {
                liveKnopf(live)
            }
        }
    }

    private func symbolKnopf(_ symbol: String, name: String, kennung: String, aktion: @escaping () -> Void) -> some View {
        Taste(haptik: .leicht, aktion: aktion) {
            Image(systemName: symbol)
                .font(Schrift.symbol.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .contentShape(Rectangle())
        }
        .disabled(!spieler.bereit)
        .accessibilityLabel(name)
        .accessibilityIdentifier(kennung)
    }

    /// „Live“: zurück zum Bild der Kamera (Wort aus dem Kern).
    private func liveKnopf(_ aktion: @escaping () -> Void) -> some View {
        Taste(haptik: .leicht, aktion: aktion) {
            Text(AufnahmeWiedergabe.liveWort)
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
                .padding(.horizontal, Abstand.rand)
                .frame(minHeight: Mass.tippMin)
                .contentShape(Capsule())
        }
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityLabel("Zurück zum Live-Bild")
        .accessibilityIdentifier(Bedienkennung.wiedergabe("live"))
    }
}

/// Setzt das Seitenverhältnis, wenn eins gegeben ist; sonst füllt die Fläche den Platz.
private struct SeitenverhaeltnisWahl: ViewModifier {
    let wert: CGFloat?

    func body(content: Content) -> some View {
        if let wert {
            content.aspectRatio(wert, contentMode: .fit)
        } else {
            content
        }
    }
}

/// Der Streifen unter dem Bild: ein Feld je Stück (Lage in Promille vom Kern), zwischen zwei Feldern liegt ein Schnitt. Stücke, deren
/// Aufnahme fehlt, sind blass; der Zeiger steht als dünner Strich auf der Stelle.
struct WiedergabeStreifen: View {
    let spieler: FilmSpieler

    var body: some View {
        GeometryReader { geo in
            let breite = geo.size.width
            ZStack(alignment: .leading) {
                ForEach(Array(spieler.film.streifen.enumerated()), id: \.offset) { _, teil in
                    RoundedRectangle(cornerRadius: Radius.saeule, style: .continuous)
                        .fill(teil.fehlt ? Farbe.trennlinie.wert : Farbe.fuellung.wert)
                        .frame(width: max(1, breite * CGFloat(teil.bisPromille - teil.vonPromille) / 1000 - Abstand.winzig))
                        .offset(x: breite * CGFloat(teil.vonPromille) / 1000)
                }
                Capsule()
                    .fill(Farbe.akzent.wert)
                    .frame(width: Abstand.klein)
                    .offset(x: breite * CGFloat(spieler.film.promille(beiMs: spieler.positionMs)) / 1000 - Abstand.winzig)
            }
        }
        .frame(height: Mass.taktBalken * 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SchneidenInhalt.von(film: spieler.film).szenenText)
        .accessibilityIdentifier(Bedienkennung.wiedergabe("streifen"))
    }
}

/// Ein Take auf der Dreh-Seite: lädt den Film des Takes (die Datei muss auf diesem iPhone liegen) und zeigt ihn mit dem Spieler;
/// bis dahin, und wenn es keine Datei gibt, die ruhige Fläche mit dem Abspiel-Zeichen. „Live“ steht auf der Dreh-Seite selbst.
struct TakeWiedergabeAnsicht: View {
    let teilId: Kennung
    let takeNummer: Int
    let startMs: Int
    let quelleFuer: WiedergabeQuelleWahl
    @State private var quelle: FilmQuelle?

    private struct Schluessel: Hashable {
        let teilId: Kennung
        let takeNummer: Int
    }

    var body: some View {
        Group {
            if let quelle {
                WiedergabeAnsicht(quelle: quelle, startMs: startMs, seitenverhaeltnis: nil)
                    .id(Schluessel(teilId: teilId, takeNummer: takeNummer))
            } else {
                ZStack {
                    AufnahmeBildPlatzhalter()
                    Image(systemName: "play.fill")
                        .font(Schrift.plus.font)
                        .foregroundStyle(Farbe.text.wert)
                        .accessibilityHidden(true)
                }
            }
        }
        .task(id: Schluessel(teilId: teilId, takeNummer: takeNummer)) {
            quelle = quelleFuer.hole(teilId, takeNummer)
        }
    }
}

/// Woher die Dreh-Seite den Film eines Takes holt (Teil, Nummer des Takes); die Seite, die sie zeigt, setzt es mit
/// `.environment(\.wiedergabeQuelle, …)`. Ohne Wert bleibt auf der Dreh-Seite die ruhige Fläche mit dem Abspiel-Zeichen.
struct WiedergabeQuelleWahl: Sendable {
    let hole: @MainActor (Kennung, Int) -> FilmQuelle?
}

private struct WiedergabeQuelleSchluessel: EnvironmentKey {
    static let defaultValue: WiedergabeQuelleWahl? = nil
}

extension EnvironmentValues {
    var wiedergabeQuelle: WiedergabeQuelleWahl? {
        get { self[WiedergabeQuelleSchluessel.self] }
        set { self[WiedergabeQuelleSchluessel.self] = newValue }
    }
}
