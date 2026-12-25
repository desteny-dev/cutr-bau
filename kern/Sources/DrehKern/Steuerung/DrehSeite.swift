import Foundation

// Auftrag E04: die Dreh-Seite am echten Dreh (ein iPhone, mit Knöpfen). Hier stehen die Regeln, mit denen die Aufnahme-Seite (D10)
// an `DrehSteuerung`, dem Plan des Videos und dem `AufnahmeDienst` hängt. Die Seite zeichnet nur; was ein Knopf tut, welcher Dreh
// weiterläuft, wie viele Takes ein Teil hat und wo der Zeiger steht, kommt von hier.

/// Was die Dreh-Seite vom laufenden Dreh zeigt. Entsteht aus der `SteuerungsAnsicht`; der eigene Typ (mit öffentlichem init) erlaubt
/// Bilder der Seite ohne laufende Steuerung (Seiten-Katalog).
public struct DrehSeitenStand: Hashable, Sendable {
    public var phase: SteuerungsPhase
    public var teilId: Kennung?
    /// Nummer des Teils im Plan (1, 2, …).
    public var teilNummer: Int?
    /// Satz im Teil, der gerade dran ist (ab 0).
    public var satz: Int?
    /// Nummer des Takes, der läuft oder als Nächstes beginnt (je Teil über alle Drehs).
    public var takeNummer: Int?
    public var zeitText: String
    public var countdownRestMs: Int?
    public var bilanzText: String
    /// Ein Satz an den Nutzer (Neustart, Abbruch der Kamera, Speicher); nil, wenn es keinen gibt.
    public var hinweis: String?
    public var textModus: DrehTextModus

    public init(phase: SteuerungsPhase, teilId: Kennung? = nil, teilNummer: Int? = nil, satz: Int? = nil, takeNummer: Int? = nil,
                zeitText: String = DauerText.uhr(ms: 0), countdownRestMs: Int? = nil, bilanzText: String = "",
                hinweis: String? = nil, textModus: DrehTextModus = .ablesen) {
        self.phase = phase
        self.teilId = teilId
        self.teilNummer = teilNummer
        self.satz = satz
        self.takeNummer = takeNummer
        self.zeitText = zeitText
        self.countdownRestMs = countdownRestMs
        self.bilanzText = bilanzText
        self.hinweis = hinweis
        self.textModus = textModus
    }

    public init(_ a: SteuerungsAnsicht) {
        self.init(phase: a.phase, teilId: a.teilId, teilNummer: a.teilNummer, satz: a.satz, takeNummer: a.takeNummer,
                  zeitText: a.zeitText, countdownRestMs: a.countdownRestMs, bilanzText: a.bilanzText, hinweis: a.hinweis,
                  textModus: a.textModus)
    }

    /// Auftrag E07: der Stand im Dreh mit Kameras. Der Satz der Kopplung („B nicht erreichbar · nimmt weiter auf“) geht dem der
    /// Regie vor (Neustart, Speicher).
    public init(_ k: KopplungsAnsicht) {
        self.init(k.drehen)
        if let satz = k.hinweis { hinweis = satz }
    }
}

/// Was ein Tipp auf einen Knopf der Dreh-Seite tut.
public enum DrehBefehl: String, Hashable, Sendable, CaseIterable {
    /// Es gibt noch keinen Dreh (oder der letzte ist fertig): einen neuen anlegen, dann starten.
    case neuerDreh
    /// Countdown, danach läuft die Kamera (aus „bereit“: Start; aus der Pause: weiter beim selben Teil).
    case starten
    case countdownAbbrechen
    /// Der Take ist abgebrochen, die Kamera stoppt; „Start“ macht beim selben Teil weiter.
    case pause
    /// Der Take ist schlecht, derselbe Teil beginnt neu (neuer Take).
    case nochmal
    /// Der Take ist gut, der nächste Teil beginnt; nach dem letzten läuft die Kamera kurz nach, dann ist der Dreh fertig.
    case weiter
    /// Der Dreh ist fertig, „Weiter“ nach dem Durchlauf: Die Seite geht zu.
    case schliessen
    /// Der Knopf tut in dieser Phase nichts.
    case keiner
}

