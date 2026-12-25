import Foundation

/// Ein Dreh mit seinen Ereignissen (so, wie sie in der Ereignis-Datei stehen).
public struct DrehMitEreignissen: Hashable, Sendable {
    public var dreh: Dreh
    public var ereignisse: [Ereignis]

    public init(dreh: Dreh, ereignisse: [Ereignis]) {
        self.dreh = dreh
        self.ereignisse = ereignisse
    }
}

/// Ein Take: ein Stück einer Aufnahme, das zu einem Teil gehört. Wird immer abgeleitet, nie gespeichert.
public struct Take: Hashable, Sendable {
    public var teilId: Kennung
    public var drehId: Kennung
    /// Nummer des Clips im Dreh (ab 1; jedes Fortsetzen nach Pause beginnt einen neuen Clip).
    public var clip: Int
    /// Beginn des Clips in ms ab Start des Drehs (zum Umrechnen in eine Stelle im Clip).
    public var clipStartMs: Int
    /// Beginn und Ende in ms ab Start des Drehs.
    public var vonMs: Int
    public var bisMs: Int
    /// Urteil; nil = unsicherer Vorschlag aus „In einem durch“.
    public var urteil: TakeUrteil?
    /// false nur bei unsicheren Vorschlägen aus „In einem durch“.
    public var sicher: Bool
    /// Nummer je Teil (ab 1), über alle Drehs des Videos gezählt.
    public var nummer: Int
    /// Abdeckung des Texts in Prozent (nur „In einem durch“ mit Text; sonst nil).
    public var abdeckung: Int?
    /// Feste Kennung des erkannten Takes (nur Dreh-Art `dynamisch`, aus der `Belegung`; sonst nil).
    public var takeId: Kennung?

    public var dauerMs: Int { bisMs - vonMs }

    public init(teilId: Kennung, drehId: Kennung, clip: Int, clipStartMs: Int, vonMs: Int, bisMs: Int,
                urteil: TakeUrteil?, sicher: Bool, nummer: Int, abdeckung: Int? = nil, takeId: Kennung? = nil) {
        self.teilId = teilId
        self.drehId = drehId
        self.clip = clip
        self.clipStartMs = clipStartMs
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.urteil = urteil
        self.sicher = sicher
        self.nummer = nummer
        self.abdeckung = abdeckung
        self.takeId = takeId
    }
}

/// Ergebnis je Teil nach allen Drehs: Zeichen, Takes, bester Take.
public struct TeilErgebnis: Hashable, Sendable {
    public var teilId: Kennung
    public var zeichen: TeilZeichen
    public var takes: [Take]
    /// Nur bei ✓ gesetzt.
    public var besterTake: Take?
    /// Das Zeichen wurde von Hand gesetzt.
    public var vonHand: Bool
    /// Der beste Take wurde von Hand gewählt (`bester_take`), nicht von selbst (DA05).
    public var besterVonHand: Bool = false
}

/// Takes ableiten, besten Take wählen, Zeichen je Teil. Eine Stelle für alle Regeln dazu.
///
/// - Take-Nummern: Drehs nach `nummer`, darin Ereignisse nach `zeit_ms` (gleiche Zeit: Reihenfolge der Datei).
/// - Entscheidungen (bester Take, Zeichen von Hand, neuer guter Take) gelten nach echter Zeit:
///   `dreh.start` plus `zeit_ms`; bei gleicher Zeit Dreh-Nummer, dann Datei-Reihenfolge.
/// - Was später kommt, gilt. Ein Zeichen von Hand (✕, ?) bleibt, bis ein neuer brauchbarer Take des Teils kommt
///   (Urteil gut, mindestens 1 s); abgebrochene, „Nochmal“- und unsichere Takes ändern es nicht.
/// - Ein neuer brauchbarer Take wird der beste. Im selben Dreh gewinnt bei Abdeckung die höhere,
///   bei gleicher (oder fehlender) der spätere.
/// - Es zählen nur Ereignisse des Regie-Geräts (`regieGeraet`), für Takes wie für Clips und Zuordnen (FP2 M8).
public enum TakeAbleitung {
    /// So lange nach einem Weiter wirkt Rückgängig (einschließlich).
    public static let rueckgaengigFristMs = 5000
    /// Kürzere Takes werden nie von selbst Bester Take (z. B. nach einem Doppeltipp auf Weiter).
    public static let kuerzesterBesterMs = 1000

