import Foundation

// Auftrag DA09, Konzept DA 4.7: die Liste „Bitte prüfen“. Sie zeigt, was zum gewählten Knoten gehört (am Video, ohne Wahl: alles).
// Oben „Unklar“ (die App fragt: zu welcher Stelle?), darunter „Sonst gesagt“, eingeklappt, mit `[ Alle weg ]`.
// Jede Zeile trägt Zeit, gehörte Wörter, den Grund und die Knöpfe; das Ereignis für einen Tipp bauen `pruefZuordnen`, `pruefWeg`
// und `alleWeg` (TakeLage). Die Oberfläche rechnet nichts.

extension PruefGrund {
    /// Der Grund in einem kurzen Wort (Konzept DA 4.7).
    public var wort: String {
        switch self {
        case .zweiStellen: return "passt zu zwei Stellen"
        case .zuWenigErkannt: return "zu wenig erkannt"
        case .bereichOhneText: return "Bereich ohne Text"
        case .nichtImText: return "nicht im Text"
        case .sehrKurz: return "sehr kurz"
        case .grenzeFehlt: return "Grenze fehlt"
        }
    }
}

/// Ein Knopf mit einem Bereich: „gehört hierher“.
public struct PruefKnopf: Hashable, Sendable, Identifiable {
    public var bereichId: Kennung
    /// „1.1 b“ oder mit eingegebenem Namen „1.3 Flasche zeigen“.
    public var text: String

    public var id: Kennung { bereichId }
}

/// Die zwei Griffe der Zeile „Grenze fehlt“ (Konzept DA 2.4): Sie liegen auf dem alten, ungeteilten Take; der Nutzer zieht sie
/// an Anfang und Ende der Stelle, die der nachgedrehte Abschnitt ersetzt.
public struct PruefGriffe: Hashable, Sendable {
    /// Der alte Take, auf dem die Griffe liegen.
    public var takeId: Kennung?
    /// Der Rahmen: so weit dürfen sie gezogen werden (die Grenzen des alten Takes).
    public var rahmenVonMs: Int
    public var rahmenBisMs: Int
    /// Wo die Griffe anfangs stehen.
    public var vonMs: Int
    public var bisMs: Int

    public static let kuerzesteMs = Belegung.kuerzesteSpanneMs

    /// Der linke Griff bei `ms`: im Rahmen, mindestens eine Sekunde vor dem rechten.
    public func linkerGriff(_ ms: Int, rechts: Int) -> Int {
        max(rahmenVonMs, min(ms, rechts - Self.kuerzesteMs))
    }

    /// Der rechte Griff bei `ms`: im Rahmen, mindestens eine Sekunde nach dem linken.
    public func rechterGriff(_ ms: Int, links: Int) -> Int {
        min(rahmenBisMs, max(ms, links + Self.kuerzesteMs))
    }
}

/// Eine Zeile der Liste: ein Stück mit Stimme, das die App nicht sicher zuordnen kann.
public struct PruefZeile: Hashable, Sendable, Identifiable {
    public var pruefId: Kennung
    public var drehId: Kennung
    /// „Dreh 2“; nil, wenn das Video nur einen Dreh hat.
    public var drehText: String?
    /// Nummer der Aufnahme im Dreh.
    public var clip: Int
    public var vonMs: Int
    public var bisMs: Int
    /// „0:52–0:57“ (Dreh-Zeit).
    public var zeitText: String
    /// Die gehörten Wörter des Stücks, nach Zeit.
    public var woerter: [GehoertesWort]
    /// „„dafür brauchst du nur““ (höchstens `PruefListe.woerterHoechstens` Wörter, dann „ …“) oder „ohne Text“.
    public var gehoertText: String
    public var grund: PruefGrund
    public var grundText: String
    /// Die Bereiche des Vorschlags als Knöpfe „gehört hierher“.
    public var knoepfe: [PruefKnopf]
    /// Nur bei „Grenze fehlt“: der alte Take mit zwei Griffen.
    public var griffe: PruefGriffe?

    public var id: Kennung { pruefId }
}

