@preconcurrency import AVFoundation
import CoreGraphics
@preconcurrency import CoreMedia
import Foundation
import DrehKern

/// Auftrag G1 (A2, A6, A7): Was über dem Live-Bild liegt, von der Kamera zur Seite. Die Kamera schreibt die Masken von Zebra und
/// Schärfe (in der Lage des Sensors), die Vorschau schreibt ihren Winkel und den Satz zur Haltung. Drehen, Spiegeln und Einpassen
/// rechnet der Kern (`BildHilfenStand`). Auftrag KB: Das fertige Bild der Hilfen (`ebene`) geht direkt an die Ansicht über der
/// Vorschau (`KameraHilfenAnsicht`), nicht durch SwiftUI.
/// Alles hinter einer Sperre: Geschrieben wird auf den Warteschlangen der Kamera und auf dem Haupt-Faden, gelesen auf dem Haupt-Faden.
final class BildHilfenQuelle: @unchecked Sendable {
    private let sperre = NSLock()
    private var formatWert: KameraFormat?
    private var gemessen: (breite: Int, hoehe: Int)?
    private var winkelWert: Int
    private var hinweisWert: String?
    private var ebeneWert: BildHilfenEbene?
    private var hilfenWert: Set<AufnahmeBildHilfe> = []
    private var vergroesserungWert = 1.0
    private var hoerer: (@MainActor @Sendable () -> Void)?
    /// Wem der Hörer gehört: Eine alte Vorschau, die erst später geht, nimmt der neuen nichts weg.
    private var hoererVon: ObjectIdentifier?
    /// Die Frontkamera zeigt die Vorschau gespiegelt (Nachtrag KE: wechselt mit der Seite, `seiteSetzen`).
    private var spiegeln: Bool

    /// Für die echte Kamera: Lage und Seite aus der Vorgabe (die Frontkamera zeigt die Vorschau gespiegelt).
    init(vorgabe: AufnahmeVorgabe) {
        winkelWert = vorgabe.drehungGrad
        spiegeln = vorgabe.seite == .vorn
    }

    /// Der Stand für die Seite: Format, Lage und der Satz zur Haltung (die Masken stehen schon gemalt in `ebene`).
    func stand() -> BildHilfenStand {
        sperre.withLock { standOhneSperre(zebra: .leer, schaerfe: .leer) }
    }

    private func standOhneSperre(zebra: BildHilfenMaske, schaerfe: BildHilfenMaske) -> BildHilfenStand {
        BildHilfenStand.vorschau(
            format: formatWert, vorschauWinkel: winkelWert, spiegeln: spiegeln, zebraRoh: zebra, schaerfeRoh: schaerfe,
            hinweis: hinweisWert)
    }

    /// Welche Hilfen an sind. Es schreibt nur einer: die Dreh-Seite (`AufnahmeBildUeberlagerung`), immer die ganze Menge.
    var hilfen: Set<AufnahmeBildHilfe> {
        get { sperre.withLock { hilfenWert } }
        set {
            let anders = sperre.withLock {
                guard hilfenWert != newValue else { return false }
                hilfenWert = newValue
                if !AufnahmeBildHilfe.brauchtBilder(newValue) { ebeneWert = nil }
                return true
            }
            if anders { melden() }
        }
    }

    /// Wie stark die Linse gerade vergrößert (Zoom im Gerät): Die Schärfe-Hilfe misst dann über eine längere Strecke.
    var vergroesserung: Double { sperre.withLock { vergroesserungWert } }

    func vergroesserungSetzen(_ neu: Double) {
        sperre.withLock { vergroesserungWert = neu }
    }

    /// Das fertige Bild von „Schärfe“ und „Zu hell“, in der Lage der Vorschau; nil = nichts zu zeigen.
    var ebene: BildHilfenEbene? { sperre.withLock { ebeneWert } }

    /// Ruft bei jedem neuen Bild der Hilfen und bei jedem Schalten auf dem Haupt-Faden.
    func hoererSetzen(von: ObjectIdentifier, _ neu: @escaping @MainActor @Sendable () -> Void) {
        sperre.withLock {
            hoererVon = von
            hoerer = neu
        }
    }

    func hoererLoesen(von: ObjectIdentifier) {
        sperre.withLock {
            guard hoererVon == von else { return }
            hoererVon = nil
            hoerer = nil
        }
    }

    private func melden() {
        guard let ruf = sperre.withLock({ hoerer }) else { return }
        Task { @MainActor in ruf() }
    }

    /// Nachtrag KE: vorn oder hinten in derselben Sitzung (die Maße misst das erste Bild der neuen Kamera).
    func seiteSetzen(_ seite: KameraSeite) {
        sperre.withLock {
            spiegeln = seite == .vorn
            gemessen = nil
            // Was die vorige Kamera zeigte, gilt nicht mehr.
            ebeneWert = nil
        }
        melden()
    }

