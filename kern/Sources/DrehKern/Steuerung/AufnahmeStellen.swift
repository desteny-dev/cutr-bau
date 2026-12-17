import Foundation

// Auftrag D8, Punkt 7: Die Regeln der neuen Aufnahme-Seite, die keine Rechnung der Timeline selbst sind: der Stand einer Stelle
// (Rand der Pille), die Wiedergabe eines schon gedrehten Takes beim Zurückscrollen, die Stufen des Texts (Größe und Deckkraft je
// Zeile). Die Oberfläche rechnet nichts: sie zeichnet, was hier steht.

/// Wie weit eine Stelle des Plans (Kapitel, Szene, Abschnitt) gedreht ist. Der Rand der Pille in der großen Timeline zeigt es:
/// grün = fertig, orange = in Arbeit, grau = offen. „Aktiv“ (weißer Rand) ist keine Stufe: Es zeigt, wo der Zeiger steht.
public enum AufnahmeStellenStand: String, Hashable, Sendable, CaseIterable {
    case offen
    case inArbeit = "in_arbeit"
    case fertig

    /// Das Wort zum Vorlesen.
    public var wort: String {
        switch self {
        case .offen: return "offen"
        case .inArbeit: return "in Arbeit"
        case .fertig: return "fertig"
        }
    }

    /// Der Stand einer Szene aus ihren Takes: kein Take = offen; der Take, der gilt, ist fixiert oder „gut“ = fertig;
    /// sonst (schlecht, teils gut, noch nicht bewertet) = in Arbeit.
    public static func szene(takes: [AufnahmeTakeEingabe], wunsch: Int?) -> AufnahmeStellenStand {
        guard let gilt = AufnahmeTakes.gewaehlt(takes, wunsch: wunsch) else { return .offen }
        if gilt.fixiert || gilt.bewertung == .gut { return .fertig }
        return .inArbeit
    }

    /// Der Stand eines Kapitels aus den Ständen seiner Szenen, die vor der Kamera gedreht werden (B-Roll und Bildschirm zählen nicht):
    /// alle fertig = fertig, alle offen (oder keine) = offen, sonst in Arbeit.
    public static func zusammen(_ staende: [AufnahmeStellenStand]) -> AufnahmeStellenStand {
        if staende.isEmpty || staende.allSatisfy({ $0 == .offen }) { return .offen }
        if staende.allSatisfy({ $0 == .fertig }) { return .fertig }
        return .inArbeit
    }
}

/// Das Zurückscrollen: Der Zeiger steht auf einer schon gedrehten Stelle, und der Kamera-Bereich zeigt die Aufnahme dieses Takes
/// statt Live. Es sieht anders aus als Live: Hinweis „Wiedergabe Take 1“, kein roter Punkt, ein Knopf „Live“ zurück.
public struct AufnahmeWiedergabe: Hashable, Sendable {
    /// Der Take, der abgespielt wird (der, der für die Szene gilt).
    public var takeNummer: Int
    /// Wie weit im Take der Zeiger steht (ms ab Anfang der Aufnahme, nicht kleiner als der Anfang des nutzbaren Bereichs).
    public var positionMs: Int
    /// „0:07“.
    public var positionText: String

    /// „Wiedergabe Take 1“.
    public var hinweis: String { "Wiedergabe Take " + String(takeNummer) }
    /// Das Wort des Knopfs zurück zur Kamera.
    public static let liveWort = "Live"
    /// Die Wiedergabe trägt keinen roten Punkt (der gehört der Aufnahme).
    public var mitRotemPunkt: Bool { false }

    /// Die Wiedergabe gibt es nur, wenn nicht gerade aufgenommen wird, der Nutzer zurückgescrollt hat (nicht „Live“ gewählt hat)
    /// und die Stelle einen Take hat. Die Position im Take ist der Abstand des Zeigers zum Anfang der Szene, geklemmt auf den Take.
    public static func pruefen(
        zurueckgescrollt: Bool, aufnahmeLaeuft: Bool, take: AufnahmeTakeEingabe?, szeneVonMs: Int, zeigerMs: Int
    ) -> AufnahmeWiedergabe? {
        guard zurueckgescrollt, !aufnahmeLaeuft, let take else { return nil }
        let ende = max(0, take.dauerMs)
        let position = min(ende, max(take.vonMs, zeigerMs - szeneVonMs))
        return AufnahmeWiedergabe(takeNummer: take.nummer, positionMs: position, positionText: DauerText.uhr(ms: position))
    }
}

/// Die Stufen des Texts: wie groß und wie deutlich eine Zeile ist, je nach Abstand zur Zeile, die gerade dran ist.
/// Klein: die aktuelle Zeile groß, die davor und danach kleiner (und grau). Groß: mehr Zeilen, die aktuelle deutlich größer.
public enum AufnahmeTextStil {
    /// Wie viele Zeilen vor und nach der aktuellen stehen.
    public static func fenster(gross: Bool) -> (davor: Int, danach: Int) {
        gross ? (3, 8) : (1, 1)
    }

    /// Faktor auf die Grundgröße der aktuellen Zeile (1 = so groß wie die aktuelle). Die aktuelle ist immer deutlich größer.
    public static func skala(abstand: Int, gross: Bool) -> Double {
        if abstand == 0 { return 1 }
        return gross ? 0.58 : 0.6
    }

    /// Wie deutlich die Zeile ist (1 = voll). Nur im großen Text blenden die fernen Zeilen weich aus; die Nachbarn bleiben lesbar.
    public static func deckkraft(abstand: Int, gross: Bool) -> Double {
        let ferne = abs(abstand)
        if ferne <= 1 { return 1 }
        guard gross else { return 1 }
        return ferne == 2 ? 0.75 : 0.5
    }

    /// Die Zeitstempel sind dezent: so deutlich wie der Nebentext, nie fett.
    public static let zeitstempelDezent = true
}
