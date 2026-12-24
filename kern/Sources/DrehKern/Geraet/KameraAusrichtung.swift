import Foundation

// Wie Vorschau und Aufnahme gedreht werden (neu 24.12.).
//
// Zwei Fragen, die man nicht vermischen darf:
// 1. Steht das Bild aufrecht? Das weiß nur das iPhone (`AVCaptureDevice.RotationCoordinator`). Sein Winkel gilt immer.
// 2. Ist das fertige Bild hoch oder quer? Das folgt aus den echten Maßen des Bildes (bei 0 Grad) und diesem Winkel.
//
// Ursache des gedrehten Bildes (20.–24.12.): Hier stand „90 Grad = hochkant, 0 Grad = quer“. Das galt bis iPhone 16. Ab
// iPhone 17 ist der Sensor der Frontkamera anders eingebaut: aufrecht gehalten meldet sie 0 Grad. Die alte Regel hielt das für
// „falsch gehalten“ und drehte das Bild um 90 Grad. Darum gibt es hier keinen festen Winkel mehr für „hoch“ oder „quer“.

public enum KameraAusrichtung {
    /// Der Winkel auf das nächste Vielfache von 90 Grad gerundet, im Bereich 0 … 270.
    public static func einrasten(_ grad: Double) -> Int {
        guard grad.isFinite else { return 0 }
        let viertel = Int((grad / 90).rounded())
        let rest = (viertel % 4 + 4) % 4
        return rest * 90
    }

    /// Ob dieser Winkel Breite und Höhe tauscht.
    public static func tauschtSeiten(winkel: Int) -> Bool {
        winkel == 90 || winkel == 270
    }

    /// Hoch oder quer: das Bild mit den Maßen `breite` × `hoehe` (so liefert es die Kamera bei 0 Grad), um `winkel` gedreht.
    public static func bildLage(breite: Int, hoehe: Int, winkel: Int) -> KameraLage {
        let tauscht = tauschtSeiten(winkel: winkel)
        let b = tauscht ? hoehe : breite
        let h = tauscht ? breite : hoehe
        return b > h ? .quer : .hoch
    }

    /// Wie der Ausschnitt auf dem Sensor liegen muss, damit das fertige Bild die Lage `ziel` hat (nur Kameras mit quadratischem
    /// Sensor können das wählen: Sie filmen quer, obwohl man das iPhone aufrecht hält).
    public static func ausschnittLage(ziel: KameraLage, winkel: Int) -> KameraLage {
        guard tauschtSeiten(winkel: winkel) else { return ziel }
        return ziel == .hoch ? .quer : .hoch
    }

    /// Der Satz, wenn das fertige Bild nicht die Lage des Videos hat; nil, wenn sie passt.
    public static func hinweis(ziel: KameraLage, bild: KameraLage) -> String? {
        guard ziel != bild else { return nil }
        switch ziel {
        case .quer: return AusrichtungSaetze.querHalten
        case .hoch: return AusrichtungSaetze.hochHalten
        }
    }
}

public enum AusrichtungSaetze {
    public static let querHalten = "Das Video ist quer: iPhone quer halten"
    public static let hochHalten = "Das Video ist hochkant: iPhone aufrecht halten"
}
