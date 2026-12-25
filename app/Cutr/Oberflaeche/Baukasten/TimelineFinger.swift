import SwiftUI
import UIKit
import DrehKern

// Auftrag TL: die Bewegung der Timeline, gleich für Dreh und Schnitt. Drei Teile:
// 1. `TimelineLauf`: was gerade zu sehen ist (Kern `TimelineAusschnitt`) und wo der Zeiger steht. Der Zustand der Bewegung wohnt hier und
//    nicht in der Seite: Beim Schieben und Vergrößern zeichnet sich nur die Timeline neu; die Seite erfährt erst das Ergebnis.
// 2. `TimelineFlaeche`: die Finger. Ein durchsichtiges `UIScrollView` liegt über der Zeichnung und liefert nur Bewegung: Schwung, Federn
//    und Anhalten sind so genau die von iOS. Daneben hören eigene Erkenner auf zwei Finger, Griffe, Tipp und Gedrückthalten.
// 3. `TimelineTakt`: der Takt für alles, was ohne Finger gleitet (weiches Nachrücken, Mitlaufen, Weiterlaufen am Rand).
// Gerechnet wird im Kern.

// MARK: - Zustand

@MainActor
@Observable
final class TimelineLauf {
    /// Was ein Finger gerade tut. `laeuftAus`: losgelassen, der Schwung trägt noch.
    enum Geste: Equatable {
        case keine, schiebt, laeuftAus, vergroessert, zieht
    }

    /// Was zu sehen ist. Beim Federn an den Enden darf der Versatz kurz über die Grenzen hinaus.
    private(set) var ausschnitt = TimelineAusschnitt(gesamtMs: 0, breitePt: 0)
    /// Der Ausschnitt, bei dem die Bewegung zuletzt stand (für alles, was nicht jedes Bild mitlaufen muss: VoiceOver, Tests).
    private(set) var stand = TimelineAusschnitt(gesamtMs: 0, breitePt: 0)
    /// Wo der Zeiger steht (ms); er gleitet zwischen zwei Meldungen der Seite.
    private(set) var zeigerMs = 0.0
    /// Der erste Ausschnitt ist gesetzt.
    private(set) var bereit = false
    /// Ein Finger bewegt etwas oder der Schwung trägt noch. Solange rückt die Seite nichts zurecht.
    private(set) var bewegt = false

    /// Wie die Timeline im Protokoll heißt.
    @ObservationIgnored var name = "Timeline"
    /// Schnitt: Der Zeiger steht fest in der Mitte, der Film läuft unter ihm.
    @ObservationIgnored var mittig = false {
        didSet { if mittig != oldValue { gleiten = ZeigerGleiten(ms: Int(zeigerMs.rounded()), dauer: mittig ? 60 : ZeigerGleiten.dauerMs) } }
    }
    /// Ein Finger hat den Ausschnitt bewegt, auch am Bildschirmrand.
    @ObservationIgnored var beiBewegung: ((TimelineAusschnitt) -> Void)?
    /// Der Finger ist fertig, oder er hat ein weiches Nachrücken angehalten: Hier steht die Ansicht jetzt.
    @ObservationIgnored var beiEnde: (() -> Void)?
    @ObservationIgnored private(set) var geste = Geste.keine
    /// Die letzte `[bild]`-Zeile (für den App-Test).
    @ObservationIgnored private(set) var letzteMessung: String?
    @ObservationIgnored weak var flaeche: TimelineHuelle?

    @ObservationIgnored private let takt = TimelineTakt()
    @ObservationIgnored private var fahrt: (von: TimelineAusschnitt, ziel: TimelineAusschnitt, seit: Double)?
    @ObservationIgnored private var gleiten = ZeigerGleiten(ms: 0)
    @ObservationIgnored private var laeuftMit = false
    @ObservationIgnored private var ankerMs = 0.0
    @ObservationIgnored private var rand: (schub: Double, folge: () -> Bool)?
    @ObservationIgnored private var fingerStart = 0.0
    @ObservationIgnored private var letzterTakt = 0.0
    @ObservationIgnored private var standSeit = 0.0

    /// So lange dauert ein weiches Nachrücken (ms).
    private static let fahrtMs = 300.0
    /// Beim Mitlaufen holt die Ansicht je Bild diesen Anteil auf.
    private static let aufholen = 0.15

