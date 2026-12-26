import SwiftUI
import UIKit
import DrehKern

// Auftrag DN (Nachtrag): die Timeline als Brett aus festen Ebenen. Früher zeichnete eine `Canvas` bei jedem Schritt einer Geste alles neu:
// jeden Namen setzen, messen, kürzen, jede Fläche füllen. Jetzt hat jedes Stück, jede Zeit am Lineal, jeder Strich seine eigene Ebene, und
// jede Schrift ist ein fertiges Bild. Beim Schieben und Vergrößern bekommen die Ebenen nur einen neuen Platz; gezeichnet wird, was zum
// ersten Mal ins Bild kommt. Wo was liegt, sagt weiter der Kern (`TimelineLage`), das Aussehen steht in `design/VORGABE.md`.

// MARK: - Schrift

/// Wie das iPhone gerade zeichnet: hell oder dunkel, Kontrast, Bildpunkte je Punkt.
struct TimelineLook: Hashable {
    var dunkel: Bool
    var kontrast: Bool
    var skala: CGFloat

    init(_ umgebung: EnvironmentValues) {
        dunkel = umgebung.colorScheme == .dark
        kontrast = umgebung.colorSchemeContrast == .increased
        skala = max(1, umgebung.displayScale)
    }

    func farbe(_ farbe: UIColor) -> UIColor {
        let merkmale = UITraitCollection { neu in
            neu.userInterfaceStyle = dunkel ? .dark : .light
            neu.accessibilityContrast = kontrast ? .high : .normal
        }
        return farbe.resolvedColor(with: merkmale)
    }

    /// Auf ganze Bildpunkte, damit Schrift und dünne Striche scharf bleiben.
    func pixel(_ wert: Double) -> CGFloat { (CGFloat(wert) * skala).rounded() / skala }
}

/// Ein Wort, wie es auf der Timeline steht.
struct TimelineWort: Hashable {
    var text: String
    var groesse: Double
    var gewicht: UIFont.Weight = .regular
    var farbe: Farbe
}

/// Der Vorrat an Breiten und fertigen Schriftbildern. Dasselbe Wort wird einmal gemessen und einmal gezeichnet.
@MainActor
enum TimelineSchrift {
    private struct Gemessen: Hashable {
        let text: String
        let groesse: Double
        let gewicht: UIFont.Weight
        /// „Fetter Text“ in den Einstellungen des iPhones.
        let fett: Bool
    }

    private struct Fertig: Hashable {
        let wort: TimelineWort
        let look: TimelineLook
        let fett: Bool
    }

    /// Mehr hebt der Vorrat nicht auf; danach beginnt er neu.
    private static let hoechstens = 600
    private static var breiten: [Gemessen: Double] = [:]
    private static var bilder: [Fertig: UIImage] = [:]
    /// So viele Schriftbilder wurden bisher gezeichnet (für den App-Test).
    private(set) static var gezeichnet = 0

    static func breite(_ text: String, _ groesse: Double, _ gewicht: UIFont.Weight = .regular) -> Double {
        let mass = Gemessen(text: text, groesse: groesse, gewicht: gewicht, fett: UIAccessibility.isBoldTextEnabled)
        if let bekannt = breiten[mass] { return bekannt }
        if breiten.count >= hoechstens { breiten.removeAll() }
        let neu = Double((text as NSString).size(withAttributes: [.font: Schrift.drehUI(groesse, gewicht)]).width)
        breiten[mass] = neu
        return neu
    }

    /// Die Zeit am Zeiger: „0:31“, beim Ziehen einer Kante „0:31,2“.
    static func uhr(_ ms: Double, zehntel: Bool) -> String {
        zehntel ? DauerText.uhrZehntel(ms: Int(ms.rounded())) : DauerText.uhr(ms: Int(ms.rounded()))
    }

    /// nil = nichts zu zeichnen.
    static func bild(_ wort: TimelineWort, _ look: TimelineLook) -> UIImage? {
        let fertig = Fertig(wort: wort, look: look, fett: UIAccessibility.isBoldTextEnabled)
        if let bekannt = bilder[fertig] { return bekannt }
        let merkmale: [NSAttributedString.Key: Any] = [
            .font: Schrift.drehUI(wort.groesse, wort.gewicht), .foregroundColor: look.farbe(wort.farbe.ui)
        ]
        let text = wort.text as NSString
        let platz = text.size(withAttributes: merkmale)
        guard platz.width > 0, platz.height > 0 else { return nil }
        let groesse = CGSize(width: (platz.width * look.skala).rounded(.up) / look.skala,
                             height: (platz.height * look.skala).rounded(.up) / look.skala)
        let format = UIGraphicsImageRendererFormat()
        format.scale = look.skala
        format.opaque = false
        let neu = UIGraphicsImageRenderer(size: groesse, format: format).image { _ in
            text.draw(at: .zero, withAttributes: merkmale)
        }
        if bilder.count >= hoechstens { bilder.removeAll() }
        bilder[fertig] = neu
        gezeichnet += 1
        return neu
    }
}