public enum DrehSeite {
    /// Das iPhone ist hier Regie und einzige Kamera: Buchstabe D wie bei der Kopplung ohne Kamera-Wahl.
    public static let geraetBuchstabe: KameraBuchstabe = .d

    // MARK: Dreh anlegen und wiederfinden

    /// Die Art des Drehs auf der Dreh-Seite. Bis die Erkennung kommt (DA12), entstehen Takes nur aus den Knöpfen; das tun sie
    /// nur bei „Teil für Teil“ und „Nachdrehen“ (`TakeAbleitung`, Takes.swift: Knöpfe zählen nicht bei „In einem durch“ und
    /// „dynamisch“). Darum dreht auch „Alles“, „Ab hier“ und „Bereich“ Teil für Teil – Teil nach Teil, ohne die Zuordnung am Ende
    /// (DA 3.7). `AufnahmeAuswahl.drehArt` bleibt die Art der Planung (Bereich, Dauer).
    ///
    /// Auftrag DA12: `dynamisch` (iPhone allein, Schalter „Takes von selbst erkennen“ da): Der Dreh ist die Art `dynamisch`, ob
    /// die Erkennung an ist oder aus (der Schalter steht in jedem `aufnahme_start`; aus: Takes nur aus den Tipps). Nur das Nachdrehen
    /// nach dem Durchlauf bleibt `nachdrehen`. Mit Kameras (E07) bleibt alles wie bisher.
    public static func drehArt(_ auswahl: AufnahmeAuswahl, dynamisch: Bool = false) -> DrehArt {
        if case .nochmal = auswahl { return .nachdrehen }
        return dynamisch ? .dynamisch : .teilFuerTeil
    }

    /// Der neue Dreh zur Auswahl; nil, wenn darin nichts vor der Kamera gedreht wird (nur B-Roll oder nichts gewählt).
    /// Die Nummer ist eins mehr als die höchste bisherige dieses Videos.
    /// `dynamisch` (DA12): ein Dreh der Art `dynamisch` hat keine Teile (sein Start kennt nur den Bereich, `start(auswahl:)`); es
    /// gibt ihn, sobald der Plan irgendetwas vor der Kamera hat.
    public static func drehAnlegen(videoId: Kennung, plan: Plan, auswahl: AufnahmeAuswahl, bisherige: [Dreh],
                                   start: Zeitpunkt, id: Kennung = Kennung(), dynamisch: Bool = false,
                                   belegt: Set<Int> = []) -> Dreh? {
        let art = drehArt(auswahl, dynamisch: dynamisch)
        let teilIds = art == .dynamisch ? [] : auswahl.teilIds(plan: plan)
        let dreh = Dreh(id: id, videoId: videoId, nummer: naechsteNummer(videoId: videoId, bisherige: bisherige, belegt: belegt),
                        art: art, teilIds: teilIds, start: start)
        if art == .dynamisch {
            // Dieselbe Regel wie im Ablauf: B-Roll wird nicht vor der Kamera gedreht.
            let gewaehlt = Set(auswahl.teilIds(plan: plan))
            guard plan.alleTeile.contains(where: { gewaehlt.contains($0.id) && $0.art != .bRoll }) else { return nil }
            return dreh
        }
        // Dieselbe Regel wie im Ablauf: B-Roll wird nicht vor der Kamera gedreht.
        guard !DrehAblauf(dreh: dreh, plan: plan, geraetId: Kennung()).teile.isEmpty else { return nil }
        return dreh
    }

