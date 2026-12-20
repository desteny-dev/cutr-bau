@preconcurrency import AVFoundation
import Foundation
import DrehKern

/// Was die Probe-Seite zum Vorschau-Bild zeigt.
enum ProbeVorschauArt {
    /// Das Live-Bild der echten Kamera (G1: die Kamera selbst, für Drehung und Bildhilfen).
    case kamera(EchteKamera)
    /// Das Test-Video im Kreis (Simulator).
    case testvideo
    /// Kein Bild (Tests).
    case keine

    /// G1 (A6/A7): Was über dem Bild liegt (Zebra, Schärfe, Lage, Satz zur Haltung); nil = keine echte Kamera.
    var bildHilfen: BildHilfenQuelle? {
        if case .kamera(let kamera) = self { return kamera.bildHilfen }
        return nil
    }
}

/// Die Geräte-Teile, mit denen ein Durchgang läuft: echt auf dem iPhone, nachgebaut im Simulator, beliebig in Tests.
/// Der `ProbeAblauf` kennt nur diese Schnittstellen.
struct ProbeAusruestung {
    var kamera: any Kamera
    /// Ein frischer Zuhörer für den Weg (jeder Durchgang bekommt einen). Die Sprache braucht nur der Simulator: Er „spricht“
    /// den Probe-Text dieser Sprache; der echte Zuhörer bekommt sie erst bei `starten(sprache:)`.
    var neuerZuhoerer: (ZuhoerWeg, ProbeSprache) -> any Zuhoerer
    /// Wohin die nächste Aufnahme kommt.
    var ordnerSetzen: (URL) async -> Void
    /// Fragt Erlaubnisse und bereitet die Kamera vor. Wirft mit einem Satz, wenn etwas fehlt.
    var bereitmachen: () async throws -> Void
    var vorschau: ProbeVorschauArt
    /// Name der Aufnahme-Datei im Ordner.
    var dateiname: String
    /// Was das Gerät vorn kann (Text für die Anzeige).
    var moeglichkeiten: () -> String
    /// Spielt die Ton-Marke (Piep).
    var piep: () -> Void
    /// So lange wartet das Stoppen nach dem Piep, damit er noch in der Aufnahme steht (ms).
    var piepWartenMs: Int
    /// Gleichmäßige Uhr in ms.
    var uhrMs: @Sendable () -> Int
    /// Wohin die Ergebnis-Ordner kommen (Documents der App).
    var basisOrdner: URL

    /// Der Ordner „Documents“ der App.
    static func dokumente() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
    }

    /// Auf dem iPhone die echte, im Simulator die nachgebaute Ausrüstung.
    static func standard() -> ProbeAusruestung {
        #if targetEnvironment(simulator)
        return simulator()
        #else
        return echt()
        #endif
    }

    /// Die echte Frontkamera mit der Spracherkennung des Geräts.
    static func echt() -> ProbeAusruestung {
        let basis = dokumente()
        let kamera = EchteKamera(ordner: basis)
        let piep = PiepSpieler()
        return ProbeAusruestung(
            kamera: kamera,
            neuerZuhoerer: { weg, _ in
                let zuhoerer = EchterZuhoerer(weg: weg)
                switch weg {
                case .a:
                    let einlass = zuhoerer.einlass
                    kamera.tonEmpfaengerSetzen { puffer in einlass.einspeisen(puffer) }
                case .b:
                    kamera.tonEmpfaengerSetzen(nil)
                }
                return zuhoerer
            },
            ordnerSetzen: { kamera.ordnerSetzen($0) },
            bereitmachen: { try await kamera.bereitmachen() },
            vorschau: .kamera(kamera),
            dateiname: "clip.mov",
            moeglichkeiten: { kamera.moeglichkeiten },
            piep: { piep.spielen() },
            piepWartenMs: 500,
            uhrMs: GeraetWerte.uhrMs,
            basisOrdner: basis)
    }

    /// Im Simulator: das Test-Video als Kamera, ein Test-Zuhörer, der den Probe-Text in Echtzeit „spricht“.
    static func simulator() -> ProbeAusruestung {
        let basis = dokumente()
        let kamera = SimulatorKamera(ordner: basis)
        let piep = PiepSpieler()
        return ProbeAusruestung(
            kamera: kamera,
            neuerZuhoerer: { _, sprache in
                TestZuhoerer(woerter: ProbeText.simulatorWoerter(saetze: ProbeText.ausPaket(sprache)), echtzeit: true)
            },
            ordnerSetzen: { await kamera.ordnerSetzen($0) },
            bereitmachen: {
                try? await AudioSitzung.vorbereitenAbseits()
            },
            vorschau: .testvideo,
            dateiname: "clip.mp4",
            moeglichkeiten: { "Simulator: keine echte Kamera" },
            piep: { piep.spielen() },
            piepWartenMs: 500,
            uhrMs: GeraetWerte.uhrMs,
            basisOrdner: basis)
    }
}
