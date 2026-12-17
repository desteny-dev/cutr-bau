import Foundation

// Der Verlauf der Zahlen (Auftrag D3, Punkt 2): die Zeitleiste von Aufrufen und Followern, gefiltert wie die Box
// „Zahlen“ auf dem Dashboard (Gesamt oder eine Plattform). Die Oberfläche rechnet nichts: Zeiträume, Punkte,
// Höhen (0 … 1000), Summen und alle Texte kommen von hier.

/// Die Zeiträume der Seite „Verlauf“.
public enum VerlaufZeitraum: String, Hashable, Sendable, CaseIterable {
    case tage7
    case tage30
    case jahr
    case alles

    /// Auf dem Umschalter: „7 T“, „30 T“, „1 J“, „Alles“.
    public var titel: String {
        switch self {
        case .tage7: return "7 T"
        case .tage30: return "30 T"
        case .jahr: return "1 J"
        case .alles: return "Alles"
        }
    }

    /// Auf dem Umschalter der Seite „Verlauf“ (D4), ausgeschrieben: „7 Tage“, „30 Tage“, „1 Jahr“, „Alles“.
    public var langTitel: String {
        switch self {
        case .tage7: return "7 Tage"
        case .tage30: return "30 Tage"
        case .jahr: return "1 Jahr"
        case .alles: return "Alles"
        }
    }

    /// Über dem Diagramm der Seite „Verlauf“ (D4): „Letzte 7 Tage“, „Letzte 30 Tage“, „Letztes Jahr“, „Seit dem Anfang“.
    public var ueberschrift: String {
        switch self {
        case .tage7: return "Letzte 7 Tage"
        case .tage30: return "Letzte 30 Tage"
        case .jahr: return "Letztes Jahr"
        case .alles: return "Seit dem Anfang"
        }
    }

    /// Ausgeschrieben, für Sätze und Vorlesen: „7 Tagen“ (nach „in“), nil bei „Alles“.
    public var inWorten: String? {
        switch self {
        case .tage7: return "7 Tagen"
        case .tage30: return "30 Tagen"
        case .jahr: return "1 Jahr"
        case .alles: return nil
        }
    }

    /// So viele Tage, nil = ab dem ersten Tag mit Zahlen.
    public var tage: Int? {
        switch self {
        case .tage7: return 7
        case .tage30: return 30
        case .jahr: return 365
        case .alles: return nil
        }
    }
}

/// Follower einer Plattform am Ende eines Tages.
public struct TagesFollower: Codable, Hashable, Sendable {
    public var tag: Kalendertag
    public var follower: Int

    public init(tag: Kalendertag, follower: Int) {
        self.tag = tag
        self.follower = follower
    }
}

/// Der Follower-Stand einer Plattform an einzelnen Tagen (nicht jeder Tag muss dabei sein).
public struct PlattformFollower: Hashable, Sendable {
    public var plattform: Plattform
    public var tage: [TagesFollower]

    public init(plattform: Plattform, tage: [TagesFollower]) {
        self.plattform = plattform
        self.tage = tage
    }
}

/// Ein Punkt der Zeitleiste: ein Tag, bei langen Zeiträumen mehrere Tage zusammen.
public struct VerlaufPunkt: Hashable, Sendable {
    public var von: Kalendertag
    public var bis: Kalendertag
    /// Aufrufe in diesen Tagen (zusammengezählt).
    public var aufrufe: Int
    public var aufrufeText: String
    /// Follower am Ende dieser Tage; nil = noch keine Angabe.
    public var follower: Int?
    public var followerText: String
    /// Höhe des Balkens: 0 … 1000, der höchste Punkt hat 1000.
    public var aufrufePromille: Int
    /// Höhe der Linie: 0 … 1000 zwischen dem niedrigsten und dem höchsten Stand des Zeitraums; 500, wenn alle gleich sind.
    public var followerPromille: Int
    /// „Do 10.12.“ bzw. „4.–10.12.“
    public var beschriftung: String
}

