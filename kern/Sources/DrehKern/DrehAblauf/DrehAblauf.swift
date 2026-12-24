import Foundation

/// Zustand eines Drehs.
public enum DrehZustand: String, Hashable, Sendable, CaseIterable {
    case bereit
    case laeuft
    case pause
    case fertig
}

/// Eine Eingabe im Dreh (Knopf, Schalter).
public enum DrehEingabe: Hashable, Sendable {
    case starten
    case nochmal
    case weiter
    case merken
    case rueckgaengig
    case pause
    case fortsetzen
    case textModus(DrehTextModus)
    case fertig
    /// „Von vorn“ (nur „In einem durch“): Der Bereich beginnt wieder beim ersten Teil, die Kamera läuft weiter.
    case vonVorn
}

/// Warum eine Eingabe nicht geht. Der Ablauf bleibt dann unverändert.
public enum DrehFehler: Error, Hashable, Sendable {
    /// Die Eingabe passt nicht zum Zustand.
    case nichtMoeglich(DrehZustand)
    /// Der Dreh hat keine Teile (B-Roll zählt nicht).
    case keineTeile
    /// Zeit liegt vor dem letzten Ereignis.
    case zeitZurueck
    /// Kein Weiter, das rückgängig gemacht werden kann.
    case nichtsRueckgaengig
    /// Weiter liegt mehr als 5 s zurück.
    case zuSpaet
    /// Es läuft gerade kein Take.
    case keinTake
    /// Nur nach „In einem durch“.
    case nurInEinemDurch
    /// Diese Nummer gibt es in der Zuordnung nicht.
    case unbekannteNummer
    /// Teil gehört nicht zum Dreh.
    case unbekannterTeil
}

/// Der Ablauf eines Drehs: Eingaben → Ereignisse. Hängt nur an, ändert nie alte Ereignisse.
/// Takes, Zeichen und Bilanz leitet `TakeAbleitung` aus den Ereignissen ab.
///
/// Jede Änderung des Zustands entsteht aus einem Ereignis (`anwenden`). Darum lässt sich der Ablauf nach
/// App-Ende oder Absturz aus Dreh und Ereignis-Datei wiederherstellen (`wiederherstellen`). Ausnahmen ohne
/// Ereignis: die Vorschläge der Zuordnung (`vorschlaegeSetzen`, werden neu gerechnet) und Fertig in der Pause
/// (steht in `Dreh.ende`).
///
/// Kamera: Sie läuft, solange `aufnahmeOffen` gilt. Nach dem letzten Weiter läuft sie bis `nachlaufBisMs`
/// weiter (Rückgängig-Frist); dann ruft die App `nachlaufBeenden`. Erst das schreibt das Aufnahme-Ende.
public struct DrehAblauf: Sendable {
    /// Ein zweites Weiter binnen dieser Zeit (ms, einschließlich) wird verschluckt (Doppeltipp).
    public static let doppeltippMs = 500

    public let dreh: Dreh
    public let geraetId: Kennung
    /// Die Teile in Plan-Reihenfolge, ohne B-Roll.
    public let teile: [Kennung]
    public private(set) var zustand: DrehZustand = .bereit
    public private(set) var textModus: DrehTextModus
    /// Alle Ereignisse bisher (nur angehängt).
    public private(set) var ereignisse: [Ereignis] = []
    /// Stelle des aktuellen Teils in `teile`.
    public private(set) var teilIndex: Int?
    public private(set) var takeLaeuft = false
    /// Die Aufnahme läuft (zwischen Aufnahme-Start und Aufnahme-Ende): so lange läuft die Kamera.
    public private(set) var aufnahmeOffen = false
    /// Nach dem letzten Weiter: bis zu dieser Zeit (ms) läuft die Kamera nach; dann `nachlaufBeenden`.
    public private(set) var nachlaufBisMs: Int?
    /// Die Zuordnung nach „In einem durch“ (Vorschläge, ggf. geändert).
    public private(set) var zuordnung: [TakeVorschlag] = []
    public private(set) var zuordnungBestaetigt = false
    /// „In einem durch“: der wievielte Durchlauf des Bereichs (1, 2, …). Jedes „Von vorn“ zählt einen weiter.
    public private(set) var durchlauf = 1
    /// Dynamischer Dreh (DA10): der Bereich unter dem Zeiger. Er entsteht nur aus Ereignissen: `aufnahme_start` (Bereich beim Start) und
    /// `grenze` mit Ziel (Weiter ohne Erkennung, Pille). nil = noch keiner gewählt; dann gilt der erste Bereich der Auswahl.
    public private(set) var bereichZeiger: Kennung?

