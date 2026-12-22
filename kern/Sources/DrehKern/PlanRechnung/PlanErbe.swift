import Foundation

// Auftrag PF1 (Daten-Format 3), Konzept 12 C1/C8: Im Plan gilt eine Angabe für alle Ebenen darunter, bis eine Ebene sie selbst
// nennt („Erben“). Hier steht die Regel für den **Ort** (Video → Kapitel → Szene → Abschnitt). Die Regel für die Kamera-Wünsche
// (`kameraWunsch`) steht weiter dort, wo sie schon war (`TakeLage` u. a.); Sprech-Art und Kamera ordnet der Auftrag PL1 hier ein.

/// Die Ebenen des Plans, von oben nach unten. (Die Oberfläche sagt Kapitel, Szene, Abschnitt; im Modell heißen sie
/// `Abschnitt`, `Teil`, `TeilAbschnitt`.)
public enum ErbeEbene: Int, Hashable, Sendable, Comparable, CaseIterable {
    case video
    case kapitel
    case szene
    case abschnitt

    public static func < (links: ErbeEbene, rechts: ErbeEbene) -> Bool { links.rawValue < rechts.rawValue }
}

/// Der Ort, der an einer Stelle des Plans gilt, und woher er kommt.
public struct WirksamerOrt: Hashable, Sendable {
    /// Der Ort; nil = auf dem ganzen Weg von oben bis hierher nennt keine Ebene einen.
    public let ortId: Kennung?
    /// Die Ebene, die den Ort nennt; nil, wenn es keinen gibt.
    public let von: ErbeEbene?
    /// Die Ebene, für die gefragt wurde.
    public let fuer: ErbeEbene

    /// Die Ebene nennt den Ort selbst.
    public var istEigen: Bool { von != nil && von == fuer }
    /// Der Ort kommt von einer Ebene darüber.
    public var istGeerbt: Bool { von != nil && von != fuer }
}

public enum PlanErbe {
    /// Der wirksame Ort für eine Stelle im Plan: die nächste Ebene von unten nach oben, die einen Ort nennt.
    /// Die Stelle ist ein Kapitel, eine Szene (`szene`; das Kapitel dazu findet die Regel selbst, `kapitel` darf fehlen) oder ein
    /// Abschnitt einer Szene (`abschnitt` mit `szene`). Was es im Plan nicht gibt, zählt als „nennt keinen Ort“.
    public static func ort(in plan: Plan, kapitel: Kennung? = nil, szene: Kennung? = nil, abschnitt: Kennung? = nil) -> WirksamerOrt {
        var kapitelWert = kapitel.flatMap { id in plan.abschnitte.first { $0.id == id } }
        var szeneWert: Teil?
        if let szene {
            if kapitelWert == nil {
                kapitelWert = plan.abschnitte.first { k in k.teile.contains { $0.id == szene } }
            }
            szeneWert = kapitelWert?.teile.first { $0.id == szene }
        }
        let abschnittWert = abschnitt.flatMap { id in szeneWert?.abschnitte?.first { $0.id == id } }

        let gefragt: ErbeEbene
        if abschnitt != nil {
            gefragt = .abschnitt
        } else if szene != nil {
            gefragt = .szene
        } else if kapitel != nil {
            gefragt = .kapitel
        } else {
            gefragt = .video
        }

        // Von unten nach oben: der erste, der einen Ort nennt, gilt.
        let kette: [(ErbeEbene, Kennung?)] = [
            (.abschnitt, abschnittWert?.ortId),
            (.szene, szeneWert?.ortId),
            (.kapitel, kapitelWert?.ortId),
            (.video, plan.ortId),
        ]
        for (ebene, ort) in kette where ebene <= gefragt {
            if let ort { return WirksamerOrt(ortId: ort, von: ebene, fuer: gefragt) }
        }
        return WirksamerOrt(ortId: nil, von: nil, fuer: gefragt)
    }
}
