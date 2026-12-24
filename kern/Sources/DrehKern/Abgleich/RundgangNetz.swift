// Nur im Debug-Bau (Auftrag RG): Im Release-Bau der App gibt es den nachgebauten Server nicht.
#if DEBUG
import Foundation

// Auftrag RG: der nachgebaute Server für den Rundgang (XCUITest im Simulator, nur im Debug-Bau der App, Schalter `-rundgang`).
// Anders als `TestServer` merkt er sich fast nichts: Die App wird im Rundgang mitten im Dreh beendet und neu geöffnet, ein neuer
// `RundgangNetz` beginnt dann leer. Darum nimmt er jede Version an (basis + 1, nie 409), schickt beim Stand nur, was er selbst
// erzeugt hat, und prüft nur, ob ein Token da ist (das liegt im Schlüsselbund und überlebt den Neustart).
// „Claude“ spielt er so, wie Claude über MCP plant (`server/src/mcp/werkzeuge.ts`: plan_schreiben, dann auftrag_erledigen):
// Auf einen Auftrag „Plan erstellen“ kommt beim nächsten Stand ein kleiner Plan und der erledigte Auftrag.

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

    private let sitzung: any TokenAblage
    private let uhr: @Sendable () -> Zeitpunkt
    /// Zählt die Änderungen dieses Servers (wie die Änderungs-Nummer bei `GET /stand`).
    private var nummer = 0
    /// Was beim nächsten Stand mitkommt (Plan von „Claude“).
    private var wartendeDokumente: [Basis] = []
    private var wartendeAuftraege: [AuftragStand] = []
    /// Die Aufträge seit dem Start dieses Servers (nach einem Neustart der App leer).
    private var auftraege: [Kennung: AuftragStand] = [:]

    public init(sitzung: any TokenAblage, uhr: @escaping @Sendable () -> Zeitpunkt = { Zeitpunkt(Date()) }) {
        self.sitzung = sitzung
        self.uhr = uhr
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
        return .gespeichert(version: basis + 1)
    }

    public func standHolen(seit: Int) async throws -> ServerStand {
        try pruefen()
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
        if neu.art == .planErstellen { claudePlant(stand) }
        return stand
    }

    /// „Claude“ schreibt den Plan (Version 1) und erledigt den Auftrag; beides kommt beim nächsten Stand.
    private func claudePlant(_ stand: AuftragStand) {
        let plan = Self.plan(video: stand.auftrag.videoId)
        wartendeDokumente.append(Basis(version: 1, dokument: .plan(plan)))
        var erledigt = stand
        erledigt.version += 1
        erledigt.auftrag.status = .erledigt
        erledigt.auftrag.erledigtAm = uhr()
        erledigt.auftrag.antwortText = "Plan geschrieben (nachgebauter Server)."
        auftraege[stand.auftrag.id] = erledigt
        wartendeAuftraege.append(erledigt)
    }

    /// Der Plan, den „Claude“ schreibt: ein Kapitel, eine Szene zum Sprechen.
    public static func plan(video: Kennung) -> Plan {
        let teil = Teil(titel: "Begrüßung", art: .sprechen, text: planSaetze)
        let kapitel = Abschnitt(titel: "Einstieg", farbe: 0, zielDauerMs: 10_000, teile: [teil])
        return Plan(videoId: video, abschnitte: [kapitel])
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