    public let bisherigeTakes: [Kennung: Int]
    private var takesImDreh: [Kennung: Int] = [:]
    /// Beginn des laufenden Takes (bzw. des letzten Anlaufs nach einem Neustart).
    private var takeSeitMs = 0
    private var letztesWeiter: (zeitMs: Int, ids: [Kennung], index: Int, seitMs: Int)?
    /// Zeit des letzten Weiter, das wirkte; jede andere Eingabe danach löscht sie (FK3B G4: Doppeltipp-Sperre).
    /// Wird nur in `aufnehmen` gesetzt, damit sie nach `wiederherstellen` wie live gilt.
    private var letztesWeiterTippMs: Int?
    /// Kennung des zuletzt angewandten Ereignisses (ohne Kopplung).
    private var zuletzt: Kennung?
    /// Späteste Zeit aller Ereignisse bisher.
    private var bisherMs = 0

    /// - Parameters:
    ///   - dreh: der Dreh (Art und gewählte Teile).
    ///   - plan: der Plan des Videos (Reihenfolge und Art der Teile).
    ///   - textModus: Startwert aus dem Konto.
    ///   - bisherigeTakes: Takes je Teil aus früheren Drehs (für die Take-Nummer beim Nachdrehen).
    public init(dreh: Dreh, plan: Plan, geraetId: Kennung, textModus: DrehTextModus = .ablesen,
                bisherigeTakes: [Kennung: Int] = [:]) {
        self.dreh = dreh
        self.geraetId = geraetId
        self.textModus = textModus
        self.bisherigeTakes = bisherigeTakes
        let gewaehlt = Set(dreh.teilIds)
        self.teile = plan.alleTeile.filter { gewaehlt.contains($0.id) && $0.art != .bRoll }.map { $0.id }
    }

    /// Stellt den Ablauf aus dem Dreh und seinen Ereignissen wieder her (nach App-Ende oder Absturz):
    /// Zustand, Teil, Take, Zuordnung, Rückgängig und Nachlauf sind wie vorher. Eine Aufnahme, die noch offen ist,
    /// beendet danach `offeneAufnahmeBeenden`. Hat der Dreh ein Ende (`Dreh.ende`), ist er fertig.
    public static func wiederherstellen(dreh: Dreh, plan: Plan, geraetId: Kennung, ereignisse: [Ereignis],
                                        textModus: DrehTextModus = .ablesen,
                                        bisherigeTakes: [Kennung: Int] = [:]) -> DrehAblauf {
        var a = DrehAblauf(dreh: dreh, plan: plan, geraetId: geraetId, textModus: textModus,
                           bisherigeTakes: bisherigeTakes)
        // Nur die Ereignisse der Regie (FK3B H2): Kameras schreiben mit Dreh-Zeit 0 ins selbe Protokoll.
        for e in TakeAbleitung.nachZeit(TakeAbleitung.regieEreignisse(ereignisse)) {
            a.aufnehmen(e)
        }
        if dreh.ende != nil, a.zustand == .pause {
            a.zustand = .fertig
        }
        return a
    }

    /// „In einem durch“ ist fertig gedreht (Kamera aus) und wartet auf „Alles bestätigen“ (VK8). Die einzige Stelle
    /// dieser Regel: Phase der Steuerung und Bestand fragen hier.
    public var wartetAufZuordnung: Bool {
        dreh.art == .inEinemDurch && zustand == .fertig && !aufnahmeOffen && !zuordnungBestaetigt
    }

    /// Der Teil, der gerade dran ist.
    public var aktuellerTeil: Kennung? {
        teilIndex.map { teile[$0] }
    }

    /// Nummer des laufenden Takes in seinem Teil (über frühere Drehs weitergezählt).
    public var aktuelleTakeNummer: Int? {
        guard takeLaeuft, let teil = aktuellerTeil else { return nil }
        return (bisherigeTakes[teil] ?? 0) + (takesImDreh[teil] ?? 0)
    }

    /// Bis zu dieser Zeit (ms) wirkt Rückgängig; nil, wenn nichts rückgängig zu machen ist.
    public var rueckgaengigBisMs: Int? {
        letztesWeiter.map { $0.zeitMs + TakeAbleitung.rueckgaengigFristMs }
    }

