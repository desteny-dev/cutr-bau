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
        if ansicht.kamera !== kamera { ansicht.kamera = kamera }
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

        /// Wie oft die Haltung gelesen wird (Millisekunden). Kurz genug, dass das Drehen sofort sichtbar ist; leicht, weil nur
        /// zwei Zahlen gelesen werden.
        private static let taktMs = 250

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { starten() } else { anhalten() }
        }

        private func starten() {
            guard takt == nil else { return }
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

        /// Zoom beim Anfang der Zwei-Finger-Geste.
        private var zoomBeginn: Double = 1

        /// Tippen = Fokus und Belichtung auf die Stelle, langes Drücken hält beides fest, zwei Finger zoomen (innerhalb der Linse).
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

        @objc private func gezogen(_ geste: UIPinchGestureRecognizer) {
            guard let kamera else { return }
            switch geste.state {
            case .began:
                zoomBeginn = kamera.anpassung?.einstellung.zoom ?? 1
                kamera.zoomen(start: zoomBeginn, faktor: Double(geste.scale), fertig: false)
            case .changed:
                kamera.zoomen(start: zoomBeginn, faktor: Double(geste.scale), fertig: false)
            case .ended, .cancelled, .failed:
                kamera.zoomen(start: zoomBeginn, faktor: Double(geste.scale), fertig: true)
            default:
                break
            }
        }

        /// Ein kurzer Rahmen an der getippten Stelle (gehalten: bleibt etwas länger).
        private func rahmenZeigen(_ stelle: CGPoint, halten: Bool) {
            let seite: CGFloat = 72
            let rahmen = UIView(frame: CGRect(x: stelle.x - seite / 2, y: stelle.y - seite / 2, width: seite, height: seite))
            rahmen.isUserInteractionEnabled = false
            rahmen.layer.borderWidth = 1.5
            rahmen.layer.borderColor = UIColor(Farbe.akzent.wert).cgColor
            rahmen.layer.cornerRadius = 6
            rahmen.transform = CGAffineTransform(scaleX: 1.4, y: 1.4)
            addSubview(rahmen)
            UIView.animate(withDuration: 0.2) {
                rahmen.transform = .identity
            } completion: { _ in
                UIView.animate(withDuration: 0.3, delay: halten ? 1.2 : 0.5, options: []) {
                    rahmen.alpha = 0
                } completion: { _ in
                    rahmen.removeFromSuperview()
                }
            }
        }

        func anhalten() {
            takt?.cancel()
            takt = nil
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
            guard let verbindung = ebene.connection else { return }
            let grad = CGFloat(winkel)
            if gesetzt != winkel || verbindung.videoRotationAngle != grad, verbindung.isVideoRotationAngleSupported(grad) {
                verbindung.videoRotationAngle = grad
                gesetzt = winkel
                Protokoll.schreib("vorschau", "Winkel \(winkel) · Aufnahme \(Int(koordinator.videoRotationAngleForHorizonLevelCapture))")
            }
        }
    }
}
