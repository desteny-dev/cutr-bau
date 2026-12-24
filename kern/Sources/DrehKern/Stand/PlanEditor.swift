import Foundation

// Auftrag PE: Der Plan ist zum Anfassen. Auf der Plan-Seite schreibt man wie in einer Notiz-App: eine Zeile = ein Stück,
// Enter = ein neues Stück, Rückschritt am Anfang legt zwei Stücke zusammen, Ziehen verschiebt, Wischen löscht (mit Rückgängig).
// Kapitel erscheinen erst, wenn man sie braucht: drei Zeilen Text sind schon ein vollständiger Plan.
//
// Jede Bearbeitung ergibt Schritte für den Abgleich (`Schritt`) und die Schritte, die sie zurücknehmen. Die Kennung eines
// Stücks bleibt beim Ändern, Teilen und Verschieben gleich; darum bleibt gedrehtes Material an seinem Stück. Würde eine
// Bearbeitung ein Stück mit Aufnahmen entfernen, steht eine Frage dabei (`PlanBearbeitung.frage`), die die App vorher stellt.
// Die Oberfläche rechnet nichts: Sie zeigt `PlanTafel` und gibt jede Eingabe an `PlanEditor`.

// MARK: - Ergebnis einer Bearbeitung

/// Wo eine neue Zeile hinkommt.
public enum PlanEinfuegeStelle: Hashable, Sendable {
    /// Hinter das letzte Stück des Plans.
    case ende
    /// Hinter dieses Stück (im selben Kapitel).
    case nach(Kennung)
    /// Vor dieses Stück (im selben Kapitel).
    case vor(Kennung)
}

/// Wohin die Schreibmarke nach einer Bearbeitung geht.
public enum PlanFokus: Hashable, Sendable {
    /// Ans Ende dieses Stücks.
    case stueck(Kennung)
    /// In eine leere neue Zeile an dieser Stelle (sie wird erst ein Stück, wenn darin etwas steht).
    case neueZeile(PlanEinfuegeStelle)
}

/// Eine Nachfrage, bevor eine Bearbeitung ausgeführt wird (z. B. an einem Stück hängen Aufnahmen).
public struct PlanFrage: Hashable, Sendable {
    public var titel: String
    public var zeile: String
    /// Der Knopf, der die Bearbeitung trotzdem ausführt.
    public var knopf: String
}

/// Was eine Bearbeitung am Plan tut.
public struct PlanBearbeitung: Hashable, Sendable {
    /// Die Schritte für den Abgleich, in dieser Reihenfolge.
    public var schritte: [Schritt]
    /// Die Schritte, die die Bearbeitung zurücknehmen (nach `schritte` angewandt ergibt sich der Plan von vorher).
    public var zurueck: [Schritt]
    public var fokus: PlanFokus?
    /// Gesetzt: Erst fragen, dann `schritte` ausführen.
    public var frage: PlanFrage?
    /// Gesetzt: Der Satz für den Rückgängig-Hinweis („Stück gelöscht“). Ohne Satz gibt es keinen Hinweis.
    public var hinweis: String?

    public init(schritte: [Schritt], zurueck: [Schritt], fokus: PlanFokus? = nil, frage: PlanFrage? = nil, hinweis: String? = nil) {
        self.schritte = schritte
        self.zurueck = zurueck
        self.fokus = fokus
        self.frage = frage
        self.hinweis = hinweis
    }

    /// Nichts zu tun.
    public static let nichts = PlanBearbeitung(schritte: [], zurueck: [])

    /// Ändert nichts am Plan (eine Schreibmarke kann sich trotzdem bewegen).
    public var aendertNichts: Bool { schritte.isEmpty }
}

// MARK: - Der Editor

/// Alle Bearbeitungen des Plans von Hand (Auftrag PE). Jede Regel steht genau hier.
public enum PlanEditor {
    /// Höchstens so viele Wörter aus der Zeile werden zum Titel eines Stücks.
    public static let titelWoerter = 5
    /// Höchstens so viele Zeichen hat ein Titel, der aus der Zeile kommt.
    public static let titelZeichen = 40
    /// Titel eines Stücks ohne Text.
    public static let titelOhneText = "Stück"
    /// Ein Stück ohne feste Dauer und ohne Sprechtext bekommt beim Ändern der Dauer zuerst diese Dauer.
    public static let dauerSchrittMs = 5_000

