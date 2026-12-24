import Foundation

// Belegung (Auftrag DA02, Konzept DA 2.7): „Nichts doppelt“ als eine Stelle im Kern.
// Je Aufnahme eine nach Beginn sortierte Liste von Spannen (Takes und Prüf-Stücke). Garantiert:
//   1. Keine zwei Spannen überschneiden sich.
//   2. Jede Spanne liegt in ihrer Aufnahme und ist mindestens `kuerzesteSpanneMs` lang.
//   3. Jede Änderung läuft durch `anwenden`. Auch das Lesen der Ereignisse (`aus`) ist nur eine Folge von `anwenden`.
// Alle Zeiten sind Dreh-Zeit in ms (ab Start des Drehs), wie in den Ereignissen.

/// Eine Aufnahme (Clip) des Drehs, in der Spannen liegen dürfen: Start bis Ende in Dreh-Zeit.
public struct BelegungAufnahme: Hashable, Sendable {
    /// Nummer der Aufnahme im Dreh, ab 1 (wie `TakesErkannt.clip`).
    public var nummer: Int
    public var startMs: Int
    public var endeMs: Int

    public init(nummer: Int, startMs: Int, endeMs: Int) {
        self.nummer = nummer
        self.startMs = startMs
        self.endeMs = endeMs
    }
}

/// Was eine Spanne ist: ein Take oder ein Prüf-Stück. Die Zeiten im Inhalt sind die gefundenen (`erkannt`); was gilt, steht in der Spanne.
public enum SpannenInhalt: Hashable, Sendable {
    case take(ErkannterTake)
    case pruefStueck(PruefStueck)
}

/// Eine Spanne in einer Aufnahme: Take oder Prüf-Stück mit den Grenzen, die gelten.
public struct BelegteSpanne: Hashable, Sendable {
    public var inhalt: SpannenInhalt
    /// Nummer der Aufnahme (`BelegungAufnahme.nummer`).
    public var clip: Int
    /// Was gilt (nach dem Ziehen, nach dem Kürzen auf das Freie).
    public var vonMs: Int
    public var bisMs: Int

    public init(inhalt: SpannenInhalt, clip: Int, vonMs: Int, bisMs: Int) {
        self.inhalt = inhalt
        self.clip = clip
        self.vonMs = vonMs
        self.bisMs = bisMs
    }

    /// `take_id` oder `pruef_id`.
    public var id: Kennung {
        switch inhalt {
        case .take(let t): return t.takeId
        case .pruefStueck(let p): return p.pruefId
        }
    }

    public var dauerMs: Int { bisMs - vonMs }

    public var istTake: Bool {
        if case .take = inhalt { return true }
        return false
    }

    /// Der Take, wenn die Spanne ein Take ist.
    public var take: ErkannterTake? {
        if case .take(let t) = inhalt { return t }
        return nil
    }

    /// Das Prüf-Stück, wenn die Spanne eines ist.
    public var pruefStueck: PruefStueck? {
        if case .pruefStueck(let p) = inhalt { return p }
        return nil
    }

    /// Was die App gefunden hat (bleibt stehen, auch wenn gezogen wurde).
    public var erkanntVonMs: Int {
        switch inhalt {
        case .take(let t): return t.vonMs
        case .pruefStueck(let p): return p.vonMs
        }
    }

    public var erkanntBisMs: Int {
        switch inhalt {
        case .take(let t): return t.bisMs
        case .pruefStueck(let p): return p.bisMs
        }
    }
}

/// Eine Änderung der Belegung. Jede Änderung läuft durch `Belegung.anwenden`.
public enum BelegungsAenderung: Hashable, Sendable {
    /// Takes und Prüf-Stücke einer Aufnahme einfügen (`takes_erkannt`).
    case einfuegen(TakesErkannt)
    /// Grenzen eines Takes ziehen (`take_grenzen`).
    case ziehen(takeId: Kennung, vonMs: Int, bisMs: Int)
    /// Einen Take verwerfen (`take_verworfen` ja). Er belegt danach nichts.
    case verwerfen(takeId: Kennung)
    /// Einen verworfenen Take zurückholen (`take_verworfen` nein), gekürzt auf das Freie.
    case zurueckholen(takeId: Kennung)
    /// Ein Prüf-Stück lösen (`pruefen_geloest`): wird ein Take (Herkunft Hand) oder ist weg.
    case pruefLoesen(pruefId: Kennung, loesung: PruefLoesung)
}