    /// Alle Takes der Drehs, in der Reihenfolge ihres Entstehens. Dieselben Ereignisse ergeben immer dieselben Takes.
    public static func takes(_ drehs: [DrehMitEreignissen]) -> [Take] {
        auswerten(drehs).takes
    }

    /// Takes eines einzelnen Drehs (Nummern zählen nur in diesem Dreh).
    public static func takes(_ dreh: DrehMitEreignissen) -> [Take] {
        takes([dreh])
    }

    /// Ergebnis je Teil. `teilIds` bestimmt Auswahl und Reihenfolge; ohne Angabe alle Teile mit Takes oder Zeichen.
    public static func teile(_ drehs: [DrehMitEreignissen], teilIds: [Kennung]? = nil) -> [TeilErgebnis] {
        let a = auswerten(drehs)
        let ids = teilIds ?? a.reihenfolge
        return ids.map { a.ergebnis($0) }
    }

    /// Teile mit einem brauchbaren Take (Zeichen ✓): die Eingabe für `Stand.von`.
    public static func teileMitBrauchbaremTake(_ drehs: [DrehMitEreignissen]) -> Set<Kennung> {
        Set(teile(drehs).filter { $0.zeichen == .gut }.map { $0.teilId })
    }

    /// Kann der Take von selbst Bester Take werden? Urteil gut und mindestens `kuerzesterBesterMs` lang.
    public static func brauchbar(_ take: Take) -> Bool {
        take.urteil == .gut && take.dauerMs >= kuerzesterBesterMs
    }

    /// Wird der Take nie von selbst gewählt, auch nicht beim Zusammensetzen (Konzept DA 2.5 Punkt 2)? Urteil „Nochmal“; im dynamischen
    /// Dreh heißt das: Bewertung „schlecht“ vom Nutzer oder als Empfehlung ohne Widerspruch (`bewertungen`). Verworfene Takes gibt es
    /// hier gar nicht (sie belegen nichts). Von Hand gewählt werden darf er trotzdem.
    public static func nieVonSelbst(_ take: Take) -> Bool {
        take.urteil == .nochmal
    }

    /// Die Bewertung, die je Take eines Drehs gilt: deine Bewertung, sonst die Empfehlung einer KI, sonst die der Regel der App
    /// (Konzept DA 4.11, Auftrag DA19; eine Stelle: `TakeBewertungen.lagen`). Takes ohne Bewertung fehlen.
    public static func bewertungen(_ d: DrehMitEreignissen, modus: DrehTextModus = .ablesen) -> [Kennung: AufnahmeBewertung] {
        TakeBewertungen.lagen(d, modus: modus).compactMapValues { $0.wirksam }
    }

    /// Wie `bewertungen`, aber mit dem, was die Oberfläche zeigt: ◆ deine Bewertung oder ◇ die Empfehlung mit ihrer Quelle (DA09).
    /// Der Wert kommt aus `TakeBewertungen.lagen` (Vorrang deine Bewertung > Claude > Regel der App, DA19), hier nur in der Form
    /// für Bibliothek und Vorschau.
    public static func bewertungsLage(_ d: DrehMitEreignissen, modus: DrehTextModus = .ablesen) -> [Kennung: TakeBewertung] {
        var ergebnis: [Kennung: TakeBewertung] = [:]
        for (id, lage) in TakeBewertungen.lagen(d, modus: modus) {
            if let n = lage.nutzer {
                ergebnis[id] = TakeBewertung(wert: n, vomNutzer: true)
            } else if let em = lage.empfehlung {
                ergebnis[id] = TakeBewertung(wert: em.wert, vomNutzer: false, quelle: em.quelle)
            }
        }
        return ergebnis
    }