    /// Die Uhr aller Bewegungen (ms).
    static var uhr: Double { CACurrentMediaTime() * 1000 }

    /// Wo die Ansicht steht oder gerade hingleitet.
    var ziel: TimelineAusschnitt { fahrt?.ziel ?? ausschnitt }

    // MARK: Von der Seite

    /// Der Ausschnitt steht sofort so da.
    func setze(_ neu: TimelineAusschnitt) {
        fahrt = nil
        bereit = true
        uebernimm(neu)
        mitteGilt()
        stand = neu
    }

    /// Der Ausschnitt gleitet dorthin. Liegt ein Finger auf, bleibt alles, wie es ist.
    func fahre(zu neu: TimelineAusschnitt, sofort: Bool = false) {
        guard geste == .keine, neu != ziel else { return }
        if sofort || !bereit {
            setze(neu)
            return
        }
        fahrt = (ausschnitt, neu, Self.uhr)
        starte()
    }

    /// Der Zeiger soll dort stehen. `folgt`: Die Ansicht läuft mit ihm mit. `laeuftBis`: Bis dahin läuft er selbst mit der Uhr weiter;
    /// ein neuer `anlauf` („Nochmal“) beginnt auch im selben Satz wieder vorn. Bei „Bewegung reduzieren“ rückt er dabei jede Sekunde weiter.
    func zeiger(_ ms: Int, gleitet: Bool, folgt: Bool, laeuftBis: Int? = nil, anlauf: Int = 0) {
        laeuftMit = folgt
        gleiten.zu(ms, uhr: Self.uhr, gleitet: gleitet, laeuftBis: laeuftBis, anlauf: anlauf, stufig: Bewegung.reduziert)
        zeigerMs = gleiten.stelle(uhr: Self.uhr)
        if mittig {
            fahrt = nil
            unterDenZeiger()
        }
        if !gleiten.fertig(uhr: Self.uhr) || folgt { starte() }
    }

    // MARK: Schieben

    func schiebenBeginnt() {
        beginne(.schiebt, "Schieben \(name)")
    }

    /// `versatz` kommt vom `UIScrollView`, auch über die Enden hinaus (Federn).
    func geschoben(versatz: Double) {
        if geste == .keine { beginne(.laeuftAus, nil) }
        guard geste == .schiebt || geste == .laeuftAus, versatz.isFinite else { return }
        var neu = ausschnitt
        neu.versatzPt = versatz
        ausschnitt = neu
        mitteGilt()
        beiBewegung?(neu)
    }

    /// Der Finger ist weg, der Schwung trägt weiter.
    func auslaufBeginnt() {
        if geste == .schiebt { geste = .laeuftAus }
    }

    func schiebenEndet() {
        guard geste == .schiebt || geste == .laeuftAus else { return }
        ende()
    }

    // MARK: Vergrößern

    func vergroessernBeginnt(mitteX x: Double) {
        beginne(.vergroessert, "Vergrößern \(name)")
        ankerMs = ausschnitt.ms(beiX: x)
    }

    /// Ein Finger kam dazu oder ging: Ab jetzt hält die Stelle unter der neuen Mitte.
    func neuAnsetzen(mitteX x: Double) {
        ankerMs = ausschnitt.ms(beiX: x)
    }

    /// Um `faktor` größer als eben; die Stelle zwischen den Fingern bleibt unter ihnen, auch wenn sie wandern.
    func vergroessert(um faktor: Double, mitteX x: Double) {
        guard geste == .vergroessert, faktor > 0, faktor.isFinite else { return }
        uebernimm(ausschnitt.haltend(ms: ankerMs, beiX: x, punkte: ausschnitt.punkteJeSekunde * faktor))
        mitteGilt()
        beiBewegung?(ausschnitt)
    }

    func vergroessernEndet() {
        guard geste == .vergroessert else { return }
        ende()
    }

    // MARK: Ziehen (Strich, Zeiger, Stück)

    func ziehenBeginnt(_ was: String, fingerX x: Double) {
        fingerStart = x
        beginne(.zieht, "\(was) ziehen \(name)")
    }