/// Warum eine Änderung (oder ein Teil davon) nicht ging.
public enum BelegungsGrund: String, Hashable, Sendable, CaseIterable {
    /// Die Aufnahme gibt es im Dreh nicht.
    case aufnahmeUnbekannt = "aufnahme_unbekannt"
    /// Die Kennung ist in dieser Belegung schon vergeben (Kennungen sind fest).
    case kennungVergeben = "kennung_vergeben"
    /// Take oder Prüf-Stück gibt es nicht (oder nicht mehr in diesem Zustand).
    case unbekannt
    /// Es bliebe weniger als `Belegung.kuerzesteSpanneMs` (in der Aufnahme, im Freien, bis zum Nachbar-Take).
    case zuKurz = "zu_kurz"
    /// Ein verworfener Take lässt sich nicht ziehen.
    case verworfen
}

/// Was eine Änderung bewirkt hat.
public struct BelegungsBericht: Hashable, Sendable {
    /// Spannen, die neu liegen oder deren Grenzen sich geändert haben (auch Takes aus Prüf-Stücken).
    public var geaendert: [Kennung] = []
    /// Spannen, die nicht ganz wie verlangt liegen (am Nachbarn, am Rand oder auf das Freie gekürzt). Meist auch in `geaendert`;
    /// nur ein gezogener Take, dessen Griff schon am Nachbarn oder Rand stand und darum unverändert blieb, steht allein hier.
    public var gekuerzt: [Kennung] = []
    /// Was nicht ging, mit Grund (Reihenfolge wie verlangt).
    public var abgewiesen: [BelegungsAbweisung] = []
    /// Prüf-Stücke, die beim Ziehen ganz verschwanden.
    public var entfallen: [Kennung] = []

    public init() {}

    /// Nichts hat sich geändert.
    public var unveraendert: Bool { geaendert.isEmpty && entfallen.isEmpty }
}

/// Eine abgewiesene Spanne oder Änderung.
public struct BelegungsAbweisung: Hashable, Sendable {
    public var id: Kennung
    public var grund: BelegungsGrund

    public init(id: Kennung, grund: BelegungsGrund) {
        self.id = id
        self.grund = grund
    }
}

/// Die Belegung eines Drehs: je Aufnahme die Takes und Prüf-Stücke, die gelten. Wird aus den Ereignissen abgeleitet (`aus`), nie gespeichert.
public struct Belegung: Hashable, Sendable {
    /// Kürzeste Spanne: eine Sekunde (dieselbe Grenze wie ein Take von Hand, VK8).
    public static let kuerzesteSpanneMs = ZuordnungsAnsicht.kuerzesterTakeMs

    /// Die Aufnahmen des Drehs, nach Nummer.
    public private(set) var aufnahmen: [BelegungAufnahme]
    /// Je Aufnahme-Nummer die belegten Spannen, nach Beginn.
    private var belegt: [Int: [BelegteSpanne]] = [:]
    /// Verworfene Takes mit ihren letzten Grenzen, in der Reihenfolge des Verwerfens. Sie belegen nichts.
    public private(set) var verworfen: [BelegteSpanne] = []
    /// Prüf-Stücke, die „weg“ sind (Merkzeichen, kein Löschen). Sie belegen nichts.
    public private(set) var weg: [BelegteSpanne] = []
    /// Gelöste Prüf-Stücke („gehört zu …“): Prüf-Stück → neuer Take.
    public private(set) var geloest: [Kennung: Kennung] = [:]
    /// Prüf-Stücke, die beim Ziehen eines Takes ganz verschwanden.
    public private(set) var entfallen: [BelegteSpanne] = []
    /// Alle Kennungen, die je angenommen wurden (auch verworfene, weggelegte, gelöste, entfallene).
    private var bekannt: Set<Kennung> = []

    public init(aufnahmen: [BelegungAufnahme]) {
        self.aufnahmen = aufnahmen.sorted { $0.nummer < $1.nummer }
    }

    // MARK: - Lesen

    /// Die Spannen einer Aufnahme, nach Beginn.
    public func spannen(clip: Int) -> [BelegteSpanne] {
        belegt[clip] ?? []
    }

