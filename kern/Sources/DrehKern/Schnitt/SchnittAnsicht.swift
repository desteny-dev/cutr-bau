import Foundation

// Auftrag SC1: die Schnitt-Ansicht im Kern (Konzept DA 4.12, Vorgabe Version 11). Eine Ansicht liefert alles, was die
// Schnitt-Seite zeigt: die Reihe der Stücke, die Kamera-Reihe, die Stellen, die herausfallen, die Pausen und je Stück die
// Takes und Kameras zur Wahl. Der Film kommt aus der einzigen Regel `FilmBau.bauen`; die Ansicht rechnet ihn nie anders.
// Was ein Tipp bewirkt, steht in `SchnittBearbeitung.swift`. Zeiten: „Film“ = ms ab Anfang des Films, „Dreh“ = Dreh-Zeit.

/// Alles, woraus der Film eines Videos entsteht (wie beim Bauen im Speicher). Nach einer Änderung: `mit(_:)`.
public struct SchnittStand: Hashable, Sendable {
    public var plan: Plan
    public var video: Video
    public var drehs: [DrehMitEreignissen]
    public var clips: [Clip]
    public var geraete: [Geraet]
    /// nil = noch nichts am Schnitt geändert (ein altes Video ohne Schnitt-Daten).
    public var dokument: SchnittDokument?
    public var material: [Material]
    public var uhren: [Kennung: DrehUhren]
    public var transkripte: [Transkript]
    public var sprechstellen: [Sprechstelle]
    public var weitereAuslassungen: [AuslassungsSpanne]
    public var vorhandeneDateien: Set<String>
    /// Die Vorgaben des Kontos für Art zu sprechen und Stille (gelten, wenn das Video nichts sagt).
    public var vorgabeModus: DrehTextModus
    public var vorgabeStilleAn: Bool
    public var tempo: Int?

    public init(plan: Plan, video: Video, drehs: [DrehMitEreignissen], clips: [Clip] = [], geraete: [Geraet] = [],
                dokument: SchnittDokument? = nil, material: [Material] = [], uhren: [Kennung: DrehUhren] = [:],
                transkripte: [Transkript] = [], sprechstellen: [Sprechstelle] = [],
                weitereAuslassungen: [AuslassungsSpanne] = [], vorhandeneDateien: Set<String> = [],
                vorgabeModus: DrehTextModus = .frei, vorgabeStilleAn: Bool = true, tempo: Int? = nil) {
        self.plan = plan
        self.video = video
        self.drehs = drehs
        self.clips = clips
        self.geraete = geraete
        self.dokument = dokument
        self.material = material
        self.uhren = uhren
        self.transkripte = transkripte
        self.sprechstellen = sprechstellen
        self.weitereAuslassungen = weitereAuslassungen
        self.vorhandeneDateien = vorhandeneDateien
        self.vorgabeModus = vorgabeModus
        self.vorgabeStilleAn = vorgabeStilleAn
        self.tempo = tempo
    }

    /// Der Stand nach einer Änderung: Ereignisse an ihre Drehs, Korrekturen ins Schnitt-Dokument (fehlt es, entsteht es mit
    /// `neuesDokument` als Kennung), Stille am Video.
    public func mit(_ w: SchnittWirkung, neuesDokument: Kennung = Kennung()) -> SchnittStand {
        var s = self
        if !w.ereignisse.isEmpty {
            s.drehs = drehs.map { d in
                let dazu = w.ereignisse.filter { $0.drehId == d.dreh.id }
                return dazu.isEmpty ? d : DrehMitEreignissen(dreh: d.dreh, ereignisse: d.ereignisse + dazu)
            }
        }
        if !w.neueKorrekturen.isEmpty || !w.zurueckgenommen.isEmpty {
            var d = dokument ?? SchnittDokument.neu(video: video.id, id: neuesDokument)
            for k in w.neueKorrekturen { d = d.mitKorrektur(k) }
            for id in w.zurueckgenommen { d = d.ohneKorrektur(id) }
            s.dokument = d
        }
        if let stille = w.stille { s.video.stilleAuslassen = stille.neu }
        return s
    }

