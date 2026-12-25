import SwiftUI
import DrehKern

// Auftrag TL: weiche Ränder, Maße und das Einzige, was noch auf einer `Canvas` entsteht: das leere Stück ohne Plan. Lineal, Reihen, Bilder,
// Striche und Zeiger sind feste Ebenen (`TimelineBrett`, im Schnitt `SchnittBrett`), die beim Schieben nur wandern. Wo was liegt, sagt der
// Kern (`TimelineLage`).

extension CGRect {
    init(_ r: BildRechteck) {
        self.init(x: r.x, y: r.y, width: r.breite, height: r.hoehe)
    }
}

@MainActor
enum TimelineMaler {
    /// Das nächste, noch leere Stück: gestrichelt, mit seiner Nummer. Rot, wenn die nächste Aufnahme dorthin kommt.
    static func neu(_ ctx: GraphicsContext, lage: TimelineLage, _ a: TimelineAusschnitt, nummer: Int, gewaehlt: Bool) {
        guard let stelle = lage.neu(a) else { return }
        let farbe = gewaehlt ? Farbe.rot.wert : Farbe.nebentext.wert
        let r = CGRect(stelle)
        ctx.stroke(Rundung.rund(CGFloat(TimelineLage.kachelRadius)).path(in: r.insetBy(dx: 1.25, dy: 1.25)), with: .color(farbe),
                   style: StrokeStyle(lineWidth: 2.5, dash: [6, 5]))
        let wort = ctx.resolve(Text(String(nummer)).font(Schrift.dreh(lage.nummerGroesse, .bold)).foregroundStyle(farbe))
        ctx.draw(wort, at: CGPoint(x: r.midX, y: r.midY), anchor: .center)
    }
}

/// Die beiden roten Striche (ms).
struct TimelineSpanne: Equatable {
    var vonMs: Int
    var bisMs: Int
}

extension DynamicTypeSize {
    /// Wie groß die Schrift-Einstellung des iPhones ist (1 = normal, Kern `DrehAufteilung.schriftFaktor`).
    var timelineFaktor: Double {
        DrehAufteilung.schriftFaktor(stufe: Self.allCases.firstIndex(of: self) ?? DrehAufteilung.normaleSchriftStufe)
    }
}

// MARK: - Weiche Ränder

/// Links und rechts läuft die Timeline weich aus (als Maske).
struct TimelineKanten: View {
    var body: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: CGFloat(TimelineLage.weich))
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: CGFloat(TimelineLage.weich))
        }
    }
}

extension Mass {
    /// Auftrag TL: Deckkraft der Kapitel-Farbe je Reihe (`soll_1`); auch Offenes trägt Farbe.
    static func timelineAnteil(_ ebene: PlanEbene) -> Double {
        switch ebene {
        case .kapitel: return 0.50
        case .szene: return 0.32
        case .abschnitt: return 0.20
        }
    }
    /// So viel verliert, was außerhalb der roten Striche liegt.
    static let timelineAussen: Double = 0.5
    /// Die Striche des Lineals auf `nebentext`.
    static let timelineLineal: Double = 0.6
    /// Schild mit der Nummer auf einer Kachel.
    static let timelineSchildBreite: CGFloat = 20
    static let timelineSchildHoehe: CGFloat = 18
    static let timelineSchildRand: CGFloat = 6
    static let timelineSchildGrund: Double = 0.6
}
