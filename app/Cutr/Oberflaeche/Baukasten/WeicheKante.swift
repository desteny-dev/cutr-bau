import SwiftUI

// Weiche Kante (Auftrag D9, Grundregel 1; D10 neu gebaut): Wo Inhalt am Rand einer Box oder des Bildschirms abgeschnitten wird
// (Ring-Reihe, Listen, Text der Aufnahme, Ende der Video-Seite), läuft er vorher weich aus: Er wird zum Rand hin unscharf und
// durchsichtig und blendet so in den Hintergrund aus, der hinter ihm liegt – nie heller. Diese eine Stelle gibt es im Baukasten;
// jede wischbare Reihe und jede abgeschnittene Liste ruft `.weicheKanten(...)` auf.
//
// Wie (D10): Bis D9 lag am Rand ein Streifen Material; Material hellt im Dunkeln auf (Bau 23: heller Schleier um den Text der
// Aufnahme). Jetzt gibt es kein Material mehr: Der Inhalt wird mit einem Verlauf ins Durchsichtige maskiert (darunter liegt der
// Hintergrund, also wird nichts heller), und Rollflächen bekommen dazu die weiche Rand-Unschärfe des Systems
// (`scrollEdgeEffectStyle(.soft)`, iOS 26), die den Inhalt beim Rollen zum Rand hin unscharf macht. Nimmt keine Tipps weg.

extension View {
    /// Lässt den Inhalt an den genannten Kanten weich auslaufen: zum Rand hin unscharf und in den Hintergrund ausgeblendet.
    /// - Parameters:
    ///   - kanten: welche Kanten (Standard: links und rechts, für wischbare Reihen).
    ///   - breite: wie breit der Auslauf ist (Standard `Mass.weicheKante`).
    func weicheKanten(_ kanten: Edge.Set = .horizontal, breite: CGFloat = Mass.weicheKante) -> some View {
        modifier(WeicheKantenStil(kanten: kanten, breite: breite))
    }
}

/// Die weiche Kante als Modifier (eine Stelle für alle Orte).
struct WeicheKantenStil: ViewModifier {
    let kanten: Edge.Set
    let breite: CGFloat

    func body(content: Content) -> some View {
        content
            // Unschärfe am Rand für Rollflächen darin (System, iOS 26); auf anderem Inhalt wirkt sie nicht.
            .scrollEdgeEffectStyle(.soft, for: kanten)
            .mask {
                KantenVerlauf(kanten: kanten, breite: breite)
            }
    }
}

/// Maske: in der Mitte deckend, an den Kanten zum Rand hin durchsichtig (dort scheint der Hintergrund durch).
/// Der Verlauf hat drei Stufen, damit der Auslauf weich beginnt und am Rand ganz verschwindet.
struct KantenVerlauf: View {
    let kanten: Edge.Set
    let breite: CGFloat

    private static let stufen: [Gradient.Stop] = [
        Gradient.Stop(color: .clear, location: 0),
        Gradient.Stop(color: .black.opacity(Mass.weicheKanteMitte), location: 0.5),
        Gradient.Stop(color: .black, location: 1),
    ]

    var body: some View {
        waagrecht
            .mask { senkrecht }
    }

    private var waagrecht: some View {
        HStack(spacing: 0) {
            if kanten.contains(.leading) {
                LinearGradient(stops: Self.stufen, startPoint: .leading, endPoint: .trailing)
                    .frame(width: breite)
            }
            Rectangle().fill(.black)
            if kanten.contains(.trailing) {
                LinearGradient(stops: Self.stufen, startPoint: .trailing, endPoint: .leading)
                    .frame(width: breite)
            }
        }
    }

    private var senkrecht: some View {
        VStack(spacing: 0) {
            if kanten.contains(.top) {
                LinearGradient(stops: Self.stufen, startPoint: .top, endPoint: .bottom)
                    .frame(height: breite)
            }
            Rectangle().fill(.black)
            if kanten.contains(.bottom) {
                LinearGradient(stops: Self.stufen, startPoint: .bottom, endPoint: .top)
                    .frame(height: breite)
            }
        }
    }
}

extension Mass {
    /// Breite des weichen Auslaufs am Rand.
    static let weicheKante: CGFloat = 24
    /// Wie stark der Inhalt in der Mitte des Auslaufs noch deckt (0–1).
    static let weicheKanteMitte: Double = 0.55
}