    /// Die Schritte zum Speichern einer Änderung (Schnitt-Dokument und Video; die Ereignisse speichert der Dreh wie jedes
    /// andere Ereignis). `neuesDokument` wie bei `mit(_:neuesDokument:)`, damit beide dieselbe Kennung haben.
    public func schritte(_ w: SchnittWirkung, neuesDokument: Kennung) -> [Schritt] {
        var aus: [Schritt] = []
        var korrekturen = w.neueKorrekturen
        if dokument == nil, !korrekturen.isEmpty {
            var d = SchnittDokument.neu(video: video.id, id: neuesDokument)
            for k in korrekturen { d = d.mitKorrektur(k) }
            aus.append(Schritt(.schnittAnlegen(d)))
            korrekturen = []
        }
        for k in korrekturen { aus.append(Schritt(.korrekturHinzufuegen(video: video.id, korrektur: k))) }
        for id in w.zurueckgenommen { aus.append(Schritt(.korrekturZuruecknehmen(video: video.id, korrektur: id))) }
        if let stille = w.stille { aus.append(Schritt(.videoAendern(video: video.id, feld: .stilleAuslassen(stille.neu)))) }
        return aus
    }
}

/// Der Übergang am Anfang eines Stücks.
public enum UebergangArt: String, Codable, Hashable, Sendable, CaseIterable {
    case schnitt
    case blende
    /// Auftrag SN: kurz nach Schwarz und wieder auf (Bild und Ton); Spieler und „Film sichern“ zeigen ihn gleich.
    case schwarz

    /// Das Wort auf der Seite und der Name in der Korrektur `uebergang`.
    public var wort: String {
        switch self {
        case .schnitt: return "Harter Schnitt"
        case .blende: return "Blende"
        case .schwarz: return "Über Schwarz"
        }
    }

    /// So lange dauert er, wenn keine Dauer gewählt ist (beide Seiten zusammen).
    public var vorgabeMs: Int {
        switch self {
        case .schnitt: return 0
        case .blende: return 500
        case .schwarz: return 2 * Film.blendeMs
        }
    }

    /// Die Übergänge, die die Schnitt-Seite anbietet.
    public static let angeboten: [UebergangArt] = [.schnitt, .blende, .schwarz]

    /// Das Symbol (SF Symbols) für die Wahl.
    public var symbol: String {
        switch self {
        case .schnitt: return "scissors"
        case .blende: return "square.on.square"
        case .schwarz: return "circle.lefthalf.filled"
        }
    }

    /// Aus dem Namen einer Korrektur; nil bei einem anderen Namen.
    public init?(wort: String) {
        guard let art = UebergangArt.allCases.first(where: { $0.wort == wort }) else { return nil }
        self = art
    }
}

/// Eine Strecke der Kamera-Reihe im Film.
public struct SchnittKameraStrecke: Hashable, Sendable {
    public var filmVonMs: Int
    public var filmBisMs: Int
    public var buchstabe: KameraBuchstabe
    /// true, wenn die Strecke mitten im Stück beginnt (ein Kamera-Wechsel durch „Hier teilen“).
    public var mitten: Bool
    /// Dreh-Zeit der Strecke.
    public var drehVonMs: Int
    public var drehBisMs: Int

    public var dauerMs: Int { filmBisMs - filmVonMs }
}

