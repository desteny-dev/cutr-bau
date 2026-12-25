import Foundation

// Auftrag KE: Kamera-Einstellungen wie in einer guten Kamera-App. Hier stehen die Daten: was eine Kamera an diesem iPhone kann
// (`KameraFaehigkeiten`, die App liest sie einmal aus dem Gerät) und was der Nutzer gewählt hat (`KameraEinstellung`, je Kamera
// gemerkt). Welche Kombinationen gehen, was angeboten wird und was sich anpasst, steht nur in `KameraRegel`.

/// Womit das Video in der Datei steht.
public enum KameraCodec: String, Codable, Hashable, Sendable, CaseIterable {
    case hevc
    case h264
    case prores

    public var wort: String {
        switch self {
        case .hevc: return "HEVC"
        case .h264: return "H.264"
        case .prores: return "ProRes"
        }
    }
}

/// Farbraum der Aufnahme: normal, HDR (HLG) oder flach für die Farbkorrektur (Apple Log).
public enum KameraFarbe: String, Codable, Hashable, Sendable, CaseIterable {
    case sdr
    case hdr
    case log

    public var wort: String {
        switch self {
        case .sdr: return "SDR"
        case .hdr: return "HDR"
        case .log: return "Log"
        }
    }
}

/// Wie stark das Bild ruhig gehalten wird (stärker = etwas engerer Ausschnitt).
public enum KameraStabilisierung: String, Codable, Hashable, Sendable, CaseIterable {
    case aus
    case standard
    case kino
    case stark

    public var wort: String {
        switch self {
        case .aus: return "Aus"
        case .standard: return "Normal"
        case .kino: return "Kino"
        case .stark: return "Stark"
        }
    }
}

/// Belichtung, Weißabgleich oder Fokus: das iPhone regelt (auto), es hält den jetzigen Wert (fest) oder der Nutzer stellt ihn ein.
public enum KameraAutomatik: String, Codable, Hashable, Sendable, CaseIterable {
    case auto
    case fest
    case hand

    public var wort: String {
        switch self {
        case .auto: return "Auto"
        case .fest: return "Fest"
        case .hand: return "Hand"
        }
    }

    public var symbol: String {
        switch self {
        case .auto: return "a.circle"
        case .fest: return "lock"
        case .hand: return "hand.point.up.left"
        }
    }
}

/// Ein Format einer Linse, wie das Gerät es nennt (Reihenfolge wie im Gerät, damit die App es am Index wiederfindet).
public struct FormatFaehigkeit: Codable, Hashable, Sendable {
    public var breite: Int
    public var hoehe: Int
    public var raten: [BildrateBereich]
    /// Quadratischer Sensor: hoch und quer wählbar, ohne das iPhone zu drehen.
    public var ausschnitt: Bool
    /// Farbräume, die das Format kann (leer = nur SDR).
    public var farben: [KameraFarbe]
    /// Stabilisierungen, die das Format kann (leer = nur aus).
    public var stabilisierung: [KameraStabilisierung]
    public var isoVon: Double
    public var isoBis: Double
    /// Kürzeste und längste Belichtungszeit in Sekunden.
    public var verschlussVonS: Double
    public var verschlussBisS: Double

    public init(breite: Int, hoehe: Int, raten: [BildrateBereich], ausschnitt: Bool = false,
                farben: [KameraFarbe] = [.sdr], stabilisierung: [KameraStabilisierung] = [.aus, .standard],
                isoVon: Double = 50, isoBis: Double = 2000, verschlussVonS: Double = 1.0 / 8000, verschlussBisS: Double = 1.0 / 3) {
        self.breite = breite
        self.hoehe = hoehe
        self.raten = raten
        self.ausschnitt = ausschnitt
        self.farben = farben
        self.stabilisierung = stabilisierung
        self.isoVon = isoVon
        self.isoBis = isoBis
        self.verschlussVonS = verschlussVonS
        self.verschlussBisS = verschlussBisS
    }

    /// Dasselbe Format für die alte Wahl (`FormatWahl`).
    public var kandidat: FormatKandidat {
        FormatKandidat(breite: breite, hoehe: hoehe, raten: raten, ausschnitt: ausschnitt)
    }

    var farbenOderSDR: [KameraFarbe] { farben.isEmpty ? [.sdr] : farben }
    var stabilisierungOderAus: [KameraStabilisierung] { stabilisierung.isEmpty ? [.aus] : stabilisierung }
}

