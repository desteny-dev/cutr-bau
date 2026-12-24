import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Auftrag 11: der echte Server (Cloudflare Worker), Wege aus `server/WEGE.md`. Die Adresse ist eine Einstellung.
// Das Token kommt aus der `TokenAblage` (auf dem iPhone der Schlüsselbund) und geht als `Authorization: Bearer` mit.
// Die App sendet keinen Origin-Kopf; ändernde Anfragen haben `Content-Type: application/json`.

/// Eine HTTP-Anfrage (ohne URLSession, damit die Tests sie prüfen können).
public struct HTTPAnfrage: Hashable, Sendable {
    public var methode: String
    public var url: URL
    public var kopf: [String: String]
    public var koerper: Data?

    public init(methode: String, url: URL, kopf: [String: String] = [:], koerper: Data? = nil) {
        self.methode = methode
        self.url = url
        self.kopf = kopf
        self.koerper = koerper
    }
}

/// Eine HTTP-Antwort.
public struct HTTPAntwort: Hashable, Sendable {
    public var status: Int
    public var daten: Data

    public init(status: Int, daten: Data) {
        self.status = status
        self.daten = daten
    }
}

/// Schickt eine Anfrage ab. Wirft nur, wenn keine Antwort kam (kein Netz, Zeitüberschreitung).
public protocol Transport: Sendable {
    func senden(_ anfrage: HTTPAnfrage) async throws -> HTTPAntwort
}

/// Transport über URLSession (ohne Cookies; die Sitzung ist nur das Bearer-Token).
public final class URLSessionTransport: Transport, @unchecked Sendable {
    private let sitzung: URLSession

    public init(zeitlimitSekunden: Double = 30) {
        let einstellung = URLSessionConfiguration.ephemeral
        einstellung.timeoutIntervalForRequest = zeitlimitSekunden
        einstellung.httpShouldSetCookies = false
        sitzung = URLSession(configuration: einstellung)
    }

    public func senden(_ anfrage: HTTPAnfrage) async throws -> HTTPAntwort {
        var r = URLRequest(url: anfrage.url)
        r.httpMethod = anfrage.methode
        for (name, wert) in anfrage.kopf { r.setValue(wert, forHTTPHeaderField: name) }
        r.httpBody = anfrage.koerper
        let anfrageFertig = r
        return try await withCheckedThrowingContinuation { (fortsetzung: CheckedContinuation<HTTPAntwort, any Error>) in
            let aufgabe = sitzung.dataTask(with: anfrageFertig) { daten, antwort, fehler in
                if let fehler {
                    fortsetzung.resume(throwing: NetzFehler.keinNetz(fehler.localizedDescription))
                } else if let http = antwort as? HTTPURLResponse {
                    fortsetzung.resume(returning: HTTPAntwort(status: http.statusCode, daten: daten ?? Data()))
                } else {
                    fortsetzung.resume(throwing: NetzFehler.keinNetz("Keine Antwort."))
                }
            }
            aufgabe.resume()
        }
    }
}

/// Der echte Server.
public struct ServerNetz: Netz {
    /// Adresse des Servers, z. B. `https://cutr.example.workers.dev` oder `http://127.0.0.1:8787` (Einstellung).
    public let adresse: URL
    public let sitzung: any TokenAblage
    public let transport: any Transport

    public init(adresse: URL, sitzung: any TokenAblage, transport: any Transport = URLSessionTransport()) {
        self.adresse = adresse
        self.sitzung = sitzung
        self.transport = transport
    }

    // MARK: Anmeldung

    public func codeAnfordern(email: String) async throws {
        _ = try await anfrage("POST", "/api/auth/email-otp/send-verification-otp",
                              CodeAnforderung(email: email, type: "sign-in"), mitToken: false)
    }

    public func anmelden(email: String, code: String) async throws {
        let antwort = try await anfrage("POST", "/api/auth/sign-in/email-otp", Anmeldung(email: email, otp: code), mitToken: false)
        let gelesen = try lesen(AnmeldeAntwort.self, antwort.daten)
        guard !gelesen.token.isEmpty else { throw NetzFehler.antwortUnlesbar("Kein Token.") }
        sitzung.schreiben(gelesen.token)
    }

    public func abmelden() async throws {
        guard let token = sitzung.lesen() else { return }
        // Das Token wird vergessen, egal was der Server sagt; ohne Netz bleibt nur die Sitzung dort bis zum Ablauf.
        sitzung.schreiben(nil)
        do {
            _ = try await anfrage("POST", "/api/auth/sign-out", Leer(), token: token)
        } catch NetzFehler.abgemeldet {
            return
        }
    }

