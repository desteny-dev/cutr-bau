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

        /// Wie oft die Haltung gelesen wird (Millisekunden). Kurz genug, dass das Drehen sofort sichtbar ist; leicht, weil nur
        /// zwei Zahlen gelesen werden.
        private static let taktMs = 250

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { starten() } else { anhalten() }
        }

        private func starten() {
            guard takt == nil else { return }
            takt = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    if let ansicht = self { ansicht.anwenden() } else { return }
                    try? await Task.sleep(for: .milliseconds(VorschauAnsicht.taktMs))
                }
            }
        }

        func anhalten() {
            takt?.cancel()
            takt = nil
        }

        /// Baut den RotationCoordinator, sobald die Kamera eingerichtet ist, und wendet die Entscheidung des Kerns an.
        func anwenden() {
            guard let kamera else { return }
            if let geraet = kamera.geraet, koordinator?.device !== geraet {
                koordinator = AVCaptureDevice.RotationCoordinator(device: geraet, previewLayer: ebene)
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