    // MARK: - intern

    enum Schritt {
        case take(Take)
        case besterTake(teilId: Kennung, drehId: Kennung, vonMs: Int)
        /// `bester_take` in der Form des dynamischen Drehs: der Take mit dieser festen Kennung (Grenzen dürfen sich geändert haben).
        case besterTakeKennung(teilId: Kennung, takeId: Kennung)
        case zeichen(teilId: Kennung, TeilZeichen)
    }

    /// Ein Schritt mit seiner Zeit in ms ab Start des Drehs (Take: sein Ende; Zuordnung: die Bestätigung).
    struct ZeitSchritt {
        var zeitMs: Int
        var schritt: Schritt
    }

    struct DrehAuswertung {
        var schritte: [ZeitSchritt] = []
        var aufgenommenMs = 0
    }

    struct TeilVerlauf {
        /// Alle Takes nach Nummer.
        var takes: [Take] = []
        /// Bester Take von selbst (der letzte brauchbare, nach echter Zeit).
        var auto: Take?
        var handBest: Take?
        var handZeichen: TeilZeichen?
        /// Der letzte Take, als ✓ von Hand gesetzt wurde.
        var handGutTake: Take?
        /// Der letzte Take nach echter Zeit.
        var letzter: Take?
    }

    struct Gesamt {
        var takes: [Take] = []
        var verlauf: [Kennung: TeilVerlauf] = [:]
        var reihenfolge: [Kennung] = []
        var aufgenommenMs = 0

        func ergebnis(_ teilId: Kennung) -> TeilErgebnis {
            let v = verlauf[teilId] ?? TeilVerlauf()
            let auto = v.handBest ?? v.auto
            var zeichen: TeilZeichen
            var vonHand = false
            if let hand = v.handZeichen, !(hand == .gut && v.takes.isEmpty) {
                zeichen = hand
                vonHand = true
            } else if auto != nil {
                zeichen = .gut
            } else {
                zeichen = v.takes.isEmpty ? .nachdrehen : .pruefen
            }
            let bester = zeichen == .gut ? (auto ?? v.handGutTake ?? v.takes.last) : nil
            return TeilErgebnis(teilId: teilId, zeichen: zeichen, takes: v.takes, besterTake: bester, vonHand: vonHand,
                                besterVonHand: zeichen == .gut && v.handBest != nil)
        }
    }

    static func sortiert(_ drehs: [DrehMitEreignissen]) -> [DrehMitEreignissen] {
        drehs.enumerated()
            .sorted { ($0.element.dreh.nummer, $0.offset) < ($1.element.dreh.nummer, $1.offset) }
            .map { $0.element }
    }

    /// Löst der neue brauchbare Take den bisherigen besten ab? Anderer Dreh: immer. Im selben Dreh nur,
    /// wenn er nicht weniger Text abdeckt (gleiche oder fehlende Abdeckung: der spätere).
    static func loestAb(_ alt: Take?, durch neu: Take) -> Bool {
        guard let alt else { return true }
        guard alt.drehId == neu.drehId else { return true }
        if let a = alt.abdeckung, let n = neu.abdeckung, n < a { return false }
        return true
    }

