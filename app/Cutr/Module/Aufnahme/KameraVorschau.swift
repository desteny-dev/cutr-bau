@preconcurrency import AVFoundation
import SwiftUI
import UIKit

/// Das Live-Bild der echten Kamera (Auftrag VG1). Eine Ansicht der App, nicht Teil des Kerns.
struct KameraVorschau: UIViewRepresentable {
    let sitzung: AVCaptureSession

    func makeUIView(context: Context) -> VorschauAnsicht {
        let ansicht = VorschauAnsicht()
        ansicht.backgroundColor = .black
        ansicht.ebene.session = sitzung
        ansicht.ebene.videoGravity = .resizeAspect
        return ansicht
    }

    func updateUIView(_ ansicht: VorschauAnsicht, context: Context) {
        if ansicht.ebene.session !== sitzung { ansicht.ebene.session = sitzung }
        // Hochformat: Das Bild des Sensors liegt quer, 90° dreht es aufrecht.
        if let verbindung = ansicht.ebene.connection, verbindung.isVideoRotationAngleSupported(90) {
            verbindung.videoRotationAngle = 90
        }
    }

    final class VorschauAnsicht: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var ebene: AVCaptureVideoPreviewLayer {
            // layerClass garantiert den Typ.
            layer as! AVCaptureVideoPreviewLayer
        }
    }
}
