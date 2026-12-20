@preconcurrency import AVFoundation
import SwiftUI
import UIKit
import DrehKern

/// Das Live-Bild der echten Kamera (Auftrag VG1). Eine Ansicht der App, nicht Teil des Kerns.
/// G1 (A2): Die Drehung kommt aus dem `AVCaptureDevice.RotationCoordinator` (hoch und quer, auch auf dem Kopf), nicht mehr fest
/// 90 Grad. Der Kern entscheidet (`KameraAusrichtung`): Passt die Haltung zum Format des Videos, steht die Vorschau waagrecht;
/// sonst liegt sie wie die Datei und ein Satz sagt, wie das iPhone zu halten ist. Den Winkel für die Aufnahme bekommt die
/// Kamera (`geraetWinkelSetzen`), Winkel und Satz für die Seite die `BildHilfenQuelle`.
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
            let lage = kamera.vorgabe.lage
            var aufnahme: Double?
            var vorschau: Double?
            if let koordinator {
                aufnahme = Double(koordinator.videoRotationAngleForHorizonLevelCapture)
                vorschau = Double(koordinator.videoRotationAngleForHorizonLevelPreview)
            }
            kamera.geraetWinkelSetzen(aufnahme)
            let winkel = KameraAusrichtung.vorschauWinkel(lage: lage, geraetWinkel: aufnahme, vorschauGeraetWinkel: vorschau)
            kamera.bildHilfen.vorschauSetzen(winkel: winkel, hinweis: KameraAusrichtung.hinweis(lage: lage, geraetWinkel: aufnahme))
            guard let verbindung = ebene.connection else { return }
            let grad = CGFloat(winkel)
            if gesetzt != winkel || verbindung.videoRotationAngle != grad, verbindung.isVideoRotationAngleSupported(grad) {
                verbindung.videoRotationAngle = grad
                gesetzt = winkel
            }
        }
    }
}