/// Die Zeitleiste für eine Auswahl und einen Zeitraum.
public struct ZahlenVerlauf: Hashable, Sendable {
    public var auswahl: ZahlenAuswahl
    public var zeitraum: VerlaufZeitraum
    public var punkte: [VerlaufPunkt]
    /// false = keine Tageswerte für diese Auswahl: Texte der Aufrufe sind „–“ (nicht „0“).
    public var hatAufrufe: Bool
    public var hatFollower: Bool
    /// Alle Aufrufe im Zeitraum, genau: „13.640“; „–“ ohne Tageswerte.
    public var aufrufeSummeText: String
    /// „Ø 450 am Tag“; „Ø –“ ohne Tageswerte.
    public var aufrufeSchnittText: String
    /// Follower am Ende, Kurz-Format; „–“ ohne Angabe.
    public var followerEndeText: String
    /// Zuwachs im Zeitraum: „+429“, „−8“, „±0“, „–“.
    public var followerZuwachsText: String
    /// „+429 in 30 Tagen“, bei „Alles“ „+1,2k insgesamt“; „–“ ohne Angabe.
    public var followerZuwachsZeile: String
    /// Erster und letzter Tag der Leiste: „11.11.“ … „10.12.“ (bei mehr als einem Jahr mit Jahr: „11.11.25“).
    public var vonText: String
    public var bisText: String
    /// Ein Punkt je Tag (true) oder mehrere Tage zusammen (false).
    public var einTagJePunkt: Bool
    /// Das Datum unten am Diagramm (Auftrag D6, Punkt 3): erster, mittlerer und letzter Punkt (bei einem Punkt nur einer).
    public var datumMarken: [DatumMarke]
}

extension Uebersicht {
    /// So viele Punkte hat die Leiste höchstens.
    public static let verlaufPunkte = 30