    /// Alle belegten Spannen, nach Aufnahme und Beginn.
    public var alleSpannen: [BelegteSpanne] {
        aufnahmen.flatMap { spannen(clip: $0.nummer) }
    }

    /// Die Takes, die gelten (ohne verworfene), nach Aufnahme und Beginn.
    public var takes: [BelegteSpanne] {
        alleSpannen.filter { $0.istTake }
    }

    /// Die offenen Prüf-Stücke, nach Aufnahme und Beginn.
    public var pruefStuecke: [BelegteSpanne] {
        alleSpannen.filter { !$0.istTake }
    }

    /// Eine belegte Spanne nach Kennung (Take oder Prüf-Stück); nil, wenn sie nichts belegt.
    public func spanne(_ id: Kennung) -> BelegteSpanne? {
        stelle(id).map { belegt[$0.clip]![$0.index] }
    }

    /// Wie weit die Griffe eines Takes reichen: vom Ende des Take davor (oder Beginn der Aufnahme) bis zum Beginn des Take danach
    /// (oder Ende der Aufnahme). Prüf-Stücke und Stille halten den Griff nicht auf. nil, wenn der Take nichts belegt.
    public func ziehGrenzen(takeId: Kennung) -> (vonMs: Int, bisMs: Int)? {
        guard let s = stelle(takeId), let aufnahme = aufnahme(s.clip) else { return nil }
        let liste = belegt[s.clip]!
        guard liste[s.index].istTake else { return nil }
        let davor = liste[..<s.index].last(where: { $0.istTake })
        let danach = liste[(s.index + 1)...].first(where: { $0.istTake })
        return (vonMs: max(aufnahme.startMs, davor?.bisMs ?? aufnahme.startMs),
                bisMs: min(aufnahme.endeMs, danach?.vonMs ?? aufnahme.endeMs))
    }

    /// Verstöße gegen die drei Zusagen; leer = alles stimmt. Der Zufalls-Test prüft das nach jedem Schritt.
    public func maengel() -> [String] {
        var liste: [String] = []
        for (clip, spannen) in belegt.sorted(by: { $0.key < $1.key }) {
            guard let aufnahme = aufnahme(clip) else {
                if !spannen.isEmpty { liste.append("Aufnahme \(clip) gibt es nicht, aber sie hat Spannen.") }
                continue
            }
            var vorher: BelegteSpanne?
            for s in spannen {
                if s.clip != clip { liste.append("\(s.id.text): steht bei Aufnahme \(clip), gehört zu \(s.clip).") }
                if s.dauerMs < Self.kuerzesteSpanneMs { liste.append("\(s.id.text): kürzer als eine Sekunde (\(s.dauerMs) ms).") }
                if s.vonMs < aufnahme.startMs || s.bisMs > aufnahme.endeMs {
                    liste.append("\(s.id.text): liegt nicht ganz in Aufnahme \(clip).")
                }
                if let v = vorher, s.vonMs < v.bisMs { liste.append("\(v.id.text) und \(s.id.text) überschneiden sich.") }
                vorher = s
            }
        }
        let ids = belegt.values.flatMap { $0.map(\.id) }
        if Set(ids).count != ids.count { liste.append("Eine Kennung belegt zweimal.") }
        return liste
    }

    // MARK: - Ändern (der einzige Weg)

    /// Wendet eine Änderung an. Was nicht passt, wird gekürzt; was dann kürzer als eine Sekunde wäre, wird abgewiesen.
    @discardableResult
    public mutating func anwenden(_ aenderung: BelegungsAenderung) -> BelegungsBericht {
        var bericht = BelegungsBericht()
        switch aenderung {
        case .einfuegen(let inhalt):
            einfuegen(inhalt, &bericht)
        case .ziehen(let takeId, let vonMs, let bisMs):
            ziehen(takeId, vonMs, bisMs, &bericht)
        case .verwerfen(let takeId):
            verwerfen(takeId, &bericht)
        case .zurueckholen(let takeId):
            zurueckholen(takeId, &bericht)
        case .pruefLoesen(let pruefId, let loesung):
            loesen(pruefId, loesung, &bericht)
        }
        return bericht
    }

    // MARK: - Aus Ereignissen

