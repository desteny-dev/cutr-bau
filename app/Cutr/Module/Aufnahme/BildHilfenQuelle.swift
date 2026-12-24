@preconcurrency import AVFoundation
@preconcurrency import CoreMedia
import Foundation
import DrehKern

/// Auftrag G1 (A2, A6, A7): Was über dem Live-Bild liegt, von der Kamera zur Seite. Die Kamera schreibt die Masken von Zebra und
/// Schärfe (in der Lage des Sensors), die Vorschau schreibt ihren Winkel und den Satz zur Haltung; die Seite liest den Stand
/// ein paar Mal je Sekunde (`stand()`). Drehen, Spiegeln und Einpassen rechnet der Kern (`BildHilfenStand`).
/// Alles hinter einer Sperre: Geschrieben wird auf den Warteschlangen der Kamera und auf dem Haupt-Faden, gelesen auf dem Haupt-Faden.
final class BildHilfenQuelle: @unchecked Sendable {
    private let sperre = NSLock()
    private var formatWert: KameraFormat?
    private var gemessen: (breite: Int, hoehe: Int)?
    private var winkelWert: Int
    private var hinweisWert: String?
    private var zebraRoh = BildHilfenMaske.leer
    private var schaerfeRoh = BildHilfenMaske.leer
    private var aktivWert = false
    /// Die Frontkamera zeigt die Vorschau gespiegelt (Nachtrag KE: wechselt mit der Seite, `seiteSetzen`).
    private var spiegeln: Bool
    /// Ein fester Stand (Katalog, Bilder): Dann gilt nur er.
    private let fest: BildHilfenStand?

    /// Für die echte Kamera: Lage und Seite aus der Vorgabe (die Frontkamera zeigt die Vorschau gespiegelt).
    init(vorgabe: AufnahmeVorgabe) {
        winkelWert = vorgabe.drehungGrad
        spiegeln = vorgabe.seite == .vorn
        fest = nil
    }

    /// Für den Katalog: immer derselbe Stand (z. B. `BildHilfenStand.testbild()`).
    init(fest: BildHilfenStand) {
        winkelWert = AufnahmeVorgabe(lage: fest.lage).drehungGrad
        spiegeln = false
        self.fest = fest
    }

    /// Der Stand für die Seite.
    func stand() -> BildHilfenStand {
        if let fest { return fest }
        return sperre.withLock {
            BildHilfenStand.vorschau(
                format: formatWert, vorschauWinkel: winkelWert, spiegeln: spiegeln, zebraRoh: zebraRoh,
                schaerfeRoh: schaerfeRoh, hinweis: hinweisWert)
        }
    }

    /// Ob Zebra oder Schärfe an ist (nur dann wertet die Kamera Bilder aus). Aus: Die Masken werden leer.
    var aktiv: Bool {
        get { sperre.withLock { aktivWert } }
        set {
            sperre.withLock {
                aktivWert = newValue
                if !newValue {
                    zebraRoh = .leer
                    schaerfeRoh = .leer
                }
            }
        }
    }

    /// Nachtrag KE: vorn oder hinten in derselben Sitzung (die Maße misst das erste Bild der neuen Kamera).
    func seiteSetzen(_ seite: KameraSeite) {
        sperre.withLock {
            spiegeln = seite == .vorn
            gemessen = nil
        }
    }

    func formatSetzen(_ format: KameraFormat) {
        sperre.withLock { formatWert = format }
    }

    /// Die echten Maße des Bildes bei 0 Grad, gemessen an den Bildern der Kamera; nil, bis das erste Bild kam.
    func masse() -> (breite: Int, hoehe: Int)? {
        sperre.withLock { gemessen }
    }

    /// Gemessen am Bild selbst: Das gemeldete Format nennt bei quadratischen Sensoren nicht, was wirklich ankommt.
    func masseSetzen(breite: Int, hoehe: Int) {
        sperre.withLock {
            gemessen = (breite, hoehe)
            formatWert?.breite = breite
            formatWert?.hoehe = hoehe
        }
    }

    /// Nach einem neuen Ausschnitt gelten die alten Maße nicht mehr.
    func masseVergessen() {
        sperre.withLock { gemessen = nil }
    }