    /// Die Zeitleiste. Aufrufe wie in `sicht` (`aufrufeTage(fuer:)`: „Gesamt“ ist die Summe der Plattformen; ohne Tageswerte „–“).
    /// Follower aus `followerTage`; bei „Gesamt“ die Summe der Plattformen, jede mit ihrem letzten bekannten Stand.
    /// Ist die Auswahl nicht dabei, gilt „Gesamt“. Lange Zeiträume werden in gleich große Stücke geteilt (höchstens 30),
    /// das letzte endet heute.
    public static func verlauf(
        _ zahlen: UebersichtZahlen, auswahl: ZahlenAuswahl, zeitraum: VerlaufZeitraum, heute: Kalendertag
    ) -> ZahlenVerlauf {
        let gueltig = auswahl.gueltig(in: zahlen.auswahlOptionen)
        let aufrufeQuelle = zahlen.aufrufeTage(fuer: gueltig)
        let hatAufrufe = aufrufeQuelle != nil
        let followerReihen: [[TagesFollower]]
        switch gueltig {
        case .gesamt:
            followerReihen = zahlen.followerTage.map { $0.tage.sorted { $0.tag.tagNummer < $1.tag.tagNummer } }
        case .plattform(let plattform):
            followerReihen = zahlen.followerTage.filter { $0.plattform == plattform }
                .map { $0.tage.sorted { $0.tag.tagNummer < $1.tag.tagNummer } }
        }

        var aufrufeJeTag: [Int: Int] = [:]
        for eintrag in aufrufeQuelle ?? [] { aufrufeJeTag[eintrag.tag.tagNummer, default: 0] += max(0, eintrag.aufrufe) }

        // Erster Tag der Leiste.
        let endeNummer = heute.tagNummer
        let anfangNummer: Int
        if let tage = zeitraum.tage {
            anfangNummer = endeNummer - tage + 1
        } else {
            let ersteAufrufe = aufrufeJeTag.keys.min()
            let ersteFollower = followerReihen.compactMap { $0.first?.tag.tagNummer }.min()
            let erste = [ersteAufrufe, ersteFollower].compactMap { $0 }.min() ?? endeNummer
            anfangNummer = min(erste, endeNummer - Uebersicht.tage + 1)
        }
        let spanne = endeNummer - anfangNummer + 1

        // Stücke: ein Tag je Punkt bis 31 Tage, sonst gleich große Stücke, das letzte endet heute.
        let einTag = spanne <= verlaufPunkte + 1
        let groesse = einTag ? 1 : (spanne + verlaufPunkte - 1) / verlaufPunkte
        let anzahl = (spanne + groesse - 1) / groesse
        let ersteNummer = endeNummer - anzahl * groesse + 1
        let mitJahr = spanne > 365

        var roh: [(von: Int, bis: Int, aufrufe: Int, follower: Int?)] = []
        for stueck in 0..<anzahl {
            let von = ersteNummer + stueck * groesse
            let bis = von + groesse - 1
            var summe = 0
            for nummer in von...bis { summe += aufrufeJeTag[nummer] ?? 0 }
            roh.append((von, bis, summe, followerAm(bis, reihen: followerReihen)))
        }

        let hoechsteAufrufe = roh.map(\.aufrufe).max() ?? 0
        let staende = roh.compactMap(\.follower)
        let niedrigster = staende.min() ?? 0
        let hoechster = staende.max() ?? 0

        var punkte: [VerlaufPunkt] = []
        for stueck in roh {
            let von = Kalendertag(tagNummer: stueck.von)
            let bis = Kalendertag(tagNummer: stueck.bis)
            let aufrufePromille = hoechsteAufrufe > 0 ? (stueck.aufrufe * 1000 + hoechsteAufrufe / 2) / hoechsteAufrufe : 0
            var followerPromille = 500
            if let stand = stueck.follower, hoechster > niedrigster {
                followerPromille = ((stand - niedrigster) * 1000 + (hoechster - niedrigster) / 2) / (hoechster - niedrigster)
            }
            punkte.append(VerlaufPunkt(
                von: von,
                bis: bis,
                aufrufe: stueck.aufrufe,
                aufrufeText: hatAufrufe ? ZahlenText.kurz(stueck.aufrufe) : ZahlenText.fehlt,
                follower: stueck.follower,
                followerText: stueck.follower.map { ZahlenText.kurz($0) } ?? ZahlenText.fehlt,
                aufrufePromille: aufrufePromille,
                followerPromille: followerPromille,
                beschriftung: beschriftung(von: von, bis: bis, einTag: groesse == 1, mitJahr: mitJahr)))
        }

        let summe = roh.reduce(0) { $0 + $1.aufrufe }
        let schnitt = (summe + spanne / 2) / max(spanne, 1)
        let hatFollower = !staende.isEmpty
        // Der Zuwachs: letzter Stand minus der Stand vor dem ersten Tag (gibt es ihn nicht, der erste bekannte Stand).
        var zuwachs: Int?
        if hatFollower {
            let vorher = followerAm(ersteNummer - 1, reihen: followerReihen) ?? staende.first
            if let ende = staende.last, let vorher { zuwachs = ende - vorher }
        }
        let zuwachsText = vorzeichenText(zuwachs)
        let zeile: String
        if let zuwachs {
            if let worte = zeitraum.inWorten {
                zeile = vorzeichenText(zuwachs) + " in " + worte
            } else {
                zeile = vorzeichenText(zuwachs) + " insgesamt"
            }
        } else {
            zeile = ZahlenText.fehlt
        }
        let vonTag = Kalendertag(tagNummer: max(anfangNummer, ersteNummer))
        return ZahlenVerlauf(
            auswahl: gueltig,
            zeitraum: zeitraum,
            punkte: punkte,
            hatAufrufe: hatAufrufe,
            hatFollower: hatFollower,
            aufrufeSummeText: hatAufrufe ? ZahlenText.genau(summe) : ZahlenText.fehlt,
            aufrufeSchnittText: hatAufrufe ? "Ø " + ZahlenText.genau(schnitt) + " am Tag" : "Ø " + ZahlenText.fehlt,
            followerEndeText: staende.last.map { ZahlenText.kurz($0) } ?? ZahlenText.fehlt,
            followerZuwachsText: zuwachsText,
            followerZuwachsZeile: zeile,
            vonText: datumText(vonTag, mitJahr: mitJahr),
            bisText: datumText(heute, mitJahr: mitJahr),
            einTagJePunkt: groesse == 1,
            datumMarken: datumMarken(punkte: punkte, vonText: datumText(vonTag, mitJahr: mitJahr), mitJahr: mitJahr, heute: heute))
    }