    /// Steht der Finger im Streifen am Bildschirmrand, läuft die Timeline weiter (Kern `randSchub`); `folge` zieht dann nach und
    /// sagt, ob es weitergeht (false = der Griff steht an seiner Grenze, die Timeline bleibt stehen).
    func amRand(fingerX x: Double, folge: @escaping () -> Bool) {
        guard geste == .zieht else { return }
        let schub = SchnittAusschnitt.randSchub(fingerX: x, startX: fingerStart, breite: ausschnitt.breitePt,
                                                rand: TimelineLage.tippBreite)
        if schub == 0 {
            rand = nil
        } else {
            rand = (schub, folge)
            starte()
        }
    }

    func ziehenEndet() {
        guard geste == .zieht else { return }
        ende()
    }

    /// Ein Finger liegt auf: Ein weiches Nachrücken bleibt stehen, wo es gerade ist.
    func anhalten() {
        guard fahrt != nil else { return }
        fahrt = nil
        stand = ausschnitt
        beiEnde?()
    }

    /// Die Timeline ist nicht mehr zu sehen.
    func verlassen() {
        takt.halt()
        fahrt = nil
        rand = nil
        if geste != .keine { ende() }
    }

    // MARK: Innen

    private func beginne(_ neu: Geste, _ messung: String?) {
        fahrt = nil
        rand = nil
        laeuftMit = false
        geste = neu
        if !bewegt { bewegt = true }
        if let messung { BildZaehler.beginnt(messung) }
    }

    private func ende() {
        geste = .keine
        rand = nil
        letzteMessung = BildZaehler.endet() ?? letzteMessung
        stand = ausschnitt
        beiEnde?()
        bewegt = false
    }

    private func uebernimm(_ neu: TimelineAusschnitt) {
        guard neu != ausschnitt else { return }
        ausschnitt = neu
        flaeche?.uebernimm()
    }

    /// Der Zeiger steht dort, wo gerade die Mitte ist.
    private func mitteGilt() {
        guard mittig else { return }
        let ms = ausschnitt.mitteMs
        gleiten = ZeigerGleiten(ms: Int(ms.rounded()), dauer: gleiten.dauer)
        if zeigerMs != ms { zeigerMs = ms }
    }

    /// Der Film rückt so, dass der Zeiger in der Mitte steht.
    private func unterDenZeiger() {
        uebernimm(ausschnitt.haltend(ms: zeigerMs, beiX: ausschnitt.breitePt / 2, punkte: ausschnitt.punkteJeSekunde))
        if gleiten.fertig(uhr: Self.uhr) { stand = ausschnitt }
    }

    private func starte() {
        guard !takt.laeuft else { return }
        letzterTakt = Self.uhr
        takt.beginnt { [weak self] uhr in self?.bild(uhr: uhr) ?? false }
    }

    /// Ein Bild des Takts; false = es gleitet nichts mehr.
    private func bild(uhr: Double) -> Bool {
        let seit = min(max(uhr - letzterTakt, 0), 100)
        letzterTakt = uhr
        var weiter = false
        if let f = fahrt {
            let anteil = min(max((uhr - f.seit) / Self.fahrtMs, 0), 1)
            // Schnell los, sanft an.
            let weich = 1 - (1 - anteil) * (1 - anteil) * (1 - anteil)
            uebernimm(f.von.unterwegs(zu: f.ziel, anteil: weich))
            mitteGilt()
            if anteil < 1 {
                weiter = true
            } else {
                fahrt = nil
                stand = ausschnitt
            }
        }
        let gleitet = !gleiten.fertig(uhr: uhr)
        let stelle = gleiten.stelle(uhr: uhr)
        // Im Schnitt führt beim Schieben und Nachrücken die Mitte den Zeiger, beim Abspielen der Zeiger die Mitte.
        if !mittig || (geste == .keine && fahrt == nil) {
            // Weniger als ein Drittel Punkt sieht niemand: Dafür zeichnet sich bei einer langen Aufnahme nichts neu.
            let weg = abs(stelle - zeigerMs) * ausschnitt.punkteJeSekunde / 1000
            if stelle != zeigerMs, mittig || !gleitet || weg >= 1.0 / 3 { zeigerMs = stelle }
            if mittig { unterDenZeiger() }
        }
        weiter = weiter || gleitet
        if laeuftMit, geste == .keine, fahrt == nil {
            let ziel = ausschnitt.mitlaufend(zeigerMs: zeigerMs)
            if ziel != ausschnitt {
                let nah = abs(ziel.versatzPt - ausschnitt.versatzPt) < 2
                uebernimm(nah ? ziel : ausschnitt.unterwegs(zu: ziel, anteil: Self.aufholen))
                weiter = weiter || !nah
                if uhr - standSeit > 1000 || (nah && !gleitet) {
                    standSeit = uhr
                    stand = ausschnitt
                }
            }
        }
        if let r = rand, geste == .zieht {
            let vorher = ausschnitt
            uebernimm(vorher.gescrollt(um: r.schub * seit / 1000))
            if r.folge() {
                mitteGilt()
                beiBewegung?(ausschnitt)
            } else {
                uebernimm(vorher)
                _ = r.folge()
            }
            weiter = true
        }
        return weiter
    }
}