    func formatSetzen(_ format: KameraFormat) {
        sperre.withLock {
            formatWert = format
            ebeneWert = nil
        }
        melden()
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

    /// Neue Masken der Kamera (Warteschlange der Bilder): dreht sie, malt das Bild und meldet es.
    func maskenSetzen(_ neu: BildHilfenErgebnis) {
        let stand: BildHilfenStand? = sperre.withLock {
            guard AufnahmeBildHilfe.brauchtBilder(hilfenWert) else { return nil }
            return standOhneSperre(zebra: neu.zebra, schaerfe: neu.schaerfe)
        }
        guard let stand else { return }
        let bild = BildHilfenEbene(stand)
        sperre.withLock { ebeneWert = AufnahmeBildHilfe.brauchtBilder(hilfenWert) ? bild : nil }
        melden()
    }
}

/// Auftrag KB: Das gemalte Bild der Hilfen. `CGImage` ändert sich nach dem Bauen nie, darum darf es über Fäden gehen.
struct BildHilfenEbene: @unchecked Sendable {
    let bild: CGImage

    /// nil = nichts zu zeigen.
    init?(_ stand: BildHilfenStand) {
        guard let gemalt = BildHilfenBild(stand, kante: BildFarbe.schaerfe.hilfe, zuHell: BildFarbe.zuHell.hilfe) else { return nil }
        let daten = gemalt.bytes.withUnsafeBytes { Data($0) }
        guard let quelle = CGDataProvider(data: daten as CFData),
              let bild = CGImage(
                width: gemalt.breite, height: gemalt.hoehe, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: gemalt.breite * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: quelle, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        self.bild = bild
    }
}

/// Wertet Bilder der Kamera für Zebra und Schärfe aus: höchstens `BildHilfenAnalyse.bilderJeSekunde` je Sekunde, nur wenn eine
/// der beiden an ist, auf einer eigenen Warteschlange (nie auf dem Haupt-Faden). Späte Bilder verwirft die Ausgabe, die Aufnahme
/// wartet nie auf sie. Die Regel (was scharf und was zu hell ist) kommt aus dem Kern.
final class BildHilfenAbtaster: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let warteschlange = DispatchQueue(label: "cutr.kamera.bildhilfen", qos: .userInitiated)
    private let quelle: BildHilfenQuelle
    /// Nur auf `warteschlange`.
    private var letzteSekunden: Double = -1
    /// Nur auf `warteschlange`: wie lange das Auswerten dauert, fürs Protokoll.
    private var bilder = 0
    private var summeMs = 0.0
    private var laengstesMs = 0.0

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
        let hilfen = quelle.hilfen
        guard AufnahmeBildHilfe.brauchtBilder(hilfen) else {
            messungSchreiben()
            return
        }
        let zeit = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        // Etwas kürzer als der Takt: Bei 30 Bildern je Sekunde ist es dann genau jedes zweite, auch wenn die Zeit leicht schwankt.
        let abstand = 0.9 / Double(BildHilfenAnalyse.bilderJeSekunde)
        if letzteSekunden >= 0, zeit - letzteSekunden < abstand, zeit >= letzteSekunden { return }
        letzteSekunden = zeit
        // Die Kamera liefert YUV 4:2:0 (`einrichten`): Ebene 0 ist die Helligkeit, ein Byte je Bildpunkt.
        guard let bild = CMSampleBufferGetImageBuffer(sampleBuffer), CVPixelBufferIsPlanar(bild) else { return }
        let beginn = DispatchTime.now().uptimeNanoseconds
        guard CVPixelBufferLockBaseAddress(bild, .readOnly) == kCVReturnSuccess else { return }
        defer { CVPixelBufferUnlockBaseAddress(bild, .readOnly) }
        guard let basis = CVPixelBufferGetBaseAddressOfPlane(bild, 0) else { return }
        let ergebnis = BildHilfenAnalyse.auswerten(
            UnsafePointer(basis.assumingMemoryBound(to: UInt8.self)),
            breite: CVPixelBufferGetWidthOfPlane(bild, 0), hoehe: CVPixelBufferGetHeightOfPlane(bild, 0),
            zeilenBytes: CVPixelBufferGetBytesPerRowOfPlane(bild, 0), vergroesserung: quelle.vergroesserung,
            zebra: hilfen.contains(.zebra), schaerfe: hilfen.contains(.schaerfe))
        quelle.maskenSetzen(ergebnis)
        let ms = Double(DispatchTime.now().uptimeNanoseconds - beginn) / 1_000_000
        bilder += 1
        summeMs += ms
        laengstesMs = max(laengstesMs, ms)
    }

    /// Nach dem Ausschalten eine Zeile: was die Hilfen gekostet haben.
    private func messungSchreiben() {
        guard bilder > 0 else { return }
        let mittel = (summeMs / Double(bilder) * 10).rounded() / 10
        Protokoll.schreib("bild", "Hilfen im Bild: \(bilder) ausgewertet, im Mittel \(mittel) ms, längstes \(Int(laengstesMs.rounded(.up))) ms")
        bilder = 0
        summeMs = 0
        laengstesMs = 0
    }
}
