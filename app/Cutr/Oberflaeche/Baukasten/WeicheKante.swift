import SwiftUI

// Weiche Kante (Auftrag D9, Grundregel 1): Wo Inhalt am Rand einer Box oder des Bildschirms abgeschnitten wird (Ring-Reihe,
// Listen, Text der Aufnahme), läuft er vorher mit Verlauf UND leichter Unschärfe aus, nie hart. Diese eine Stelle gibt es im
// Baukasten; jede wischbare Reihe und jede abgeschnittene Liste ruft `.weicheKanten(...)` auf.
//
// Wie: Der Inhalt wird zum Rand hin durchsichtig (Maske mit Verlauf), darüber liegt am Rand ein Streifen Unschärfe
// (Material), der selbst wieder mit einem Verlauf ausläuft. Der Streifen fängt keine Tipps ab und wird nicht vorgelesen.

extension View {
    /// Lässt den Inhalt an den genannten Kanten weich auslaufen (Verlauf und leichte Unschärfe).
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
            .mask {
                KantenVerlauf(kanten: kanten, breite: breite)
            }
            .overlay {
                KantenUnschaerfe(kanten: kanten, breite: breite)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

/// Maske: in der Mitte deckend, an den Kanten zum Rand hin durchsichtig.
private struct KantenVerlauf: View {
    let kanten: Edge.Set
    let breite: CGFloat

    var body: some View {
        waagrecht
            .mask { senkrecht }
    }

    private var waagrecht: some View {
        HStack(spacing: 0) {
            if kanten.contains(.leading) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: breite)
            }
            Rectangle().fill(.black)
            if kanten.contains(.trailing) {
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: breite)
            }
        }
    }

    private var senkrecht: some View {
        VStack(spacing: 0) {
            if kanten.contains(.top) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: breite)
            }
            Rectangle().fill(.black)
            if kanten.contains(.bottom) {
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: breite)
            }
        }
    }
}

/// Die leichte Unschärfe an den Kanten: ein Streifen Material, der zur Mitte hin ausläuft.
private struct KantenUnschaerfe: View {
    let kanten: Edge.Set
    let breite: CGFloat

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                if kanten.contains(.leading) {
                    streifen(von: .leading, bis: .trailing).frame(width: breite)
                }
                Spacer(minLength: 0)
                if kanten.contains(.trailing) {
                    streifen(von: .trailing, bis: .leading).frame(width: breite)
                }
            }
            VStack(spacing: 0) {
                if kanten.contains(.top) {
                    streifen(von: .top, bis: .bottom).frame(height: breite)
                }
                Spacer(minLength: 0)
                if kanten.contains(.bottom) {
                    streifen(von: .bottom, bis: .top).frame(height: breite)
                }
            }
        }
    }

    private func streifen(von anfang: UnitPoint, bis ende: UnitPoint) -> some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .opacity(Mass.weicheKanteUnschaerfe)
            .mask {
                LinearGradient(colors: [.black, .clear], startPoint: anfang, endPoint: ende)
            }
    }
}

extension Mass {
    /// Breite des weichen Auslaufs am Rand (Verlauf und Unschärfe).
    static let weicheKante: CGFloat = 24
    /// Wie stark die Unschärfe am Rand deckt (0–1); leicht, damit sie den Verlauf nur weicher macht.
    static let weicheKanteUnschaerfe: Double = 0.7
}
