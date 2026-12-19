import Foundation

// Auftrag D6, Punkt 8: die Aufnahme-Seite „wie DaVinci mitten im Dreh“. Drei Bereiche (Kameras, Timeline, Text), einer ist groß.
// Hier stehen die Regeln der Bedienung: wie hoch die Bereiche sind, welche Kameras wie nebeneinander stehen, was „gut“, „teils gut“
// und „schlecht“ heißt, was gedreht wird (alles am Stück, ein Teil, von–bis, nochmal) und welche Teile nach dem Durchlauf nochmal
// drankommen. Die Oberfläche rechnet nichts; die Timeline selbst steht in `AufnahmeTimeline.swift`.
// Wörter wie in der Wörterliste: Abschnitt (in der Auftragsskizze „Kapitel“) und Teil (dort „Szene“).

// MARK: - Die drei Bereiche

public enum AufnahmeBereich: String, Hashable, Sendable, CaseIterable {
    case kameras
    case timeline
    case text

    /// Das Wort für Bedienhilfe und Kennungen.
    public var wort: String {
        switch self {
        case .kameras: return "Kameras"
        case .timeline: return "Timeline"
        case .text: return "Text"
        }
    }
}

/// Wie viel von der Höhe jeder Bereich bekommt, in Promille (die Summe ist immer 1000).
public struct AufnahmeAnteile: Hashable, Sendable {
    public var kameras: Int
    public var timeline: Int
    public var text: Int

    public init(kameras: Int, timeline: Int, text: Int) {
        self.kameras = kameras
        self.timeline = timeline
        self.text = text
    }

    public func promille(_ bereich: AufnahmeBereich) -> Int {
        switch bereich {
        case .kameras: return kameras
        case .timeline: return timeline
        case .text: return text
        }
    }
}

extension AufnahmeBereich {
    /// Die Höhen, wenn `gross` der große Bereich ist. Die kleinen bleiben so hoch, dass ihr Inhalt lesbar ist
    /// (Kameras: ein Streifen, Timeline: Abschnitte, Teile, Sätze, Text: der aktuelle Satz).
    /// Ohne Timeline (die Probe hat keinen Plan) teilen sich Kameras und Text die Höhe.
    public static func anteile(gross: AufnahmeBereich, mitTimeline: Bool = true) -> AufnahmeAnteile {
        if !mitTimeline {
            return gross == .text
                ? AufnahmeAnteile(kameras: 300, timeline: 0, text: 700)
                : AufnahmeAnteile(kameras: 600, timeline: 0, text: 400)
        }
        switch gross {
        case .kameras: return AufnahmeAnteile(kameras: 480, timeline: 240, text: 280)
        case .timeline: return AufnahmeAnteile(kameras: 140, timeline: 560, text: 300)
        case .text: return AufnahmeAnteile(kameras: 140, timeline: 220, text: 640)
        }
    }
}

// MARK: - Bewertung der Takes

/// Wie ein Take war. Markiert wird von Hand (nach dem Durchlauf); der Kern schlägt aus dem Urteil der Steuerung etwas vor.
public enum AufnahmeBewertung: String, Hashable, Sendable, CaseIterable {
    case gut
    case teilsGut = "teils_gut"
    case schlecht

    public var wort: String {
        switch self {
        case .gut: return "gut"
        case .teilsGut: return "teils gut"
        case .schlecht: return "schlecht"
        }
    }

    /// Vorschlag aus dem Urteil der Steuerung: „Weiter“ = gut; „Nochmal“ oder abgebrochen = schlecht; ohne Urteil keiner.
    public static func vorschlag(urteil: TakeUrteil?) -> AufnahmeBewertung? {
        switch urteil {
        case .gut: return .gut
        case .nochmal, .abgebrochen: return .schlecht
        case nil: return nil
        }
    }
}

/// Ein Take eines Teils, so wie die Timeline ihn braucht.
public struct AufnahmeTakeEingabe: Hashable, Sendable {
    /// Nummer je Teil ab 1.
    public var nummer: Int
    public var dauerMs: Int
    public var bewertung: AufnahmeBewertung?
    /// Der Take ist entschieden („fixiert“): Er gilt, bis er gelöst wird. Je Szene gibt es höchstens einen.
    public var fixiert: Bool
    /// Der Teil des Takes, der genutzt wird: von … (ms ab Anfang des Takes).
    public var vonMs: Int
    /// … bis (ms ab Anfang des Takes); nil = bis zum Ende.
    public var bisMs: Int?

