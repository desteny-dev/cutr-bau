import SwiftUI
import DrehKern

// Auftrag KB: die Zeichen im Kamerabild, genau wie im Soll-Bild (`plan/soll_dreh/soll_1.svg`, Feld 24 × 24, Strich 1,8 pt, runde Enden).
// Die Zeichen des Systems treffen „Zu hell“ und „Schärfe“ nicht, darum sind sie hier gezeichnet.

/// Die Linien eines Zeichens.
struct BildZeichen: Shape {
    enum Motiv: Sendable {
        case gitter
        case waage
        case zuHell
        case schaerfe
        case wenden
    }

    let motiv: Motiv

    init(_ motiv: Motiv) { self.motiv = motiv }

    init(_ hilfe: AufnahmeBildHilfe) {
        switch hilfe {
        case .gitter: motiv = .gitter
        case .waage: motiv = .waage
        case .zebra: motiv = .zuHell
        case .schaerfe: motiv = .schaerfe
        }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        switch motiv {
        case .gitter: gitter(&p)
        case .waage: waage(&p)
        case .zuHell: zuHell(&p)
        case .schaerfe: schaerfe(&p)
        case .wenden: wenden(&p)
        }
        let mass = min(rect.width, rect.height) / 24
        return p.applying(CGAffineTransform(translationX: rect.midX - 12 * mass, y: rect.midY - 12 * mass).scaledBy(x: mass, y: mass))
    }

    private func linie(_ p: inout Path, _ punkte: [(CGFloat, CGFloat)]) {
        p.addLines(punkte.map { CGPoint(x: $0.0, y: $0.1) })
    }

    private func kasten(_ p: inout Path, _ rahmen: CGRect, rund: CGFloat) {
        p.addRoundedRect(in: rahmen, cornerSize: CGSize(width: rund, height: rund), style: .continuous)
    }

    private func gitter(_ p: inout Path) {
        kasten(&p, CGRect(x: 3, y: 3, width: 18, height: 18), rund: 2)
        linie(&p, [(9, 3), (9, 21)])
        linie(&p, [(15, 3), (15, 21)])
        linie(&p, [(3, 9), (21, 9)])
        linie(&p, [(3, 15), (21, 15)])
    }

    /// Eine Libelle: das Glasrohr, zwei Marken, dazwischen die Blase.
    private func waage(_ p: inout Path) {
        kasten(&p, CGRect(x: 1.8, y: 7.6, width: 20.4, height: 8.8), rund: 4.4)
        linie(&p, [(8.4, 7.6), (8.4, 16.4)])
        linie(&p, [(15.6, 7.6), (15.6, 16.4)])
        // So klein, dass der Strich sie ganz füllt.
        p.addEllipse(in: CGRect(x: 11, y: 11, width: 2, height: 2))
    }

    /// Eine Scheibe mit Streifen: So sehen zu helle Stellen im Bild aus.
    private func zuHell(_ p: inout Path) {
        p.addEllipse(in: CGRect(x: 3.4, y: 3.4, width: 17.2, height: 17.2))
        linie(&p, [(5.2, 10.8), (10.8, 5.2)])
        linie(&p, [(6.2, 16.4), (16.4, 6.2)])
        linie(&p, [(9.6, 19.6), (19.6, 9.6)])
        linie(&p, [(14.8, 19.6), (19.4, 15)])
    }

    /// Sucher-Ecken um ein Dreieck.
    private func schaerfe(_ p: inout Path) {
        linie(&p, [(4, 9), (4, 4), (9, 4)])
        linie(&p, [(15, 4), (20, 4), (20, 9)])
        linie(&p, [(20, 15), (20, 20), (15, 20)])
        linie(&p, [(9, 20), (4, 20), (4, 15)])
        linie(&p, [(8, 15.5), (12, 8), (16, 15.5)])
        p.closeSubpath()
    }

    /// Zwei Pfeile im Kreis.
    private func wenden(_ p: inout Path) {
        linie(&p, [(17, 3.5), (20.5, 7), (17, 10.5)])
        p.move(to: CGPoint(x: 20.5, y: 7))
        p.addLine(to: CGPoint(x: 8, y: 7))
        p.addArc(tangent1End: CGPoint(x: 3.5, y: 7), tangent2End: CGPoint(x: 3.5, y: 11.5), radius: 4.5)
        p.addLine(to: CGPoint(x: 3.5, y: 12.5))
        linie(&p, [(7, 20.5), (3.5, 17), (7, 13.5)])
        p.move(to: CGPoint(x: 3.5, y: 17))
        p.addLine(to: CGPoint(x: 16, y: 17))
        p.addArc(tangent1End: CGPoint(x: 20.5, y: 17), tangent2End: CGPoint(x: 20.5, y: 12.5), radius: 4.5)
        p.addLine(to: CGPoint(x: 20.5, y: 11.5))
    }
}

/// Ein runder Knopf im Bild mit einem gezeichneten Zeichen: sichtbar 36, Tippfläche 44, an = weiß mit schwarzem Zeichen.
struct BildZeichenKreis: View {
    let zeichen: BildZeichen
    var aktiv = false
    /// Während der Aufnahme treten die Hilfen zurück (Soll-Bild 2).
    var leise = false

    /// So groß ist das Zeichen im Kreis.
    private var groesse: CGFloat { zeichen.motiv == .wenden ? 18 : 19 }

    var body: some View {
        zeichen
            .stroke(aktiv ? Farbe.aufAkzent.wert : Farbe.text.wert, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            .frame(width: groesse, height: groesse)
            .frame(width: Mass.schalterHoehe, height: Mass.schalterHoehe)
            .background(aktiv ? Farbe.akzent.wert : Farbe.karte.wert.opacity(leise ? Self.leiserGrund : BildKreis.glas), in: Circle())
            .frame(width: Mass.tippMin, height: Mass.tippMin)
            .contentShape(Rectangle())
    }

    private static let leiserGrund = 0.5
}