    /// Follower am Ende des Tages `nummer`: je Reihe der letzte Stand bis dahin, alle Reihen zusammen. nil, wenn keine Reihe schon einen Stand hat.
    static func followerAm(_ nummer: Int, reihen: [[TagesFollower]]) -> Int? {
        var summe = 0
        var gefunden = false
        for reihe in reihen {
            var letzter: Int?
            for eintrag in reihe {
                if eintrag.tag.tagNummer > nummer { break }
                letzter = eintrag.follower
            }
            if let letzter {
                summe += letzter
                gefunden = true
            }
        }
        return gefunden ? summe : nil
    }

    /// Erster, mittlerer und letzter Punkt mit Datum (der erste mit dem Anfang des Zeitraums, der letzte mit heute).
    static func datumMarken(punkte: [VerlaufPunkt], vonText: String, mitJahr: Bool, heute: Kalendertag) -> [DatumMarke] {
        guard let letzte = punkte.indices.last else { return [] }
        var marken = [DatumMarke(stelle: 0, text: vonText)]
        if letzte >= 2 {
            let mitte = letzte / 2
            marken.append(DatumMarke(stelle: mitte, text: datumText(punkte[mitte].bis, mitJahr: mitJahr)))
        }
        if letzte >= 1 { marken.append(DatumMarke(stelle: letzte, text: datumText(heute, mitJahr: mitJahr))) }
        return marken
    }

    /// „10.12.“ bzw. mit Jahr „10.12.25“.
    static func datumText(_ tag: Kalendertag, mitJahr: Bool) -> String {
        let kurz = String(tag.tag) + "." + String(tag.monat) + "."
        guard mitJahr else { return kurz }
        let jahr = tag.jahr % 100
        return kurz + (jahr < 10 ? "0" : "") + String(jahr)
    }

    static func beschriftung(von: Kalendertag, bis: Kalendertag, einTag: Bool, mitJahr: Bool) -> String {
        if einTag { return KalenderText.wochentage[bis.wochentag] + " " + datumText(bis, mitJahr: mitJahr) }
        if von.monat == bis.monat && von.jahr == bis.jahr {
            return String(von.tag) + ".–" + datumText(bis, mitJahr: mitJahr)
        }
        return datumText(von, mitJahr: mitJahr) + "–" + datumText(bis, mitJahr: mitJahr)
    }
}

// MARK: - Follower als Tagesstand (Auftrag D5, Punkt 5)

extension VerlaufPunkt {
    /// Der Stand am Ende dieses Punkts, genau: „1.230“; „–“ ohne Angabe. (Die Linie zeigt den Stand, nicht den Zuwachs.)
    public var followerStandText: String {
        follower.map { ZahlenText.genau($0) } ?? ZahlenText.fehlt
    }
}

extension ZahlenVerlauf {
    /// Der erste bekannte Stand der Leiste; nil ohne Angabe.
    public var followerAnfang: Int? { punkte.compactMap(\.follower).first }
    /// Der letzte bekannte Stand der Leiste; nil ohne Angabe.
    public var followerEnde: Int? { punkte.compactMap(\.follower).last }

    /// Der Stand in der Karte: „1.200 → 1.230“ (erster → letzter Stand der Leiste), „1.230“ bei einem einzigen Stand,
    /// „–“ ohne Angabe. Nie „+30“: Der Zuwachs steht nur in `followerZuwachsZeile`.
    public var followerStandZeile: String {
        guard let anfang = followerAnfang, let ende = followerEnde else { return ZahlenText.fehlt }
        if anfang == ende { return ZahlenText.genau(ende) }
        return ZahlenText.genau(anfang) + " → " + ZahlenText.genau(ende)
    }
}