/// Ein Stück in der Reihe: ein Teil mit seinem Take an seiner Stelle im Film.
public struct SchnittAnsichtStueck: Hashable, Sendable, Identifiable {
    /// Auftrag SN: die Kennung des Stücks (`RohschnittStueck.id`): ohne Trennung die des Teils. Damit fragt die Seite
    /// (`stueck(teil:)` und alles andere mit `teil:`); `teilId` ist der Teil im Plan.
    public var id: Kennung { roh.id }
    public var teilId: Kennung
    public var abschnittId: Kennung
    /// Der Name des Teils aus dem Plan.
    public var name: String
    public var filmVonMs: Int
    public var filmBisMs: Int
    public var takeNummer: Int
    /// Feste Kennung des Takes (nur dynamische Drehs).
    public var takeId: Kennung?
    public var drehId: Kennung
    /// Der Take kommt aus einem dynamischen Dreh (dann gibt es Teilen und Bewerten).
    public var dynamisch: Bool
    /// Die Kamera-Reihe dieses Stücks, lückenlos, im Film.
    public var kameras: [SchnittKameraStrecke]
    public var uebergang: UebergangArt
    /// Das Wort zum Übergang: `uebergang.wort`, bei einem fremden Namen dieser Name.
    public var uebergangText: String
    /// Die Dauer des Übergangs (nil = keine gewählt, dann `uebergang.vorgabeMs`).
    public var uebergangMs: Int? { roh.eigenes.uebergangMs }
    public var lautstaerke: Int { roh.eigenes.lautstaerke }
    public var stumm: Bool { roh.eigenes.stumm }
    /// Hat ein „?“ (unsichere Stelle).
    public var unsicher: Bool
    /// Das Stück, wie der Rohschnitt es rechnet.
    public var roh: RohschnittStueck

    public var dauerMs: Int { filmBisMs - filmVonMs }
}

/// Eine Stelle, die aus dem Film fällt (zusammengelegt, wie der Rohschnitt sie rechnet).
public struct SchnittStelle: Hashable, Sendable, Identifiable {
    public var id: String { teilId.text + "@" + String(drehVonMs) }
    /// Die Kennung des Stücks (`SchnittAnsichtStueck.id`).
    public var teilId: Kennung
    public var drehId: Kennung
    /// Wo der Film nach der Stelle weitergeht.
    public var filmMs: Int
    public var drehVonMs: Int
    public var drehBisMs: Int
    public var herkunft: [AuslassungHerkunft]
    public var korrekturIds: [Kennung]
    /// Nur gerechnet (Stille, „Nochmal“): gestrichelt gezeichnet.
    public var gestrichelt: Bool

    public var dauerMs: Int { drehBisMs - drehVonMs }
}

/// Eine Pause (Stille) im Stück: fällt heraus oder bleibt (von Hand behalten). Nur, wenn Stille übersprungen wird.
public struct SchnittPause: Hashable, Sendable, Identifiable {
    public var id: String { teilId.text + "@" + String(drehVonMs) + (raus ? "r" : "b") }
    /// true = fällt heraus; false = bleibt im Film.
    public var raus: Bool
    /// Die Kennung des Stücks (`SchnittAnsichtStueck.id`).
    public var teilId: Kennung
    public var drehId: Kennung
    public var filmMs: Int
    public var drehVonMs: Int
    public var drehBisMs: Int
    /// Bei „bleibt“: die Korrektur, die sie behält.
    public var korrekturId: Kennung?

    public var dauerMs: Int { drehBisMs - drehVonMs }
}

/// Ein Take eines Teils zur Wahl, mit Empfehlung und deiner Bewertung getrennt (Konzept DA 4.11).
public struct SchnittTakeZeile: Hashable, Sendable {
    public var wahl: TakeWahl
    public var takeId: Kennung?
    /// Nur dynamische Drehs: Empfehlung (◇) und deine Bewertung (◆).
    public var blick: TakeBlick?
    /// „ganz“, „Satz 1, bricht ab“ … (nur dynamische Drehs).
    public var inhalt: String?
}

/// Die Schnitt-Ansicht: einmal aus dem Stand gerechnet, ändert sich nie. Nach jedem Tipp entsteht eine neue.
public struct SchnittAnsicht: Sendable {
    /// Ein Teil wird nie kürzer als das (Kanten ziehen).
    public static let kuerzesterTeilMs = 1000
    /// So weit vor dem Anfang eines Stücks beginnen die Griffe (Seite).
    public static let griffeAnfangMs = 1000
    /// Eine Stelle raus ist mindestens so lang.
    public static let kuerzesteStelleMs = 200

