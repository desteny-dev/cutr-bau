import DrehKern
import SwiftUI

// Auftrag SN: die gesprochenen Wörter unter dem Streifen. Was gesprochen wird, welches Wort herausfällt und wo die Zeilen umbrechen, sagt
// der Kern (`SchnittRede`, `WortUmbruch`); hier wird nur gemessen, wie breit ein Wort ist.

/// Die Maße der großen Wörter (Kante ziehen, „Stelle raus“).
@MainActor
enum SchnittWortMass {
    static let rand = 16.0
    static let oben = 12.0
    static let unten = 4.0

    static func groesse(_ faktor: Double) -> Double { 25 * faktor }

    static func umbruch(_ woerter: [SchnittWort], breite: Double, faktor: Double) -> WortUmbruch {
        let g = groesse(faktor)
        return WortUmbruch(breiten: woerter.map { TimelineSchrift.breite($0.text, g, .bold) }, leer: TimelineSchrift.breite(" ", g, .bold),
                           platz: max(1, breite - 2 * rand), zeile: 34 * faktor)
    }

    /// So hoch ist der Platz für alle Zeilen.
    static func hoehe(_ u: WortUmbruch) -> Double { oben + u.hoehe + unten }
}

/// Wie ein Wort dasteht.
enum SchnittWortArt: Equatable {
    case bleibt
    /// Nicht (mehr) im Film: grau durchgestrichen.
    case weg
    /// Fällt mit „raus“ heraus: rot durchgestrichen.
    case raus

    var farbe: Color {
        switch self {
        case .bleibt: return Farbe.text.wert
        case .weg: return Farbe.nebentext.wert
        case .raus: return Farbe.rot.wert
        }
    }
}

/// Die Wörter in ihren Zeilen; zu sehen sind nur ganze Zeilen ab `ersteZeile`.
private struct SchnittWortfeld: View {
    let woerter: [SchnittWort]
    let arten: [SchnittWortArt]
    let umbruch: WortUmbruch
    let ersteZeile: Int
    let platz: BildRechteck
    let faktor: Double

    var body: some View {
        let passen = max(1, Int(((platz.hoehe - SchnittWortMass.oben) / umbruch.zeilenHoehe).rounded(.down)))
        ZStack(alignment: .topLeading) {
            ForEach(woerter.indices, id: \.self) { i in
                if umbruch.plaetze.indices.contains(i), arten.indices.contains(i),
                   umbruch.zeilen[i] >= ersteZeile, umbruch.zeilen[i] < ersteZeile + passen {
                    wort(i)
                }
            }
        }
        .frame(width: CGFloat(platz.breite), height: CGFloat(platz.hoehe), alignment: .topLeading)
        .contentShape(Rectangle())
    }

    private func wort(_ i: Int) -> some View {
        let p = umbruch.plaetze[i]
        let art = arten[i]
        // Der Strich läuft durch bis zum nächsten Wort, wenn es dieselbe Farbe hat.
        let weiter = i + 1 < min(woerter.count, umbruch.plaetze.count) && umbruch.zeilen[i + 1] == umbruch.zeilen[i] && arten[i + 1] == art
        let strich = weiter ? umbruch.plaetze[i + 1].x - p.x : p.breite
        return ZStack(alignment: .leading) {
            Text(woerter[i].text)
                .font(Schrift.dreh(SchnittWortMass.groesse(faktor), .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(width: CGFloat(p.breite) + 1, alignment: .leading)
            if art != .bleibt {
                Rectangle()
                    .frame(width: CGFloat(strich), height: CGFloat(2.4 * faktor))
                    .offset(y: CGFloat(2 * faktor))
            }
        }
        .foregroundStyle(art.farbe)
        .frame(height: CGFloat(p.hoehe), alignment: .leading)
        .offset(x: CGFloat(SchnittWortMass.rand + p.x), y: CGFloat(SchnittWortMass.oben + p.y - Double(ersteZeile) * umbruch.zeilenHoehe))
    }
}

/// Beim Ziehen einer Kante: die Wörter des Stücks; was herausfällt, ist grau durchgestrichen.
struct SchnittKantenWoerter: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    let umbruch: WortUmbruch
    let platz: BildRechteck
    let faktor: Double

    var body: some View {
        if let z = arbeit.zug {
            let woerter = arbeit.woerter
            let arten: [SchnittWortArt] = woerter.map {
                ansicht.faelltRaus($0, teil: z.teil, seite: z.seite, umMs: z.umMs) ? .weg : .bleibt
            }
            let rand = z.seite == .anfang ? arten.firstIndex(of: .bleibt) : arten.lastIndex(of: .bleibt)
            SchnittWortfeld(woerter: woerter, arten: arten, umbruch: umbruch,
                            ersteZeile: umbruch.ersteZeile(um: rand, platz: platz.hoehe - SchnittWortMass.oben),
                            platz: platz, faktor: faktor)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(zip(woerter, arten).filter { $0.1 == .bleibt }.map { $0.0.text }.joined(separator: " "))
                .accessibilityIdentifier(Bedienkennung.schneiden("woerter"))
        }
    }
}

/// „Stelle raus“: Was herausfällt, ist rot. Über Wörter wischen wählt sie, ein Tipp auf ein schon herausgenommenes holt es zurück.
struct SchnittRausWoerter: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    let umbruch: WortUmbruch
    let platz: BildRechteck
    let faktor: Double

