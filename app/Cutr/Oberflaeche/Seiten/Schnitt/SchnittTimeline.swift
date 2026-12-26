import SwiftUI
import UIKit
import DrehKern

// Auftrag SN: der Film-Streifen des Schnitts und der schmale Balken darüber. Er bewegt sich wie die Timeline des Drehs: `TimelineLauf`
// hält Ausschnitt und Zeiger, `TimelineFlaeche` liest die Finger, gezeichnet wird auf festen Ebenen (`SchnittBrett`, `TimelineBrett`).
// Nur die kleinen Ansichten hier lesen, was sich beim Ziehen und Abspielen ändert; die Seite darum herum zeichnet dabei nichts neu.

/// Was die Finger gerade tun; ändert nichts, was gezeichnet wird.
@MainActor
final class SchnittHand {
    enum Griff: Equatable {
        case zeiger
        case kante(RandSeite)
        case raus(RandSeite)
    }

    var griff: Griff?
    var fingerX = 0.0
    /// Vom Finger bis zum Griff: So springt er beim Anfassen nicht.
    var versatz = 0.0
    /// Wo die Kante stand, als der Finger sie nahm (ms im Film).
    var kanteMs = 0
    /// Der Maßstab, bevor die Ansicht für eine Kante oder „Stelle raus“ nah heranging.
    var vorKante: Double?
    var vorRaus: Double?
    var gemeldet = 0.0
    fileprivate var gesehen: SchnittEingang?
    var mitlauf = TimelineMitlauf()
}

/// Wonach sich der Ausschnitt richtet.
private struct SchnittEingang: Equatable {
    var gesamtMs: Int
    var zeigerMs: Int
    var breite: Double
    var stueck: Kennung?
    var rausOffen: Bool
    var kanteOffen: Bool
    var ruck: FilmRuck
}

struct SchnittTimeline: View {
    let arbeit: SchnittArbeit
    let inhalt: SchnittInhalt
    let lauf: TimelineLauf
    let lage: TimelineLage
    /// Womit der Streifen aufgeht (Film-Zeit); nil = der ganze Film.
    var fenster: Range<Int>?

    @State private var hand = SchnittHand()
    @Environment(\.ohneBewegung) private var ohneBewegung

