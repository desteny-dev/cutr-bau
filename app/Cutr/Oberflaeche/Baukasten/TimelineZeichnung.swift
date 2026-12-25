import SwiftUI
import DrehKern

// Auftrag TL: was die Timeline zeichnet, gleich für Dreh und Schnitt (`soll_1`, `soll_2`, `soll_3`): Lineal, farbige Reihen, rote
// Striche, Zeiger mit Zeit, weiche Ränder. Gezeichnet wird auf einer `Canvas`: Beim Schieben ändert sich nur eine Zahl, und es werden
// keine einzelnen Ansichten bewegt. Wo was liegt, sagt der Kern (`TimelineLage`).

extension CGRect {
    init(_ r: BildRechteck) {
        self.init(x: r.x, y: r.y, width: r.breite, height: r.hoehe)
    }
}

/// Die einzelnen Teile; jeder zeichnet auf eine fertige `GraphicsContext`.
@MainActor
enum TimelineMaler {
    private static let endlos = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

    static func breite(_ wort: GraphicsContext.ResolvedText) -> Double { Double(wort.measure(in: endlos).width) }

    // MARK: Zeiger

    private static func zeit(_ ctx: GraphicsContext, lage: TimelineLage, ms: Double) -> GraphicsContext.ResolvedText {
        ctx.resolve(Text(DauerText.uhr(ms: Int(ms.rounded())))
            .font(Schrift.dreh(lage.kapselGroesse, .bold))
            .foregroundStyle(Farbe.aufAkzent.wert))
    }

    static func kapsel(_ ctx: GraphicsContext, lage: TimelineLage, zeigerX x: Double, ms: Double) -> BildRechteck? {
        lage.kapsel(zeigerX: x, schriftBreite: breite(zeit(ctx, lage: lage, ms: ms)))
    }

    /// Der weiße Zeiger mit der Zeit darüber; er liegt über allem.
    static func zeiger(_ ctx: GraphicsContext, lage: TimelineLage, x: Double, ms: Double) {
        guard let k = kapsel(ctx, lage: lage, zeigerX: x, ms: ms) else { return }
        let strich = CGRect(x: x - TimelineLage.zeigerBreite / 2, y: lage.zeiger.y - 4,
                            width: TimelineLage.zeigerBreite, height: lage.zeiger.hoehe + 4)
        ctx.fill(Path(strich), with: .color(Farbe.akzent.wert))
        let r = CGRect(k)
        ctx.fill(Rundung.rund(r.height / 2).path(in: r), with: .color(Farbe.akzent.wert))
        ctx.draw(zeit(ctx, lage: lage, ms: ms), at: CGPoint(x: r.midX, y: r.midY), anchor: .center)
    }

    // MARK: Lineal

    static func lineal(_ ctx: GraphicsContext, lage: TimelineLage, _ a: TimelineAusschnitt, kapsel: BildRechteck?) {
        guard let band = lage.lineal else { return }
        let farbe = Farbe.nebentext.wert.opacity(Mass.timelineLineal)
        for s in lage.linealStriche(a) {
            let strich = CGRect(x: s.x - 0.5, y: band.ende - TimelineLage.linealStrich, width: 1, height: TimelineLage.linealStrich)
            ctx.fill(Path(strich), with: .color(farbe))
            let wort = ctx.resolve(Text(DauerText.uhr(ms: s.ms))
                .font(Schrift.dreh(lage.linealGroesse))
                .foregroundStyle(Farbe.nebentext.wert))
            guard TimelineLage.linealSchriftFrei(x: s.x, breite: breite(wort), kapsel: kapsel) else { continue }
            let ort = CGPoint(x: s.x + TimelineLage.linealSchriftLuft, y: band.ende - TimelineLage.linealStrich / 2)
            ctx.draw(wort, at: ort, anchor: .leading)
        }
    }

    // MARK: Reihen