/// Die Liste „Bitte prüfen“ für einen Knoten (oder das Video).
public struct PruefListe: Hashable, Sendable {
    /// nil = am Video, nichts gewählt.
    public var knotenId: Kennung?
    /// „Bitte prüfen · Kapitel 1“; am Video „Bitte prüfen“.
    public var titel: String
    /// Die Zahl neben dem Titel: nur „Unklar“.
    public var anzahl: Int
    /// Unklar: die App fragt, zu welcher Stelle ein Stück gehört.
    public var zeilen: [PruefZeile]
    /// „Sonst gesagt“: nur zum Nachsehen, eingeklappt.
    public var sonstGesagt: [PruefZeile]
    /// „Sonst gesagt (4)“; nil, wenn es nichts zu sehen gibt.
    public var sonstGesagtText: String?
    /// Die Liste „Sonst gesagt“ ist eingeklappt, bis der Nutzer sie öffnet (immer wahr beim Öffnen der Liste).
    public var sonstGesagtEingeklappt: Bool
    /// `[ Alle weg ]` steht in der aufgeklappten Liste, wenn es etwas wegzuräumen gibt.
    public var alleWegSichtbar: Bool { !sonstGesagt.isEmpty }

    /// Wie viele Wörter eine Zeile höchstens nennt.
    public static let woerterHoechstens = 8
}

extension TakeLage {
    /// Ein offenes Prüf-Stück mit seiner Spanne und dem Dreh.
    struct PruefEintrag {
        var dreh: DrehMitEreignissen
        var spanne: BelegteSpanne
        var stueck: PruefStueck
    }

    /// Alle offenen Prüf-Stücke, nach Dreh, Aufnahme und Beginn.
    func offenePruefStuecke() -> [PruefEintrag] {
        var liste: [PruefEintrag] = []
        for d in TakeAbleitung.sortiert(drehs) {
            guard let b = belegungen[d.dreh.id] else { continue }
            for s in b.pruefStuecke {
                if let p = s.pruefStueck { liste.append(PruefEintrag(dreh: d, spanne: s, stueck: p)) }
            }
        }
        return liste
    }

    /// Der Knoten selbst, alle seine Nachfahren und kleinsten Bereiche.
    func knotenMenge(_ k: TakeKnoten) -> Set<Kennung> {
        var menge: Set<Kennung> = [k.id]
        menge.formUnion(k.bereiche)
        for andere in knoten where andere.vorfahren.contains(k.id) { menge.insert(andere.id) }
        return menge
    }

    /// Gehört das Prüf-Stück zum Knoten? „Unklar“: wenn sein Vorschlag den Knoten, einen Bereich darin oder einen größeren darüber nennt
    /// (dieselbe Regel wie beim Stand: `GeltendeTakes.nenntBereich`). „Sonst gesagt“ hat keinen Vorschlag: es zählt, wenn in
    /// derselben Aufnahme der Knoten oder etwas darin einen Take hat. Ohne Knoten (am Video) zählt alles.
    func gehoertZu(_ e: PruefEintrag, knoten k: TakeKnoten?) -> Bool {
        guard let k else { return true }
        switch e.stueck.grund.gruppe {
        case .unklar:
            return k.bereiche.contains { b in
                GeltendeTakes.nenntBereich(e.stueck, bereich: b, vorfahren: knoten(b)?.vorfahren ?? [])
            }
        case .sonstGesagt:
            let menge = knotenMenge(k)
            let nachbarn = belegungen[e.dreh.dreh.id]?.spannen(clip: e.spanne.clip) ?? []
            return nachbarn.contains { s in
                guard let t = s.take else { return false }
                return menge.contains(t.bereichId)
            }
        }
    }

    /// Wie viel zu einem Knoten unklar ist (die Zahl am Knopf „Bitte prüfen“ der Bibliothek).
    func pruefAnzahl(knoten knotenId: Kennung?) -> Int {
        let k = knotenId.flatMap { knoten($0) }
        return offenePruefStuecke().filter { $0.stueck.grund.gruppe == .unklar && gehoertZu($0, knoten: k) }.count
    }

