@preconcurrency import AVFoundation
import Foundation
import SwiftUI
import UIKit
import DrehKern

/// Die Kamera im Simulator (Auftrag VG1): Der Simulator hat keine Kamera. Beim Aufnehmen wird das Test-Video
/// (`testvideo.mp4`, aus `beispiele/testkamera/`) in den Ordner kopiert; alles andere macht die `TestKamera` des Kerns.
/// Das Test-Video ist 30 s lang, länger als jede Aufnahme im Rundgang: So hat jede Stelle einer Aufnahme ihr Bild (Auftrag AF).
actor SimulatorKamera: Kamera {
    private var ordner: URL
    private var innen: TestKamera
    private let quelle: URL?

    /// - Parameter quelle: das Test-Video; ohne Angabe das im App-Paket.
    init(ordner: URL, quelle: URL? = SimulatorKamera.testvideo()) {
        self.ordner = ordner
        self.quelle = quelle
        innen = TestKamera(ordner: ordner)
    }

    /// Das Test-Video im App-Paket (nil, wenn es fehlt).
    static func testvideo() -> URL? {
        Bundle.main.url(forResource: "testvideo", withExtension: "mp4")
    }

    /// Wohin die nächste Aufnahme kommt.
    func ordnerSetzen(_ neu: URL) {
        ordner = neu
        innen = TestKamera(ordner: neu)
    }

    func format() async -> KameraFormat { await innen.format() }

    func starten(dateiname: String) async throws {
        try await innen.starten(dateiname: dateiname)
        guard let quelle else {
            _ = try? await innen.stoppen()
            throw KameraFehlerMeldung.sonstiges("Das Test-Video fehlt im App-Paket.")
        }
        do {
            try FileManager.default.copyItem(at: quelle, to: ordner.appendingPathComponent(dateiname))
        } catch {
            _ = try? await innen.stoppen()
            throw KameraFehlerMeldung.sonstiges("Das Test-Video ließ sich nicht kopieren: \(error.localizedDescription)")
        }
    }

    func stoppen() async throws -> KameraClip { try await innen.stoppen() }
    func zustand() async -> KameraZustand { await innen.zustand() }
    func abbrueche() async -> AsyncStream<KameraAbbruch> { await innen.abbrueche() }
}

/// Spielt das Test-Video als „Vorschau“ im Kreis (nur Simulator und Tests).
struct SimulatorVorschau: UIViewRepresentable {
    func makeUIView(context: Context) -> SchleifenAnsicht {
        SchleifenAnsicht()
    }

    func updateUIView(_ ansicht: SchleifenAnsicht, context: Context) {}

    final class SchleifenAnsicht: UIView {
        private let spieler = AVQueuePlayer()
        private var schleife: AVPlayerLooper?

        override class var layerClass: AnyClass { AVPlayerLayer.self }
        private var ebene: AVPlayerLayer {
            // layerClass garantiert den Typ.
            layer as! AVPlayerLayer
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .black
            spieler.isMuted = true
            ebene.player = spieler
            ebene.videoGravity = .resizeAspect
            if let url = SimulatorKamera.testvideo() {
                schleife = AVPlayerLooper(player: spieler, templateItem: AVPlayerItem(url: url))
                spieler.play()
            }
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) wird nicht benutzt")
        }
    }
}