    /// Laufende Nummer des nächsten Drehs dieses Videos (für Clip-Namen: `L02`).
    /// Auftrag WG: `belegt` sind die Dreh-Nummern, für die es auf dem Gerät schon Clip-Dateien gibt
    /// (`Clipname.belegteDrehNummern`). Kennt die App einen Dreh nicht mehr (Abgleich, Neustart), seine Dateien liegen aber
    /// noch da, bekommt der neue Dreh trotzdem eine freie Nummer – sonst gäbe es den Dateinamen schon und die Kamera startet nicht.
    public static func naechsteNummer(videoId: Kennung, bisherige: [Dreh], belegt: Set<Int> = []) -> Int {
        let hoechste = bisherige.filter { $0.videoId == videoId }.map(\.nummer).max() ?? 0
        return max(hoechste, belegt.max() ?? 0) + 1
    }

    /// Der Dreh dieses Videos, der nach App-Ende oder Absturz weiterläuft: der letzte ohne Ende (`Dreh.ende`), den die
    /// Dreh-Seite angelegt hat (Teil für Teil oder Nachdrehen), dessen Ablauf nicht fertig ist. nil = ein neuer Dreh beginnt.
    public static func offenerDreh(videoId: Kennung, drehs: [DrehMitEreignissen], plan: Plan, geraetId: Kennung) -> Dreh? {
        let kandidaten = drehs.filter {
            $0.dreh.videoId == videoId && $0.dreh.ende == nil
                && ($0.dreh.art == .teilFuerTeil || $0.dreh.art == .nachdrehen || $0.dreh.art == .dynamisch)
        }
        guard let letzter = kandidaten.max(by: { $0.dreh.nummer < $1.dreh.nummer }) else { return nil }
        let ablauf = DrehAblauf.wiederherstellen(dreh: letzter.dreh, plan: plan, geraetId: geraetId, ereignisse: letzter.ereignisse)
        return ablauf.zustand == .fertig ? nil : letzter.dreh
    }

    /// Die Auswahl, mit der ein Dreh angelegt wurde (nach einem Neustart steht sie wieder an der Pille).
    /// Ein dynamischer Dreh (DA12) hat keine Teile; seine Auswahl steht im ersten `aufnahme_start` (Bereich, „Ab hier“), sonst gilt „alles“.
    public static func auswahl(dreh: Dreh, plan: Plan, ereignisse: [Ereignis] = []) -> AufnahmeAuswahl {
        if dreh.art == .dynamisch {
            guard let erste = TakeAbleitung.gueltig(ereignisse).first(where: { $0.art == .aufnahmeStart }),
                  let bereich = erste.aufnahmeBereichId,
                  let teil = plan.alleTeile.first(where: { $0.id == bereich })?.id else { return .alles }
            return erste.aufnahmeAbHier ? .abHier(teil) : .teil(teil)
        }
        let alle = plan.alleTeile.map(\.id)
        let ids = alle.filter { dreh.teilIds.contains($0) }
        if dreh.art == .nachdrehen { return .nochmal(ids) }
        guard let erster = ids.first, let letzter = ids.last else { return .alles }
        if ids == alle { return .alles }
        if ids.count == 1 { return .teil(erster) }
        if letzter == alle.last, AufnahmeAuswahl.abHier(erster).teilIds(plan: plan) == ids { return .abHier(erster) }
        if AufnahmeAuswahl.vonBis(von: erster, bis: letzter).teilIds(plan: plan) == ids { return .vonBis(von: erster, bis: letzter) }
        return .nochmal(ids)
    }

    // MARK: Takes

    /// Die Drehs mit dem laufenden Dreh an seiner Stelle. Beide Seiten zählen: Die Steuerung kennt die neuesten Aufnahmen, die
    /// gespeicherten Daten kennen, was der Schnitt inzwischen geändert hat (Kanten, Bewertung). Ereignisse werden nur angehängt,
    /// darum ist die Vereinigung nach Kennung immer richtig; die der Steuerung stehen vorn, die übrigen dahinter.
    public static func mitLaufendem(_ drehs: [DrehMitEreignissen], laufend: DrehMitEreignissen?) -> [DrehMitEreignissen] {
        guard var laufend else { return drehs }
        let bekannt = Set(laufend.ereignisse.map(\.id))
        let gespeichert = drehs.first { $0.dreh.id == laufend.dreh.id }?.ereignisse ?? []
        laufend.ereignisse += gespeichert.filter { !bekannt.contains($0.id) }
        return drehs.filter { $0.dreh.id != laufend.dreh.id } + [laufend]
    }