    public let stand: SchnittStand
    public let ergebnis: FilmErgebnis
    public let stille: StilleEinstellung
    public let stuecke: [SchnittAnsichtStueck]
    public let stellen: [SchnittStelle]
    public let pausen: [SchnittPause]
    let lage: TakeLage
    let teilErgebnisse: [Kennung: TeilErgebnis]

    public var rohschnitt: Rohschnitt { ergebnis.rohschnitt }
    /// Der Film für Spieler und „Film sichern“, mit Übergängen und Lautstärke.
    public var film: Film { ergebnis.film }
    public var dauerMs: Int { rohschnitt.dauerMs }
    public var zielMs: Int? { stand.video.zielLaengeMs }
    public var stilleAn: Bool { stille.an }
    /// Die Kamera-Reihe des ganzen Films.
    public var kameraReihe: [SchnittKameraStrecke] { stuecke.flatMap { $0.kameras } }
    /// Wie viele Pausen herausfallen und wie lang sie zusammen sind.
    public var stilleAnzahl: Int { pausen.filter { $0.raus }.count }
    public var stilleMs: Int { pausen.filter { $0.raus }.reduce(0) { $0 + $1.dauerMs } }

    public init(_ stand: SchnittStand) {
        self.stand = stand
        let einstellung = StilleEinstellung.fuer(video: stand.video, vorgabeModus: stand.vorgabeModus, vorgabeAn: stand.vorgabeStilleAn)
        stille = einstellung
        let erg = FilmBau.bauen(
            plan: stand.plan, drehs: stand.drehs, clips: stand.clips, geraete: stand.geraete, schnitt: stand.dokument,
            material: stand.material, uhren: stand.uhren, vorhandeneDateien: stand.vorhandeneDateien, stille: einstellung,
            transkripte: stand.transkripte, sprechstellen: stand.sprechstellen, weitereAuslassungen: stand.weitereAuslassungen)
        ergebnis = erg
        let dokument = stand.dokument.flatMap { $0.geloeschtAm == nil ? $0 : nil }
        let alleGeraete = FilmBau.geraete(clips: stand.clips, drehs: stand.drehs, bekannt: stand.geraete)
        lage = TakeLage(plan: stand.plan, tempo: stand.tempo, drehs: stand.drehs, material: TakeMaterial(
            geraete: alleGeraete, clips: stand.clips, uhren: stand.uhren, hauptKamera: dokument?.hauptKamera ?? .d,
            tonGeraet: dokument?.tonGeraet ?? .d, transkripte: stand.transkripte))
        var teilIds: [Kennung] = []
        for s in erg.rohschnitt.stuecke where teilIds.last != s.teilId { teilIds.append(s.teilId) }
        var je: [Kennung: TeilErgebnis] = [:]
        for t in TakeAbleitung.teile(stand.drehs, teilIds: teilIds) { je[t.teilId] = t }
        teilErgebnisse = je

        let namen = Dictionary(stand.plan.fuerFilm(drehs: stand.drehs).alleTeile.map { ($0.id, $0.titel) }, uniquingKeysWith: { a, _ in a })
        let dynamisch = Set(stand.drehs.filter { $0.dreh.art == .dynamisch }.map { $0.dreh.id })
        let unsicher = Set(erg.rohschnitt.unsicher.map { $0.teilId })
        var reihe: [SchnittAnsichtStueck] = []
        var stellenListe: [SchnittStelle] = []
        for s in erg.rohschnitt.stuecke {
            let take = je[s.teilId]?.takes.first { $0.drehId == s.take.drehId && $0.nummer == s.take.nummer }
            var kameras: [SchnittKameraStrecke] = []
            for k in s.kameraStrecken {
                let von = s.filmMs(drehMs: k.vonMs)
                let bis = s.filmMs(drehMs: k.bisMs)
                guard bis > von else { continue }
                kameras.append(SchnittKameraStrecke(filmVonMs: von, filmBisMs: bis, buchstabe: k.buchstabe,
                                                    mitten: k.vonMs > s.drehVonMs, drehVonMs: k.vonMs, drehBisMs: k.bisMs))
            }
            let markerText = s.eigenes.uebergang
            let art = markerText.flatMap { UebergangArt(wort: $0) } ?? .schnitt
            reihe.append(SchnittAnsichtStueck(
                teilId: s.teilId, abschnittId: s.abschnittId, name: namen[s.teilId] ?? "", filmVonMs: s.filmVonMs,
                filmBisMs: s.filmBisMs, takeNummer: s.take.nummer, takeId: take?.takeId, drehId: s.take.drehId,
                dynamisch: dynamisch.contains(s.take.drehId), kameras: kameras, uebergang: art,
                uebergangText: markerText ?? art.wort, unsicher: unsicher.contains(s.teilId), roh: s))
            for a in s.auslassungen {
                let gerechnet = a.herkunft.allSatisfy { h in h == .stille || h == .nochmal }
                stellenListe.append(SchnittStelle(
                    teilId: s.id, drehId: s.take.drehId, filmMs: s.filmMs(drehMs: a.vonMs), drehVonMs: a.vonMs,
                    drehBisMs: a.bisMs, herkunft: a.herkunft, korrekturIds: a.korrekturIds, gestrichelt: gerechnet))
            }
        }
        stuecke = reihe
        stellen = stellenListe

        // Die Pausen: wo die Stille herausgenommen ist (raus) und die von Hand „bleibt“. Ist die Stille aus (SN), stehen sie trotzdem
        // da, alle „bleibt“ und ohne Korrektur zum Umschalten, an denselben Stellen wie mit Stille: so nimmt man sie mit einem Tipp
        // für den ganzen Film wieder heraus. Dafür wird der Film dann einmal mit Stille gerechnet.
        var pausenListe: [SchnittPause] = []
        let mitStille: [RohschnittStueck]
        if einstellung.an {
            mitStille = erg.rohschnitt.stuecke
        } else {
            var an = einstellung
            an.an = true
            mitStille = FilmBau.bauen(
                plan: stand.plan, drehs: stand.drehs, clips: stand.clips, geraete: stand.geraete, schnitt: stand.dokument,
                material: stand.material, uhren: stand.uhren, vorhandeneDateien: stand.vorhandeneDateien, stille: an,
                transkripte: stand.transkripte, sprechstellen: stand.sprechstellen,
                weitereAuslassungen: stand.weitereAuslassungen).rohschnitt.stuecke
        }
        for m in mitStille {
            guard let hier = reihe.first(where: { $0.id == m.id && $0.drehId == m.take.drehId }) else { continue }
            for a in m.auslassungen where a.herkunft.contains(.stille) {
                let von = max(a.vonMs, hier.roh.drehVonMs)
                let bis = min(a.bisMs, hier.roh.drehBisMs)
                guard bis > von else { continue }
                pausenListe.append(SchnittPause(raus: einstellung.an, teilId: hier.id, drehId: hier.drehId,
                                                filmMs: hier.roh.filmMs(drehMs: von), drehVonMs: von, drehBisMs: bis, korrekturId: nil))
            }
        }
        let behalten = Korrektur.wirksameAuslassungen(dokument?.wirksameKorrekturen ?? [])
            .filter { k in k.zustand == .abgelehnt && k.dazuId == nil }
        for k in behalten {
            guard let d = k.drehId, let v = k.vonMs, let b = k.bisMs else { continue }
            guard let s = reihe.first(where: { $0.drehId == d && $0.roh.drehVonMs < b && v < $0.roh.drehBisMs }) else { continue }
            let von = max(v, s.roh.drehVonMs)
            let bis = min(b, s.roh.drehBisMs)
            pausenListe.append(SchnittPause(raus: false, teilId: s.id, drehId: d, filmMs: s.roh.filmMs(drehMs: von),
                                            drehVonMs: von, drehBisMs: bis, korrekturId: einstellung.an ? k.id : nil))
        }
        pausenListe.sort { a, b in a.filmMs == b.filmMs ? a.raus && !b.raus : a.filmMs < b.filmMs }
        pausen = pausenListe
    }