    public func istAngemeldet() async -> Bool { sitzung.lesen() != nil }

    // MARK: Daten

    public func dokumentSchreiben(_ adresse: DokumentAdresse, basis: Int, dokument: Dokument) async throws -> Schreibantwort {
        let antwort = try await anfrage("PUT", "/api/v1" + adresse.weg, DokumentUmschlag(basis: basis, dokument: dokument), erlaubt: [409])
        if antwort.status == 409 {
            if adresse.art == .postblatt {
                // Das Blatt hat zwei Arten 409: Konflikt (mit `version` und `dokument`) und eine Absage mit Satz
                // („fest“, „Plattform schon da“): ohne `version` oder mit der alten. Die Absage ist kein Konflikt (nie wiederholen).
                let k = try lesen(BlattKonflikt.self, antwort.daten)
                if let satz = k.error, (k.version ?? 0) <= basis {
                    throw NetzFehler.abgelehnt(status: 409, text: satz)
                }
                guard let version = k.version else { throw NetzFehler.antwortUnlesbar("409 ohne Version.") }
                return .konflikt(version: version, dokument: try ServerNetz.dokumentLesen(adresse.art, antwort.daten))
            }
            let v = try lesen(NurVersion.self, antwort.daten)
            return .konflikt(version: v.version, dokument: try ServerNetz.dokumentLesen(adresse.art, antwort.daten))
        }
        return .gespeichert(version: try lesen(NurVersion.self, antwort.daten).version)
    }

    public func standHolen(seit: Int) async throws -> ServerStand {
        let antwort = try await anfrage("GET", "/api/v1/stand?seit=\(max(0, seit))", Optional<Leer>.none)
        let s = try lesen(StandAntwort.self, antwort.daten)
        return ServerStand(seit: s.seit, bis: s.bis,
                           dokumente: s.dokumente.map { Basis(version: $0.version, dokument: $0.dokument) },
                           auftraege: s.auftraege,
                           postlaeufe: (s.postlaeufe ?? []).map(\.dokument))
    }

    public func ereignisseSenden(dreh: Kennung, _ ereignisse: [Ereignis]) async throws -> EreignisAntwort {
        let antwort = try await anfrage("POST", "/api/v1/drehs/\(dreh.text)/ereignisse", EreignisListe(ereignisse: ereignisse))
        let e = try lesen(EreignisZahlen.self, antwort.daten)
        return EreignisAntwort(neu: e.neu, schonDa: e.schonDa)
    }

    // MARK: Claude-Aufträge

    public func auftragAnlegen(_ auftrag: ClaudeAuftrag) async throws -> AuftragStand {
        let antwort = try await anfrage("POST", "/api/v1/videos/\(auftrag.videoId.text)/auftraege",
                                        AuftragNeu(id: auftrag.id, art: auftrag.art, angaben: auftrag.angaben))
        return try lesen(AuftragStand.self, antwort.daten)
    }

    public func auftraegeHolen(nurOffene: Bool) async throws -> [AuftragStand] {
        let antwort = try await anfrage("GET", "/api/v1/auftraege" + (nurOffene ? "?offen=1" : ""), Optional<Leer>.none)
        return try lesen(AuftragListe.self, antwort.daten).auftraege
    }

    public func auftragAendern(_ id: Kennung, basis: Int, _ aenderung: AuftragAenderung) async throws -> AuftragAntwort {
        let koerper: AuftragSetzen
        switch aenderung {
        case .vonHand: koerper = AuftragSetzen(basis: basis, status: .vonHand, vorschlagEntscheidung: nil)
        case .entscheidung(let e): koerper = AuftragSetzen(basis: basis, status: nil, vorschlagEntscheidung: e)
        }
        let antwort = try await anfrage("PUT", "/api/v1/auftraege/\(id.text)", koerper, erlaubt: [409])
        let stand = try lesen(AuftragStand.self, antwort.daten)
        return antwort.status == 409 ? .konflikt(stand) : .gespeichert(stand)
    }

    // MARK: Claude verbinden

    public func claudeVerbindungenHolen() async throws -> [ClaudeVerbindung] {
        let antwort = try await anfrage("GET", "/api/v1/claude_verbindungen", Optional<Leer>.none)
        return try lesen(ClaudeVerbindungListe.self, antwort.daten).verbindungen
    }

    public func claudeVerbindungTrennen(id: String) async throws {
        // Die Kennung kommt vom Server; sie steht im Weg, darum nur erlaubte Zeichen (sonst gibt es sie nicht).
        guard !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else {
            throw NetzFehler.abgelehnt(status: 404, text: "Verbindung nicht gefunden.")
        }
        _ = try await anfrage("DELETE", "/api/v1/claude_verbindungen/\(id)", Optional<Leer>.none)
    }

