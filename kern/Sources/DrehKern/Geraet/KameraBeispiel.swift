import Foundation

// Auftrag KE: nachgebaute Fähigkeiten-Listen für Tests, Katalog und Simulator (erfunden, keinem Gerät abgeschrieben):
// ein altes iPhone (eine Linse hinten, vorn nur Full HD), ein iPhone mit quadratischer Frontkamera, drei Linsen hinten.

public enum KameraBeispiel {
    static func rate(_ bis: Double) -> [BildrateBereich] { [BildrateBereich(von: 1, bis: bis)] }

    /// Altes iPhone hinten: nur Weitwinkel, 4K bis 30, Full HD bis 60, 720p bis 240 (kein Film-Format), ein Foto-Format.
    public static let altHinten = KameraFaehigkeiten(seite: .hinten, linsen: [
        LinsenFaehigkeit(linse: .weit, sichtfeldGrad: 64, zoomBis: 6, formate: [
            FormatFaehigkeit(breite: 1280, hoehe: 720, raten: rate(240)),
            FormatFaehigkeit(breite: 1920, hoehe: 1080, raten: rate(60)),
            FormatFaehigkeit(breite: 3840, hoehe: 2160, raten: rate(30)),
            FormatFaehigkeit(breite: 4032, hoehe: 3024, raten: rate(30)),
        ], weissVonHand: false),
    ])

    /// Altes iPhone vorn: Full HD bis 30.
    public static let altVorn = KameraFaehigkeiten(seite: .vorn, linsen: [
        LinsenFaehigkeit(linse: .vorn, sichtfeldGrad: 60, zoomBis: 2, formate: [
            FormatFaehigkeit(breite: 1280, hoehe: 720, raten: rate(60)),
            FormatFaehigkeit(breite: 1920, hoehe: 1080, raten: rate(30)),
        ], belichtungVonHand: false, fokusVonHand: false),
    ])

    /// Quadratische Frontkamera: 4K 16:9 ohne und mit wählbarem Ausschnitt, Full HD mit Ausschnitt bis 60, ein Foto-Format.
    public static let quadratVorn = KameraFaehigkeiten(seite: .vorn, linsen: [
        LinsenFaehigkeit(linse: .vorn, sichtfeldGrad: 85, zoomBis: 3, formate: [
            FormatFaehigkeit(breite: 4032, hoehe: 3024, raten: rate(30)),
            FormatFaehigkeit(breite: 3840, hoehe: 2160, raten: rate(30)),
            FormatFaehigkeit(breite: 3840, hoehe: 2160, raten: rate(30), ausschnitt: true, farben: [.sdr, .hdr]),
            FormatFaehigkeit(breite: 1920, hoehe: 1080, raten: rate(60), ausschnitt: true),
        ]),
    ])

    /// Drei Linsen hinten: Ultraweit (4K bis 60), Weitwinkel (4K bis 120, HDR und Log, alle Stabilisierungen), Tele (4K bis 60, HDR).
    public static let dreiHinten = KameraFaehigkeiten(seite: .hinten, linsen: [
        LinsenFaehigkeit(linse: .ultraweit, sichtfeldGrad: 106, zoomBis: 2, formate: [
            FormatFaehigkeit(breite: 3840, hoehe: 2160, raten: rate(60)),
            FormatFaehigkeit(breite: 1920, hoehe: 1080, raten: rate(120)),
        ], fokusVonHand: false),
        LinsenFaehigkeit(linse: .weit, sichtfeldGrad: 70, zoomBis: 10, formate: [
            FormatFaehigkeit(breite: 3840, hoehe: 2160, raten: rate(120), farben: [.sdr, .hdr, .log],
                             stabilisierung: [.aus, .standard, .kino, .stark], isoVon: 32, isoBis: 3200),
            FormatFaehigkeit(breite: 1920, hoehe: 1080, raten: rate(240), farben: [.sdr, .hdr]),
        ]),
        LinsenFaehigkeit(linse: .tele, sichtfeldGrad: 16, zoomBis: 10, formate: [
            FormatFaehigkeit(breite: 3840, hoehe: 2160, raten: rate(60), farben: [.sdr, .hdr], isoVon: 50, isoBis: 1600),
            FormatFaehigkeit(breite: 1920, hoehe: 1080, raten: rate(60)),
        ]),
    ], codecs: [.hevc, .h264, .prores])

    /// Dieselben drei Linsen (0,5 · 1 · 5) und dazu der Verbund: 4K bis 60, ohne Log, von Hand nichts – wie Apples virtuelle Kamera.
    public static let verbundHinten: KameraFaehigkeiten = {
        var f = dreiHinten
        for (i, faktor) in [0.5, 1, 5].enumerated() { f.linsen[i].faktor = faktor }
        f.linsen[0].fokusVonHand = true
        f.linsen.append(LinsenFaehigkeit(linse: .weit, sichtfeldGrad: 106, zoomBis: 30, formate: [
            FormatFaehigkeit(breite: 3840, hoehe: 2160, raten: rate(60), farben: [.sdr, .hdr],
                             stabilisierung: [.aus, .standard, .kino]),
            FormatFaehigkeit(breite: 1920, hoehe: 1080, raten: rate(60)),
        ], belichtungVonHand: false, weissVonHand: false, fokusVonHand: false,
           faktor: 0.5, verbund: [.ultraweit, .weit, .tele]))
        return f
    }()

    /// Für den Simulator und den Katalog: die Seite eines erfundenen neuen iPhones.
    public static func neu(_ seite: KameraSeite) -> KameraFaehigkeiten {
        seite == .hinten ? verbundHinten : quadratVorn
    }
}