    var body: some View {
        let start = Self.start(lage, gesamtMs: inhalt.ansicht.dauerMs, gewaehlt: arbeit.auswahl.stueck != nil, fenster: fenster)
        ZStack(alignment: .topLeading) {
            SchnittStreifenEbene(arbeit: arbeit, inhalt: inhalt, lauf: lauf, lage: lage, start: start)
                .mask(TimelineKanten())
            SchnittVornEbene(arbeit: arbeit, lauf: lauf, lage: lage, start: start)
            SchnittVorlesen(arbeit: arbeit, inhalt: inhalt, lauf: lauf, lage: lage, start: start)
            TimelineFlaeche(lauf: lauf, bedienung: bedienung)
                .accessibilityHidden(true)
            SchnittFolger(arbeit: arbeit, lauf: lauf, hand: hand, lage: lage, start: start, gesamtMs: inhalt.ansicht.dauerMs,
                          sofort: sofort)
        }
        .frame(width: CGFloat(lage.breite), height: CGFloat(lage.hoehe), alignment: .topLeading)
        .clipped()
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .contain)
        .onAppear { lauf.name = "Schnitt" }
        .onDisappear { lauf.verlassen() }
    }

    private var sofort: Bool { ohneBewegung || Bewegung.reduziert }

    static func start(_ lage: TimelineLage, gesamtMs: Int, gewaehlt: Bool, fenster: Range<Int>?) -> TimelineAusschnitt {
        let ganz = lage.ganzerFilm(gesamtMs: gesamtMs)
        guard let fenster, !fenster.isEmpty else { return gewaehlt ? ganz.mitRand(TimelineLage.streifenLuft) : ganz }
        return ganz.haltend(ms: Double(fenster.lowerBound), beiX: 0, punkte: lage.breite / Double(fenster.count) * 1000)
    }

    // MARK: Finger

    private var bedienung: TimelineBedienung {
        TimelineBedienung(
            fasstAn: { griffUnter($0) != nil },
            griff: { finger, ort in ziehen(finger, ort) },
            tipp: { tippen($0) },
            haelt: { _ in false },
            halten: { _, _ in },
            // Wer selbst vergrößert, will diesen Maßstab behalten.
            vergroessert: { _ in hand.vorRaus = nil })
    }

    private func finger(_ gewaehlt: Kennung?) -> SchnittFinger {
        SchnittFinger(ansicht: inhalt.ansicht, lage: lage, ausschnitt: lauf.ausschnitt, gewaehlt: gewaehlt)
    }

    private func griffUnter(_ ort: CGPoint) -> SchnittHand.Griff? {
        guard lauf.bereit, !arbeit.kanteOffen, inhalt.ansicht.dauerMs > 0 else { return nil }
        let x = Double(ort.x)
        let y = Double(ort.y)
        if let r = arbeit.raus {
            if let seite = finger(nil).rausGriff(x: x, y: y, vonMs: r.vonMs, bisMs: r.bisMs) { return .raus(seite) }
        } else if let teil = arbeit.auswahl.stueck, let seite = finger(teil).kante(x: x, y: y) {
            return .kante(seite)
        }
        let zeigerX = lauf.ausschnitt.x(ms: lauf.zeigerMs)
        return lage.griff(x: x, y: y, zeigerX: zeigerX, spanneX: nil) == .zeiger ? .zeiger : nil
    }

    private func tippen(_ ort: CGPoint) {
        guard lauf.bereit, !arbeit.kanteOffen else { return }
        let x = Double(ort.x)
        let ms = min(max(Int(lauf.ausschnitt.ms(beiX: x).rounded()), 0), inhalt.ansicht.dauerMs)
        // „Stelle raus“ endet nur mit seinen zwei Knöpfen; ein Tipp daneben rückt nur den Zeiger.
        guard arbeit.raus == nil else { return arbeit.springen(zuMs: ms) }
        switch finger(arbeit.auswahl.stueck).tipp(x: x, y: Double(ort.y)) {
        case .waehlen(.stueck(let teil)):
            Haptik.gib(.auswahl)
            arbeit.waehle(stueck: teil, beiMs: ms)
        case .waehlen(.schnittstelle(let teil)):
            Haptik.gib(.auswahl)
            arbeit.waehle(.schnittstelle(teil))
        case .stelle(let stelle):
            Haptik.gib(.auswahl)
            arbeit.springen(zuMs: stelle)
        case .griff:
            break
        default:
            arbeit.waehle(nil)
        }
    }

    private func ziehen(_ finger: TimelineFinger, _ ort: CGPoint) {
        hand.fingerX = Double(ort.x)
        switch finger {
        case .beginnt:
            beginnt(ort)
        case .zieht:
            guard hand.griff != nil else { return }
            _ = nachziehen()
            lauf.amRand(fingerX: hand.fingerX) { nachziehen() }
        case .endet, .abgebrochen:
            endet(gilt: finger == .endet)
        }
    }

    private func beginnt(_ ort: CGPoint) {
        guard let griff = griffUnter(ort) else { return }
        let a = lauf.ausschnitt
        switch griff {
        case .zeiger:
            hand.versatz = a.x(ms: lauf.zeigerMs) - hand.fingerX
            arbeit.spieler.ziehenBeginnt()
            lauf.ziehenBeginnt("Zeiger", fingerX: hand.fingerX)
        case .raus(let seite):
            guard let r = arbeit.raus else { return }
            hand.versatz = a.x(ms: Double(seite == .anfang ? r.vonMs : r.bisMs)) - hand.fingerX
            lauf.ziehenBeginnt("Raus-Griff", fingerX: hand.fingerX)
        case .kante(let seite):
            guard let teil = arbeit.auswahl.stueck, let s = inhalt.ansicht.stueck(teil: teil) else { return }
            arbeit.kanteBeginnt(teil: teil, seite: seite)
            guard arbeit.kanteAktiv else { return }
            hand.kanteMs = seite == .anfang ? s.filmVonMs : s.filmBisMs
            hand.versatz = a.x(ms: Double(hand.kanteMs)) - hand.fingerX
            hand.vorKante = lauf.ziel.punkteJeSekunde
            lauf.ziehenBeginnt("Kante", fingerX: hand.fingerX)
            // Über einen ganzen langen Film ist ein Punkt eine halbe Sekunde: Zum Ziehen geht die Ansicht nah heran.
            lauf.heran(zu: a.mitLuft(TimelineLage.schnittLuft).heran(anMs: Double(hand.kanteMs)), sofort: sofort)
        }
        hand.griff = griff
        Haptik.gib(.leicht)
    }

    /// Der Griff folgt dem Finger; false = er steht an seiner Grenze.
    private func nachziehen() -> Bool {
        let a = lauf.ausschnitt
        let ms = a.ms(beiX: hand.fingerX + hand.versatz)
        guard ms.isFinite else { return false }
        let stelle = min(max(Int(ms.rounded()), 0), inhalt.ansicht.dauerMs)
        switch hand.griff {
        case .zeiger?:
            lauf.zeiger(stelle, gleitet: false, folgt: false)
            zeigerMelden(immer: false)
            return true
        case .raus(let seite)?:
            arbeit.rausGriff(anfang: seite == .anfang, ms: stelle)
            return true
        case .kante?:
            let bewegung = Int(ms.rounded()) - hand.kanteMs
            if arbeit.kanteZieht(bewegungMs: bewegung, punkteJeSekunde: a.punkteJeSekunde) { Haptik.gib(.auswahl) }
            return arbeit.kanteFolgt(bewegungMs: bewegung)
        case nil:
            return false
        }
    }

    private func endet(gilt: Bool) {
        guard let griff = hand.griff else { return }
        switch griff {
        case .zeiger:
            zeigerMelden(immer: true)
            arbeit.spieler.ziehenEndet()
        case .raus:
            arbeit.rausGriffEndet()
        case .kante:
            arbeit.kanteEndet(gilt: gilt)
        }
        hand.griff = nil
        lauf.ziehenEndet()
    }

    /// Nicht jede Bewegung wird ein Sprung des Spielers.
    private func zeigerMelden(immer: Bool) {
        let jetzt = TimelineLauf.uhr
        guard immer || jetzt - hand.gemeldet >= 100 else { return }
        hand.gemeldet = jetzt
        let ms = Int(lauf.zeigerMs.rounded())
        hand.gesehen?.zeigerMs = ms
        arbeit.springen(zuMs: ms)
    }
}