    /// Die Takes je Teil, wie Timeline und Pillen sie zeigen (`TakeAbleitung`; Nummer je Teil über alle Drehs).
    /// Der Take, der gerade läuft (`stand` in der Aufnahme), zählt noch nicht: `TakeAbleitung` schließt ihn am Ende der
    /// Ereignisse als abgebrochen ab; an der Pille steht er erst, wenn Nochmal, Weiter oder Pause über ihn entschieden hat.
    public static func takes(_ drehs: [DrehMitEreignissen], laufend stand: DrehSeitenStand? = nil) -> [Kennung: [AufnahmeTakeEingabe]] {
        var alle = TakeAbleitung.takes(drehs)
        if let stand, stand.phase == .aufnahme, let teil = stand.teilId, let nummer = stand.takeNummer {
            alle.removeAll { $0.teilId == teil && $0.nummer == nummer }
        }
        return Dictionary(grouping: alle, by: \.teilId).mapValues { AufnahmeTakes.eingaben(aus: $0) }
    }

    /// Takes je Teil aus den anderen Drehs (für die Take-Nummer im neuen oder weiterlaufenden Dreh).
    public static func bisherigeTakes(_ drehs: [DrehMitEreignissen], ohne drehId: Kennung?) -> [Kennung: Int] {
        let andere = drehs.filter { $0.dreh.id != drehId }
        var zahl: [Kennung: Int] = [:]
        for take in TakeAbleitung.takes(andere) {
            zahl[take.teilId] = max(zahl[take.teilId] ?? 0, take.nummer)
        }
        return zahl
    }

    // MARK: Steuerung

    /// Die Einstellungen der Steuerung für ein Video: Sprache der Videos des Kanals (für den Zuhörer), Kürzel für die
    /// Clip-Namen (`FolgeFarbe.dateiKuerzel`; ohne Kürzel `Clipname.ohneKuerzel`, eindeutig durch die Marke des Drehs; Auftrag AS), ein iPhone = D.
    public static func einstellungen(video: Video, kanaele: [Kanal], formate: [Format], videos: [Video]) -> SteuerungsEinstellungen {
        var einstellungen = SteuerungsEinstellungen(geraet: geraetBuchstabe)
        if let kanal = kanaele.first(where: { $0.id == video.kanalId }) {
            einstellungen.sprache = kanal.spracheVideos
        }
        einstellungen.videoKuerzel = FolgeFarbe.dateiKuerzel(von: video, formate: formate, videos: videos) ?? ""
        return einstellungen
    }

    /// Die Steuerung für einen neuen Dreh. Der Schalter Ablesen/Frei der Seite gilt im ganzen Dreh (auch gegen die Angabe am
    /// Teil, Regel M9): Er steht darum von Anfang an als Ereignis im Dreh. Der Ablauf schreibt ein Umschalten nur, wenn es sich
    /// vom Startwert unterscheidet; deshalb beginnt er mit dem anderen Wert und schaltet sofort um.
    public static func steuerungAnlegen(dienst: AufnahmeDienst, dreh: Dreh, plan: Plan, textModus: DrehTextModus,
                                        drehs: [DrehMitEreignissen], einstellungen: SteuerungsEinstellungen,
                                        uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr) async throws -> DrehSteuerung {
        let anderer: DrehTextModus = textModus == .ablesen ? .frei : .ablesen
        let steuerung = await dienst.neuerDreh(dreh, plan: plan, textModus: anderer,
                                               bisherigeTakes: bisherigeTakes(drehs, ohne: dreh.id),
                                               einstellungen: einstellungen, uhrMs: uhrMs)
        try await steuerung.textModusWechseln(textModus)
        return steuerung
    }

    // MARK: Dreh mit Kameras (Auftrag E07)