    // MARK: Zahlen

    public func kanalZahlenHolen(kanal: Kennung) async throws -> KanalZahlen {
        let antwort = try await anfrage("GET", "/api/v1/kanaele/\(kanal.text)/zahlen", Optional<Leer>.none)
        return try lesen(KanalZahlen.self, antwort.daten)
    }

    // MARK: Claude sieht den Dreh (VS12)

    public func claudeEmpfehlungenHolen(dreh: Kennung) async throws -> [ClaudeEmpfehlung] {
        let antwort = try await anfrage("GET", "/api/v1/drehs/\(dreh.text)/empfehlungen", Optional<Leer>.none)
        return try lesen(EmpfehlungListe.self, antwort.daten).empfehlungen.compactMap { z in
            guard let take = Kennung(text: z.takeId), let wert = AufnahmeBewertung(rawValue: z.wert) else { return nil }
            return ClaudeEmpfehlung(takeId: take, wert: wert)
        }
    }

    // MARK: Posten

    public func postblattHolen(video: Kennung) async throws -> Basis? {
        do {
            let antwort = try await anfrage("GET", "/api/v1/videos/\(video.text)/postblatt", Optional<Leer>.none)
            let u = try lesen(PostblattAntwort.self, antwort.daten)
            return Basis(version: u.version, dokument: .postblatt(u.dokument))
        } catch NetzFehler.abgelehnt(let status, _) where status == 404 {
            return nil
        }
    }

    public func dateienHolen(kanal: Kennung) async throws -> [Datei] {
        let antwort = try await anfrage("GET", "/api/v1/dateien?kanal=\(kanal.text)", Optional<Leer>.none)
        return try lesen(DateiListe.self, antwort.daten).dateien.map(\.datei)
    }

    public func postenStarten(video: Kennung, version: Int) async throws -> PostenAntwort {
        let antwort = try await anfrage("POST", "/api/v1/videos/\(video.text)/posten", PostenKoerper(version: version), erlaubt: [409])
        if antwort.status == 409 {
            let a = try lesen(PostenAbgewiesen.self, antwort.daten)
            return .abgewiesen(satz: a.error ?? "", hinweise: (a.hinweise ?? []).map { PlattformSatz(plattform: $0.plattform, satz: $0.satz) })
        }
        return .gestartet(try lesen(PostlaufListe.self, antwort.daten).postlaeufe)
    }

    public func absagen(video: Kennung, plattform: Plattform) async throws -> AbsageAntwort {
        let antwort = try await anfrage("POST", "/api/v1/videos/\(video.text)/posten/\(plattform.rawValue)/absagen", Leer(), erlaubt: [409])
        if antwort.status == 409 {
            let a = try lesen(AbsageNein.self, antwort.daten)
            return .nichtMoeglich(satz: a.error ?? "", lauf: a.postlauf)
        }
        let a = try lesen(AbsageJa.self, antwort.daten)
        return .abgesagt(a.postlauf, satz: a.satz)
    }

    // MARK: Verbindungen

    public func verbindungenHolen(kanal: Kennung) async throws -> [Verbindung] {
        let antwort = try await anfrage("GET", "/api/v1/kanaele/\(kanal.text)/verbindungen", Optional<Leer>.none)
        return try lesen(VerbindungListe.self, antwort.daten).verbindungen
    }

    public func verbindungStarten(kanal: Kennung, plattform: Plattform) async throws -> VerbindungStart {
        let antwort = try await anfrage("POST", "/api/v1/kanaele/\(kanal.text)/verbindungen/\(plattform.rawValue)/start", Leer())
        let s = try lesen(StartAntwort.self, antwort.daten)
        return VerbindungStart(adresse: s.adresse, giltBis: s.giltBis)
    }

    public func verbindungTrennen(kanal: Kennung, plattform: Plattform) async throws -> VerbindungGetrennt {
        let antwort = try await anfrage("DELETE", "/api/v1/kanaele/\(kanal.text)/verbindungen/\(plattform.rawValue)", Optional<Leer>.none)
        let g = try lesen(GetrenntAntwort.self, antwort.daten)
        return VerbindungGetrennt(plattform: g.plattform, widerruf: g.widerruf)
    }

    // MARK: intern