    // MARK: Texte

    public static let geloeschtHinweis = "Stück gelöscht"
    public static let verschobenHinweis = "Stück verschoben"
    public static let zusammengelegtHinweis = "Stücke zusammengelegt"
    public static let kapitelAufgeloestHinweis = "Kapitel aufgelöst"

    // MARK: Zeile ↔ Stück

    /// Die Zeile, die man für ein Stück sieht und schreibt: seine Sätze hintereinander.
    public static func zeile(_ teil: Teil) -> String {
        teil.text.joined(separator: " ")
    }

    /// Die Sätze, die aus einer Zeile werden (leer, wenn nichts darin steht).
    public static func saetze(_ zeile: String) -> [String] {
        Normalisieren.saetze(zeile)
    }

    /// Der Titel, der aus einer Zeile kommt: die ersten Wörter, ohne Satzzeichen am Ende; ohne Text „Stück“.
    public static func titel(aus zeile: String) -> String {
        var titel = ""
        for wort in zeile.split(whereSeparator: { $0.isWhitespace }).prefix(titelWoerter) {
            let laenger = titel.isEmpty ? String(wort) : titel + " " + wort
            if laenger.count > titelZeichen {
                if titel.isEmpty { titel = String(laenger.prefix(titelZeichen)) }
                break
            }
            titel = laenger
        }
        let satzzeichen = CharacterSet(charactersIn: ".,;:!?…-–—\"'„“”»«").union(.whitespaces)
        titel = titel.trimmingCharacters(in: satzzeichen)
        return titel.isEmpty ? titelOhneText : titel
    }

    /// Der Titel des Stücks kommt aus seiner Zeile (niemand hat ihn eigens gesetzt). Nur dann wandert er mit dem Text mit.
    public static func titelKommtAusZeile(_ teil: Teil) -> Bool {
        teil.titel == titel(aus: zeile(teil))
    }

