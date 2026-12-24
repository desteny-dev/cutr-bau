import Foundation

// Auftrag PE: Was die Plan-Seite zum Anfassen zeigt. Eine Reihe aus Stücken; Kapitelzeilen nur, wenn der Plan mehr als ein
// Kapitel hat. Je Stück die Zeile (der Text), ein eigener Titel nur, wenn er nicht aus der Zeile kommt, und die kleinen
// Angaben (Art, Dauer, Kamera, Ort). Die Oberfläche rechnet nichts; Bearbeitungen gehen an `PlanEditor`.

/// Eine Zeile der Reihe, nur mit Kennungen (für `PlanEditor.verschieben`).
public enum PlanReihe: Hashable, Sendable {
    case kopf(Kennung)
    /// Ein Stück und sein Kapitel.
    case stueck(Kennung, Kennung)

    public var teilId: Kennung? {
        if case .stueck(let id, _) = self { return id }
        return nil
    }
}

/// Ein Ort zur Wahl im offenen Stück.
public struct PlanOrtWahl: Hashable, Sendable, Identifiable {
    public var id: Kennung
    public var name: String
}

/// Eine Kapitelzeile.
public struct PlanTafelKapitel: Hashable, Sendable, Identifiable {
    public var id: Kennung
    /// „Kapitel 2“ oder der eigene Name.
    public var name: String
    /// Der eigene Name zum Bearbeiten (leer bei „Kapitel 2“).
    public var eigenerName: String
    public var nummer: Int
    /// Ton 1–5.
    public var farbe: Int
    public var dauerText: String
}

/// Ein Stück.
public struct PlanTafelStueck: Hashable, Sendable, Identifiable {
    public var id: Kennung
    public var kapitelId: Kennung
    /// Ab 1 im ganzen Plan.
    public var nummer: Int
    /// Der Text zum Lesen und Schreiben.
    public var zeile: String
    /// Ein eigener Titel (von Claude oder gesetzt); nil, wenn er aus der Zeile kommt.
    public var titel: String?
    public var art: TeilArt
    /// SF-Symbol der Art.
    public var artSymbol: String
    /// Das Wort der Art (für VoiceOver).
    public var artWort: String
    public var dauerText: String
    /// Die Dauer folgt aus dem Text (Sprechen mit Text); sonst lässt sie sich ändern.
    public var dauerAusText: Bool
    public var kamera: KameraBuchstabe?
    public var ortId: Kennung?
    public var ortName: String?
    /// Es gibt schon Aufnahmen dieses Stücks.
    public var hatAufnahmen: Bool
}

/// Ein Eintrag der Reihe, wie die Seite ihn zeigt.
public enum PlanTafelEintrag: Hashable, Sendable, Identifiable {
    case kopf(PlanTafelKapitel)
    case stueck(PlanTafelStueck)

    public var id: String {
        switch self {
        case .kopf(let k): return "k" + k.id.text
        case .stueck(let s): return "s" + s.id.text
        }
    }
}

/// Die Plan-Seite zum Anfassen.
public struct PlanTafel: Hashable, Sendable {
    /// Kapitelzeilen und Stücke in der Reihenfolge der Seite (dieselbe Reihe wie `PlanTafel.reihe`).
    public var eintraege: [PlanTafelEintrag]
    public var zeigtKapitel: Bool
    public var anzahlStuecke: Int
    /// „2:15“
    public var laengeText: String
    /// Die Orte zur Wahl (ohne Papierkorb).
    public var orte: [PlanOrtWahl]

    public var istLeer: Bool { anzahlStuecke == 0 }

    // MARK: Texte

    /// Die erste, leere Zeile eines leeren Plans.
    public static let ersteZeile = "Schreib die erste Zeile"
    /// Die leere Zeile unter dem letzten Stück.
    public static let neueZeile = "Neue Zeile"
    public static let kapitelHinweis = "Name des Kapitels"

    /// Die Reihe nur mit Kennungen: Kapitelzeilen nur bei mehr als einem Kapitel.
    public static func reihe(_ plan: Plan) -> [PlanReihe] {
        let mitKopf = plan.abschnitte.count > 1
        var reihe: [PlanReihe] = []
        for kapitel in plan.abschnitte {
            if mitKopf { reihe.append(.kopf(kapitel.id)) }
            reihe.append(contentsOf: kapitel.teile.map { .stueck($0.id, kapitel.id) })
        }
        return reihe
    }