/// Eine Linse (ein Kamera-Gerät) einer Seite.
public struct LinsenFaehigkeit: Codable, Hashable, Sendable {
    public var linse: KameraLinse
    /// Waagrechtes Sichtfeld in Grad (für den Faktor 0,5× / 1× / 3× gegenüber der Weitwinkel-Linse).
    public var sichtfeldGrad: Double
    /// Größter sinnvoller Zoom innerhalb der Linse (1 = kein Zoom).
    public var zoomBis: Double
    public var formate: [FormatFaehigkeit]
    public var belichtungVonHand: Bool
    public var weissVonHand: Bool
    public var fokusVonHand: Bool
    /// Auftrag KB: was die Anzeige bei Zoom 1 dieses Geräts sagt (Apples `displayVideoZoomFactorMultiplier`); nil = aus dem
    /// Sichtfeld gerechnet.
    public var faktor: Double?
    /// Auftrag KB: die Linsen, die dieses Gerät zu einer zusammensetzt (Apples „virtuelle“ Kamera, wechselt die Linse unsichtbar
    /// und auch während der Aufnahme); nil = eine einzelne Linse. `linse` ist dann ohne Bedeutung.
    public var verbund: [KameraLinse]?

    public var istVerbund: Bool { verbund != nil }

    public init(linse: KameraLinse, sichtfeldGrad: Double, zoomBis: Double, formate: [FormatFaehigkeit],
                belichtungVonHand: Bool = true, weissVonHand: Bool = true, fokusVonHand: Bool = true,
                faktor: Double? = nil, verbund: [KameraLinse]? = nil) {
        self.faktor = faktor
        self.verbund = verbund
        self.linse = linse
        self.sichtfeldGrad = sichtfeldGrad
        self.zoomBis = zoomBis
        self.formate = formate
        self.belichtungVonHand = belichtungVonHand
        self.weissVonHand = weissVonHand
        self.fokusVonHand = fokusVonHand
    }
}

/// Was eine Kamera-Seite dieses iPhones kann: ihre Linsen (weit vor eng, danach der Verbund, wenn es einen gibt) und die Codecs
/// der Aufnahme.
public struct KameraFaehigkeiten: Codable, Hashable, Sendable {
    public var seite: KameraSeite
    public var linsen: [LinsenFaehigkeit]
    public var codecs: [KameraCodec]

    public init(seite: KameraSeite, linsen: [LinsenFaehigkeit], codecs: [KameraCodec] = [.hevc, .h264]) {
        self.seite = seite
        self.linsen = linsen
        self.codecs = codecs
    }

    /// Die einzelne Linse (nie der Verbund).
    public func linse(_ art: KameraLinse) -> LinsenFaehigkeit? {
        linsen.first { $0.linse == art && !$0.istVerbund }
    }

    /// Alle einzelnen Linsen, weit vor eng.
    public var einzelne: [LinsenFaehigkeit] { linsen.filter { !$0.istVerbund } }

    /// Das Gerät, das gerade läuft (Linse oder Verbund).
    public func geraet(_ a: KameraAnpassung) -> LinsenFaehigkeit? {
        guard let i = a.linsenIndex, linsen.indices.contains(i) else { return nil }
        return linsen[i]
    }
}

/// Was der Nutzer für eine Kamera gewählt hat. Gemerkt je Kamera-Seite auf diesem iPhone (`KameraRegel.speicherSchluessel`).
public struct KameraEinstellung: Codable, Hashable, Sendable {
    public var linse: KameraLinse
    /// Lange Seite des Bildes in Bildpunkten (3840 = 4K, 1920 = HD).
    public var aufloesung: Int
    public var bildrate: Int
    public var codec: KameraCodec
    public var farbe: KameraFarbe
    public var stabilisierung: KameraStabilisierung
    /// Zoom innerhalb von `linse` (1 = ohne). Die Anzeige ist `KameraRegel.linsenFaktor(linse)` mal `zoom`. Auch beim Verbund:
    /// dort ist `linse` die, die zur Anzeige passt.
    public var zoom: Double
    public var belichtung: KameraAutomatik
    /// Korrektur der Belichtung in Blenden (bei Auto und Fest).
    public var korrektur: Double
    /// Belichtungszeit in Sekunden (bei Hand).
    public var verschlussS: Double
    /// ISO (bei Hand).
    public var iso: Double
    public var weiss: KameraAutomatik
    /// Farbtemperatur in Kelvin (bei Hand).
    public var kelvin: Double
    public var fokus: KameraAutomatik
    /// Fokus von nah (0) bis fern (1) (bei Hand).
    public var fokusLage: Double