    public init(
        nummer: Int, dauerMs: Int, bewertung: AufnahmeBewertung? = nil, fixiert: Bool = false, vonMs: Int = 0, bisMs: Int? = nil
    ) {
        self.nummer = nummer
        self.dauerMs = dauerMs
        self.bewertung = bewertung
        self.fixiert = fixiert
        self.vonMs = vonMs
        self.bisMs = bisMs
    }

    /// Das Ende des genutzten Teils, nie hinter dem Ende des Takes und nie vor dem Anfang des genutzten Teils.
    public var endeMs: Int { max(vonMs, min(max(0, dauerMs), bisMs ?? dauerMs)) }

    /// Wie lang der genutzte Teil ist.
    public var nutzDauerMs: Int { max(0, endeMs - vonMs) }

    /// „0:02–0:09“: von–bis des genutzten Teils.
    public var bereichText: String { DauerText.uhr(ms: vonMs) + "–" + DauerText.uhr(ms: endeMs) }
}

/// Welche Kante des genutzten Teils eines Takes verschoben wird.
public enum AufnahmeTakeKante: String, Hashable, Sendable, CaseIterable {
    case von
    case bis
}

public enum AufnahmeTakes {
    /// Um wie viel eine Kante mit einem Tipp rückt.
    public static let kanteSchrittMs = 1_000
    /// So kurz darf der genutzte Teil höchstens werden.
    public static let nutzMindestMs = 1_000

    /// Fixiert den Take mit dieser Nummer; ein anderer fixierter Take der Szene wird gelöst (es gibt höchstens einen).
    /// Ist dieser schon fixiert, wird er gelöst. Eine Nummer, die es nicht gibt, ändert nichts.
    public static func fixieren(_ takes: [AufnahmeTakeEingabe], nummer: Int) -> [AufnahmeTakeEingabe] {
        guard let ziel = takes.first(where: { $0.nummer == nummer }) else { return takes }
        let neu = !ziel.fixiert
        return takes.map { take in
            var kopie = take
            kopie.fixiert = neu && take.nummer == nummer
            return kopie
        }
    }

    /// Legt von–bis des genutzten Teils fest. Es bleibt im Take, der Anfang liegt vor dem Ende, und der Teil ist mindestens
    /// `nutzMindestMs` lang (bei einem kürzeren Take: der ganze Take). Eine Nummer, die es nicht gibt, ändert nichts.
    public static func bereichSetzen(_ takes: [AufnahmeTakeEingabe], nummer: Int, vonMs: Int, bisMs: Int) -> [AufnahmeTakeEingabe] {
        takes.map { take in
            guard take.nummer == nummer else { return take }
            var neu = take
            let dauer = max(0, take.dauerMs)
            let mindest = min(nutzMindestMs, dauer)
            let von = min(max(0, vonMs), dauer - mindest)
            let bis = min(dauer, max(bisMs, von + mindest))
            neu.vonMs = von
            neu.bisMs = bis
            return neu
        }
    }

    /// Verschiebt eine Kante um `schritte` Schritte (negativ = nach links), geklemmt wie `bereichSetzen`.
    public static func kanteVerschieben(
        _ takes: [AufnahmeTakeEingabe], nummer: Int, kante: AufnahmeTakeKante, schritte: Int
    ) -> [AufnahmeTakeEingabe] {
        guard let take = takes.first(where: { $0.nummer == nummer }) else { return takes }
        let delta = schritte * kanteSchrittMs
        switch kante {
        case .von:
            // Der Anfang darf nicht über das Ende hinaus: der genutzte Teil bleibt mindestens `nutzMindestMs` lang.
            let neuVon = min(take.vonMs + delta, take.endeMs - nutzMindestMs)
            return bereichSetzen(takes, nummer: nummer, vonMs: neuVon, bisMs: take.endeMs)
        case .bis:
            let neuBis = max(take.endeMs + delta, take.vonMs + nutzMindestMs)
            return bereichSetzen(takes, nummer: nummer, vonMs: take.vonMs, bisMs: neuBis)
        }
    }