/// Eine Ebene mit einem fertigen Wort. Sie tauscht ihr Bild nur, wenn sich das Wort ändert.
@MainActor
final class TimelineWortEbene {
    let ebene = CALayer()
    private var wort: TimelineWort?

    init() {
        ebene.anchorPoint = .zero
        ebene.isHidden = true
    }

    func zeige(_ neu: TimelineWort?, _ look: TimelineLook) {
        guard neu != wort else { return }
        wort = neu
        let bild = neu.flatMap { TimelineSchrift.bild($0, look) }
        ebene.contents = bild?.cgImage
        ebene.contentsScale = look.skala
        ebene.bounds = CGRect(origin: .zero, size: bild?.size ?? .zero)
        ebene.isHidden = bild == nil
    }

    /// Die Schrift beginnt bei `x`, ihre Mitte liegt bei `mitteY`; `in` = die Ecke der Ebene, in der sie liegt.
    func lege(x: Double, mitteY: Double, in ecke: CGPoint = .zero, _ look: TimelineLook) {
        let y = mitteY - Double(ebene.bounds.height) / 2
        ebene.position = CGPoint(x: look.pixel(x) - ecke.x, y: look.pixel(y) - ecke.y)
    }
}

/// Ändert Ebenen, ohne dass sie von selbst dorthin gleiten.
@MainActor
func sofort(_ aendern: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    aendern()
    CATransaction.commit()
}

// MARK: - Lineal und Reihen

/// Das Lineal und die farbigen Reihen (ohne Plan nur das Lineal; dort zeigen die Kacheln die Stücke).
struct TimelineBrett: UIViewRepresentable {
    let lage: TimelineLage
    let zeilen: [[FilmReiheStueck]]
    let ausschnitt: TimelineAusschnitt
    let zeigerMs: Double
    let spanne: TimelineSpanne?
    /// Der Zeiger nennt auch die Zehntel (Schnitt, solange eine Kante gezogen wird).
    var zehntel = false

    func makeUIView(context: Context) -> TimelineBrettAnsicht { TimelineBrettAnsicht(frame: .zero) }

    func updateUIView(_ brett: TimelineBrettAnsicht, context: Context) {
        brett.zeige(self, TimelineLook(context.environment))
    }
}

final class TimelineBrettAnsicht: UIView {
    private struct Platz: Hashable {
        let zeile: Int
        let id: Kennung
    }

    /// Ein Stück: die Farbfläche, darin Name und Zeichen.
    @MainActor
    private final class StueckEbene {
        let flaeche = CALayer()
        let name = TimelineWortEbene()
        let zeichen = CAShapeLayer()
        var ton: Int?
        var art: TimelineZeichen?
        var runde = 0

        init() {
            flaeche.cornerCurve = .continuous
            zeichen.isHidden = true
            flaeche.addSublayer(name.ebene)
            flaeche.addSublayer(zeichen)
        }
    }

    /// Eine Zeit am Lineal mit ihrem Strich.
    @MainActor
    private final class ZeitEbene {
        let strich = CALayer()
        let zeit = TimelineWortEbene()
        var runde = 0
    }

    /// So oft bekam das Brett einen neuen Ausschnitt (für den App-Test).
    private(set) var gezeigt = 0
    /// So oft wurden die Stücke dabei neu gelegt (für den App-Test).
    private(set) var gelegt = 0

    /// Woran die Lage der Stücke hängt. Der Zeiger gehört nicht dazu.
    private struct Gelegt: Equatable {
        let lage: TimelineLage
        let ausschnitt: TimelineAusschnitt
        let spanne: TimelineSpanne?
        let zeilen: [[FilmReiheStueck]]
    }

    private var zuletztGelegt: Gelegt?
    private let reihen = CALayer()
    /// Drei Flächen: links der Spanne, die Spanne, rechts davon.
    private let schleier = CALayer()
    private let schleierTeile = [CALayer(), CALayer(), CALayer()]
    private var stuecke: [Platz: StueckEbene] = [:]
    private var zeiten: [Int: ZeitEbene] = [:]
    private var look: TimelineLook?
    private var runde = 0

