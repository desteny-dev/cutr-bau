// Nur im Debug-Bau (Auftrag RG): Im Release-Bau der App gibt es den nachgebauten Server nicht.
#if DEBUG
import Foundation

// Auftrag RG: der nachgebaute Server für den Rundgang (XCUITest im Simulator, nur im Debug-Bau der App, Schalter `-rundgang`).
// Anders als `TestServer` merkt er sich fast nichts: Die App wird im Rundgang mitten im Dreh beendet und neu geöffnet, ein neuer
// `RundgangNetz` beginnt dann leer. Darum nimmt er jede Version an (basis + 1, nie 409), schickt beim Stand nur, was er selbst
// erzeugt hat, und prüft nur, ob ein Token da ist (das liegt im Schlüsselbund und überlebt den Neustart).
// „Claude“ spielt er so, wie Claude über MCP plant (`server/src/mcp/werkzeuge.ts`: plan_schreiben, dann auftrag_erledigen):
// Auf einen Auftrag „Plan erstellen“ kommt beim nächsten Stand ein kleiner Plan und der erledigte Auftrag.
// Auftrag RG2: Hat das Video schon einen Plan mit Stücken (in dieser Sitzung geschrieben), schreibt „Claude“ wie der Server
// (VS10, `als_vorschlag`) nur einen Vorschlag am Auftrag; der Plan selbst bleibt. Entschieden wird erst beim Stand, damit
// ein eben getippter Plan, der noch unterwegs ist, mitzählt (die App sendet erst, dann holt sie).
// Auftrag RG2 (Nachtrag 4): Mit `vorbereiten` (Start-Schalter `-rundgang-vorbereitet`) bringt der erste Stand einen fertigen
// Anfang mit: Kanal, Format und ein Video mit drei Zeilen Plan. So laufen die späteren Wege des Rundgangs auch dann, wenn das
// Anlegen in Weg 1 scheitert. Die Kennungen sind fest; der Rundgang wählt den Kanal über `kanal_eintrag_<Kennung>`.

