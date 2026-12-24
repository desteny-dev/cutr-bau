import Foundation

// Der Plattform-Filter der Übersicht auf Start (Auftrag D2): Gesamt · YouTube · Instagram · TikTok · Pinterest.
// Die Oberfläche rechnet nichts: Welche Auswahl es gibt, was „weiter“ heißt, alle Summen, der Vergleich der
// Plattformen und der Durchschnitt kommen von hier.

/// Was die Seite Start zeigt: alle Plattformen zusammen oder eine einzelne.
public enum ZahlenAuswahl: Hashable, Sendable {
    case gesamt
    case plattform(Plattform)

    /// „Gesamt“, „YouTube“ …
    public var titel: String {
        switch self {
        case .gesamt: return "Gesamt"
        case .plattform(let plattform): return plattform.name
        }
    }

    /// Die Plattform, falls es eine einzelne ist.
    public var einzelne: Plattform? {
        if case .plattform(let plattform) = self { return plattform }
        return nil
    }

    /// Die Auswahl, die es gibt: „Gesamt“, dann die Plattformen in der festen Reihenfolge (YouTube, Instagram, TikTok, Pinterest).
    /// Nur Plattformen, zu denen es Zahlen gibt (die also verbunden sind); doppelte zählen einmal.
    public static func optionen(verbunden: [Plattform]) -> [ZahlenAuswahl] {
        let dabei = Set(verbunden)
        return [ZahlenAuswahl.gesamt] + Plattform.allCases.filter { dabei.contains($0) }.map { ZahlenAuswahl.plattform($0) }
    }

    /// Die nächste Auswahl der Reihe; nach der letzten wieder „Gesamt“. Ist die Auswahl nicht dabei, beginnt es bei „Gesamt“.
    public func naechste(in optionen: [ZahlenAuswahl]) -> ZahlenAuswahl {
        guard let stelle = optionen.firstIndex(of: self) else { return optionen.first ?? .gesamt }
        return optionen[(stelle + 1) % optionen.count]
    }

    /// Diese Auswahl, wenn es sie gibt, sonst „Gesamt“ (z. B. nach einem Kanal-Wechsel).
    public func gueltig(in optionen: [ZahlenAuswahl]) -> ZahlenAuswahl {
        optionen.contains(self) ? self : .gesamt
    }
}

/// Aufrufe einer Plattform an den einzelnen Tagen.
public struct PlattformAufrufe: Hashable, Sendable {
    public var plattform: Plattform
    public var tage: [TagesAufrufe]

    public init(plattform: Plattform, tage: [TagesAufrufe]) {
        self.plattform = plattform
        self.tage = tage
    }
}

/// Eine Zeile im Vergleich der Plattformen („Gesamt“).
public struct PlattformVergleich: Hashable, Sendable {
    public var plattform: Plattform
    public var follower: Int
    /// Im Kurz-Format: „12k“.
    public var followerText: String
    /// Aufrufe in den letzten 7 Tagen.
    public var aufrufe: Int
    /// Im Kurz-Format: „6,8k“.
    public var aufrufeText: String
    /// Länge des Balkens: 0 … 1000, die Plattform mit den meisten Aufrufen hat 1000.
    public var anteilPromille: Int
    /// false = die Plattform liefert keine Follower: `followerText` ist „–“ (`follower` ist dann 0, zählt aber nirgends mit).
    public var hatFollower: Bool
    /// false = die Plattform liefert keine Tageswerte: `aufrufeText` ist „–“ (`aufrufe` ist dann 0, zählt aber nirgends mit).
    public var hatAufrufe: Bool
}