// MARK: - Ebenen

private struct SchnittStreifenEbene: View {
    let arbeit: SchnittArbeit
    let inhalt: SchnittInhalt
    let lauf: TimelineLauf
    let lage: TimelineLage
    let start: TimelineAusschnitt

    var body: some View {
        let a = lauf.bereit ? lauf.ausschnitt : start
        ZStack {
            SchnittBrett(inhalt: inhalt, kurven: arbeit.kurven, bilder: arbeit.bilder, lage: lage, ausschnitt: a,
                         auswahl: arbeit.auswahl, zug: arbeit.zug, raus: arbeit.raus)
            // Nur das Lineal: Der Streifen hat keine Reihen mit Namen.
            TimelineBrett(lage: lage, zeilen: [], ausschnitt: a, zeigerMs: lauf.bereit ? lauf.zeigerMs : Double(arbeit.zeigerMs),
                          spanne: nil, zehntel: arbeit.kanteAktiv)
        }
    }
}

private struct SchnittVornEbene: View {
    let arbeit: SchnittArbeit
    let lauf: TimelineLauf
    let lage: TimelineLage
    let start: TimelineAusschnitt

    var body: some View {
        TimelineVornBrett(lage: lage, ausschnitt: lauf.bereit ? lauf.ausschnitt : start,
                          zeigerMs: lauf.bereit ? lauf.zeigerMs : Double(arbeit.zeigerMs), spanne: nil, mitGriffen: false,
                          zehntel: arbeit.kanteAktiv)
    }
}

