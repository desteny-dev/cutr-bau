@preconcurrency import AVFoundation
import Foundation
import DrehKern

/// Auftrag E03: der Aufnahme-Dienst für die ganze App, zusammengesetzt aus den Teilen des Geräts. Auf dem iPhone die echte
/// Kamera (`EchteKamera`, Seite und Lage aus der `AufnahmeVorgabe` des Kerns) mit der Spracherkennung, die den Ton der Aufnahme
/// bekommt (Weg A); im Simulator die Test-Kamera mit einem Test-Zuhörer. Was festgehalten wird und wann, regelt der Kern
/// (`AufnahmeDienst`, `AufnahmeAblage`); hier wird nur verdrahtet.
/// Die Dreh-Seite (E04) holt sich je Dreh eine Ausrüstung (`standard`) und baut die Dreh-Steuerung über `dienst.neuerDreh` oder
/// nach einem Neustart über `dienst.wiederaufnehmen`.
struct AufnahmeAusruestung {
    /// Der Dienst des Kerns: Kamera, Zuhörer und Senken für die Dreh-Steuerung.
    let dienst: AufnahmeDienst
    /// Der Zuhörer im Dienst (G1, A3: wird beim Öffnen der Seite vorbereitet).
    let zuhoerer: any Zuhoerer
    /// Fragt die Erlaubnisse und bereitet die Kamera vor. Wirft mit einem Satz, wenn etwas fehlt.
    var bereitmachen: () async throws -> Void
    /// Was die Seite als Vorschau zeigt.
    var vorschau: ProbeVorschauArt
    /// Hält die Kamera an (Seite geht zu).
    var schliessen: () async -> Void
    /// Nachtrag KE: vorn oder hinten in derselben Sitzung (nur der Bild-Eingang wird getauscht; Ton, Zuhörer, Dienst und
    /// Vorschau bleiben). Gibt die Seite zurück, die danach gilt (während einer Aufnahme bleibt sie).
    var seiteWechseln: (KameraSeite) async throws -> KameraSeite = { $0 }
    /// Auftrag KE: was das Kamera-Blatt mit der Kamera tun kann; nil = nichts einzustellen.
    var kamera: KameraBedienung? = nil

    /// Schlüssel der Geräte-Kennung in den Einstellungen.
    static let geraetSchluessel = "cutr.geraet_kennung"

    /// Der Ordner der Aufnahmen: `Documents/Aufnahmen` (Filme, Clip-Einträge, Wörter, Transkripte; nie auf dem Server).
    static func ordner() -> URL {
        ProbeAusruestung.dokumente().appendingPathComponent("Aufnahmen", isDirectory: true)
    }

    /// Die Kennung dieses Geräts: beim ersten Mal erzeugt, danach immer dieselbe (sie steht in jedem Ereignis und Clip).
    static func geraetId(_ einstellungen: UserDefaults = .standard) -> Kennung {
        if let text = einstellungen.string(forKey: geraetSchluessel), let kennung = Kennung(text: text) {
            return kennung
        }
        let neu = Kennung()
        einstellungen.set(neu.text, forKey: geraetSchluessel)
        return neu
    }

    /// Auf dem iPhone die echte, im Simulator die Test-Ausrüstung.
    /// - Parameters:
    ///   - abgleich: der Abgleich des Kontos (`AbgleichTakt.dienst`); über ihn gehen die Ereignisse in die Datei und zum Server.
    ///   - format: das Format des Videos (nil = „Einzeln“); daraus die Lage des Bildes.
    static func standard(abgleich: AbgleichDienst, format: Format?, seite: KameraSeite = .vorn) throws -> AufnahmeAusruestung {
        let vorgabe = AufnahmeVorgabe.aus(format: format, seite: seite)
        #if targetEnvironment(simulator)
        return try simulator(abgleich: abgleich, vorgabe: vorgabe)
        #else
        return try echt(abgleich: abgleich, vorgabe: vorgabe)
        #endif
    }

    /// Die echte Kamera mit der Spracherkennung des Geräts; der Zuhörer bekommt den Ton der Aufnahme (Weg A).
    static func echt(abgleich: AbgleichDienst, vorgabe: AufnahmeVorgabe,
                     ordner: URL = AufnahmeAusruestung.ordner()) throws -> AufnahmeAusruestung {
        let ablage = try AufnahmeAblage(ordner: ordner)
        let kamera = EchteKamera(ordner: ablage.filmOrdner, vorgabe: vorgabe)
        let zuhoerer = EchterZuhoerer(weg: .a)
        let einlass = zuhoerer.einlass
        kamera.tonEmpfaengerSetzen { puffer in einlass.einspeisen(puffer) }
        kamera.beginnMelderSetzen { einlass.aufnahmeBeganUm($0) }
        let dienst = AufnahmeDienst(ablage: ablage, kamera: kamera, zuhoerer: zuhoerer, abgleich: abgleich,
                                    geraetId: geraetId(), dateiLaenge: { await DateiLaengen.messen($0) })
        return AufnahmeAusruestung(
            dienst: dienst,
            zuhoerer: zuhoerer,
            bereitmachen: { try await kamera.bereitmachen() },
            vorschau: .kamera(kamera),
            schliessen: { await kamera.beenden() },
            seiteWechseln: { seite in
                try await kamera.seiteWechseln(seite)
                return kamera.vorgabe.seite
            },
            kamera: .echt(kamera))
    }

    /// Im Simulator: das Test-Video als Kamera, ein Test-Zuhörer, der den deutschen Probe-Text in Echtzeit „spricht“.
    static func simulator(abgleich: AbgleichDienst, vorgabe: AufnahmeVorgabe,
                          ordner: URL = AufnahmeAusruestung.ordner()) throws -> AufnahmeAusruestung {
        let ablage = try AufnahmeAblage(ordner: ordner)
        let kamera = SimulatorKamera(ordner: ablage.filmOrdner)
        let woerter = ProbeText.simulatorWoerter(saetze: ProbeText.ausPaket(.deutsch))
        let zuhoerer = TestZuhoerer(woerter: woerter, echtzeit: true)
        let dienst = AufnahmeDienst(ablage: ablage, kamera: kamera, zuhoerer: zuhoerer, abgleich: abgleich,
                                    geraetId: geraetId(), dateiLaenge: { await DateiLaengen.messen($0) })
        return AufnahmeAusruestung(
            dienst: dienst,
            zuhoerer: zuhoerer,
            bereitmachen: { try? await AudioSitzung.vorbereitenAbseits() },
            vorschau: .testvideo,
            schliessen: {},
            // Auftrag KE: Im Simulator rechnet das Blatt mit einer erfundenen Kamera (nur nach der Regel des Kerns).
            kamera: .nachgebaut(KameraBeispiel.neu(vorgabe.seite)))
    }
}