    static func auswerten(_ drehs: [DrehMitEreignissen]) -> Gesamt {
        var g = Gesamt()
        func merke(_ teil: Kennung) {
            if g.verlauf[teil] == nil {
                g.verlauf[teil] = TeilVerlauf()
                g.reihenfolge.append(teil)
            }
        }
        // 1. Nummern und Reihenfolge nach Dreh-Nummer.
        var alle: [(echtMs: Int, rang: Int, stelle: Int, schritt: Schritt)] = []
        for (rang, d) in sortiert(drehs).enumerated() {
            let a = auswerten(d)
            g.aufgenommenMs += a.aufgenommenMs
            for (stelle, zs) in a.schritte.enumerated() {
                var schritt = zs.schritt
                switch schritt {
                case .take(var take):
                    merke(take.teilId)
                    take.nummer = g.verlauf[take.teilId]!.takes.count + 1
                    g.verlauf[take.teilId]!.takes.append(take)
                    g.takes.append(take)
                    schritt = .take(take)
                case .besterTake(let teil, _, _), .besterTakeKennung(let teil, _):
                    merke(teil)
                case .zeichen(let teil, _):
                    merke(teil)
                }
                alle.append((echtMs: d.dreh.start.millisekunden + zs.zeitMs, rang: rang, stelle: stelle, schritt: schritt))
            }
        }
        // 2. Entscheidungen nach echter Zeit.
        alle.sort { ($0.echtMs, $0.rang, $0.stelle) < ($1.echtMs, $1.rang, $1.stelle) }
        for eintrag in alle {
            switch eintrag.schritt {
            case .take(let take):
                var v = g.verlauf[take.teilId]!
                v.letzter = take
                if brauchbar(take) {
                    if loestAb(v.auto, durch: take) { v.auto = take }
                    v.handBest = nil
                    v.handZeichen = nil
                    v.handGutTake = nil
                }
                g.verlauf[take.teilId] = v
            case .besterTake(let teil, let drehId, let von):
                if let t = g.verlauf[teil]!.takes.last(where: { $0.drehId == drehId && $0.vonMs == von }) {
                    g.verlauf[teil]!.handBest = t
                    g.verlauf[teil]!.handZeichen = nil
                    g.verlauf[teil]!.handGutTake = nil
                }
            case .besterTakeKennung(let teil, let takeId):
                if let t = g.verlauf[teil]!.takes.last(where: { $0.takeId == takeId }) {
                    g.verlauf[teil]!.handBest = t
                    g.verlauf[teil]!.handZeichen = nil
                    g.verlauf[teil]!.handGutTake = nil
                }
            case .zeichen(let teil, let z):
                g.verlauf[teil]!.handZeichen = z
                g.verlauf[teil]!.handGutTake = z == .gut ? g.verlauf[teil]!.letzter : nil
            }
        }
        return g
    }

    /// Arten, die die Ableitung der Takes übergeht (Kopplung, S01).
    static let uebergangeneArten: Set<EreignisArt> = [.geraetDa, .geraetWeg, .uhrGemessen, .kameraGewaehlt]

    /// Arten, die während der Aufnahme entstehen (Knöpfe, Stimme, Aufnahme). Eine Aufnahme ohne Ende
    /// (App beendet, Absturz) endet am letzten davon, nicht an einem späteren ✕ oder einer Bestätigung.
    static let aufnahmeArten: Set<EreignisArt> = [
        .aufnahmeStart, .aufnahmeEnde, .takeStart, .takeEnde, .merken, .pause, .tonMarke, .textModus,
        .stelleImText, .neustartErkannt, .rueckgaengig, .grenze,
    ]

    /// Ereignisse eines Drehs nach Zeit, bei gleicher Zeit in Datei-Reihenfolge.
    static func nachZeit(_ ereignisse: [Ereignis]) -> [Ereignis] {
        ereignisse.enumerated()
            .sorted { ($0.element.zeitMs, $0.offset) < ($1.element.zeitMs, $1.offset) }
            .map { $0.element }
    }

    /// Die Arten, die ein Rückgängig binnen der Frist aufheben darf: Take-Wechsel und Aufnahme-Ende (beim Dreh) und die Tipps
    /// auf den Seiten Bibliothek, Vorschau und Bitte prüfen (DA14: jede Änderung 5 s rückgängig).
    static let zuruecknehmbareArten: Set<EreignisArt> = [
        .takeEnde, .takeStart, .aufnahmeEnde,
        .besterTake, .takeBewertet, .takeGrenzen, .takeVerworfen, .takeKamera, .pruefenGeloest,
    ]

