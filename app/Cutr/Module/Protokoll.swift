import Foundation

/// Das Technik-Protokoll: was Kamera, Erkennung und Oberfläche auf dem echten iPhone tun, mit Uhrzeit. Nur Technik (Winkel, Maße,
/// Dauern, Fehler), nie Bild, Ton, Text oder gehörte Wörter. Es liegt nur auf dem iPhone, bis der Nutzer es selbst teilt
/// (Konto → „Fehlerbericht teilen“).
///
/// Ursache dafür (24.12.): Es gibt keinen Mac und der Simulator hat keine Kamera. Ohne Protokoll war jeder Fehler am Gerät geraten.
final class Protokoll: @unchecked Sendable {
    static let geteilt = Protokoll()

    /// Ab dieser Größe fällt die ältere Hälfte weg.
    private static let hoechstensBytes = 400_000
    /// So lange darf der Haupt-Faden stehen, ohne dass es im Protokoll steht (ms).
    private static let hauptFadenGrenzeMs = 400

    let datei: URL
    private let warteschlange = DispatchQueue(label: "cutr.protokoll", qos: .utility)
    private var waechter: DispatchSourceTimer?
    /// Nur auf `warteschlange`: Uhr, zu der der Haupt-Faden zuletzt gefragt wurde; nil = er hat geantwortet.
    private var gefragtUm: Int?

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

    private func hauptFadenFragen() {
        guard gefragtUm == nil else { return }
        let um = GeraetWerte.uhrMs()
        gefragtUm = um
        DispatchQueue.main.async { [self] in
            warteschlange.async { [self] in
                let dauer = GeraetWerte.uhrMs() - um
                gefragtUm = nil
                // Über einer Minute war die App im Hintergrund, nicht blockiert.
                if dauer > Self.hauptFadenGrenzeMs, dauer < 60_000 {
                    anhaengen(Date(), "haupt-faden", "stand \(dauer) ms")
                }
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