    /// Die Takes eines Teils aus den abgeleiteten Takes (`Take`); die Bewertung ist der Vorschlag aus dem Urteil.
    public static func eingaben(aus takes: [Take]) -> [AufnahmeTakeEingabe] {
        takes.sorted { $0.nummer < $1.nummer }.map {
            AufnahmeTakeEingabe(nummer: $0.nummer, dauerMs: $0.dauerMs, bewertung: AufnahmeBewertung.vorschlag(urteil: $0.urteil))
        }
    }

    /// Setzt die Bewertung eines Takes. Eine Nummer, die es nicht gibt, ändert nichts.
    public static func bewerten(_ takes: [AufnahmeTakeEingabe], nummer: Int, als bewertung: AufnahmeBewertung?) -> [AufnahmeTakeEingabe] {
        takes.map { take in
            guard take.nummer == nummer else { return take }
            var neu = take
            neu.bewertung = bewertung
            return neu
        }
    }

    /// Der Take, der gilt: der fixierte (er ist entschieden), sonst der gewünschte, wenn es ihn gibt, sonst der letzte
    /// (der neueste); nil ohne Takes.
    public static func gewaehlt(_ takes: [AufnahmeTakeEingabe], wunsch: Int?) -> AufnahmeTakeEingabe? {
        if let fest = takes.first(where: { $0.fixiert }) { return fest }
        if let wunsch, let treffer = takes.first(where: { $0.nummer == wunsch }) { return treffer }
        return takes.max { $0.nummer < $1.nummer }
    }

    /// „Noch kein Take“, „1 Take“, „3 Takes“.
    public static func text(anzahl: Int) -> String {
        switch anzahl {
        case 0: return "Noch kein Take"
        case 1: return "1 Take"
        default: return String(anzahl) + " Takes"
        }
    }
}

// MARK: - Kameras

/// Welche Kameras gezeigt werden und wie sie nebeneinander stehen. Gedreht wird immer mit allen Kameras; die Wahl betrifft nur das Bild.
public enum AufnahmeKameraAnzeige {
    /// Schaltet eine Kamera in der Wahl an oder aus. Die letzte bleibt immer stehen (ein Bild ist immer da); eine Kamera, die es
    /// nicht gibt, ändert nichts. Die Reihenfolge ist die der vorhandenen Kameras.
    public static func umschalten(
        gewaehlt: [KameraBuchstabe], buchstabe: KameraBuchstabe, verfuegbar: [KameraBuchstabe]
    ) -> [KameraBuchstabe] {
        let jetzt = sichtbar(gewaehlt, verfuegbar: verfuegbar)
        guard verfuegbar.contains(buchstabe) else { return jetzt }
        var menge = Set(jetzt)
        if menge.contains(buchstabe) {
            if menge.count > 1 { menge.remove(buchstabe) }
        } else {
            menge.insert(buchstabe)
        }
        return verfuegbar.filter { menge.contains($0) }
    }

    /// Die Kameras, die gezeigt werden: die gewählten, die es gibt, in der Reihenfolge der vorhandenen. Ist keine übrig, die erste.
    public static func sichtbar(_ gewaehlt: [KameraBuchstabe], verfuegbar: [KameraBuchstabe]) -> [KameraBuchstabe] {
        let treffer = verfuegbar.filter { gewaehlt.contains($0) }
        if !treffer.isEmpty { return treffer }
        return Array(verfuegbar.prefix(1))
    }

    /// Wie die Kameras stehen: eine groß, zwei nebeneinander, drei als 2 + 1, vier als 2 + 2.
    public static func zeilen(_ kameras: [KameraBuchstabe]) -> [[KameraBuchstabe]] {
        stride(from: 0, to: kameras.count, by: 2).map { Array(kameras[$0..<min($0 + 2, kameras.count)]) }
    }

    /// Die Voreinstellungen im Menü „A ▾“: nur die erste Kamera, die ersten zwei, alle. Doppelte fallen weg (bei zwei Kameras sind
    /// „A + B“ und „Alle“ dasselbe). Leer, wenn es keine Kamera gibt.
    public static func voreinstellungen(verfuegbar: [KameraBuchstabe]) -> [[KameraBuchstabe]] {
        guard !verfuegbar.isEmpty else { return [] }
        var liste: [[KameraBuchstabe]] = []
        for anzahl in [1, 2, verfuegbar.count] {
            let wahl = Array(verfuegbar.prefix(anzahl))
            if !liste.contains(wahl) { liste.append(wahl) }
        }
        return liste
    }