    /// Ereignisse, die ein Rückgängig binnen der Frist aufhebt (`zuruecknehmbareArten`).
    static func aufgehoben(_ ereignisse: [Ereignis]) -> Set<Kennung> {
        var nachId: [Kennung: Ereignis] = [:]
        for e in ereignisse { nachId[e.id] = e }
        var ergebnis = Set<Kennung>()
        for r in ereignisse where r.art == .rueckgaengig {
            for id in r.aufgehobeneIds {
                guard let ziel = nachId[id],
                      zuruecknehmbareArten.contains(ziel.art),
                      r.zeitMs >= ziel.zeitMs, r.zeitMs - ziel.zeitMs <= rueckgaengigFristMs
                else { continue }
                ergebnis.insert(id)
            }
        }
        return ergebnis
    }

    /// Die Ereignisse, die zählen: nur vom Regie-Gerät, ohne Kopplung, nach Zeit, ohne die aufgehobenen.
    /// Eine Stelle für alle Nutzer (Takes, Clips, Zuordnen), damit Kamera-Ereignisse nirgends mitzählen (FP2 M8).
    static func gueltig(_ ereignisse: [Ereignis]) -> [Ereignis] {
        let alle = nachZeit(regieEreignisse(ereignisse))
        let weg = aufgehoben(alle)
        return alle.filter { !weg.contains($0.id) }
    }

    /// Die Ereignisse der Regie ohne Kopplung, auch die aufgehobenen (FK3B H2). Wer den Ablauf selbst nachspielt
    /// (`DrehAblauf.wiederherstellen`), braucht auch die aufgehobenen Ereignisse, weil sein Rückgängig vom Zustand abhängt.
    /// Die Regel „was zählt“ steht nur hier; `gueltig` baut darauf auf.
    static func regieEreignisse(_ ereignisse: [Ereignis]) -> [Ereignis] {
        let regie = regieGeraet(ereignisse)
        return ereignisse.filter { !uebergangeneArten.contains($0.art) && $0.geraetId == regie }
    }

    /// Ende einer Aufnahme ohne Aufnahme-Ende: das letzte Ereignis der Aufnahme (siehe `aufnahmeArten`).
    static func letzteAufnahmeMs(_ gueltig: [Ereignis]) -> Int {
        gueltig.filter { aufnahmeArten.contains($0.art) }.map { $0.zeitMs }.max() ?? 0
    }

    /// Ein Clip: Aufnahme-Start bis Aufnahme-Ende (ms ab Start des Drehs).
    struct ClipBereich: Hashable {
        var nummer: Int
        var startMs: Int
        var endeMs: Int
        /// Die Kennung des Ereignisses `aufnahme_start` (`Clip.aufnahmeId` zeigt darauf); nil = Ersatz-Bereich ohne Ereignis.
        var startId: Kennung? = nil
    }

    /// Die Clips aus den gültigen Ereignissen (`gueltig`). Ein Clip ohne Ende endet am nächsten Aufnahme-Start
    /// oder am letzten Ereignis der Aufnahme.
    /// Auftrag AF: Nach einem Neustart beginnt die nächste Aufnahme in derselben Millisekunde, in der die letzte endete. Kommen die beiden
    /// Ereignisse vertauscht an (Abgleich), gehört das Ende zur Aufnahme davor; sonst wäre die neue 0 ms lang und nirgends zu sehen.
    static func clips(_ gueltig: [Ereignis]) -> [ClipBereich] {
        let letzte = letzteAufnahmeMs(gueltig)
        var clips: [ClipBereich] = []
        var offen: Ereignis?
        // Die Aufnahme davor hat ihr Ende noch nicht gesehen, der Start der offenen hat sie geschlossen.
        var davorOhneEnde = false
        func schliessen(bis endeMs: Int) {
            guard let o = offen else { return }
            clips.append(ClipBereich(nummer: clips.count + 1, startMs: o.zeitMs, endeMs: endeMs, startId: o.id))
        }
        for e in gueltig {
            switch e.art {
            case .aufnahmeStart:
                davorOhneEnde = offen != nil
                schliessen(bis: e.zeitMs)
                offen = e
            case .aufnahmeEnde:
                if davorOhneEnde, offen?.zeitMs == e.zeitMs {
                    davorOhneEnde = false
                    continue
                }
                schliessen(bis: e.zeitMs)
                offen = nil
            default:
                break
            }
        }
        if let o = offen { schliessen(bis: max(o.zeitMs, letzte)) }
        return clips
    }