    /// Die Liste „Bitte prüfen“ eines Knotens; `nil` = am Video, nichts gewählt (alles). nil, wenn der Knoten im Plan fehlt.
    public func pruefListe(knoten knotenId: Kennung? = nil) -> PruefListe? {
        var k: TakeKnoten?
        if let id = knotenId {
            guard let gefunden = knoten(id) else { return nil }
            k = gefunden
        }
        let eintraege = offenePruefStuecke().filter { gehoertZu($0, knoten: k) }
        let unklar = eintraege.filter { $0.stueck.grund.gruppe == .unklar }.map { pruefZeile($0) }
        let sonst = eintraege.filter { $0.stueck.grund.gruppe == .sonstGesagt }.map { pruefZeile($0) }
        return PruefListe(
            knotenId: knotenId, titel: k.map { "Bitte prüfen \u{00B7} " + $0.ebenenName } ?? "Bitte prüfen", anzahl: unklar.count,
            zeilen: unklar, sonstGesagt: sonst, sonstGesagtText: sonst.isEmpty ? nil : "Sonst gesagt (" + String(sonst.count) + ")",
            sonstGesagtEingeklappt: true)
    }

    func pruefZeile(_ e: PruefEintrag) -> PruefZeile {
        let worte = woerter(drehId: e.dreh.dreh.id, clip: e.spanne.clip, vonMs: e.spanne.vonMs, bisMs: e.spanne.bisMs,
                            drinVonMs: e.spanne.vonMs, drinBisMs: e.spanne.bisMs)
        let knoepfe = e.stueck.vorschlag.compactMap { id in
            knoten(id).map { PruefKnopf(bereichId: $0.id, text: $0.knopfText) }
        }
        return PruefZeile(
            pruefId: e.stueck.pruefId, drehId: e.dreh.dreh.id,
            drehText: drehs.count > 1 ? "Dreh " + String(e.dreh.dreh.nummer) : nil, clip: e.spanne.clip,
            vonMs: e.spanne.vonMs, bisMs: e.spanne.bisMs, zeitText: Self.spannenText(von: e.spanne.vonMs, bis: e.spanne.bisMs),
            woerter: worte, gehoertText: Self.gehoertText(worte), grund: e.stueck.grund, grundText: e.stueck.grund.wort,
            knoepfe: knoepfe, griffe: e.stueck.grund == .grenzeFehlt ? griffeDesAltenTakes(e.stueck) : nil)
    }

    /// „„dafür brauchst du nur““; mehr als `woerterHoechstens` Wörter: die ersten, dann „ …“; keine: „ohne Text“.
    static func gehoertText(_ woerter: [GehoertesWort]) -> String {
        guard !woerter.isEmpty else { return "ohne Text" }
        let text = woerter.prefix(PruefListe.woerterHoechstens).map { $0.text }.joined(separator: " ")
        return "\u{201E}" + text + (woerter.count > PruefListe.woerterHoechstens ? " \u{2026}" : "") + "\u{201C}"
    }

    /// Der alte, ungeteilte Take zu „Grenze fehlt“ (Konzept DA 2.4): Er hängt an einem größeren Knoten über dem ersten Bereich des
    /// Vorschlags (der Szene oder dem Kapitel) und gilt dort bis zur Antwort. Ist es keiner, der letzte Take am Bereich selbst.
    func griffeDesAltenTakes(_ stueck: PruefStueck) -> PruefGriffe? {
        guard let bereich = stueck.vorschlag.first else { return nil }
        let darueber = Set(knoten(bereich)?.vorfahren ?? [])
        let alle = takes.filter { $0.takeId != nil && ($0.teilId == bereich || darueber.contains($0.teilId)) }
        let oben = alle.filter { $0.teilId != bereich }
        let gilt = uebersicht.bereich(bereich)?.stuecke.first?.take
        let alt = oben.first { $0 == gilt } ?? oben.max { $0.nummer < $1.nummer } ?? alle.max { $0.nummer < $1.nummer }
        guard let alt, let s = spanne(alt) else { return nil }
        return PruefGriffe(takeId: alt.takeId, rahmenVonMs: s.vonMs, rahmenBisMs: s.bisMs, vonMs: s.vonMs, bisMs: s.bisMs)
    }

    /// `[ Alle weg ]` in „Sonst gesagt“: je Stück ein „weg“. Leer, wenn es nichts wegzuräumen gibt. Es bleibt ein Merkzeichen, nichts wird gelöscht.
    public func alleWeg(knoten knotenId: Kennung? = nil, jetzt: Zeitpunkt) -> [Ereignis] {
        guard let liste = pruefListe(knoten: knotenId) else { return [] }
        return liste.sonstGesagt.compactMap { pruefWeg(pruefId: $0.pruefId, jetzt: jetzt) }
    }
}
