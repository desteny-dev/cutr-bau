import Foundation

// Auftrag PF1 (Daten-Format 3) und PL1, Konzept 12 C1/C8: Im Plan gilt eine Angabe für alle Ebenen darunter, bis eine Ebene sie
// selbst nennt („Erben“). Hier steht diese Regel, einmal, für alle drei Angaben, die erben (Erb-Tabelle C1):
//   Ort        Video → Kapitel → Szene → Abschnitt
//   Kamera     Video → Kapitel → Szene → Abschnitt (früher nur Szene → Abschnitt; diese Sonderregel geht hier auf)
//   Sprech-Art Konto → Video → Kapitel → Szene (der Abschnitt hat keine eigene; eine Szene, die gesprochen wird, aber keinen Text
//              hat, ist immer „Frei“)
// Art der Szene, Titel und Text erben nicht. Die Dauer läuft umgekehrt: von unten nach oben (`PlanRechnung`, `PlanGliederung`).
// Es wird nichts kopiert: Fehlt ein Feld, gilt das von oben. Dreh, Schnitt, Übergabe und die Plan-Seite (`PlanBaum`) fragen hier.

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

/// Woher ein wirksamer Wert kommt (PL1).
public enum ErbeQuelle: Hashable, Sendable {
    /// Diese Ebene des Plans nennt ihn (die gefragte selbst = „eigen“, eine darüber = „geerbt“).
    case ebene(ErbeEbene)
    /// Niemand im Plan und am Video nennt ihn: es gilt die Vorgabe des Kontos (nur die Sprech-Art hat eine).
    case konto
    /// Die Szene wird gesprochen, hat aber keinen Text (nur Stichworte oder noch nichts): sie ist immer „Frei“.
    case ohneText
}

/// Ein Wert, der an einer Stelle des Plans gilt, und woher er kommt (PL1; für Kamera und Sprech-Art, der Ort hat `WirksamerOrt`).
public struct WirksameAngabe<Wert: Hashable & Sendable>: Hashable, Sendable {
    /// Der Wert; nil = niemand nennt einen (bei der Kamera: kein Wunsch, es gilt die Haupt-Kamera wie bisher).
    public let wert: Wert?
    /// Woher er kommt; nil, wenn es keinen gibt.
    public let quelle: ErbeQuelle?
    /// Die Ebene, für die gefragt wurde.
    public let fuer: ErbeEbene

    /// Die Ebene des Plans, die den Wert nennt; nil bei Vorgabe des Kontos, „ohne Text“ oder ohne Wert.
    public var von: ErbeEbene? {
        if case .ebene(let ebene)? = quelle { return ebene }
        return nil
    }

    /// Die gefragte Ebene nennt den Wert selbst.
    public var istEigen: Bool { von != nil && von == fuer }
    /// Der Wert kommt von einer Ebene darüber.
    public var istGeerbt: Bool { von != nil && von != fuer }
    /// Der Wert ist die Vorgabe des Kontos.
    public var istVorgabe: Bool { quelle == .konto }
}

/// Eine Stelle im Plan mit den Dingen auf dem Weg nach oben (PL1). Was es nicht gibt, ist nil und nennt nichts.
public struct ErbeStelle: Hashable, Sendable {
    public var kapitel: Abschnitt?
    public var szene: Teil?
    public var abschnitt: TeilAbschnitt?
    /// Die Ebene, für die gefragt wird.
    public var fuer: ErbeEbene

    /// Eine Stelle aus den Dingen selbst (wer schon durch den Plan läuft, muss nichts suchen). Die Ebene ist die tiefste, die
    /// angegeben ist; ohne alles das Video.
    public init(kapitel: Abschnitt? = nil, szene: Teil? = nil, abschnitt: TeilAbschnitt? = nil) {
        self.kapitel = kapitel
        self.szene = szene
        self.abschnitt = abschnitt
        fuer = Self.tiefste(kapitel: kapitel != nil, szene: szene != nil, abschnitt: abschnitt != nil)
    }

    /// Die tiefste angegebene Ebene; ohne alles das Video.
    static func tiefste(kapitel: Bool, szene: Bool, abschnitt: Bool) -> ErbeEbene {
        if abschnitt { return .abschnitt }
        if szene { return .szene }
        if kapitel { return .kapitel }
        return .video
    }

    /// Die Stelle zu Kennungen: ein Kapitel, eine Szene (`szene`; das Kapitel dazu findet die Regel selbst, `kapitel` darf
    /// fehlen) oder ein Abschnitt einer Szene (`abschnitt` mit `szene`). Die Ebene ist die tiefste gefragte, auch wenn es die
    /// Kennung im Plan nicht gibt (dann nennt diese Ebene nichts).
    public static func finden(in plan: Plan, kapitel: Kennung? = nil, szene: Kennung? = nil, abschnitt: Kennung? = nil) -> ErbeStelle {
        var kapitelWert = kapitel.flatMap { id in plan.abschnitte.first { $0.id == id } }
        var szeneWert: Teil?
        if let szene {
            if kapitelWert == nil {
                kapitelWert = plan.abschnitte.first { k in k.teile.contains { $0.id == szene } }
            }
            szeneWert = kapitelWert?.teile.first { $0.id == szene }
        }
        let abschnittWert = abschnitt.flatMap { id in szeneWert?.abschnitte?.first { $0.id == id } }
        var stelle = ErbeStelle(kapitel: kapitelWert, szene: szeneWert, abschnitt: abschnittWert)
        stelle.fuer = tiefste(kapitel: kapitel != nil, szene: szene != nil, abschnitt: abschnitt != nil)
        return stelle
    }
}