    /// Die Änderung, die ein Ereignis bedeutet; nil, wenn das Ereignis die Belegung nicht berührt.
    public static func aenderung(_ e: Ereignis) -> BelegungsAenderung? {
        switch e.dynamisch {
        case .takesErkannt(let inhalt)?:
            return .einfuegen(inhalt)
        case .takeGrenzen(let takeId, let vonMs, let bisMs)?:
            return .ziehen(takeId: takeId, vonMs: vonMs, bisMs: bisMs)
        case .takeVerworfen(let takeId, let ja)?:
            return ja ? .verwerfen(takeId: takeId) : .zurueckholen(takeId: takeId)
        case .pruefenGeloest(let pruefId, let loesung)?:
            return .pruefLoesen(pruefId: pruefId, loesung: loesung)
        default:
            return nil
        }
    }

    /// Die Belegung eines Drehs aus seinen Ereignissen: die Aufnahmen und die gültigen Ereignisse (nur Regie, nach Zeit, ohne
    /// aufgehobene) aus `TakeAbleitung`, dann jedes Ereignis durch `anwenden`. Überschneidungen aus zusammengeführten Daten werden
    /// dabei abgeschnitten: Was schon liegt, behält seine Grenzen.
    public static func aus(_ d: DrehMitEreignissen) -> Belegung {
        let gueltig = TakeAbleitung.gueltig(d.ereignisse)
        var b = Belegung(aufnahmen: TakeAbleitung.clips(gueltig).map {
            BelegungAufnahme(nummer: $0.nummer, startMs: $0.startMs, endeMs: $0.endeMs)
        })
        for e in gueltig {
            if let a = aenderung(e) { b.anwenden(a) }
        }
        return b
    }

    // MARK: - intern

    private func aufnahme(_ nummer: Int) -> BelegungAufnahme? {
        aufnahmen.first { $0.nummer == nummer }
    }

    private func stelle(_ id: Kennung) -> (clip: Int, index: Int)? {
        for (clip, liste) in belegt {
            if let i = liste.firstIndex(where: { $0.id == id }) { return (clip, i) }
        }
        return nil
    }

    /// Das größte freie Stück von `von`–`bis` in der Aufnahme (bei gleicher Länge das frühere). `ohne`: diese Spanne zählt nicht als belegt.
    private func freiesStueck(clip: Int, von: Int, bis: Int, ohne: Kennung? = nil) -> (von: Int, bis: Int)? {
        guard let a = aufnahme(clip) else { return nil }
        var start = max(von, a.startMs)
        let ende = min(bis, a.endeMs)
        guard start < ende else { return nil }
        var bestes: (von: Int, bis: Int)?
        func merke(_ v: Int, _ b: Int) {
            guard b > v else { return }
            if let x = bestes, x.bis - x.von >= b - v { return }
            bestes = (v, b)
        }
        for s in spannen(clip: clip) where s.id != ohne {
            if s.bisMs <= start { continue }
            if s.vonMs >= ende { break }
            merke(start, s.vonMs)
            start = max(start, s.bisMs)
        }
        merke(start, ende)
        return bestes
    }

    /// Legt eine Spanne ab und hält die Liste nach Beginn sortiert.
    private mutating func ablegen(_ s: BelegteSpanne) {
        var liste = belegt[s.clip] ?? []
        let i = liste.firstIndex(where: { $0.vonMs > s.vonMs }) ?? liste.count
        liste.insert(s, at: i)
        belegt[s.clip] = liste
        bekannt.insert(s.id)
    }

    /// Reihenfolge innerhalb einer Aufnahme: nach Beginn, dann Ende, Takes vor Prüf-Stücken, dann Kennung.
    /// So behält bei einer Überschneidung die frühere Spanne ihr Ende.
    private static func vorher(_ a: BelegteSpanne, _ b: BelegteSpanne) -> Bool {
        let ra = a.istTake ? 0 : 1
        let rb = b.istTake ? 0 : 1
        if a.vonMs != b.vonMs { return a.vonMs < b.vonMs }
        if a.bisMs != b.bisMs { return a.bisMs < b.bisMs }
        if ra != rb { return ra < rb }
        return a.id < b.id
    }