    /// Eingefügter oder getippter Text, geteilt in Stücke. Mit Leerzeilen ist jeder Absatz ein Stück (seine Zeilen
    /// gehören zusammen), sonst jede Zeile. Aufzählungszeichen am Zeilenanfang fallen weg, leere Stücke auch.
    public static func stuecke(aus text: String) -> [String] {
        let zeilen = Zeilen.vereinheitlicht(text).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let gefuellt = zeilen.map { !istLeer($0) }
        let mitLeerzeile: Bool = {
            guard let erste = gefuellt.firstIndex(of: true), let letzte = gefuellt.lastIndex(of: true) else { return false }
            return gefuellt[erste...letzte].contains(false)
        }()
        let mehrere = gefuellt.filter { $0 }.count > 1
        var gruppen: [[String]] = []
        var aktuell: [String] = []
        for zeile in zeilen {
            if istLeer(zeile) {
                if !aktuell.isEmpty { gruppen.append(aktuell); aktuell = [] }
                continue
            }
            let sauber = mehrere ? ohneAufzaehlung(zeile) : zeile
            if mitLeerzeile {
                aktuell.append(sauber)
            } else {
                gruppen.append([sauber])
            }
        }
        if !aktuell.isEmpty { gruppen.append(aktuell) }
        return gruppen
            .map { $0.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ") }
            .filter { !$0.isEmpty }
    }

    private static func istLeer(_ zeile: String) -> Bool {
        zeile.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// Die Zeile ohne Aufzählungszeichen („- “, „• “, „* “, „– “, „1. “, „2) “) am Anfang.
    static func ohneAufzaehlung(_ zeile: String) -> String {
        let z = zeile.drop(while: { $0 == " " || $0 == "\t" })
        for zeichen in ["- ", "• ", "* ", "– ", "— "] where z.hasPrefix(zeichen) {
            return String(z.dropFirst(zeichen.count))
        }
        let ziffern = z.prefix(while: { $0.isNumber })
        if !ziffern.isEmpty, ziffern.count <= 3 {
            let rest = z.dropFirst(ziffern.count)
            if rest.hasPrefix(". ") || rest.hasPrefix(") ") { return String(rest.dropFirst(2)) }
        }
        return String(z)
    }

    // MARK: Schreiben

    /// In eine leere Zeile wird geschrieben (oder Text eingefügt): daraus werden ein oder mehrere neue Stücke an `stelle`.
    /// Gibt es noch keinen Plan, entsteht er mit einem Kapitel; ein Plan ohne Kapitel bekommt eines.
    public static func einfuegen(_ text: String, an stelle: PlanEinfuegeStelle, plan: Plan?, video: Kennung) -> PlanBearbeitung {
        let gruppen = stuecke(aus: text)
        let leerAmEnde = endetMitZeilenende(text)
        guard !gruppen.isEmpty else { return .nichts }
        let vorlage = plan.flatMap { nachbar(an: stelle, in: $0) }
        let neue = gruppen.map { neuerTeil($0, wie: vorlage) }
        guard let letzte = neue.last?.id else { return .nichts }
        let fokus: PlanFokus = leerAmEnde ? .neueZeile(.nach(letzte)) : .stueck(letzte)

        guard let plan else {
            let kapitel = Abschnitt(titel: kapitelName(nummer: 1), farbe: 1, zielDauerMs: 0, teile: neue)
            let neu = Plan(videoId: video, abschnitte: [kapitel])
            return PlanBearbeitung(schritte: [Schritt(.planAnlegen(neu))],
                                   zurueck: neue.reversed().map { Schritt(.teilLoeschen(video: video, teil: $0.id)) },
                                   fokus: fokus)
        }
        guard !plan.abschnitte.isEmpty else {
            let kapitel = Abschnitt(titel: kapitelName(nummer: 1), farbe: 1, zielDauerMs: 0, teile: neue)
            return PlanBearbeitung(schritte: [Schritt(.abschnittEinfuegen(video: video, abschnitt: kapitel, nach: nil))],
                                   zurueck: [Schritt(.abschnittLoeschen(video: video, abschnitt: kapitel.id))],
                                   fokus: fokus)
        }
        let (kapitelId, nach) = ziel(an: stelle, in: plan)
        var schritte: [Schritt] = []
        var vorher = nach
        for teil in neue {
            schritte.append(Schritt(.teilEinfuegen(video: video, abschnitt: kapitelId, teil: teil, nach: vorher)))
            vorher = teil.id
        }
        return PlanBearbeitung(schritte: schritte,
                               zurueck: neue.reversed().map { Schritt(.teilLoeschen(video: video, teil: $0.id)) },
                               fokus: fokus)
    }

    /// Der Text eines Stücks ändert sich. Steht ein Zeilenende darin (Enter oder Einfügen), wird geteilt: Der erste Teil
    /// bleibt in diesem Stück (gleiche Kennung, gedrehte Aufnahmen bleiben dran), jeder weitere wird ein neues Stück dahinter.
    public static func textAendern(_ teilId: Kennung, zu text: String, plan: Plan, video: Kennung) -> PlanBearbeitung {
        guard let (a, t) = stelle(von: teilId, in: plan) else { return .nichts }
        let alt = plan.abschnitte[a].teile[t]
        let kapitelId = plan.abschnitte[a].id
        let mehrzeilig = Zeilen.vereinheitlicht(text).contains("\n")
        let gruppen = mehrzeilig ? stuecke(aus: text) : [text.trimmingCharacters(in: .whitespaces)].filter { !$0.isEmpty }
        let ersteZeile = gruppen.first ?? ""

        var schritte: [Schritt] = []
        var zurueck: [Schritt] = []
        let neuerText = saetze(ersteZeile)
        if neuerText != alt.text {
            schritte.append(Schritt(.teilAendern(video: video, teil: teilId, feld: .text(neuerText))))
            zurueck.append(Schritt(.teilAendern(video: video, teil: teilId, feld: .text(alt.text))))
            let neuerTitel = titel(aus: ersteZeile)
            if titelKommtAusZeile(alt), neuerTitel != alt.titel {
                schritte.append(Schritt(.teilAendern(video: video, teil: teilId, feld: .titel(neuerTitel))))
                zurueck.append(Schritt(.teilAendern(video: video, teil: teilId, feld: .titel(alt.titel))))
            }
        }
        var vorher = teilId
        var neueIds: [Kennung] = []
        for gruppe in gruppen.dropFirst() {
            let neu = neuerTeil(gruppe, wie: alt)
            schritte.append(Schritt(.teilEinfuegen(video: video, abschnitt: kapitelId, teil: neu, nach: vorher)))
            vorher = neu.id
            neueIds.append(neu.id)
        }
        zurueck = neueIds.reversed().map { Schritt(.teilLoeschen(video: video, teil: $0)) } + zurueck

        let fokus: PlanFokus?
        if mehrzeilig, !gruppen.isEmpty, beginntMitZeilenende(text) {
            fokus = .neueZeile(.vor(teilId))
        } else if mehrzeilig, endetMitZeilenende(text) || gruppen.isEmpty {
            fokus = .neueZeile(.nach(vorher))
        } else if gruppen.count > 1 {
            fokus = .stueck(vorher)
        } else {
            fokus = nil
        }
        return PlanBearbeitung(schritte: schritte, zurueck: zurueck, fokus: fokus)
    }

    /// Rückschritt am Anfang eines Stücks: Es wird an das Stück davor gehängt (auch über eine Kapitelgrenze).
    /// Hängen am entfernten Stück Aufnahmen, wird vorher gefragt.
    public static func zusammenlegen(_ teilId: Kennung, plan: Plan, video: Kennung, mitAufnahmen: Set<Kennung> = []) -> PlanBearbeitung {
        let alle = plan.alleTeile
        guard let i = alle.firstIndex(where: { $0.id == teilId }), i > 0 else { return .nichts }
        let davor = alle[i - 1]
        let dieser = alle[i]
        let text = davor.text + dieser.text
        var schritte = [Schritt(.teilAendern(video: video, teil: davor.id, feld: .text(text)))]
        var zurueckText = [Schritt(.teilAendern(video: video, teil: davor.id, feld: .text(davor.text)))]
        let neuerTitel = titel(aus: text.joined(separator: " "))
        if titelKommtAusZeile(davor), neuerTitel != davor.titel {
            schritte.append(Schritt(.teilAendern(video: video, teil: davor.id, feld: .titel(neuerTitel))))
            zurueckText.append(Schritt(.teilAendern(video: video, teil: davor.id, feld: .titel(davor.titel))))
        }
        schritte.append(Schritt(.teilLoeschen(video: video, teil: dieser.id)))
        let wiederEinfuegen = einfuegenSchritt(fuer: dieser.id, in: plan, video: video)
        let frage = mitAufnahmen.contains(dieser.id)
            ? PlanFrage(titel: "Zusammenlegen?", zeile: aufnahmenZeile(dieser), knopf: "Zusammenlegen")
            : nil
        return PlanBearbeitung(schritte: schritte, zurueck: wiederEinfuegen + zurueckText, fokus: .stueck(davor.id),
                               frage: frage, hinweis: zusammengelegtHinweis)
    }

    /// Ein Stück löschen (Wischen). Hängen Aufnahmen daran, wird vorher gefragt; Rückgängig holt es mit derselben Kennung zurück.
    public static func loeschen(_ teilId: Kennung, plan: Plan, video: Kennung, mitAufnahmen: Set<Kennung> = []) -> PlanBearbeitung {
        guard let (a, t) = stelle(von: teilId, in: plan) else { return .nichts }
        let teil = plan.abschnitte[a].teile[t]
        let frage = mitAufnahmen.contains(teilId)
            ? PlanFrage(titel: "Stück löschen?", zeile: aufnahmenZeile(teil), knopf: "Löschen")
            : nil
        return PlanBearbeitung(schritte: [Schritt(.teilLoeschen(video: video, teil: teilId))],
                               zurueck: einfuegenSchritt(fuer: teilId, in: plan, video: video),
                               frage: frage, hinweis: geloeschtHinweis)
    }

    /// Ein Stück verschieben (Ziehen). `von` und `nach` zählen in `PlanTafel.eintraege` desselben Plans, `nach` wie bei
    /// SwiftUI `onMove`: die Stelle vor dem Umstellen, vor der das Stück landet. Wer über eine Kapitelzeile zieht, wechselt das Kapitel.
    public static func verschieben(von: Int, nach: Int, plan: Plan, video: Kennung) -> PlanBearbeitung {
        var eintraege = PlanTafel.reihe(plan)
        guard eintraege.indices.contains(von), case .stueck(let teilId, _) = eintraege[von] else { return .nichts }
        let ziel = min(max(nach > von ? nach - 1 : nach, 0), eintraege.count - 1)
        guard ziel != von else { return .nichts }
        let bewegt = eintraege.remove(at: von)
        eintraege.insert(bewegt, at: ziel)
        guard var kapitelId = plan.abschnitte.first?.id else { return .nichts }
        var vorher: Kennung?
        if ziel > 0 {
            switch eintraege[ziel - 1] {
            case .kopf(let k): kapitelId = k
            case .stueck(let v, let k): kapitelId = k; vorher = v
            }
        }
        return verschieben(teilId, inKapitel: kapitelId, nach: vorher, plan: plan, video: video)
    }

    /// Ein Stück eine Stelle nach oben (`um: -1`) oder unten (`um: 1`) – für VoiceOver und die Knöpfe im offenen Stück.
    public static func verschieben(_ teilId: Kennung, um richtung: Int, plan: Plan, video: Kennung) -> PlanBearbeitung {
        let eintraege = PlanTafel.reihe(plan)
        guard let i = eintraege.firstIndex(where: { $0.teilId == teilId }) else { return .nichts }
        let nach = richtung < 0 ? i - 1 : i + 2
        guard nach >= 0, nach <= eintraege.count else { return .nichts }
        return verschieben(von: i, nach: nach, plan: plan, video: video)
    }

    private static func verschieben(_ teilId: Kennung, inKapitel kapitelId: Kennung, nach vorher: Kennung?, plan: Plan,
                                    video: Kennung) -> PlanBearbeitung {
        guard let (a, t) = stelle(von: teilId, in: plan) else { return .nichts }
        let altKapitel = plan.abschnitte[a].id
        let altVorher = t > 0 ? plan.abschnitte[a].teile[t - 1].id : nil
        guard altKapitel != kapitelId || altVorher != vorher else { return .nichts }
        return PlanBearbeitung(
            schritte: [Schritt(.teilVerschieben(video: video, teil: teilId, abschnitt: kapitelId, nach: vorher))],
            zurueck: [Schritt(.teilVerschieben(video: video, teil: teilId, abschnitt: altKapitel, nach: altVorher))],
            fokus: nil, hinweis: nil)
    }

    // MARK: Angaben eines Stücks

    /// Eine Angabe eines Stücks setzen (Art, Dauer, Kamera, Ort …). Gleicher Wert = nichts zu tun.
    public static func setzen(_ feld: TeilFeld, teil teilId: Kennung, plan: Plan, video: Kennung) -> PlanBearbeitung {
        guard let (a, t) = stelle(von: teilId, in: plan) else { return .nichts }
        let alt = wert(wie: feld, von: plan.abschnitte[a].teile[t])
        guard alt != feld else { return .nichts }
        return PlanBearbeitung(schritte: [Schritt(.teilAendern(video: video, teil: teilId, feld: feld))],
                               zurueck: [Schritt(.teilAendern(video: video, teil: teilId, feld: alt))])
    }

    /// Die feste Dauer um `schritte` × 5 s ändern (nie unter 5 s). Ohne feste Dauer beginnt sie bei der Dauer, die das Stück jetzt hat.
    public static func dauerAendern(_ teilId: Kennung, um schritte: Int, plan: Plan, video: Kennung, tempo: Int?) -> PlanBearbeitung {
        guard let teil = plan.alleTeile.first(where: { $0.id == teilId }) else { return .nichts }
        let jetzt = teil.festeDauerMs ?? PlanRechnung.dauerMs(teil: teil, tempo: tempo)
        let gerundet = (jetzt + dauerSchrittMs / 2) / dauerSchrittMs * dauerSchrittMs
        let neu = max(dauerSchrittMs, gerundet + schritte * dauerSchrittMs)
        return setzen(.festeDauerMs(neu), teil: teilId, plan: plan, video: video)
    }

    /// Der Wert, den das Stück für dasselbe Feld wie `feld` gerade hat.
    static func wert(wie feld: TeilFeld, von teil: Teil) -> TeilFeld {
        switch feld {
        case .titel: return .titel(teil.titel)
        case .art: return .art(teil.art)
        case .text: return .text(teil.text)
        case .stichworte: return .stichworte(teil.stichworte)
        case .kameraWunsch: return .kameraWunsch(teil.kameraWunsch)
        case .dazu: return .dazu(teil.dazu)
        case .marker: return .marker(teil.marker)
        case .imDrehZeigen: return .imDrehZeigen(teil.imDrehZeigen)
        case .festeDauerMs: return .festeDauerMs(teil.festeDauerMs)
        case .ortId: return .ortId(teil.ortId)
        }
    }

    // MARK: Kapitel

    /// Ab diesem Stück beginnt ein neues Kapitel (es und alle danach im selben Kapitel wandern hinein).
    public static func kapitelAbHier(_ teilId: Kennung, plan: Plan, video: Kennung) -> PlanBearbeitung {
        guard let (a, t) = stelle(von: teilId, in: plan), t > 0 else { return .nichts }
        let alt = plan.abschnitte[a]
        let neu = Abschnitt(titel: kapitelName(nummer: a + 2), farbe: alt.farbe % 5 + 1, zielDauerMs: 0)
        var schritte = [Schritt(.abschnittEinfuegen(video: video, abschnitt: neu, nach: alt.id))]
        var zurueck: [Schritt] = []
        var vorherNeu: Kennung?
        var vorherAlt = alt.teile[t - 1].id
        for teil in alt.teile[t...] {
            schritte.append(Schritt(.teilVerschieben(video: video, teil: teil.id, abschnitt: neu.id, nach: vorherNeu)))
            zurueck.append(Schritt(.teilVerschieben(video: video, teil: teil.id, abschnitt: alt.id, nach: vorherAlt)))
            vorherNeu = teil.id
            vorherAlt = teil.id
        }
        zurueck.append(Schritt(.abschnittLoeschen(video: video, abschnitt: neu.id)))
        return PlanBearbeitung(schritte: schritte, zurueck: zurueck, fokus: .stueck(teilId))
    }

    /// Ein Kapitel auflösen: Seine Stücke kommen ans Ende des Kapitels davor (beim ersten an den Anfang des nächsten).
    /// Das letzte Kapitel bleibt immer.
    public static func kapitelAufloesen(_ kapitelId: Kennung, plan: Plan, video: Kennung) -> PlanBearbeitung {
        guard plan.abschnitte.count > 1, let a = plan.abschnitte.firstIndex(where: { $0.id == kapitelId }) else { return .nichts }
        let kapitel = plan.abschnitte[a]
        let zielKapitel = a > 0 ? plan.abschnitte[a - 1] : plan.abschnitte[a + 1]
        var schritte: [Schritt] = []
        var vorher: Kennung? = a > 0 ? zielKapitel.teile.last?.id : nil
        for teil in kapitel.teile {
            schritte.append(Schritt(.teilVerschieben(video: video, teil: teil.id, abschnitt: zielKapitel.id, nach: vorher)))
            vorher = teil.id
        }
        schritte.append(Schritt(.abschnittLoeschen(video: video, abschnitt: kapitelId)))
        var leer = kapitel
        leer.teile = []
        var zurueck = [Schritt(.abschnittEinfuegen(video: video, abschnitt: leer, nach: a > 0 ? plan.abschnitte[a - 1].id : nil))]
        var vorherZurueck: Kennung?
        for teil in kapitel.teile {
            zurueck.append(Schritt(.teilVerschieben(video: video, teil: teil.id, abschnitt: kapitelId, nach: vorherZurueck)))
            vorherZurueck = teil.id
        }
        return PlanBearbeitung(schritte: schritte, zurueck: zurueck, hinweis: kapitelAufgeloestHinweis)
    }

    /// Ein Kapitel umbenennen. Leer = es heißt wieder nach seiner Stelle („Kapitel 2“).
    public static func kapitelUmbenennen(_ kapitelId: Kennung, zu titel: String, plan: Plan, video: Kennung) -> PlanBearbeitung {
        guard let a = plan.abschnitte.firstIndex(where: { $0.id == kapitelId }) else { return .nichts }
        let neu = PlanNamen.name(titel, ebene: .kapitel, nummer: a + 1)
        let alt = plan.abschnitte[a].titel
        guard neu != alt else { return .nichts }
        return PlanBearbeitung(schritte: [Schritt(.abschnittAendern(video: video, abschnitt: kapitelId, feld: .titel(neu)))],
                               zurueck: [Schritt(.abschnittAendern(video: video, abschnitt: kapitelId, feld: .titel(alt)))])
    }

    /// Der Name, den ein Kapitel vom Editor bekommt („Kapitel 2“).
    public static func kapitelName(nummer: Int) -> String {
        PlanNamen.name(nil, ebene: .kapitel, nummer: nummer)
    }

    /// Ein Name wie „Kapitel 3“: Er wird nach der Stelle gezeigt, nicht wie gespeichert (Kapitel können wandern).
    public static func istStandardName(_ titel: String) -> Bool {
        let vorsatz = PlanEbene.kapitel.wort + " "
        guard titel.hasPrefix(vorsatz) else { return false }
        let rest = titel.dropFirst(vorsatz.count)
        return !rest.isEmpty && rest.allSatisfy { $0.isASCII && $0.isNumber }
    }

    // MARK: Hilfen

    /// Ein neues Stück aus einer Zeile; Art, Kamera, Ort und Sprech-Art kommen vom Stück daneben (wie beim Weiterschreiben).
    static func neuerTeil(_ zeile: String, wie vorlage: Teil?) -> Teil {
        Teil(titel: titel(aus: zeile), art: vorlage?.art ?? .sprechen, text: saetze(zeile),
             kameraWunsch: vorlage?.kameraWunsch, imDrehZeigen: vorlage?.imDrehZeigen ?? .text,
             ortId: vorlage?.ortId, sprechArt: vorlage?.sprechArt)
    }

    private static func nachbar(an stelle: PlanEinfuegeStelle, in plan: Plan) -> Teil? {
        switch stelle {
        case .ende: return plan.alleTeile.last
        case .nach(let id), .vor(let id): return plan.alleTeile.first { $0.id == id } ?? plan.alleTeile.last
        }
    }

    /// Kapitel und Vorgänger für eine Einfüge-Stelle (der Plan hat mindestens ein Kapitel).
    private static func ziel(an stelle: PlanEinfuegeStelle, in plan: Plan) -> (Kennung, Kennung?) {
        let letztes = plan.abschnitte[plan.abschnitte.count - 1]
        let ende = (letztes.id, letztes.teile.last?.id)
        switch stelle {
        case .ende:
            return ende
        case .nach(let id):
            guard let (a, _) = self.stelle(von: id, in: plan) else { return ende }
            return (plan.abschnitte[a].id, id)
        case .vor(let id):
            guard let (a, t) = self.stelle(von: id, in: plan) else { return ende }
            return (plan.abschnitte[a].id, t > 0 ? plan.abschnitte[a].teile[t - 1].id : nil)
        }
    }

    /// Der Schritt, der ein Stück genau an seine jetzige Stelle zurücklegt.
    private static func einfuegenSchritt(fuer teilId: Kennung, in plan: Plan, video: Kennung) -> [Schritt] {
        guard let (a, t) = stelle(von: teilId, in: plan) else { return [] }
        let kapitel = plan.abschnitte[a]
        return [Schritt(.teilEinfuegen(video: video, abschnitt: kapitel.id, teil: kapitel.teile[t],
                                       nach: t > 0 ? kapitel.teile[t - 1].id : nil))]
    }

    static func stelle(von teilId: Kennung, in plan: Plan) -> (Int, Int)? {
        for (a, kapitel) in plan.abschnitte.enumerated() {
            if let t = kapitel.teile.firstIndex(where: { $0.id == teilId }) { return (a, t) }
        }
        return nil
    }

    private static func aufnahmenZeile(_ teil: Teil) -> String {
        "An „\(teil.titel)“ hängen Aufnahmen. Sie bleiben gespeichert, gehören dann aber zu keinem Stück."
    }

    private static func endetMitZeilenende(_ text: String) -> Bool {
        let z = Zeilen.vereinheitlicht(text).split(separator: "\n", omittingEmptySubsequences: false)
        return z.count > 1 && (z.last.map { $0.trimmingCharacters(in: .whitespaces).isEmpty } ?? false)
    }

    private static func beginntMitZeilenende(_ text: String) -> Bool {
        let z = Zeilen.vereinheitlicht(text).split(separator: "\n", omittingEmptySubsequences: false)
        return z.count > 1 && (z.first.map { $0.trimmingCharacters(in: .whitespaces).isEmpty } ?? false)
    }

    /// Die Schritte nacheinander auf den Plan angewandt (für die Vorschau in der App ohne Abgleich und für Tests).
    /// nil, wenn ein Schritt nicht mehr geht.
    public static func angewandt(_ schritte: [Schritt], auf plan: Plan?) -> Plan? {
        var dokument = plan.map { Dokument.plan($0) }
        for schritt in schritte {
            guard case .neu(let neu) = schritt.anwenden(auf: dokument) else { return nil }
            dokument = neu
        }
        return dokument?.plan
    }
}
