import Foundation
import DrehKern

/// Das Technik-Protokoll: was Kamera, Erkennung und Oberfläche auf dem echten iPhone tun, mit Uhrzeit. Nur Technik (Winkel, Maße,
/// Dauern, Fehler), nie Bild, Ton, Text oder gehörte Wörter. Es liegt nur auf dem iPhone, bis der Nutzer es selbst teilt
/// (Konto → „Fehlerbericht teilen“).
///
/// Ursache dafür (24.12.): Es gibt keinen Mac und der Simulator hat keine Kamera. Ohne Protokoll war jeder Fehler am Gerät geraten.
final class Protokoll: @unchecked Sendable {
    static let geteilt = Protokoll()

    /// Ab dieser Größe fällt die ältere Hälfte weg.
    private static let hoechstensBytes = 400_000

    let datei: URL
    private let warteschlange = DispatchQueue(label: "cutr.protokoll", qos: .utility)
    private var waechter: DispatchSourceTimer?
    /// Nur auf `warteschlange`: Uhr, zu der der Haupt-Faden zuletzt gefragt wurde; nil = er hat geantwortet.
    private var gefragtUm: Int?
    /// Nur auf `warteschlange`: was bei der Frage galt, und die Arbeiten, die der Wächter während des Wartens auf dem Haupt-Faden sah.
    private var beiFrage: Umstand?
    private var gesehen: [String] = []

    /// Auftrag WG: was gerade um den Haupt-Faden herum gilt. Der Haupt-Faden schreibt, der Wächter liest; nur unter `schloss`.
    private let schloss = NSLock()
    private var jetzt = Umstand()

    private struct Umstand {
        /// Der Tab (oder ein Stand wie „anmelden“), die Seiten darüber und der Modus der Film-Seite (nil = zu).
        var ort: String?
        var tiefe: [String] = []
        var film: String?
        var bedienung: String?
        var bedienungUm: Int?
        /// Benannte Arbeiten, die gerade auf dem Haupt-Faden laufen (innen zuletzt).
        var arbeiten: [String] = []
        var aktiv = true
        /// Wie oft die App „aktiv“ verlassen hat (Hintergrund, Frage des Systems).
        var verlassen = 0
    }

    private init() {
        let ordner = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        var datei = ordner.appendingPathComponent("Cutr-Fehlerbericht.txt")
        #if DEBUG
        // RG3: Der Rundgang-Test nennt beim Start einen festen Ort (neben seinen Fotos, auf dem Mac); den Daten-Ordner der App kennt
        // er beim Teststart nicht sicher. Nur, wenn sich der Ordner dort beschreiben lässt; sonst bleibt es beim Ordner der App.
        if let pfad = ProcessInfo.processInfo.environment["RUNDGANG_PROTOKOLL"], !pfad.isEmpty {
            let fest = URL(fileURLWithPath: pfad)
            if FileManager.default.isWritableFile(atPath: fest.deletingLastPathComponent().path) { datei = fest }
        }
        #endif
        self.datei = datei
    }

    /// Eine Zeile; darf von überall gerufen werden und wartet auf nichts.
    static func schreib(_ bereich: String, _ text: String) {
        geteilt.zeile(bereich, text)
    }

    /// Auftrag WG: Die Seite, die gerade offen ist: der Tab und die Seiten darüber (`Stillstand.seite`). Steht der Haupt-Faden still,
    /// nennt die Zeile sie.
    static func seite(ort: String, tiefe: [String] = []) {
        geteilt.schloss.withLock {
            geteilt.jetzt.ort = ort
            geteilt.jetzt.tiefe = tiefe
        }
    }

    /// Auftrag WG: Die Film-Seite ist in diesem Modus offen („dreh“, „schnitt“); nil = zu.
    static func film(_ modus: String?) {
        geteilt.schloss.withLock { geteilt.jetzt.film = modus }
    }

    /// Auftrag WG: Die letzte Bedienung („Tipp bei 120,640“, „Knopf start“), mit der Uhr, zu der sie ankam.
    static func bedienung(_ text: String) {
        let um = GeraetWerte.uhrMs()
        geteilt.schloss.withLock {
            geteilt.jetzt.bedienung = text
            geteilt.jetzt.bedienungUm = um
        }
    }

    /// Auftrag WG: Ist die App aktiv (vorn, ohne Frage des Systems darüber)? Zeit, in der sie es nicht war, zählt nicht als Stillstand.
    static func aktiv(_ ja: Bool) {
        geteilt.schloss.withLock {
            if geteilt.jetzt.aktiv, !ja { geteilt.jetzt.verlassen += 1 }
            geteilt.jetzt.aktiv = ja
        }
    }

    /// Auftrag WG: Eine benannte Arbeit auf dem Haupt-Faden. Steht er während ihr still, nennt die Zeile sie; dauert sie selbst länger
    /// als `Stillstand.arbeitGrenzeMs`, bekommt sie eine eigene Zeile („[arbeit] Bestand rechnen 230 ms“).
    @discardableResult
    static func arbeit<T>(_ name: String, _ tun: () throws -> T) rethrows -> T {
        let start = GeraetWerte.uhrMs()
        geteilt.schloss.withLock { geteilt.jetzt.arbeiten.append(name) }
        defer {
            geteilt.schloss.withLock { _ = geteilt.jetzt.arbeiten.popLast() }
            let dauer = GeraetWerte.uhrMs() - start
            if dauer > Stillstand.arbeitGrenzeMs { schreib("arbeit", "\(name) \(dauer) ms") }
        }
        return try tun()
    }

