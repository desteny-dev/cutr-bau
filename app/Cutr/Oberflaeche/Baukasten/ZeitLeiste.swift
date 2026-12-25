import SwiftUI
import DrehKern

// Auftrag FP2: die Bausteine der einen Timeline, gleich für Dreh und Schnitt. Der Zeiger steht fest in der Mitte, der Film läuft
// darunter: Ein Finger schiebt ihn, zwei Finger vergrößern (der Zeiger bleibt in der Mitte). Der Maßstab (`SchnittMassstab`) ist
// derselbe auf beiden Seiten und wird gemerkt (`FilmMerker`). Die Bausteine rechnen nichts: Lage und Bilder kommen aus dem Kern.

/// Wo eine Stelle (ms) auf dem Bildschirm steht: der Zeiger in der Mitte, der Maßstab aus dem Kern.
struct ZeitAchse {
    let massstab: SchnittMassstab
    let zeigerMs: Int
    let breite: CGFloat

    /// Die Stelle `ms` auf dem Bildschirm (x).
    func x(_ ms: Int) -> CGFloat {
        breite / 2 + CGFloat(massstab.punkte(ms: ms) - massstab.punkte(ms: zeigerMs))
    }

    /// So breit ist eine Dauer auf dem Bildschirm.
    func w(_ ms: Int) -> CGFloat {
        CGFloat(massstab.punkte(ms: max(ms, 0)))
    }

    /// Der sichtbare Teil (ms), mit `rand` Punkten links und rechts dazu.
    func sichtbar(rand: CGFloat) -> ClosedRange<Int> {
        let halb = massstab.ms(punkte: Double(breite / 2 + rand))
        return (zeigerMs - halb)...(zeigerMs + halb)
    }
}

/// Ein Finger schiebt die Timeline unter dem Zeiger, zwei Finger vergrößern sie. `gesperrt`: Gerade zieht etwas anderes (eine Kante,
/// ein Griff, ein Stück), dann schiebt der Finger nicht.
struct ZeitLeistenGesten: ViewModifier {
    let massstab: SchnittMassstab
    let zeigerMs: Int
    var gesperrt = false
    /// Der Finger beginnt (true) oder hört auf (false) zu schieben.
    var zieht: (Bool) -> Void = { _ in }
    /// Die neue Stelle unter dem Zeiger.
    let springen: (Int) -> Void
    /// Der neue Maßstab (zwei Finger).
    let zoomen: (SchnittMassstab) -> Void

    @State private var schiebt = false
    @State private var zugAnfangMs = 0
    @State private var zoomt = false
    @State private var letzteVergroesserung: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .simultaneousGesture(ziehen)
            .simultaneousGesture(vergroessern)
    }

    private var ziehen: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { wert in
                guard !gesperrt, !zoomt else { return }
                if !schiebt {
                    schiebt = true
                    zugAnfangMs = zeigerMs
                    zieht(true)
                }
                springen(zugAnfangMs - massstab.ms(punkte: Double(wert.translation.width)))
            }
            .onEnded { _ in
                guard schiebt else { return }
                schiebt = false
                zieht(false)
            }
    }

    private var vergroessern: some Gesture {
        MagnifyGesture()
            .onChanged { wert in
                if !zoomt {
                    zoomt = true
                    letzteVergroesserung = 1
                }
                let faktor = wert.magnification / letzteVergroesserung
                letzteVergroesserung = wert.magnification
                zoomen(massstab.gezoomt(Double(faktor)))
            }
            .onEnded { _ in
                zoomt = false
                letzteVergroesserung = 1
            }
    }
}

extension View {
    /// Auftrag FP2: schieben und vergrößern wie in der Schnitt-Timeline (`ZeitLeistenGesten`).
    func zeitLeistenGesten(massstab: SchnittMassstab, zeigerMs: Int, gesperrt: Bool = false, zieht: @escaping (Bool) -> Void = { _ in },
                           springen: @escaping (Int) -> Void, zoomen: @escaping (SchnittMassstab) -> Void) -> some View {
        modifier(ZeitLeistenGesten(massstab: massstab, zeigerMs: zeigerMs, gesperrt: gesperrt, zieht: zieht,
                                   springen: springen, zoomen: zoomen))
    }
}

/// Die Vorschaubilder eines Films auf der Achse, nur die sichtbaren (Stellen und Abstand aus dem Kern: `Film.bildStellen`,
/// `SchnittMassstab.bildAbstandMs`).
struct ZeitLeistenBilder: View {
    let film: Film
    let bilder: FilmBilder?
    let achse: ZeitAchse
    let bereich: ClosedRange<Int>
    let hoehe: CGFloat
    /// So breit ist ein Vorschaubild etwa.
    var bildBreite: CGFloat = 36
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let abstand = achse.massstab.bildAbstandMs(bildBreite: Double(bildBreite))
        let stellen = film.bildStellen(abstandMs: abstand)
            .filter { $0.filmMs + $0.dauerMs >= bereich.lowerBound && $0.filmMs <= bereich.upperBound }
        return ForEach(stellen) { s in
            FilmBildKachel(bild: s.bild, bilder: bilder, kante: hoehe * displayScale)
                .frame(width: max(achse.w(s.dauerMs), 1), height: hoehe)
                .clipped()
                .offset(x: achse.x(s.filmMs))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Links und rechts läuft die Timeline weich aus (als Maske).
struct ZeitLeistenKanten: View {
    var weich: CGFloat = 28

    var body: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: weich)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: weich)
        }
    }
}

/// Der Zeiger: fest in der Mitte; mit VoiceOver eine Sekunde vor oder zurück.
struct ZeitLeistenZeiger: View {
    let zeigerMs: Int
    let breite: CGFloat
    let hoehe: CGFloat
    var farbe: Color = Farbe.akzent.wert
    let kennung: String
    let springen: (Int) -> Void

    static let strich: CGFloat = 2

    var body: some View {
        Rectangle()
            .fill(farbe)
            .frame(width: Self.strich, height: hoehe)
            .offset(x: breite / 2 - Self.strich / 2)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(SchnittText.zeiger)
            .accessibilityValue(DauerText.uhr(ms: zeigerMs))
            .accessibilityAdjustableAction { richtung in
                let schritt = richtung == .increment ? SchnittText.zeigerSchrittMs : -SchnittText.zeigerSchrittMs
                springen(zeigerMs + schritt)
            }
            .accessibilityIdentifier(kennung)
    }
}