    /// Ob der Dreh die gekoppelten Kameras mitnimmt: Dieses iPhone ist die Regie der Seite „Geräte“ und kennt mindestens eine
    /// Kamera (im Gedächtnis, Rolle Kamera). Sonst dreht es allein.
    public static func mitKameras(istRegie: Bool, gedaechtnis: [Geraet]) -> Bool {
        istRegie && gedaechtnis.contains { $0.rolle == .kamera }
    }

    /// `vorbereiten` für die Kameras: Kürzel des Videos und Nummer des Drehs (`L02`); hat das Video kein gültiges Kürzel, heißen
    /// die Clips nach dem Tag des Drehs (`FreiClipname`), damit auch dann jede Kamera einen eindeutigen Namen bilden kann.
    public static func vorbereiten(dreh: Dreh, einstellungen: SteuerungsEinstellungen, videoArt: VideoArt,
                                   zeitzone: TimeZone = Takt.standardZeitzone) -> DrehVorbereiten {
        if let v = DrehVorbereiten(videoKuerzel: einstellungen.videoKuerzel, drehNummer: dreh.nummer, drehId: dreh.id,
                                   videoArt: videoArt) {
            return v
        }
        return DrehVorbereiten(freiTag: Kalendertag(zeitpunkt: dreh.start, zeitzone: zeitzone), drehId: dreh.id,
                               videoArt: videoArt)
    }

    /// Die Kopplungs-Steuerung für einen neuen Dreh mit den Kameras (Text-Modus wie bei `steuerungAnlegen` für ein iPhone).
    /// - Parameters:
    ///   - leitung: der Zweig der Leitung für den Dreh (`GeraeteRegie.drehBeginnen`).
    ///   - name: Name dieses iPhones in der Geräte-Liste.
    ///   - gedaechtnis: die gemerkten Geräte (Buchstabe, Platz).
    public static func steuerungAnlegen(dienst: AufnahmeDienst, dreh: Dreh, plan: Plan, textModus: DrehTextModus,
                                        drehs: [DrehMitEreignissen], einstellungen: SteuerungsEinstellungen,
                                        mitKameras leitung: any Leitung, videoArt: VideoArt, name: String,
                                        gedaechtnis: [Geraet],
                                        uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                                        bildSenke: KopplungsSteuerung.BildSenke? = nil) async throws -> KopplungsSteuerung {
        let anderer: DrehTextModus = textModus == .ablesen ? .frei : .ablesen
        let kopplung = await dienst.neuerDreh(
            dreh, plan: plan, mitKameras: leitung,
            vorbereiten: vorbereiten(dreh: dreh, einstellungen: einstellungen, videoArt: videoArt),
            name: name, gedaechtnis: gedaechtnis, textModus: anderer, bisherigeTakes: bisherigeTakes(drehs, ohne: dreh.id),
            einstellungen: einstellungen, uhrMs: uhrMs, bildSenke: bildSenke)
        try await kopplung.steuerung().textModusWechseln(textModus)
        try await kopplung.starten()
        return kopplung
    }

    /// Die Kopplungs-Steuerung des Drehs mit Kameras, der nach App-Ende oder Absturz der Regie weiterläuft (Phase Pause; die
    /// Kameras melden sich neu und bekommen den Stand).
    public static func steuerungWiederaufnehmen(dienst: AufnahmeDienst, dreh: Dreh, plan: Plan, drehs: [DrehMitEreignissen],
                                                einstellungen: SteuerungsEinstellungen, mitKameras leitung: any Leitung,
                                                videoArt: VideoArt, name: String, gedaechtnis: [Geraet],
                                                uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                                                bildSenke: KopplungsSteuerung.BildSenke? = nil)
        async throws -> KopplungsSteuerung {
        let kopplung = try await dienst.wiederaufnehmen(
            dreh, plan: plan, mitKameras: leitung,
            vorbereiten: vorbereiten(dreh: dreh, einstellungen: einstellungen, videoArt: videoArt),
            name: name, gedaechtnis: gedaechtnis, bisherigeTakes: bisherigeTakes(drehs, ohne: dreh.id),
            einstellungen: einstellungen, uhrMs: uhrMs, bildSenke: bildSenke)
        try await kopplung.starten()
        return kopplung
    }

