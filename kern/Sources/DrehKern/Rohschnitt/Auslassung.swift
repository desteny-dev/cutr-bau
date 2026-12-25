import Foundation

// Auftrag DA20 (DA_KONZEPT 2.11, 3.8): Auslassungen im Rohschnitt. Eine Auslassung ist eine Spanne in einer Aufnahme
// (Dreh-Zeit), die der Rohschnitt überspringt. Der Take bleibt, wie er ist; Kamerawahl und Takes ändern sich nicht.
// Woher sie kommt, bleibt im Rohschnitt erkennbar (`AuslassungHerkunft`).
//
// Regeln (eine Stelle: `Auslassungen`):
// 1. Stille (gerechnet, nicht gespeichert): aus den Sprechstellen eines Stücks (heute die Wörter mit Zeiten, ab DA16
//    auch die Lautstärke). Eine Lücke länger als die Grenze wird übersprungen; vor und nach dem Sprechen bleibt der Rand
//    stehen. Am Anfang und Ende des Stücks ebenso (ab dem Rand des Stücks). Ohne Sprechstelle im Stück: keine Stille.
//    Abschaltbar je Video (`Video.stilleAuslassen`); die Grenze hängt davon ab, wie gesprochen wird (Ablesen · Frei).
//    Mit gemessener Stille (Pegel der Aufnahme, DA16) rasten Beginn und Ende des Sprechens an der echten Stille ein
//    (`Einrasten`); Lücke und Rand zählen dann ab dort. Die Auslassung bleibt Stille (keine neue Herkunft).
// 2. Weitere gerechnete Spannen (z. B. das Stück vor „Nochmal“, `Erkennung.nochmalAuslassungen`): wie Stille.
// 3. Im Schnitt-Dokument (Korrektur `auslassen`): je Kette die neueste (`Korrektur.wirksameAuslassungen`).
//    „gilt“ wird übersprungen (von Hand und von der KI). Ein „vorschlag“ ändert nichts. „abgelehnt“ holt die
//    gerechneten Spannen (1, 2) an dieser Stelle zurück.
// 4. Alles zusammen wird auf das Stück begrenzt und vereinigt: Was sich überlappt, fällt nur einmal heraus.
//    Länge des Stücks im Film + ausgelassene Länge = Länge im Dreh (`drehBisMs - drehVonMs`).

/// Woher eine Auslassung kommt.
public enum AuslassungHerkunft: String, Codable, Hashable, Sendable, CaseIterable {
    /// Gerechnet aus den Sprechstellen.
    case stille
    /// Gerechnet: das Stück vor „Nochmal“ beim freien Sprechen.
    case nochmal
    /// Von Hand („Stelle raus“), Zustand „gilt“.
    case hand
    /// Von der KI, erst nach deinem Ja (Zustand „gilt“).
    case ki
}

/// Woher man weiß, dass an einer Stelle gesprochen wird.
public enum SprechstellenQuelle: String, Codable, Hashable, Sendable, CaseIterable {
    /// Ein erkanntes Wort mit Zeit.
    case wort
    /// Die Lautstärke (DA16).
    case lautstaerke
}

/// Eine Spanne, in der gesprochen wird (Dreh-Zeit).
public struct Sprechstelle: Codable, Hashable, Sendable {
    public var drehId: Kennung
    public var vonMs: Int
    public var bisMs: Int
    public var quelle: SprechstellenQuelle

    public init(drehId: Kennung, vonMs: Int, bisMs: Int, quelle: SprechstellenQuelle) {
        self.drehId = drehId
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.quelle = quelle
    }

    enum CodingKeys: String, CodingKey {
        case drehId = "dreh_id"
        case vonMs = "von_ms"
        case bisMs = "bis_ms"
        case quelle
    }
}

/// Wie Stille übersprungen wird.
public struct StilleEinstellung: Codable, Hashable, Sendable {
    /// Aus: keine Stille (Auslassungen von Hand und von der KI gelten trotzdem).
    public var an: Bool
    /// Eine Lücke muss länger als das sein (ms).
    public var grenzeMs: Int
    /// So viel bleibt vor und nach dem Sprechen stehen (ms).
    public var randMs: Int

