import Foundation

// Auftrag 11: Test-Fassung des Netzes. `TestServer` stellt den Server im Arbeitsspeicher nach (Versionen, Änderungs-
// Nummern, 409, Ereignisse ohne Doppelte, Claude-Aufträge), `TestNetz` ist ein Gerät mit Schaltern (kein Netz, Antwort
// verloren) und einem Protokoll der Anfragen. Mehrere Geräte können denselben `TestServer` benutzen.

/// Der nachgestellte Server.
public actor TestServer {
    private struct Eintrag {
        var version: Int
        var dokument: Dokument
        var nummer: Int
    }

    private struct AuftragEintrag {
        var stand: AuftragStand
        var nummer: Int
    }

    private struct LaufEintrag {
        var lauf: PostLauf
        var nummer: Int
        /// Der Lauf steht im endgültigen Fehler beim Veröffentlichen oder bei der Link-Suche: Absagen sagt „bitte nachsehen“.
        var nachsehen: Bool
    }

    private var dokumente: [DokumentAdresse: Eintrag] = [:]
    private var laeufe: [Kennung: LaufEintrag] = [:]
    private var dateien: [Kennung: [Datei]] = [:]
    private var verbindungen: [Kennung: [Verbindung]] = [:]
    private var auftraege: [Kennung: AuftragEintrag] = [:]
    private var claudeClients: [ClaudeVerbindung] = []
    private var ereignisse: [Kennung: [Ereignis]] = [:]
    private var kanalZahlen: [Kennung: KanalZahlen] = [:]
    private var claudeEmpfehlungen: [Kennung: [ClaudeEmpfehlung]] = [:]
    private var nummer = 0
    private var tokens: Set<String> = []
    private var codes: [String: String] = [:]
    private let uhr: @Sendable () -> Zeitpunkt
    /// Schreiben an diese Adressen endet mit 500 (wie der Server bei einem freien Dreh vor FKA, Befund H2).
    private var fehlerBeiSchreiben: Set<DokumentAdresse> = []
    /// Jeder Weg endet mit 503 (Server gestört).
    private var gestoert = false

    public init(uhr: @escaping @Sendable () -> Zeitpunkt = { Zeitpunkt(millisekunden: 1_765_400_000_000) }) {
        self.uhr = uhr
    }

    // MARK: Was die Tests direkt tun (wie Claude über MCP)

    /// Legt Dokumente an, als hätte ein anderes Gerät sie geschrieben (Version 1 bzw. eine Version höher).
    public func einspielen(_ liste: [Dokument]) {
        for d in liste { schreibenOhnePruefung(d) }
    }

    /// Ein anderes Gerät oder Claude schreibt ein Dokument (Version + 1, ohne `basis`).
    @discardableResult
    public func schreibenOhnePruefung(_ dokument: Dokument) -> Int {
        let version = (dokumente[dokument.adresse]?.version ?? 0) + 1
        nummer += 1
        dokumente[dokument.adresse] = Eintrag(version: version, dokument: dokument.mitVersion(version), nummer: nummer)
        return version
    }

    /// Claude erledigt einen Auftrag (mit oder ohne Vorschlag).
    public func claudeErledigt(_ id: Kennung, antwort: String, vorschlag: Plan? = nil) {
        guard var e = auftraege[id] else { return }
        e.stand.auftrag.status = .erledigt
        e.stand.auftrag.erledigtAm = uhr()
        e.stand.auftrag.antwortText = antwort
        e.stand.auftrag.vorschlag = vorschlag
        e.stand.version += 1
        nummer += 1
        e.nummer = nummer
        auftraege[id] = e
    }

    /// Der Server legt einen Post-Lauf an oder schreibt ihn fort (eine Zeile je Lauf). `nachsehen`: Der Lauf steht im endgültigen
    /// Fehler beim Veröffentlichen oder bei der Link-Suche (die Absage-Antwort enthält dann den Satz „bitte nachsehen“).
    public func postlaufEinspielen(_ lauf: PostLauf, nachsehen: Bool = false) {
        nummer += 1
        laeufe[lauf.id] = LaufEintrag(lauf: lauf, nummer: nummer, nachsehen: nachsehen)
    }

    /// Der Server ändert den Zustand eines Laufs (und stellt `geaendertAm` auf die Uhr des Servers), z. B. „fertig“ mit Link.
    public func postlaufSetzen(_ id: Kennung, zustand: PostZustand, link: String? = nil, onlineAm: Zeitpunkt? = nil) {
        guard var e = laeufe[id] else { return }
        e.lauf.zustand = zustand
        if let link { e.lauf.link = link }
        if let onlineAm { e.lauf.onlineAm = onlineAm }
        e.lauf.geaendertAm = uhr()
        nummer += 1
        e.nummer = nummer
        laeufe[id] = e
    }

    /// Alle Post-Läufe eines Videos (so, wie der Server sie hat).
    public func postlaeufe(video: Kennung) -> [PostLauf] {
        laeufe.values.map(\.lauf).filter { $0.videoId == video }.sorted { ($0.geaendertAm, $0.id) < ($1.geaendertAm, $1.id) }
    }

    /// Dateien eines Kanals, wie der PC-Helfer sie gemeldet hat.
    public func dateienEinspielen(kanal: Kennung, _ liste: [Datei]) { dateien[kanal] = liste }

    /// Die verbundenen Claude-Clients, wie der Server sie hat (E01).
    public func claudeVerbindungenEinspielen(_ liste: [ClaudeVerbindung]) { claudeClients = liste }

    /// Die Claude-Clients, die der Server noch hat.
    public func claudeVerbindungen() -> [ClaudeVerbindung] { claudeClients }

    /// Verbindungen eines Kanals, wie der Server sie hat.
    public func verbindungenEinspielen(kanal: Kennung, _ liste: [Verbindung]) { verbindungen[kanal] = liste }

    public func dokument(_ adresse: DokumentAdresse) -> Basis? {
        dokumente[adresse].map { Basis(version: $0.version, dokument: $0.dokument) }
    }

    /// Legt die Zahlen eines Kanals an (wie der Server sie nach dem Einsammeln hat); ersetzt die früheren des Kanals.
    public func kanalZahlenEinspielen(_ zahlen: KanalZahlen) { kanalZahlen[zahlen.kanalId] = zahlen }

    /// Legt fest, was Claude zu den Takes eines Drehs empfohlen hat (VS12); ersetzt die früheren des Drehs.
    public func claudeEmpfehlungenEinspielen(dreh: Kennung, _ liste: [ClaudeEmpfehlung]) { claudeEmpfehlungen[dreh] = liste }

    public func auftrag(_ id: Kennung) -> AuftragStand? { auftraege[id]?.stand }

    public func ereignisse(dreh: Kennung) -> [Ereignis] { ereignisse[dreh] ?? [] }

    /// Der zuletzt per „Code anfordern“ verschickte Code (das Test-Postfach).
    public func code(an email: String) -> String? { codes[email] }

    /// Macht alle Sitzungen ungültig (der nächste Aufruf bekommt 401).
    public func sitzungenBeenden() { tokens.removeAll() }

    /// Schreiben an diese Adresse endet ab jetzt mit 500 „Das hat nicht geklappt.“
    public func fehlerBeimSchreiben(_ adresse: DokumentAdresse) { fehlerBeiSchreiben.insert(adresse) }

    /// Alle Wege enden mit 503 (`true`) oder gehen wieder (`false`).
    public func stoerung(_ an: Bool) { gestoert = an }

    // MARK: Wege (wie `server/WEGE.md`)

    func codeAnfordern(email: String) {
        codes[email] = String(format: "%06d", (codes.count * 7919 + 123_456) % 1_000_000)
    }

    func anmelden(email: String, code: String) throws -> String {
        guard let richtig = codes[email], richtig == code else { throw NetzFehler.abgelehnt(status: 400, text: "Code falsch.") }
        codes[email] = nil
        let token = "test-token-\(tokens.count + 1)-\(email)"
        tokens.insert(token)
        return token
    }

    func abmelden(token: String?) throws {
        try pruefen(token)
        tokens.remove(token!)
    }

    func dokumentSchreiben(token: String?, _ adresse: DokumentAdresse, basis: Int, dokument: Dokument) throws -> Schreibantwort {
        try pruefen(token)
        if fehlerBeiSchreiben.contains(adresse) { throw NetzFehler.serverFehler(status: 500, text: "Das hat nicht geklappt.") }
        guard dokument.adresse == adresse else { throw NetzFehler.abgelehnt(status: 400, text: "Kennung im Dokument passt nicht zur Adresse.") }
        if case .plan(let plan) = dokument {
            guard dokumente[.video(plan.videoId)] != nil else { throw NetzFehler.abgelehnt(status: 404, text: "Video nicht gefunden.") }
            // Schon ein Plan mit anderer Kennung: 409 mit dem vorhandenen Plan (FKA, M4).
            if let da = dokumente[adresse], let daPlan = da.dokument.plan, daPlan.id != plan.id {
                return .konflikt(version: da.version, dokument: da.dokument)
            }
        }
        if case .schnitt(let schnitt) = dokument {
            guard dokumente[.video(schnitt.videoId)] != nil else { throw NetzFehler.abgelehnt(status: 404, text: "Video nicht gefunden.") }
            // Schon ein Schnitt-Dokument mit anderer Kennung: 409 mit dem vorhandenen (wie beim Plan, S24).
            if let da = dokumente[adresse], let daSchnitt = da.dokument.schnitt, daSchnitt.id != schnitt.id {
                return .konflikt(version: da.version, dokument: da.dokument)
            }
            guard dokument.maengel.isEmpty else { throw NetzFehler.abgelehnt(status: 400, text: "Schnitt-Dokument ungültig.") }
        }
        if case .postblatt(let blatt) = dokument {
            guard dokumente[.video(blatt.videoId)] != nil else { throw NetzFehler.abgelehnt(status: 404, text: "Video nicht gefunden.") }
            let seine = postlaeufe(video: blatt.videoId)
            // Wie der Server: ein festes Blatt lehnt jede Änderung ab (409 mit Satz, Version unverändert).
            if let da = dokumente[adresse]?.dokument.postblatt, PostFreigabe.istFest(da, laeufe: seine) {
                throw NetzFehler.abgelehnt(status: 409, text: BlattFehler.fest.satz)
            }
            // Eine neue Freigabe auf einer Plattform, auf der das Video schon da ist: 409 mit Satz.
            if blatt.freigegebenAm != nil, dokumente[adresse]?.dokument.postblatt?.freigegebenAm == nil {
                let schonDa = PostFreigabe.schonDa(blatt, laeufe: seine)
                if !schonDa.isEmpty { throw NetzFehler.abgelehnt(status: 409, text: BlattFehler.schonOnline(schonDa).satz) }
            }
        }
        let alt = dokumente[adresse]
        guard (alt?.version ?? 0) == basis else {
            return .konflikt(version: alt?.version ?? 0, dokument: alt?.dokument)
        }
        nummer += 1
        dokumente[adresse] = Eintrag(version: basis + 1, dokument: dokument.mitVersion(basis + 1), nummer: nummer)
        return .gespeichert(version: basis + 1)
    }

    func standHolen(token: String?, seit: Int) throws -> ServerStand {
        try pruefen(token)
        let neu = dokumente.values.filter { $0.nummer > seit }.sorted { $0.nummer < $1.nummer }
            .map { Basis(version: $0.version, dokument: $0.dokument) }
        let neuAuftraege = auftraege.values.filter { $0.nummer > seit }.sorted { $0.nummer < $1.nummer }.map(\.stand)
        let neuLaeufe = laeufe.values.filter { $0.nummer > seit }.sorted { $0.nummer < $1.nummer }.map(\.lauf)
        return ServerStand(seit: seit, bis: nummer, dokumente: neu, auftraege: neuAuftraege, postlaeufe: neuLaeufe)
    }

    func ereignisseSenden(token: String?, dreh: Kennung, _ liste: [Ereignis]) throws -> EreignisAntwort {
        try pruefen(token)
        guard liste.count <= 500 else { throw NetzFehler.abgelehnt(status: 413, text: "Höchstens 500 Ereignisse je Anfrage.") }
        // Wie der Server: ein Ereignis, das das Daten-Format ablehnt, lehnt den ganzen Block ab (400).
        guard liste.allSatisfy({ $0.maengel.isEmpty }) else { throw NetzFehler.abgelehnt(status: 400, text: "Ereignis passt nicht zum Daten-Format.") }
        var da = ereignisse[dreh] ?? []
        var bekannt = Set(da.map(\.id))
        var neu = 0
        for e in liste where !bekannt.contains(e.id) {
            da.append(e)
            bekannt.insert(e.id)
            neu += 1
        }
        ereignisse[dreh] = da
        return EreignisAntwort(neu: neu, schonDa: liste.count - neu)
    }

    func auftragAnlegen(token: String?, _ auftrag: ClaudeAuftrag) throws -> AuftragStand {
        try pruefen(token)
        guard dokumente[.video(auftrag.videoId)] != nil else { throw NetzFehler.abgelehnt(status: 404, text: "Video nicht gefunden.") }
        if let da = auftraege[auftrag.id] { return da.stand }
        var neu = auftrag
        neu.status = .offen
        neu.angelegtAm = uhr()
        nummer += 1
        let stand = AuftragStand(version: 1, auftrag: neu)
        auftraege[auftrag.id] = AuftragEintrag(stand: stand, nummer: nummer)
        return stand
    }

    func auftraegeHolen(token: String?, nurOffene: Bool) throws -> [AuftragStand] {
        try pruefen(token)
        return auftraege.values.map(\.stand).filter { !nurOffene || $0.auftrag.status == .offen }
            .sorted { ($0.auftrag.angelegtAm, $0.auftrag.id) < ($1.auftrag.angelegtAm, $1.auftrag.id) }
    }

    func auftragAendern(token: String?, _ id: Kennung, basis: Int, _ aenderung: AuftragAenderung) throws -> AuftragAntwort {
        try pruefen(token)
        guard var e = auftraege[id] else { throw NetzFehler.abgelehnt(status: 404, text: "Auftrag nicht gefunden.") }
        guard e.stand.version == basis else { return .konflikt(e.stand) }
        switch aenderung {
        case .vonHand:
            guard e.stand.auftrag.status == .offen else {
                throw NetzFehler.abgelehnt(status: 400, text: "Nur ein offener Auftrag kann auf von_hand gesetzt werden.")
            }
            e.stand.auftrag.status = .vonHand
        case .entscheidung(let entscheidung):
            guard e.stand.auftrag.vorschlag != nil, e.stand.auftrag.vorschlagEntscheidung == nil else {
                throw NetzFehler.abgelehnt(status: 400, text: "Über diesen Vorschlag ist schon entschieden.")
            }
            e.stand.auftrag.vorschlagEntscheidung = entscheidung
        }
        e.stand.version += 1
        nummer += 1
        e.nummer = nummer
        auftraege[id] = e
        return .gespeichert(e.stand)
    }

    func claudeEmpfehlungenHolen(token: String?, dreh: Kennung) throws -> [ClaudeEmpfehlung] {
        try pruefen(token)
        return claudeEmpfehlungen[dreh] ?? []
    }

    func kanalZahlenHolen(token: String?, kanal: Kennung) throws -> KanalZahlen {
        try pruefen(token)
        guard let zahlen = kanalZahlen[kanal] else { throw NetzFehler.abgelehnt(status: 404, text: "Zahlen nicht gefunden.") }
        return zahlen
    }

    func postblattHolen(token: String?, video: Kennung) throws -> Basis? {
        try pruefen(token)
        return dokument(.postblatt(video: video))
    }

    func dateienHolen(token: String?, kanal: Kennung) throws -> [Datei] {
        try pruefen(token)
        return (dateien[kanal] ?? []).sorted { $0.geaendertAm > $1.geaendertAm }
    }

    func postenStarten(token: String?, video: Kennung, version: Int) throws -> PostenAntwort {
        try pruefen(token)
        guard let da = dokumente[.postblatt(video: video)], let blatt = da.dokument.postblatt else {
            throw NetzFehler.abgelehnt(status: 404, text: "Post-Blatt nicht gefunden.")
        }
        guard blatt.freigegebenAm != nil else {
            return .abgewiesen(satz: "Das Blatt ist nicht freigegeben.", hinweise: [])
        }
        guard blatt.version == version else {
            return .abgewiesen(satz: "Das Blatt hat sich geändert. Bitte noch einmal freigeben.", hinweise: [])
        }
        var ergebnis: [PostLauf] = []
        for plattform in blatt.eingeschaltet {
            // Derselbe Lauf, wenn es ihn für diese Freigabe schon gibt (der Server legt keinen zweiten an).
            if let schon = laeufe.values.map(\.lauf).first(where: {
                $0.videoId == video && $0.plattform == plattform && $0.postblattVersion == blatt.version
            }) {
                ergebnis.append(schon)
                continue
            }
            let lauf = PostLauf(
                videoId: video, postblattId: blatt.id, postblattVersion: blatt.version, dateiId: blatt.dateiId,
                plattform: plattform, zustand: .wartetAufPC, geplantFuer: blatt.zeitpunkt, geaendertAm: uhr())
            nummer += 1
            laeufe[lauf.id] = LaufEintrag(lauf: lauf, nummer: nummer, nachsehen: false)
            ergebnis.append(lauf)
        }
        return .gestartet(ergebnis)
    }

    func absagen(token: String?, video: Kennung, plattform: Plattform) throws -> AbsageAntwort {
        try pruefen(token)
        let seine = laeufe.values.filter { $0.lauf.videoId == video && $0.lauf.plattform == plattform }
            .max { ($0.lauf.geaendertAm, $0.nummer) < ($1.lauf.geaendertAm, $1.nummer) }
        guard var e = seine else { throw NetzFehler.abgelehnt(status: 404, text: "Es gibt keinen Post-Lauf.") }
        if let grund = PostZustandSatz.absagenGrund(e.lauf, jetzt: uhr()) {
            return .nichtMoeglich(satz: grund, lauf: e.lauf)
        }
        let warAbgesagt = e.lauf.zustand == .abgesagt
        let unsicher = e.nachsehen && e.lauf.zustand == .fehler
        if !warAbgesagt {
            e.lauf.zustand = .abgesagt
            e.lauf.naechsterVersuchAm = nil
            e.lauf.hinweis = nil
            e.lauf.geaendertAm = uhr()
            e.nachsehen = false
            nummer += 1
            e.nummer = nummer
            laeufe[e.lauf.id] = e
        }
        return .abgesagt(e.lauf, satz: unsicher ? PostZustandSatz.absagenUnsicherSatz(plattform) : nil)
    }

    func claudeVerbindungenHolen(token: String?) throws -> [ClaudeVerbindung] {
        try pruefen(token)
        return claudeClients
    }

    func claudeVerbindungTrennen(token: String?, id: String) throws {
        try pruefen(token)
        guard let stelle = claudeClients.firstIndex(where: { $0.id == id }) else {
            throw NetzFehler.abgelehnt(status: 404, text: "Verbindung nicht gefunden.")
        }
        claudeClients.remove(at: stelle)
    }

    func verbindungenHolen(token: String?, kanal: Kennung) throws -> [Verbindung] {
        try pruefen(token)
        return verbindungen[kanal] ?? []
    }

    func verbindungStarten(token: String?, kanal: Kennung, plattform: Plattform) throws -> VerbindungStart {
        try pruefen(token)
        guard plattform == .youtube || plattform == .instagram else {
            throw NetzFehler.abgelehnt(status: 400, text: "\(plattform.name) gibt es hier noch nicht.")
        }
        let einmal = Kennung().text
        return VerbindungStart(adresse: "https://cutr.test/verbindung/los/\(einmal)",
                               giltBis: Zeitpunkt(millisekunden: uhr().millisekunden + 300_000))
    }

    func verbindungTrennen(token: String?, kanal: Kennung, plattform: Plattform) throws -> VerbindungGetrennt {
        try pruefen(token)
        var liste = verbindungen[kanal] ?? []
        guard let index = liste.firstIndex(where: { $0.plattform == plattform }) else {
            throw NetzFehler.abgelehnt(status: 404, text: "Keine Verbindung.")
        }
        liste[index].status = .getrennt
        verbindungen[kanal] = liste
        return VerbindungGetrennt(plattform: plattform, widerruf: .ok)
    }

    private func pruefen(_ token: String?) throws {
        if gestoert { throw NetzFehler.serverFehler(status: 503, text: "Gerade nicht.") }
        guard let token, tokens.contains(token) else { throw NetzFehler.abgemeldet }
    }
}