/// Rückt den Ausschnitt nach, wenn sich am Film oder an der Wahl etwas geändert hat, so wenig wie nötig. Liegt ein Finger auf, wartet
/// das bis danach.
private struct SchnittFolger: View {
    let arbeit: SchnittArbeit
    let lauf: TimelineLauf
    let hand: SchnittHand
    let lage: TimelineLage
    let start: TimelineAusschnitt
    let gesamtMs: Int
    let sofort: Bool

    var body: some View {
        let eingang = SchnittEingang(
            gesamtMs: gesamtMs, zeigerMs: arbeit.zeigerMs, breite: lage.breite, stueck: arbeit.auswahl.stueck,
            rausOffen: arbeit.werkzeug == .raus, kanteOffen: arbeit.kanteOffen, ruck: arbeit.ruck)
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: eingang, initial: true) { _, neu in abgleichen(neu) }
            .onChange(of: lauf.bewegt) { _, bewegt in
                if bewegt {
                    hand.mitlauf.beruehrungBeginnt()
                } else {
                    hand.mitlauf.beruehrungEndet(jetztMs: Int(TimelineLauf.uhr))
                    abgleichen(eingang)
                }
            }
    }

    private func abgleichen(_ neu: SchnittEingang) {
        guard lage.breite > 0 else { return }
        guard lauf.bereit, let alt = hand.gesehen, alt.gesamtMs > 0 else {
            lauf.setze(start)
            lauf.zeiger(neu.zeigerMs, gleitet: false, folgt: false)
            hand.gesehen = neu
            return
        }
        if lauf.bewegt {
            if hand.griff != .zeiger { lauf.zeiger(neu.zeigerMs, gleitet: hand.griff == nil && !sofort, folgt: false) }
            return
        }
        // Losgelassen, aber der neue Film ist noch nicht da: Alles bleibt stehen, wie der Finger es verlassen hat.
        if neu.kanteOffen {
            lauf.zeiger(neu.zeigerMs, gleitet: false, folgt: false)
            return
        }
        hand.gesehen = neu

        let schritt = neu.zeigerMs - alt.zeigerMs
        let laeuft = arbeit.spieler.laeuft && schritt > 0 && schritt <= ZeigerGleiten.schrittHoechstensMs
        let folgt = hand.mitlauf.folgt(jetztMs: Int(TimelineLauf.uhr), aufnahmeLaeuft: laeuft)
        lauf.zeiger(neu.zeigerMs, gleitet: laeuft && !sofort, folgt: folgt && laeuft)

        var ziel = lauf.ziel
        if neu.gesamtMs != alt.gesamtMs || neu.breite != alt.breite || neu.ruck != alt.ruck {
            var passend = ziel.angepasst(gesamtMs: neu.gesamtMs, breitePt: neu.breite)
            if neu.ruck != alt.ruck {
                passend = passend.gescrollt(um: Double(neu.ruck.ms) / 1000 * passend.punkteJeSekunde)
            }
            if neu.ruck != alt.ruck {
                lauf.rueckt(zu: passend)
            } else if neu.breite != alt.breite || passend.punkteJeSekunde == ziel.punkteJeSekunde {
                lauf.setze(passend)
            }
            ziel = passend
        }
        let zeiger = Double(neu.zeigerMs)
        if let vorher = hand.vorKante {
            hand.vorKante = nil
            ziel = ziel.haltend(ms: zeiger, beiX: ziel.x(ms: zeiger), punkte: vorher)
        }
        ziel = ziel.mitRand(neu.stueck == nil ? TimelineLage.streifenRand : TimelineLage.streifenLuft)
        if neu.rausOffen, !alt.rausOffen, let r = arbeit.raus {
            // Über einen langen Film lägen die zwei Griffe aufeinander.
            hand.vorRaus = ziel.punkteJeSekunde
            ziel = ziel.heran(anMs: Double(r.vonMs + r.bisMs) / 2).mitRand(TimelineLage.streifenLuft)
                .gerueckt(zuVonMs: r.vonMs, bisMs: r.bisMs, luftPt: TimelineLage.tippBreite)
        } else if !neu.rausOffen, let vorher = hand.vorRaus {
            hand.vorRaus = nil
            ziel = ziel.haltend(ms: zeiger, beiX: ziel.x(ms: zeiger), punkte: vorher)
        } else if !laeuft, schritt != 0 {
            ziel = ziel.gerueckt(zuVonMs: neu.zeigerMs, bisMs: neu.zeigerMs, luftPt: TimelineLage.weich)
        }
        // Läuft die Ansicht mit dem Zeiger mit, rückt sie schon selbst.
        if !laeuft || ziel.punkteJeSekunde != lauf.ziel.punkteJeSekunde || neu.stueck != alt.stueck {
            lauf.fahre(zu: ziel, sofort: sofort)
        }
    }
}

