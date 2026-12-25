import SwiftUI
import DrehKern

// Auftrag TL: weiche Ränder, Maße und was noch auf einer `Canvas` entsteht: Zeiger und Lineal im Schnitt, das leere Stück ohne Plan. Der
// Dreh zeigt Lineal, Reihen, Striche und Zeiger als feste Ebenen (`TimelineBrett`), die beim Schieben nur wandern. Wo was liegt, sagt
// der Kern (`TimelineLage`).

extension CGRect {
    init(_ r: BildRechteck) {
        self.init(x: r.x, y: r.y, width: r.breite, height: r.hoehe)
    }
}

/// Die einzelnen Teile; jeder zeichnet auf eine fertige `GraphicsContext`.
@MainActor
enum TimelineMaler {
    // MARK: Zeiger

    static func kapsel(_ ctx: GraphicsContext, lage: TimelineLage, zeigerX x: Double, ms: Double) -> BildRechteck? {
        let uhr = DauerText.uhr(ms: Int(ms.rounded()))
        return lage.kapsel(zeigerX: x, schriftBreite: TimelineSchrift.breite(uhr, lage.kapselGroesse, .bold))
    }

    /// Der weiße Zeiger mit der Zeit darüber; er liegt über allem.
    static func zeiger(_ ctx: GraphicsContext, lage: TimelineLage, x: Double, ms: Double) {
        guard let k = kapsel(ctx, lage: lage, zeigerX: x, ms: ms) else { return }
        let strich = CGRect(x: x - TimelineLage.zeigerBreite / 2, y: lage.zeiger.y - 4,
                            width: TimelineLage.zeigerBreite, height: lage.zeiger.hoehe + 4)
        ctx.fill(Path(strich), with: .color(Farbe.akzent.wert))
        let r = CGRect(k)
        ctx.fill(Rundung.rund(r.height / 2).path(in: r), with: .color(Farbe.akzent.wert))
        let zeit = ctx.resolve(Text(DauerText.uhr(ms: Int(ms.rounded())))
            .font(Schrift.dreh(lage.kapselGroesse, .bold))
            .foregroundStyle(Farbe.aufAkzent.wert))
        ctx.draw(zeit, at: CGPoint(x: r.midX, y: r.midY), anchor: .center)
    }

    // MARK: Lineal

    static func lineal(_ ctx: GraphicsContext, lage: TimelineLage, _ a: TimelineAusschnitt, kapsel: BildRechteck?) {
        guard let band = lage.lineal else { return }
        let farbe = Farbe.nebentext.wert.opacity(Mass.timelineLineal)
        for s in lage.linealStriche(a) {
            let strich = CGRect(x: s.x - 0.5, y: band.ende - TimelineLage.linealStrich, width: 1, height: TimelineLage.linealStrich)
            ctx.fill(Path(strich), with: .color(farbe))
            let uhr = DauerText.uhr(ms: s.ms)
            let breite = TimelineSchrift.breite(uhr, lage.linealGroesse)
            guard TimelineLage.linealSchriftFrei(x: s.x, breite: breite, kapsel: kapsel) else { continue }
            let wort = ctx.resolve(Text(uhr).font(Schrift.dreh(lage.linealGroesse)).foregroundStyle(Farbe.nebentext.wert))
            let ort = CGPoint(x: s.x + TimelineLage.linealSchriftLuft, y: band.ende - TimelineLage.linealStrich / 2)
            ctx.draw(wort, at: ort, anchor: .leading)
        }
    }

    // MARK: Ohne Plan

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