    /// Weiter reicht keine Fläche über den Rand hinaus: Eine Stunde Film wäre sonst eine riesige Ebene. Die runden Ecken liegen draußen.
    private static let ueberstand = 2 * TimelineLage.stueckRadius + 6

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        layer.addSublayer(reihen)
        for (stelle, teil) in schleierTeile.enumerated() {
            teil.backgroundColor = UIColor.black.withAlphaComponent(stelle == 1 ? 1 : CGFloat(1 - Mass.timelineAussen)).cgColor
            schleier.addSublayer(teil)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func zeige(_ b: TimelineBrett, _ neuerLook: TimelineLook) {
        gezeigt += 1
        sofort {
            if look != neuerLook {
                look = neuerLook
                verwirf()
            }
            runde += 1
            // Auftrag UE: Bei der Aufnahme wandert meist nur der Zeiger, in jedem Bild ein Stück. Die Stücke bleiben dann liegen.
            let neu = Gelegt(lage: b.lage, ausschnitt: b.ausschnitt, spanne: b.spanne, zeilen: b.zeilen)
            if neu != zuletztGelegt {
                zuletztGelegt = neu
                gelegt += 1
                zeigeReihen(b, neuerLook)
            }
            zeigeLineal(b, neuerLook)
        }
    }

    /// Hell statt dunkel: Alle Ebenen entstehen neu.
    private func verwirf() {
        for s in stuecke.values { s.flaeche.removeFromSuperlayer() }
        for z in zeiten.values { entferne(z) }
        stuecke = [:]
        zeiten = [:]
        zuletztGelegt = nil
    }

    private func entferne(_ z: ZeitEbene) {
        z.strich.removeFromSuperlayer()
        z.zeit.ebene.removeFromSuperlayer()
    }

    // MARK: Reihen

    private func zeigeReihen(_ b: TimelineBrett, _ look: TimelineLook) {
        let lage = b.lage
        reihen.frame = CGRect(x: 0, y: 0, width: lage.breite, height: lage.hoehe)
        if lage.art != .ohnePlan {
            for s in lage.stuecke(b.zeilen, b.ausschnitt) {
                zeige(s, ebene(Platz(zeile: s.zeile, id: s.stueck.id), look), lage, look)
            }
        }
        for (platz, s) in stuecke where s.runde != runde {
            s.flaeche.removeFromSuperlayer()
            stuecke[platz] = nil
        }
        legeSchleier(b)
    }

    private func ebene(_ platz: Platz, _ look: TimelineLook) -> StueckEbene {
        if let bekannt = stuecke[platz] { return bekannt }
        let neu = StueckEbene()
        neu.zeichen.contentsScale = look.skala
        reihen.addSublayer(neu.flaeche)
        stuecke[platz] = neu
        return neu
    }

    private func zeige(_ s: TimelineStueckLage, _ e: StueckEbene, _ lage: TimelineLage, _ look: TimelineLook) {
        e.runde = runde
        let links = max(s.flaeche.x, -Self.ueberstand)
        let rechts = min(s.flaeche.x + s.flaeche.breite, lage.breite + Self.ueberstand)
        let r = CGRect(x: links, y: s.flaeche.y, width: rechts - links, height: s.flaeche.hoehe)
        e.flaeche.frame = r
        e.flaeche.cornerRadius = min(CGFloat(TimelineLage.stueckRadius), min(r.width, r.height) / 2)
        if e.ton != s.stueck.farbe {
            e.ton = s.stueck.farbe
            let anteil = CGFloat(Mass.timelineAnteil(s.stueck.ebene))
            e.flaeche.backgroundColor = look.farbe(KapitelFarbe.farbe(s.stueck.farbe).ui).withAlphaComponent(anteil).cgColor
        }

        let groesse = lage.nameGroesse(zeile: s.zeile)
        let text = TimelineLage.schrift(s.stueck, platz: s.schriftPlatz) { TimelineSchrift.breite($0, groesse, .medium) }
        e.name.zeige(text.map { TimelineWort(text: $0, groesse: groesse, gewicht: .medium, farbe: .text) }, look)
        e.name.lege(x: s.schriftX, mitteY: Double(r.midY), in: r.origin, look)

        if e.art != s.zeichen {
            e.art = s.zeichen
            male(s.zeichen, e.zeichen, look)
        }
        e.zeichen.position = CGPoint(x: r.width, y: r.height / 2)
    }

    /// Haken oder Punkt; der Nullpunkt ist die Mitte der rechten Kante des Stücks.
    private func male(_ zeichen: TimelineZeichen?, _ ebene: CAShapeLayer, _ look: TimelineLook) {
        ebene.isHidden = zeichen == nil
        switch zeichen {
        case .haken?:
            let weg = CGMutablePath()
            weg.move(to: CGPoint(x: -17, y: 0.5))
            weg.addLine(to: CGPoint(x: -13.5, y: 4))
            weg.addLine(to: CGPoint(x: -8, y: -4))
            ebene.path = weg
            ebene.fillColor = nil
            ebene.strokeColor = look.farbe(DrehFarbe.gruen.ui).cgColor
            ebene.lineWidth = 2
            ebene.lineCap = .round
            ebene.lineJoin = .round
        case .punkt?:
            ebene.path = CGPath(ellipseIn: CGRect(x: -15.6, y: -3.6, width: 7.2, height: 7.2), transform: nil)
            ebene.strokeColor = nil
            ebene.fillColor = look.farbe(DrehFarbe.orange.ui).cgColor
        case nil:
            break
        }
    }

    /// Was nicht aufgenommen wird, tritt zurück (halb durchsichtig, auf jedem Grund gleich).
    private func legeSchleier(_ b: TimelineBrett) {
        guard let spanne = b.spanne else {
            reihen.mask = nil
            return
        }
        let breite = b.lage.breite
        let von = min(max(b.ausschnitt.x(ms: Double(spanne.vonMs)), 0), breite)
        let bis = min(max(b.ausschnitt.x(ms: Double(spanne.bisMs)), von), breite)
        schleier.frame = reihen.bounds
        let kanten = [0, von, bis, breite]
        for (stelle, teil) in schleierTeile.enumerated() {
            teil.frame = CGRect(x: kanten[stelle], y: 0, width: kanten[stelle + 1] - kanten[stelle], height: b.lage.hoehe)
        }
        if reihen.mask !== schleier { reihen.mask = schleier }
    }

    // MARK: Lineal

    private func zeigeLineal(_ b: TimelineBrett, _ look: TimelineLook) {
        let lage = b.lage
        if let band = lage.lineal {
            let uhr = TimelineSchrift.uhr(b.zeigerMs, zehntel: b.zehntel)
            let kapsel = lage.kapsel(zeigerX: b.ausschnitt.x(ms: b.zeigerMs),
                                     schriftBreite: TimelineSchrift.breite(uhr, lage.kapselGroesse, .bold))
            let groesse = lage.linealGroesse
            for s in lage.linealStriche(b.ausschnitt) {
                let z = zeiten[s.ms] ?? neueZeit(s.ms, look)
                z.runde = runde
                z.strich.frame = CGRect(x: look.pixel(s.x - 0.5), y: look.pixel(band.ende - TimelineLage.linealStrich),
                                        width: 1, height: CGFloat(TimelineLage.linealStrich))
                let text = DauerText.uhr(ms: s.ms)
                z.zeit.zeige(TimelineWort(text: text, groesse: groesse, farbe: .nebentext), look)
                z.zeit.lege(x: s.x + TimelineLage.linealSchriftLuft, mitteY: band.ende - TimelineLage.linealStrich / 2, look)
                z.zeit.ebene.isHidden = !TimelineLage.linealSchriftFrei(
                    x: s.x, breite: TimelineSchrift.breite(text, groesse), kapsel: kapsel)
            }
        }
        for (ms, z) in zeiten where z.runde != runde {
            entferne(z)
            zeiten[ms] = nil
        }
    }

    private func neueZeit(_ ms: Int, _ look: TimelineLook) -> ZeitEbene {
        let neu = ZeitEbene()
        let farbe = look.farbe(Farbe.nebentext.ui)
        neu.strich.backgroundColor = farbe.withAlphaComponent(farbe.cgColor.alpha * CGFloat(Mass.timelineLineal)).cgColor
        layer.addSublayer(neu.strich)
        layer.addSublayer(neu.zeit.ebene)
        zeiten[ms] = neu
        return neu
    }
}

// MARK: - Rote Striche und Zeiger

/// Die roten Striche mit ihren Griffen und der weiße Zeiger mit der Zeit; er liegt über allem.
struct TimelineVornBrett: UIViewRepresentable {
    let lage: TimelineLage
    let ausschnitt: TimelineAusschnitt
    let zeigerMs: Double
    let spanne: TimelineSpanne?
    let mitGriffen: Bool
    var zehntel = false

