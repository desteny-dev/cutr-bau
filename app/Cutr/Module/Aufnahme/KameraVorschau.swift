@preconcurrency import AVFoundation
import SwiftUI
import UIKit
import DrehKern

/// Das Live-Bild der echten Kamera (Auftrag VG1). Eine Ansicht der App, nicht Teil des Kerns.
/// Die Drehung kommt immer aus dem `AVCaptureDevice.RotationCoordinator`; es gibt keinen festen Winkel (`KameraAusrichtung`).
/// Den Winkel für die Aufnahme bekommt die Kamera (`geraetWinkelSetzen`), Winkel und Satz für die Seite die `BildHilfenQuelle`.
struct KameraVorschau: UIViewRepresentable {
    let kamera: EchteKamera

    func makeUIView(context: Context) -> VorschauAnsicht {
        let ansicht = VorschauAnsicht()
        ansicht.backgroundColor = .black
        ansicht.ebene.session = kamera.sitzung
        ansicht.ebene.videoGravity = .resizeAspect
        ansicht.kamera = kamera
        ansicht.gestenEinrichten()
        return ansicht
    }

    func updateUIView(_ ansicht: VorschauAnsicht, context: Context) {
        if ansicht.ebene.session !== kamera.sitzung { ansicht.ebene.session = kamera.sitzung }
        if ansicht.kamera !== kamera { ansicht.kameraTauschen(kamera) }
        ansicht.anwenden()
    }

    static func dismantleUIView(_ ansicht: VorschauAnsicht, coordinator: ()) {
        ansicht.anhalten()
    }

    final class VorschauAnsicht: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var ebene: AVCaptureVideoPreviewLayer {
            // layerClass garantiert den Typ.
            layer as! AVCaptureVideoPreviewLayer
        }

        var kamera: EchteKamera?
        private var koordinator: AVCaptureDevice.RotationCoordinator?
        private var takt: Task<Void, Never>?
        private var gesetzt: Int?
        /// Nachtrag KE: Während des Wechsels (Seite, Linse) liegt das letzte Bild weich gezeichnet da, nie eine leere Fläche.
        private lazy var schleier: UIVisualEffectView = {
            let ansicht = UIVisualEffectView(effect: nil)
            ansicht.frame = bounds
            ansicht.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            ansicht.isUserInteractionEnabled = false
            addSubview(ansicht)
            return ansicht
        }()
        private var wechselBeobachter: (any NSObjectProtocol)?
        /// Auftrag KB: Schärfe, Zu hell und Wasserwaage, genau auf dem Bild.
        private lazy var hilfen: KameraHilfenAnsicht = {
            let ansicht = KameraHilfenAnsicht(frame: bounds)
            ansicht.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            insertSubview(ansicht, at: 0)
            return ansicht
        }()
        private lazy var waage = WaageMesser { [weak self] neu in self?.hilfen.waageZeigen(neu) }

        /// Wie oft die Haltung gelesen wird (Millisekunden). Kurz genug, dass das Drehen sofort sichtbar ist; leicht, weil nur
        /// zwei Zahlen gelesen werden.
        private static let taktMs = 250

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { starten() } else { anhalten() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            hilfenZeigen()
        }

        func kameraTauschen(_ neu: EchteKamera) {
            kamera?.bildHilfen.hoererLoesen(von: ObjectIdentifier(self))
            kamera = neu
            if takt != nil { hilfenHoeren() }
        }

        private func hilfenHoeren() {
            kamera?.bildHilfen.hoererSetzen(von: ObjectIdentifier(self)) { [weak self] in self?.hilfenZeigen() }
            hilfenZeigen()
        }

        /// Ein neues Bild der Hilfen, ein Tipp auf eine Hilfe oder eine neue Größe.
        private func hilfenZeigen() {
            guard let quelle = kamera?.bildHilfen else { return }
            hilfen.rahmen = bildRahmen(quelle)
            hilfen.maskenZeigen(quelle.ebene)
            if window != nil, quelle.hilfen.contains(.waage) { waage.starten() } else { waage.anhalten() }
        }