    public init(an: Bool, grenzeMs: Int, randMs: Int) {
        self.an = an
        self.grenzeMs = grenzeMs
        self.randMs = randMs
    }

    enum CodingKeys: String, CodingKey {
        case an
        case grenzeMs = "grenze_ms"
        case randMs = "rand_ms"
    }

    /// Keine Stille: der Rohschnitt wie vor DA20.
    public static let aus = StilleEinstellung(an: false, grenzeMs: Sprechauswertung.schwelleFreiMs, randMs: Erkennung.randMs)

    /// Die Vorgabe je Art zu sprechen (DA_KONZEPT 3.8): Ablesen 3 s, Frei 1,2 s; Rand wie beim Zuordnen (0,25 s).
    public static func vorgabe(_ modus: DrehTextModus) -> StilleEinstellung {
        switch modus {
        case .ablesen: StilleEinstellung(an: true, grenzeMs: Sprechauswertung.schwelleAblesenMs, randMs: Erkennung.randMs)
        case .frei: StilleEinstellung(an: true, grenzeMs: Sprechauswertung.schwelleFreiMs, randMs: Erkennung.randMs)
        }
    }

    /// Die Einstellung für ein Video: Art zu sprechen und Schalter vom Video, sonst die Vorgaben (des Nutzers).
    public static func fuer(video: Video, vorgabeModus: DrehTextModus, vorgabeAn: Bool = true) -> StilleEinstellung {
        var e = vorgabe(video.wirksamerDrehText(vorgabe: vorgabeModus))
        e.an = video.wirksamesStilleAuslassen(vorgabe: vorgabeAn)
        return e
    }
}

/// Eine gerechnete Spanne, die der Rohschnitt überspringen soll (z. B. das Stück vor „Nochmal“). Dreh-Zeit.
public struct AuslassungsSpanne: Codable, Hashable, Sendable {
    public var drehId: Kennung
    public var vonMs: Int
    public var bisMs: Int
    public var herkunft: AuslassungHerkunft

    public init(drehId: Kennung, vonMs: Int, bisMs: Int, herkunft: AuslassungHerkunft = .nochmal) {
        self.drehId = drehId
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.herkunft = herkunft
    }

    /// Aus einer Spanne der Erkennung (`Erkennung.nochmalAuslassungen`).
    public init(_ gerechnet: GerechneteAuslassung, drehId: Kennung) {
        self.init(drehId: drehId, vonMs: gerechnet.vonMs, bisMs: gerechnet.bisMs, herkunft: .nochmal)
    }

    enum CodingKeys: String, CodingKey {
        case drehId = "dreh_id"
        case vonMs = "von_ms"
        case bisMs = "bis_ms"
        case herkunft
    }
}

/// Eine Auslassung in einem Stück des Rohschnitts (Dreh-Zeit, innerhalb des Stücks). Überlappende Spannen sind schon
/// zu einer zusammengelegt; `herkunft` nennt alle Quellen.
public struct RohschnittAuslassung: Codable, Hashable, Sendable {
    public var vonMs: Int
    public var bisMs: Int
    /// In der Reihenfolge von `AuslassungHerkunft`.
    public var herkunft: [AuslassungHerkunft]
    /// Die Korrekturen (`auslassen`), die dazu beitragen, in der Reihenfolge, in der sie angelegt wurden.
    public var korrekturIds: [Kennung]

    public var dauerMs: Int { bisMs - vonMs }

    public init(vonMs: Int, bisMs: Int, herkunft: [AuslassungHerkunft], korrekturIds: [Kennung] = []) {
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.herkunft = herkunft
        self.korrekturIds = korrekturIds
    }

    enum CodingKeys: String, CodingKey {
        case vonMs = "von_ms"
        case bisMs = "bis_ms"
        case herkunft
        case korrekturIds = "korrektur_ids"
    }
}