    /// Schickt eine Anfrage. 2xx und die Codes in `erlaubt` kommen zurück; 401 meldet ab; 400, 404 (Ding fehlt), 413 → abgelehnt;
    /// 403, 405, 408, 429 und unbekannter Weg → keinNetz; 5xx → serverFehler (beides: die Schlange bleibt vorerst).
    private func anfrage<K: Encodable>(_ methode: String, _ weg: String, _ koerper: K?, mitToken: Bool = true,
                                       token: String? = nil, erlaubt: Set<Int> = []) async throws -> HTTPAntwort {
        var text = adresse.absoluteString
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text + weg) else { throw NetzFehler.abgelehnt(status: 0, text: "Server-Adresse ungültig.") }
        var kopf = ["Accept": "application/json"]
        let benutzt = token ?? (mitToken ? sitzung.lesen() : nil)
        if mitToken || token != nil {
            guard let benutzt else { throw NetzFehler.abgemeldet }
            kopf["Authorization"] = "Bearer \(benutzt)"
        }
        var daten: Data?
        if let koerper {
            let kodierer = JSONEncoder()
            kodierer.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            daten = try kodierer.encode(koerper)
            kopf["Content-Type"] = "application/json"
        }
        let antwort = try await transport.senden(HTTPAnfrage(methode: methode, url: url, kopf: kopf, koerper: daten))
        switch antwort.status {
        case 200..<300:
            return antwort
        case let s where erlaubt.contains(s):
            return antwort
        case 401:
            // Nur vergessen, wenn das Token noch dasselbe ist (nicht ein neues aus einer Anmeldung in der Zwischenzeit).
            if mitToken, let benutzt, sitzung.lesen() == benutzt { sitzung.schreiben(nil) }
            throw NetzFehler.abgemeldet
        case 403, 405, 408, 429:
            // 403/405 meint die Anfrage selbst (Herkunft, Methode), nicht die Daten: Schritte bleiben in der Schlange.
            throw NetzFehler.keinNetz("Server antwortet \(antwort.status): \(ServerNetz.fehlerText(antwort.daten))")
        case 500...:
            throw NetzFehler.serverFehler(status: antwort.status, text: ServerNetz.fehlerText(antwort.daten))
        case 404 where ServerNetz.fehlerText(antwort.daten) == "not_found":
            // Den Weg gibt es nicht (falsche Server-Adresse?): nichts verwerfen.
            throw NetzFehler.keinNetz("Weg nicht gefunden, Server-Adresse prüfen")
        default:
            throw NetzFehler.abgelehnt(status: antwort.status, text: ServerNetz.fehlerText(antwort.daten))
        }
    }

    private func lesen<T: Decodable>(_ typ: T.Type, _ daten: Data) throws -> T {
        do {
            return try JSONDecoder().decode(typ, from: daten)
        } catch {
            throw NetzFehler.antwortUnlesbar(String(describing: error))
        }
    }

    static func fehlerText(_ daten: Data) -> String {
        (try? JSONDecoder().decode(FehlerAntwort.self, from: daten))?.error ?? String(decoding: daten.prefix(200), as: UTF8.self)
    }

    /// Liest `dokument` aus einer Antwort `{ version, dokument? }` als Dokument der Art.
    static func dokumentLesen(_ art: DokumentArt, _ daten: Data) throws -> Dokument? {
        let d = JSONDecoder()
        do {
            switch art {
            case .kanal: return try d.decode(Huelle<Kanal>.self, from: daten).dokument.map { .kanal($0) }
            case .format: return try d.decode(Huelle<Format>.self, from: daten).dokument.map { .format($0) }
            case .video: return try d.decode(Huelle<Video>.self, from: daten).dokument.map { .video($0) }
            case .plan: return try d.decode(Huelle<Plan>.self, from: daten).dokument.map { .plan($0) }
            case .dreh: return try d.decode(Huelle<Dreh>.self, from: daten).dokument.map { .dreh($0) }
            case .schnitt: return try d.decode(Huelle<SchnittDokument>.self, from: daten).dokument.map { .schnitt($0) }
            case .postblatt: return try d.decode(Huelle<PostBlatt>.self, from: daten).dokument.map { .postblatt($0) }
            case .ort: return try d.decode(Huelle<Ort>.self, from: daten).dokument.map { .ort($0) }
            }
        } catch {
            throw NetzFehler.antwortUnlesbar(String(describing: error))
        }
    }
}

// MARK: Formate der Anfragen und Antworten

private struct Leer: Codable {}

private struct CodeAnforderung: Encodable {
    let email: String
    let type: String
}

private struct Anmeldung: Encodable {
    let email: String
    let otp: String
}

private struct AnmeldeAntwort: Decodable {
    let token: String
}

private struct FehlerAntwort: Decodable {
    let error: String
}

private struct NurVersion: Decodable {
    let version: Int
}