    /// Das Gerät der Regie eines Drehs: Schreiber des ersten Kopplungs-Ereignisses (Gerät da/weg, Uhr, Kamera gewählt
    /// schreibt nur die Regie), sonst Schreiber des ersten Ereignisses. Reihenfolge der Datei, nicht der Zeit
    /// (Ereignisse der Kameras tragen Dreh-Zeit 0). Nur Ereignisse und Clips dieses Geräts zählen für Takes und Schnitt (FP2 M8).
    public static func regieGeraet(_ d: DrehMitEreignissen) -> Kennung? {
        regieGeraet(d.ereignisse)
    }

    /// Wie `regieGeraet(_:)` für eine Ereignis-Liste in Reihenfolge der Datei.
    static func regieGeraet(_ ereignisse: [Ereignis]) -> Kennung? {
        (ereignisse.first { uebergangeneArten.contains($0.art) } ?? ereignisse.first)?.geraetId
    }

    static func auswerten(_ d: DrehMitEreignissen) -> DrehAuswertung {
        // Ereignisse der Kopplung (Gerät da/weg, Uhr, Kamera gewählt) zählen nicht, auch nicht als letztes Ereignis.
        // Ereignisse anderer Geräte (Kameras) zählen nicht: Takes kommen nur aus den Knöpfen der Regie (FP2 M8).
        let ereignisse = gueltig(d.ereignisse)
        // Dynamischer Dreh: Takes kommen nur aus der Belegung (DA02), nie aus Knopf-Ereignissen.
        let knoepfeZaehlen = d.dreh.art != .inEinemDurch && d.dreh.art != .dynamisch
        let drehId = d.dreh.id
        let alleClips = clips(ereignisse)

        var a = DrehAuswertung()
        a.aufgenommenMs = alleClips.reduce(0) { $0 + ($1.endeMs - $1.startMs) }
        var clipIndex: Int?
        var offen: (teil: Kennung, vonMs: Int)?
        var zuordnung: [TakeVorschlag]?
        // Je Eintrag die Zeit, zu der er zuletzt festgelegt wurde: die Bestätigung, später eine Änderung (FK3B G4).
        var zuordnungZeiten: [Int] = []
        var zuordnungStelle: Int?

        func takeAbschliessen(bis: Int, urteil: TakeUrteil) {
            guard let o = offen else { return }
            offen = nil
            guard knoepfeZaehlen else { return }
            let clip = clipIndex.map { alleClips[$0] } ?? ClipBereich(nummer: 1, startMs: 0, endeMs: bis)
            a.schritte.append(ZeitSchritt(zeitMs: bis, schritt: .take(Take(
                teilId: o.teil, drehId: drehId, clip: clip.nummer, clipStartMs: clip.startMs,
                vonMs: o.vonMs, bisMs: bis, urteil: urteil, sicher: true, nummer: 0))))
        }

        for e in ereignisse {
            switch e.art {
            case .aufnahmeStart:
                clipIndex = (clipIndex ?? -1) + 1
            case .aufnahmeEnde:
                takeAbschliessen(bis: e.zeitMs, urteil: .abgebrochen)
            case .takeStart:
                takeAbschliessen(bis: e.zeitMs, urteil: .abgebrochen)
                if let teil = e.teilId { offen = (teil, e.zeitMs) }
            case .takeEnde:
                takeAbschliessen(bis: e.zeitMs, urteil: e.urteil ?? .abgebrochen)
            case .neustartErkannt:
                // Teil für Teil: Die Stimme hat den laufenden Teil von vorn begonnen. Der Anlauf davor zählt wie „Nochmal“.
                if let o = offen, let teil = e.teilId, teil == o.teil, let beginn = e.beginnMs,
                   beginn > o.vonMs, beginn <= e.zeitMs {
                    takeAbschliessen(bis: beginn, urteil: .nochmal)
                    offen = (teil, beginn)
                }
            case .besterTake:
                if d.dreh.art == .dynamisch, case .besterTake(let takeId, let bereichId)? = e.dynamisch {
                    a.schritte.append(ZeitSchritt(zeitMs: e.zeitMs, schritt: .besterTakeKennung(teilId: bereichId, takeId: takeId)))
                } else if let teil = e.teilId, let von = e.daten[DatenSchluessel.takeVonMs]?.ganzzahl {
                    let ziel = e.daten[DatenSchluessel.takeDrehId]?.kennung ?? drehId
                    a.schritte.append(ZeitSchritt(zeitMs: e.zeitMs, schritt: .besterTake(teilId: teil, drehId: ziel, vonMs: von)))
                }
            case .urteilGesetzt:
                if let teil = e.teilId, let z = e.zeichen {
                    a.schritte.append(ZeitSchritt(zeitMs: e.zeitMs, schritt: .zeichen(teilId: teil, z)))
                }
            case .zuordnungBestaetigt:
                zuordnung = e.zuordnung
                if zuordnungStelle == nil {
                    zuordnungStelle = a.schritte.count
                    zuordnungZeiten = Array(repeating: e.zeitMs, count: e.zuordnung.count)
                }
            case .zuordnungGeaendert:
                // Vor der Bestätigung wird nichts übernommen; danach gilt die Änderung sofort, mit der Zeit der Änderung.
                if zuordnungStelle != nil {
                    zuordnungZeiten = zeitenNachAenderung(zuordnungZeiten, alt: zuordnung, neu: e.zuordnung, zeitMs: e.zeitMs)
                    zuordnung = e.zuordnung
                }
            default:
                break
            }
        }
        // App beendet oder Absturz: Ein Take ohne Ende läuft bis zum letzten Ereignis der Aufnahme.
        if let o = offen { takeAbschliessen(bis: max(o.vonMs, letzteAufnahmeMs(ereignisse)), urteil: .abgebrochen) }

        if !knoepfeZaehlen, let liste = zuordnung, let stelle = zuordnungStelle {
            var eintraege: [(vorschlag: TakeVorschlag, zeit: Int)] = []
            for (i, v) in liste.enumerated() where !v.verworfen {
                let zeit = zuordnungZeiten.indices.contains(i) ? zuordnungZeiten[i] : 0
                eintraege.append((vorschlag: v, zeit: zeit))
            }
            let takes = eintraege
                .sorted { vorschlagVorher($0.vorschlag, $1.vorschlag) }
                .compactMap { eintrag -> ZeitSchritt? in
                    let v = eintrag.vorschlag
                    guard let b = clipBegrenzt(von: v.vonMs, bis: v.bisMs, clips: alleClips) else { return nil }
                    let c = b.clip ?? ClipBereich(nummer: 1, startMs: 0, endeMs: b.bisMs)
                    return ZeitSchritt(zeitMs: eintrag.zeit, schritt: .take(Take(
                        teilId: v.teilId, drehId: drehId, clip: c.nummer, clipStartMs: c.startMs,
                        vonMs: b.vonMs, bisMs: b.bisMs, urteil: v.sicher ? .gut : nil, sicher: v.sicher, nummer: 0,
                        abdeckung: v.abdeckung)))
                }
            a.schritte.insert(contentsOf: takes, at: stelle)
        }
        if d.dreh.art == .dynamisch { a.schritte.insert(contentsOf: dynamischeTakes(d, drehId: drehId), at: 0) }
        // Frei drehen: keine Teile, also keine Takes und keine Zeichen (Merken bleibt in den Ereignissen).
        if d.dreh.art == .frei { a.schritte = [] }
        return a
    }