    func makeUIView(context: Context) -> TimelineVornAnsicht { TimelineVornAnsicht(frame: .zero) }

    func updateUIView(_ brett: TimelineVornAnsicht, context: Context) {
        brett.zeige(self, TimelineLook(context.environment))
    }
}

final class TimelineVornAnsicht: UIView {
    private let balken = CALayer()
    private let kanten = [CALayer(), CALayer()]
    private let griffe = [CALayer(), CALayer()]
    private let zeiger = CALayer()
    private let kapsel = CALayer()
    private let zeit = TimelineWortEbene()
    private var look: TimelineLook?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        kapsel.cornerCurve = .continuous
        for griff in griffe {
            griff.cornerCurve = .continuous
            griff.cornerRadius = 6
            // Zwei weiße Rillen.
            for _ in 0..<2 {
                let rille = CALayer()
                rille.backgroundColor = UIColor.white.cgColor
                griff.addSublayer(rille)
            }
        }
        for ebene in rote { layer.addSublayer(ebene) }
        for ebene in [zeiger, kapsel, zeit.ebene] { layer.addSublayer(ebene) }
    }

    private var rote: [CALayer] { [[balken], kanten, griffe].flatMap { $0 } }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func zeige(_ b: TimelineVornBrett, _ neuerLook: TimelineLook) {
        sofort {
            if look != neuerLook {
                look = neuerLook
                let rot = neuerLook.farbe(Farbe.rot.ui).cgColor
                for ebene in rote { ebene.backgroundColor = rot }
                let akzent = neuerLook.farbe(Farbe.akzent.ui).cgColor
                zeiger.backgroundColor = akzent
                kapsel.backgroundColor = akzent
                zeit.zeige(nil, neuerLook)
            }
            zeigeSpanne(b, neuerLook)
            zeigeZeiger(b, neuerLook)
        }
    }

