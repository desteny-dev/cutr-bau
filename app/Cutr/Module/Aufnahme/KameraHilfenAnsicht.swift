import CoreMotion
import SwiftUI
import UIKit
import DrehKern

// Auftrag KB: Schärfe, Zu hell und Wasserwaage über dem Kamerabild. Sie liegen in derselben Ansicht wie die Vorschau und gehen nicht
// durch SwiftUI: Ein neues Bild tauscht nur den Inhalt einer Ebene, eine neue Neigung dreht nur eine Linie. Die Seite zeichnet sich
// dabei nie neu. Was zu sehen ist, rechnet der Kern (`BildHilfenBild`, `Wasserwaage`).

/// Zeigt, was man ihr gibt. In der Vorschau kommt es von der Kamera, im Katalog aus einem Foto.
final class KameraHilfenAnsicht: UIView {
    private let masken = CALayer()
    private let marken = CAShapeLayer()
    private let linie = CAShapeLayer()
    private var waage: WaageAnzeige?

    /// Wo das Bild auf der Fläche liegt; nil = überall.
    var rahmen: CGRect? {
        didSet { if rahmen != oldValue { legen() } }
    }

    /// Halbe Länge der beweglichen Linie, Lücke bis zu den festen Marken und deren Länge.
    private static let linieHalb: CGFloat = 46
    private static let luecke: CGFloat = 8
    private static let marke: CGFloat = 24
    private static let dicke: CGFloat = 2

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        masken.contentsGravity = .resize
        masken.magnificationFilter = .linear
        layer.addSublayer(masken)
        for ebene in [marken, linie] {
            ebene.lineWidth = Self.dicke
            ebene.lineCap = .round
            ebene.fillColor = nil
            ebene.isHidden = true
            // Ein weicher dunkler Rand: So bleibt die Linie auch vor weißem Himmel sichtbar.
            ebene.shadowColor = BildFarbe.zuHell.ui.cgColor
            ebene.shadowOpacity = 0.8
            ebene.shadowRadius = 1.5
            ebene.shadowOffset = .zero
            layer.addSublayer(ebene)
        }
        let innen = Self.linieHalb + Self.luecke
        let aussen = innen + Self.marke
        let fest = CGMutablePath()
        fest.move(to: CGPoint(x: -aussen, y: 0))
        fest.addLine(to: CGPoint(x: -innen, y: 0))
        fest.move(to: CGPoint(x: innen, y: 0))
        fest.addLine(to: CGPoint(x: aussen, y: 0))
        marken.path = fest
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        legen()
    }

    private func legen() {
        let r = rahmen ?? bounds
        ruhig {
            masken.frame = r
            marken.position = CGPoint(x: r.midX, y: r.midY)
            linie.position = CGPoint(x: r.midX, y: r.midY)
        }
    }

    func maskenZeigen(_ ebene: BildHilfenEbene?) {
        ruhig { masken.contents = ebene?.bild }
    }

    /// nil = aus, oder das iPhone liegt flach.
    func waageZeigen(_ neu: WaageAnzeige?) {
        guard neu != waage else { return }
        waage = neu
        isAccessibilityElement = neu != nil
        accessibilityLabel = AufnahmeBildHilfe.waage.wort
        accessibilityValue = neu?.wort
        ruhig {
            marken.isHidden = neu == nil
            linie.isHidden = neu == nil
            guard let neu else { return }
            let farbe = (neu.gerade ? BildFarbe.gewaehlt : BildFarbe.linie).ui.cgColor
            marken.strokeColor = farbe
            linie.strokeColor = farbe
            // Gerade: Die Lücke schließt sich, eine durchgehende Linie.
            let halb = Self.linieHalb + (neu.gerade ? Self.luecke : 0)
            let weg = CGMutablePath()
            weg.move(to: CGPoint(x: -halb, y: 0))
            weg.addLine(to: CGPoint(x: halb, y: 0))
            linie.path = weg
            marken.setAffineTransform(Self.drehung(neu.markenGrad))
            linie.setAffineTransform(Self.drehung(neu.linieGrad))
        }
    }

    private static func drehung(_ grad: Double) -> CGAffineTransform {
        CGAffineTransform(rotationAngle: CGFloat(grad * .pi / 180))
    }

    /// Ohne die Bewegung, die eine Ebene sonst von selbst macht.
    private func ruhig(_ tun: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tun()
        CATransaction.commit()
    }
}

/// Liest die Schwerkraft, solange die Wasserwaage an ist (sonst läuft der Sensor nicht).
@MainActor
final class WaageMesser: NSObject {
    private let bewegung = CMMotionManager()
    private var rechner = Wasserwaage()
    private var takt: CADisplayLink?
    private let zeigen: @MainActor (WaageAnzeige?) -> Void

    init(zeigen: @escaping @MainActor (WaageAnzeige?) -> Void) {
        self.zeigen = zeigen
        super.init()
    }

    func starten() {
        guard takt == nil else { return }
        guard bewegung.isDeviceMotionAvailable else { return }
        let rate = Wasserwaage.messungenJeSekunde
        rechner = Wasserwaage()
        bewegung.deviceMotionUpdateInterval = 1 / Double(rate)
        bewegung.startDeviceMotionUpdates()
        let neu = CADisplayLink(target: self, selector: #selector(messen(_:)))
        neu.preferredFramesPerSecond = rate
        neu.add(to: .main, forMode: .common)
        takt = neu
    }

    /// Der Takt hält diese Klasse fest, bis hier Schluss ist.
    func anhalten() {
        guard let takt else { return }
        takt.invalidate()
        self.takt = nil
        bewegung.stopDeviceMotionUpdates()
        zeigen(nil)
    }

    @objc private func messen(_ takt: CADisplayLink) {
        guard let schwere = bewegung.deviceMotion?.gravity else { return }
        zeigen(rechner.messen(x: schwere.x, y: schwere.y, zeitS: takt.timestamp))
    }
}

/// Dieselbe Ansicht mit festen Werten (Katalog).
struct KameraHilfenBild: UIViewRepresentable {
    var ebene: BildHilfenEbene?
    var waage: WaageAnzeige?

    func makeUIView(context: Context) -> KameraHilfenAnsicht { KameraHilfenAnsicht(frame: .zero) }

    func updateUIView(_ ansicht: KameraHilfenAnsicht, context: Context) {
        ansicht.maskenZeigen(ebene)
        ansicht.waageZeigen(waage)
    }
}
