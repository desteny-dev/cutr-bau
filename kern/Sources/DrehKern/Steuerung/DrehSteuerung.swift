import Foundation

// Auftrag VK2: die Dreh-Steuerung für ein iPhone. Sie führt Kamera und Zuhörer (Schnittstellen aus VG1, Test-Fassungen
// im Kern) und den `DrehAblauf` (FDA) zusammen. Alle Regeln, die der Ablauf schon hat (Doppeltipp, Rückgängig, Nachlauf,
// Wiederherstellen), stehen weiter nur dort; die Steuerung ruft sie auf.
//
// Zeit: Die Dreh-Zeit ist die gleichmäßige Uhr des Geräts in ms ab dem Ende des ersten Countdowns (der erste
// Aufnahme-Start hat 0). Die Uhr ist einsetzbar (`uhrMs`); es gibt kein Warten und keine eigene Zeitschleife: Wer die
// Steuerung bedient (die App, ein Test), ruft `tick()` regelmäßig auf. So ist jeder Test genau.
//
// Ereignisse: Jeder Befehl gibt die neuen Ereignisse zurück und reicht sie an die `senke` weiter (die App hängt sie
// an die Ereignis-Datei an, `EreignisDatei.anhaengen`). Ereignisse, die von selbst entstehen (Wort, Abbruch der
// Kamera), kommen nur über die `senke` und über den Rückgabewert der aufrufenden Methode.