    /// Die Takes eines dynamischen Drehs: die Takes der `Belegung` (ohne verworfene), nach Aufnahme und Beginn. `teilId` ist der
    /// Bereich des Takes (Abschnitt oder Szene). Urteil (Konzept DA 2.5, DA05, DA19): gesperrt (`TakeBewertungsLage.sperrt`: deine
    /// Bewertung „schlecht“, sonst eine Empfehlung „schlecht“, bei der Regel nicht wegen Abbruch) zählt wie „Nochmal“ (nie von selbst),
    /// ein Take mit `ganz` nein wie abgebrochen (nur zum Zusammensetzen), sonst wie gut.
    /// Zeit des Schritts ist das Ende des Takes (wie bei den Knöpfen).
    static func dynamischeTakes(_ d: DrehMitEreignissen, drehId: Kennung) -> [ZeitSchritt] {
        let belegung = Belegung.aus(d)
        let lagen = TakeBewertungen.lagen(d)
        var starts: [Int: Int] = [:]
        for a in belegung.aufnahmen { starts[a.nummer] = a.startMs }
        return belegung.takes.compactMap { s -> ZeitSchritt? in
            guard let t = s.take else { return nil }
            let urteil: TakeUrteil
            if lagen[t.takeId]?.sperrt == true {
                urteil = .nochmal
            } else {
                urteil = t.ganz == false ? .abgebrochen : .gut
            }
            return ZeitSchritt(zeitMs: s.bisMs, schritt: .take(Take(
                teilId: t.bereichId, drehId: drehId, clip: s.clip, clipStartMs: starts[s.clip] ?? 0,
                vonMs: s.vonMs, bisMs: s.bisMs, urteil: urteil, sicher: true, nummer: 0,
                abdeckung: t.abdeckung, takeId: t.takeId)))
        }
    }