// MARK: - Der ganze Film als schmaler Balken

/// Der ganze Film in Kapitelfarben; der weiße Rahmen zeigt, was der Streifen gerade zeigt, und lässt sich ziehen.
struct SchnittUebersichtLeiste: View {
    let abschnitte: [SchnittAbschnittLage]
    let gesamtMs: Int
    let lauf: TimelineLauf
    /// Der Balken und die größere Fläche, die der Finger trifft.
    let balken: BildRechteck
    let tipp: BildRechteck

    @State private var start: TimelineAusschnitt?
    @GestureState private var haelt = false

    var body: some View {
        let u = SchnittUebersicht(breite: balken.breite, gesamtMs: gesamtMs)
        ZStack(alignment: .topLeading) {
            ForEach(Array(abschnitte.enumerated()), id: \.offset) { stelle in
                let r = u.kapitel(stelle.element)
                Capsule()
                    .fill(KapitelFarbe.wert(stelle.element.farbe).opacity(Mass.timelineAnteil(.kapitel)))
                    .frame(width: CGFloat(r.breite), height: CGFloat(r.hoehe))
                    .offset(x: CGFloat(balken.x - tipp.x + r.x), y: CGFloat(balken.y - tipp.y))
            }
            SchnittUebersichtRahmen(uebersicht: u, lauf: lauf)
                .offset(x: CGFloat(balken.x - tipp.x), y: CGFloat(balken.y - tipp.y))
        }
        .frame(width: CGFloat(tipp.breite), height: CGFloat(tipp.hoehe), alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(ziehen(u))
        .onChange(of: haelt) { _, jetzt in
            // Auch wenn das iPhone die Geste abbricht.
            if !jetzt { loslassen() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SchnittText.uebersicht)
        .accessibilityHint(SchnittText.uebersichtHinweis)
        .accessibilityAdjustableAction { richtung in
            let um = lauf.ziel.breitePt * (richtung == .increment ? 0.8 : -0.8)
            lauf.fahre(zu: lauf.ziel.gescrollt(um: um), sofort: Bewegung.reduziert)
        }
        .accessibilityIdentifier(Bedienkennung.schneiden("uebersicht"))
        .position(x: CGFloat(tipp.x + tipp.breite / 2), y: CGFloat(tipp.y + tipp.hoehe / 2))
    }

    private func ziehen(_ u: SchnittUebersicht) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($haelt) { _, haelt, _ in haelt = true }
            .onChanged { wert in
                guard lauf.bereit else { return }
                if start == nil {
                    let x = Double(wert.startLocation.x) - (balken.x - tipp.x)
                    start = u.trifftRahmen(lauf.ausschnitt, x: x) ? lauf.ausschnitt : u.zu(lauf.ausschnitt, x: x)
                    lauf.ziehenBeginnt("Übersicht", fingerX: x)
                }
                guard let start else { return }
                lauf.heran(zu: u.gezogen(start, um: Double(wert.translation.width)), sofort: true)
            }
            .onEnded { _ in loslassen() }
    }

    private func loslassen() {
        guard start != nil else { return }
        start = nil
        lauf.ziehenEndet()
    }
}

/// Nur der Rahmen liest den Ausschnitt.
private struct SchnittUebersichtRahmen: View {
    let uebersicht: SchnittUebersicht
    let lauf: TimelineLauf