    private mutating func einfuegen(_ inhalt: TakesErkannt, _ bericht: inout BelegungsBericht) {
        var neu = inhalt.takes.map { BelegteSpanne(inhalt: .take($0), clip: inhalt.clip, vonMs: $0.vonMs, bisMs: $0.bisMs) }
        neu += inhalt.pruefen.map { BelegteSpanne(inhalt: .pruefStueck($0), clip: inhalt.clip, vonMs: $0.vonMs, bisMs: $0.bisMs) }
        neu.sort(by: Self.vorher)
        guard aufnahme(inhalt.clip) != nil else {
            bericht.abgewiesen = neu.map { BelegungsAbweisung(id: $0.id, grund: .aufnahmeUnbekannt) }
            return
        }
        for var s in neu {
            if bekannt.contains(s.id) {
                if let t = s.take, bereichWechseln(t, clip: s.clip) {
                    bericht.geaendert.append(s.id)
                } else {
                    bericht.abgewiesen.append(BelegungsAbweisung(id: s.id, grund: .kennungVergeben))
                }
                continue
            }
            guard let frei = freiesStueck(clip: s.clip, von: s.vonMs, bis: s.bisMs),
                  frei.bis - frei.von >= Self.kuerzesteSpanneMs
            else {
                bericht.abgewiesen.append(BelegungsAbweisung(id: s.id, grund: .zuKurz))
                continue
            }
            if frei.von != s.vonMs || frei.bis != s.bisMs { bericht.gekuerzt.append(s.id) }
            s.vonMs = frei.von
            s.bisMs = frei.bis
            ablegen(s)
            bericht.geaendert.append(s.id)
        }
    }

    /// Auftrag OP (Losfilmen): Ein schon bekannter Take derselben Aufnahme kommt mit einem anderen Bereich noch einmal: Er zieht in
    /// diesen Bereich um (alte Drehs ohne Plan bekommen so je Aufnahme ein eigenes Stück). Kennung, Grenzen und alles, was an der
    /// Kennung hängt (Wörter, Bewertung, Kamera), bleiben. Gleicher Bereich, andere Aufnahme oder ein Prüf-Stück: false (wie vorher
    /// „Kennung vergeben“).
    private mutating func bereichWechseln(_ t: ErkannterTake, clip: Int) -> Bool {
        if let s = stelle(t.takeId), s.clip == clip, var alt = belegt[clip]![s.index].take, alt.bereichId != t.bereichId {
            alt.bereichId = t.bereichId
            belegt[clip]![s.index].inhalt = .take(alt)
            return true
        }
        if let i = verworfen.firstIndex(where: { $0.id == t.takeId && $0.clip == clip }), var alt = verworfen[i].take,
           alt.bereichId != t.bereichId {
            alt.bereichId = t.bereichId
            verworfen[i].inhalt = .take(alt)
            return true
        }
        return false
    }

    private mutating func ziehen(_ takeId: Kennung, _ von: Int, _ bis: Int, _ bericht: inout BelegungsBericht) {
        guard let griffe = ziehGrenzen(takeId: takeId), let s = stelle(takeId) else {
            let grund: BelegungsGrund = verworfen.contains(where: { $0.id == takeId }) ? .verworfen : .unbekannt
            bericht.abgewiesen.append(BelegungsAbweisung(id: takeId, grund: grund))
            return
        }
        // Der Griff stoppt am Nachbar-Take und am Rand der Aufnahme.
        let neuVon = min(max(von, griffe.vonMs), griffe.bisMs)
        let neuBis = min(max(bis, griffe.vonMs), griffe.bisMs)
        guard neuBis - neuVon >= Self.kuerzesteSpanneMs else {
            bericht.abgewiesen.append(BelegungsAbweisung(id: takeId, grund: .zuKurz))
            return
        }
        var take = belegt[s.clip]!.remove(at: s.index)
        if take.vonMs == neuVon && take.bisMs == neuBis {
            ablegen(take)
            if neuVon != von || neuBis != bis { bericht.gekuerzt.append(takeId) }
            return
        }
        // Prüf-Stücke, über die gezogen wird, werden kürzer oder verschwinden (Entscheidung des Nutzers).
        var liste = belegt[s.clip] ?? []
        var i = 0
        while i < liste.count {
            let p = liste[i]
            guard !p.istTake, p.vonMs < neuBis, p.bisMs > neuVon else {
                i += 1
                continue
            }
            let links = (von: p.vonMs, bis: min(p.bisMs, neuVon))
            let rechts = (von: max(p.vonMs, neuBis), bis: p.bisMs)
            // Liegt der Take mitten im Prüf-Stück, bleibt das längere Stück (bei gleicher Länge das frühere).
            let rest = (links.bis - links.von) >= (rechts.bis - rechts.von) ? links : rechts
            if rest.bis - rest.von >= Self.kuerzesteSpanneMs {
                liste[i].vonMs = rest.von
                liste[i].bisMs = rest.bis
                bericht.geaendert.append(p.id)
                i += 1
            } else {
                entfallen.append(liste.remove(at: i))
                bericht.entfallen.append(p.id)
            }
        }
        liste.sort(by: Self.vorher)
        belegt[s.clip] = liste
        take.vonMs = neuVon
        take.bisMs = neuBis
        ablegen(take)
        bericht.geaendert.append(takeId)
        if neuVon != von || neuBis != bis { bericht.gekuerzt.append(takeId) }
    }