    /// Dreh und Ereignisse zum Ableiten.
    public var mitEreignissen: DrehMitEreignissen {
        DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse)
    }

    private var letzteZeitMs: Int { bisherMs }

    // MARK: - Eingaben

    /// Verarbeitet eine Eingabe zur Zeit `zeitMs` (ms ab Start des Drehs) und gibt die neuen Ereignisse zurück.
    /// Ein Weiter binnen `doppeltippMs` nach einem Weiter wird verschluckt (keine Ereignisse, kein Fehler).
    /// Es zählt die letzte Eingabe: Weiter, Merken, Weiter ist kein Doppeltipp.
    @discardableResult
    public mutating func eingabe(_ eingabe: DrehEingabe, zeitMs: Int) throws -> [Ereignis] {
        guard zeitMs >= letzteZeitMs, zeitMs >= 0 else { throw DrehFehler.zeitZurueck }
        if eingabe == .weiter, let w = letztesWeiterTippMs, zeitMs - w <= Self.doppeltippMs {
            return []
        }
        let vorher = self
        let anfang = ereignisse.count
        do {
            try ausfuehren(eingabe, zeitMs: zeitMs)
        } catch {
            self = vorher
            throw error
        }
        return Array(ereignisse[anfang...])
    }

    private mutating func ausfuehren(_ eingabe: DrehEingabe, zeitMs t: Int) throws {
        // Rückgängig zuerst prüfen: nach Ablauf der Frist heißt es „zu spät“, auch wenn der Nachlauf schon vorbei ist.
        if eingabe == .rueckgaengig {
            guard let w = letztesWeiter else { throw DrehFehler.nichtsRueckgaengig }
            guard t - w.zeitMs <= TakeAbleitung.rueckgaengigFristMs else { throw DrehFehler.zuSpaet }
            dazu(.rueckgaengig, t, [DatenSchluessel.ereignisIds: .liste(w.ids.map { .text($0.text) })])
            return
        }
        nachlaufAbschliessen(vor: t)

        switch eingabe {
        case .starten:
            guard zustand == .bereit else { throw DrehFehler.nichtMoeglich(zustand) }
            guard !teile.isEmpty else { throw DrehFehler.keineTeile }
            dazu(.aufnahmeStart, t)
            dazu(.takeStart, t, teil: teile[0])

        case .nochmal:
            guard zustand == .laeuft, let i = teilIndex else { throw DrehFehler.nichtMoeglich(zustand) }
            if takeLaeuft {
                dazu(.takeEnde, t, teil: teile[i], urteil: .nochmal)
            }
            dazu(.takeStart, t, teil: teile[i])

        case .weiter:
            guard zustand == .laeuft, let i = teilIndex else { throw DrehFehler.nichtMoeglich(zustand) }
            guard takeLaeuft else { throw DrehFehler.keinTake }
            // Nach dem letzten Teil ist der Dreh fertig; die Kamera läuft bis zum Ende der Rückgängig-Frist nach.
            // „In einem durch“ endet nur mit Fertig.
            dazu(.takeEnde, t, teil: teile[i], urteil: .gut)
            if i + 1 < teile.count {
                dazu(.takeStart, t, teil: teile[i + 1])
            }

        case .rueckgaengig:
            break // oben erledigt

        case .merken:
            guard zustand == .laeuft else { throw DrehFehler.nichtMoeglich(zustand) }
            var daten: [String: JSONWert] = [:]
            if takeLaeuft, let teil = aktuellerTeil { daten[DatenSchluessel.teilId] = .text(teil.text) }
            dazu(.merken, t, daten)

        case .pause:
            guard zustand == .laeuft else { throw DrehFehler.nichtMoeglich(zustand) }
            if takeLaeuft, let teil = aktuellerTeil {
                dazu(.takeEnde, t, teil: teil, urteil: .abgebrochen)
            }
            dazu(.pause, t)
            dazu(.aufnahmeEnde, t)

        case .fortsetzen:
            guard zustand == .pause, !teile.isEmpty else { throw DrehFehler.nichtMoeglich(zustand) }
            // Ohne Teil (Absturz zwischen Aufnahme-Start und erstem Take): beim ersten Teil weiter.
            let i = teilIndex ?? 0
            dazu(.aufnahmeStart, t)
            dazu(.takeStart, t, teil: teile[i])

        case .vonVorn:
            guard dreh.art == .inEinemDurch else { throw DrehFehler.nurInEinemDurch }
            guard zustand == .laeuft || zustand == .pause, !teile.isEmpty else { throw DrehFehler.nichtMoeglich(zustand) }
            // Läuft die Aufnahme, endet der Anlauf wie bei „Nochmal“ (eine sichere Grenze fürs Zuordnen) und der
            // erste Teil beginnt; derselbe Clip. In der Pause rückt nur die Stelle auf den ersten Teil.
            if zustand == .laeuft {
                if takeLaeuft, let teil = aktuellerTeil {
                    dazu(.takeEnde, t, teil: teil, urteil: .nochmal)
                }
                dazu(.takeStart, t, teil: teile[0])
            }
            dazu(.neustartErkannt, t, [
                DatenSchluessel.teilId: .text(teile[0].text),
                DatenSchluessel.beginnMs: .ganzzahl(t),
                DatenSchluessel.herkunft: .text(DatenSchluessel.herkunftKnopf),
            ])

        case .textModus(let modus):
            guard zustand != .fertig else { throw DrehFehler.nichtMoeglich(zustand) }
            guard modus != textModus else { return }
            dazu(.textModus, t, [DatenSchluessel.modus: .text(modus.rawValue)])

        case .fertig:
            switch zustand {
            case .laeuft:
                if takeLaeuft, let teil = aktuellerTeil {
                    dazu(.takeEnde, t, teil: teil, urteil: .abgebrochen)
                }
                dazu(.aufnahmeEnde, t)
            case .pause:
                // Die Aufnahme ist schon beendet; das Ende des Drehs steht in `Dreh.ende`.
                zustand = .fertig
            case .bereit, .fertig:
                throw DrehFehler.nichtMoeglich(zustand)
            }
        }
    }

    // MARK: - Kamera

    /// Beendet den Nachlauf nach dem letzten Weiter: schreibt das Aufnahme-Ende zur Zeit `zeitMs`
    /// (dann, wenn die Kamera stoppt; regulär bei `nachlaufBisMs`). Danach ist kein Rückgängig mehr möglich.
    /// Ohne Nachlauf: nichts.
    @discardableResult
    public mutating func nachlaufBeenden(zeitMs: Int) throws -> [Ereignis] {
        guard zeitMs >= letzteZeitMs, zeitMs >= 0 else { throw DrehFehler.zeitZurueck }
        guard nachlaufBisMs != nil, aufnahmeOffen else { return [] }
        let anfang = ereignisse.count
        dazu(.aufnahmeEnde, zeitMs)
        return Array(ereignisse[anfang...])
    }

    /// Nach `wiederherstellen`: beendet eine Aufnahme, die beim App-Ende noch offen war. Sie endet am letzten
    /// Knopf- oder Aufnahme-Ereignis (wie in `TakeAbleitung`; nicht an Kopplung oder einer Entscheidung danach).
    /// Lief der Dreh, ist er danach in Pause (ein laufender Take ist abgebrochen); im Nachlauf bleibt er fertig.
    /// Ohne offene Aufnahme: nichts.
    /// `nichtFruehrerAlsMs`: frühester Zeitpunkt für das Ende (dynamischer Dreh, DA10: Wörter nach dem letzten Knopf gehören noch zur
    /// Aufnahme, ihre Takes gingen sonst verloren). Ohne Angabe gilt der letzte Knopf wie bisher.
    @discardableResult
    public mutating func offeneAufnahmeBeenden(nichtFruehrerAlsMs: Int = 0) -> [Ereignis] {
        guard aufnahmeOffen || zustand == .laeuft else { return [] }
        let t = max(TakeAbleitung.letzteAufnahmeMs(ereignisse), nichtFruehrerAlsMs)
        let anfang = ereignisse.count
        if zustand == .laeuft {
            if takeLaeuft, let teil = aktuellerTeil {
                dazu(.takeEnde, t, teil: teil, urteil: .abgebrochen)
            }
            dazu(.pause, t)
        }
        if aufnahmeOffen {
            dazu(.aufnahmeEnde, t)
        }
        return Array(ereignisse[anfang...])
    }

    // MARK: - Stimme

    /// Ein Neustart, den das Mitlesen erkannt hat (`Neustart.zeitMs` = Beginn des neuen Anlaufs, ms ab Start des
    /// Drehs). Teil für Teil (und Nachdrehen): Beginnt der laufende Teil ganz von vorn, endet der Anlauf davor als
    /// „Nochmal“ und ein neuer Take beginnt (`neustart_erkannt`). Die Meldung nennt dieselbe Take-Nummer wie die
    /// Bilanz. Passt der Neustart nicht zum laufenden Take, wird nichts gemeldet. Ein Neustart im Satz wird nur
    /// gemeldet; „In einem durch“ teilt erst das Zuordnen.
    public mutating func neustart(_ n: Neustart, zeitMs: Int) throws -> (ereignisse: [Ereignis], meldung: String?) {
        guard zeitMs >= letzteZeitMs, zeitMs >= 0 else { throw DrehFehler.zeitZurueck }
        guard n.ganzerTeil, dreh.art != .inEinemDurch else { return ([], n.meldung) }
        guard zustand == .laeuft, takeLaeuft, let teil = aktuellerTeil, n.teilId == teil,
              n.zeitMs > takeSeitMs, n.zeitMs <= zeitMs
        else { return ([], nil) }
        let anfang = ereignisse.count
        dazu(.neustartErkannt, zeitMs, [
            DatenSchluessel.teilId: .text(teil.text),
            DatenSchluessel.beginnMs: .ganzzahl(n.zeitMs),
        ])
        let nummer = aktuelleTakeNummer ?? 0
        return (Array(ereignisse[anfang...]), "Neustart erkannt: Teil \(n.teilNummer), Take \(nummer) beginnt")
    }

    // MARK: - Nach dem Dreh

    /// Nimmt die Take-Vorschläge nach „In einem durch“ entgegen (erzeugt noch kein Ereignis).
    public mutating func vorschlaegeSetzen(_ vorschlaege: [TakeVorschlag]) throws {
        guard dreh.art == .inEinemDurch else { throw DrehFehler.nurInEinemDurch }
        guard zustand == .fertig else { throw DrehFehler.nichtMoeglich(zustand) }
        zuordnung = vorschlaege
    }

    /// Ändert einen Eintrag der Zuordnung (Nummer ab 1). Ein geänderter Eintrag ist sicher.
    @discardableResult
    public mutating func zuordnungAendern(nummer: Int, teilId: Kennung, vonMs: Int, bisMs: Int, zeitMs: Int) throws -> [Ereignis] {
        guard dreh.art == .inEinemDurch else { throw DrehFehler.nurInEinemDurch }
        guard zustand == .fertig else { throw DrehFehler.nichtMoeglich(zustand) }
        guard zuordnung.indices.contains(nummer - 1) else { throw DrehFehler.unbekannteNummer }
        guard teile.contains(teilId) else { throw DrehFehler.unbekannterTeil }
        guard zeitMs >= letzteZeitMs else { throw DrehFehler.zeitZurueck }
        var liste = zuordnung
        liste[nummer - 1] = TakeVorschlag(teilId: teilId, vonMs: vonMs, bisMs: bisMs, sicher: true)
        let anfang = ereignisse.count
        nachlaufAbschliessen(vor: zeitMs)
        dazu(.zuordnungGeaendert, zeitMs, [
            DatenSchluessel.nummer: .ganzzahl(nummer),
            DatenSchluessel.takes: .liste(liste.map { $0.json }),
        ])
        return Array(ereignisse[anfang...])
    }

    /// Ersetzt einen Eintrag der Zuordnung (Nummer ab 1) durch `eintrag` (VK8: annehmen, verschieben, Grenzen, verwerfen,
    /// zurückholen). `aktion` steht wahlweise im Ereignis. Die Regeln (Länge, Clip) prüft die Steuerung.
    @discardableResult
    public mutating func zuordnungErsetzen(nummer: Int, durch eintrag: TakeVorschlag, aktion: String, zeitMs: Int) throws -> [Ereignis] {
        guard dreh.art == .inEinemDurch else { throw DrehFehler.nurInEinemDurch }
        guard zustand == .fertig else { throw DrehFehler.nichtMoeglich(zustand) }
        guard zuordnung.indices.contains(nummer - 1) else { throw DrehFehler.unbekannteNummer }
        guard teile.contains(eintrag.teilId) else { throw DrehFehler.unbekannterTeil }
        guard zeitMs >= letzteZeitMs else { throw DrehFehler.zeitZurueck }
        var liste = zuordnung
        liste[nummer - 1] = eintrag
        let anfang = ereignisse.count
        nachlaufAbschliessen(vor: zeitMs)
        dazu(.zuordnungGeaendert, zeitMs, [
            DatenSchluessel.nummer: .ganzzahl(nummer),
            DatenSchluessel.aktion: .text(aktion),
            DatenSchluessel.takes: .liste(liste.map { $0.json }),
        ])
        return Array(ereignisse[anfang...])
    }

    /// „Alles bestätigen“: übernimmt die Zuordnung. Ohne Bestätigung wird nichts übernommen.
    @discardableResult
    public mutating func zuordnungBestaetigen(zeitMs: Int) throws -> [Ereignis] {
        guard dreh.art == .inEinemDurch else { throw DrehFehler.nurInEinemDurch }
        guard zustand == .fertig else { throw DrehFehler.nichtMoeglich(zustand) }
        guard zeitMs >= letzteZeitMs else { throw DrehFehler.zeitZurueck }
        let anfang = ereignisse.count
        nachlaufAbschliessen(vor: zeitMs)
        dazu(.zuordnungBestaetigt, zeitMs, [DatenSchluessel.takes: .liste(zuordnung.map { $0.json })])
        return Array(ereignisse[anfang...])
    }

    /// Setzt das Zeichen eines Teils von Hand (z. B. ✕ = nachdrehen).
    @discardableResult
    public mutating func zeichenSetzen(_ zeichen: TeilZeichen, teilId: Kennung, zeitMs: Int) throws -> [Ereignis] {
        guard zustand == .fertig else { throw DrehFehler.nichtMoeglich(zustand) }
        guard zeitMs >= letzteZeitMs else { throw DrehFehler.zeitZurueck }
        let anfang = ereignisse.count
        nachlaufAbschliessen(vor: zeitMs)
        dazu(.urteilGesetzt, zeitMs, [
            DatenSchluessel.teilId: .text(teilId.text),
            DatenSchluessel.zeichen: .text(zeichen.rawValue),
        ])
        return Array(ereignisse[anfang...])
    }

    /// Wählt einen Take von Hand als besten (geht vor „der letzte gute“).
    @discardableResult
    public mutating func besterTake(_ take: Take, zeitMs: Int) throws -> [Ereignis] {
        guard zustand == .fertig else { throw DrehFehler.nichtMoeglich(zustand) }
        guard zeitMs >= letzteZeitMs else { throw DrehFehler.zeitZurueck }
        let anfang = ereignisse.count
        nachlaufAbschliessen(vor: zeitMs)
        dazu(.besterTake, zeitMs, [
            DatenSchluessel.teilId: .text(take.teilId.text),
            DatenSchluessel.takeDrehId: .text(take.drehId.text),
            DatenSchluessel.takeVonMs: .ganzzahl(take.vonMs),
        ])
        return Array(ereignisse[anfang...])
    }

    // MARK: - Ereignisse anwenden

    /// Ist der Nachlauf vor `zeitMs` abgelaufen, gilt die Kamera als gestoppt: Aufnahme-Ende am Ende der Frist.
    private mutating func nachlaufAbschliessen(vor zeitMs: Int) {
        guard let bis = nachlaufBisMs, zeitMs > bis, aufnahmeOffen else { return }
        dazu(.aufnahmeEnde, max(bis, letzteZeitMs))
    }

    private mutating func dazu(_ art: EreignisArt, _ zeitMs: Int, _ daten: [String: JSONWert] = [:]) {
        aufnehmen(Ereignis(drehId: dreh.id, geraetId: geraetId, zeitMs: zeitMs, art: art, daten: daten))
    }

    private mutating func dazu(_ art: EreignisArt, _ zeitMs: Int, teil: Kennung, urteil: TakeUrteil? = nil) {
        var daten: [String: JSONWert] = [DatenSchluessel.teilId: .text(teil.text)]
        if let urteil { daten[DatenSchluessel.urteil] = .text(urteil.rawValue) }
        dazu(art, zeitMs, daten)
    }

    /// Wendet ein Ereignis an und hängt es an (live und beim Wiederherstellen derselbe Weg).
    private mutating func aufnehmen(_ e: Ereignis) {
        anwenden(e)
        ereignisse.append(e)
        bisherMs = max(bisherMs, e.zeitMs)
        if !TakeAbleitung.uebergangeneArten.contains(e.art) { zuletzt = e.id }
        weiterTippMerken(e)
    }

    /// Die Doppeltipp-Sperre (FK3B G4) entsteht aus den Ereignissen, nicht aus der Eingabe: Live und beim
    /// Wiederherstellen gilt dieselbe Regel. Ein Take-Ende „gut“ ist ein Weiter; jede andere Eingabe danach
    /// löscht die Zeit. Take-Start gehört zum Weiter davor; Stimme und Kopplung ändern nichts.
    private mutating func weiterTippMerken(_ e: Ereignis) {
        switch e.art {
        case .takeEnde where e.urteil == .gut:
            letztesWeiterTippMs = e.zeitMs
        case .grenze:
            // Dynamischer Dreh (DA10): ein Tipp „Weiter“ ist ein Weiter, jeder andere Tipp löscht die Zeit.
            if case .grenze(let g)? = e.dynamisch, g.tipp == .weiter {
                letztesWeiterTippMs = e.zeitMs
            } else {
                letztesWeiterTippMs = nil
            }
        case .takeEnde, .aufnahmeStart, .aufnahmeEnde, .pause, .merken, .textModus, .rueckgaengig,
             .zuordnungBestaetigt, .zuordnungGeaendert, .urteilGesetzt, .besterTake:
            letztesWeiterTippMs = nil
        default:
            break // Take-Start, Ton-Marke, Stelle im Text, Neustart erkannt, Kopplung
        }
    }

    /// Die einzige Stelle, an der Ereignisse den Zustand ändern.
    private mutating func anwenden(_ e: Ereignis) {
        let t = e.zeitMs
        switch e.art {
        case .aufnahmeStart:
            aufnahmeOffen = true
            zustand = .laeuft
            letztesWeiter = nil
            nachlaufBisMs = nil
            if dreh.art == .dynamisch { bereichZeiger = e.aufnahmeBereichId }

        case .grenze:
            // Nur der dynamische Dreh: ein Ziel (Weiter ohne Erkennung, Pille) rückt den Zeiger.
            if dreh.art == .dynamisch, case .grenze(let g)? = e.dynamisch, let ziel = g.zielBereichId {
                bereichZeiger = ziel
            }

        case .takeStart:
            guard let teil = e.teilId, let i = teile.firstIndex(of: teil) else { return }
            // Ein Weiter schreibt Take-Ende und Take-Start: Rückgängig hebt beide auf.
            if var w = letztesWeiter, w.zeitMs == t, w.ids.count == 1, w.ids.first == zuletzt {
                w.ids.append(e.id)
                letztesWeiter = w
            } else {
                letztesWeiter = nil
            }
            teilIndex = i
            takeLaeuft = true
            takeSeitMs = t
            takesImDreh[teil, default: 0] += 1

        case .takeEnde:
            let seit = takeSeitMs
            takeLaeuft = false
            if e.urteil == .gut, let i = teilIndex {
                letztesWeiter = (zeitMs: t, ids: [e.id], index: i, seitMs: seit)
                if dreh.art != .inEinemDurch, i + 1 >= teile.count, aufnahmeOffen {
                    zustand = .fertig
                    nachlaufBisMs = t + TakeAbleitung.rueckgaengigFristMs
                }
            } else {
                letztesWeiter = nil
            }

        case .pause:
            zustand = .pause
            takeLaeuft = false
            letztesWeiter = nil
            nachlaufBisMs = nil

        case .aufnahmeEnde:
            aufnahmeOffen = false
            takeLaeuft = false
            letztesWeiter = nil
            nachlaufBisMs = nil
            if zustand == .laeuft { zustand = .fertig }

        case .rueckgaengig:
            // Wirkt nur auf das letzte Weiter und nur binnen der Frist (wie in `TakeAbleitung.aufgehoben`).
            guard let w = letztesWeiter, e.aufgehobeneIds == w.ids, t >= w.zeitMs,
                  t - w.zeitMs <= TakeAbleitung.rueckgaengigFristMs
            else { return }
            if let alt = teilIndex, alt != w.index, takeLaeuft {
                takesImDreh[teile[alt], default: 1] -= 1
            }
            teilIndex = w.index
            takeLaeuft = true
            takeSeitMs = w.seitMs
            zustand = .laeuft
            letztesWeiter = nil
            nachlaufBisMs = nil

        case .textModus:
            if let modus = e.daten[DatenSchluessel.modus]?.textWert.flatMap(DrehTextModus.init(rawValue:)) {
                textModus = modus
            }

        case .neustartErkannt:
            // „In einem durch“: Nur „Von vorn“ (Knopf) wirkt: erster Teil, nächster Durchlauf. Die Stimme teilt erst das Zuordnen.
            if dreh.art == .inEinemDurch {
                if e.neustartVomKnopf, !teile.isEmpty {
                    teilIndex = 0
                    durchlauf += 1
                    letztesWeiter = nil
                }
                return
            }
            // Gleiche Regel wie in `TakeAbleitung`: der laufende Teil beginnt neu, ein neuer Take.
            guard takeLaeuft, let teil = aktuellerTeil, e.teilId == teil,
                  let beginn = e.beginnMs, beginn > takeSeitMs, beginn <= t
            else { return }
            takesImDreh[teil, default: 0] += 1
            takeSeitMs = beginn
            letztesWeiter = nil

        case .zuordnungBestaetigt:
            zuordnung = e.zuordnung
            zuordnungBestaetigt = true
            nachDemDreh()

        case .zuordnungGeaendert:
            zuordnung = e.zuordnung
            nachDemDreh()

        case .urteilGesetzt, .besterTake:
            nachDemDreh()

        default:
            break // Merken, Ton-Marke, Stelle im Text, Kopplung: ändern den Ablauf nicht.
        }
    }

    /// Entscheidungen nach dem Dreh gibt es nur, wenn er fertig ist (auch wenn `Dreh.ende` noch fehlt).
    private mutating func nachDemDreh() {
        letztesWeiter = nil
        if zustand == .pause { zustand = .fertig }
    }
}

