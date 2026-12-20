import Foundation

// Auftrag E03: Welche Kamera und wie das Bild in der Datei steht. Die echte Kamera (App, `EchteKamera`) richtet sich danach;
// die Regel steht nur hier.

/// Welche Kamera des iPhones aufnimmt.
public enum KameraSeite: String, Codable, Hashable, Sendable, CaseIterable {
    /// Die Kamera auf der Seite des Bildschirms (Standard, BESCHLOSSEN.md: Aufnahme mit der Frontkamera).
    case vorn
    /// Die Kamera auf der Rückseite.
    case hinten
}

/// Wie das Bild in der Datei steht.
public enum KameraLage: String, Codable, Hashable, Sendable, CaseIterable {
    /// Höher als breit (iPhone aufrecht).
    case hoch
    /// Breiter als hoch (iPhone quer).
    case quer
}

/// Was der Aufnahme-Dienst für einen Dreh einstellt: Kamera-Seite und Lage des Bildes.
public struct AufnahmeVorgabe: Codable, Hashable, Sendable {
    public var seite: KameraSeite
    public var lage: KameraLage

    public init(seite: KameraSeite = .vorn, lage: KameraLage = .hoch) {
        self.seite = seite
        self.lage = lage
    }

    /// Die Vorgabe für ein Video: Lage aus dem Bildformat seines Formats (`Format.vorlage.bildformat`). Hoch und quadratisch
    /// nehmen hoch auf (quadratisch wird im Schnitt aus der Mitte geschnitten), quer nimmt quer auf. Ohne Format (Video
    /// „Einzeln“): hoch.
    public static func aus(format: Format?, seite: KameraSeite = .vorn) -> AufnahmeVorgabe {
        AufnahmeVorgabe(seite: seite, lage: lage(format?.vorlage.bildformat))
    }

    /// Lage der Aufnahme für ein Bildformat (nil = ohne Format).
    public static func lage(_ bildformat: Bildformat?) -> KameraLage {
        switch bildformat {
        case .quer: return .quer
        case .hoch, .quadratisch, .none: return .hoch
        }
    }

    /// Drehung des Bildes in Grad, wie die Kamera des iPhones sie braucht (`videoRotationAngle`): hoch 90, quer 0.
    public var drehungGrad: Int {
        switch lage {
        case .hoch: return 90
        case .quer: return 0
        }
    }

    /// Breite und Höhe des Bildes in der Datei: Die Kamera liefert ihr Format quer (z. B. 3840 × 2160); hoch sind die Seiten
    /// getauscht.
    public func bildgroesse(_ format: KameraFormat) -> (breite: Int, hoehe: Int) {
        let lang = max(format.breite, format.hoehe)
        let kurz = min(format.breite, format.hoehe)
        switch lage {
        case .hoch: return (kurz, lang)
        case .quer: return (lang, kurz)
        }
    }
}