    private mutating func verwerfen(_ takeId: Kennung, _ bericht: inout BelegungsBericht) {
        if verworfen.contains(where: { $0.id == takeId }) { return }
        guard let s = stelle(takeId), belegt[s.clip]![s.index].istTake else {
            bericht.abgewiesen.append(BelegungsAbweisung(id: takeId, grund: .unbekannt))
            return
        }
        verworfen.append(belegt[s.clip]!.remove(at: s.index))
        bericht.geaendert.append(takeId)
    }

    private mutating func zurueckholen(_ takeId: Kennung, _ bericht: inout BelegungsBericht) {
        guard let i = verworfen.firstIndex(where: { $0.id == takeId }) else {
            if let s = stelle(takeId), belegt[s.clip]![s.index].istTake { return }  // liegt schon
            bericht.abgewiesen.append(BelegungsAbweisung(id: takeId, grund: .unbekannt))
            return
        }
        var take = verworfen[i]
        // Ist der Platz inzwischen belegt, wird er auf das Freie gekürzt; bleibt weniger als eine Sekunde, geht Zurückholen nicht.
        guard let frei = freiesStueck(clip: take.clip, von: take.vonMs, bis: take.bisMs),
              frei.bis - frei.von >= Self.kuerzesteSpanneMs
        else {
            bericht.abgewiesen.append(BelegungsAbweisung(id: takeId, grund: .zuKurz))
            return
        }
        verworfen.remove(at: i)
        if frei.von != take.vonMs || frei.bis != take.bisMs { bericht.gekuerzt.append(takeId) }
        take.vonMs = frei.von
        take.bisMs = frei.bis
        ablegen(take)
        bericht.geaendert.append(takeId)
    }

    private mutating func loesen(_ pruefId: Kennung, _ loesung: PruefLoesung, _ bericht: inout BelegungsBericht) {
        guard let s = stelle(pruefId), let stueck = belegt[s.clip]![s.index].pruefStueck else {
            bericht.abgewiesen.append(BelegungsAbweisung(id: pruefId, grund: .unbekannt))
            return
        }
        switch loesung {
        case .weg:
            weg.append(belegt[s.clip]!.remove(at: s.index))
            bericht.geaendert.append(pruefId)
        case .gehoertZu(let bereichId, let takeId):
            guard !bekannt.contains(takeId) else {
                bericht.abgewiesen.append(BelegungsAbweisung(id: takeId, grund: .kennungVergeben))
                return
            }
            // Der Take übernimmt genau den Platz des Prüf-Stücks; was die App gefunden hatte, bleibt als „erkannt“ stehen.
            let alt = belegt[s.clip]![s.index]
            let take = ErkannterTake(takeId: takeId, bereichId: bereichId, vonMs: stueck.vonMs, bisMs: stueck.bisMs,
                                     saetze: [], herkunft: .hand)
            belegt[s.clip]![s.index] = BelegteSpanne(inhalt: .take(take), clip: alt.clip, vonMs: alt.vonMs, bisMs: alt.bisMs)
            bekannt.insert(takeId)
            geloest[pruefId] = takeId
            bericht.geaendert.append(takeId)
        }
    }
}