// MARK: - Dynamischer Dreh (DA10)

extension DrehAblauf {
    /// Die Aufnahmen (Nummern ab 1), zu denen schon ein `takes_erkannt` steht.
    public var clipsMitTakes: Set<Int> {
        Set(TakeAbleitung.gueltig(ereignisse).compactMap { e -> Int? in
            if case .takesErkannt(let t)? = e.dynamisch { return t.clip }
            return nil
        })
    }

    /// Eine Aufnahme beginnt (nur `dynamisch`, nur bereit oder in Pause): schreibt `aufnahme_start` mit Bereich (wahlweise),
    /// dem Schalter der Erkennung und „Ab hier“. Es gibt keinen Take-Start: die Takes entstehen erst aus den Wörtern.
    /// FS1: Die Aufnahme-Spanne der Film-Seite (`AufnahmeSpanne.start`) gibt dazu `bisBereichId`, `vonSatz`, `bisSatz` (nil = ohne Angabe).
    @discardableResult
    public mutating func aufnahmeStarten(bereichId: Kennung?, erkennung: Bool, abHier: Bool, zeitMs: Int,
                                         bisBereichId: Kennung? = nil, vonSatz: Int? = nil,
                                         bisSatz: Int? = nil) throws -> [Ereignis] {
        guard zeitMs >= letzteZeitMs, zeitMs >= 0 else { throw DrehFehler.zeitZurueck }
        guard dreh.art == .dynamisch, zustand == .bereit || zustand == .pause else {
            throw DrehFehler.nichtMoeglich(zustand)
        }
        nachlaufAbschliessen(vor: zeitMs)
        let e = Ereignis.aufnahmeStart(drehId: dreh.id, regieId: geraetId, zeitMs: zeitMs, bereichId: bereichId,
                                       erkennung: erkennung, abHier: abHier, bisBereichId: bisBereichId, vonSatz: vonSatz,
                                       bisSatz: bisSatz)
        aufnehmen(e)
        return [e]
    }