    /// Die Reihenfolge der Vorschläge (und damit der Take-Nummern): nach Beginn, Ende, Teil. Eine Stelle für Takes und Ansicht.
    static func vorschlagVorher(_ a: TakeVorschlag, _ b: TakeVorschlag) -> Bool {
        (a.vonMs, a.bisMs, a.teilId) < (b.vonMs, b.bisMs, b.teilId)
    }

    /// Ein Take reicht nie über seinen Clip hinaus (der Clip, in dem der größte Teil liegt). `nil`: ganz in der
    /// Pause-Lücke (oder vor oder nach allen Clips), kein Bild dazu, also kein Take (FK3B G4). Ohne Clips: `clip` ist nil.
    static func clipBegrenzt(von: Int, bis: Int, clips: [ClipBereich]) -> (clip: ClipBereich?, vonMs: Int, bisMs: Int)? {
        var clip = clips.last(where: { $0.startMs <= von }) ?? clips.first
        var vonMs = von
        var bisMs = bis
        if let bester = clips.max(by: { ueberlappung($0, von, bis) < ueberlappung($1, von, bis) }),
           ueberlappung(bester, von, bis) > 0 {
            clip = bester
            vonMs = max(von, bester.startMs)
            bisMs = min(bis, bester.endeMs)
        } else if !clips.isEmpty {
            return nil
        }
        return (clip, vonMs, bisMs)
    }

    /// Die Zeiten der Einträge nach einer Änderung der Zuordnung: nur ein geänderter Eintrag bekommt die Zeit der Änderung.
    /// Ändert sich die Zahl der Einträge, gilt die Änderung für alle.
    static func zeitenNachAenderung(_ zeiten: [Int], alt: [TakeVorschlag]?, neu: [TakeVorschlag]?, zeitMs: Int) -> [Int] {
        let neuListe = neu ?? []
        guard let alt, alt.count == neuListe.count, zeiten.count == neuListe.count else {
            return Array(repeating: zeitMs, count: neuListe.count)
        }
        return neuListe.indices.map { alt[$0] == neuListe[$0] ? zeiten[$0] : zeitMs }
    }

    /// Wie viele ms von `von`–`bis` im Clip liegen (≤ 0: gar nicht).
    static func ueberlappung(_ clip: ClipBereich, _ von: Int, _ bis: Int) -> Int {
        min(bis, clip.endeMs) - max(von, clip.startMs)
    }
}