/// Eine Spanne in Dreh-Zeit.
public struct DrehSpanne: Codable, Hashable, Sendable {
    public var vonMs: Int
    public var bisMs: Int

    public var dauerMs: Int { bisMs - vonMs }

    public init(vonMs: Int, bisMs: Int) {
        self.vonMs = vonMs
        self.bisMs = bisMs
    }

    enum CodingKeys: String, CodingKey {
        case vonMs = "von_ms"
        case bisMs = "bis_ms"
    }
}

extension RohschnittStueck {
    /// Wie viel die Auslassungen aus dem Stück nehmen (ms).
    public var ausgelassenMs: Int {
        auslassungen.reduce(0) { $0 + $1.dauerMs }
    }

    /// Was vom Stück im Film bleibt (Dreh-Zeit, in der Reihenfolge; ohne Auslassung das ganze Stück).
    public var behalten: [DrehSpanne] {
        var aus: [DrehSpanne] = []
        var ab = drehVonMs
        for a in auslassungen {
            if a.vonMs > ab { aus.append(DrehSpanne(vonMs: ab, bisMs: a.vonMs)) }
            ab = max(ab, a.bisMs)
        }
        if drehBisMs > ab { aus.append(DrehSpanne(vonMs: ab, bisMs: drehBisMs)) }
        return aus
    }

    /// Wo eine Stelle der Dreh-Zeit im Film liegt. In einer Auslassung: wo der Film danach weitergeht. Außerhalb des
    /// Stücks: sein Anfang oder Ende.
    public func filmMs(drehMs: Int) -> Int {
        let stelle = min(max(drehMs, drehVonMs), drehBisMs)
        var weg = 0
        for a in auslassungen where a.vonMs < stelle {
            weg += min(a.bisMs, stelle) - a.vonMs
        }
        return filmVonMs + stelle - drehVonMs - weg
    }
}

extension Video {
    /// Ob bei diesem Video Stille übersprungen wird: die Angabe am Video, sonst die Vorgabe.
    public func wirksamesStilleAuslassen(vorgabe: Bool = true) -> Bool {
        stilleAuslassen ?? vorgabe
    }
}

extension Korrektur {
    /// Je Spanne die Auslassung mit dem letzten Wort: eine Auslassung mit `dazu_id` löst die frühere (und alle davor in
    /// der Kette) ab. `korrekturen` in der Reihenfolge, in der sie angelegt wurden (`Korrektur.frueher`); andere Arten
    /// werden übergangen. Ergebnis in der Reihenfolge der Ketten. Eine Stelle für Schnitt-Dokument und Rohschnitt.
    public static func wirksameAuslassungen(_ korrekturen: [Korrektur]) -> [Korrektur] {
        var eintraege: [(wurzel: Kennung, korrektur: Korrektur)] = []
        var wurzelVon: [Kennung: Kennung] = [:]
        for k in korrekturen where k.art == .auslassen {
            var wurzel = k.id
            if let frueher = k.dazuId, let w = wurzelVon[frueher] { wurzel = w }
            wurzelVon[k.id] = wurzel
            if let stelle = eintraege.firstIndex(where: { $0.wurzel == wurzel }) {
                eintraege[stelle] = (wurzel, k)
            } else {
                eintraege.append((wurzel, k))
            }
        }
        return eintraege.map { $0.korrektur }
    }
}

/// Die Rechnung der Auslassungen (Regeln oben).
public enum Auslassungen {
    /// Die Sprechstellen aus einem Transkript: jedes Wort in Dreh-Zeit (`startDrehMs` = Beginn des Clips im Dreh).
    public static func sprechstellen(_ transkript: Transkript, drehId: Kennung, startDrehMs: Int) -> [Sprechstelle] {
        transkript.woerter.filter { $0.bisMs > $0.vonMs }.map {
            Sprechstelle(drehId: drehId, vonMs: startDrehMs + $0.vonMs, bisMs: startDrehMs + $0.bisMs, quelle: .wort)
        }
    }