    /// - Parameters:
    ///   - mitAufnahmen: die Stücke, zu denen es schon Aufnahmen gibt (`PlanTafel.mitAufnahmen`).
    public static func bauen(plan: Plan?, tempo: Int?, mitAufnahmen: Set<Kennung> = [], orte: [Ort] = []) -> PlanTafel {
        let wahl = orte.filter { $0.geloeschtAm == nil }.map { PlanOrtWahl(id: $0.id, name: $0.name) }
        let namen = Dictionary(wahl.map { ($0.id, $0.name) }, uniquingKeysWith: { erster, _ in erster })
        guard let plan else {
            return PlanTafel(eintraege: [], zeigtKapitel: false, anzahlStuecke: 0, laengeText: DauerText.uhr(ms: 0), orte: wahl)
        }
        let mitKopf = plan.abschnitte.count > 1
        var eintraege: [PlanTafelEintrag] = []
        var nummer = 0
        for (k, kapitel) in plan.abschnitte.enumerated() {
            if mitKopf {
                let standard = PlanEditor.istStandardName(kapitel.titel)
                eintraege.append(.kopf(PlanTafelKapitel(
                    id: kapitel.id, name: standard ? PlanEditor.kapitelName(nummer: k + 1) : kapitel.titel,
                    eigenerName: standard ? "" : kapitel.titel, nummer: k + 1, farbe: kapitel.farbe,
                    dauerText: DauerText.uhr(ms: PlanRechnung.dauerMs(abschnitt: kapitel, tempo: tempo)))))
            }
            for teil in kapitel.teile {
                nummer += 1
                let ort = teil.ortId ?? kapitel.ortId ?? plan.ortId
                eintraege.append(.stueck(PlanTafelStueck(
                    id: teil.id, kapitelId: kapitel.id, nummer: nummer, zeile: PlanEditor.zeile(teil),
                    titel: PlanEditor.titelKommtAusZeile(teil) ? nil : teil.titel,
                    art: teil.art, artSymbol: artSymbol(teil.art), artWort: PlanSeite.artWort(teil.art),
                    dauerText: DauerText.uhr(ms: PlanRechnung.dauerMs(teil: teil, tempo: tempo)),
                    dauerAusText: PlanRechnung.wirdGesprochen(teil),
                    kamera: teil.kameraWunsch ?? kapitel.kameraWunsch ?? plan.kameraWunsch,
                    ortId: teil.ortId, ortName: ort.flatMap { namen[$0] },
                    hatAufnahmen: mitAufnahmen.contains(teil.id))))
            }
        }
        return PlanTafel(eintraege: eintraege, zeigtKapitel: mitKopf, anzahlStuecke: nummer,
                         laengeText: DauerText.uhr(ms: PlanRechnung.dauerMs(plan: plan, tempo: tempo)), orte: wahl)
    }

    /// Die Stücke mit mindestens einer Aufnahme (Takes aus allen Drehs des Videos).
    public static func mitAufnahmen(_ drehs: [DrehMitEreignissen]) -> Set<Kennung> {
        Set(TakeAbleitung.takes(drehs).map(\.teilId))
    }

    /// Das Zeichen einer Art.
    public static func artSymbol(_ art: TeilArt) -> String {
        switch art {
        case .sprechen: return "text.bubble"
        case .handlung: return "figure.walk"
        case .bRoll: return "film"
        case .bildschirm: return "iphone"
        }
    }
}

// MARK: - Vorschlag von Claude

/// Wie sich ein Stück im Vorschlag von Claude vom Plan unterscheidet.
public enum PlanAenderungArt: String, Hashable, Sendable {
    case gleich
    case neu
    case geaendert
    case entfernt
}

/// Eine Zeile im Vorschlag.
public struct PlanVergleichZeile: Hashable, Sendable, Identifiable {
    public var id: String
    /// Steht über dieser Zeile ein Kapitel des Vorschlags, sein Name.
    public var kapitel: String?
    public var titel: String
    public var zeile: String
    public var art: PlanAenderungArt
    public var artSymbol: String
    /// Ein entferntes Stück, an dem Aufnahmen hängen.
    public var hatAufnahmen: Bool
}

/// Der Vorschlag, lesbar wie ein Plan, mit sichtbaren Änderungen.
public struct PlanVergleich: Hashable, Sendable {
    public var zeilen: [PlanVergleichZeile]
    public var neu: Int
    public var geaendert: Int
    public var entfernt: Int
    /// Gesetzt: Annehmen entfernt Stücke mit Aufnahmen; erst fragen.
    public var frage: PlanFrage?

    public var aendertNichts: Bool { neu == 0 && geaendert == 0 && entfernt == 0 }

    public static let annehmenKnopf = "Annehmen"
    public static let verwerfenKnopf = "Verwerfen"
    public static let titel = "Vorschlag von Claude"