    /// Führt einen Befehl an der Kopplungs-Steuerung aus: wie beim iPhone allein, die Kameras folgen (Start, Pause, Ende).
    public static func ausfuehren(_ befehl: DrehBefehl, an kopplung: KopplungsSteuerung) async throws {
        switch befehl {
        case .starten: _ = try await kopplung.teilStarten()
        case .countdownAbbrechen: await kopplung.countdownAbbrechen()
        case .pause: _ = try await kopplung.pause()
        case .nochmal: _ = try await kopplung.nochmal()
        case .weiter: _ = try await kopplung.weiter()
        case .neuerDreh, .schliessen, .keiner: break
        }
    }

    /// So lange wartet ein neuer Dreh mit Kameras höchstens darauf, dass alle gekoppelten Kameras erreichbar sind.
    public static let kamerasWartenMs = 5000

    /// Was nach dem Anlegen eines Drehs mit Kameras geschieht (die Seite fragt alle 250 ms): Sind alle Kameras erreichbar,
    /// startet der Dreh von selbst (`.starten`, wie beim iPhone allein). Fehlt nach `kamerasWartenMs` noch eine, bleibt der
    /// Dreh bereit (`.keiner`): Die Seite zeigt „B nicht erreichbar“, Start tippt der Nutzer selbst. nil = weiter warten.
    public static func nachAnlegen(alleErreichbar: Bool, gewartetMs: Int) -> DrehBefehl? {
        if alleErreichbar { return .starten }
        return gewartetMs >= kamerasWartenMs ? .keiner : nil
    }

    /// So lange wartet „Dreh beenden“ mit Kameras höchstens darauf, dass alle `ende` quittiert haben
    /// (`KopplungsSteuerung.alleBeendet`), bevor die Seite die Leitung abgibt.
    public static let endeWartenMs = 10_000

    /// „Dreh beenden“ mit Kameras: wie beim iPhone allein, die Kameras bekommen `ende`.
    public static func beenden(_ kopplung: KopplungsSteuerung) async {
        await kopplung.countdownAbbrechen()
        for _ in 0..<3 {
            let phase = await kopplung.ansicht().drehen.phase
            guard phase == .aufnahme || phase == .nachlauf || phase == .pause else { break }
            do { _ = try await kopplung.fertig() } catch { break }
        }
        // `ende` an die Kameras geht mit dem nächsten Abgleich (die Regie-Aufnahme ist zu).
        await kopplung.tick()
    }

    /// Die Seite der Kamera des Live-Bilds: der Buchstabe, den die Seite antippt, als Kennung des Geräts; nil = keins mit dem Buchstaben.
    public static func kennung(_ buchstabe: KameraBuchstabe, in ansicht: KopplungsAnsicht) -> Kennung? {
        ansicht.geraete.first { $0.buchstabe == buchstabe }?.id
    }

    /// Die Steuerung des Drehs, der nach App-Ende oder Absturz weiterläuft (offene Aufnahme wird beendet, Phase Pause).
    public static func steuerungWiederaufnehmen(dienst: AufnahmeDienst, dreh: Dreh, plan: Plan, drehs: [DrehMitEreignissen],
                                                einstellungen: SteuerungsEinstellungen,
                                                uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr)
        async throws -> DrehSteuerung {
        try await dienst.wiederaufnehmen(dreh, plan: plan, bisherigeTakes: bisherigeTakes(drehs, ohne: dreh.id),
                                         einstellungen: einstellungen, uhrMs: uhrMs)
    }