    func vorschauSetzen(winkel: Int, hinweis: String?) {
        sperre.withLock {
            winkelWert = winkel
            hinweisWert = hinweis
        }
    }

    func maskenSetzen(zebra: BildHilfenMaske, schaerfe: BildHilfenMaske) {
        sperre.withLock {
            guard aktivWert else { return }
            zebraRoh = zebra
            schaerfeRoh = schaerfe
        }
    }
}

/// Wertet Bilder der Kamera für Zebra und Schärfe aus: höchstens `BildHilfenAnalyse.bilderJeSekunde` je Sekunde, nur wenn eine
/// der beiden an ist, auf einer eigenen Warteschlange (nie auf dem Haupt-Faden). Liest nur ein paar Bytes je Zelle aus der
/// Helligkeits-Ebene; die Regeln (Stellen, Schwellen) kommen aus dem Kern.
final class BildHilfenAbtaster: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let warteschlange = DispatchQueue(label: "cutr.kamera.bildhilfen", qos: .utility)
    private let quelle: BildHilfenQuelle
    /// Nur auf `warteschlange`.
    private var letzteSekunden: Double = -1

    init(quelle: BildHilfenQuelle) {
        self.quelle = quelle
    }

    /// Stellt die Bild-Ausgabe ein: YUV 4:2:0 (volle Helligkeit), späte Bilder verwerfen, ungedreht und ungespiegelt (die Lage
    /// des Sensors; gedreht wird im Kern wie die Vorschau). Auf der Warteschlange der Sitzung, innerhalb der Konfiguration.
    func einrichten(_ ausgabe: AVCaptureVideoDataOutput) {
        ausgabe.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        ausgabe.alwaysDiscardsLateVideoFrames = true
        ausgabe.setSampleBufferDelegate(self, queue: warteschlange)
        if let verbindung = ausgabe.connection(with: .video) {
            if verbindung.isVideoRotationAngleSupported(0) { verbindung.videoRotationAngle = 0 }
            if verbindung.isVideoMirroringSupported {
                verbindung.automaticallyAdjustsVideoMirroring = false
                verbindung.isVideoMirrored = false
            }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if let bild = CMSampleBufferGetImageBuffer(sampleBuffer) {
            quelle.masseSetzen(breite: CVPixelBufferGetWidth(bild), hoehe: CVPixelBufferGetHeight(bild))
        }
        guard quelle.aktiv else { return }
        let zeit = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        let abstand = 1.0 / Double(BildHilfenAnalyse.bilderJeSekunde)
        if letzteSekunden >= 0, zeit - letzteSekunden < abstand, zeit >= letzteSekunden { return }
        letzteSekunden = zeit
        // Die Kamera liefert YUV 4:2:0 (`einrichten`): Ebene 0 ist die Helligkeit, ein Byte je Bildpunkt.
        guard let bild = CMSampleBufferGetImageBuffer(sampleBuffer), CVPixelBufferIsPlanar(bild) else { return }
        CVPixelBufferLockBaseAddress(bild, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(bild, .readOnly) }
        let breite = CVPixelBufferGetWidthOfPlane(bild, 0)
        let hoehe = CVPixelBufferGetHeightOfPlane(bild, 0)
        let zeilenBytes = CVPixelBufferGetBytesPerRowOfPlane(bild, 0)
        guard let basis = CVPixelBufferGetBaseAddressOfPlane(bild, 0) else { return }
        let bytes = basis.assumingMemoryBound(to: UInt8.self)
        let ende = zeilenBytes * hoehe
        let stellen = BildHilfenAnalyse.abtastStellen(quelleBreite: breite, quelleHoehe: hoehe, zeilenBytes: zeilenBytes)
        let probe = BildHilfenAnalyse.probe(stellen: stellen, zeilenBytes: zeilenBytes) { stelle in
            stelle >= 0 && stelle < ende ? bytes[stelle] : 0
        }
        quelle.maskenSetzen(zebra: BildHilfenAnalyse.zebra(probe.hell), schaerfe: BildHilfenAnalyse.schaerfe(probe))
    }
}