    /// „2 neu · 1 geändert · 1 weg“ (nur, was vorkommt); „Keine Änderung“, wenn nichts anders ist.
    public var zahlenText: String {
        var teile: [String] = []
        if neu > 0 { teile.append("\(neu) neu") }
        if geaendert > 0 { teile.append("\(geaendert) geändert") }
        if entfernt > 0 { teile.append("\(entfernt) weg") }
        return teile.isEmpty ? "Keine Änderung" : teile.joined(separator: " · ")
    }

    /// Vergleicht den Vorschlag mit dem Plan über die Kennungen der Stücke (Claude behält sie, `plan_schreiben`).
    /// Entfernte Stücke stehen an ihrer alten Stelle (hinter dem Stück, das vorher davor stand).
    public static func bauen(plan: Plan?, vorschlag: Plan, mitAufnahmen: Set<Kennung> = []) -> PlanVergleich {
        let alt = plan?.alleTeile ?? []
        let altNachId = Dictionary(alt.map { ($0.id, $0) }, uniquingKeysWith: { erster, _ in erster })
        let imVorschlag = Set(vorschlag.alleTeile.map(\.id))
        let mitKopf = vorschlag.abschnitte.count > 1
        var zeilen: [PlanVergleichZeile] = []
        var neu = 0, geaendert = 0
        for (k, kapitel) in vorschlag.abschnitte.enumerated() {
            var kopf: String? = mitKopf ? PlanNamen.kapitel(kapitel, nummer: k + 1) : nil
            for teil in kapitel.teile {
                let art: PlanAenderungArt
                if let vorher = altNachId[teil.id] {
                    art = gleichInhalt(vorher, teil) ? .gleich : .geaendert
                } else {
                    art = .neu
                }
                if art == .neu { neu += 1 }
                if art == .geaendert { geaendert += 1 }
                zeilen.append(zeile(teil, art: art, kapitel: kopf, aufnahmen: false))
                kopf = nil
            }
        }
        var entfernt = 0
        var entfernteMitAufnahmen: [Teil] = []
        for (i, teil) in alt.enumerated() where !imVorschlag.contains(teil.id) {
            entfernt += 1
            let aufnahmen = mitAufnahmen.contains(teil.id)
            if aufnahmen { entfernteMitAufnahmen.append(teil) }
            // Das Stück davor im alten Plan steht schon in der Liste (im Vorschlag oder als früher entferntes).
            let davor = i > 0 ? alt[i - 1].id.text : nil
            let stelle = davor.flatMap { d in zeilen.firstIndex(where: { $0.id == "z" + d || $0.id == "e" + d }) }
            let eintrag = zeile(teil, art: .entfernt, kapitel: nil, aufnahmen: aufnahmen)
            zeilen.insert(eintrag, at: stelle.map { $0 + 1 } ?? 0)
        }
        // Steht ein entferntes Stück ganz oben, wandert die erste Kapitelzeile mit nach oben.
        if let erste = zeilen.first, erste.art == .entfernt, let k = zeilen.firstIndex(where: { $0.kapitel != nil }), k > 0 {
            zeilen[0].kapitel = zeilen[k].kapitel
            zeilen[k].kapitel = nil
        }
        let frage = entfernteMitAufnahmen.isEmpty ? nil : PlanFrage(
            titel: "Vorschlag annehmen?",
            zeile: entfernteMitAufnahmen.count == 1
                ? "Der Vorschlag entfernt „\(entfernteMitAufnahmen[0].titel)“ mit Aufnahmen. Sie bleiben gespeichert, gehören dann aber zu keinem Stück."
                : "Der Vorschlag entfernt \(entfernteMitAufnahmen.count) Stücke mit Aufnahmen. Sie bleiben gespeichert, gehören dann aber zu keinem Stück.",
            knopf: annehmenKnopf)
        return PlanVergleich(zeilen: zeilen, neu: neu, geaendert: geaendert, entfernt: entfernt, frage: frage)
    }

    private static func zeile(_ teil: Teil, art: PlanAenderungArt, kapitel: String?, aufnahmen: Bool) -> PlanVergleichZeile {
        PlanVergleichZeile(id: (art == .entfernt ? "e" : "z") + teil.id.text, kapitel: kapitel, titel: teil.titel,
                           zeile: PlanEditor.zeile(teil), art: art, artSymbol: PlanTafel.artSymbol(teil.art),
                           hatAufnahmen: aufnahmen)
    }

    /// Gleich für den Leser: Titel, Text, Art, Dauer, Kamera und Ort.
    private static func gleichInhalt(_ a: Teil, _ b: Teil) -> Bool {
        a.titel == b.titel && a.text == b.text && a.art == b.art && a.festeDauerMs == b.festeDauerMs
            && a.kameraWunsch == b.kameraWunsch && a.ortId == b.ortId
    }
}