    // MARK: - Lesen

    /// Das Stück an einer Stelle im Film; nach dem Ende das letzte. nil ohne Stücke.
    public func stueck(beiMs filmMs: Int) -> SchnittAnsichtStueck? {
        stuecke.first { filmMs >= $0.filmVonMs && filmMs < $0.filmBisMs } ?? (filmMs < 0 ? stuecke.first : stuecke.last)
    }

    /// Das Stück mit dieser Kennung (`SchnittAnsichtStueck.id`; ohne Trennung die des Teils).
    public func stueck(teil: Kennung) -> SchnittAnsichtStueck? {
        stuecke.first { $0.id == teil }
    }

    /// Die Dreh-Zeit zu einer Stelle im Film innerhalb eines Stücks (Gegenstück zu `RohschnittStueck.filmMs(drehMs:)`).
    /// Genau an einer Auslassung: `ende` = false das Ende der Auslassung (wo der Film weitergeht), true ihr Anfang.
    public func drehMs(filmMs: Int, in s: SchnittAnsichtStueck, ende: Bool = false) -> Int {
        let r = s.roh
        let ziel = min(max(filmMs, r.filmVonMs), r.filmBisMs)
        var film = r.filmVonMs
        for b in r.behalten {
            let bisFilm = film + b.dauerMs
            if ziel < bisFilm || (ende && ziel == bisFilm) { return b.vonMs + ziel - film }
            film = bisFilm
        }
        return r.drehBisMs
    }