    public init(linse: KameraLinse, aufloesung: Int = KameraFormat.zielBreite, bildrate: Int = KameraFormat.zielBildrate,
                codec: KameraCodec = .hevc, farbe: KameraFarbe = .sdr, stabilisierung: KameraStabilisierung = .aus,
                zoom: Double = 1, belichtung: KameraAutomatik = .auto, korrektur: Double = 0, verschlussS: Double = 1.0 / 50,
                iso: Double = 100, weiss: KameraAutomatik = .auto, kelvin: Double = 5600, fokus: KameraAutomatik = .auto,
                fokusLage: Double = 0.5) {
        self.linse = linse
        self.aufloesung = aufloesung
        self.bildrate = bildrate
        self.codec = codec
        self.farbe = farbe
        self.stabilisierung = stabilisierung
        self.zoom = zoom
        self.belichtung = belichtung
        self.korrektur = korrektur
        self.verschlussS = verschlussS
        self.iso = iso
        self.weiss = weiss
        self.kelvin = kelvin
        self.fokus = fokus
        self.fokusLage = fokusLage
    }
}

/// Was der Nutzer ändern kann. Was die Aufnahme beenden würde (Format, Linse), geht nur, solange nicht aufgenommen wird.
public enum KameraFeld: String, Codable, Hashable, Sendable, CaseIterable {
    case linse
    case aufloesung
    case bildrate
    case codec
    case farbe
    case stabilisierung
    case zoom
    case belichtung
    case weiss
    case fokus

    /// Lässt sich während der Aufnahme ändern, ohne sie zu beenden (Belichtung, Weißabgleich, Fokus, Zoom innerhalb der Linse).
    public var waehrendAufnahme: Bool {
        switch self {
        case .zoom, .belichtung, .weiss, .fokus: return true
        case .linse, .aufloesung, .bildrate, .codec, .farbe, .stabilisierung: return false
        }
    }

    /// Kurzes Wort über dem Wert.
    public var wort: String {
        switch self {
        case .linse: return "Linse"
        case .aufloesung: return "Auflösung"
        case .bildrate: return "B/s"
        case .codec: return "Codec"
        case .farbe: return "Farbe"
        case .stabilisierung: return "Stabi"
        case .zoom: return "Zoom"
        case .belichtung: return "Belichtung"
        case .weiss: return "Weiß"
        case .fokus: return "Fokus"
        }
    }

    public var symbol: String {
        switch self {
        case .linse: return "camera.aperture"
        case .aufloesung: return "rectangle.expand.vertical"
        case .bildrate: return "speedometer"
        case .codec: return "film"
        case .farbe: return "circle.lefthalf.filled"
        case .stabilisierung: return "hand.raised"
        case .zoom: return "plus.magnifyingglass"
        case .belichtung: return "sun.max"
        case .weiss: return "thermometer.sun"
        case .fokus: return "scope"
        }
    }
}

/// Ergebnis einer Wahl: die Einstellung, die wirklich geht, was sich dafür geändert hat, und wo die App Linse und Format findet.
public struct KameraAnpassung: Hashable, Sendable {
    public var einstellung: KameraEinstellung
    /// Felder, die sich angepasst haben (nicht das gewählte), in der Reihenfolge von `KameraFeld`.
    public var angepasst: [KameraFeld]
    /// Index in `KameraFaehigkeiten.linsen` und in deren `formate`; nil = das Gerät kann gar nichts.
    public var linsenIndex: Int?
    public var formatIndex: Int?

    public init(einstellung: KameraEinstellung, angepasst: [KameraFeld], linsenIndex: Int?, formatIndex: Int?) {
        self.einstellung = einstellung
        self.angepasst = angepasst
        self.linsenIndex = linsenIndex
        self.formatIndex = formatIndex
    }
}

/// Ein Wert, den das Blatt für ein Feld anbietet, mit dem, was ein Tipp darauf ergibt.
public struct KameraAngebot: Hashable, Sendable {
    /// Der Wert kurz, z. B. „4K“, „120“, „3×“, „HEVC“.
    public var wort: String
    public var gewaehlt: Bool
    /// Geht, ohne eine andere Wahl zu ändern.
    public var passt: Bool
    public var ergebnis: KameraAnpassung

    public init(wort: String, gewaehlt: Bool, passt: Bool, ergebnis: KameraAnpassung) {
        self.wort = wort
        self.gewaehlt = gewaehlt
        self.passt = passt
        self.ergebnis = ergebnis
    }
}