/// Ein Gerät am nachgestellten Server, mit Schaltern für die Tests.
public actor TestNetz: Netz {
    public let server: TestServer
    private let sitzung: any TokenAblage
    /// Kein Netz: jede Anfrage endet mit `keinNetz`.
    public var ohneNetz = false
    /// Die wievielte der nächsten Anfragen (0 = die nächste) erreicht den Server, aber ihre Antwort geht verloren (`keinNetz`).
    public var antwortVerlierenNach: Int?
    /// Jede Anfrage, die den Server erreicht hat, z. B. `PUT /videos/…/plan basis=4`.
    public private(set) var protokoll: [String] = []

    public init(server: TestServer, sitzung: any TokenAblage = TokenImSpeicher()) {
        self.server = server
        self.sitzung = sitzung
    }

    public func netzAus() { ohneNetz = true }
    public func netzAn() { ohneNetz = false }
    /// Nach `nachAnfragen` gelungenen Anfragen geht die Antwort der nächsten verloren (die Anfrage selbst wirkt).
    public func naechsteAntwortVerlieren(nachAnfragen: Int = 0) { antwortVerlierenNach = nachAnfragen }
    public func protokollLeeren() { protokoll.removeAll() }

    /// Meldet das Gerät direkt an (Code anfordern und eingeben), für Tests, die nicht die Anmeldung prüfen.
    public func schnellAnmelden(email: String = "nathan@beispiel.test") async throws {
        try await codeAnfordern(email: email)
        let code = await server.code(an: email) ?? ""
        try await anmelden(email: email, code: code)
    }

    private func anfrage<T: Sendable>(_ text: String, _ arbeit: @Sendable () async throws -> T) async throws -> T {
        guard !ohneNetz else { throw NetzFehler.keinNetz("Flugmodus") }
        protokoll.append(text)
        let ergebnis: T
        do {
            ergebnis = try await arbeit()
        } catch NetzFehler.abgemeldet {
            sitzung.schreiben(nil)
            throw NetzFehler.abgemeldet
        }
        if let nach = antwortVerlierenNach {
            if nach == 0 {
                antwortVerlierenNach = nil
                throw NetzFehler.keinNetz("Antwort verloren")
            }
            antwortVerlierenNach = nach - 1
        }
        return ergebnis
    }

    public func codeAnfordern(email: String) async throws {
        try await anfrage("POST code \(email)") { await self.server.codeAnfordern(email: email) }
    }

    public func anmelden(email: String, code: String) async throws {
        let token = try await anfrage("POST anmelden \(email)") { try await self.server.anmelden(email: email, code: code) }
        sitzung.schreiben(token)
    }

    public func abmelden() async throws {
        let token = sitzung.lesen()
        sitzung.schreiben(nil)
        try await anfrage("POST abmelden") { try await self.server.abmelden(token: token) }
    }

    public func istAngemeldet() async -> Bool { sitzung.lesen() != nil }

    public func dokumentSchreiben(_ adresse: DokumentAdresse, basis: Int, dokument: Dokument) async throws -> Schreibantwort {
        let token = sitzung.lesen()
        return try await anfrage("PUT \(adresse.weg) basis=\(basis)") {
            try await self.server.dokumentSchreiben(token: token, adresse, basis: basis, dokument: dokument)
        }
    }

    public func standHolen(seit: Int) async throws -> ServerStand {
        let token = sitzung.lesen()
        return try await anfrage("GET /stand?seit=\(seit)") { try await self.server.standHolen(token: token, seit: seit) }
    }

    public func ereignisseSenden(dreh: Kennung, _ ereignisse: [Ereignis]) async throws -> EreignisAntwort {
        let token = sitzung.lesen()
        return try await anfrage("POST /drehs/\(dreh.text)/ereignisse \(ereignisse.count)") {
            try await self.server.ereignisseSenden(token: token, dreh: dreh, ereignisse)
        }
    }

    public func auftragAnlegen(_ auftrag: ClaudeAuftrag) async throws -> AuftragStand {
        let token = sitzung.lesen()
        return try await anfrage("POST /videos/\(auftrag.videoId.text)/auftraege") {
            try await self.server.auftragAnlegen(token: token, auftrag)
        }
    }

    public func auftraegeHolen(nurOffene: Bool) async throws -> [AuftragStand] {
        let token = sitzung.lesen()
        return try await anfrage("GET /auftraege") { try await self.server.auftraegeHolen(token: token, nurOffene: nurOffene) }
    }

    public func auftragAendern(_ id: Kennung, basis: Int, _ aenderung: AuftragAenderung) async throws -> AuftragAntwort {
        let token = sitzung.lesen()
        return try await anfrage("PUT /auftraege/\(id.text) basis=\(basis)") {
            try await self.server.auftragAendern(token: token, id, basis: basis, aenderung)
        }
    }

    public func claudeEmpfehlungenHolen(dreh: Kennung) async throws -> [ClaudeEmpfehlung] {
        let token = sitzung.lesen()
        return try await anfrage("GET /drehs/\(dreh.text)/empfehlungen") {
            try await self.server.claudeEmpfehlungenHolen(token: token, dreh: dreh)
        }
    }

    public func kanalZahlenHolen(kanal: Kennung) async throws -> KanalZahlen {
        let token = sitzung.lesen()
        return try await anfrage("GET /kanaele/\(kanal.text)/zahlen") {
            try await self.server.kanalZahlenHolen(token: token, kanal: kanal)
        }
    }

    public func postblattHolen(video: Kennung) async throws -> Basis? {
        let token = sitzung.lesen()
        return try await anfrage("GET /videos/\(video.text)/postblatt") {
            try await self.server.postblattHolen(token: token, video: video)
        }
    }

    public func dateienHolen(kanal: Kennung) async throws -> [Datei] {
        let token = sitzung.lesen()
        return try await anfrage("GET /dateien?kanal=\(kanal.text)") {
            try await self.server.dateienHolen(token: token, kanal: kanal)
        }
    }

    public func postenStarten(video: Kennung, version: Int) async throws -> PostenAntwort {
        let token = sitzung.lesen()
        return try await anfrage("POST /videos/\(video.text)/posten version=\(version)") {
            try await self.server.postenStarten(token: token, video: video, version: version)
        }
    }

    public func absagen(video: Kennung, plattform: Plattform) async throws -> AbsageAntwort {
        let token = sitzung.lesen()
        return try await anfrage("POST /videos/\(video.text)/posten/\(plattform.rawValue)/absagen") {
            try await self.server.absagen(token: token, video: video, plattform: plattform)
        }
    }

    public func claudeVerbindungenHolen() async throws -> [ClaudeVerbindung] {
        let token = sitzung.lesen()
        return try await anfrage("GET /claude_verbindungen") {
            try await self.server.claudeVerbindungenHolen(token: token)
        }
    }

    public func claudeVerbindungTrennen(id: String) async throws {
        let token = sitzung.lesen()
        try await anfrage("DELETE /claude_verbindungen/\(id)") {
            try await self.server.claudeVerbindungTrennen(token: token, id: id)
        }
    }

    public func verbindungenHolen(kanal: Kennung) async throws -> [Verbindung] {
        let token = sitzung.lesen()
        return try await anfrage("GET /kanaele/\(kanal.text)/verbindungen") {
            try await self.server.verbindungenHolen(token: token, kanal: kanal)
        }
    }

    public func verbindungStarten(kanal: Kennung, plattform: Plattform) async throws -> VerbindungStart {
        let token = sitzung.lesen()
        return try await anfrage("POST /kanaele/\(kanal.text)/verbindungen/\(plattform.rawValue)/start") {
            try await self.server.verbindungStarten(token: token, kanal: kanal, plattform: plattform)
        }
    }

    public func verbindungTrennen(kanal: Kennung, plattform: Plattform) async throws -> VerbindungGetrennt {
        let token = sitzung.lesen()
        return try await anfrage("DELETE /kanaele/\(kanal.text)/verbindungen/\(plattform.rawValue)") {
            try await self.server.verbindungTrennen(token: token, kanal: kanal, plattform: plattform)
        }
    }
}