    private func zeigeSpanne(_ b: TimelineVornBrett, _ look: TimelineLook) {
        let lage = b.lage
        let von = b.spanne.map { b.ausschnitt.x(ms: Double($0.vonMs)) } ?? 0
        let bis = b.spanne.map { b.ausschnitt.x(ms: Double($0.bisMs)) } ?? 0
        let dick = TimelineLage.strichBreite
        let links = max(von - dick / 2, 0)
        let rechts = min(bis + dick / 2, lage.breite)
        let da = b.spanne != nil && rechts > links
        balken.isHidden = !da
        if da {
            balken.frame = CGRect(x: look.pixel(links), y: CGFloat(lage.striche.y),
                                  width: look.pixel(rechts) - look.pixel(links), height: CGFloat(dick))
        }
        for (kante, x) in zip(kanten, [von, bis]) {
            kante.isHidden = !da || x < 0 || x > lage.breite
            guard !kante.isHidden else { continue }
            kante.frame = CGRect(x: look.pixel(x - dick / 2), y: CGFloat(lage.striche.y),
                                 width: CGFloat(dick), height: CGFloat(lage.striche.hoehe))
        }
        for (griff, strich) in zip(griffe, [SpannenStrich.von, SpannenStrich.bis]) {
            let ort = da && b.mitGriffen ? lage.griff(strich, vonX: von, bisX: bis) : nil
            griff.isHidden = ort == nil
            guard let ort else { continue }
            let r = CGRect(ort)
            griff.frame = CGRect(x: look.pixel(ort.x), y: r.minY, width: r.width, height: r.height)
            for (rille, x) in zip(griff.sublayers ?? [], [r.width / 2 - 2.5, r.width / 2 + 2.5]) {
                rille.frame = CGRect(x: x - 0.75, y: 6, width: 1.5, height: max(0, r.height - 12))
            }
        }
    }

    private func zeigeZeiger(_ b: TimelineVornBrett, _ look: TimelineLook) {
        let lage = b.lage
        let x = b.ausschnitt.x(ms: b.zeigerMs)
        let text = TimelineSchrift.uhr(b.zeigerMs, zehntel: b.zehntel)
        let breite = TimelineSchrift.breite(text, lage.kapselGroesse, .bold)
        let ort = lage.kapsel(zeigerX: x, schriftBreite: breite)
        zeiger.isHidden = ort == nil
        kapsel.isHidden = ort == nil
        zeit.zeige(ort.map { _ in TimelineWort(text: text, groesse: lage.kapselGroesse, gewicht: .bold, farbe: .aufAkzent) }, look)
        guard let ort else { return }
        zeiger.frame = CGRect(x: look.pixel(x - TimelineLage.zeigerBreite / 2), y: CGFloat(lage.zeiger.y - 4),
                              width: CGFloat(TimelineLage.zeigerBreite), height: CGFloat(lage.zeiger.hoehe + 4))
        kapsel.frame = CGRect(ort)
        kapsel.cornerRadius = CGFloat(ort.hoehe) / 2
        zeit.lege(x: ort.x + (ort.breite - breite) / 2, mitteY: ort.y + ort.hoehe / 2, look)
    }
}