// MARK: - Takt

/// Ruft einen Block bei jedem Bild, bis er `false` sagt.
@MainActor
final class TimelineTakt: NSObject {
    private var takt: CADisplayLink?
    private var aktion: ((Double) -> Bool)?

    var laeuft: Bool { takt != nil }

    /// `aktion` bekommt die Uhr in ms (wie `CACurrentMediaTime`).
    func beginnt(_ aktion: @escaping (Double) -> Bool) {
        halt()
        self.aktion = aktion
        let neu = CADisplayLink(target: self, selector: #selector(bild(_:)))
        neu.add(to: .main, forMode: .common)
        takt = neu
    }

    func halt() {
        takt?.invalidate()
        takt = nil
        aktion = nil
    }

    @objc private func bild(_ takt: CADisplayLink) {
        if aktion?(takt.targetTimestamp * 1000) != true { halt() }
    }
}

// MARK: - Finger

enum TimelineFinger {
    case beginnt, zieht, endet, abgebrochen
}

/// Was die Timeline mit den Fingern macht, die nicht schieben. Orte in Punkten ab der linken oberen Ecke.
struct TimelineBedienung {
    /// Liegt hier etwas, das man anfasst (Griff, Zeiger)? Dann schiebt dieser Finger nicht.
    var fasstAn: (CGPoint) -> Bool = { _ in false }
    /// Der Griff wird gezogen; bei `beginnt` ist der Ort dort, wo der Finger aufsetzte.
    var griff: (TimelineFinger, CGPoint) -> Void = { _, _ in }
    var tipp: (CGPoint) -> Void = { _ in }
    /// Lässt sich hier etwas gedrückt halten und ziehen?
    var haelt: (CGPoint) -> Bool = { _ in false }
    var halten: (TimelineFinger, CGPoint) -> Void = { _, _ in }
    /// Zwei Finger sind fertig.
    var vergroessert: (TimelineAusschnitt) -> Void = { _ in }
}

/// Die durchsichtige Fläche über der Zeichnung.
struct TimelineFlaeche: UIViewRepresentable {
    let lauf: TimelineLauf
    let bedienung: TimelineBedienung

    func makeUIView(context: Context) -> TimelineHuelle {
        let huelle = TimelineHuelle(frame: .zero)
        huelle.lauf = lauf
        huelle.bedienung = bedienung
        lauf.flaeche = huelle
        return huelle
    }

    func updateUIView(_ huelle: TimelineHuelle, context: Context) {
        huelle.lauf = lauf
        huelle.bedienung = bedienung
        lauf.flaeche = huelle
    }

    static func dismantleUIView(_ huelle: TimelineHuelle, coordinator: ()) {
        huelle.lauf?.verlassen()
    }
}

/// Das `UIScrollView` darin. Solange ein Griff gehalten wird, schiebt es nicht.
final class TimelineRolle: UIScrollView {
    var gesperrt: () -> Bool = { false }

    override func gestureRecognizerShouldBegin(_ erkenner: UIGestureRecognizer) -> Bool {
        if erkenner === panGestureRecognizer, gesperrt() { return false }
        return super.gestureRecognizerShouldBegin(erkenner)
    }
}

final class TimelineHuelle: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    var lauf: TimelineLauf?
    var bedienung = TimelineBedienung()

    private let rolle = TimelineRolle(frame: .zero)
    private let griff = UILongPressGestureRecognizer()
    private let halten = UILongPressGestureRecognizer()
    private let zwei = UIPinchGestureRecognizer()
    private let tipp = UITapGestureRecognizer()