    /// Beim Start der App: eine Kopfzeile mit Gerät und Version, danach der Wächter für den Haupt-Faden.
    func beginnen() {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let bau = info?["CFBundleVersion"] as? String ?? "?"
        let system = ProcessInfo.processInfo.operatingSystemVersionString
        zeile("app", "Start · Cutr \(version) (\(bau)) · \(Self.geraetModell()) · iOS \(system)")
        waechterStarten()
    }

    private func zeile(_ bereich: String, _ text: String) {
        let zeit = Date()
        warteschlange.async { [self] in anhaengen(zeit, bereich, text) }
    }

    /// Nur auf `warteschlange`.
    private func anhaengen(_ zeit: Date, _ bereich: String, _ text: String) {
        let stempel = zeit.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .current))
        guard let daten = "\(stempel) [\(bereich)] \(text)\n".data(using: .utf8) else { return }
        if let griff = try? FileHandle(forWritingTo: datei) {
            defer { try? griff.close() }
            let laenge = (try? griff.seekToEnd()) ?? 0
            try? griff.write(contentsOf: daten)
            if laenge > UInt64(Self.hoechstensBytes) { kuerzen() }
        } else {
            try? daten.write(to: datei)
        }
    }

    /// Eine Kopie zum Teilen: Das Protokoll schreibt weiter, während das Teilen-Fenster offen ist. Wartet höchstens so lange;
    /// nil = ging nicht oder kam nicht rechtzeitig.
    func kopieZumTeilen(hoechstensMs ms: Int) async -> URL? {
        let fertig = Einmalig<URL?>()
        warteschlange.async(qos: .userInitiated, flags: .enforceQoS) { [self] in fertig.setzen(kopieren()) }
        return await fertig.warten(hoechstensMs: ms) ?? nil
    }

    /// Nur auf `warteschlange`.
    private func kopieren() -> URL? {
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("teilen", isDirectory: true)
        let ziel = ordner.appendingPathComponent("Cutr-Fehlerbericht.txt")
        do {
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
            try Data(contentsOf: datei).write(to: ziel, options: .atomic)
            return ziel
        } catch {
            anhaengen(Date(), "teilen", "Kopie ging nicht: \(error.localizedDescription)")
            return nil
        }
    }

    private func kuerzen() {
        guard let alles = try? Data(contentsOf: datei) else { return }
        try? Data(alles.suffix(Self.hoechstensBytes / 2)).write(to: datei)
    }

    // MARK: Haupt-Faden

    /// Fragt den Haupt-Faden zweimal je Sekunde; antwortet er spät, steht im Protokoll, wie lange er stand.
    private func waechterStarten() {
        warteschlange.async { [self] in
            guard waechter == nil else { return }
            let takt = DispatchSource.makeTimerSource(queue: warteschlange)
            takt.schedule(deadline: .now() + 2, repeating: .milliseconds(500))
            takt.setEventHandler { [weak self] in self?.hauptFadenFragen() }
            waechter = takt
            takt.resume()
        }
    }

    /// Nur auf `warteschlange`. Antwortet der Haupt-Faden noch nicht, merkt sich der Wächter, welche benannte Arbeit gerade auf ihm
    /// läuft. Die Zeile nennt die Seite und die letzte Bedienung vom Ende des Stillstands: Ein Tipp, den der Haupt-Faden noch annahm,
    /// bevor er stehen blieb, ist so dabei.
    private func hauptFadenFragen() {
        let umstand = schloss.withLock { jetzt }
        if gefragtUm != nil {
            if let oben = umstand.arbeiten.last { gesehen.append(oben) }
            return
        }
        let um = GeraetWerte.uhrMs()
        gefragtUm = um
        beiFrage = umstand
        gesehen = umstand.arbeiten.last.map { [$0] } ?? []
        DispatchQueue.main.async { [self] in
            warteschlange.async { [self] in
                let dauer = GeraetWerte.uhrMs() - um
                let danach = schloss.withLock { jetzt }
                let vorher = beiFrage ?? danach
                let zeile = Stillstand.zeile(dauerMs: dauer, umstand: StillstandUmstand(
                    seite: danach.ort.map { Stillstand.seite(ort: $0, tiefe: danach.tiefe, film: danach.film) },
                    bedienung: danach.bedienung,
                    bedienungVorMs: danach.bedienungUm.map { um - $0 },
                    arbeiten: Stillstand.gesehen(gesehen),
                    nichtAktiv: Stillstand.nichtAktiv(
                        aktivBeiFrage: vorher.aktiv, aktivBeiAntwort: danach.aktiv,
                        verlassenBeiFrage: vorher.verlassen, verlassenBeiAntwort: danach.verlassen)))
                gefragtUm = nil
                beiFrage = nil
                gesehen = []
                if let zeile { anhaengen(Date(), "haupt-faden", zeile) }
            }
        }
    }

    private static func geraetModell() -> String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { roh in
            String(decoding: roh.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}