    /// „A“, „A + B“, „Alle“ (alle vorhandenen, wenn es mehr als eine gibt).
    public static func wahlText(gewaehlt: [KameraBuchstabe], verfuegbar: [KameraBuchstabe]) -> String {
        let zeigen = sichtbar(gewaehlt, verfuegbar: verfuegbar)
        if zeigen.count > 1 && zeigen.count == verfuegbar.count { return "Alle" }
        return zeigen.map(\.rawValue).joined(separator: " + ")
    }
}

// MARK: - Info der Kameras

extension AufnahmeInfoZeile {
    /// Hat die Kamera mit diesem Wert ein Problem? Ein Fehler des Geräts (z. B. „Speicher voll“) zählt für alle Werte.
    public func hatProblemMit(_ art: AufnahmeWarnungArt) -> Bool {
        warnungen.contains { $0.art == art || $0.art == .fehler }
    }

    public var hatProblem: Bool { !warnungen.isEmpty }

    /// Auftrag D9: Die Sätze, die kein Wert zeigt – nur Fehler des Geräts („Speicher voll“, „Kamera weg“). „Akku knapp“, „Zu heiß“
    /// usw. stehen nicht als Satz da: Das „!“ am Wert zeigt sie schon.
    public var fehlerSaetze: [String] {
        warnungen.filter { $0.art == .fehler }.map(\.satz)
    }

    /// Auftrag D9: Die vier Werte im Kamera-Menü in fester Reihenfolge (Akku, Speicher, Temperatur, Verbindung), je mit Wort, Wert
    /// und ob die Kamera damit ein Problem hat.
    public var werte: [AufnahmeInfoWert] {
        let akku = AufnahmeInfoWert(art: .akku, text: akkuText, problem: hatProblemMit(.akku))
        let speicher = AufnahmeInfoWert(art: .speicher, text: speicherText, problem: hatProblemMit(.speicher))
        let hitze = AufnahmeInfoWert(art: .hitze, text: hitzeText, problem: hatProblemMit(.hitze))
        let verbindung = AufnahmeInfoWert(art: .verbindung, text: verbindungText, problem: hatProblemMit(.verbindung))
        return [akku, speicher, hitze, verbindung]
    }
}

/// Auftrag D9: Ein Wert einer Kamera im Kamera-Menü: welcher (Akku, Speicher, Temperatur, Verbindung), sein Wort, der Wert und ob
/// die Kamera damit ein Problem hat (dann steht dort das „!“).
public struct AufnahmeInfoWert: Hashable, Sendable {
    public var art: AufnahmeWarnungArt
    /// „82 % · lädt“, „reicht 1 h 05“, „warm“, „verbunden“.
    public var text: String
    public var problem: Bool

    public init(art: AufnahmeWarnungArt, text: String, problem: Bool) {
        self.art = art
        self.text = text
        self.problem = problem
    }

    /// „Akku“, „Speicher“, „Temperatur“, „Verbindung“ (über dem Wert).
    public var wort: String {
        switch art {
        case .akku: return "Akku"
        case .speicher: return "Speicher"
        case .hitze: return "Temperatur"
        case .verbindung: return "Verbindung"
        case .fehler: return "Fehler"
        }
    }
}

extension AufnahmeAnsicht {
    /// Die Info-Zeilen mit Problem zuerst; sonst bleibt die Reihenfolge der Punkte.
    public var infoNachProblem: [AufnahmeInfoZeile] {
        info.filter(\.hatProblem) + info.filter { !$0.hatProblem }
    }
}

// MARK: - Was gedreht wird

/// Die Auswahl, was jetzt gedreht wird.
public enum AufnahmeAuswahl: Hashable, Sendable {
    /// Alles am Stück.
    case alles
    /// Nur diese Szene.
    case teil(Kennung)
    /// Ab dieser Szene bis zum Ende des Plans.
    case abHier(Kennung)
    /// Von einem Teil bis zu einem anderen (beide dabei).
    case vonBis(von: Kennung, bis: Kennung)
    /// Genau diese Teile (nach dem Durchlauf: die schlechten).
    case nochmal([Kennung])

    /// Die Art der Wahl für die Wahl-Reihe (ohne „nochmal“: die entsteht nach dem Durchlauf).
    public enum Art: String, Hashable, Sendable, CaseIterable {
        case teil
        case abHier = "ab_hier"
        case vonBis = "von_bis"
        case alles