    /// Die Kamera-Strecke an einer Stelle im Film.
    public func kamera(beiMs filmMs: Int) -> SchnittKameraStrecke? {
        guard let s = stueck(beiMs: filmMs) else { return nil }
        return s.kameras.first { filmMs >= $0.filmVonMs && filmMs < $0.filmBisMs } ?? s.kameras.last
    }

    /// Der Teil im Plan zu einem Stück.
    func teilId(_ stueck: Kennung) -> Kennung { self.stueck(teil: stueck)?.teilId ?? stueck }

    /// Die Takes eines Stücks zur Wahl (der neueste zuerst, wie im Dreh: `DrehTakes.zeilen`), mit Empfehlung und deiner Bewertung getrennt.
    public func takes(teil stueck: Kennung) -> [SchnittTakeZeile] {
        let teil = teilId(stueck)
        let wahl = SchnittKorrekturen.takes(teil: teil, drehs: stand.drehs, rohschnitt: rohschnitt)
        let liste = teilErgebnisse[teil]?.takes ?? TakeAbleitung.teile(stand.drehs, teilIds: [teil]).first?.takes ?? []
        return wahl.reversed().map { w in
            let t = liste.first { $0.drehId == w.drehId && $0.nummer == w.nummer }
            let blick = t?.takeId.flatMap { lage.takeBlick($0) }
            let inhalt = t.flatMap { take in take.takeId == nil ? nil : lage.inhaltText(take) }
            return SchnittTakeZeile(wahl: w, takeId: t?.takeId, blick: blick, inhalt: inhalt)
        }
    }

    /// Die Kameras zur Wahl an einer Stelle des Stücks; gewählt ist die, die dort zu sehen ist.
    public func kameras(teil: Kennung, filmMs: Int? = nil) -> [KameraWahl] {
        guard let s = stueck(teil: teil) else { return [] }
        let alle = FilmBau.geraete(clips: stand.clips, drehs: stand.drehs, bekannt: stand.geraete)
        let jetzt = filmMs.flatMap { ms in s.kameras.first { ms >= $0.filmVonMs && ms < $0.filmBisMs } }?.buchstabe
            ?? s.kameras.first?.buchstabe ?? s.roh.kamera.buchstabe
        return SchnittKorrekturen.kameras(stueck: s.roh, geraete: alle).map { k in
            var w = k
            w.gewaehlt = k.buchstabe == jetzt
            return w
        }
    }