    var body: some View {
        if lauf.bereit {
            let r = uebersicht.rahmen(lauf.ausschnitt)
            Rundung.rund(6)
                .strokeBorder(Farbe.akzent.wert, lineWidth: 2)
                .frame(width: CGFloat(r.breite), height: CGFloat(r.hoehe))
                .offset(x: CGFloat(r.x), y: CGFloat(r.y))
        }
    }
}

// MARK: - Vorlesen

/// Für VoiceOver (und den Rundgang): Zeiger, Stücke, Übergänge und Griffe als eigene Elemente. Sie folgen der Ansicht, sobald sie steht,
/// nicht jedem Bild der Bewegung.
private struct SchnittVorlesen: View {
    let arbeit: SchnittArbeit
    let inhalt: SchnittInhalt
    let lauf: TimelineLauf
    let lage: TimelineLage
    let start: TimelineAusschnitt

    var body: some View {
        let a = lauf.bereit ? lauf.stand : start
        let gewaehlt = arbeit.werkzeug == .raus ? nil : arbeit.auswahl.stueck
        let f = SchnittFinger(ansicht: inhalt.ansicht, lage: lage, ausschnitt: a, gewaehlt: gewaehlt)
        ZStack(alignment: .topLeading) {
            // Zuunterst: Ein Stück unter dem Zeiger bleibt antippbar.
            SchnittZeigerElement(arbeit: arbeit, lage: lage, ausschnitt: a)
            stuecke(f)
            naehte(f)
            if arbeit.werkzeug == .raus {
                SchnittRausElement(arbeit: arbeit, anfang: true, lage: lage, ausschnitt: a)
                SchnittRausElement(arbeit: arbeit, anfang: false, lage: lage, ausschnitt: a)
            } else if let gewaehlt {
                kante(teil: gewaehlt, seite: .anfang, f)
                kante(teil: gewaehlt, seite: .ende, f)
            }
        }
        .frame(width: CGFloat(lage.breite), alignment: .topLeading)
    }

    private func stuecke(_ f: SchnittFinger) -> some View {
        ForEach(Array(inhalt.stuecke.enumerated()), id: \.element.id) { stelle in
            if let r = f.vorleseFlaeche(stueck: stelle.offset) {
                let s = stelle.element
                SchnittElement(flaeche: r)
                    .accessibilityLabel(inhalt.ansicht.titel(teil: s.id))
                    .accessibilityValue(inhalt.ansicht.fehlt(teil: s.id) ? SchneidenInhalt.fehltWort : inhalt.ansicht.stueckZeile(teil: s.id))
                    .accessibilityAddTraits(merkmale(arbeit.auswahl == .stueck(s.id)))
                    .accessibilityAction { if arbeit.raus == nil { arbeit.waehle(stueck: s.id, beiMs: (s.vonMs + s.bisMs) / 2) } }
                    .accessibilityIdentifier(Bedienkennung.schneiden("stueck_" + String(stelle.offset)))
            }
        }
    }

    private func naehte(_ f: SchnittFinger) -> some View {
        ForEach(Array(inhalt.naehte.enumerated()), id: \.element.teilId) { stelle in
            if let r = f.flaeche(.naht(stelle.offset)) {
                let n = stelle.element
                SchnittElement(flaeche: r)
                    .accessibilityLabel(SchnittText.naht(n.art))
                    .accessibilityAddTraits(merkmale(arbeit.auswahl == .schnittstelle(n.teilId)))
                    .accessibilityAction { if arbeit.raus == nil { arbeit.waehle(.schnittstelle(n.teilId)) } }
                    .accessibilityIdentifier(Bedienkennung.schneiden("naht_" + String(stelle.offset)))
            }
        }
    }

