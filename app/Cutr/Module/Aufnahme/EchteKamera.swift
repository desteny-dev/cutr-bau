@preconcurrency import AVFoundation
@preconcurrency import CoreMedia
import Foundation
import DrehKern

/// Die echte Kamera (Auftrag VG1): fortlaufend aufnehmen, Ziel 4K · 25 Bilder/s · HEVC.
/// E03: Seite (vorn/hinten) und Lage des Bildes (hoch/quer) kommen aus der `AufnahmeVorgabe` des Kerns (Standard: vorn, hoch).
/// Was das Gerät wirklich kann, wird bei `bereitmachen()` bestimmt (`format()`, `moeglichkeiten`).
/// Der Ton der Aufnahme wird, solange aufgenommen wird, an `tonEmpfaenger` weitergegeben (Weg A der Probe).
/// Läuft nur auf einem echten iPhone; im Simulator gibt es `SimulatorKamera`.
final class EchteKamera: NSObject, Kamera, AVCaptureFileOutputRecordingDelegate, AVCaptureAudioDataOutputSampleBufferDelegate,
    @unchecked Sendable {

    /// Wie eine Aufnahme endete.
    struct Ende: Sendable {
        var datei: URL
        var fehler: (any Error)?
    }

    /// Eine laufende Aufnahme.
    private final class Lauf: @unchecked Sendable {
        let ziel: URL
        let beginn = Einmalig<Int?>()
        let ende = Einmalig<Ende>()
        var erstesBildMs = 0
        var startZeit = Zeitpunkt(millisekunden: 0)
        /// Der Abbruch dieser Aufnahme ist schon gemeldet (unter `sperre`).
        var gemeldet = false
        init(ziel: URL) { self.ziel = ziel }
    }

    /// Die Sitzung (für die Vorschau).
    let sitzung = AVCaptureSession()
    private var ordnerWert: URL
    private let warteschlange = DispatchQueue(label: "cutr.kamera.sitzung")
    private let tonWarteschlange = DispatchQueue(label: "cutr.kamera.ton")
    private let filmAusgabe = AVCaptureMovieFileOutput()
    private let tonAusgabe = AVCaptureAudioDataOutput()
    private let uhrMs: @Sendable () -> Int
    /// Welche Kamera und wie das Bild in der Datei steht (E03); gilt ab `bereitmachen()`.
    let vorgabe: AufnahmeVorgabe
    /// G1 (A6/A7): Zebra, Schärfe, Winkel der Vorschau und Satz zur Haltung für die Seite.
    let bildHilfen: BildHilfenQuelle
    /// G1 (A7): Bilder für Zebra und Schärfe (neben der Film-Ausgabe; ohne Platz dafür bleiben die Hilfen leer).
    private let bildAusgabe = AVCaptureVideoDataOutput()
    private let abtaster: BildHilfenAbtaster
    private let sperre = NSLock()

    // Alles unter `sperre`:
    private var lauf: Lauf?
    private var gewaehlt: KameraFormat?
    private var moeglichkeitenText = ""
    private var verloren = 0
    private var empfaengerListe: [AsyncStream<KameraAbbruch>.Continuation] = []
    private var letzteUnterbrechung: KameraAbbruch?
    private var tonWeiter: (@Sendable (CMSampleBuffer) -> Void)?
    private var tonLeitetWeiter = false
    private var beobachter: [any NSObjectProtocol] = []
    /// G1 (A2): die Kamera nach `bereitmachen()` (die Vorschau baut damit den RotationCoordinator).
    private var geraetWert: AVCaptureDevice?
    /// Winkel, mit dem das Bild der Datei aufrecht steht (RotationCoordinator der Vorschau); nil = unbekannt.
    private var geraetWinkelWert: Double?
    /// Die Sitzung soll laufen (zwischen `bereitmachen()` und `beenden()`); nach Unterbrechung oder Fehler startet sie neu.
    private var sollLaufen = false
    /// Quadratischer Sensor (Frontkamera ab iPhone 17): der zuletzt gesetzte Ausschnitt; nil = noch keiner.
    private var ausschnittGesetzt: KameraLage?
    private var ausschnittLaeuft = false
    /// Uhr (ms), zu der der Ausschnitt gesetzt wurde: Erst etwas später zeigen die Bilder sicher den neuen.
    private var ausschnittUm = 0
    /// Der Sensor versteht „hoch/quer“ andersherum als gedacht (gemessen am echten Bild, `ausschnittAnpassen`).
    private var ausschnittVertauscht = false
    private var ausschnittGeprueft = false
    /// Wer die Uhr des ersten Bildes wissen will (die Erkennung legt ihre Wörter danach).
    private var beginnMelder: (@Sendable (Int) -> Void)?

    /// - Parameters:
    ///   - ordner: wohin die Aufnahme geschrieben wird (muss es geben).
    ///   - vorgabe: Seite und Lage (E03, `AufnahmeVorgabe.aus(format:)`); Standard vorn und hoch wie bisher.
    init(ordner: URL, vorgabe: AufnahmeVorgabe = AufnahmeVorgabe(), uhrMs: @escaping @Sendable () -> Int = GeraetWerte.uhrMs) {
        self.ordnerWert = ordner
        self.vorgabe = vorgabe
        self.uhrMs = uhrMs
        let quelle = BildHilfenQuelle(vorgabe: vorgabe)
        self.bildHilfen = quelle
        self.abtaster = BildHilfenAbtaster(quelle: quelle)
        super.init()
        beobachten()
    }

    deinit {
        for b in beobachter { NotificationCenter.default.removeObserver(b) }
    }

    /// Wohin die nächste Aufnahme geschrieben wird.
    func ordnerSetzen(_ neu: URL) {
        sperre.withLock { ordnerWert = neu }
    }

    /// Was das Gerät vorn kann (mehrere Zeilen), nach `bereitmachen()`.
    var moeglichkeiten: String {
        sperre.withLock { moeglichkeitenText }
    }

    /// Die Kamera, sobald sie eingerichtet ist (G1, A2: für den RotationCoordinator der Vorschau).
    var geraet: AVCaptureDevice? {
        sperre.withLock { geraetWert }
    }

    /// G1 (A2): Die Vorschau meldet den Winkel des Geräts für die Aufnahme (`videoRotationAngleForHorizonLevelCapture`).
    /// Mit diesem Winkel steht das Bild der Datei aufrecht; er gilt immer (kein fester Winkel je Lage, siehe `KameraAusrichtung`).
    func geraetWinkelSetzen(_ winkel: Double?) {
        sperre.withLock { geraetWinkelWert = winkel }
    }

    /// Wer den Ton der Aufnahme bekommt (Weg A). Wird nur während einer Aufnahme gerufen, auf der Ton-Warteschlange.
    func tonEmpfaengerSetzen(_ empfaenger: (@Sendable (CMSampleBuffer) -> Void)?) {
        sperre.withLock { tonWeiter = empfaenger }
    }

    /// Bekommt die Uhr (ms), zu der eine Aufnahme wirklich begann.
    func beginnMelderSetzen(_ melder: (@Sendable (Int) -> Void)?) {
        sperre.withLock { beginnMelder = melder }
    }

    // MARK: Hoch oder quer

    /// Der Satz zur Haltung, gerechnet aus den echten Maßen des Bildes; nil, wenn die Datei die Lage des Videos bekommt.
    func haltungHinweis() -> String? {
        guard let winkel = sperre.withLock({ geraetWinkelWert }), let bild = bildHilfen.masse() else { return nil }
        let lage = KameraAusrichtung.bildLage(breite: bild.breite, hoehe: bild.hoehe, winkel: KameraAusrichtung.einrasten(winkel))
        return KameraAusrichtung.hinweis(ziel: vorgabe.lage, bild: lage)
    }

    /// Kameras mit quadratischem Sensor schneiden hoch oder quer selbst aus. So entsteht ein Quer-Video, während das iPhone
    /// aufrecht steht (und der Text lesbar bleibt). Andere Kameras: tut nichts. Nie während einer Aufnahme (sie würde enden).
    func ausschnittAnpassen() {
        guard let geraet = sperre.withLock({ geraetWert }), Self.kannAusschnitt(geraet.activeFormat) else { return }
        let winkel = KameraAusrichtung.einrasten(sperre.withLock { geraetWinkelWert } ?? 0)
        let ziel = KameraAusrichtung.ausschnittLage(ziel: vorgabe.lage, winkel: winkel)
        // Messen statt annehmen: Steht nach dem ersten Setzen das Bild falsch, versteht der Sensor die Lagen andersherum.
        let gemessen = bildHilfen.masse().map { KameraAusrichtung.bildLage(breite: $0.breite, hoehe: $0.hoehe, winkel: 0) }
        let neu: KameraLage? = sperre.withLock {
            guard lauf == nil, !ausschnittLaeuft else { return nil }
            if let gesetzt = ausschnittGesetzt, let gemessen, !ausschnittGeprueft, uhrMs() - ausschnittUm > 800 {
                ausschnittGeprueft = true
                if gemessen != gesetzt {
                    ausschnittVertauscht = true
                    ausschnittGesetzt = nil
                }
            }
            guard ausschnittGesetzt != ziel else { return nil }
            ausschnittLaeuft = true
            return ziel
        }
        guard let neu else { return }
        let vertauscht = sperre.withLock { ausschnittVertauscht }
        let quer = (neu == .quer) != vertauscht
        Task.detached(priority: .userInitiated) { [self] in
            do {
                try geraet.lockForConfiguration()
                // Auch nach einem Fehler wieder freigeben, sonst kann niemand mehr etwas einstellen.
                defer { geraet.unlockForConfiguration() }
                _ = try await geraet.setDynamicAspectRatio(quer ? .ratio16x9 : .ratio9x16)
                bildHilfen.masseVergessen()
                sperre.withLock {
                    ausschnittGesetzt = neu
                    ausschnittUm = uhrMs()
                    ausschnittLaeuft = false
                }
                Protokoll.schreib("kamera", "Ausschnitt \(quer ? "16:9" : "9:16"), Winkel \(winkel), vertauscht \(vertauscht)")
            } catch {
                sperre.withLock {
                    ausschnittGesetzt = neu
                    ausschnittLaeuft = false
                }
                Protokoll.schreib("kamera", "Ausschnitt ging nicht: \(error.localizedDescription)")
            }
        }
    }

    private static func kannAusschnitt(_ format: AVCaptureDevice.Format) -> Bool {
        let kann = format.supportedDynamicAspectRatios
        return kann.contains(.ratio16x9) && kann.contains(.ratio9x16)
    }

    // MARK: Bereitmachen

    /// Fragt die Erlaubnis, wählt das Format und startet die Sitzung (damit die Vorschau läuft). Wirft, wenn etwas fehlt.
    func bereitmachen() async throws {
        let kameraErlaubt = await AVCaptureDevice.requestAccess(for: .video)
        guard kameraErlaubt else { throw KameraFehlerMeldung.keineKamera }
        let mikroErlaubt = await AVAudioApplication.requestRecordPermission()
        guard mikroErlaubt else { throw KameraFehlerMeldung.sonstiges("Das Mikrofon ist nicht erlaubt.") }
        do {
            try AudioSitzung.vorbereiten()
        } catch {
            throw KameraFehlerMeldung.sonstiges("Der Ton ließ sich nicht vorbereiten: \(error.localizedDescription)")
        }
        let beginn = uhrMs()
        do {
            let wahl = try await aufWarteschlange { [self] in try konfigurieren() }
            sperre.withLock {
                gewaehlt = wahl.format
                moeglichkeitenText = wahl.moeglichkeiten
            }
            Protokoll.schreib("kamera", "bereit in \(uhrMs() - beginn) ms · \(wahl.format.breite)×\(wahl.format.hoehe) · \(wahl.format.bildrate) B/s")
        } catch {
            Protokoll.schreib("kamera", "nicht bereit: \(ProbeAblauf.text(error))")
            throw error
        }
    }

    /// Startet die Sitzung wieder, wenn sie laufen soll und steht (nach Anruf, Hintergrund oder einem Fehler der Kamera).
    private func wiederStarten(_ grund: String) {
        warteschlange.async { [self] in
            guard sperre.withLock({ sollLaufen }), !sitzung.isRunning else { return }
            sitzung.startRunning()
            Protokoll.schreib("kamera", "neu gestartet (\(grund)), läuft: \(sitzung.isRunning)")
        }
    }

    /// Hält die Sitzung an (E04: vor dem Wechsel vorn/hinten und wenn die Dreh-Seite zugeht). Danach braucht es ein neues
    /// `bereitmachen()`; eine laufende Aufnahme stoppt vorher die Dreh-Steuerung.
    func beenden() async {
        sperre.withLock { sollLaufen = false }
        _ = try? await aufWarteschlange { [self] in
            if sitzung.isRunning { sitzung.stopRunning() }
        }
    }

    private struct Gewaehlt: Sendable {
        var format: KameraFormat
        var moeglichkeiten: String
    }

    private func aufWarteschlange<T: Sendable>(_ arbeit: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { (fortsetzung: CheckedContinuation<T, any Error>) in
            warteschlange.async {
                do {
                    fortsetzung.resume(returning: try arbeit())
                } catch {
                    fortsetzung.resume(throwing: error)
                }
            }
        }
    }

    /// Läuft auf der Warteschlange der Sitzung.
    private func konfigurieren() throws -> Gewaehlt {
        guard let geraet = Self.kamera(vorgabe.seite) else {
            throw KameraFehlerMeldung.keineKamera
        }
        guard let mikrofon = AVCaptureDevice.default(for: .audio) else {
            throw KameraFehlerMeldung.sonstiges("Es gibt kein Mikrofon.")
        }
        let bildEingang: AVCaptureDeviceInput
        let tonEingang: AVCaptureDeviceInput
        do {
            bildEingang = try AVCaptureDeviceInput(device: geraet)
            tonEingang = try AVCaptureDeviceInput(device: mikrofon)
        } catch {
            throw KameraFehlerMeldung.sonstiges("Die Kamera ließ sich nicht öffnen: \(error.localizedDescription)")
        }

        sitzung.beginConfiguration()
        sitzung.automaticallyConfiguresApplicationAudioSession = false
        // Ein zweites `bereitmachen()` baut neu auf (vorher scheiterte es, weil die alten Eingänge noch steckten).
        for eingang in sitzung.inputs { sitzung.removeInput(eingang) }
        for ausgang in sitzung.outputs { sitzung.removeOutput(ausgang) }
        guard sitzung.canAddInput(bildEingang), sitzung.canAddInput(tonEingang),
              sitzung.canAddOutput(filmAusgabe), sitzung.canAddOutput(tonAusgabe) else {
            sitzung.commitConfiguration()
            throw KameraFehlerMeldung.sonstiges("Die Kamera-Sitzung ließ sich nicht aufbauen.")
        }
        sitzung.addInput(bildEingang)
        sitzung.addInput(tonEingang)
        sitzung.addOutput(filmAusgabe)
        sitzung.addOutput(tonAusgabe)
        tonAusgabe.setSampleBufferDelegate(self, queue: tonWarteschlange)
        // G1 (A7): Bilder für Zebra und Schärfe, wenn die Sitzung Platz dafür hat (sonst bleibt die Aufnahme, wie sie war).
        if sitzung.canAddOutput(bildAusgabe) {
            sitzung.addOutput(bildAusgabe)
            abtaster.einrichten(bildAusgabe)
        }
        sitzung.commitConfiguration()

        // Format wählen: ein Film-Format (16:9 oder mit wählbarem Ausschnitt), das 25 Bilder/s kann.
        let formate = geraet.formats
        let kandidaten: [FormatKandidat] = formate.map { f in
            let groesse = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            let raten = f.videoSupportedFrameRateRanges.map {
                BildrateBereich(von: $0.minFrameRate, bis: $0.maxFrameRate)
            }
            return FormatKandidat(breite: Int(groesse.width), hoehe: Int(groesse.height), raten: raten, ausschnitt: Self.kannAusschnitt(f))
        }
        guard let wahl = FormatWahl.beste(kandidaten) else {
            throw KameraFehlerMeldung.sonstiges("Die Kamera meldet keine Formate.")
        }
        let format = formate[wahl.index]
        do {
            try geraet.lockForConfiguration()
            geraet.activeFormat = format
            let dauer = CMTime(value: 1, timescale: CMTimeScale(wahl.bildrate))
            geraet.activeVideoMinFrameDuration = dauer
            geraet.activeVideoMaxFrameDuration = dauer
            if geraet.isLowLightBoostSupported {
                geraet.automaticallyEnablesLowLightBoostWhenAvailable = false
            }
            geraet.unlockForConfiguration()
        } catch {
            throw KameraFehlerMeldung.sonstiges("Das Format ließ sich nicht einstellen: \(error.localizedDescription)")
        }

        // Codec: HEVC, wenn das Gerät es kann.
        var codec = KameraFormat.zielCodec
        if let verbindung = filmAusgabe.connection(with: .video) {
            if filmAusgabe.availableVideoCodecTypes.contains(.hevc) {
                filmAusgabe.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.hevc], for: verbindung)
            } else {
                codec = "h264"
            }
            // Der Winkel kommt kurz vor jedem Start vom Gerät (`starten`); hier gibt es keinen festen Winkel.
        }

        let breite = kandidaten[wahl.index].breite
        let hoehe = kandidaten[wahl.index].hoehe
        let kamFormat = KameraFormat(
            breite: breite, hoehe: hoehe, bildrate: wahl.bildrate, codec: codec,
            istZiel: FormatWahl.istZiel(breite: breite, hoehe: hoehe, bildrate: wahl.bildrate, codec: codec))
        bildHilfen.formatSetzen(kamFormat)
        sperre.withLock {
            geraetWert = geraet
            sollLaufen = true
            ausschnittGesetzt = nil
            ausschnittVertauscht = false
            ausschnittGeprueft = false
        }
        if !sitzung.isRunning { sitzung.startRunning() }
        Protokoll.schreib("kamera", "\(geraet.localizedName) · Ausschnitt wählbar: \(Self.kannAusschnitt(format)) · Ziel \(vorgabe.lage.rawValue) · läuft: \(sitzung.isRunning)")
        Protokoll.schreib("kamera", "Formate: " + FormatWahl.beschreibung(kandidaten, anzahl: 12).replacingOccurrences(of: "\n", with: " | "))
        return Gewaehlt(format: kamFormat, moeglichkeiten: FormatWahl.beschreibung(kandidaten))
    }

    /// Vorn zuerst die Kamera mit dem quadratischen Sensor (ab iPhone 17, Apple führt sie als Ultraweitwinkel), sonst die normale.
    private static func kamera(_ seite: KameraSeite) -> AVCaptureDevice? {
        switch seite {
        case .vorn:
            return AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        case .hinten:
            return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        }
    }

    // MARK: Kamera

    /// So lange wartet „Start“ auf das erste Bild und „Stopp“ auf die fertige Datei (ms).
    private static let startFristMs = 5000
    private static let stoppFristMs = 8000

    func format() async -> KameraFormat {
        sperre.withLock {
            gewaehlt ?? KameraFormat(breite: 0, hoehe: 0, bildrate: 0, codec: "unbekannt", istZiel: false)
        }
    }

    func starten(dateiname: String) async throws {
        guard KameraDateiname.gueltig(dateiname) else { throw KameraFehlerMeldung.dateinameUngueltig }
        guard sperre.withLock({ gewaehlt != nil }) else { throw KameraFehlerMeldung.keineKamera }
        let ziel = sperre.withLock { ordnerWert }.appendingPathComponent(dateiname)
        guard !FileManager.default.fileExists(atPath: ziel.path) else {
            throw KameraFehlerMeldung.sonstiges("Die Datei \(dateiname) gibt es schon.")
        }
        let neu = Lauf(ziel: ziel)
        let belegt: Bool = sperre.withLock {
            if lauf != nil { return true }
            lauf = neu
            verloren = 0
            letzteUnterbrechung = nil
            return false
        }
        if belegt { throw KameraFehlerMeldung.laeuftSchon }
        let getippt = uhrMs()
        let geraetWinkel = sperre.withLock { geraetWinkelWert }
        warteschlange.async { [self] in
            if !sitzung.isRunning { sitzung.startRunning() }
            // Ohne laufende Verbindung würde `startRecording` die App beenden: lieber ein Fehler mit Satz.
            guard sitzung.isRunning, let verbindung = filmAusgabe.connection(with: .video), verbindung.isActive, verbindung.isEnabled else {
                neu.beginn.setzen(nil)
                neu.ende.setzen(Ende(datei: ziel, fehler: KameraFehlerMeldung.sonstiges("Die Kamera läuft gerade nicht.")))
                return
            }
            if let geraetWinkel {
                let winkel = CGFloat(KameraAusrichtung.einrasten(geraetWinkel))
                if verbindung.isVideoRotationAngleSupported(winkel) { verbindung.videoRotationAngle = winkel }
            }
            filmAusgabe.startRecording(to: ziel, recordingDelegate: self)
        }
        let beginn = await neu.beginn.warten(hoechstensMs: Self.startFristMs)
        if case .some(.some) = beginn {
            Protokoll.schreib("aufnahme", "läuft nach \(uhrMs() - getippt) ms · Winkel \(geraetWinkel.map { String(Int($0)) } ?? "?") · Bild \(bildHilfen.masse().map { "\($0.breite)×\($0.hoehe)" } ?? "?")")
            return
        }
        var grund = "Die Kamera hat nicht geantwortet."
        if beginn != nil, let ende = await neu.ende.warten(hoechstensMs: 1000), let fehler = ende.fehler {
            grund = ProbeAblauf.text(fehler)
        }
        warteschlange.async { [self] in
            if filmAusgabe.isRecording { filmAusgabe.stopRecording() }
        }
        sperre.withLock { if lauf === neu { lauf = nil } }
        Protokoll.schreib("aufnahme", "Start gescheitert nach \(uhrMs() - getippt) ms: \(grund)")
        wiederStarten("nach gescheitertem Start")
        throw KameraFehlerMeldung.sonstiges("Die Aufnahme ließ sich nicht starten: \(grund)")
    }

    func stoppen() async throws -> KameraClip {
        let aktuell: Lauf? = sperre.withLock { lauf }
        guard let aktuell else { throw KameraFehlerMeldung.laeuftNicht }
        warteschlange.async { [self] in
            if filmAusgabe.isRecording { filmAusgabe.stopRecording() }
        }
        let getippt = uhrMs()
        let antwort = await aktuell.ende.warten(hoechstensMs: Self.stoppFristMs)
        sperre.withLock {
            lauf = nil
            tonLeitetWeiter = false
        }
        guard let ende = antwort else {
            Protokoll.schreib("aufnahme", "Stopp ohne Antwort nach \(Self.stoppFristMs) ms")
            throw KameraFehlerMeldung.sonstiges("Die Kamera hat das Ende der Aufnahme nicht gemeldet.")
        }
        Protokoll.schreib("aufnahme", "Stopp nach \(uhrMs() - getippt) ms · Fehler: \(ende.fehler.map { $0.localizedDescription } ?? "keiner")")
        if let fehler = ende.fehler, !Self.trotzdemFertig(fehler) {
            throw KameraFehlerMeldung.sonstiges("Die Aufnahme endete mit einem Fehler: \(fehler.localizedDescription)")
        }
        // G1 (A1): Nur die Dauer lesen (schnell). Die Bilder zu zählen liest die ganze Datei; das läuft danach abseits und
        // meldet verlorene Bilder über `zustand()`, statt „Stopp“ warten zu lassen.
        let dauerS = await Self.dauerLesen(datei: ende.datei) ?? 0
        let bildrate = (await format()).bildrate
        let datei = ende.datei
        Task.detached(priority: .utility) { [weak self] in
            guard let gemessen = await EchteKamera.bilderZaehlen(datei: datei) else { return }
            let fehlend = BilderRechnung.verloren(gezaehlt: gemessen.anzahl, dauerS: gemessen.dauerS, bildrate: bildrate)
            self?.verlorenMelden(fehlend)
        }
        return KameraClip(
            datei: ende.datei, start: aktuell.startZeit, dauerMs: Int((dauerS * 1000).rounded()),
            bildrate: bildrate, erstesBildMs: aktuell.erstesBildMs)
    }

    func zustand() async -> KameraZustand {
        let akku = await MainActor.run { GeraetWerte.akku() }
        let (fehlend, laeuft) = sperre.withLock { (verloren, lauf != nil) }
        return KameraZustand(
            akkuProzent: akku.prozent, laedt: akku.laedt, speicherFreiBytes: GeraetWerte.speicherFreiGemerkt(),
            hitze: GeraetWerte.hitzeJetzt(), verloreneBilder: fehlend, nimmtAuf: laeuft)
    }

    func abbrueche() async -> AsyncStream<KameraAbbruch> {
        let paar = AsyncStream.makeStream(of: KameraAbbruch.self)
        sperre.withLock { empfaengerListe.append(paar.continuation) }
        return paar.stream
    }

    // MARK: Abbrüche

    private func beobachten() {
        let zentrale = NotificationCenter.default
        let unterbrochen = zentrale.addObserver(
            forName: AVCaptureSession.wasInterruptedNotification, object: sitzung, queue: nil
        ) { [weak self] meldung in
            let roh = meldung.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int
            Protokoll.schreib("kamera", "unterbrochen, Grund \(roh.map(String.init) ?? "?")")
            self?.unterbrochen(grundRoh: roh)
        }
        // Danach kommt die Kamera von selbst wieder (vorher blieb sie nach Anruf oder Fehler stehen).
        let vorbei = zentrale.addObserver(
            forName: AVCaptureSession.interruptionEndedNotification, object: sitzung, queue: nil
        ) { [weak self] _ in
            self?.wiederStarten("Unterbrechung vorbei")
        }
        let fehler = zentrale.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification, object: sitzung, queue: nil
        ) { [weak self] meldung in
            let grund = (meldung.userInfo?[AVCaptureSessionErrorKey] as? any Error)?.localizedDescription ?? "unbekannt"
            Protokoll.schreib("kamera", "Fehler der Sitzung: \(grund)")
            self?.wiederStarten("nach Fehler")
        }
        beobachter = [unterbrochen, vorbei, fehler]
    }

    /// Apple-Grund → Abbruch-Grund (Kern).
    static func abbruch(grundRoh: Int?) -> KameraAbbruch {
        guard let roh = grundRoh, let grund = AVCaptureSession.InterruptionReason(rawValue: roh) else { return .anruf }
        switch grund {
        case .videoDeviceNotAvailableInBackground, .videoDeviceNotAvailableWithMultipleForegroundApps:
            return .hintergrund
        case .videoDeviceNotAvailableDueToSystemPressure:
            return .hitze
        case .videoDeviceInUseByAnotherClient, .audioDeviceInUseByAnotherClient:
            return .anruf
        @unknown default:
            return .anruf
        }
    }

    private func unterbrochen(grundRoh: Int?) {
        let grund = Self.abbruch(grundRoh: grundRoh)
        melden(grund)
    }

    private func melden(_ grund: KameraAbbruch) {
        let empfaenger: [AsyncStream<KameraAbbruch>.Continuation] = sperre.withLock {
            letzteUnterbrechung = grund
            guard let aktuell = lauf, !aktuell.gemeldet else { return [] }
            aktuell.gemeldet = true
            return empfaengerListe
        }
        for e in empfaenger { e.yield(grund) }
    }

    /// Ein Fehler beim Beenden, bei dem die Datei trotzdem fertig ist (Speicher voll, Unterbrechung).
    static func trotzdemFertig(_ fehler: any Error) -> Bool {
        let info = (fehler as NSError).userInfo
        return (info[AVErrorRecordingSuccessfullyFinishedKey] as? Bool) == true
    }

    // MARK: Delegates

    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        let aktuell: Lauf? = sperre.withLock {
            tonLeitetWeiter = true
            return lauf
        }
        guard let aktuell else { return }
        aktuell.erstesBildMs = uhrMs()
        aktuell.startZeit = Zeitpunkt(Date())
        sperre.withLock { beginnMelder }?(aktuell.erstesBildMs)
        aktuell.beginn.setzen(aktuell.erstesBildMs)
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: (any Error)?) {
        let aktuell: Lauf? = sperre.withLock {
            tonLeitetWeiter = false
            return lauf
        }
        guard let aktuell else { return }
        aktuell.beginn.setzen(nil)
        aktuell.ende.setzen(Ende(datei: outputFileURL, fehler: error))
        // Endete die Aufnahme von selbst (nicht durch `stoppen`) und ist das noch nicht gemeldet, melden wir den Abbruch.
        if let error, Self.trotzdemFertig(error) {
            let nsFehler = error as NSError
            let empfaenger: [AsyncStream<KameraAbbruch>.Continuation]
            let grund: KameraAbbruch
            if nsFehler.code == AVError.Code.diskFull.rawValue {
                grund = .speicherVoll
            } else {
                grund = sperre.withLock { letzteUnterbrechung } ?? .anruf
            }
            empfaenger = sperre.withLock {
                if aktuell.gemeldet { return [] }
                aktuell.gemeldet = true
                return empfaengerListe
            }
            for e in empfaenger { e.yield(grund) }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let (weiter, leitet): ((@Sendable (CMSampleBuffer) -> Void)?, Bool) = sperre.withLock { (tonWeiter, tonLeitetWeiter) }
        guard leitet, let weiter else { return }
        weiter(sampleBuffer)
    }

    // MARK: Bilder zählen

    /// Verlorene Bilder der letzten Aufnahme; läuft schon die nächste, bleibt deren Wert.
    private func verlorenMelden(_ fehlend: Int) {
        sperre.withLock {
            if lauf == nil { verloren = fehlend }
        }
    }

    /// Die Dauer der fertigen Datei in Sekunden (liest nur den Kopf der Datei).
    static func dauerLesen(datei: URL) async -> Double? {
        let film = AVURLAsset(url: datei)
        guard let dauer = try? await film.load(.duration) else { return nil }
        return dauer.seconds
    }

    /// Zählt die Bilder der fertigen Datei (ohne zu entschlüsseln) und liest die Dauer.
    static func bilderZaehlen(datei: URL) async -> (anzahl: Int, dauerS: Double)? {
        let film = AVURLAsset(url: datei)
        guard let spuren = try? await film.loadTracks(withMediaType: .video), let spur = spuren.first,
              let dauer = try? await film.load(.duration) else { return nil }
        let dauerS = dauer.seconds
        return await withCheckedContinuation { (fortsetzung: CheckedContinuation<(anzahl: Int, dauerS: Double)?, Never>) in
            DispatchQueue.global(qos: .utility).async {
                let anzahl = zaehlenSync(film: film, spur: spur)
                fortsetzung.resume(returning: anzahl.map { (anzahl: $0, dauerS: dauerS) })
            }
        }
    }

    private static func zaehlenSync(film: AVURLAsset, spur: AVAssetTrack) -> Int? {
        guard let leser = try? AVAssetReader(asset: film) else { return nil }
        let ausgabe = AVAssetReaderTrackOutput(track: spur, outputSettings: nil)
        guard leser.canAdd(ausgabe) else { return nil }
        leser.add(ausgabe)
        guard leser.startReading() else { return nil }
        var anzahl = 0
        while let puffer = ausgabe.copyNextSampleBuffer() {
            anzahl += CMSampleBufferGetNumSamples(puffer)
        }
        return anzahl
    }
}