    @State private var start: Int?
    /// Beim Wischen rollt nichts unter dem Finger weg.
    @State private var feste: Int?
    @State private var gewischt = false
    @GestureState private var haelt = false

    /// Ab hier ist es ein Wischen, kein Tipp.
    private static let wischenAb: CGFloat = 6

    var body: some View {
        if let r = arbeit.raus {
            let woerter = arbeit.woerter
            let arten: [SchnittWortArt] = woerter.map { w in
                guard w.imFilm else { return .weg }
                let mitte = (w.filmVonMs + w.filmBisMs) / 2
                return mitte >= r.vonMs && mitte < r.bisMs ? .raus : .bleibt
            }
            let erste = feste ?? umbruch.ersteZeile(um: arten.firstIndex(of: .raus), platz: platz.hoehe - SchnittWortMass.oben)
            SchnittWortfeld(woerter: woerter, arten: arten, umbruch: umbruch, ersteZeile: erste, platz: platz, faktor: faktor)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($haelt) { _, stand, _ in stand = true }
                        .onChanged { finger in
                            if start == nil {
                                feste = erste
                                start = treffer(finger.startLocation, erste)
                            }
                            if hypot(finger.translation.width, finger.translation.height) > Self.wischenAb { gewischt = true }
                            guard gewischt, let start, let bis = treffer(finger.location, erste) else { return }
                            arbeit.rausWoerter(von: start, bis: bis)
                        }
                        .onEnded { _ in
                            guard !gewischt, let start, woerter.indices.contains(start) else { return }
                            tipp(start, woerter[start])
                        })
                .onChange(of: haelt) { _, jetzt in
                    guard !jetzt else { return }
                    start = nil
                    feste = nil
                    gewischt = false
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(woerter.map { $0.text }.joined(separator: " "))
                .accessibilityValue(SchnittText.rausSpanne(vonMs: r.vonMs, bisMs: r.bisMs))
                .accessibilityIdentifier(Bedienkennung.schneiden("woerter"))
        }
    }

    private func treffer(_ ort: CGPoint, _ erste: Int) -> Int? {
        umbruch.treffer(x: Double(ort.x) - SchnittWortMass.rand,
                        y: Double(ort.y) - SchnittWortMass.oben + Double(erste) * umbruch.zeilenHoehe)
    }

    private func tipp(_ i: Int, _ wort: SchnittWort) {
        Haptik.gib(.auswahl)
        if !wort.imFilm, let stelle = ansicht.stelle(zu: wort) {
            arbeit.zurueckholen(stelle)
        } else {
            arbeit.rausWoerter(von: i, bis: i)
        }
    }
}

/// Der gesprochene Text des ganzen Films: Der Satz am Zeiger ist groß und weiß und rollt mit; ein Tipp auf einen Satz springt dorthin.
struct SchnittMitlaufText: View {
    let arbeit: SchnittArbeit
    let faktor: Double
    let hoehe: Double

    @State private var jetzt: Int?
    /// Der Finger rollt gerade selbst.
    @State private var vonHand = false

    /// Hier im Feld steht der Satz am Zeiger.
    private static let anker = UnitPoint(x: 0.5, y: 0.25)

    var body: some View {
        ScrollViewReader { leser in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(arbeit.rede.saetze) { satz in
                        zeile(satz, gross: satz.id == jetzt)
                            .id(satz.id)
                    }
                }
                .padding(.top, Abstand.klein)
                .padding(.bottom, CGFloat(hoehe / 2))
                .padding(.horizontal, Abstand.rand)
            }
            .scrollIndicators(.hidden)
            .onScrollPhaseChange { _, neu in
                vonHand = neu == .interacting || neu == .decelerating
                if neu == .interacting { BildZaehler.beginnt("Schnitt-Text") } else if neu == .idle { BildZaehler.endet() }
            }
            .background {
                SchnittSatzFolger(arbeit: arbeit) { neu in
                    guard neu != jetzt else { return }
                    let erstes = jetzt == nil
                    jetzt = neu
                    guard let neu, !vonHand else { return }
                    if erstes {
                        leser.scrollTo(neu, anchor: Self.anker)
                    } else {
                        Bewegung.mit(.wechsel) { leser.scrollTo(neu, anchor: Self.anker) }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.schneiden("text"))
    }

    private func zeile(_ satz: SchnittSatz, gross: Bool) -> some View {
        Taste(haptik: .leicht, stil: .zeile, aktion: { arbeit.springen(zuMs: satz.filmVonMs) }) {
            Text(satz.text)
                .font(Schrift.dreh((gross ? 25 : 17) * faktor, gross ? .bold : .regular))
                .foregroundStyle(gross ? Farbe.text.wert : Farbe.nebentext.wert)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, Abstand.klein)
                .frame(maxWidth: .infinity, minHeight: Mass.tippMin, alignment: .leading)
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(gross ? .isSelected : [])
    }
}

/// Liest als Einziger den Zeiger; der Text zeichnet sich nur neu, wenn ein anderer Satz dran ist.
private struct SchnittSatzFolger: View {
    let arbeit: SchnittArbeit
    let neu: (Int?) -> Void

    var body: some View {
        Color.clear
            .onChange(of: arbeit.rede.satz(beiMs: arbeit.zeigerMs), initial: true) { _, satz in neu(satz) }
            .accessibilityHidden(true)
    }
}