    /// Wir setzen die Rolle gerade selbst: keine Bewegung eines Fingers.
    private var eigen = false
    private var griffStart = CGPoint.zero
    private var griffZieht = false
    private var fingerZahl = 0
    /// Beim Aufsetzen: So viele andere Finger lagen schon auf, und die Timeline lief noch.
    private var andereFinger = 0
    private var hieltAn = false
    private var zuletztAusgelaufen = 0.0

    /// So lange hält man ein Stück, bevor es sich ziehen lässt.
    static let haltenSekunden = 0.35
    /// Ab so viel Weg (Punkte) zieht ein Griff; darunter war es ein Tipp.
    private static let griffWeg = 4.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        // Vorgelesen werden die Stücke darunter (eigene Elemente in SwiftUI).
        accessibilityElementsHidden = true

        rolle.backgroundColor = .clear
        rolle.contentInsetAdjustmentBehavior = .never
        rolle.showsHorizontalScrollIndicator = false
        rolle.showsVerticalScrollIndicator = false
        rolle.alwaysBounceHorizontal = true
        rolle.alwaysBounceVertical = false
        rolle.isDirectionalLockEnabled = true
        rolle.scrollsToTop = false
        rolle.delegate = self
        rolle.gesperrt = { [weak self] in self?.griffAktiv ?? false }
        addSubview(rolle)