    /// Die Stille in einem Stück `[vonMs, bisMs]` (Regel 1). Sprechstellen außerhalb zählen nicht; Spannen in der
    /// Reihenfolge, ohne Überlappung. `gemessen`: gemessene Stille der Aufnahme in Dreh-Zeit (`Pegel.stille(abMs:)`, DA16);
    /// leer = wie vor DA16.
    public static func stille(_ sprechen: [Sprechstelle], vonMs: Int, bisMs: Int, einstellung: StilleEinstellung,
                              gemessen: [DrehSpanne] = []) -> [DrehSpanne] {
        guard einstellung.an, bisMs > vonMs else { return [] }
        let drin = sprechen
            .filter { $0.bisMs > $0.vonMs && $0.bisMs > vonMs && $0.vonMs < bisMs }
            .map { DrehSpanne(vonMs: max($0.vonMs, vonMs), bisMs: min($0.bisMs, bisMs)) }
        let gesprochen = vereinigen(drin)
        guard let erste = gesprochen.first, let letzte = gesprochen.last else { return [] }
        let grenze = einstellung.grenzeMs
        let rand = einstellung.randMs
        var aus: [DrehSpanne] = []
        let anfang = Einrasten.sprechAnfang(vorWort: erste.vonMs, stille: gemessen, fruehestens: vonMs)
        if anfang - vonMs > grenze { aus.append(DrehSpanne(vonMs: vonMs, bisMs: anfang - rand)) }
        for (vorher, danach) in zip(gesprochen, gesprochen.dropFirst()) {
            let ende = Einrasten.sprechEnde(nachWort: vorher.bisMs, stille: gemessen, spaetestens: danach.vonMs)
            let weiter = Einrasten.sprechAnfang(vorWort: danach.vonMs, stille: gemessen, fruehestens: ende)
            guard weiter - ende > grenze else { continue }
            aus.append(DrehSpanne(vonMs: ende + rand, bisMs: weiter - rand))
        }
        let schluss = Einrasten.sprechEnde(nachWort: letzte.bisMs, stille: gemessen, spaetestens: bisMs)
        if bisMs - schluss > grenze { aus.append(DrehSpanne(vonMs: schluss + rand, bisMs: bisMs)) }
        return aus.filter { $0.bisMs > $0.vonMs }
    }