    /// Was ein Knopf in dieser Phase tut. `phase` nil: Es gibt noch keine Steuerung (vor dem ersten Start).
    /// Nach dem Durchlauf (fertig) stehen „Von vorn · Nochmal · Weiter“ (`AufnahmeDurchlauf.knoepfe`): Von vorn und Nochmal
    /// legen einen neuen Dreh an (alles oder die schlechten Teile; die Seite stellt die Auswahl ein), Weiter schließt die Seite.
    /// „Von vorn“ im Nachlauf beendet den Dreh und legt gleich einen neuen an.
    public static func befehl(knopf: AufnahmeKnopf, phase: SteuerungsPhase?) -> DrehBefehl {
        guard let phase else { return knopf == .start ? .neuerDreh : .keiner }
        switch (knopf, phase) {
        case (.start, .fertig): return .neuerDreh
        case (.start, .bereit), (.start, .pause): return .starten
        case (.stopp, .countdown): return .countdownAbbrechen
        case (.stopp, .aufnahme): return .pause
        case (.nochmal, .aufnahme), (.nochmal, .nachlauf): return .nochmal
        case (.nochmal, .fertig): return .neuerDreh
        case (.vonVorn, .nachlauf), (.vonVorn, .fertig): return .neuerDreh
        case (.weiter, .aufnahme), (.weiter, .nachlauf): return .weiter
        case (.weiter, .fertig): return .schliessen
        default: return .keiner
        }
    }

    /// Führt einen Befehl an der Steuerung aus (`neuerDreh`, `schliessen` und `keiner` tun hier nichts: das macht die Seite).
    public static func ausfuehren(_ befehl: DrehBefehl, an steuerung: DrehSteuerung) async throws {
        switch befehl {
        case .starten: _ = try await steuerung.teilStarten()
        case .countdownAbbrechen: await steuerung.countdownAbbrechen()
        case .pause: _ = try await steuerung.pause()
        case .nochmal: _ = try await steuerung.nochmal()
        case .weiter: _ = try await steuerung.weiter()
        case .neuerDreh, .schliessen, .keiner: break
        }
    }

    /// „Dreh beenden“: Countdown ab, laufender Take abgebrochen, Aufnahme zu, Dreh fertig. Danach trägt die Seite das Ende
    /// in den Dreh ein (`Dreh.ende`), damit er nach einem Neustart nicht wieder aufgeht.
    public static func beenden(_ steuerung: DrehSteuerung) async {
        await steuerung.countdownAbbrechen()
        // Höchstens drei Schritte: Aufnahme oder Nachlauf → Pause → fertig.
        for _ in 0..<3 {
            let phase = await steuerung.ansicht().phase
            guard phase == .aufnahme || phase == .nachlauf || phase == .pause else { return }
            do { _ = try await steuerung.fertig() } catch { return }
        }
    }

    /// Auftrag WG: App-Wechsel, Sperren, Anruf (und Schließen ohne Kameras): Was läuft, endet so, dass das Gedrehte gesichert ist –
    /// Countdown ab, Take angehalten, Nachlauf zu – wie mit dem Stopp-Knopf (`FilmLeiste.befehl(.stopp, …)`). Anders als `beenden`
    /// bleibt der Dreh offen: Danach dreht man weiter. Wartet auf keinen Takt (im Hintergrund tickt keiner mehr).
    public static func sichern(_ steuerung: DrehSteuerung) async {
        // Höchstens drei Schritte: Countdown oder Aufnahme → (Nachlauf) → angehalten.
        for _ in 0..<3 {
            let phase = await steuerung.ansicht().phase
            guard FilmLeiste.laeuft(phase) else { return }
            do {
                switch FilmLeiste.befehl(.stopp, phase: phase) {
                case .steuerung(let befehl): try await ausfuehren(befehl, an: steuerung)
                case .nachlaufBeenden: _ = try await steuerung.fertig()
                default: return
                }
            } catch {
                return
            }
        }
    }

    /// Die Kamera (vorn/hinten) lässt sich vor jeder Aufnahme wechseln, auch zwischen zwei Takes (Nachtrag 3 zu FP): Seit KE
    /// tauscht der Wechsel nur den Bild-Eingang. Nicht vom Countdown bis zum Ende des Nachlaufs (`kameraBlattAufnahme`).
    public static func kameraWechselMoeglich(phase: SteuerungsPhase?) -> Bool {
        !kameraBlattAufnahme(phase: phase)
    }