        /// Die Wörter der Wahl: Nur diese Szene · Ab hier · Bereich · Alles am Stück.
        public var wort: String {
            switch self {
            case .teil: return "Nur diese Szene"
            case .abHier: return "Ab hier"
            case .vonBis: return "Bereich"
            case .alles: return "Alles am Stück"
            }
        }
    }

    /// Die Art, wenn es eine der drei Wahlen ist; nil bei „nochmal“.
    public var art: Art? {
        switch self {
        case .alles: return .alles
        case .teil: return .teil
        case .abHier: return .abHier
        case .vonBis: return .vonBis
        case .nochmal: return nil
        }
    }

    /// Das Wort zur Auswahl.
    public var wort: String { art?.wort ?? "Nochmal" }

    /// Die Teile in Plan-Reihenfolge. Unbekannte Kennungen zählen nicht; bei „von–bis“ darf die Reihenfolge der beiden vertauscht sein.
    public func teilIds(plan: Plan) -> [Kennung] {
        let alle = plan.alleTeile.map(\.id)
        switch self {
        case .alles:
            return alle
        case .teil(let id):
            return alle.filter { $0 == id }
        case .abHier(let id):
            guard let stelle = alle.firstIndex(of: id) else { return [] }
            return Array(alle[stelle...])
        case .vonBis(let von, let bis):
            guard let a = alle.firstIndex(of: von), let b = alle.firstIndex(of: bis) else { return [] }
            return Array(alle[min(a, b)...max(a, b)])
        case .nochmal(let ids):
            return alle.filter { ids.contains($0) }
        }
    }

    /// Wie gedreht wird: alles und von–bis in einem durch, ein Teil Teil für Teil, nochmal als Nachdrehen.
    public var drehArt: DrehArt {
        switch self {
        case .alles, .abHier, .vonBis: return .inEinemDurch
        case .teil: return .teilFuerTeil
        case .nochmal: return .nachdrehen
        }
    }

    /// Der Bereich (Kern: `DrehBereich`, Regel VK7).
    public func bereich(plan: Plan, tempo: Int?) -> DrehBereich {
        DrehBereich.berechnen(plan: plan, teilIds: teilIds(plan: plan), art: drehArt, tempo: tempo)
    }

    /// „Alles am Stück · 4 Teile · 1:56“.
    public func text(plan: Plan, tempo: Int?) -> String {
        let gewaehlt = self.bereich(plan: plan, tempo: tempo)
        let anzahl = DrehBereichSaetze.teile(gewaehlt.teilIds.count)
        return [wort, anzahl, DauerText.uhr(ms: gewaehlt.dauerMs)].joined(separator: " · ")
    }

    /// „1 Szene“, „3 Szenen“ (Wort der Oberfläche; die Zahl kommt aus dem Bereich).
    public static func szenenText(_ zahl: Int) -> String {
        String(zahl) + (zahl == 1 ? " Szene" : " Szenen")
    }

    /// Der Text der Pille über dem Aufnahme-Knopf: genau diese Wahl, z. B. „Ab hier · 3 Szenen“. „Nur diese Szene“ steht allein
    /// (die Zahl ist 1). B-Roll und Bildschirm-Aufnahme zählen nicht mit (sie werden nicht vor der Kamera gedreht).
    public func pillenText(plan: Plan, tempo: Int?) -> String {
        if case .teil = self { return wort }
        let zahl = bereich(plan: plan, tempo: tempo).teilIds.count
        return [wort, Self.szenenText(zahl)].joined(separator: " · ")
    }

    /// Die erste Szene der Wahl in Plan-Reihenfolge; nil, wenn nichts gewählt ist. Dorthin springt der Zeiger beim Tipp auf die Pille.
    public func ersteSzene(plan: Plan) -> Kennung? { teilIds(plan: plan).first }

    /// Ein Tipp auf einen Teil in der Timeline: bei „ein Teil“ wird er die Auswahl; bei „von–bis“ spannt der Tipp den Bereich auf
    /// (der erste Tipp setzt Anfang und Ende gleich, der zweite zieht den Bereich bis dorthin, der dritte beginnt neu);
    /// „alles“ und „nochmal“ bleiben, wie sie sind.
    public func angetippt(_ teil: Kennung) -> AufnahmeAuswahl {
        switch self {
        case .alles, .nochmal:
            return self
        case .teil:
            return .teil(teil)
        case .abHier:
            return .abHier(teil)
        case .vonBis(let von, let bis):
            return von == bis ? .vonBis(von: von, bis: teil) : .vonBis(von: teil, bis: teil)
        }
    }