private struct Huelle<T: Decodable>: Decodable {
    let dokument: T?
}

/// `{ basis, dokument }`: das Dokument steht so darin, wie es im Daten-Format aussieht (ohne `art`).
private struct DokumentUmschlag: Encodable {
    let basis: Int
    let dokument: Dokument

    enum CodingKeys: String, CodingKey { case basis, dokument }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(basis, forKey: .basis)
        switch dokument {
        case .kanal(let d): try c.encode(d, forKey: .dokument)
        case .format(let d): try c.encode(d, forKey: .dokument)
        case .video(let d): try c.encode(d, forKey: .dokument)
        case .plan(let d): try c.encode(d, forKey: .dokument)
        case .dreh(let d): try c.encode(d, forKey: .dokument)
        case .schnitt(let d): try c.encode(d, forKey: .dokument)
        case .postblatt(let d): try c.encode(d, forKey: .dokument)
        case .ort(let d): try c.encode(d, forKey: .dokument)
        }
    }
}

/// Ein Eintrag in `GET /stand`: `{ art, id, version, dokument }`.
private struct StandDokument: Decodable {
    let version: Int
    let dokument: Dokument

    enum CodingKeys: String, CodingKey { case version }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        // `art` und `dokument` stehen im selben Objekt, genau wie Dokument sie liest.
        dokument = try Dokument(from: decoder)
    }
}

private struct StandAntwort: Decodable {
    let seit: Int
    let bis: Int
    let dokumente: [StandDokument]
    let auftraege: [AuftragStand]
    /// `[{ id, dokument }]`: die Post-Läufe. Älterer Server ohne dieses Feld: keine.
    let postlaeufe: [LaufEintrag]?
}

private struct LaufEintrag: Decodable {
    let dokument: PostLauf
}

private struct EreignisListe: Encodable {
    let ereignisse: [Ereignis]
}

private struct EreignisZahlen: Decodable {
    let neu: Int
    let schonDa: Int

    enum CodingKeys: String, CodingKey {
        case neu
        case schonDa = "schon_da"
    }
}

private struct AuftragNeu: Encodable {
    let id: Kennung
    let art: ClaudeAuftragArt
    let angaben: String
}

private struct AuftragListe: Decodable {
    let auftraege: [AuftragStand]
}

private struct AuftragSetzen: Encodable {
    let basis: Int
    let status: ClaudeAuftragStatus?
    let vorschlagEntscheidung: VorschlagEntscheidung?

    enum CodingKeys: String, CodingKey {
        case basis
        case status
        case vorschlagEntscheidung = "vorschlag_entscheidung"
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(basis, forKey: .basis)
        try c.encodeIfPresent(status, forKey: .status)
        try c.encodeIfPresent(vorschlagEntscheidung, forKey: .vorschlagEntscheidung)
    }
}

// MARK: Formate: Posten und Verbindungen (VK4)

private struct BlattKonflikt: Decodable {
    let error: String?
    let version: Int?
}

private struct PostblattAntwort: Decodable {
    let version: Int
    let dokument: PostBlatt
}

private struct EmpfehlungListe: Decodable {
    let empfehlungen: [EmpfehlungZeile]
}

private struct EmpfehlungZeile: Decodable {
    let takeId: String
    let wert: String

    enum CodingKeys: String, CodingKey {
        case takeId = "take_id"
        case wert
    }
}

private struct DateiListe: Decodable {
    let dateien: [DateiZeile]
}

private struct DateiZeile: Decodable {
    let datei: Datei
}

private struct PostenKoerper: Encodable {
    let version: Int
}

private struct PostlaufListe: Decodable {
    let postlaeufe: [PostLauf]
}

private struct HinweisZeile: Decodable {
    let plattform: Plattform
    let satz: String
}

private struct PostenAbgewiesen: Decodable {
    let error: String?
    let hinweise: [HinweisZeile]?
}

private struct AbsageJa: Decodable {
    let postlauf: PostLauf?
    let satz: String?
}

private struct AbsageNein: Decodable {
    let error: String?
    let postlauf: PostLauf?
}

private struct ClaudeVerbindungListe: Decodable {
    let verbindungen: [ClaudeVerbindung]
}

private struct VerbindungListe: Decodable {
    let verbindungen: [Verbindung]
}

private struct StartAntwort: Decodable {
    let adresse: String
    let giltBis: Zeitpunkt

    enum CodingKeys: String, CodingKey {
        case adresse
        case giltBis = "gilt_bis"
    }
}

private struct GetrenntAntwort: Decodable {
    let plattform: Plattform
    let widerruf: Widerruf
}