    /// Ob „Hier teilen“ an dieser Stelle geht: dynamischer Dreh, beide Hälften mindestens `kuerzesterTeilMs`, und eine andere
    /// Kamera hat ein Bild.
    public func kannTeilen(filmMs: Int) -> Bool {
        teilung(filmMs: filmMs) != nil
    }

    /// Was „Hier teilen“ nimmt: Stück, Dreh-Zeit der Stelle, die Strecke, in der sie liegt, und die andere Kamera.
    func teilung(filmMs: Int) -> (stueck: SchnittAnsichtStueck, drehMs: Int, strecke: RohschnittKameraStrecke, andere: StelleImClip)? {
        guard let s = stueck(beiMs: filmMs), s.dynamisch, s.takeId != nil,
              filmMs >= s.filmVonMs, filmMs < s.filmBisMs else { return nil }
        let t = drehMs(filmMs: filmMs, in: s)
        guard let strecke = s.roh.kameraStrecken.first(where: { t >= $0.vonMs && t < $0.bisMs }),
              t - strecke.vonMs >= Self.kuerzesterTeilMs, strecke.bisMs - t >= Self.kuerzesterTeilMs,
              let andere = s.roh.bild.first(where: { $0.kamera != strecke.buchstabe }) else { return nil }
        return (s, t, strecke, andere)
    }

    /// Die Take-Daten zu einem Stück (aus derselben Ableitung wie der Rohschnitt).
    func take(_ s: SchnittAnsichtStueck) -> Take? {
        teilErgebnisse[s.teilId]?.takes.first { $0.drehId == s.drehId && $0.nummer == s.takeNummer }
    }

    /// Die Abschnitte über der Reihe: aufeinanderfolgende Stücke desselben Abschnitts zusammen.
    public var abschnittLagen: [SchnittAbschnittLage] {
        let abschnitte = Dictionary(stand.plan.abschnitte.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var aus: [SchnittAbschnittLage] = []
        for s in stuecke {
            if let letzte = aus.last, letzte.abschnittId == s.abschnittId {
                aus[aus.count - 1].filmBisMs = s.filmBisMs
            } else {
                let a = abschnitte[s.abschnittId]
                aus.append(SchnittAbschnittLage(abschnittId: s.abschnittId, titel: a?.titel ?? "", farbe: a?.farbe ?? 0,
                                                filmVonMs: s.filmVonMs, filmBisMs: s.filmBisMs, erstesTeil: s.id))
            }
        }
        return aus
    }

    /// Wo die zwei Griffe von „Stelle raus“ zuerst stehen: je `griffeAnfangMs` um den Zeiger, im Stück des Teils. Ist das
    /// Stück dort zu kurz, das ganze Stück. nil ohne Stück.
    public func rausAnfang(teil: Kennung, zeigerMs: Int) -> (vonMs: Int, bisMs: Int)? {
        guard let s = stueck(teil: teil), s.filmBisMs > s.filmVonMs else { return nil }
        let mitte = min(max(zeigerMs, s.filmVonMs), s.filmBisMs)
        let von = max(s.filmVonMs, mitte - Self.griffeAnfangMs)
        let bis = min(s.filmBisMs, mitte + Self.griffeAnfangMs)
        guard bis - von >= Self.kuerzesteStelleMs else { return (s.filmVonMs, s.filmBisMs) }
        return (von, bis)
    }
}

/// Ein Abschnitt über der Reihe der Stücke (im Film).
public struct SchnittAbschnittLage: Hashable, Sendable {
    public var abschnittId: Kennung
    public var titel: String
    public var farbe: Int
    public var filmVonMs: Int
    public var filmBisMs: Int
    /// Das erste Stück des Abschnitts in der Reihe (Tipp auf den Abschnitt wählt ihn).
    public var erstesTeil: Kennung
}
