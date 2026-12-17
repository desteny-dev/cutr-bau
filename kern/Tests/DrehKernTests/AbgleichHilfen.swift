import Foundation
@testable import DrehKern

/// Hilfen für die Abgleich-Tests (Auftrag 11): Day 13 auf einem nachgestellten Server und Geräte daran.
enum AbgleichHilfe {
    static let jetzt = Day13.jetzt
    static let uhr: @Sendable () -> Zeitpunkt = { Day13.jetzt }

    /// Teil 2 „Stand nach Tag 12“ und Teil 5 „Der Riss“ im Plan von Day 13.
    static let teil2 = Kennung(text: "61de3677-892f-4e01-b00d-33064bdc0e80")!
    static let teil5 = Kennung(text: "538c86ee-4728-49aa-a381-e3304b214178")!
    static let teil1 = Kennung(text: "609f06e9-6380-48d1-a74d-7c91865caa08")!

    static func plan() throws -> Plan { try Beispiele.lesen(Plan.self, "plan", "day13") }
    static func video() throws -> Video { try Beispiele.lesen(Video.self, "video", "day13") }
    static var videoId: Kennung { (try? video().id)! }
    static var planAdresse: DokumentAdresse { .plan(video: videoId) }
    static var videoAdresse: DokumentAdresse { .video(videoId) }

    struct Geraet {
        let dienst: AbgleichDienst
        let netz: TestNetz
        let speicher: SpeicherImArbeitsspeicher
    }

    /// Ein angemeldetes Gerät am Server (eigene Sitzung, eigener Speicher, wenn keiner übergeben wird).
    static func geraet(_ server: TestServer, speicher: SpeicherImArbeitsspeicher = SpeicherImArbeitsspeicher(),
                       email: String = "nathan@beispiel.test") async throws -> Geraet {
        let netz = TestNetz(server: server)
        try await netz.schnellAnmelden(email: email)
        let dienst = try AbgleichDienst(speicher: speicher, netz: netz, uhr: uhr)
        return Geraet(dienst: dienst, netz: netz, speicher: speicher)
    }

    /// Server mit Video und Plan von Day 13; der Plan steht in Version 4. Das Gerät hat alles geholt.
    static func day13() async throws -> (TestServer, Geraet) {
        let server = TestServer(uhr: uhr)
        await server.einspielen([.video(try video())])
        let plan = try plan()
        for _ in 0..<4 { await server.schreibenOhnePruefung(.plan(plan)) }
        let geraet = try await geraet(server)
        try await geraet.dienst.holen()
        await geraet.netz.protokollLeeren()
        return (server, geraet)
    }

    /// Titel eines Teils im Plan (nil, wenn es den Teil nicht gibt).
    static func titel(_ teil: Kennung, in dokument: Dokument?) -> String? {
        dokument?.plan?.alleTeile.first { $0.id == teil }?.titel
    }

    static func ereignisse(_ anzahl: Int, dreh: Kennung) -> [Ereignis] {
        let geraet = Kennung()
        return (0..<anzahl).map { i in
            Ereignis(drehId: dreh, geraetId: geraet, zeitMs: i * 1000, art: .merken)
        }
    }
}

/// Transport mit festen Antworten (für `ServerNetz`). Merkt sich jede Anfrage.
final class FesterTransport: Transport, @unchecked Sendable {
    private let schloss = NSLock()
    private var antworten: [HTTPAntwort]
    private var gemerkt: [HTTPAnfrage] = []

    init(_ antworten: [(Int, String)]) {
        self.antworten = antworten.map { HTTPAntwort(status: $0.0, daten: Data($0.1.utf8)) }
    }

    var anfragen: [HTTPAnfrage] {
        schloss.lock(); defer { schloss.unlock() }
        return gemerkt
    }

    private func naechste(_ anfrage: HTTPAnfrage) -> HTTPAntwort {
        schloss.lock(); defer { schloss.unlock() }
        gemerkt.append(anfrage)
        return antworten.isEmpty ? HTTPAntwort(status: 500, daten: Data()) : antworten.removeFirst()
    }

    func senden(_ anfrage: HTTPAnfrage) async throws -> HTTPAntwort {
        naechste(anfrage)
    }
}