    /// Ein Tipp während der Aufnahme (nur `dynamisch`, nur laufend): schreibt `grenze`. Ein Weiter binnen `doppeltippMs` nach einem
    /// Weiter wird verschluckt (keine Ereignisse, kein Fehler), wie beim Weiter der anderen Arten.
    @discardableResult
    public mutating func grenze(_ g: Grenze, zeitMs: Int) throws -> [Ereignis] {
        guard zeitMs >= letzteZeitMs, zeitMs >= 0 else { throw DrehFehler.zeitZurueck }
        guard dreh.art == .dynamisch, zustand == .laeuft, aufnahmeOffen, g.istStimmig else {
            throw DrehFehler.nichtMoeglich(zustand)
        }
        if g.tipp == .weiter, let w = letztesWeiterTippMs, zeitMs - w <= Self.doppeltippMs {
            return []
        }
        let e = Ereignis.grenze(drehId: dreh.id, regieId: geraetId, zeitMs: zeitMs, inhalt: g)
        aufnehmen(e)
        return [e]
    }

    /// Das Ergebnis der Erkennung einer beendeten Aufnahme (nur `dynamisch`): `takes_erkannt`, höchstens einmal je Aufnahme.
    /// Gibt es zur Aufnahme schon eines oder läuft sie noch, passiert nichts.
    @discardableResult
    public mutating func takesErkanntSchreiben(_ inhalt: TakesErkannt, zeitMs: Int) throws -> [Ereignis] {
        guard zeitMs >= 0 else { throw DrehFehler.zeitZurueck }
        guard dreh.art == .dynamisch, !aufnahmeOffen else { throw DrehFehler.nichtMoeglich(zustand) }
        guard !clipsMitTakes.contains(inhalt.clip) else { return [] }
        let e = Ereignis.takesErkannt(drehId: dreh.id, regieId: geraetId, zeitMs: zeitMs, inhalt: inhalt)
        aufnehmen(e)
        return [e]
    }
}