    static func reihen(_ ctx: GraphicsContext, lage: TimelineLage, zeilen: [[FilmReiheStueck]], _ a: TimelineAusschnitt,
                       spanne: TimelineSpanne?) {
        guard lage.art != .ohnePlan else { return }
        ctx.drawLayer { ebene in
            for s in lage.stuecke(zeilen, a) { stueck(ebene, s, schrift: lage.nameGroesse(zeile: s.zeile)) }
            // Was nicht aufgenommen wird, tritt zurück (halb durchsichtig, auf jedem Grund gleich).
            guard let spanne, let oben = lage.reihen.first, let unten = lage.reihen.last else { return }
            let von = max(0, a.x(ms: Double(spanne.vonMs)))
            let bis = min(lage.breite, a.x(ms: Double(spanne.bisMs)))
            ebene.blendMode = .destinationOut
            let h = unten.ende - oben.y
            let halb = GraphicsContext.Shading.color(.black.opacity(Mass.timelineAussen))
            if von > 0 { ebene.fill(Path(CGRect(x: 0, y: oben.y, width: min(von, lage.breite), height: h)), with: halb) }
            if bis < lage.breite {
                let x = max(bis, 0)
                ebene.fill(Path(CGRect(x: x, y: oben.y, width: lage.breite - x, height: h)), with: halb)
            }
        }
    }

    private static func stueck(_ ctx: GraphicsContext, _ s: TimelineStueckLage, schrift: Double) {
        let r = CGRect(s.flaeche)
        let radius = min(CGFloat(TimelineLage.stueckRadius), min(r.width, r.height) / 2)
        let farbe = KapitelFarbe.wert(s.stueck.farbe).opacity(Mass.timelineAnteil(s.stueck.ebene))
        ctx.fill(Rundung.rund(radius).path(in: r), with: .color(farbe))
        if s.schriftPlatz > 0 {
            func gesetzt(_ text: String) -> GraphicsContext.ResolvedText {
                ctx.resolve(Text(text).font(Schrift.dreh(schrift, .medium)).foregroundStyle(Farbe.text.wert))
            }
            if let wort = TimelineLage.schrift(s.stueck, platz: s.schriftPlatz, breite: { breite(gesetzt($0)) }) {
                ctx.draw(gesetzt(wort), at: CGPoint(x: CGFloat(s.schriftX), y: r.midY), anchor: .leading)
            }
        }
        switch s.zeichen {
        case .haken?:
            var weg = Path()
            weg.move(to: CGPoint(x: r.maxX - 17, y: r.midY + 0.5))
            weg.addLine(to: CGPoint(x: r.maxX - 13.5, y: r.midY + 4))
            weg.addLine(to: CGPoint(x: r.maxX - 8, y: r.midY - 4))
            ctx.stroke(weg, with: .color(StandFarbe.erledigt.wert), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        case .punkt?:
            let punkt = CGRect(x: r.maxX - 12 - 3.6, y: r.midY - 3.6, width: 7.2, height: 7.2)
            ctx.fill(Path(ellipseIn: punkt), with: .color(StandFarbe.dran.wert))
        case nil:
            break
        }
    }

    // MARK: Rote Striche

    static func spanne(_ ctx: GraphicsContext, lage: TimelineLage, _ a: TimelineAusschnitt, _ spanne: TimelineSpanne,
                       mitGriffen: Bool) {
        let von = a.x(ms: Double(spanne.vonMs))
        let bis = a.x(ms: Double(spanne.bisMs))
        let dick = TimelineLage.strichBreite
        let rot = GraphicsContext.Shading.color(Farbe.rot.wert)
        let links = max(von - dick / 2, 0)
        let rechts = min(bis + dick / 2, lage.breite)
        guard rechts > links else { return }
        ctx.fill(Path(CGRect(x: links, y: lage.striche.y, width: rechts - links, height: dick)), with: rot)
        for x in [von, bis] where x >= 0 && x <= lage.breite {
            ctx.fill(Path(CGRect(x: x - dick / 2, y: lage.striche.y, width: dick, height: lage.striche.hoehe)), with: rot)
        }
        guard mitGriffen else { return }
        for strich in SpannenStrich.allCases {
            guard let griff = lage.griff(strich, vonX: von, bisX: bis) else { continue }
            let r = CGRect(griff)
            ctx.fill(Rundung.rund(6).path(in: r), with: rot)
            for x in [r.midX - 2.5, r.midX + 2.5] {
                ctx.fill(Path(CGRect(x: x - 0.75, y: r.minY + 6, width: 1.5, height: r.height - 12)), with: .color(.white))
            }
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