    /// Auftrag KE: Das Kamera-Blatt zeigt „während der Aufnahme“ (nur, was sie nicht beendet), sobald der Countdown läuft und
    /// bis der Nachlauf vorbei ist: Ein Formatwechsel in dieser Zeit würde die Aufnahme beenden oder ihren Start verzögern.
    public static func kameraBlattAufnahme(phase: SteuerungsPhase?) -> Bool {
        switch phase {
        case .countdown, .aufnahme, .nachlauf: return true
        case .bereit, .pause, .fertig, .alleBestaetigen, nil: return false
        }
    }

    // MARK: Texte

    /// Die Auswahl enthält nur B-Roll (oder nichts): Es gibt keinen Dreh (`drehAnlegen` liefert nil).
    public static let nichtsZuDrehen = "In dieser Auswahl wird nichts vor der Kamera gedreht."
    /// Der neue Dreh ließ sich auf dem Gerät nicht speichern.
    public static let nichtGespeichert = "Der Dreh ließ sich nicht speichern."
    /// Die Wörter der drei Schriftgrößen im Menü „Optionen“ (Stufe 0, 1, 2).
    public static let schriftWorte = ["klein", "mittel", "groß"]

    /// Das Wort für die Kamera im Menü „Optionen“.
    public static func kameraWort(_ seite: KameraSeite) -> String {
        switch seite {
        case .vorn: return "Vorne"
        case .hinten: return "Hinten"
        }
    }

    /// Der Satz über den Knöpfen vor dem Start: ein Fehler hat Vorrang, sonst der Hinweis der Steuerung (z. B. nach einem
    /// Neustart); nil = keiner.
    public static func meldung(fehler: String?, stand: DrehSeitenStand?) -> String? {
        if let fehler, !fehler.isEmpty { return fehler }
        return stand?.hinweis
    }

    // MARK: Ansicht

    /// Alles, was die Aufnahme-Seite zeigt, für ein iPhone allein (Regie und einzige Kamera).
    public static func aufnahmeAnsicht(stand: DrehSeitenStand, zustand: GeraetZustand?, saetze: [String]) -> AufnahmeAnsicht {
        let nimmtAuf = stand.phase == .aufnahme || stand.phase == .nachlauf
        let geraet = AufnahmeGeraet(buchstabe: geraetBuchstabe, name: "Dieses iPhone", istRegie: true,
                                    stand: nimmtAuf ? .nimmtAuf : .bereit, zustand: zustand, bildGewaehlt: true)
        return AufnahmeAnsicht.bauen(
            phase: stand.phase, teilNummer: stand.teilNummer, takeNummer: stand.takeNummer, zeitText: stand.zeitText,
            countdownRestMs: stand.countdownRestMs, satz: stand.satz, saetze: saetze, vonVornMoeglich: false,
            bilanzText: stand.bilanzText, geraete: [geraet], gewaehlt: geraetBuchstabe)
    }

    /// Die Sätze des Teils, der dran ist, wenn er als Text gezeigt wird; sonst keine.
    public static func saetze(stand: DrehSeitenStand, plan: Plan) -> [String] {
        guard let id = stand.teilId, let teil = plan.alleTeile.first(where: { $0.id == id }) else { return [] }
        return PlanRechnung.gezeigt(teil, schalter: stand.textModus) == .text ? teil.text : []
    }

    /// Wo der Zeiger der Timeline steht: am Satz, der dran ist, sonst am Anfang des Teils; nil ohne Teil.
    public static func zeigerMs(stand: DrehSeitenStand, plan: Plan, tempo: Int?) -> Int? {
        guard let id = stand.teilId else { return nil }
        if let satz = stand.satz {
            let timeline = AufnahmeTimelineBau.bauen(plan: plan, tempo: tempo, zeigerMs: 0)
            let stueckId = id.text + "-" + String(satz)
            let saetze = timeline.ebenen.first { $0.art == .satz }?.stuecke ?? []
            if let stueck = saetze.first(where: { $0.id == stueckId }) { return stueck.vonMs }
        }
        return AufnahmeTimelineBau.anfangMs(teil: id, plan: plan, tempo: tempo)
    }
}