        // Ein Griff gilt vom ersten Moment an; darum kommt ihm das Schieben nie zuvor.
        griff.minimumPressDuration = 0
        griff.allowableMovement = .greatestFiniteMagnitude
        griff.addTarget(self, action: #selector(greift(_:)))
        halten.minimumPressDuration = Self.haltenSekunden
        halten.addTarget(self, action: #selector(haelt(_:)))
        zwei.addTarget(self, action: #selector(vergroessert(_:)))
        tipp.addTarget(self, action: #selector(getippt(_:)))
        let alle: [UIGestureRecognizer] = [griff, halten, zwei, tipp]
        for erkenner in alle {
            erkenner.delegate = self
            erkenner.cancelsTouchesInView = false
            addGestureRecognizer(erkenner)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard rolle.frame != bounds else { return }
        eigen = true
        rolle.frame = bounds
        eigen = false
        uebernimm()
    }

    /// Der Ausschnitt kam nicht vom Schieben: Die Rolle steht danach an derselben Stelle.
    func uebernimm() {
        guard let a = lauf?.ausschnitt, bounds.width > 0 else { return }
        eigen = true
        defer { eigen = false }
        let laenge = bounds.width + CGFloat(max(0, a.maxVersatzPt - a.minVersatzPt))
        let groesse = CGSize(width: laenge, height: bounds.height)
        if rolle.contentSize != groesse { rolle.contentSize = groesse }
        let ort = CGFloat(a.versatzPt - a.minVersatzPt)
        if abs(rolle.contentOffset.x - ort) > 0.01 || rolle.contentOffset.y != 0 {
            rolle.contentOffset = CGPoint(x: ort, y: 0)
        }
    }

    // MARK: Schieben (UIScrollView)

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        guard lauf?.geste != .vergroessert else { return }
        lauf?.schiebenBeginnt()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !eigen, let lauf, rolle.isTracking || rolle.isDragging || rolle.isDecelerating else { return }
        if rolle.isDecelerating { zuletztAusgelaufen = CACurrentMediaTime() }
        lauf.geschoben(versatz: Double(rolle.contentOffset.x) + lauf.ausschnitt.minVersatzPt)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if decelerate {
            lauf?.auslaufBeginnt()
        } else {
            lauf?.schiebenEndet()
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        lauf?.schiebenEndet()
    }

    // MARK: Aufsetzen

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let ziel = super.hitTest(point, with: event)
        guard ziel != nil, let event, event.type == .touches else { return ziel }
        let liegen = (event.allTouches ?? []).filter { finger in
            guard finger.phase != .ended, finger.phase != .cancelled, let ort = finger.view else { return false }
            return ort.isDescendant(of: self)
        }
        andereFinger = liegen.count
        if liegen.isEmpty {
            hieltAn = rolle.isDecelerating || CACurrentMediaTime() - zuletztAusgelaufen < 0.1
        }
        return ziel
    }

    func gestureRecognizer(_ erkenner: UIGestureRecognizer, shouldReceive finger: UITouch) -> Bool {
        let ort = finger.location(in: self)
        lauf?.anhalten()
        // Der Finger hat den Schwung angehalten. Bleibt er liegen, meldet das `UIScrollView` kein Ende.
        if hieltAn, andereFinger == 0 { lauf?.schiebenEndet() }
        if erkenner === griff { return andereFinger == 0 && !hieltAn && bedienung.fasstAn(ort) }
        if erkenner === halten { return andereFinger == 0 && !hieltAn && bedienung.haelt(ort) }
        return true
    }

    private var griffAktiv: Bool { griff.state == .began || griff.state == .changed }

    override func gestureRecognizerShouldBegin(_ erkenner: UIGestureRecognizer) -> Bool {
        if erkenner === zwei {
            let gehalten = halten.state == .began || halten.state == .changed
            return !griffZieht && !gehalten
        }
        if erkenner === tipp { return !hieltAn }
        return super.gestureRecognizerShouldBegin(erkenner)
    }

    func gestureRecognizer(
        _ erkenner: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith anderer: UIGestureRecognizer
    ) -> Bool {
        // Zwei Finger dürfen dazukommen, während einer schon schiebt oder einen Griff nur berührt.
        let paar = [erkenner, anderer]
        return paar.contains(zwei) && (paar.contains(rolle.panGestureRecognizer) || paar.contains(griff))
    }

    // MARK: Erkenner

    @objc private func getippt(_ erkenner: UITapGestureRecognizer) {
        guard erkenner.state == .ended else { return }
        bedienung.tipp(erkenner.location(in: self))
    }

    @objc private func greift(_ erkenner: UILongPressGestureRecognizer) {
        let ort = erkenner.location(in: self)
        switch erkenner.state {
        case .began:
            griffStart = ort
            griffZieht = false
        case .changed:
            if !griffZieht {
                let weg = hypot(Double(ort.x - griffStart.x), Double(ort.y - griffStart.y))
                guard weg >= Self.griffWeg else { return }
                griffZieht = true
                bedienung.griff(.beginnt, griffStart)
            }
            bedienung.griff(.zieht, ort)
        case .ended:
            let zog = griffZieht
            griffZieht = false
            if zog { bedienung.griff(.endet, ort) } else { bedienung.tipp(ort) }
        case .cancelled, .failed:
            let zog = griffZieht
            griffZieht = false
            if zog { bedienung.griff(.abgebrochen, ort) }
        default:
            break
        }
    }

    @objc private func haelt(_ erkenner: UILongPressGestureRecognizer) {
        let ort = erkenner.location(in: self)
        switch erkenner.state {
        case .began: bedienung.halten(.beginnt, ort)
        case .changed: bedienung.halten(.zieht, ort)
        case .ended: bedienung.halten(.endet, ort)
        case .cancelled, .failed: bedienung.halten(.abgebrochen, ort)
        default: break
        }
    }

    @objc private func vergroessert(_ erkenner: UIPinchGestureRecognizer) {
        guard let lauf else { return }
        let x = Double(erkenner.location(in: self).x)
        switch erkenner.state {
        case .began:
            fingerZahl = erkenner.numberOfTouches
            lauf.vergroessernBeginnt(mitteX: x)
            // Ab hier führt dieser Erkenner beides: größer und schieben. Ein nur berührter Griff lässt los.
            rolle.panGestureRecognizer.isEnabled = false
            if griffAktiv {
                griff.isEnabled = false
                griff.isEnabled = true
            }
            erkenner.scale = 1
        case .changed:
            if erkenner.numberOfTouches != fingerZahl {
                fingerZahl = erkenner.numberOfTouches
                lauf.neuAnsetzen(mitteX: x)
            }
            lauf.vergroessert(um: fingerZahl < 2 ? 1 : Double(erkenner.scale), mitteX: x)
            erkenner.scale = 1
        case .ended, .cancelled, .failed:
            rolle.panGestureRecognizer.isEnabled = true
            guard lauf.geste == .vergroessert else { return }
            lauf.vergroessernEndet()
            bedienung.vergroessert(lauf.ausschnitt)
        default:
            break
        }
    }
}
