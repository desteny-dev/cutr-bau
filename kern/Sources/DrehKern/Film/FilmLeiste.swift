import Foundation

// Auftrag FS1 (Konzept 13, 3.2–3.5): die Leiste unten auf der Film-Seite und was das Bild zeigt. Die Leiste zeigt nur, was jetzt geht.
// Stopp sitzt immer unten in der Mitte, genau an der Stelle des Aufnahme-Knopfs; ein eigenes „Pause“ gibt es nicht. Weiter ist ein
// eigener Knopf und ersetzt Stopp nie. Nach Stopp zeigt die Leiste Abspielen, Aufnahme und Nochmal (Auftrag FP).
// Stopp ist der Befehl `DrehBefehl.pause` (die Aufnahme endet, die Kamera stoppt; die nächste Aufnahme geht wieder, `DrehSeite.befehl`).

/// Die Knöpfe der Leiste.
public enum FilmKnopf: String, Hashable, Sendable, CaseIterable {
    case aufnahme
    case stopp
    case nochmal
    case weiter
    case abspielen
    case anhalten
    /// Die Werkzeuge im Schnitt.
    case take
    case uebergang
    case bRoll
    case tempo
}

/// Dreh oder Schnitt (der Schalter oben).
public enum FilmModus: String, Hashable, Sendable, CaseIterable {
    case dreh
    case schnitt
}

/// Was ein Knopf der Leiste auslöst.
public enum FilmBefehl: Hashable, Sendable {
    /// Ein Befehl an die Steuerung (`DrehSeite.ausfuehren`).
    case steuerung(DrehBefehl)
    /// Stopp im Nachlauf: die Aufnahme sofort beenden (`DrehSteuerung.fertig`).
    case nachlaufBeenden
    /// Nochmal nach dem Stopp: das zuletzt Gedrehte neu aufnehmen (`FilmSitzung.nochmal`, dann Aufnahme).
    case nochmalLetzte
    /// Den Film am Zeiger abspielen bzw. anhalten (macht die Seite).
    case abspielen
    case anhalten
    /// Schnitt: dieses Werkzeug wählen (macht die Seite).
    case werkzeug(FilmKnopf)
    /// Der Knopf steht in diesem Zustand nicht in der Leiste.
    case keiner
}

public struct FilmLeiste: Hashable, Sendable {
    public var links: FilmKnopf?
    /// Ein Knopf (Aufnahme oder Stopp) oder im Schnitt die Werkzeuge.
    public var mitte: [FilmKnopf]
    public var rechts: FilmKnopf?

    public init(links: FilmKnopf? = nil, mitte: [FilmKnopf], rechts: FilmKnopf? = nil) {
        self.links = links
        self.mitte = mitte
        self.rechts = rechts
    }

    /// Alle Knöpfe von links nach rechts.
    public var knoepfe: [FilmKnopf] { [links].compactMap { $0 } + mitte + [rechts].compactMap { $0 } }

    /// Die Aufnahme läuft (oder beginnt gleich): Countdown, Aufnahme, Nachlauf.
    public static func laeuft(_ phase: SteuerungsPhase?) -> Bool {
        phase == .countdown || phase == .aufnahme || phase == .nachlauf
    }

    /// Die Leiste in diesem Zustand (Tabelle Konzept 13, 3.3).
    /// - Parameters:
    ///   - phase: der Zustand der Steuerung (nil = noch kein Dreh).
    ///   - filmAmZeiger: am Zeiger liegt ein Take.
    ///   - spielt: der Film läuft gerade ab.
    ///   - nochmal: es gibt etwas eben Gedrehtes, das man neu aufnehmen kann (Auftrag FP: nach Stopp Abspielen · Aufnahme · Nochmal).
    public static func fuer(modus: FilmModus, phase: SteuerungsPhase?, filmAmZeiger: Bool, spielt: Bool,
                            nochmal: Bool = false) -> FilmLeiste {
        let abspielen: FilmKnopf = spielt ? .anhalten : .abspielen
        if modus == .schnitt {
            return FilmLeiste(links: abspielen, mitte: [.take, .uebergang, .bRoll, .tempo])
        }
        switch phase {
        case .countdown:
            return FilmLeiste(mitte: [.stopp])
        case .aufnahme, .nachlauf:
            return FilmLeiste(links: .nochmal, mitte: [.stopp], rechts: .weiter)
        case .bereit, .pause, .fertig, .alleBestaetigen, nil:
            return FilmLeiste(links: filmAmZeiger ? abspielen : nil, mitte: [.aufnahme], rechts: nochmal ? .nochmal : nil)
        }
    }