    @ViewBuilder
    private func kante(teil: Kennung, seite: RandSeite, _ f: SchnittFinger) -> some View {
        if let r = f.flaeche(.griff(seite)) {
            SchnittElement(flaeche: r)
                .accessibilityLabel(seite == .anfang ? SchnittText.griffAnfang : SchnittText.griffEnde)
                .accessibilityAdjustableAction { richtung in
                    let schritt = richtung == .increment ? SchnittText.schrittMs : -SchnittText.schrittMs
                    arbeit.aendern { a, jetzt in a.kante(teil: teil, seite: seite, umMs: schritt, jetzt: jetzt) }
                }
                .accessibilityIdentifier(Bedienkennung.schneiden(seite == .anfang ? "kante_anfang" : "kante_ende"))
        }
    }

    private func merkmale(_ gewaehlt: Bool) -> AccessibilityTraits {
        gewaehlt ? [.isButton, .isSelected] : .isButton
    }
}

/// Eine unsichtbare Fläche, die vorgelesen wird.
private struct SchnittElement: View {
    let flaeche: BildRechteck

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .frame(width: CGFloat(flaeche.breite), height: CGFloat(flaeche.hoehe))
            .offset(x: CGFloat(flaeche.x), y: CGFloat(flaeche.y))
            .accessibilityElement()
    }
}

/// Der Zeiger liest die Zeit selbst: Beim Abspielen ändert sich nur er, nicht alle Elemente daneben.
private struct SchnittZeigerElement: View {
    let arbeit: SchnittArbeit
    let lage: TimelineLage
    let ausschnitt: TimelineAusschnitt

    var body: some View {
        let ms = arbeit.zeigerMs
        SchnittElement(flaeche: lage.zeigerFlaeche(x: min(max(ausschnitt.x(ms: Double(ms)), 0), lage.breite)))
            .accessibilityLabel(SchnittText.zeiger)
            .accessibilityValue(DauerText.uhr(ms: ms))
            .accessibilityAdjustableAction { richtung in
                let schritt = richtung == .increment ? SchnittText.zeigerSchrittMs : -SchnittText.zeigerSchrittMs
                arbeit.springen(zuMs: arbeit.zeigerMs + schritt)
            }
            .accessibilityIdentifier(Bedienkennung.schneiden("zeiger"))
    }
}

/// Ein Griff von „Stelle raus“; auch er liest seine Stelle selbst.
private struct SchnittRausElement: View {
    let arbeit: SchnittArbeit
    let anfang: Bool
    let lage: TimelineLage
    let ausschnitt: TimelineAusschnitt

    var body: some View {
        if let r = arbeit.raus {
            let ms = anfang ? r.vonMs : r.bisMs
            let band = lage.reihen[0]
            let mitte = ausschnitt.x(ms: Double(ms)) + (anfang ? -SchnittTreffer.griff : SchnittTreffer.griff) / 2
            SchnittElement(flaeche: BildRechteck(x: mitte - TimelineLage.tippBreite / 2, y: band.y, breite: TimelineLage.tippBreite,
                                                 hoehe: band.hoehe))
                .accessibilityLabel(anfang ? SchnittText.griffAnfang : SchnittText.griffEnde)
                .accessibilityValue(DauerText.uhr(ms: ms))
                .accessibilityAdjustableAction { richtung in
                    let schritt = richtung == .increment ? SchnittText.schrittMs : -SchnittText.schrittMs
                    arbeit.rausGriff(anfang: anfang, ms: ms + schritt)
                    arbeit.rausGriffEndet()
                }
                .accessibilityIdentifier(Bedienkennung.schneiden(anfang ? "raus_griff_anfang" : "raus_griff_ende"))
        }
    }
}
