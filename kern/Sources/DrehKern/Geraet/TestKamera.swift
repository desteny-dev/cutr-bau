import Foundation

/// Die Test-Fassung der Kamera (Auftrag VG1): läuft ohne Gerät, schreibt keine Datei, liefert erfundene Clips.
/// Damit prüft Auftrag VK2 die Dreh-Steuerung auf Linux. Die Uhr ist einsetzbar, damit Tests genaue Zahlen bekommen.
///
/// - `starten` merkt sich Dateiname und Uhr, `stoppen` liefert einen Clip aus Dauer = Uhr beim Stoppen − Uhr beim Start.
/// - `abbruchAusloesen` lässt die laufende Aufnahme enden, als hätte das Gerät sie beendet: alle `abbrueche()`-Ströme
///   melden den Grund; `stoppen()` liefert danach den Clip bis zum Abbruch.
/// - `zustandSetzen` stellt ein, was `zustand()` meldet (Akku, Speicher, Hitze, verlorene Bilder).
public actor TestKamera: Kamera {
    private let ordner: URL
    private let aufnahmeFormat: KameraFormat
    private let startZeit: Zeitpunkt
    private let uhrMs: @Sendable () -> Int
    private var meldung: KameraZustand

    private enum Lauf {
        case bereit
        case laeuft(dateiname: String, startUhrMs: Int)
        case abgebrochen(dateiname: String, startUhrMs: Int, endeUhrMs: Int)
    }

    private var lauf: Lauf = .bereit
    private var empfaenger: [AsyncStream<KameraAbbruch>.Continuation] = []

    /// Ein Format wie das Ziel (4K, 25 Bilder/s, HEVC).
    public static let zielFormat = KameraFormat(
        breite: KameraFormat.zielBreite, hoehe: KameraFormat.zielHoehe, bildrate: KameraFormat.zielBildrate,
        codec: KameraFormat.zielCodec, istZiel: true)

    /// Ein gesunder Anfangs-Zustand (erfunden).
    public static let ruheZustand = KameraZustand(
        akkuProzent: 80, laedt: false, speicherFreiBytes: 40_000_000_000, hitze: .normal, verloreneBilder: 0, nimmtAuf: false)

    /// Die Uhr im Betrieb: Millisekunden seit Start des Rechners, gleichmäßig.
    public static let echteUhr: @Sendable () -> Int = {
        Int((ProcessInfo.processInfo.systemUptime * 1000).rounded())
    }

    /// - Parameters:
    ///   - ordner: wohin die (nicht geschriebene) Datei gehören würde; der Clip nennt `ordner/dateiname`.
    ///   - startZeit: die Uhrzeit, die jeder Clip als Start bekommt.
    ///   - uhrMs: gleichmäßige Uhr in ms (Tests setzen eine eigene).
    public init(ordner: URL, format: KameraFormat = TestKamera.zielFormat, zustand: KameraZustand = TestKamera.ruheZustand,
                startZeit: Zeitpunkt = Zeitpunkt(millisekunden: 1_765_000_000_000),
                uhrMs: @escaping @Sendable () -> Int = TestKamera.echteUhr) {
        self.ordner = ordner
        self.aufnahmeFormat = format
        self.meldung = zustand
        self.startZeit = startZeit
        self.uhrMs = uhrMs
    }

    public func format() -> KameraFormat { aufnahmeFormat }

    public func starten(dateiname: String) throws {
        guard KameraDateiname.gueltig(dateiname) else { throw KameraFehlerMeldung.dateinameUngueltig }
        guard case .bereit = lauf else { throw KameraFehlerMeldung.laeuftSchon }
        lauf = .laeuft(dateiname: dateiname, startUhrMs: uhrMs())
    }

    public func stoppen() throws -> KameraClip {
        switch lauf {
        case .bereit:
            throw KameraFehlerMeldung.laeuftNicht
        case let .laeuft(dateiname, startUhrMs):
            lauf = .bereit
            return clip(dateiname: dateiname, startUhrMs: startUhrMs, endeUhrMs: uhrMs())
        case let .abgebrochen(dateiname, startUhrMs, endeUhrMs):
            lauf = .bereit
            return clip(dateiname: dateiname, startUhrMs: startUhrMs, endeUhrMs: endeUhrMs)
        }
    }

    public func zustand() -> KameraZustand {
        var kopie = meldung
        if case .laeuft = lauf { kopie.nimmtAuf = true } else { kopie.nimmtAuf = false }
        return kopie
    }

    public func abbrueche() -> AsyncStream<KameraAbbruch> {
        let paar = AsyncStream.makeStream(of: KameraAbbruch.self)
        empfaenger.append(paar.continuation)
        return paar.stream
    }

    // MARK: Für Tests

    /// Die laufende Aufnahme endet von selbst. Läuft keine, passiert nichts.
    public func abbruchAusloesen(_ grund: KameraAbbruch) {
        guard case let .laeuft(dateiname, startUhrMs) = lauf else { return }
        lauf = .abgebrochen(dateiname: dateiname, startUhrMs: startUhrMs, endeUhrMs: uhrMs())
        for stelle in empfaenger {
            stelle.yield(grund)
        }
    }

    /// Stellt ein, was `zustand()` meldet (`nimmtAuf` setzt die Kamera selbst).
    public func zustandSetzen(_ neu: KameraZustand) {
        meldung = neu
    }

    // MARK: Innen

    private func clip(dateiname: String, startUhrMs: Int, endeUhrMs: Int) -> KameraClip {
        KameraClip(datei: ordner.appendingPathComponent(dateiname), start: startZeit,
                   dauerMs: max(0, endeUhrMs - startUhrMs), bildrate: aufnahmeFormat.bildrate, erstesBildMs: startUhrMs)
    }
}