    /// Alle Auslassungen eines Stücks (Regeln 1–4).
    /// - Parameters:
    ///   - stille: die Stille des Stücks (`stille(_:vonMs:bisMs:einstellung:)`).
    ///   - weitere: weitere gerechnete Spannen dieses Drehs.
    ///   - korrekturen: die wirksamen Auslassungen (`Korrektur.wirksameAuslassungen`); nur die dieses Drehs zählen.
    public static func imStueck(drehId: Kennung, vonMs: Int, bisMs: Int, stille: [DrehSpanne],
                                weitere: [AuslassungsSpanne], korrekturen: [Korrektur]) -> [RohschnittAuslassung] {
        struct Eintrag {
            var spanne: DrehSpanne
            var herkunft: AuslassungHerkunft
            var korrekturId: Kennung?
        }
        var gerechnet = stille.map { Eintrag(spanne: $0, herkunft: .stille, korrekturId: nil) }
        for w in weitere where w.drehId == drehId {
            gerechnet.append(Eintrag(spanne: DrehSpanne(vonMs: w.vonMs, bisMs: w.bisMs), herkunft: w.herkunft, korrekturId: nil))
        }
        var gespeichert: [Eintrag] = []
        var abgelehnt: [DrehSpanne] = []
        for k in korrekturen where k.art == .auslassen && k.drehId == drehId {
            guard let von = k.vonMs, let bis = k.bisMs, bis > von else { continue }
            switch k.zustand {
            case .gilt?:
                let herkunft: AuslassungHerkunft = k.quelle == .ki ? .ki : .hand
                gespeichert.append(Eintrag(spanne: DrehSpanne(vonMs: von, bisMs: bis), herkunft: herkunft, korrekturId: k.id))
            case .abgelehnt?:
                abgelehnt.append(DrehSpanne(vonMs: von, bisMs: bis))
            case .vorschlag?, nil:
                continue
            }
        }
        // „abgelehnt“ holt Gerechnetes zurück.
        let zurueck = vereinigen(abgelehnt)
        var alle: [Eintrag] = []
        for g in gerechnet {
            for rest in abziehen(g.spanne, zurueck) {
                alle.append(Eintrag(spanne: rest, herkunft: g.herkunft, korrekturId: nil))
            }
        }
        alle += gespeichert
        // Auf das Stück begrenzen, ordnen, vereinigen.
        let begrenzt = alle.compactMap { e -> Eintrag? in
            let von = max(e.spanne.vonMs, vonMs)
            let bis = min(e.spanne.bisMs, bisMs)
            guard bis > von else { return nil }
            return Eintrag(spanne: DrehSpanne(vonMs: von, bisMs: bis), herkunft: e.herkunft, korrekturId: e.korrekturId)
        }
        let geordnet = begrenzt.enumerated().sorted {
            ($0.element.spanne.vonMs, $0.offset) < ($1.element.spanne.vonMs, $1.offset)
        }.map(\.element)
        var aus: [RohschnittAuslassung] = []
        var korrekturReihe: [Kennung: Int] = [:]
        for (i, k) in korrekturen.enumerated() where korrekturReihe[k.id] == nil { korrekturReihe[k.id] = i }
        for e in geordnet {
            if var letzte = aus.last, e.spanne.vonMs <= letzte.bisMs {
                letzte.bisMs = max(letzte.bisMs, e.spanne.bisMs)
                if !letzte.herkunft.contains(e.herkunft) { letzte.herkunft.append(e.herkunft) }
                if let id = e.korrekturId, !letzte.korrekturIds.contains(id) { letzte.korrekturIds.append(id) }
                aus[aus.count - 1] = letzte
            } else {
                aus.append(RohschnittAuslassung(vonMs: e.spanne.vonMs, bisMs: e.spanne.bisMs, herkunft: [e.herkunft],
                                                korrekturIds: e.korrekturId.map { [$0] } ?? []))
            }
        }
        let herkunftReihe = AuslassungHerkunft.allCases
        return aus.map { a in
            var a = a
            a.herkunft.sort { (herkunftReihe.firstIndex(of: $0) ?? 0) < (herkunftReihe.firstIndex(of: $1) ?? 0) }
            a.korrekturIds.sort { (korrekturReihe[$0] ?? 0) < (korrekturReihe[$1] ?? 0) }
            return a
        }
    }

    /// Spannen ordnen und Überlappendes (oder Aneinanderstoßendes) zusammenlegen.
    static func vereinigen(_ spannen: [DrehSpanne]) -> [DrehSpanne] {
        var aus: [DrehSpanne] = []
        for s in spannen.filter({ $0.bisMs > $0.vonMs }).sorted(by: { ($0.vonMs, $0.bisMs) < ($1.vonMs, $1.bisMs) }) {
            if let letzte = aus.last, s.vonMs <= letzte.bisMs {
                aus[aus.count - 1].bisMs = max(letzte.bisMs, s.bisMs)
            } else {
                aus.append(s)
            }
        }
        return aus
    }

    /// Was von `spanne` bleibt, wenn man `weg` (geordnet, ohne Überlappung) herausnimmt.
    static func abziehen(_ spanne: DrehSpanne, _ weg: [DrehSpanne]) -> [DrehSpanne] {
        var aus: [DrehSpanne] = []
        var ab = spanne.vonMs
        for w in weg where w.bisMs > ab && w.vonMs < spanne.bisMs {
            if w.vonMs > ab { aus.append(DrehSpanne(vonMs: ab, bisMs: w.vonMs)) }
            ab = max(ab, w.bisMs)
        }
        if spanne.bisMs > ab { aus.append(DrehSpanne(vonMs: ab, bisMs: spanne.bisMs)) }
        return aus
    }
}