/// Der nachgebaute Server für den Rundgang: Test-Konto, ein verbundenes „Claude“, keine echten Daten.
public actor RundgangNetz: Netz {
    /// Das örtliche Test-Konto (erfunden).
    public static let email = "rundgang@beispiel.test"
    /// Der einzige Code, den dieser Server annimmt.
    public static let code = "000000"
    /// Name des nachgebauten Claude-Clients (Konto-Seite, „Claude verbinden“).
    public static let claudeName = "Claude (Rundgang)"
    /// Die Sätze des Plans, den „Claude“ schreibt: die ersten zwei Sätze von `app/Cutr/Probe/probetext_de.txt`. Genau diesen Text
    /// „spricht“ die Test-Stimme im Simulator (`AufnahmeAusruestung.simulator`); nur so erkennt der Dreh im Rundgang Takes.
    public static let planSaetze = [
        "Willkommen zurück auf dem Kanal.",
        "Heute zeige ich dir Schritt für Schritt, wie aus einer kleinen Idee ein fertiges Video wird, ganz ohne Aufregung und ohne teure Technik.",
    ]

    /// Der vorbereitete Anfang (Nachtrag 4): feste Kennungen und Namen, erfunden.
    public static let anfangKanalId = Kennung(text: "b9eced7d-b147-4d83-a79a-e58264edd7f8")!
    public static let anfangFormatId = Kennung(text: "1ea6c11a-f99b-427d-a3ef-4e534e650e74")!
    public static let anfangVideoId = Kennung(text: "f9ed033b-8326-40ce-abbe-0eefce27a0a4")!
    public static let anfangKanalName = "Vorbereiteter Kanal"
    public static let anfangVideoTitel = "Vorbereitet Plan"
    /// Die drei Zeilen des vorbereiteten Plans: die ersten drei Sätze des Probe-Texts, je ein Stück.
    public static let anfangSaetze = planSaetze + ["Alles beginnt mit einem einfachen Satz."]

    private let sitzung: any TokenAblage
    private let uhr: @Sendable () -> Zeitpunkt
    /// Zählt die Änderungen dieses Servers (wie die Änderungs-Nummer bei `GET /stand`).
    private var nummer = 0
    /// Was beim nächsten Stand mitkommt (Plan von „Claude“).
    private var wartendeDokumente: [Basis] = []
    private var wartendeAuftraege: [AuftragStand] = []
    /// Die Aufträge seit dem Start dieses Servers (nach einem Neustart der App leer).
    private var auftraege: [Kennung: AuftragStand] = [:]
    /// Aufträge „Plan erstellen“, die „Claude“ beim nächsten Stand erledigt.
    private var zuPlanen: [Kennung] = []
    /// Videos, für die in dieser Sitzung ein Plan mit mindestens einem Stück geschrieben wurde. Das vorbereitete Video zählt
    /// immer dazu (Auftrag AS, Foto 022): Nach einem Neustart der App beginnt dieser Server leer, die App hat den vorbereiteten
    /// Plan aber noch. Ohne diese Zeile schrieb „Claude“ dann einen neuen Plan statt eines Vorschlags, und der Rundgang fand
    /// in Weg 6 keinen Vorschlag.
    private var videosMitPlan: Set<Kennung> = [RundgangNetz.anfangVideoId]
    /// Kommt der vorbereitete Anfang noch (nur einmal je Server, beim ersten Stand)?
    private var anfangOffen: Bool

    public init(sitzung: any TokenAblage, vorbereiten: Bool = false,
                uhr: @escaping @Sendable () -> Zeitpunkt = { Zeitpunkt(Date()) }) {
        self.sitzung = sitzung
        self.uhr = uhr
        self.anfangOffen = vorbereiten
    }

    private func pruefen() throws {
        guard sitzung.lesen() != nil else { throw NetzFehler.abgemeldet }
    }

    // MARK: Anmeldung

    public func codeAnfordern(email: String) async throws {}

    public func anmelden(email: String, code: String) async throws {
        guard code == Self.code else { throw NetzFehler.abgelehnt(status: 400, text: "Code falsch.") }
        sitzung.schreiben("rundgang-token")
    }

    public func abmelden() async throws {
        sitzung.schreiben(nil)
    }

    public func istAngemeldet() async -> Bool { sitzung.lesen() != nil }

    // MARK: Daten

    public func dokumentSchreiben(_ adresse: DokumentAdresse, basis: Int, dokument: Dokument) async throws -> Schreibantwort {
        try pruefen()
        guard dokument.adresse == adresse else { throw NetzFehler.abgelehnt(status: 400, text: "Kennung im Dokument passt nicht zur Adresse.") }
        if let plan = dokument.plan {
            if plan.alleTeile.isEmpty || plan.geloeschtAm != nil {
                videosMitPlan.remove(plan.videoId)
            } else {
                videosMitPlan.insert(plan.videoId)
            }
        }
        return .gespeichert(version: basis + 1)
    }

    public func standHolen(seit: Int) async throws -> ServerStand {
        try pruefen()
        if anfangOffen {
            anfangOffen = false
            wartendeDokumente.append(contentsOf: Self.anfang(uhr()))
            videosMitPlan.insert(Self.anfangVideoId)
        }
        for id in zuPlanen {
            if let stand = auftraege[id] { claudePlant(stand) }
        }
        zuPlanen = []
        guard !wartendeDokumente.isEmpty || !wartendeAuftraege.isEmpty else {
            return ServerStand(seit: seit, bis: max(seit, nummer), dokumente: [], auftraege: [])
        }
        nummer = max(nummer, seit) + 1
        let stand = ServerStand(seit: seit, bis: nummer, dokumente: wartendeDokumente, auftraege: wartendeAuftraege)
        wartendeDokumente = []
        wartendeAuftraege = []
        return stand
    }

    public func ereignisseSenden(dreh: Kennung, _ ereignisse: [Ereignis]) async throws -> EreignisAntwort {
        try pruefen()
        return EreignisAntwort(neu: ereignisse.count, schonDa: 0)
    }

    // MARK: Claude-Aufträge

    public func auftragAnlegen(_ auftrag: ClaudeAuftrag) async throws -> AuftragStand {
        try pruefen()
        if let da = auftraege[auftrag.id] { return da }
        var neu = auftrag
        neu.status = .offen
        neu.angelegtAm = uhr()
        let stand = AuftragStand(version: 1, auftrag: neu)
        auftraege[auftrag.id] = stand
        if neu.art == .planErstellen { zuPlanen.append(neu.id) }
        return stand
    }

    /// „Claude“ schreibt den Plan (Version 1) und erledigt den Auftrag; beides kommt mit diesem Stand. Hat das Video schon einen
    /// Plan mit Stücken, kommt der Plan nur als Vorschlag am Auftrag.
    private func claudePlant(_ stand: AuftragStand) {
        let plan = Self.plan(video: stand.auftrag.videoId)
        var erledigt = stand
        if videosMitPlan.contains(stand.auftrag.videoId) {
            erledigt.auftrag.vorschlag = plan
        } else {
            wartendeDokumente.append(Basis(version: 1, dokument: .plan(plan)))
        }
        erledigt.version += 1
        erledigt.auftrag.status = .erledigt
        erledigt.auftrag.erledigtAm = uhr()
        erledigt.auftrag.antwortText = erledigt.auftrag.vorschlag == nil
            ? "Plan geschrieben (nachgebauter Server)." : "Vorschlag geschrieben (nachgebauter Server)."
        auftraege[stand.auftrag.id] = erledigt
        wartendeAuftraege.append(erledigt)
    }

    /// Der Plan, den „Claude“ schreibt: ein Kapitel, eine Szene zum Sprechen.
    public static func plan(video: Kennung) -> Plan {
        let teil = Teil(titel: "Begrüßung", art: .sprechen, text: planSaetze)
        let kapitel = Abschnitt(titel: "Einstieg", farbe: 1, zielDauerMs: 10_000, teile: [teil])
        return Plan(videoId: video, abschnitte: [kapitel])
    }

    /// Der vorbereitete Anfang: Kanal, Format (ein Video je Woche) und ein Video mit drei Zeilen Plan (je ein Stück zum Sprechen).
    public static func anfang(_ jetzt: Zeitpunkt) -> [Basis] {
        let kanal = Kanal(id: anfangKanalId, name: anfangKanalName, spracheVideos: "de")
        let format = Format(
            id: anfangFormatId, kanalId: anfangKanalId, name: "Vorbereitet", farbe: .blau, kuerzel: "VB",
            taktZiel: TaktZiel(anzahl: 1, zeitraum: .woche), vorlage: Vorlage(bildformat: .quer, zielLaengeMs: 360_000))
        var video = Video(id: anfangVideoId, kanalId: anfangKanalId, formatId: anfangFormatId, titel: anfangVideoTitel, angelegtAm: jetzt)
        // RG3: Ohne Termin (und ohne Post) steht ein Video an keinem Tag und fehlt im Tab Dreh und im Rhythmus (`DrehUebersicht.eintrag`);
        // wie ein Video aus dem Tab Dreh steht es darum heute, in der Zeitzone, in der die App „heute“ rechnet.
        video.termin = Kalendertag(zeitpunkt: jetzt, zeitzone: Takt.standardZeitzone)
        let teile = anfangSaetze.enumerated().map { stelle, satz in
            Teil(titel: "Zeile \(stelle + 1)", art: .sprechen, text: [satz])
        }
        let plan = Plan(videoId: anfangVideoId, abschnitte: [Abschnitt(titel: "Vorbereitet", farbe: 1, zielDauerMs: 0, teile: teile)])
        let dokumente: [Dokument] = [.kanal(kanal), .format(format), .video(video), .plan(plan)]
        return dokumente.map { Basis(version: 1, dokument: $0) }
    }

    public func auftraegeHolen(nurOffene: Bool) async throws -> [AuftragStand] {
        try pruefen()
        return auftraege.values.filter { !nurOffene || $0.auftrag.status == .offen }
            .sorted { ($0.auftrag.angelegtAm, $0.auftrag.id) < ($1.auftrag.angelegtAm, $1.auftrag.id) }
    }

    public func auftragAendern(_ id: Kennung, basis: Int, _ aenderung: AuftragAenderung) async throws -> AuftragAntwort {
        try pruefen()
        guard var stand = auftraege[id] else { throw NetzFehler.abgelehnt(status: 404, text: "Auftrag nicht gefunden.") }
        switch aenderung {
        case .vonHand: stand.auftrag.status = .vonHand
        case .entscheidung(let entscheidung): stand.auftrag.vorschlagEntscheidung = entscheidung
        }
        stand.version = basis + 1
        auftraege[id] = stand
        return .gespeichert(stand)
    }

    // MARK: Claude, Zahlen

    public func claudeVerbindungenHolen() async throws -> [ClaudeVerbindung] {
        try pruefen()
        return [ClaudeVerbindung(id: "rundgang-claude", name: Self.claudeName, angelegt: uhr())]
    }

    public func claudeVerbindungTrennen(id: String) async throws {
        try pruefen()
    }

    public func claudeEmpfehlungenHolen(dreh: Kennung) async throws -> [ClaudeEmpfehlung] {
        try pruefen()
        return []
    }

    /// Wie der Server ohne Zahlen: 404.
    public func kanalZahlenHolen(kanal: Kennung) async throws -> KanalZahlen {
        try pruefen()
        throw NetzFehler.abgelehnt(status: 404, text: "Zahlen nicht gefunden.")
    }
}
#endif