public actor DrehSteuerung {
    /// Nimmt neue Ereignisse entgegen, sobald sie entstanden sind (vor dem Start oder Stopp der Kamera).
    public typealias Senke = @Sendable ([Ereignis]) async -> Void
    /// Nimmt das Transkript eines Clips entgegen, sobald der Clip zu Ende ist (Auftrag VK7). Jeder Clip liefert genau
    /// eines, auch ohne gehörte Wörter. Die App legt es in die Transkript-Datei; `clipId` ersetzt sie durch die
    /// Kennung des Clips, den sie angelegt hat.
    public typealias TranskriptSenke = @Sendable (Transkript) async -> Void
    /// Auftrag AF: Nimmt zu einem Clip, der gerade endete, die Dreh-Zeit seines ersten Bildes entgegen (kommt nach `Kamera.stoppen`).
    public typealias ClipZeitSenke = @Sendable (KameraClip, Int) async -> Void

    /// Die Uhr im Betrieb: Millisekunden seit Start des Geräts, gleichmäßig.
    public static let echteUhr: @Sendable () -> Int = {
        Int((ProcessInfo.processInfo.systemUptime * 1000).rounded())
    }

    private var plan: Plan
    private let kamera: any Kamera
    private let zuhoerer: any Zuhoerer
    private let einstellungen: SteuerungsEinstellungen
    private let uhrMs: @Sendable () -> Int
    private let senke: Senke?
    private let transkriptSenke: TranskriptSenke?
    private let clipZeitSenke: ClipZeitSenke?
    /// Nummer jedes Teils zum Anzeigen, in der Reihenfolge von `ablauf.teile` (Stelle im ganzen Plan ab 1).
    private var teilNummern: [Int]

    private var ablauf: DrehAblauf
    private var mitlesen: Mitlesen
    /// Die Texte, gegen die gerade gehört wird (hängen vom Schalter ab, FP1 M9).
    private var teileText: [TeilText]
    private var stelleGemerkt: Stelle?
    /// Stand der Uhr bei Dreh-Zeit 0; nil vor dem ersten Start.
    private var nullUhrMs: Int?
    private var countdown: (endeUhrMs: Int, art: DrehEingabe, start: DynamischerStart?)?
    /// Die Kamera wird gerade gestartet oder gestoppt: andere Befehle warten nicht, sie gehen nicht.
    private var kameraArbeit = false
    /// WG: Die Kamera startet gerade (nur in `beginnen`).
    private var kameraStartet = false
    private var hinweisText: String?
    /// WG: Ein Abbruch der Kamera (Anruf, Sperren, andere App), der kam, während die Kamera gerade startete. Er wird nicht
    /// verworfen, sondern gilt, sobald der Start durch ist: Sonst liefe die Aufnahme weiter, obwohl die Kamera schon aus ist.
    private var abbruchWartet: KameraAbbruch?
    private var speicherWarnung: String?
    private var clips: [KameraClip] = []
    private var abbruchAufgabe: Task<Void, Never>?
    private var zuhoerAufgabe: Task<Void, Never>?
    /// Zählt die Aufnahmen; ein Wort gehört immer zur Aufnahme, in der es gehört wurde.
    private var lauf = 0
    /// G1: Die laufende Aufnahme wurde schon angehalten (ein Zuhörer, der erst danach fertig startet, hört gleich auf).
    private var zuhoererAngehalten = false
    /// Dreh-Zeit, zu der der laufende Clip begann (die Wörter des Zuhörers zählen ab dort).
    private var clipStartMs = 0
    private var gehoertZahl = 0
    /// Jedes gehörte Wort je Clip (Nummer des Clips ab 1, Zeit ab Anfang des Clips), für die Zuordnung nach „Fertig“.
    private var woerterJeClip: [Int: [Wort]]
    /// Nummer (ab 1) des Clips, der gerade aufgenommen wird.
    private var clipNummer = 0
    /// Dynamischer Dreh (DA10): die laufende Erkennung der Aufnahme, die gerade läuft (nil sonst).
    private var erkennung: LaufendeErkennung?
    /// Nummer der Aufnahme, zu der `erkennung` gehört (anders als `clipNummer` bleibt sie bis zum End-Durchgang).
    private var erkennungClip = 0
    /// Ablesen/Frei beim Start der Aufnahme (für das Neuaufbauen der Erkennung).
    private var erkennungModus: DrehTextModus = .ablesen
    /// Der Schalter „Erkennung“; er gilt ab dem nächsten Start einer Aufnahme (`aufnahme_start.erkennung`).
    private var erkennungAn: Bool

    /// Womit eine Aufnahme des dynamischen Drehs beginnt: Bereich (wahlweise) und „Ab hier“.
    private struct DynamischerStart: Sendable {
        var bereichId: Kennung?
        var abHier: Bool
        /// FS1: die Aufnahme-Spanne (`AufnahmeSpanne.start`); nil = ohne Angabe.
        var bisBereichId: Kennung? = nil
        var vonSatz: Int? = nil
        var bisSatz: Int? = nil
    }

    /// Auftrag DA12: der Start der ersten Aufnahme, wie die Seite ihn gewählt hat; nil = das ganze Video.
    private var gewaehlterStart: DynamischerStart?

    /// Auftrag FS1: die Aufnahme-Spanne der Film-Seite. Ist sie gesetzt, dreht jede Aufnahme genau sie (statt Auswahl oder Zeiger).
    private var spanne: SpannenStart?

    /// - Parameters:
    ///   - ablauf: ein neuer `DrehAblauf` oder ein wiederhergestellter (`wiederaufnehmen`).
    ///   - nullUhrMs: Uhr bei Dreh-Zeit 0 (nur nach einem Neustart; sonst nil).
    ///   - transkripte: die Transkripte der Clips, die schon fertig waren (nur nach einem Neustart); das erste gehört
    ///     zum ersten Clip, das zweite zum zweiten usw.
    ///   - transkriptSenke: bekommt das Transkript jedes Clips, wenn er endet.
    ///   - clipZeitSenke: bekommt zu jedem Clip die Dreh-Zeit seines ersten Bildes, wenn die Kamera sie kennt (Auftrag AF).
    public init(ablauf: DrehAblauf, plan: Plan, kamera: any Kamera, zuhoerer: any Zuhoerer,
                einstellungen: SteuerungsEinstellungen = SteuerungsEinstellungen(),
                uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                senke: Senke? = nil, nullUhrMs: Int? = nil, hinweis: String? = nil,
                transkripte: [Transkript] = [], transkriptSenke: TranskriptSenke? = nil, clipZeitSenke: ClipZeitSenke? = nil) {
        self.hinweisText = hinweis
        self.clipZeitSenke = clipZeitSenke
        self.transkriptSenke = transkriptSenke
        self.erkennungAn = einstellungen.erkennung
        self.woerterJeClip = Self.woerterNachClip(transkripte)
        self.plan = plan
        self.kamera = kamera
        self.zuhoerer = zuhoerer
        self.einstellungen = einstellungen
        self.uhrMs = uhrMs
        self.senke = senke
        self.nullUhrMs = nullUhrMs
        self.ablauf = ablauf
        let texte = Self.texte(plan: plan, ablauf: ablauf)
        self.teileText = texte
        self.teilNummern = texte.map { $0.nummer }
        self.mitlesen = Mitlesen(teile: texte, sprache: einstellungen.sprache, startTeil: ablauf.teilIndex ?? 0)
    }

    /// Ein neuer Dreh.
    public static func neu(dreh: Dreh, plan: Plan, geraetId: Kennung, kamera: any Kamera, zuhoerer: any Zuhoerer,
                           textModus: DrehTextModus = .ablesen, bisherigeTakes: [Kennung: Int] = [:],
                           einstellungen: SteuerungsEinstellungen = SteuerungsEinstellungen(),
                           uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                           senke: Senke? = nil, transkriptSenke: TranskriptSenke? = nil,
                           clipZeitSenke: ClipZeitSenke? = nil) -> DrehSteuerung {
        let ablauf = DrehAblauf(dreh: dreh, plan: plan, geraetId: geraetId, textModus: textModus,
                                bisherigeTakes: bisherigeTakes)
        return DrehSteuerung(ablauf: ablauf, plan: plan, kamera: kamera, zuhoerer: zuhoerer,
                             einstellungen: einstellungen, uhrMs: uhrMs, senke: senke, transkriptSenke: transkriptSenke,
                             clipZeitSenke: clipZeitSenke)
    }

    /// Nach App-Ende oder Absturz: stellt den Stand aus dem Dreh und seinen Ereignissen her (`DrehAblauf.wiederherstellen`)
    /// und beendet eine offene Aufnahme am letzten Knopf (`offeneAufnahmeBeenden`). Lief der Dreh, ist er danach in
    /// Pause; im Nachlauf bleibt er fertig; ein Dreh, der fertig war, bleibt fertig („In einem durch“: Alles bestätigen).
    /// Die Dreh-Zeit läuft vom letzten Ereignis weiter (die Zeit, in der die App aus war, zählt nicht).
    /// `neueEreignisse`: die der Aufrufer an die Ereignis-Datei anhängt (die `senke` bekommt sie nicht).
    /// `transkripte`: die Transkripte der fertigen Clips, in der Reihenfolge der Clips (Auftrag VK7). „In einem durch“,
    /// das fertig war, bekommt daraus seine Vorschläge wieder: neu gerechnet, nicht gespeichert. Fehlen die Transkripte,
    /// kommen die Vorschläge nur aus den Knöpfen (`ohne_stimme`).
    /// `filmEndeMs` (Auftrag AF): Dreh-Zeit, zu der die Datei der offenen Aufnahme endet, wenn bekannt (nur dynamischer Dreh): Bis
    /// dahin ist wirklich gefilmt.
    public static func wiederaufnehmen(dreh: Dreh, plan: Plan, geraetId: Kennung, ereignisse: [Ereignis],
                                       kamera: any Kamera, zuhoerer: any Zuhoerer,
                                       textModus: DrehTextModus = .ablesen, bisherigeTakes: [Kennung: Int] = [:],
                                       einstellungen: SteuerungsEinstellungen = SteuerungsEinstellungen(),
                                       uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                                       senke: Senke? = nil, transkripte: [Transkript] = [],
                                       transkriptSenke: TranskriptSenke? = nil, clipZeitSenke: ClipZeitSenke? = nil,
                                       filmEndeMs: Int = 0)
        -> (steuerung: DrehSteuerung, neueEreignisse: [Ereignis]) {
        var ablauf = DrehAblauf.wiederherstellen(dreh: dreh, plan: plan, geraetId: geraetId, ereignisse: ereignisse,
                                                 textModus: textModus, bisherigeTakes: bisherigeTakes)
        let neu: [Ereignis]
        if ablauf.dreh.art == .dynamisch {
            // Dynamischer Dreh (DA10): die offene Aufnahme endet nach dem letzten Wort, und jede Aufnahme ohne Ergebnis bekommt es nachgetragen.
            neu = DrehErkennung.nachholen(&ablauf, plan: plan, modus: textModus, sprache: einstellungen.sprache,
                                          woerterJeClip: Self.woerterNachClip(transkripte), filmEndeMs: filmEndeMs)
        } else {
            neu = ablauf.offeneAufnahmeBeenden()
        }
        Self.zuordnungErgaenzen(&ablauf, plan: plan, einstellungen: einstellungen,
                                woerterJeClip: Self.woerterNachClip(transkripte))
        let letzteMs = ablauf.ereignisse.map { $0.zeitMs }.max()
        let null: Int? = letzteMs.map { uhrMs() - $0 }
        let steuerung = DrehSteuerung(ablauf: ablauf, plan: plan, kamera: kamera, zuhoerer: zuhoerer,
                                      einstellungen: einstellungen, uhrMs: uhrMs, senke: senke, nullUhrMs: null,
                                      hinweis: neu.isEmpty ? nil : SteuerungsSaetze.neuGestartet,
                                      transkripte: transkripte, transkriptSenke: transkriptSenke,
                                      clipZeitSenke: clipZeitSenke)
        return (steuerung, neu)
    }

    // MARK: - Lesen

    /// Alles, was die Seite zeigt.
    public func ansicht() -> SteuerungsAnsicht {
        let jetzt = jetztMs()
        let idx = ablauf.teilIndex
        let teil: Teil? = ablauf.aktuellerTeil.flatMap { id in plan.alleTeile.first { $0.id == id } }
        let bilanz = Bilanz.berechnen(plan: plan, drehs: [ablauf.mitEreignissen])
        var satz: Int?
        var satzZahl = 0
        if let i = idx, teileText.indices.contains(i) {
            satzZahl = teileText[i].saetze.count
            if satzZahl > 0 {
                satz = 0
                if let s = stelleJetzt(zeitMs: jetzt)?.imText, s.teil == i { satz = s.satz }
            }
        }
        var rueckgaengig: Int?
        if let bis = ablauf.rueckgaengigBisMs, jetzt <= bis { rueckgaengig = bis - jetzt }
        var nachlauf: Int?
        if ablauf.aufnahmeOffen, let bis = ablauf.nachlaufBisMs { nachlauf = max(0, bis - jetzt) }
        var countdownRest: Int?
        if let c = countdown { countdownRest = max(0, c.endeUhrMs - uhrMs()) }
        let schalter = Self.schalter(ablauf.ereignisse)
        let inEinemDurch = ablauf.dreh.art == .inEinemDurch
        let zeigt: DrehAnzeige? = teil.map { PlanRechnung.gezeigt($0, schalter: schalter) }
        var nummer: Int?
        if let i = idx, teilNummern.indices.contains(i) { nummer = teilNummern[i] }
        return SteuerungsAnsicht(
            phase: phase(),
            textModus: ablauf.textModus,
            teilId: ablauf.aktuellerTeil,
            teilNummer: nummer,
            teilZahl: ablauf.teile.count,
            satz: satz,
            satzZahl: satzZahl,
            zeigt: zeigt,
            stelle: stelleJetzt(zeitMs: jetzt),
            takeNummer: ablauf.aktuelleTakeNummer,
            zeitMs: jetzt,
            zeitText: DauerText.uhr(ms: jetzt),
            countdownRestMs: countdownRest,
            rueckgaengigRestMs: rueckgaengig,
            nachlaufRestMs: nachlauf,
            aufnahmeLaeuft: ablauf.aufnahmeOffen,
            clipZahl: ablauf.ereignisse.filter { $0.art == .aufnahmeStart }.count,
            bilanz: bilanz,
            bilanzText: bilanz.text,
            hinweis: hinweisText ?? speicherWarnung,
            durchlauf: ablauf.durchlauf,
            bereichText: inEinemDurch ? DrehBereich.bereichText(nummern: teilNummern) : "",
            vonVornMoeglich: vonVornMoeglich())
    }

    /// „Von vorn“ geht: „In einem durch“, die Aufnahme läuft oder der Dreh ist in der Pause (ohne Countdown).
    private func vonVornMoeglich() -> Bool {
        guard ablauf.dreh.art == .inEinemDurch, !ablauf.teile.isEmpty, countdown == nil else { return false }
        return ablauf.zustand == .laeuft || ablauf.zustand == .pause
    }

    /// So wird dieser Teil jetzt gezeigt (FP1 M9): Hat der Schalter Ablesen/Frei im Dreh einen Wert, gewinnt er;
    /// sonst gilt die Angabe am Teil. Eine Funktion für die Seiten und den Text-Abgleich (`PlanRechnung.gezeigt`).
    public func gezeigt(teil id: Kennung) -> DrehAnzeige? {
        guard let teil = plan.alleTeile.first(where: { $0.id == id }) else { return nil }
        return PlanRechnung.gezeigt(teil, schalter: Self.schalter(ablauf.ereignisse))
    }

    /// Der Schalter Ablesen/Frei, wenn er im Dreh umgeschaltet wurde; sonst nil (dann gilt die Angabe am Teil).
    public func schalterImDreh() -> DrehTextModus? {
        Self.schalter(ablauf.ereignisse)
    }

    /// Alle Ereignisse dieses Drehs bisher.
    public func ereignisse() -> [Ereignis] {
        ablauf.ereignisse
    }

    /// Der Ablauf (Zustand, Zuordnung …) zum Weiterreichen an die Nachbearbeitung („In einem durch“).
    public func ablaufStand() -> DrehAblauf {
        ablauf
    }

    /// Die fertigen Clips der Kamera, in der Reihenfolge ihres Entstehens.
    public func abgeschlosseneClips() -> [KameraClip] {
        clips
    }

    /// Wie viele Wörter der Zuhörer in diesem Dreh geliefert hat (für Tests und die Probe).
    public func gehoerteWoerter() -> Int {
        gehoertZahl
    }

    // MARK: - Befehle

    /// Teil starten: Der Countdown beginnt (`SteuerungsEinstellungen.countdownMs`); danach geht die Kamera an
    /// (`tick()` erledigt das). Aus „bereit“ beginnt der Dreh, aus der Pause geht er weiter (beim selben Teil).
    @discardableResult
    public func teilStarten() async throws -> [Ereignis] {
        try frei()
        guard countdown == nil else { throw SteuerungsFehler.countdownLaeuft }
        let art: DrehEingabe
        switch ablauf.zustand {
        case .bereit: art = .starten
        case .pause: art = .fortsetzen
        case .laeuft, .fertig: throw DrehFehler.nichtMoeglich(ablauf.zustand)
        }
        // Der dynamische Dreh hat keine Teile: sein Start kennt nur den Bereich (`dynamischerStart`).
        let dynamisch = ablauf.dreh.art == .dynamisch
        if !dynamisch { guard !ablauf.teile.isEmpty else { throw DrehFehler.keineTeile } }
        hinweisText = nil
        countdown = (endeUhrMs: uhrMs() + max(0, einstellungen.countdownMs), art: art,
                     start: dynamisch ? dynamischerStart() : nil)
        if einstellungen.countdownMs <= 0 {
            return await beginnen()
        }
        return []
    }

    /// Der Countdown wird abgebrochen, bevor die Kamera angeht.
    public func countdownAbbrechen() {
        countdown = nil
    }

    /// Auftrag VK3: Die Regie legt fest, wo ihre Dreh-Zeit 0 liegt (Uhr dieser Steuerung, in ms), damit die Dreh-Zeit der
    /// Steuerung und die der Kopplung (`RegieAblauf.regieNullMs`) dieselbe ist. Vor dem ersten Start und nach einem
    /// Neustart der App; sonst nicht.
    func nullUhrSetzen(_ uhrMs: Int) {
        nullUhrMs = uhrMs
    }

    /// „Nochmal“: der Take endet ohne Wertung (nochmal), ein neuer beginnt im selben Teil.
    @discardableResult
    public func nochmal() async throws -> [Ereignis] {
        if ablauf.dreh.art == .dynamisch { return try await tippen(.nochmal, ziel: nil) }
        return try await befehl(.nochmal)
    }

    /// „Weiter“ (auch der Doppeltipp): Der Take ist gut, der nächste Teil beginnt. Nach dem letzten Teil ist der Dreh
    /// fertig, und die Kamera läuft bis zum Ende der Rückgängig-Frist (5 s) weiter. Ein zweites Weiter binnen
    /// `DrehAblauf.doppeltippMs` wird verschluckt (keine Ereignisse).
    @discardableResult
    public func weiter() async throws -> [Ereignis] {
        if ablauf.dreh.art == .dynamisch { return try await tippen(.weiter, ziel: nil) }
        return try await befehl(.weiter)
    }

    /// „Von vorn“ (nur „In einem durch“, nur während die Aufnahme läuft oder in der Pause): Der Bereich beginnt wieder
    /// beim ersten Teil, die Kamera läuft weiter (derselbe Clip). Der Durchlauf zählt einen weiter, das Mitlesen
    /// beginnt wieder beim ersten Satz. In der Pause geht es mit „Fortsetzen“ beim ersten Teil weiter. Bei „Teil für
    /// Teil“ gibt es `SteuerungsFehler.vonVornNurInEinemDurch`.
    @discardableResult
    public func vonVorn() async throws -> [Ereignis] {
        guard ablauf.dreh.art == .inEinemDurch else { throw SteuerungsFehler.vonVornNurInEinemDurch }
        return try await befehl(.vonVorn)
    }

    /// „Merken“: eine Marke an dieser Stelle.
    @discardableResult
    public func merken() async throws -> [Ereignis] { try await befehl(.merken) }

    /// Macht das letzte Weiter rückgängig (bis 5 s danach, auch im Nachlauf: dann läuft derselbe Clip weiter).
    @discardableResult
    public func rueckgaengig() async throws -> [Ereignis] { try await befehl(.rueckgaengig) }

    /// Pause: Der Take ist abgebrochen, die Kamera stoppt.
    @discardableResult
    public func pause() async throws -> [Ereignis] { try await befehl(.pause) }

    /// Schaltet Ablesen/Frei um. Der Text, gegen den gehört wird, ändert sich mit (FP1 M9).
    @discardableResult
    public func textModusWechseln(_ modus: DrehTextModus) async throws -> [Ereignis] {
        try await befehl(.textModus(modus))
    }

    /// „Fertig“: Der Take ist abgebrochen, die Aufnahme endet. In der Pause ist der Dreh danach fertig. Im Nachlauf
    /// endet die Aufnahme sofort (`nachlaufBeenden`), die Kamera stoppt; Rückgängig geht danach nicht mehr, weil
    /// der Ablauf mit dem Aufnahme-Ende das letzte Weiter vergisst.
    @discardableResult
    public func fertig() async throws -> [Ereignis] {
        if ablauf.zustand == .fertig, ablauf.aufnahmeOffen {
            try frei()
            return await nachlaufAbschliessen()
        }
        return try await befehl(.fertig)
    }

    /// Die Vorschläge der Zuordnung mit ihren Gründen („abdeckung_niedrig“, `ohne_stimme` …), frisch gerechnet aus den
    /// gehörten Wörtern und den Ereignissen (`Zuordnen`, mit denselben Texten wie das Mitlesen). Leer, solange
    /// der Dreh nicht fertig ist oder nicht „In einem durch“ war.
    public func vorschlaegeMitGruenden() -> [ZuordnungVorschlag] {
        guard ablauf.dreh.art == .inEinemDurch, ablauf.zustand == .fertig, !ablauf.aufnahmeOffen else { return [] }
        return Self.zuordnung(ablauf: ablauf, plan: plan, einstellungen: einstellungen,
                              woerterJeClip: woerterJeClip).vorschlaege
    }

    // MARK: - Zuordnung prüfen und bestätigen (VK8)

    /// Die Seite „Zuordnen“: Vorschläge, Sätze, ob „Alles bestätigen“ geht. Leer, solange der Dreh nicht „In einem durch“
    /// ist und auf „Alles bestätigen“ wartet (also auch bei „Teil für Teil“ und nach dem Bestätigen).
    public func zuordnung() -> ZuordnungsAnsicht {
        guard phase() == .alleBestaetigen else { return .leer }
        return ZuordnungsAnsicht.bauen(ablauf: ablauf, plan: plan, woerter: woerterImDreh())
    }

    /// Ein unsicherer Vorschlag gilt als geprüft: Er wird sicher und damit ein Take. Hebt ein Verwerfen auf.
    @discardableResult
    public func vorschlagAnnehmen(nummer: Int) async throws -> [Ereignis] {
        var v = try vorschlag(nummer)
        v.sicher = true
        v.gruende = []
        v.verworfen = false
        return try await zuordnungErsetzen(nummer, v, aktion: "annehmen")
    }

    /// Der Vorschlag gehört zu einem anderen Teil des Bereichs. Beide Teile werden neu gezählt (die Take-Nummern
    /// entstehen aus der Zeit, nicht aus der Liste). Die Abdeckung galt dem alten Text und entfällt.
    @discardableResult
    public func vorschlagVerschieben(nummer: Int, zuTeil teilId: Kennung) async throws -> [Ereignis] {
        var v = try vorschlag(nummer)
        guard ablauf.teile.contains(teilId) else { throw SteuerungsFehler.teilNichtImBereich }
        v.teilId = teilId
        v.sicher = true
        v.gruende = []
        v.abdeckung = nil
        v.verworfen = false
        return try await zuordnungErsetzen(nummer, v, aktion: "verschieben")
    }

    /// Anfang oder Ende ändern (ms ab Start des Drehs). Mindestens 1 Sekunde lang und innerhalb eines Clips.
    /// Die Abdeckung galt den alten Grenzen und entfällt.
    @discardableResult
    public func vorschlagGrenzen(nummer: Int, vonMs: Int, bisMs: Int) async throws -> [Ereignis] {
        var v = try vorschlag(nummer)
        guard bisMs - vonMs >= ZuordnungsAnsicht.kuerzesterTakeMs else { throw SteuerungsFehler.takeZuKurz }
        let clips = TakeAbleitung.clips(TakeAbleitung.gueltig(ablauf.ereignisse))
        guard clips.contains(where: { $0.startMs <= vonMs && bisMs <= $0.endeMs }) else {
            throw SteuerungsFehler.ausserhalbDesClips
        }
        v.vonMs = vonMs
        v.bisMs = bisMs
        v.sicher = true
        v.gruende = []
        v.abdeckung = nil
        v.verworfen = false
        return try await zuordnungErsetzen(nummer, v, aktion: "grenzen")
    }

    /// Der Vorschlag wird kein Take. Er bleibt in der Liste, `vorschlagZurueckholen` holt ihn wieder.
    @discardableResult
    public func vorschlagVerwerfen(nummer: Int) async throws -> [Ereignis] {
        var v = try vorschlag(nummer)
        v.verworfen = true
        return try await zuordnungErsetzen(nummer, v, aktion: "verwerfen")
    }

    /// Hebt ein Verwerfen auf; der Vorschlag ist wieder so offen oder sicher wie vorher.
    @discardableResult
    public func vorschlagZurueckholen(nummer: Int) async throws -> [Ereignis] {
        var v = try vorschlag(nummer)
        v.verworfen = false
        return try await zuordnungErsetzen(nummer, v, aktion: "zurueckholen")
    }

    /// „Alles bestätigen“: Die angenommenen Vorschläge werden Takes, die verworfenen nicht. Nur, wenn kein unsicherer
    /// Vorschlag mehr offen ist (sonst `SteuerungsFehler.nochOffen`). Danach ist der Dreh fertig.
    @discardableResult
    public func allesBestaetigen() async throws -> [Ereignis] {
        try zuordnungPruefen()
        let offene = ZuordnungsAnsicht.bauen(ablauf: ablauf, plan: plan, woerter: []).offene
        guard offene == 0 else { throw SteuerungsFehler.nochOffen(offene) }
        let neu = try ablauf.zuordnungBestaetigen(zeitMs: zuordnungZeitMs())
        await festhalten(neu)
        return neu
    }

    /// Ein Satz des Texts wird angetippt: Die Stelle springt an seinen Anfang. Es entsteht kein Ereignis.
    @discardableResult
    public func satzAntippen(teil: Kennung, satz: Int) throws -> Stelle? {
        guard let i = ablauf.teile.firstIndex(of: teil) else { throw DrehFehler.unbekannterTeil }
        guard hatText else { return nil }
        let s = mitlesen.satzAngetippt(teil: i, satz: satz, zeitMs: jetztMs())
        stelleGemerkt = s
        return s
    }

    // MARK: - Dynamischer Dreh (DA10)

    /// Eine andere Pille des Plans: Es geht dort weiter (Konzept 3.7). Der Zeiger springt zu `bereichId`. Nur beim dynamischen Dreh,
    /// nur während die Aufnahme läuft; einen Bereich, den der Plan nicht kennt, gibt es nicht (`unbekannterBereich`).
    @discardableResult
    public func pille(_ bereichId: Kennung) async throws -> [Ereignis] {
        guard ablauf.dreh.art == .dynamisch else { throw SteuerungsFehler.nurDynamisch }
        let bekannt = !Erkennung.bereiche(plan: plan, auswahl: bereichId, abHier: false, schalter: nil, art: .ablesen).isEmpty
        guard bekannt else { throw SteuerungsFehler.unbekannterBereich }
        return try await tippen(.pille, ziel: bereichId)
    }

    /// Auftrag OP (Losfilmen): Der Plan ist gewachsen (ein neues Stück, umbenannt, verschoben). Die Steuerung dreht ab der nächsten
    /// Aufnahme mit dem neuen Plan. Geht nur, solange keine Aufnahme läuft und kein Countdown (sonst false, der alte Plan bleibt).
    @discardableResult
    public func planErsetzen(_ neu: Plan) -> Bool {
        guard countdown == nil, !kameraArbeit, ablauf.zustand != .laeuft else { return false }
        plan = neu
        let texte = Self.texte(plan: neu, ablauf: ablauf)
        teileText = texte
        teilNummern = texte.map { $0.nummer }
        mitlesen = Mitlesen(teile: texte, sprache: einstellungen.sprache, startTeil: ablauf.teilIndex ?? 0)
        stelleGemerkt = nil
        return true
    }

    /// Schaltet die Erkennung an oder aus. Es gilt ab der nächsten Aufnahme (`aufnahme_start.erkennung`); die laufende bleibt, wie sie ist.
    /// Aus: Die Takes entstehen nur aus den Tipps. Bei den anderen Drehs ohne Wirkung.
    public func erkennungSchalten(_ an: Bool) {
        erkennungAn = an
    }

    /// Wo die erste Aufnahme des dynamischen Drehs beginnt: im Bereich (nil = das ganze Video), mit „Ab hier“ oder nur dort. Gilt bis
    /// zum ersten Start; danach bestimmt der Zeiger die nächste Aufnahme. Bei den anderen Drehs ohne Wirkung.
    public func startSetzen(bereichId: Kennung?, abHier: Bool) {
        gewaehlterStart = DynamischerStart(bereichId: bereichId, abHier: abHier)
    }

    /// Auftrag FS1: Die Film-Seite gibt die Aufnahme-Spanne (`AufnahmeSpanne.start`); jede folgende Aufnahme dreht genau sie, bis eine
    /// neue gesetzt wird. nil = wie vorher (Auswahl, danach der Zeiger). Bei den anderen Drehs ohne Wirkung.
    public func spanneSetzen(_ start: SpannenStart?) {
        spanne = start
    }

    /// Ist die Erkennung (für die nächste Aufnahme) an?
    public func erkennungIstAn() -> Bool {
        erkennungAn
    }

    /// Der Bereich unter dem Zeiger (dynamischer Dreh). nil, solange keine Aufnahme begonnen hat.
    public func bereichZeiger() -> Kennung? {
        ablauf.bereichZeiger ?? erkennung?.bereiche.first?.teilId
    }

    /// Was die laufende Erkennung gerade sieht; nil außerhalb einer Aufnahme (und bei den anderen Drehs).
    public func laufenderStand() -> LaufenderStand? {
        erkennung?.stand
    }

    /// Auftrag DN: Wo die Stimme in dieser Aufnahme ist (Satz im Bereich); nil, solange nichts Passendes gehört wurde.
    public func stimme() -> StimmenStelle? {
        erkennung?.stimme
    }

    /// Womit die nächste Aufnahme beginnt. Die erste: kein Bereich (das ganze Video), nicht „Ab hier“. Danach (nach einer Pause): beim Zeiger,
    /// und „Ab hier“ war schon gewählt oder die erste Aufnahme hatte keinen Bereich (dann reicht die Auswahl bis zum Ende, wie vorher).
    private func dynamischerStart() -> DynamischerStart {
        // „Ab hier“: Die Aufnahme stoppt nie von selbst, und am Ende der Spanne nimmt Weiter den nächsten Bereich dazu (Konzept 13, 3.3);
        // darum hört die Erkennung bis zum Ende des Videos mit. Wo die Spanne endet, sagen `bis_bereich_id` und `bis_satz`.
        if let spanne {
            return DynamischerStart(bereichId: spanne.bereichId, abHier: true, bisBereichId: spanne.bisBereichId,
                                    vonSatz: spanne.vonSatz, bisSatz: spanne.bisSatz)
        }
        guard let erste = ablauf.ereignisse.first(where: { $0.art == .aufnahmeStart }) else {
            return gewaehlterStart ?? DynamischerStart(bereichId: nil, abHier: false)
        }
        return DynamischerStart(bereichId: ablauf.bereichZeiger, abHier: erste.aufnahmeAbHier || erste.aufnahmeBereichId == nil)
    }

    /// Die Auswahl des Drehs, wie sie der erste Start gewählt hat (der Bereich, „Ab hier“; ohne Bereich das ganze Video), auf der Ebene
    /// der Art. Weiter geht in dieser Reihenfolge weiter: Eine spätere Aufnahme beginnt beim Zeiger und sieht nur den Rest davon,
    /// und eine Pille zurück hängt ihren Bereich hinten an; beides dürfte Weiter nicht verwirren. Fehlt der Zeiger dort (eine Pille
    /// außerhalb der Auswahl), gilt die laufende Liste in der Reihenfolge des Plans.
    private func weiterListe(art: ErkennungsArt, laufend: [TeilText], zeiger: Kennung?) -> [TeilText] {
        let erste = ablauf.ereignisse.first(where: { $0.art == .aufnahmeStart })
        let bereichId = erste?.aufnahmeBereichId
        let ganz = Erkennung.bereiche(plan: plan, auswahl: bereichId, abHier: (erste?.aufnahmeAbHier ?? false) || bereichId == nil,
                                      schalter: nil, art: art)
        if let zeiger, ganz.contains(where: { $0.teilId == zeiger }) { return ganz }
        return laufend.sorted { $0.nummer < $1.nummer }
    }

    /// Ein Tipp während der Aufnahme: schreibt `grenze` (DA18) und füttert die Erkennung. Der Zeiger kommt aus dem Ablauf;
    /// Weiter ohne Erkennung (und bei Frei) rückt ihn zum nächsten Bereich der Auswahl, am Ende heißt es „Fertig“ (Pause).
    /// Mit Erkennung hört die App, wohin es geht: Weiter lässt den Zeiger stehen. Ein verschluckter Doppeltipp gibt [] zurück.
    private func tippen(_ tipp: GrenzeTipp, ziel pillenZiel: Kennung?) async throws -> [Ereignis] {
        try frei()
        guard countdown == nil else { throw SteuerungsFehler.countdownLaeuft }
        guard ablauf.zustand == .laeuft, ablauf.aufnahmeOffen else { throw DrehFehler.nichtMoeglich(ablauf.zustand) }
        let bereiche = erkennung?.bereiche ?? []
        let zeiger = ablauf.bereichZeiger ?? bereiche.first?.teilId
        var ziel = pillenZiel
        var fertig = false
        if tipp == .weiter, let lauf = erkennung, lauf.art != .ablesen {
            ziel = Erkennung.zielNachWeiter(bereiche: weiterListe(art: lauf.art, laufend: bereiche, zeiger: zeiger), zeiger: zeiger)
            fertig = ziel == nil
        }
        let grenze = Grenze(tipp: tipp, bereichId: zeiger, zielBereichId: ziel)
        let t = jetztMs()
        var neu = try ablauf.grenze(grenze, zeitMs: t)
        guard !neu.isEmpty else { return [] }
        let eintrag = ErkennungsTipp(zeitMs: t, grenze: grenze)
        if let z = ziel, !bereiche.contains(where: { $0.teilId == z }) {
            // Ein Bereich außerhalb der Auswahl: die Erkennung wird mit ihm neu aufgebaut (dieselbe Regel wie danach).
            erkennung = DrehErkennung.aufbauen(plan: plan, ereignisse: ablauf.ereignisse, clip: erkennungClip,
                                               modus: erkennungModus, sprache: einstellungen.sprache,
                                               woerter: woerterImDreh(clip: erkennungClip, startMs: clipStartMs))
        } else {
            erkennung?.tipp(eintrag)
        }
        await festhalten(neu)
        if fertig {
            neu += try await befehl(.pause)
        }
        return neu
    }

    /// Nach dem Aufnahme-Ende: der End-Durchgang rechnet die ganze Aufnahme neu und schreibt `takes_erkannt`. Ohne Erkennung
    /// (keine laufende, etwa nach einem Fehler beim Aufbauen) ein leeres Ergebnis, damit die Aufnahme nicht ohne Eintrag bleibt.
    private func endDurchgang(nach neu: [Ereignis]) async -> [Ereignis] {
        guard ablauf.dreh.art == .dynamisch, let ende = neu.last(where: { $0.art == .aufnahmeEnde }) else { return [] }
        let lauf = erkennung
        erkennung = nil
        let inhalt = lauf?.ende(endeMs: ende.zeitMs) ?? TakesErkannt(clip: erkennungClip, takes: [], pruefen: [])
        guard let geschrieben = try? ablauf.takesErkanntSchreiben(inhalt, zeitMs: ende.zeitMs) else { return [] }
        await festhalten(geschrieben)
        return geschrieben
    }

    /// Die gehörten Wörter einer Aufnahme, Zeit ab Start des Drehs.
    private func woerterImDreh(clip: Int, startMs: Int) -> [Wort] {
        (woerterJeClip[clip] ?? []).map { Wort(wort: $0.wort, vonMs: $0.vonMs + startMs, bisMs: $0.bisMs + startMs) }
    }

    /// Ende des letzten Wortes der laufenden Aufnahme + `Erkennung.randMs`, höchstens jetzt; 0 ohne Wörter.
    private func letztesWortEndeMs() -> Int {
        guard let letztes = (woerterJeClip[clipNummer] ?? []).map({ $0.bisMs }).max() else { return 0 }
        return min(jetztMs(), clipStartMs + letztes + Erkennung.randMs)
    }

    // MARK: - Zeit, Stimme und Kamera

    /// Wird regelmäßig gerufen (die App z. B. alle 250 ms): beendet den Countdown (Kamera an), beendet den Nachlauf
    /// (Aufnahme-Ende, dann Kamera aus) und prüft den freien Speicher. Gibt die neuen Ereignisse zurück.
    @discardableResult
    public func tick() async -> [Ereignis] {
        guard !kameraArbeit else { return [] }
        var neu: [Ereignis] = []
        if let c = countdown, uhrMs() >= c.endeUhrMs {
            neu += await beginnen()
        }
        if ablauf.aufnahmeOffen, let bis = ablauf.nachlaufBisMs, jetztMs() >= bis {
            neu += await nachlaufAbschliessen()
        }
        if ablauf.aufnahmeOffen, ablauf.dreh.art == .dynamisch {
            erkennung?.uhr(jetztMs())
        }
        if ablauf.aufnahmeOffen {
            neu += await speicherPruefen()
        }
        return neu
    }

    /// Die Kamera meldet, dass die Aufnahme von selbst endete (Anruf, Speicher voll, Hitze, Hintergrund). Die Aufnahme
    /// endet am letzten Ereignis, der Clip bleibt, der Dreh geht in Pause (im Nachlauf bleibt er fertig), `hinweis`
    /// nennt den Grund. Ohne offene Aufnahme passiert nichts.
    /// Auftrag AF: Im dynamischen Dreh (Losfilmen) endet sie dort, wo der Film endet. Am letzten Tipp oder Wort wäre ein stummes Stück
    /// 0 ms lang und nach einem App-Wechsel nirgends mehr zu sehen, obwohl die Datei da ist.
    @discardableResult
    public func kameraAbbruch(_ grund: KameraAbbruch) async -> [Ereignis] {
        if kameraArbeit, kameraStartet {
            abbruchWartet = grund
            return []
        }
        guard ablauf.aufnahmeOffen, !kameraArbeit else { return [] }
        hinweisText = SteuerungsSaetze.abbruch(grund)
        speicherWarnung = nil
        guard ablauf.dreh.art == .dynamisch else {
            let neu = ablauf.offeneAufnahmeBeenden()
            await festhalten(neu)
            await kameraAnhalten()
            return neu
        }
        // Erst die Kamera: Nur ihr Film sagt, wie lange wirklich aufgenommen wurde (die Uhr läuft weiter, wenn die App schläft).
        let wortEnde = letztesWortEndeMs()
        let beginn = clipStartMs
        let film = await kameraAnhalten()
        let filmEnde = film.map { min(jetztMs(), (clipStartImDreh($0) ?? beginn) + $0.dauerMs) } ?? 0
        var neu = ablauf.offeneAufnahmeBeenden(nichtFruehrerAlsMs: max(wortEnde, filmEnde))
        await festhalten(neu)
        neu += await endDurchgang(nach: neu)
        return neu
    }

    /// Ein Wort vom Zuhörer (Zeit in ms ab Anfang des laufenden Clips). Der Zuhörer ruft es selbst (Strom aus
    /// `Zuhoerer.starten`); Tests rufen es von Hand.
    public func woertGehoert(_ wort: Wort) async {
        await woertGehoert(wort, lauf: lauf)
    }

    /// G1 (A1, A3): Bereitet den Zuhörer vor (Erlaubnis, Sprachpaket, Erkenner), damit Start sofort geht. Die App ruft es
    /// beim Öffnen der Dreh-Seite; die Knöpfe gehen währenddessen.
    public func zuhoererVorbereiten() async {
        await zuhoerer.vorbereiten(sprache: einstellungen.sprache)
    }

    /// Hört nicht mehr auf Kamera und Zuhörer (App-Ende).
    public func schliessen() {
        abbruchAufgabe?.cancel()
        abbruchAufgabe = nil
        zuhoerAufgabe?.cancel()
        zuhoerAufgabe = nil
    }

    // MARK: - Innen: Befehle

    private func frei() throws {
        guard !kameraArbeit else { throw SteuerungsFehler.beschaeftigt }
    }

    private func befehl(_ eingabe: DrehEingabe) async throws -> [Ereignis] {
        try frei()
        guard countdown == nil else { throw SteuerungsFehler.countdownLaeuft }
        let neu = try ablauf.eingabe(eingabe, zeitMs: jetztMs())
        nachEingabe(neu)
        await festhalten(neu)
        var ergebnis = neu
        if neu.contains(where: { $0.art == .aufnahmeEnde }) {
            await kameraAnhalten()
            ergebnis += await endDurchgang(nach: neu)
        }
        vorschlaegeSetzen()
        return ergebnis
    }

    /// Hängt die Stimme an das, was der Ablauf getan hat: neuer Teil oder Take → die Stelle springt an den Anfang des
    /// Teils; neuer Schalter → der Text zum Hören wird neu gebaut.
    private func nachEingabe(_ neu: [Ereignis]) {
        if neu.contains(where: { $0.art == .textModus }) {
            teileText = Self.texte(plan: plan, ablauf: ablauf)
            mitlesen = Mitlesen(teile: teileText, sprache: einstellungen.sprache, startTeil: ablauf.teilIndex ?? 0)
            stelleGemerkt = nil
        }
        if neu.contains(where: { $0.art == .neustartErkannt && $0.neustartVomKnopf }) {
            // Von vorn: Das Mitlesen beginnt wieder beim ersten Satz des ersten Teils.
            mitlesen = Mitlesen(teile: teileText, sprache: einstellungen.sprache, startTeil: 0)
            stelleGemerkt = nil
        }
        if neu.contains(where: { $0.art == .takeStart }), let i = ablauf.teilIndex, hatText {
            stelleGemerkt = mitlesen.satzAngetippt(teil: i, satz: 0, zeitMs: jetztMs())
        }
    }

    /// Countdown ist um: Kamera starten, dann Aufnahme-Start (und Take-Start) schreiben. Geht die Kamera nicht an,
    /// bleibt alles wie vorher und `hinweis` sagt warum.
    private func beginnen() async -> [Ereignis] {
        guard let c = countdown else { return [] }
        countdown = nil
        kameraArbeit = true
        kameraStartet = true
        abbruchWartet = nil
        defer {
            kameraArbeit = false
            kameraStartet = false
        }
        let ersterStart = nullUhrMs == nil
        if ersterStart { nullUhrMs = uhrMs() }
        let t = ersterStart ? 0 : jetztMs()
        var kopie = ablauf
        let neu: [Ereignis]
        do {
            if kopie.dreh.art == .dynamisch {
                let start = c.start ?? DynamischerStart(bereichId: nil, abHier: false)
                neu = try kopie.aufnahmeStarten(bereichId: start.bereichId, erkennung: erkennungAn, abHier: start.abHier, zeitMs: t,
                                                bisBereichId: start.bisBereichId, vonSatz: start.vonSatz, bisSatz: start.bisSatz)
            } else {
                neu = try kopie.eingabe(c.art, zeitMs: t)
            }
        } catch {
            if ersterStart { nullUhrMs = nil }
            hinweisText = SteuerungsSaetze.kameraStartetNicht(error)
            return []
        }
        let nummer = kopie.ereignisse.filter { $0.art == .aufnahmeStart }.count
        await abbruecheBeobachten()
        do {
            try await kamera.starten(dateiname: dateiname(nummer: nummer, drehNummer: kopie.dreh.nummer, drehId: kopie.dreh.id))
        } catch {
            if ersterStart { nullUhrMs = nil }
            hinweisText = SteuerungsSaetze.kameraStartetNicht(error)
            return []
        }
        ablauf = kopie
        clipStartMs = t
        clipNummer = nummer
        lauf += 1
        zuhoererAngehalten = false
        if ablauf.dreh.art == .dynamisch {
            erkennungClip = nummer
            erkennungModus = ablauf.textModus
            erkennung = DrehErkennung.aufbauen(plan: plan, ereignisse: ablauf.ereignisse, clip: nummer, modus: erkennungModus,
                                               sprache: einstellungen.sprache, woerter: [])
        }
        nachEingabe(neu)
        await festhalten(neu)
        // G1 (A1): Die Kamera läuft, die Aufnahme ist offen: ab hier gehen die Knöpfe wieder, auch während der Zuhörer startet.
        kameraArbeit = false
        kameraStartet = false
        // WG: Kam beim Starten ein Abbruch, endet die Aufnahme jetzt; was bis dahin aufgenommen ist, bleibt.
        if let grund = abbruchWartet {
            abbruchWartet = nil
            return neu + (await kameraAbbruch(grund))
        }
        await zuhoerenStarten(lauf: lauf)
        return neu
    }

    /// Das Ende des Nachlaufs (oder „Fertig“ im Nachlauf): Aufnahme-Ende schreiben, dann die Kamera stoppen.
    private func nachlaufAbschliessen() async -> [Ereignis] {
        guard let neu = try? ablauf.nachlaufBeenden(zeitMs: jetztMs()), !neu.isEmpty else { return [] }
        await festhalten(neu)
        await kameraAnhalten()
        return neu
    }

    private func speicherPruefen() async -> [Ereignis] {
        let freiBytes = await kamera.zustand().speicherFreiBytes
        guard ablauf.aufnahmeOffen else { return [] }
        if freiBytes < einstellungen.speicherEndeBytes {
            return await kameraAbbruch(.speicherVoll)
        }
        if freiBytes < einstellungen.speicherWarnBytes {
            speicherWarnung = SteuerungsSaetze.wenigSpeicher(freiBytes: freiBytes)
        } else {
            speicherWarnung = nil
        }
        return []
    }

    // MARK: - Innen: Kamera und Zuhörer

    private func abbruecheBeobachten() async {
        guard abbruchAufgabe == nil else { return }
        let strom = await kamera.abbrueche()
        abbruchAufgabe = Task { [weak self] in
            for await grund in strom {
                guard let steuerung = self else { return }
                await steuerung.kameraAbbruch(grund)
            }
        }
    }

    private func zuhoerenStarten(lauf nummer: Int) async {
        do {
            let strom = try await zuhoerer.starten(sprache: einstellungen.sprache)
            // G1: Während der Zuhörer startete, gingen die Knöpfe; endete die Aufnahme inzwischen, hört er gleich wieder auf.
            guard nummer == lauf, ablauf.aufnahmeOffen, !zuhoererAngehalten else {
                await zuhoerer.stoppen()
                return
            }
            zuhoerAufgabe?.cancel()
            zuhoerAufgabe = Task { [weak self] in
                for await wort in strom {
                    guard let steuerung = self else { return }
                    await steuerung.woertGehoert(wort, lauf: nummer)
                }
            }
        } catch {
            hinweisText = SteuerungsSaetze.mitlesenAus(error)
        }
    }

    /// Zuhörer und Kamera stoppen; der Clip kommt in die Liste. Ein Fehler hier ändert den Dreh nicht (die Ereignisse
    /// stehen schon), `hinweis` sagt es. Gibt den Clip zurück; nil, wenn es keinen gibt.
    @discardableResult
    private func kameraAnhalten() async -> KameraClip? {
        kameraArbeit = true
        defer { kameraArbeit = false }
        zuhoererAngehalten = true
        zuhoerAufgabe = nil
        // Erst die Kamera (24.12.): Der Film endet beim Tipp, nicht erst, wenn die Erkennung ihre letzten Wörter fertig hat.
        var film: KameraClip?
        do {
            let clip = try await kamera.stoppen()
            film = clip
            clips.append(clip)
            if let start = clipStartImDreh(clip) { await clipZeitSenke?(clip, start) }
        } catch {
            if hinweisText == nil { hinweisText = SteuerungsSaetze.clipNichtBeendet }
        }
        await zuhoerer.stoppen()
        await transkriptAbgeben()
        vorschlaegeSetzen()
        return film
    }

    /// Auftrag AF: So spät nach dem Tipp darf das erste Bild höchstens kommen; ein größerer Abstand ist eine andere Uhr.
    static let erstesBildSpaetestensMs = 10_000

    /// Auftrag AF: Die Dreh-Zeit des ersten Bildes. `aufnahme_start` steht beim Tipp, die Kamera braucht danach noch einen Moment;
    /// ohne diese Zeit läge jeder Schnitt um diesen Moment daneben. nil, wenn die Kamera es nicht weiß oder die Zeit nicht zum
    /// Aufnahme-Start passt (dann gilt der Aufnahme-Start, `DrehZeit`).
    private func clipStartImDreh(_ clip: KameraClip) -> Int? {
        guard clip.erstesBildMs != 0, let null = nullUhrMs else { return nil }
        let start = clip.erstesBildMs - null
        return (clipStartMs...(clipStartMs + Self.erstesBildSpaetestensMs)).contains(start) ? start : nil
    }

    /// Das Transkript des Clips, der gerade endete (alle gehörten Wörter, Zeit ab Anfang des Clips), geht an die Senke.
    private func transkriptAbgeben() async {
        guard clipNummer > 0 else { return }
        let transkript = Transkript(clipId: Kennung(), sprache: einstellungen.sprache,
                                    woerter: woerterJeClip[clipNummer] ?? [])
        clipNummer = 0
        await transkriptSenke?(transkript)
    }

    private func woertGehoert(_ wort: Wort, lauf nummer: Int) async {
        guard nummer == lauf, ablauf.aufnahmeOffen else { return }
        gehoertZahl += 1
        woerterJeClip[clipNummer, default: []].append(wort)
        let imDreh = Wort(wort: wort.wort, vonMs: wort.vonMs + clipStartMs, bisMs: wort.bisMs + clipStartMs)
        if ablauf.dreh.art == .dynamisch { erkennung?.wort(imDreh) }
        if istEndWort(imDreh.wort) {
            _ = try? await befehl(.weiter)
            return
        }
        guard hatText else { return }
        let schritt = mitlesen.gehoert(imDreh)
        stelleGemerkt = schritt.stelle
        guard let n = schritt.neustart else { return }
        if let ergebnis = try? ablauf.neustart(n, zeitMs: jetztMs()) {
            if let meldung = ergebnis.meldung { hinweisText = meldung }
            await festhalten(ergebnis.ereignisse)
        }
    }

    private func istEndWort(_ gehoert: String) -> Bool {
        guard let end = einstellungen.endWort, ablauf.takeLaeuft else { return false }
        let sprache = einstellungen.sprache
        let ziel = Normalisieren.marken(end, sprache: sprache).marken.map { $0.wort }
        let wort = Normalisieren.marken(gehoert, sprache: sprache).marken.map { $0.wort }
        guard ziel.count == 1, wort == ziel else { return false }
        // Steht das Wort im Text des laufenden Teils, wird es dort gesprochen und beendet nichts.
        if let id = ablauf.aktuellerTeil, let teil = plan.alleTeile.first(where: { $0.id == id }) {
            for satz in teil.text {
                if Normalisieren.marken(satz, sprache: sprache).marken.contains(where: { $0.wort == ziel[0] }) {
                    return false
                }
            }
        }
        return true
    }

    // MARK: - Innen: Zuordnung nach „In einem durch“

    /// Die Texte, gegen die gehört und zugeordnet wird: eine Quelle für Mitlesen und Zuordnen (Schalter Ablesen/Frei).
    private static func texte(plan: Plan, ablauf: DrehAblauf) -> [TeilText] {
        TeilText.ausPlan(plan, teilIds: ablauf.dreh.teilIds, schalter: schalter(ablauf.ereignisse))
    }

    /// Die Wörter der Clips nach Clip-Nummer (das erste Transkript gehört zum ersten Clip).
    private static func woerterNachClip(_ transkripte: [Transkript]) -> [Int: [Wort]] {
        var je: [Int: [Wort]] = [:]
        for (i, t) in transkripte.enumerated() { je[i + 1] = t.woerter }
        return je
    }

    /// `Zuordnen` mit allen Wörtern (Zeit ab Anfang des Drehs) und allen Ereignissen. Ist `zuordnenAusStimme` aus,
    /// gibt es keine Wörter: Die Vorschläge kommen dann nur aus den Knöpfen.
    private static func zuordnung(ablauf: DrehAblauf, plan: Plan, einstellungen: SteuerungsEinstellungen,
                                  woerterJeClip: [Int: [Wort]]) -> ZuordnungErgebnis {
        var alle: [Wort] = []
        if einstellungen.zuordnenAusStimme {
            let anfaenge = ablauf.ereignisse.filter { $0.art == .aufnahmeStart }.map { $0.zeitMs }
            for (i, anfang) in anfaenge.enumerated() {
                for w in woerterJeClip[i + 1] ?? [] {
                    alle.append(Wort(wort: w.wort, vonMs: w.vonMs + anfang, bisMs: w.bisMs + anfang))
                }
            }
        }
        return Zuordnen.vorschlaege(teile: texte(plan: plan, ablauf: ablauf), woerter: alle,
                                    ereignisse: ablauf.ereignisse, sprache: einstellungen.sprache)
    }

    /// „In einem durch“ ist fertig und die Kamera aus: Die Vorschläge werden gerechnet und gesetzt. Eine Zuordnung, die
    /// schon da ist (aus den Ereignissen oder von einem früheren Rechnen), bleibt.
    private static func zuordnungErgaenzen(_ ablauf: inout DrehAblauf, plan: Plan, einstellungen: SteuerungsEinstellungen,
                                           woerterJeClip: [Int: [Wort]]) {
        guard ablauf.dreh.art == .inEinemDurch, ablauf.zustand == .fertig, !ablauf.aufnahmeOffen,
              ablauf.zuordnung.isEmpty else { return }
        let ergebnis = zuordnung(ablauf: ablauf, plan: plan, einstellungen: einstellungen, woerterJeClip: woerterJeClip)
        _ = try? ablauf.vorschlaegeSetzen(ergebnis.takeVorschlaege)
    }

    private func vorschlaegeSetzen() {
        Self.zuordnungErgaenzen(&ablauf, plan: plan, einstellungen: einstellungen, woerterJeClip: woerterJeClip)
    }

    // MARK: - Innen: Hilfen

    /// Wirft, wenn die Zuordnung nicht auf „Alles bestätigen“ wartet (auch bei „Teil für Teil“).
    private func zuordnungPruefen() throws {
        guard ablauf.dreh.art == .inEinemDurch, phase() == .alleBestaetigen else { throw SteuerungsFehler.keineZuordnung }
    }

    /// Der Vorschlag mit dieser Nummer (ab 1); wirft wie `zuordnungPruefen`, und wenn es die Nummer nicht gibt.
    private func vorschlag(_ nummer: Int) throws -> TakeVorschlag {
        try zuordnungPruefen()
        guard ablauf.zuordnung.indices.contains(nummer - 1) else { throw SteuerungsFehler.unbekannterVorschlag }
        return ablauf.zuordnung[nummer - 1]
    }

    /// Schreibt die Änderung als Ereignis; ändert sich nichts, entsteht keines.
    private func zuordnungErsetzen(_ nummer: Int, _ neu: TakeVorschlag, aktion: String) async throws -> [Ereignis] {
        guard ablauf.zuordnung[nummer - 1] != neu else { return [] }
        let ereignisse = try ablauf.zuordnungErsetzen(nummer: nummer, durch: neu, aktion: aktion, zeitMs: zuordnungZeitMs())
        await festhalten(ereignisse)
        return ereignisse
    }

    /// Die Zeit für eine Änderung der Zuordnung: jetzt, nie vor dem letzten Ereignis (nach einem Neustart der App
    /// läuft die Dreh-Zeit vom letzten Ereignis weiter).
    private func zuordnungZeitMs() -> Int {
        max(jetztMs(), ablauf.ereignisse.map { $0.zeitMs }.max() ?? 0)
    }

    /// Alle gehörten Wörter des Drehs, Zeit ab Anfang des Drehs (Clip-Zeit plus Beginn des Clips). Ohne Wörter, wenn die
    /// Stimme bei der Zuordnung nicht mithelfen darf.
    private func woerterImDreh() -> [Wort] {
        guard einstellungen.zuordnenAusStimme else { return [] }
        var alle: [Wort] = []
        for clip in TakeAbleitung.clips(TakeAbleitung.gueltig(ablauf.ereignisse)) {
            for w in woerterJeClip[clip.nummer] ?? [] {
                alle.append(Wort(wort: w.wort, vonMs: w.vonMs + clip.startMs, bisMs: w.bisMs + clip.startMs))
            }
        }
        return alle
    }

    private func festhalten(_ neu: [Ereignis]) async {
        guard !neu.isEmpty else { return }
        await senke?(neu)
    }

    private func jetztMs() -> Int {
        guard let null = nullUhrMs else { return 0 }
        return max(0, uhrMs() - null)
    }

    private var hatText: Bool {
        teileText.contains { $0.hatText }
    }

    private func stelleJetzt(zeitMs: Int) -> Stelle? {
        guard hatText, nullUhrMs != nil else { return nil }
        // Ein angetippter Satz oder ein gehörtes Wort ist die Stelle; sie wird „verloren“, wenn lange nichts passt.
        return stelleGemerkt == nil ? nil : mitlesen.stelle(zeitMs: zeitMs)
    }

    private func phase() -> SteuerungsPhase {
        if countdown != nil { return .countdown }
        switch ablauf.zustand {
        case .bereit: return .bereit
        case .laeuft: return .aufnahme
        case .pause: return .pause
        case .fertig:
            if ablauf.aufnahmeOffen { return .nachlauf }
            if ablauf.wartetAufZuordnung { return .alleBestaetigen }
            return .fertig
        }
    }

    /// Auftrag AS: Name der Aufnahme mit der Marke des Drehs (`Clipname.fuerDreh`): eindeutig über alle Videos und Drehs.
    /// Ist er trotzdem belegt, nimmt der Aufnahme-Dienst den nächsten freien (`Clipname.naechsterFreier`).
    private func dateiname(nummer: Int, drehNummer: Int, drehId: Kennung) -> String {
        Clipname.fuerDreh(videoKuerzel: einstellungen.videoKuerzel, drehNummer: drehNummer, drehId: drehId,
                          geraet: einstellungen.geraet, nummer: nummer)
    }

    /// Der Schalter Ablesen/Frei aus dem letzten Text-Modus-Ereignis; nil, wenn im Dreh nie umgeschaltet wurde.
    static func schalter(_ ereignisse: [Ereignis]) -> DrehTextModus? {
        var wert: DrehTextModus?
        for e in ereignisse where e.art == .textModus {
            if let m = e.daten[DatenSchluessel.modus]?.textWert.flatMap(DrehTextModus.init(rawValue:)) {
                wert = m
            }
        }
        return wert
    }
}