        /// Wo das Kamerabild wirklich liegt, sagt die Vorschau selbst. Bevor sie ein Bild hat, rechnet es der Kern.
        private func bildRahmen(_ quelle: BildHilfenQuelle) -> CGRect {
            let echt = ebene.layerRectConverted(fromMetadataOutputRect: CGRect(x: 0, y: 0, width: 1, height: 1))
            if echt.width.isFinite, echt.height.isFinite, echt.width > 1, echt.height > 1 { return echt }
            let r = quelle.stand().bildRechteck(flaecheBreite: Double(bounds.width), flaecheHoehe: Double(bounds.height))
            return CGRect(x: r.x, y: r.y, width: r.breite, height: r.hoehe)
        }

        private func starten() {
            guard takt == nil else { return }
            hilfenHoeren()
            // Beginn und Ende eines Wechsels sofort zeigen (nicht erst im nächsten Takt).
            wechselBeobachter = NotificationCenter.default.addObserver(
                forName: EchteKamera.wechselNachricht, object: nil, queue: .main) { [weak self] nachricht in
                let von = (nachricht.object as AnyObject?).map { ObjectIdentifier($0) }
                MainActor.assumeIsolated {
                    guard let self, let kamera = self.kamera, von == ObjectIdentifier(kamera) else { return }
                    self.anwenden()
                }
            }
            takt = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    if let ansicht = self { ansicht.anwenden() } else { return }
                    try? await Task.sleep(for: .milliseconds(VorschauAnsicht.taktMs))
                }
            }
        }

        // MARK: Gesten (Auftrag KE)

        /// Was das Bild während der Zwei-Finger-Geste zeigt (0,5 · 1 · 2 …); nil = keine Geste.
        private var zoomJetzt: Double?

        /// Tippen = Fokus und Belichtung auf die Stelle, langes Drücken hält beides fest, zwei Finger zoomen (über alle Linsen).
        /// Die Stelle rechnet die Bild-Ebene in die Lage des Sensors um (die Drehung kommt vom iPhone, nie angenommen).
        func gestenEinrichten() {
            guard gestureRecognizers?.isEmpty ?? true else { return }
            let halten = UILongPressGestureRecognizer(target: self, action: #selector(gehalten(_:)))
            halten.minimumPressDuration = 0.5
            let tippen = UITapGestureRecognizer(target: self, action: #selector(getippt(_:)))
            tippen.require(toFail: halten)
            let zwei = UIPinchGestureRecognizer(target: self, action: #selector(gezogen(_:)))
            addGestureRecognizer(halten)
            addGestureRecognizer(tippen)
            addGestureRecognizer(zwei)
        }

        @objc private func getippt(_ geste: UITapGestureRecognizer) {
            punkt(geste.location(in: self), halten: false)
        }

        @objc private func gehalten(_ geste: UILongPressGestureRecognizer) {
            guard geste.state == .began else { return }
            punkt(geste.location(in: self), halten: true)
        }

        private func punkt(_ stelle: CGPoint, halten: Bool) {
            guard let kamera, !kamera.wechselt else { return }
            kamera.punktSetzen(ebene.captureDevicePointConverted(fromLayerPoint: stelle), halten: halten)
            rahmenZeigen(stelle, halten: halten)
        }

        /// Auftrag KB: Jede Bewegung der Finger verschiebt den Zoom um ihren eigenen Anteil. Am Anschlag geht es darum sofort zurück,
        /// sobald die Finger umkehren.
        @objc private func gezogen(_ geste: UIPinchGestureRecognizer) {
            guard let kamera else { return }
            switch geste.state {
            case .began:
                zoomJetzt = kamera.zoomAnfangen()
                geste.scale = 1
            case .changed:
                guard let jetzt = zoomJetzt, geste.scale > 0 else { return }
                zoomJetzt = kamera.zoomen(auf: jetzt * Double(geste.scale), fertig: false)
                geste.scale = 1
            case .ended, .cancelled, .failed:
                guard let jetzt = zoomJetzt else { return }
                kamera.zoomen(auf: jetzt, fertig: true)
                zoomJetzt = nil
            default:
                break
            }
        }

        /// Ein kurzer Rahmen an der getippten Stelle; gehalten steht das Wort dabei und er bleibt etwas länger.
        private func rahmenZeigen(_ stelle: CGPoint, halten: Bool) {
            rahmen?.removeFromSuperview()
            let seite: CGFloat = 72
            let neu = UIView(frame: CGRect(x: stelle.x - seite / 2, y: stelle.y - seite / 2, width: seite, height: seite))
            neu.isUserInteractionEnabled = false
            neu.layer.borderWidth = 1.5
            neu.layer.borderColor = BildFarbe.gewaehlt.ui.cgColor
            neu.layer.cornerRadius = 6
            if halten {
                let wort = UILabel()
                wort.text = "Gehalten"
                wort.font = .systemFont(ofSize: 13, weight: .semibold)
                wort.textColor = BildFarbe.gewaehlt.ui
                wort.shadowColor = BildFarbe.zuHell.ui
                wort.shadowOffset = CGSize(width: 0, height: 1)
                wort.sizeToFit()
                // Am unteren Rand des Bildes steht das Wort über dem Rahmen.
                let unten = stelle.y + seite / 2 + wort.bounds.height + 4 < bounds.height
                wort.center = CGPoint(x: seite / 2, y: unten ? seite + 4 + wort.bounds.height / 2 : -4 - wort.bounds.height / 2)
                neu.addSubview(wort)
                Haptik.gib(.mittel)
            }
            neu.transform = CGAffineTransform(scaleX: 1.4, y: 1.4)
            addSubview(neu)
            rahmen = neu
            UIView.animate(withDuration: 0.2) {
                neu.transform = .identity
            } completion: { _ in
                UIView.animate(withDuration: 0.3, delay: halten ? 1.2 : 0.5, options: []) {
                    neu.alpha = 0
                } completion: { _ in
                    neu.removeFromSuperview()
                }
            }
        }

        private weak var rahmen: UIView?

        func anhalten() {
            takt?.cancel()
            takt = nil
            kamera?.bildHilfen.hoererLoesen(von: ObjectIdentifier(self))
            waage.anhalten()
            if let wechselBeobachter { NotificationCenter.default.removeObserver(wechselBeobachter) }
            wechselBeobachter = nil
        }

        /// Baut den RotationCoordinator, sobald die Kamera eingerichtet ist, und wendet die Entscheidung des Kerns an.
        func anwenden() {
            guard let kamera else { return }
            let wechselt = kamera.wechselt
            if (schleier.effect != nil) != wechselt {
                UIView.animate(withDuration: wechselt ? 0.1 : 0.25) { [schleier] in
                    schleier.effect = wechselt ? UIBlurEffect(style: .regular) : nil
                }
            }
            // Nach dem Wechsel gehört der Winkel zur neuen Kamera: neuer RotationCoordinator, Winkel neu setzen.
            if let geraet = kamera.geraet, koordinator?.device !== geraet {
                koordinator = AVCaptureDevice.RotationCoordinator(device: geraet, previewLayer: ebene)
                gesetzt = nil
            }
            guard let koordinator else { return }
            // Beide Winkel kommen vom iPhone und gelten immer: So steht das Bild aufrecht, egal wie der Sensor eingebaut ist.
            kamera.geraetWinkelSetzen(Double(koordinator.videoRotationAngleForHorizonLevelCapture))
            kamera.ausschnittAnpassen()
            let winkel = KameraAusrichtung.einrasten(Double(koordinator.videoRotationAngleForHorizonLevelPreview))
            kamera.bildHilfen.vorschauSetzen(winkel: winkel, hinweis: kamera.haltungHinweis())
            hilfen.rahmen = bildRahmen(kamera.bildHilfen)
            guard let verbindung = ebene.connection else { return }
            let grad = CGFloat(winkel)
            if gesetzt != winkel || verbindung.videoRotationAngle != grad, verbindung.isVideoRotationAngleSupported(grad) {
                verbindung.videoRotationAngle = grad
                gesetzt = winkel
                Protokoll.schreib("vorschau", "Winkel \(winkel) · Aufnahme \(Int(koordinator.videoRotationAngleForHorizonLevelCapture)) · gespiegelt: \(verbindung.isVideoMirrored)")
            }
        }
    }
}