/// Was die Box „Zahlen“ auf Start für eine Auswahl zeigt.
public struct UebersichtSicht: Hashable, Sendable {
    public var auswahl: ZahlenAuswahl
    /// Follower: bei „Gesamt“ die Summe aller Plattformen. Kurz-Format.
    public var followerText: String
    /// „+394“, „−8“, „±0“ bzw. „–“ (Zuwachs in 7 Tagen).
    public var zuwachsText: String
    /// Die kleine Zeile unter den Followern: „+394 in 7 Tagen“; „–“ ohne Angabe.
    public var followerZeile: String
    public var woche: AufrufeWoche
    /// Aufrufe der 7 Tage im Kurz-Format („13,6k“), für die große Zahl der Hälfte.
    public var aufrufeKurzText: String
    /// Die kleine Zeile unter den Aufrufen: „+18 % zur Vorwoche“; ohne Vorwoche „in 7 Tagen“.
    public var aufrufeZeile: String
    /// „Ø 1.950 am Tag“: Summe der 7 Tage durch 7, kaufmännisch gerundet; ohne Tageswerte „Ø –“.
    public var durchschnittText: String
    /// false = diese Auswahl hat keine Tageswerte (die Plattform liefert sie nicht): Aufrufe und Durchschnitt zeigen „–“, nicht „0“.
    public var hatAufrufe: Bool
    /// Nur bei „Gesamt“: eine Zeile je Plattform, die meisten Aufrufe zuerst.
    public var vergleich: [PlattformVergleich]
}

extension UebersichtZahlen {
    /// Die Plattformen, zu denen es Zahlen gibt (Follower oder Aufrufe).
    public var plattformen: [Plattform] {
        var liste: [Plattform] = []
        for plattform in follower.map(\.plattform) + plattformTage.map(\.plattform) where !liste.contains(plattform) {
            liste.append(plattform)
        }
        return liste
    }

    /// Die Auswahl, die es für diese Zahlen gibt.
    public var auswahlOptionen: [ZahlenAuswahl] {
        ZahlenAuswahl.optionen(verbunden: plattformen)
    }

    /// Auftrag PE: Ob es überhaupt eine Zahl gibt, die der Verlauf zeigen kann. Ohne sie fehlt der Knopf „Verlauf“ auf Start
    /// (sonst öffnete er eine Seite voller „–“).
    public var hatVerlauf: Bool {
        !follower.isEmpty || !tage.isEmpty
            || plattformTage.contains { !$0.tage.isEmpty }
            || followerTage.contains { !$0.tage.isEmpty }
    }
}

extension UebersichtZahlen {
    /// Die Aufrufe je Tag für eine Auswahl. Die Regel steht nur hier (`Uebersicht.sicht` und `Uebersicht.verlauf` rufen sie auf).
    /// Eine Plattform: ihre Tage. „Gesamt“: die Summe der Plattformen (alle ihre Tage; Tage derselben Zahl werden addiert).
    /// Hat keine Plattform Tageswerte, gilt die alte Gesamt-Liste `tage`. nil = keine Tageswerte („–“, nie „0“).
    public func aufrufeTage(fuer auswahl: ZahlenAuswahl) -> [TagesAufrufe]? {
        let ergebnis: [TagesAufrufe]
        switch auswahl {
        case .gesamt:
            let jePlattform = plattformTage.flatMap(\.tage)
            ergebnis = jePlattform.isEmpty ? tage : jePlattform
        case .plattform(let plattform):
            ergebnis = plattformTage.filter { $0.plattform == plattform }.flatMap(\.tage)
        }
        return ergebnis.isEmpty ? nil : ergebnis
    }
}

