import Foundation

// Ablauf der Kopplung (Stufe 1, S03): Takte und Hilfen, die RegieAblauf und KameraAblauf teilen.
// Beide Abläufe sind reine Zustandsmaschinen: keine Uhr, kein Netz. Eingabe + Zeit → neuer Zustand + Aufgaben.

/// Alle Zeiten des Ablaufs an einer Stelle (Millisekunden).
public enum KopplungTakt {
    /// Die Kamera meldet ihren Zustand alle 2 s.
    public static let zustandAlleMs = 2000
    /// Nach 5 s ohne Nachricht gilt ein Gerät als weg (gleiche Grenze wie „Bereit“).
    public static let wegNachMs = Bereit.nichtErreichbarAbMs
    /// Die Kamera wiederholt `hallo` jede Sekunde, bis die Regie `willkommen` sagt.
    public static let halloAlleMs = 1000
    /// Uhr fragen: vor dem Start jede Sekunde, im Dreh alle 10 s.
    public static let uhrVorDrehAlleMs = 1000
    public static let uhrImDrehAlleMs = 10_000
    /// Nach dem Finden (oder Wiederfinden) eines Geräts gleich 8 Fragen im Abstand von 200 ms.
    public static let uhrSchnellAnzahl = UhrVerlauf.gruppe
    public static let uhrSchnellAbstandMs = 200
    /// Eine Uhr-Frage ohne Antwort verfällt nach 2 s.
    public static let uhrFrageVerfallMs = 2000
    /// Hat die Kamera 5 s nichts von der Regie gehört, beginnt das Nachliefern beim Wiederhören von vorn.
    public static let regieStillAbMs = 5000
    /// Ein Vorschau-Stück deckt 6 s Clip ab.
    public static let vorschauStueckMs = 6000
    /// Höchstens 2 Vorschau-Stücke unterwegs ohne Quittung; ein Platz wird nach 2 s frei.
    public static let vorschauHoechstUnterwegs = 2
    public static let vorschauFreiNachMs = 2000
    /// Nachfordern: höchstens alle 2 s, erst 2 s nach dem letzten Stück, höchstens 20 Stücke je Befehl.
    public static let nachfordernAbstandMs = 2000
    public static let nachfordernRuheMs = 2000
    public static let nachfordernHoechstens = 20
    /// Die Kamera merkt sich Nummer und Zeit der letzten so vielen Nachrichten der Regie (Erkennen einer neu gestarteten Regie).
    public static let regieNachrichtenMerken = 64

    /// Wie viele Vorschau-Stücke ein Clip dieser Länge hat (mindestens 1).
    public static func erwarteteStuecke(dauerMs: Int) -> Int {
        max(1, (dauerMs + vorschauStueckMs - 1) / vorschauStueckMs)
    }
}

/// Wann eine Nachricht noch einmal geht, bis die Quittung kommt:
/// zuerst sofort, dann 300 ms, 1 s, 2 s nach dem ersten Senden, danach alle 2 s.
public struct Wiederholung: Hashable, Sendable {
    public private(set) var startMs: Int
    public private(set) var versuche: Int

    public init(startMs: Int) {
        self.startMs = startMs
        self.versuche = 0
    }

    /// Abstand vom ersten Senden bis zum nächsten Versuch, wenn schon `versuche` gesendet sind.
    public static func abstandMs(nachVersuchen versuche: Int) -> Int {
        if versuche <= 1 { return 300 }
        if versuche == 2 { return 1000 }
        return 2000 * (versuche - 2)
    }

    public var faelligMs: Int {
        versuche == 0 ? startMs : startMs + Wiederholung.abstandMs(nachVersuchen: versuche)
    }

    public mutating func gesendet() {
        versuche += 1
    }
}

/// Woher neue Kennungen kommen: im Gerät Zufall, in Tests eine feste Folge (gleiche Kennungen bei jedem Lauf).
public struct KennungQuelle: Hashable, Sendable {
    private let praefix: UInt32?
    private var zaehler: UInt64 = 0

    private init(praefix: UInt32?) {
        self.praefix = praefix
    }

    public static var zufall: KennungQuelle { KennungQuelle(praefix: nil) }

    /// Feste Folge: `<praefix 8 Hex>-0000-4000-8000-<Zähler 12 Hex>`.
    public static func folge(_ praefix: UInt32) -> KennungQuelle { KennungQuelle(praefix: praefix) }