    /// Wechsel der Art in der Wahl-Reihe: Der Teil, an dem der Zeiger steht, wird Anfang (und Ende).
    public static func wechsel(zu art: Art, aktuellerTeil: Kennung?, plan: Plan) -> AufnahmeAuswahl {
        switch art {
        case .alles: return .alles
        case .teil, .abHier, .vonBis:
            guard let id = aktuellerTeil ?? plan.alleTeile.first?.id else { return .alles }
            switch art {
            case .teil: return .teil(id)
            case .abHier: return .abHier(id)
            default: return .vonBis(von: id, bis: id)
            }
        }
    }
}

// MARK: - Durchlauf ansehen

/// Eine Zeile des Durchlaufs: ein Teil mit seinem Take, der gilt.
public struct AufnahmeDurchlaufZeile: Hashable, Sendable {
    public var teilId: Kennung
    /// Nummer des Teils im Plan ab 1.
    public var nummer: Int
    public var titel: String
    public var takesText: String
    /// Bewertung des Takes, der gilt; nil = noch nicht bewertet oder kein Take.
    public var bewertung: AufnahmeBewertung?
    /// Dieser Teil kommt nochmal dran (kein Take oder „schlecht“).
    public var nochmal: Bool
}

public struct AufnahmeDurchlauf: Hashable, Sendable {
    public var zeilen: [AufnahmeDurchlaufZeile]

    /// Die Teile, die nochmal drankommen, in Plan-Reihenfolge.
    public var nochmalIds: [Kennung] { zeilen.filter(\.nochmal).map(\.teilId) }

    /// „2 Teile nochmal“, „1 Teil nochmal“; nil, wenn nichts nochmal drankommt.
    public var nochmalText: String? {
        let zahl = nochmalIds.count
        return zahl == 0 ? nil : DrehBereichSaetze.teile(zahl) + " nochmal"
    }

    /// Die Auswahl „nochmal“; nil, wenn nichts nochmal drankommt.
    public var nochmalAuswahl: AufnahmeAuswahl? {
        let ids = nochmalIds
        return ids.isEmpty ? nil : .nochmal(ids)
    }

    /// Der Durchlauf über alle Teile, die vor der Kamera gedreht werden (B-Roll und Bildschirm bleiben für später).
    /// Ein Teil kommt nochmal dran, wenn er keinen Take hat oder der Take, der gilt, „schlecht“ ist.
    /// - Parameters:
    ///   - takes: die Takes je Teil.
    ///   - gewaehlt: der Take, der je Teil gilt (fehlt er: der letzte).
    public static func bauen(
        plan: Plan, takes: [Kennung: [AufnahmeTakeEingabe]], gewaehlt: [Kennung: Int]
    ) -> AufnahmeDurchlauf {
        var zeilen: [AufnahmeDurchlaufZeile] = []
        var nummer = 0
        for teil in plan.alleTeile {
            nummer += 1
            if DrehBereich.bleibtFuerSpaeter(teil.art) { continue }
            let liste = takes[teil.id] ?? []
            let gilt = AufnahmeTakes.gewaehlt(liste, wunsch: gewaehlt[teil.id])
            zeilen.append(
                AufnahmeDurchlaufZeile(
                    teilId: teil.id, nummer: nummer, titel: teil.titel, takesText: AufnahmeTakes.text(anzahl: liste.count),
                    bewertung: gilt?.bewertung, nochmal: gilt == nil || gilt?.bewertung == .schlecht))
        }
        return AufnahmeDurchlauf(zeilen: zeilen)
    }

    /// Der Hauptknopf nach dem Durchlauf: „Nochmal“, wenn etwas nochmal drankommt, sonst „Weiter“.
    public var hauptKnopf: AufnahmeKnopf { nochmalIds.isEmpty ? .weiter : .nochmal }

    /// Die Knöpfe nach dem Durchlauf: „Von vorn“ immer, „Nochmal“ nur, wenn etwas nochmal drankommt, und „Weiter“.
    public var knoepfe: [AufnahmeKnopf] {
        nochmalIds.isEmpty ? [.vonVorn, .weiter] : [.vonVorn, .nochmal, .weiter]
    }
}
