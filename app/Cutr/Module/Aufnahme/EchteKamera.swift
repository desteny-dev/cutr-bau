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
    /// Welche Kamera und wie das Bild in der Datei steht (E03); gilt ab `bereitmachen()`. Die Seite ändert `seiteWechseln`.
    var vorgabe: AufnahmeVorgabe {
        sperre.withLock { vorgabeWert }
    }
    /// G1 (A6/A7): Zebra, Schärfe, Winkel der Vorschau und Satz zur Haltung für die Seite.
    let bildHilfen: BildHilfenQuelle
    /// G1 (A7): Bilder für Zebra und Schärfe (neben der Film-Ausgabe; ohne Platz dafür bleiben die Hilfen leer).
    private let bildAusgabe = AVCaptureVideoDataOutput()
    private let abtaster: BildHilfenAbtaster
    private let sperre = NSLock()

    // Alles unter `sperre`:
    private var vorgabeWert: AufnahmeVorgabe
    /// Nachtrag KE: Der Bild-Eingang wird gerade getauscht (Seite oder Linse); die Vorschau zeichnet das letzte Bild weich.
    private var wechseltWert = false
    /// Die Bild-Ausgabe (Zebra, Schärfe) steckt in der Sitzung; nur dann lässt sich das erste Bild nach einem Wechsel messen.
    private var bildAusgabeDa = false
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
    /// Auftrag KE: was die Kamera dieser Seite kann, was gerade gilt (zurückgelesen).
    private var faehigkeitenWert: KameraFaehigkeiten?
    private var anpassungWert: KameraAnpassung?
    /// Codecs, die die Film-Ausgabe schon angeboten hat (ProRes nur mit passendem Format).
    private var codecsGesehen: [KameraCodec] = []
    /// Das Video hat schon Clips mit dieser Bildrate (`KameraRegel.festeBildrate`); nil = frei.
    private var festeBildrateWert: Int?
    /// Bekommt jede neue Einstellung (auch aus den Gesten im Bild).
    private var einstellungMelder: (@Sendable (KameraAnpassung) -> Void)?
    /// Auftrag KB: Nur der neueste Zoom zählt. Kommen Finger schneller, als das Gerät setzt, fällt Altes weg, statt sich zu stauen.
    private var zoomWunsch: ZoomWunsch?
    /// Ein Block auf der Warteschlange holt den Wunsch gleich ab (nie mehr als einer).
    private var zoomGeplant = false
    private var zoomZahlen = ZoomZahlen()
    /// Die Zoom-Kapsel: hört jeden Schritt sofort auf dem Haupt-Faden.
    private var zoomHoerer: (@MainActor @Sendable (Double) -> Void)?

    private struct ZoomWunsch {
        /// Was das Bild zeigen soll (0,5 · 1 · 2 …).
        var anzeige: Double
        /// Weich dorthin fahren statt sofort setzen.
        var weich: Bool
        var fertig: Bool
    }

    /// Eine Geste in Zahlen, fürs Protokoll.
    private struct ZoomZahlen {
        var finger = 0
        var gesetzt = 0
        var laengstesMs = 0.0
    }

    /// - Parameters:
    ///   - ordner: wohin die Aufnahme geschrieben wird (muss es geben).
    ///   - vorgabe: Seite und Lage (E03, `AufnahmeVorgabe.aus(format:)`); Standard vorn und hoch wie bisher.
    init(ordner: URL, vorgabe: AufnahmeVorgabe = AufnahmeVorgabe(), uhrMs: @escaping @Sendable () -> Int = GeraetWerte.uhrMs) {
        self.ordnerWert = ordner
        self.vorgabeWert = vorgabe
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
        guard let geraet = sperre.withLock({ geraetWert }), KameraGeraete.kannAusschnitt(geraet.activeFormat) else { return }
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

    // MARK: Bereitmachen

    /// Fragt die Erlaubnis, wählt das Format und startet die Sitzung (damit die Vorschau läuft). Wirft, wenn etwas fehlt.
    func bereitmachen() async throws {
        let auf = uhrMs()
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
        let vorbereitet = beginn - auf
        // Auftrag KE: die zuletzt gewählte Einstellung dieser Seite (ohne Zoom und Festgehaltenes); nichts gemerkt = Standard.
        let gemerkt = KameraRegel.lesen(UserDefaults.standard.data(forKey: KameraRegel.speicherSchluessel(vorgabe.seite)))
        let wunsch = gemerkt.map { KameraRegel.gemerkt($0) }
        do {
            let wahl = try await aufWarteschlange { [self] in try konfigurieren(wunsch: wunsch, geaendert: nil) }
            sperre.withLock {
                gewaehlt = wahl.format
                moeglichkeitenText = wahl.moeglichkeiten
            }
            einstellungMelden(wahl.anpassung)
            // Nachtrag KE: wo die Zeit beim Öffnen bleibt (Erlaubnis und Ton, dann Sitzung bis „läuft“).
            Protokoll.schreib("kamera", "bereit in \(uhrMs() - beginn) ms (Erlaubnis und Ton vorher \(vorbereitet) ms) · \(wahl.format.breite)×\(wahl.format.hoehe) · \(wahl.format.bildrate) B/s")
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

    /// Hält die Sitzung an (wenn die Dreh-Seite zugeht; vorn/hinten wechselt `seiteWechseln` ohne Anhalten). Danach braucht es
    /// ein neues `bereitmachen()`; eine laufende Aufnahme stoppt vorher die Dreh-Steuerung.
    func beenden() async {
        sperre.withLock { sollLaufen = false }
        _ = try? await aufWarteschlange { [self] in
            if sitzung.isRunning { sitzung.stopRunning() }
        }
    }

    // MARK: Wechsel (Nachtrag KE)

    /// Meldet sich, wenn ein Wechsel beginnt oder endet (auf dem Haupt-Faden; `object` ist die Kamera).
    static let wechselNachricht = Notification.Name("cutr.kamera.wechsel")

    /// Der Bild-Eingang wird gerade getauscht: Die Vorschau zeichnet das letzte Bild weich, bis das neue da ist.
    var wechselt: Bool {
        sperre.withLock { wechseltWert }
    }

    private func wechselSetzen(_ an: Bool) {
        sperre.withLock { wechseltWert = an }
        DispatchQueue.main.async { [self] in
            NotificationCenter.default.post(name: Self.wechselNachricht, object: self)
        }
    }

    /// So lange wartet ein Wechsel höchstens auf das erste Bild der neuen Kamera (ms).
    private static let wechselBildFristMs = 1500

    /// Nachtrag KE: vorn oder hinten in derselben Sitzung. Nur der Bild-Eingang wird getauscht (Format und Bildrate nach der
    /// gemerkten Wahl dieser Seite); Mikrofon, Ausgaben, Zuhörer und Vorschau bleiben stehen. Nie während einer Aufnahme
    /// (dann geschieht nichts). Die Zeit bis zum ersten Bild der neuen Kamera steht im Protokoll.
    func seiteWechseln(_ seite: KameraSeite) async throws {
        let beginn = uhrMs()
        guard sperre.withLock({ lauf == nil && vorgabeWert.seite != seite }) else { return }
        wechselSetzen(true)
        defer { wechselSetzen(false) }
        let gemerkt = KameraRegel.lesen(UserDefaults.standard.data(forKey: KameraRegel.speicherSchluessel(seite)))
        let wunsch = gemerkt.map { KameraRegel.gemerkt($0) }
        // Prüfen und Tauschen in einem Schritt auf der Warteschlange: Ein Start dazwischen kann nicht durchrutschen.
        let ergebnis: (wahl: Gewaehlt, alt: KameraSeite)? = try await aufWarteschlange { [self] in
            let alt: KameraSeite? = sperre.withLock {
                guard lauf == nil, vorgabeWert.seite != seite else { return nil }
                let vorher = vorgabeWert.seite
                vorgabeWert.seite = seite
                return vorher
            }
            guard let alt else { return nil }
            bildHilfen.seiteSetzen(seite)
            do {
                return (try konfigurieren(wunsch: wunsch, geaendert: nil), alt)
            } catch {
                sperre.withLock { vorgabeWert.seite = alt }
                bildHilfen.seiteSetzen(alt)
                Protokoll.schreib("kamera", "Fehler: Wechsel nach \(seite.rawValue) ging nicht: \(ProbeAblauf.text(error))")
                throw error
            }
        }
        guard let ergebnis else { return }
        sperre.withLock {
            gewaehlt = ergebnis.wahl.format
            moeglichkeitenText = ergebnis.wahl.moeglichkeiten
        }
        let eingerichtet = uhrMs() - beginn
        let bildDa = await bildAbwarten()
        Protokoll.schreib("kamera", "Wechsel in \(uhrMs() - beginn) ms · \(ergebnis.alt.rawValue) → \(seite.rawValue) · Sitzung \(eingerichtet) ms"
            + (bildDa ? "" : " · erstes Bild nicht gemessen"))
        einstellungMelden(ergebnis.wahl.anpassung)
    }

    /// Wartet (mit Frist), bis die neue Kamera ihr erstes Bild geliefert hat (gemessen an der Bild-Ausgabe der Bildhilfen).
    private func bildAbwarten() async -> Bool {
        guard sperre.withLock({ bildAusgabeDa }) else { return false }
        let ende = uhrMs() + Self.wechselBildFristMs
        while uhrMs() < ende {
            if bildHilfen.masse() != nil { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    private struct Gewaehlt: Sendable {
        var format: KameraFormat
        var moeglichkeiten: String
        /// Auftrag KE: was jetzt gilt (vom Gerät zurückgelesen) und was sich dabei angepasst hat.
        var anpassung: KameraAnpassung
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

    /// Läuft auf der Warteschlange der Sitzung. Baut die Sitzung für die Linse der Einstellung auf (Auftrag KE: nach der
    /// Regel des Kerns angepasst an das, was diese Kamera kann) und liest zurück, was das Gerät wirklich nimmt.
    /// - Parameter wunsch: nil = Standard (4K · 25 · HEVC, alles automatisch).
    private func konfigurieren(wunsch: KameraEinstellung?, geaendert: KameraFeld?) throws -> Gewaehlt {
        let linsen = KameraGeraete.linsen(vorgabe.seite)
        guard !linsen.isEmpty else { throw KameraFehlerMeldung.keineKamera }
        let (gesehen, feste) = sperre.withLock { (codecsGesehen, festeBildrateWert) }
        let engste = linsen.filter { $0.verbund == nil }.compactMap { $0.faktor }.max()
        var faehig = KameraFaehigkeiten(
            seite: vorgabe.seite, linsen: linsen.map { KameraGeraete.faehigkeit($0, engste: engste) },
            codecs: gesehen.isEmpty ? [.hevc, .h264] : gesehen)
        let start = wunsch ?? KameraRegel.standard(faehig).einstellung
        let wahl = KameraRegel.anpassen(start, an: faehig, geaendert: geaendert, festeBildrate: feste)
        guard let li = wahl.linsenIndex, let fi = wahl.formatIndex, li < linsen.count,
              fi < linsen[li].geraet.formats.count else {
            throw KameraFehlerMeldung.sonstiges("Die Kamera meldet keine Formate.")
        }
        let geraet = linsen[li].geraet
        // Ein neues Gerät hat die Szene noch nicht gesehen: Festgehaltenes regelt dort erst neu. Der Zoom bleibt (Auftrag KB).
        let ziel = KameraRegel.losgelassen(wahl.einstellung)
        let zoom = KameraRegel.geraeteZoom(anzeige: KameraRegel.anzeige(ziel, faehig), faehig.linsen[li], faehig)
        let bildEingang: AVCaptureDeviceInput
        do {
            bildEingang = try AVCaptureDeviceInput(device: geraet)
        } catch {
            throw KameraFehlerMeldung.sonstiges("Die Kamera ließ sich nicht öffnen: \(error.localizedDescription)")
        }
        // Nachtrag KE: eine Sitzung für den ganzen Besuch der Dreh-Seite. Beim Wechsel (Seite, Linse) wird nur der Bild-Eingang
        // getauscht; Mikrofon, Ausgaben und Vorschau bleiben stehen. Alles in einer Konfiguration, damit das Gerät nur einmal
        // umschaltet (Format, Bildrate und Farbe werden vor dem Abschluss gesetzt).
        let tonDa = sitzung.inputs.contains { ($0 as? AVCaptureDeviceInput)?.device.hasMediaType(.audio) == true }
        var tonEingang: AVCaptureDeviceInput?
        if !tonDa {
            guard let mikrofon = AVCaptureDevice.default(for: .audio) else {
                throw KameraFehlerMeldung.sonstiges("Es gibt kein Mikrofon.")
            }
            do {
                tonEingang = try AVCaptureDeviceInput(device: mikrofon)
            } catch {
                throw KameraFehlerMeldung.sonstiges("Das Mikrofon ließ sich nicht öffnen: \(error.localizedDescription)")
            }
        }
        let format = geraet.formats[fi]

        sitzung.beginConfiguration()
        sitzung.automaticallyConfiguresApplicationAudioSession = false
        // Auftrag KE: den Farbraum (SDR, HDR, Log) setzt die App selbst; sonst stellt die Sitzung ihn beim Format zurück.
        sitzung.automaticallyConfiguresCaptureDeviceForWideColor = false
        let alteBilder = sitzung.inputs.filter { ($0 as? AVCaptureDeviceInput)?.device.hasMediaType(.audio) != true }
        for eingang in alteBilder { sitzung.removeInput(eingang) }
        // Geht etwas nicht: die alte Kamera wieder hinein (lieber das alte Bild als keines; Gerät und Einstellung bleiben
        // dann die alten), Konfiguration abschließen.
        func zurueck() {
            if sitzung.inputs.contains(bildEingang) { sitzung.removeInput(bildEingang) }
            for eingang in alteBilder where sitzung.canAddInput(eingang) { sitzung.addInput(eingang) }
            if sitzung.outputs.contains(bildAusgabe) { abtaster.einrichten(bildAusgabe) }
            sitzung.commitConfiguration()
        }
        guard sitzung.canAddInput(bildEingang), tonEingang.map({ sitzung.canAddInput($0) }) ?? true else {
            zurueck()
            throw KameraFehlerMeldung.sonstiges("Die Kamera-Sitzung ließ sich nicht aufbauen.")
        }
        sitzung.addInput(bildEingang)
        if let tonEingang { sitzung.addInput(tonEingang) }
        for ausgang in [filmAusgabe, tonAusgabe] as [AVCaptureOutput] where !sitzung.outputs.contains(ausgang) {
            guard sitzung.canAddOutput(ausgang) else {
                zurueck()
                throw KameraFehlerMeldung.sonstiges("Die Kamera-Sitzung ließ sich nicht aufbauen.")
            }
            sitzung.addOutput(ausgang)
        }
        tonAusgabe.setSampleBufferDelegate(self, queue: tonWarteschlange)
        // G1 (A7): Bilder für Zebra und Schärfe, wenn die Sitzung Platz dafür hat (sonst bleibt die Aufnahme, wie sie war).
        // Die Verbindung ist mit dem neuen Eingang neu: darum jedes Mal einrichten (ungedreht, ungespiegelt).
        if !sitzung.outputs.contains(bildAusgabe), sitzung.canAddOutput(bildAusgabe) {
            sitzung.addOutput(bildAusgabe)
        }
        let mitBildAusgabe = sitzung.outputs.contains(bildAusgabe)
        if mitBildAusgabe { abtaster.einrichten(bildAusgabe) }
        // Format, Bildrate und Farbe aus der Wahl des Kerns (Standard: ein Film-Format mit 25 Bildern/s), dann Zoom,
        // Belichtung, Weißabgleich und Fokus.
        do {
            try geraet.lockForConfiguration()
            defer { geraet.unlockForConfiguration() }
            try KameraGeraete.formatSetzen(geraet, format: format, bildrate: ziel.bildrate, farbe: ziel.farbe)
            KameraGeraete.linsenRuhig(geraet)
            KameraGeraete.liveSetzen(geraet, ziel, zoom: zoom, felder: KameraFeld.allCases.filter { $0.waehrendAufnahme })
        } catch {
            zurueck()
            Protokoll.schreib("kamera", "Fehler: Format ging nicht: \(error.localizedDescription)")
            throw KameraFehlerMeldung.sonstiges("Das Format ließ sich nicht einstellen: \(error.localizedDescription)")
        }
        sitzung.commitConfiguration()

        // Codec und Stabilisierung (HEVC, wenn das Gerät es kann). Der Winkel kommt kurz vor jedem Start vom Gerät (`starten`).
        KameraGeraete.ausgabeSetzen(filmAusgabe, codec: ziel.codec, stabilisierung: ziel.stabilisierung)
        faehig.codecs = Self.dazu(faehig.codecs, KameraGeraete.codecs(filmAusgabe))
        let ist = KameraGeraete.ruecklesen(geraet, filmAusgabe, wunsch: ziel)
        let anpassung = Self.mitZoom(Self.ergebnis(wahl, ziel: ziel, ist: ist.einstellung), geraet, faehig)
        bildHilfen.formatSetzen(ist.format)
        bildHilfen.vergroesserungSetzen(anpassung.einstellung.zoom)
        // Neue Kamera: Die Maße misst erst ihr erstes Bild (daran sieht `seiteWechseln` auch, dass das Bild da ist).
        bildHilfen.masseVergessen()
        sperre.withLock {
            geraetWert = geraet
            faehigkeitenWert = faehig
            anpassungWert = anpassung
            codecsGesehen = faehig.codecs
            sollLaufen = true
            bildAusgabeDa = mitBildAusgabe
            ausschnittGesetzt = nil
            ausschnittVertauscht = false
            ausschnittGeprueft = false
        }
        if !sitzung.isRunning { sitzung.startRunning() }
        let kandidaten = faehig.linsen[li].formate.map { $0.kandidat }
        Protokoll.schreib("kamera", "\(geraet.localizedName) · Ausschnitt wählbar: \(KameraGeraete.kannAusschnitt(format)) · Ziel \(vorgabe.lage.rawValue) · läuft: \(sitzung.isRunning)")
        if let verbund = linsen.first(where: { $0.verbund != nil }) {
            let schwellen = verbund.geraet.virtualDeviceSwitchOverVideoZoomFactors.map { "\($0)" }.joined(separator: ", ")
            Protokoll.schreib("kamera", "Verbund: \(verbund.geraet.localizedName) · Anzeige = Zoom × \(verbund.faktor ?? 1) · wechselt bei \(schwellen) · Linsenwechsel \(verbund.geraet.activePrimaryConstituentDeviceSwitchingBehavior.rawValue)")
        }
        Protokoll.schreib("kamera", "Formate: " + FormatWahl.beschreibung(kandidaten, anzahl: 12).replacingOccurrences(of: "\n", with: " | "))
        Protokoll.schreib("kamera", "Einstellung: " + KameraRegel.protokoll(anpassung.einstellung, seite: vorgabe.seite)
            + (KameraRegel.hinweis(anpassung, faehig).map { " · " + $0 } ?? ""))
        return Gewaehlt(format: ist.format, moeglichkeiten: FormatWahl.beschreibung(kandidaten), anpassung: anpassung)
    }

    /// Liste `alt` mit den neuen Einträgen aus `neu` dahinter.
    private static func dazu(_ alt: [KameraCodec], _ neu: [KameraCodec]) -> [KameraCodec] {
        alt + neu.filter { !alt.contains($0) }
    }

    /// Was nach dem Setzen gilt: die zurückgelesene Einstellung; angepasst ist, was die Regel geändert hat und was das Gerät
    /// anders genommen hat als gewünscht.
    private static func ergebnis(_ wahl: KameraAnpassung, ziel: KameraEinstellung, ist: KameraEinstellung) -> KameraAnpassung {
        var angepasst = wahl.angepasst
        for feld in KameraRegel.unterschiede(ziel, ist, ausser: nil) where !angepasst.contains(feld) {
            angepasst.append(feld)
        }
        return KameraAnpassung(
            einstellung: ist, angepasst: angepasst, linsenIndex: wahl.linsenIndex, formatIndex: wahl.formatIndex)
    }

    /// Was das Bild wirklich zeigt: Steht das Gerät woanders als gewünscht (Grenze des Formats), gilt das Gerät. Während einer
    /// weichen Fahrt gilt ihr Ziel.
    private static func mitZoom(_ a: KameraAnpassung, _ geraet: AVCaptureDevice, _ f: KameraFaehigkeiten) -> KameraAnpassung {
        guard let g = f.geraet(a), !geraet.isRampingVideoZoom else { return a }
        let ist = KameraRegel.faktor(g, f) * Double(geraet.videoZoomFactor)
        guard abs(ist - KameraRegel.anzeige(a.einstellung, f)) > 0.01 else { return a }
        return KameraRegel.zoomen(a, auf: ist, f)
    }

    // MARK: Einstellungen (Auftrag KE)

    /// Was die Kamera dieser Seite kann (nach `bereitmachen()`).
    var faehigkeiten: KameraFaehigkeiten? {
        sperre.withLock { faehigkeitenWert }
    }

    /// Was gerade gilt (vom Gerät zurückgelesen) und was sich zuletzt angepasst hat.
    var anpassung: KameraAnpassung? {
        sperre.withLock { anpassungWert }
    }

    var aufnahmeLaeuft: Bool {
        sperre.withLock { lauf != nil }
    }

    /// Bekommt jede neue Einstellung (Blatt, Tippen und Zoom im Bild), auf der Warteschlange der Kamera.
    func einstellungMelderSetzen(_ melder: (@Sendable (KameraAnpassung) -> Void)?) {
        sperre.withLock { einstellungMelder = melder }
    }

    private func einstellungMelden(_ anpassung: KameraAnpassung) {
        sperre.withLock { einstellungMelder }?(anpassung)
    }

    /// Eine Wahl aus dem Blatt: passt sie nach der Regel des Kerns an (`geaendert` gilt zuerst), setzt sie, liest zurück,
    /// merkt sie für diese Seite und meldet das Ergebnis. Während einer Aufnahme gilt nur, was sie nicht beendet.
    @discardableResult
    func einstellen(_ wunsch: KameraEinstellung, geaendert: KameraFeld?) async -> KameraAnpassung? {
        await umstellenAbseits { [self] in try umstellen(wunsch, geaendert: geaendert, punkt: nil, merken: true) }
    }


    /// Das Video hat schon Clips mit dieser Bildrate (oder nil = frei). Weicht die Kamera ab, stellt sie sich um (nicht
    /// während einer Aufnahme; das gemerkte bleibt die eigene Wahl).
    @discardableResult
    func festeBildrateSetzen(_ rate: Int?) async -> KameraAnpassung? {
        let alt: Int? = sperre.withLock {
            let vorher = festeBildrateWert
            festeBildrateWert = rate
            return vorher
        }
        guard rate != alt, let rate, let jetzt = anpassung?.einstellung, jetzt.bildrate != rate else { return nil }
        Protokoll.schreib("kamera", "Bildrate fest: \(rate) B/s (das Video hat schon Clips)")
        return await umstellenAbseits { [self] in try umstellen(jetzt, geaendert: nil, punkt: nil, merken: false) }
    }

    /// Tippen ins Bild: Fokus und Belichtung auf die Stelle (`punkt` in Sensor-Lage, 0…1); `halten` = langes Drücken.
    func punktSetzen(_ punkt: CGPoint, halten: Bool) {
        Task { [self] in
            _ = await umstellenAbseits { [self] in
                guard let jetzt = sperre.withLock({ anpassungWert?.einstellung }) else { return nil }
                return try umstellen(KameraRegel.tippen(jetzt, halten: halten), geaendert: nil, punkt: punkt, merken: false)
            }
        }
    }

    /// Nach einem Tipp hat sich das Bild stark geändert (das iPhone wurde bewegt): Fokus und Belichtung regeln wieder auf die
    /// Mitte. Nicht während der Aufnahme und nicht, solange etwas gehalten wird oder von Hand steht.
    private func szeneNeu(_ geraet: ObjectIdentifier?) {
        warteschlange.async { [self] in
            let (jetzt, laeuft, aktuell) = sperre.withLock { (anpassungWert?.einstellung, lauf != nil, geraetWert) }
            guard let jetzt, let aktuell, ObjectIdentifier(aktuell) == geraet, !laeuft, jetzt.fokus == .auto else { return }
            guard (try? aktuell.lockForConfiguration()) != nil else { return }
            defer { aktuell.unlockForConfiguration() }
            aktuell.isSubjectAreaChangeMonitoringEnabled = false
            let regelt = jetzt.belichtung == .auto
            KameraGeraete.punktSetzen(aktuell, CGPoint(x: 0.5, y: 0.5), belichtung: regelt)
            KameraGeraete.liveSetzen(aktuell, jetzt, zoom: 1, felder: regelt ? [.belichtung, .fokus] : [.fokus])
        }
    }

    // MARK: Zoom (Auftrag KB)

    /// Die Kapsel hört jeden Schritt des Zooms (Anzeige), sofort und auf dem Haupt-Faden.
    func zoomHoererSetzen(_ hoerer: (@MainActor @Sendable (Double) -> Void)?) {
        sperre.withLock { zoomHoerer = hoerer }
    }

    /// Eine Zoom-Geste beginnt: was das Bild in diesem Augenblick wirklich zeigt (auch mitten in einer Fahrt); nil = keine Kamera.
    @MainActor
    func zoomAnfangen() -> Double? {
        let (faehig, jetzt, geraet) = sperre.withLock { (faehigkeitenWert, anpassungWert, geraetWert) }
        guard let faehig, let jetzt, let geraet, let g = faehig.geraet(jetzt) else { return nil }
        sperre.withLock { zoomZahlen = ZoomZahlen() }
        BildZaehler.beginnt("Zoom Kamera")
        return KameraRegel.faktor(g, faehig) * Double(geraet.videoZoomFactor)
    }

    /// Zoom auf eine Anzeige, während der Geste viele Male je Sekunde. Auf dem Haupt-Faden wird nur gemerkt und die Kapsel
    /// nachgeführt; das Gerät setzt abseits, immer den neuesten Wert. Geht auch während der Aufnahme.
    /// - Parameters:
    ///   - weich: das Gerät fährt dorthin (Tipp auf eine Zahl) statt zu springen.
    ///   - fertig: die Geste ist vorbei: melden und festhalten.
    /// - Returns: die Anzeige in den Grenzen des Geräts.
    @MainActor
    @discardableResult
    func zoomen(auf anzeige: Double, weich: Bool = false, fertig: Bool) -> Double {
        let (faehig, jetzt) = sperre.withLock { (faehigkeitenWert, anpassungWert) }
        guard let faehig, let jetzt else { return anzeige }
        let ziel = KameraRegel.anzeige(KameraRegel.zoomen(jetzt, auf: anzeige, faehig).einstellung, faehig)
        if weich {
            sperre.withLock { zoomZahlen = ZoomZahlen() }
            BildZaehler.beginnt("Zoom Sprung")
        }
        let (planen, hoerer) = sperre.withLock {
            zoomWunsch = ZoomWunsch(anzeige: ziel, weich: weich, fertig: fertig)
            zoomZahlen.finger += 1
            let neu = !zoomGeplant
            zoomGeplant = true
            return (neu, zoomHoerer)
        }
        hoerer?(ziel)
        if planen { warteschlange.async { [self] in zoomAbholen() } }
        if weich {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(KameraRegel.sprungDauerS + 0.05))
                if BildZaehler.jetzt == "Zoom Sprung" { BildZaehler.endet() }
            }
        } else if fertig, BildZaehler.jetzt == "Zoom Kamera" {
            BildZaehler.endet()
        }
        return ziel
    }

    /// Auf der Warteschlange: setzt den neuesten Wunsch.
    private func zoomAbholen() {
        let (wunsch, faehig, alt, geraet) = sperre.withLock {
            let w = zoomWunsch
            zoomWunsch = nil
            zoomGeplant = false
            return (w, faehigkeitenWert, anpassungWert, geraetWert)
        }
        guard let wunsch, let faehig, let alt, let geraet, let g = faehig.geraet(alt) else { return }
        var neu = KameraRegel.zoomen(alt, auf: wunsch.anzeige, faehig)
        neu.angepasst = []
        let ziel = KameraRegel.geraeteZoom(anzeige: wunsch.anzeige, g, faehig)
        let beginn = DispatchTime.now().uptimeNanoseconds
        do {
            try geraet.lockForConfiguration()
            let rate = wunsch.weich ? KameraRegel.sprungRate(von: Double(geraet.videoZoomFactor), nach: ziel) : nil
            KameraGeraete.zoomSetzen(geraet, auf: ziel, rate: rate)
            geraet.unlockForConfiguration()
        } catch {
            Protokoll.schreib("kamera", "Fehler: Zoom ging nicht: \(error.localizedDescription)")
            return
        }
        let ms = Double(DispatchTime.now().uptimeNanoseconds - beginn) / 1_000_000
        bildHilfen.vergroesserungSetzen(neu.einstellung.zoom)
        let zahlen = sperre.withLock {
            anpassungWert = neu
            zoomZahlen.gesetzt += 1
            zoomZahlen.laengstesMs = max(zoomZahlen.laengstesMs, ms)
            return zoomZahlen
        }
        guard wunsch.fertig else { return }
        Protokoll.schreib("kamera", "Zoom \(KameraRegel.zoomWort(neu.einstellung, faehig)) · Finger \(zahlen.finger), gesetzt \(zahlen.gesetzt), längstes Setzen \(Int(zahlen.laengstesMs.rounded(.up))) ms")
        einstellungMelden(neu)
    }

    /// Führt eine Umstellung auf der Warteschlange aus; ein Fehler der Kamera wird festgehalten (dann bleibt alles, wie es war).
    private func umstellenAbseits(_ arbeit: @escaping @Sendable () throws -> KameraAnpassung?) async -> KameraAnpassung? {
        do {
            return try await aufWarteschlange(arbeit)
        } catch {
            Protokoll.schreib("kamera", "Fehler: Einstellung ging nicht: \(ProbeAblauf.text(error))")
            return nil
        }
    }

    /// Läuft auf der Warteschlange der Sitzung. Andere Linse: Sitzung neu aufbauen; anderes Format, Bildrate, Farbe,
    /// Stabilisierung oder Codec: nur ohne laufende Aufnahme (sie würde sonst enden); Zoom, Belichtung, Weißabgleich und
    /// Fokus: sofort. Danach zurücklesen, was das Gerät wirklich tut.
    private func umstellen(_ wunsch: KameraEinstellung, geaendert: KameraFeld?, punkt: CGPoint?,
                           merken: Bool) throws -> KameraAnpassung? {
        let (faehigJetzt, altJetzt, laeuft, feste, geraetJetzt) = sperre.withLock {
            (faehigkeitenWert, anpassungWert, lauf != nil, festeBildrateWert, geraetWert)
        }
        guard var faehig = faehigJetzt, let alt = altJetzt, let geraet = geraetJetzt else { return nil }
        let jetzt = alt.einstellung
        let verbund = faehig.geraet(alt)?.istVerbund ?? false
        // Der Zoom gehört der Geste: Kommt die Wahl aus dem Blatt, gilt, was das Bild jetzt zeigt, nicht was es beim Öffnen zeigte.
        var gewuenscht = wunsch
        if geaendert != .linse, geaendert != .zoom {
            gewuenscht.linse = jetzt.linse
            gewuenscht.zoom = jetzt.zoom
        }
        let erlaubt = KameraRegel.zulassen(gewuenscht, jetzt: jetzt, aufnahmeLaeuft: laeuft, verbund: verbund)
        let abgelehnt = KameraRegel.unterschiede(erlaubt, gewuenscht, ausser: nil)
        if !abgelehnt.isEmpty {
            Protokoll.schreib("kamera", "Während der Aufnahme nicht: " + abgelehnt.map { $0.rawValue }.joined(separator: ", "))
        }
        let wahl = KameraRegel.anpassen(erlaubt, an: faehig, geaendert: geaendert, festeBildrate: laeuft ? nil : feste,
                                        halten: laeuft ? alt.linsenIndex : nil)
        // Während der Aufnahme bleiben Gerät und Format, auch wenn die Regel anders wählen würde.
        var plan = wahl
        plan.einstellung = KameraRegel.zulassen(wahl.einstellung, jetzt: jetzt, aufnahmeLaeuft: laeuft, verbund: verbund)
        if laeuft {
            plan.linsenIndex = alt.linsenIndex
            plan.formatIndex = alt.formatIndex
        }
        let ziel = plan.einstellung
        let schritt = KameraRegel.umstellung(von: alt, zu: plan)
        let anzeige = KameraRegel.anzeige(ziel, faehig)
        let zoom = faehig.geraet(plan).map { KameraRegel.geraeteZoom(anzeige: anzeige, $0, faehig) } ?? 1

        if schritt.linse {
            let beginn = uhrMs()
            wechselSetzen(true)
            defer { wechselSetzen(false) }
            let neu = try konfigurieren(wunsch: ziel, geaendert: geaendert)
            Protokoll.schreib("kamera", "Wechsel in \(uhrMs() - beginn) ms · Linse \(jetzt.linse.rawValue) → \(neu.anpassung.einstellung.linse.rawValue)")
            var ergebnis = neu.anpassung
            for feld in wahl.angepasst where !ergebnis.angepasst.contains(feld) { ergebnis.angepasst.append(feld) }
            // Der Tipp ins Bild hat das Gerät gewechselt (Fokus stand von Hand): Es zeigt dasselbe Bild, die Stelle gilt weiter.
            if let punkt, let neuesGeraet = sperre.withLock({ geraetWert }) {
                ergebnis.einstellung.fokus = ziel.fokus
                ergebnis.einstellung.belichtung = ziel.belichtung
                ergebnis.angepasst = []
                try neuesGeraet.lockForConfiguration()
                Self.stelleSetzen(neuesGeraet, punkt, ergebnis.einstellung)
                neuesGeraet.unlockForConfiguration()
            }
            sperre.withLock {
                gewaehlt = neu.format
                moeglichkeitenText = neu.moeglichkeiten
                anpassungWert = ergebnis
            }
            bildHilfen.masseVergessen()
            abschliessen(ergebnis, merken: merken)
            return ergebnis
        }

        do {
            try geraet.lockForConfiguration()
            defer { geraet.unlockForConfiguration() }
            if schritt.format, let fi = wahl.formatIndex, fi < geraet.formats.count {
                let format = geraet.formats[fi]
                if geraet.activeFormat != format || jetzt.bildrate != ziel.bildrate || jetzt.farbe != ziel.farbe {
                    try KameraGeraete.formatSetzen(geraet, format: format, bildrate: ziel.bildrate, farbe: ziel.farbe)
                    KameraGeraete.linsenRuhig(geraet)
                    KameraGeraete.liveSetzen(geraet, ziel, zoom: zoom, felder: KameraFeld.allCases.filter { $0.waehrendAufnahme })
                } else if !schritt.live.isEmpty {
                    KameraGeraete.liveSetzen(geraet, ziel, zoom: zoom, felder: schritt.live)
                }
            } else if !schritt.live.isEmpty {
                KameraGeraete.liveSetzen(geraet, ziel, zoom: zoom, felder: schritt.live)
            }
            if let punkt {
                Self.stelleSetzen(geraet, punkt, ziel)
            } else {
                // Wieder Auto aus dem Blatt: regeln auf die Mitte des Bildes.
                let wieder = [KameraFeld.belichtung, .fokus].filter {
                    KameraRegel.automatik($0, ziel) == .auto && KameraRegel.automatik($0, jetzt) != .auto
                }
                if !wieder.isEmpty {
                    KameraGeraete.punktSetzen(geraet, CGPoint(x: 0.5, y: 0.5), belichtung: wieder.contains(.belichtung))
                    KameraGeraete.liveSetzen(geraet, ziel, zoom: zoom, felder: wieder)
                }
            }
        } catch {
            Protokoll.schreib("kamera", "Fehler: Umstellen ging nicht: \(error.localizedDescription)")
            throw error
        }
        if schritt.format {
            KameraGeraete.ausgabeSetzen(filmAusgabe, codec: ziel.codec, stabilisierung: ziel.stabilisierung)
            faehig.codecs = Self.dazu(faehig.codecs, KameraGeraete.codecs(filmAusgabe))
        }
        let ist = KameraGeraete.ruecklesen(geraet, filmAusgabe, wunsch: ziel)
        var ergebnis = Self.mitZoom(Self.ergebnis(plan, ziel: ziel, ist: ist.einstellung), geraet, faehig)
        bildHilfen.vergroesserungSetzen(ergebnis.einstellung.zoom)
        // Tippen ins Bild ist keine Anpassung (Fokus und Belichtung folgen dem Finger).
        if punkt != nil { ergebnis.angepasst = [] }
        sperre.withLock {
            anpassungWert = ergebnis
            faehigkeitenWert = faehig
            codecsGesehen = faehig.codecs
            if schritt.format {
                gewaehlt = ist.format
                // Ein neues Format setzt den Ausschnitt des quadratischen Sensors zurück: neu setzen und neu messen.
                ausschnittGesetzt = nil
                ausschnittGeprueft = false
            }
        }
        if schritt.format {
            bildHilfen.formatSetzen(ist.format)
            bildHilfen.masseVergessen()
        }
        if !schritt.nichts || punkt != nil {
            Protokoll.schreib("kamera", "Einstellung: " + KameraRegel.protokoll(ergebnis.einstellung, seite: vorgabe.seite)
                + (KameraRegel.hinweis(ergebnis, faehig).map { " · " + $0 } ?? ""))
        }
        abschliessen(ergebnis, merken: merken)
        return ergebnis
    }

    /// Ein Tipp ins Bild: Fokus und Belichtung auf die Stelle. Solange nichts gehalten wird, meldet das Gerät eine neue Szene
    /// (`szeneNeu`). Gerät muss gesperrt sein.
    private static func stelleSetzen(_ geraet: AVCaptureDevice, _ punkt: CGPoint, _ e: KameraEinstellung) {
        KameraGeraete.punktSetzen(geraet, punkt, belichtung: e.belichtung != .hand)
        KameraGeraete.liveSetzen(geraet, e, zoom: 1, felder: [.belichtung, .fokus], getippt: true)
        geraet.isSubjectAreaChangeMonitoringEnabled = e.fokus == .auto
    }

    /// Merkt die Einstellung für diese Seite (wenn gewünscht) und meldet sie.
    private func abschliessen(_ ergebnis: KameraAnpassung, merken: Bool) {
        if merken, let daten = KameraRegel.daten(ergebnis.einstellung) {
            UserDefaults.standard.set(daten, forKey: KameraRegel.speicherSchluessel(vorgabe.seite))
        }
        einstellungMelden(ergebnis)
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
        let szene = zentrale.addObserver(
            forName: AVCaptureDevice.subjectAreaDidChangeNotification, object: nil, queue: nil
        ) { [weak self] meldung in
            self?.szeneNeu((meldung.object as AnyObject?).map { ObjectIdentifier($0) })
        }
        beobachter = [unterbrochen, vorbei, fehler, szene]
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
        let hilfen = bildHilfen.hilfen
        let an = AufnahmeBildHilfe.imBild.filter { hilfen.contains($0) }.map { $0.wort }.joined(separator: ", ")
        Protokoll.schreib("aufnahme", "verlorene Bilder: \(fehlend) · Hilfen an: \(an.isEmpty ? "keine" : an)")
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