    public mutating func neu() -> Kennung {
        guard let p = praefix else { return Kennung() }
        zaehler += 1
        let text = KennungQuelle.hex(UInt64(p), stellen: 8) + "-0000-4000-8000-" + KennungQuelle.hex(zaehler, stellen: 12)
        return Kennung(text: text) ?? Kennung()
    }

    static func hex(_ wert: UInt64, stellen: Int) -> String {
        let s = String(wert, radix: 16)
        return String(repeating: "0", count: max(0, stellen - s.count)) + s
    }
}

/// Fehler der eigenen Kamera. Speicher voll und Kamera weg beenden die eigene Aufnahme; Hitze steht nur im Zustand.
public enum KameraFehler: String, Codable, Hashable, Sendable, CaseIterable {
    case speicherVoll = "speicher_voll"
    case kameraWeg = "kamera_weg"
    case hitze

    public var beendetAufnahme: Bool { self != .hitze }
}

extension DatenSchluessel {
    /// Uhr des Geräts beim Ereignis (Ereignisse der Kameras; Dreh-Zeit rechnet die Regie, `RegieAblauf.drehZeit`).
    public static let geraetZeitMs = "geraet_zeit_ms"
    public static let clipId = "clip_id"
    /// `geraet_weg`: Dreh-Zeit der letzten Nachricht des Geräts.
    public static let seitMs = "seit_ms"
    /// Wie oft die Regie Befehle an dieses Gerät bisher wiederholt hat.
    public static let befehleWiederholt = "befehle_wiederholt"
    /// Regie-Uhr bei Dreh-Zeit 0 (FK3B H2): steht an jedem Kopplungs-Ereignis der Regie, sobald der Dreh gestartet ist.
    /// Nach einem Neustart der Regie-App stellt `RegieAblauf` daraus den Nullpunkt wieder her.
    public static let regieNullMs = "regie_null_ms"
}

/// Feste Fehlerwörter in der Quittung einer Kamera (neben den Wörtern von `KameraFehler`). Jedes Wort steht nur hier.
public enum Fehlerwort {
    /// Start oder Fortsetzen ohne vorherigen Befehl `vorbereiten`.
    public static let nichtVorbereitet = "nicht_vorbereitet"
    /// Aus Kürzel, Dreh-Nummer, Buchstabe und Clip-Nummer lässt sich kein Clip-Name bilden (FK3B M1).
    public static let keinName = "kein_name"
    /// Auftrag E08: Die Kamera hat die Vorschau dieses Clips nicht (und macht sie nicht mehr): die Regie fordert sie nicht weiter an.
    public static let vorschauFehlt = "vorschau_fehlt"

    /// Was die Regie dazu anzeigt, hinter „B nimmt nicht auf: “. nil = ein unbekanntes Wort.
    public static func klartext(_ wort: String) -> String? {
        switch wort {
        case keinName: return "kein Name"
        case KameraFehler.speicherVoll.rawValue: return "Speicher voll"
        case KameraFehler.kameraWeg.rawValue: return "Kamera weg"
        default: return nil
        }
    }
}

/// Ein offener Befehl an ein Gerät: dieselbe Nachricht (gleiche nr), bis die Quittung kommt oder ein neuerer sie ersetzt.
struct Befehlsfach: Hashable, Sendable {
    let befehl: Befehl
    let nachricht: Nachricht
    var wiederholung: Wiederholung
    var schonGesendet = false

    init(befehl: Befehl, nachricht: Nachricht, startMs: Int) {
        self.befehl = befehl
        self.nachricht = nachricht
        self.wiederholung = Wiederholung(startMs: startMs)
    }

    /// Ist der Befehl fällig, zählt der Versuch. Ergebnis: nil = nicht fällig, true = es ist eine Wiederholung.
    mutating func senden(jetztMs: Int) -> Bool? {
        guard jetztMs >= wiederholung.faelligMs else { return nil }
        let nochmal = wiederholung.versuche > 0 || schonGesendet
        schonGesendet = true
        wiederholung.gesendet()
        return nochmal
    }

    /// Nach dem Wiederfinden des Geräts: Takt von vorn, die Nachricht bleibt.
    mutating func neuAnfangen(jetztMs: Int) {
        wiederholung = Wiederholung(startMs: jetztMs)
    }
}

extension NachrichtInhalt {
    var befehl: Befehl? {
        if case .befehl(let b) = self { return b }
        return nil
    }
}