public enum PlanErbe {
    /// Der wirksame Ort für eine Stelle im Plan: die nächste Ebene von unten nach oben, die einen Ort nennt.
    /// Die Stelle ist ein Kapitel, eine Szene (`szene`; das Kapitel dazu findet die Regel selbst, `kapitel` darf fehlen) oder ein
    /// Abschnitt einer Szene (`abschnitt` mit `szene`). Was es im Plan nicht gibt, zählt als „nennt keinen Ort“.
    public static func ort(in plan: Plan, kapitel: Kennung? = nil, szene: Kennung? = nil, abschnitt: Kennung? = nil) -> WirksamerOrt {
        ort(in: plan, stelle: ErbeStelle.finden(in: plan, kapitel: kapitel, szene: szene, abschnitt: abschnitt))
    }

    /// Der wirksame Ort für eine Stelle, deren Dinge man schon hat.
    public static func ort(in plan: Plan, stelle: ErbeStelle) -> WirksamerOrt {
        let kette: [(ErbeEbene, Kennung?)] = [
            (.abschnitt, stelle.abschnitt?.ortId),
            (.szene, stelle.szene?.ortId),
            (.kapitel, stelle.kapitel?.ortId),
            (.video, plan.ortId),
        ]
        let r = aufloesen(kette, fuer: stelle.fuer)
        return WirksamerOrt(ortId: r.wert, von: r.von, fuer: stelle.fuer)
    }

    /// Der wirksame Kamera-Wunsch für eine Stelle im Plan (Video → Kapitel → Szene → Abschnitt). nil-Wert = kein Wunsch: dann
    /// wählt `Kamerawahl` wie bisher die Haupt-Kamera. Kennungen wie bei `ort(in:kapitel:szene:abschnitt:)`.
    public static func kamera(
        in plan: Plan, kapitel: Kennung? = nil, szene: Kennung? = nil, abschnitt: Kennung? = nil
    ) -> WirksameAngabe<KameraBuchstabe> {
        kamera(in: plan, stelle: ErbeStelle.finden(in: plan, kapitel: kapitel, szene: szene, abschnitt: abschnitt))
    }

    /// Der wirksame Kamera-Wunsch für eine Stelle, deren Dinge man schon hat.
    public static func kamera(in plan: Plan, stelle: ErbeStelle) -> WirksameAngabe<KameraBuchstabe> {
        let kette: [(ErbeEbene, KameraBuchstabe?)] = [
            (.abschnitt, stelle.abschnitt?.kameraWunsch),
            (.szene, stelle.szene?.kameraWunsch),
            (.kapitel, stelle.kapitel?.kameraWunsch),
            (.video, plan.kameraWunsch),
        ]
        return aufloesen(kette, fuer: stelle.fuer)
    }

    /// Die wirksame Sprech-Art für eine Stelle im Plan (Konto → Video → Kapitel → Szene; ein Abschnitt hat die seiner Szene).
    /// Hat immer einen Wert. Die Stufe „Video“ ist `Video.drehText` (der Plan selbst hat keine), die Stufe „Konto“ die
    /// Vorgabe des Nutzers (`Nutzer.drehText`); ohne `video` zählt nur das Konto. Eine Szene, die gesprochen wird, aber keinen
    /// Text hat (`PlanRechnung.wirdGesprochen`), ist immer „Frei“ (Quelle `ohneText`).
    public static func sprechArt(
        in plan: Plan, video: Video?, vorgabe: DrehTextModus,
        kapitel: Kennung? = nil, szene: Kennung? = nil, abschnitt: Kennung? = nil
    ) -> WirksameAngabe<DrehTextModus> {
        sprechArt(in: plan, video: video, vorgabe: vorgabe,
                  stelle: ErbeStelle.finden(in: plan, kapitel: kapitel, szene: szene, abschnitt: abschnitt))
    }

    /// Die wirksame Sprech-Art für eine Stelle, deren Dinge man schon hat.
    public static func sprechArt(
        in plan: Plan, video: Video?, vorgabe: DrehTextModus, stelle: ErbeStelle
    ) -> WirksameAngabe<DrehTextModus> {
        if stelle.fuer >= .szene, let szene = stelle.szene, szene.art == .sprechen, !PlanRechnung.wirdGesprochen(szene) {
            return WirksameAngabe(wert: .frei, quelle: .ohneText, fuer: stelle.fuer)
        }
        let kette: [(ErbeEbene, DrehTextModus?)] = [
            (.szene, stelle.szene?.sprechArt),
            (.kapitel, stelle.kapitel?.sprechArt),
            (.video, video?.drehText),
        ]
        let r = aufloesen(kette, fuer: stelle.fuer)
        if r.wert != nil { return r }
        let wert = video?.wirksamerDrehText(vorgabe: vorgabe) ?? vorgabe
        return WirksameAngabe(wert: wert, quelle: .konto, fuer: stelle.fuer)
    }

    /// Von unten nach oben: die erste Ebene (nicht tiefer als die gefragte), die einen Wert nennt, gilt.
    private static func aufloesen<Wert: Hashable & Sendable>(
        _ kette: [(ErbeEbene, Wert?)], fuer gefragt: ErbeEbene
    ) -> WirksameAngabe<Wert> {
        for (ebene, wert) in kette where ebene <= gefragt {
            if let wert { return WirksameAngabe(wert: wert, quelle: .ebene(ebene), fuer: gefragt) }
        }
        return WirksameAngabe(wert: nil, quelle: nil, fuer: gefragt)
    }
}