extension Uebersicht {
    /// Die Sicht auf die Zahlen für eine Auswahl.
    /// „Gesamt“ ist die Summe der Plattformen (`aufrufeTage(fuer:)`); hat nur eine Plattform Zahlen, ist es genau diese.
    /// Eine Auswahl ohne Tageswerte zeigt „–“ (Aufrufe, Säulen, Summe) und „Ø –“, nicht „0“.
    public static func sicht(_ zahlen: UebersichtZahlen, auswahl: ZahlenAuswahl, heute: Kalendertag) -> UebersichtSicht {
        let gueltig = auswahl.gueltig(in: zahlen.auswahlOptionen)
        let stande: [FollowerStand]
        switch gueltig {
        case .gesamt:
            stande = zahlen.follower
        case .plattform(let plattform):
            stande = zahlen.follower.filter { $0.plattform == plattform }
        }
        let tage = zahlen.aufrufeTage(fuer: gueltig)
        let hatAufrufe = tage != nil
        var woche = aufrufe(tage ?? [], heute: heute)
        if !hatAufrufe {
            woche.summeText = ZahlenText.fehlt
            woche.saeulen = woche.saeulen.map { saeule -> AufrufeSaeule in
                var ohneWert = saeule
                ohneWert.aufrufeText = ZahlenText.fehlt
                return ohneWert
            }
        }
        let follower = stande.reduce(0) { $0 + $1.follower }
        let zuwaechse = stande.compactMap(\.zuwachs)
        let zuwachs: Int? = zuwaechse.isEmpty ? nil : zuwaechse.reduce(0, +)
        return UebersichtSicht(
            auswahl: gueltig,
            followerText: stande.isEmpty ? ZahlenText.fehlt : ZahlenText.kurz(follower),
            zuwachsText: vorzeichenText(zuwachs),
            followerZeile: zuwachs.map { vorzeichenText($0) + " in 7 Tagen" } ?? ZahlenText.fehlt,
            woche: woche,
            aufrufeKurzText: hatAufrufe ? ZahlenText.kurz(woche.summe) : ZahlenText.fehlt,
            aufrufeZeile: woche.veraenderungText ?? "in 7 Tagen",
            durchschnittText: durchschnittText(summe: hatAufrufe ? woche.summe : nil),
            hatAufrufe: hatAufrufe,
            vergleich: gueltig == .gesamt ? vergleich(zahlen, heute: heute) : [])
    }

    /// „Ø 1.950 am Tag“; ohne Summe (keine Tageswerte) „Ø –“.
    static func durchschnittText(summe: Int?) -> String {
        guard let summe else { return "Ø " + ZahlenText.fehlt }
        let tage = Uebersicht.tage
        let schnitt = (summe + tage / 2) / tage
        return "Ø " + ZahlenText.genau(schnitt) + " am Tag"
    }

    /// Eine Zeile je Plattform mit Zahlen, die meisten Aufrufe zuerst (bei gleichen Aufrufen die feste Reihenfolge der Plattformen;
    /// Plattformen ohne Tageswerte am Ende, mit „–“).
    static func vergleich(_ zahlen: UebersichtZahlen, heute: Kalendertag) -> [PlattformVergleich] {
        var zeilen: [(plattform: Plattform, follower: Int?, aufrufe: Int?)] = []
        for plattform in zahlen.plattformen {
            let stande = zahlen.follower.filter { $0.plattform == plattform }
            let follower: Int? = stande.isEmpty ? nil : stande.reduce(0) { $0 + $1.follower }
            let tage = zahlen.aufrufeTage(fuer: .plattform(plattform))
            let summe: Int? = tage.map { Uebersicht.aufrufe($0, heute: heute).summe }
            zeilen.append((plattform, follower, summe))
        }
        let hoechste = zeilen.compactMap { $0.aufrufe }.max() ?? 0
        let reihenfolge = Plattform.allCases
        let sortiert = zeilen.sorted { links, rechts in
            let l = links.aufrufe ?? -1
            let r = rechts.aufrufe ?? -1
            if l != r { return l > r }
            return (reihenfolge.firstIndex(of: links.plattform) ?? 0) < (reihenfolge.firstIndex(of: rechts.plattform) ?? 0)
        }
        return sortiert.map { zeile in
            let wert = zeile.aufrufe ?? 0
            let anteil = hoechste > 0 ? (wert * 1000 + hoechste / 2) / hoechste : 0
            return PlattformVergleich(
                plattform: zeile.plattform,
                follower: zeile.follower ?? 0,
                followerText: zeile.follower.map { ZahlenText.kurz($0) } ?? ZahlenText.fehlt,
                aufrufe: wert,
                aufrufeText: zeile.aufrufe.map { ZahlenText.kurz($0) } ?? ZahlenText.fehlt,
                anteilPromille: anteil,
                hatFollower: zeile.follower != nil,
                hatAufrufe: zeile.aufrufe != nil)
        }
    }
}