    /// Was ein Knopf in diesem Zustand auslöst. Aufnahme, Stopp, Nochmal und Weiter gehen über `DrehSeite.befehl` (Stopp = `pause`).
    public static func befehl(_ knopf: FilmKnopf, phase: SteuerungsPhase?) -> FilmBefehl {
        switch knopf {
        case .aufnahme:
            // Wartet ein Dreh „In einem durch“ auf das Bestätigen, beginnt Aufnahme wie nach „fertig“ einen neuen Dreh (kein Knopf
            // ohne Wirkung; auf der Film-Seite kommt der Zustand nicht vor, sie dreht dynamisch).
            if phase == .alleBestaetigen { return .steuerung(DrehSeite.befehl(knopf: .start, phase: .fertig)) }
            return .steuerung(DrehSeite.befehl(knopf: .start, phase: phase))
        case .stopp:
            if phase == .nachlauf { return .nachlaufBeenden }
            return .steuerung(DrehSeite.befehl(knopf: .stopp, phase: phase))
        case .nochmal:
            if !laeuft(phase) { return .nochmalLetzte }
            return .steuerung(DrehSeite.befehl(knopf: .nochmal, phase: phase))
        case .weiter:
            return .steuerung(DrehSeite.befehl(knopf: .weiter, phase: phase))
        case .abspielen: return .abspielen
        case .anhalten: return .anhalten
        case .take, .uebergang, .bRoll, .tempo: return .werkzeug(knopf)
        }
    }
}

/// Was das Bild der Film-Seite zeigt.
public enum FilmBild: Hashable, Sendable {
    /// Das Live-Bild der Kamera.
    case kamera
    /// Der Film am Zeiger.
    case film
    /// Am Zeiger liegt noch kein Take (`Titelkarte`).
    case titelkarte
    /// Der Film dieser Kamera ist noch nicht übertragen; der Ton läuft.
    case filmFehlt(KameraBuchstabe)

    /// Die Regel (Konzept 13, 3.2 und 3.5): Läuft die Aufnahme, zeigt das Bild die Kamera. Sonst zeigt es den Film nur, wenn man ihn
    /// ansieht (Zeiger gezogen, ins Lineal getippt); ohne Take am Zeiger die Titelkarte, fehlt der Film der gewählten Kamera, sagt das Bild es.
    /// - Parameters:
    ///   - siehtFilm: der Nutzer sieht den Film an (nicht das Live-Bild).
    ///   - takeAmZeiger: am Zeiger liegt ein Take.
    ///   - kamera: die Kamera, deren Bild gewählt ist (nil = die erste, die da ist).
    ///   - filmDa: die Kameras, deren Film zum Take am Zeiger schon da ist.
    public static func bestimmen(phase: SteuerungsPhase?, siehtFilm: Bool, takeAmZeiger: Bool, kamera: KameraBuchstabe?,
                                 filmDa: Set<KameraBuchstabe>) -> FilmBild {
        if FilmLeiste.laeuft(phase) || !siehtFilm { return .kamera }
        guard takeAmZeiger else { return .titelkarte }
        if let kamera, !filmDa.contains(kamera) { return .filmFehlt(kamera) }
        return .film
    }

    /// Der eine Satz im Bild: nur, wenn der Film fehlt („Film von Kamera B kommt noch“).
    public var satz: String? {
        guard case .filmFehlt(let kamera) = self, let name = PlanSeite.kameraText(kamera) else { return nil }
        return "Film von " + name + " kommt noch"
    }
}
