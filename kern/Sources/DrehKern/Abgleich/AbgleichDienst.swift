import Foundation

// Auftrag 11: der Abgleich eines Geräts. Verbindet die Regeln (`Abgleichstand`) mit Speicher und Netz.
// Jede Änderung wird zuerst auf dem Gerät gespeichert; gesendet wird in Reihenfolge, sobald es Netz gibt.

/// Wie ein Senden endete.
public enum Sendeende: Hashable, Sendable {
    /// Alles gesendet (Anzahl der vom Server bestätigten Schritte bzw. Ereignisse).
    case fertig(Int)
    /// Kein Netz oder Server nicht erreichbar: die Schlange bleibt liegen.
    case keinNetz(String)
    /// 401: abgemeldet. Die Schlange bleibt liegen, bis wieder jemand angemeldet ist.
    case abgemeldet
    /// Ein anderes Senden läuft gerade.
    case laeuftSchon
}

/// Feste Zahlen des Abgleichs (eine Stelle).
public enum DatenAbgleichRegeln {
    /// Ereignisse je Anfrage (der Server nimmt höchstens 500 und 512 KB).
    public static let ereignisBlock = 100
    /// Höchstens so viele „gleichzeitig geändert“ hintereinander je Senden, dann später weiter.
    public static let konflikteJeSenden = 20
    /// Bekommt derselbe Schritt so oft hintereinander 5xx und antwortet der Server sonst, wird er gemeldet (FKA, H2).
    public static let serverFehlerJeSchritt = 3
}

/// Wie eine Post-Handlung (Blatt ändern, freigeben, absagen …) ausging. Der Satz in `.abgelehnt` ist für den Nutzer geschrieben.
public enum PostAusgang: Hashable, Sendable {
    /// Auf dem Gerät gespeichert; geht mit dem nächsten Senden an den Server.
    case vorgemerkt
    /// Der Server hat den Post gestartet: die Läufe dieser Freigabe.
    case gestartet([PostLauf])
    /// Abgesagt. Der Satz sagt, wenn Cutr nicht sicher weiß, ob der Post draußen ist (bitte nachsehen).
    case abgesagt(satz: String?)
    /// Geht nicht; der Satz sagt, warum und was zu tun ist.
    case abgelehnt(String)
    /// Kein Netz oder Server nicht erreichbar: später noch einmal.
    case keinNetz(String)
    /// 401: abgemeldet.
    case abgemeldet
}

/// Der Abgleich eines Geräts mit dem Server. Ein Akteur: alles läuft nacheinander.
public actor AbgleichDienst {
    private let speicher: any Speicher
    private let netz: any Netz
    private let uhr: @Sendable () -> Zeitpunkt
    private var stand: Abgleichstand
    private var auftragListe: [AuftragStand]
    /// Die zuletzt geholten Post-Läufe (alle Videos) und Dateien (je Kanal); nur der Server ändert sie.
    private var postAblage: PostAblage
    private var sendetGerade = false
    private var ereignisseGehenGerade = false
    /// Der Server hat 401 geantwortet (bis zur nächsten Anmeldung).
    public private(set) var abgemeldet = false

    /// Lädt den gespeicherten Stand (Dokumente, Schlange, Claude-Aufträge).
    public init(speicher: any Speicher, netz: any Netz, uhr: @escaping @Sendable () -> Zeitpunkt = { Zeitpunkt(Date()) }) throws {
        self.speicher = speicher
        self.netz = netz
        self.uhr = uhr
        self.stand = Abgleichstand(basis: try speicher.basisAlle(), schlange: try speicher.schlangeLesen() ?? Schlange())
        self.auftragListe = try speicher.auftraegeLesen()
        self.postAblage = try speicher.postAblageLesen()
    }

    // MARK: Lesen

    /// Ein Dokument, wie das Gerät es zeigt (mit allen noch nicht gesendeten Schritten).
    public func dokument(_ adresse: DokumentAdresse) -> Dokument? { stand.ansicht(adresse) }

    /// Alle Dokumente, wie das Gerät sie zeigt.
    public var dokumente: [Dokument] { stand.ansichten }

    /// Noch nicht gesendete Schritte, in Reihenfolge.
    public var wartend: [Schritt] { stand.wartend }

    /// Die Liste „nicht übernommen“ für die Oberfläche.
    public var nichtUebernommen: [NichtUebernommen] { stand.schlange.nichtUebernommen }

    /// Der zuletzt bestätigte Stand eines Dokuments (Version auf dem Server).
    public func basis(_ adresse: DokumentAdresse) -> Basis? { stand.basis[adresse] }

    /// Bis zu dieser Änderungs-Nummer ist alles geholt.
    public var bis: Int { stand.schlange.bis }

    // MARK: Ändern

    /// Führt einen Schritt auf dem Gerät aus (sofort gespeichert) und merkt ihn zum Senden vor.
    @discardableResult
    public func ausfuehren(_ schritt: Schritt) throws -> Vormerkung {
        let ergebnis = stand.vormerken(schritt)
        if case .angewendet = ergebnis { try speicher.schlangeSchreiben(stand.schlange) }
        return ergebnis
    }

    /// Die Liste „nicht übernommen“ wurde gezeigt.
    public func nichtUebernommenGelesen() throws {
        stand.nichtUebernommenGelesen()
        try speicher.schlangeSchreiben(stand.schlange)
    }

    // MARK: Senden und Holen

    /// Sendet die wartenden Schritte in Reihenfolge, je Schritt ein `PUT`.
    public func senden() async -> Sendeende {
        guard !sendetGerade else { return .laeuftSchon }
        sendetGerade = true
        defer { sendetGerade = false }
        var bestaetigt = 0
        var konflikte = 0
        // Hat der Server bei diesem Senden schon auf etwas anderes geantwortet? (Nur dann liegt ein 5xx am Schritt.)
        var serverAntwortet = false
        while let sendung = stand.naechsteSendung(jetzt: uhr()) {
            do {
                try speicher.schlangeSchreiben(stand.schlange)
                let antwort = try await netz.dokumentSchreiben(sendung.adresse, basis: sendung.basisVersion, dokument: sendung.dokument)
                abgemeldet = false
                serverAntwortet = true
                stand.schlange.serverFehler[sendung.schritt.id.text] = nil
                switch antwort {
                case .gespeichert(let version):
                    try sichern(stand.gespeichert(sendung, version: version, jetzt: uhr()))
                    bestaetigt += 1
                    entscheidungVormerken(sendung.schritt)
                case .konflikt(let version, let dokument):
                    let schonGespeichert = stand.warSchonGespeichert(sendung, version: version, dokument: dokument)
                    try sichern(stand.konflikt(sendung, version: version, dokument: dokument, jetzt: uhr()))
                    if schonGespeichert {
                        bestaetigt += 1
                        entscheidungVormerken(sendung.schritt)
                        continue
                    }
                    konflikte += 1
                    if konflikte >= DatenAbgleichRegeln.konflikteJeSenden { return .keinNetz("zu viele Konflikte, später weiter") }
                }
            } catch NetzFehler.abgemeldet {
                abgemeldet = true
                return .abgemeldet
            } catch NetzFehler.abgelehnt(let status, let text) {
                stand.abgelehnt(sendung, status: status, text: text, jetzt: uhr())
                try? speicher.schlangeSchreiben(stand.schlange)
            } catch let NetzFehler.serverFehler(status, text) {
                let schluessel = sendung.schritt.id.text
                let anzahl = (stand.schlange.serverFehler[schluessel] ?? 0) + 1
                stand.schlange.serverFehler[schluessel] = anzahl
                try? speicher.schlangeSchreiben(stand.schlange)
                let spaeter = Sendeende.keinNetz(NetzFehler.serverFehler(status: status, text: text).spaeterText)
                guard anzahl >= DatenAbgleichRegeln.serverFehlerJeSchritt else { return spaeter }
                if serverAntwortet {
                    // Der Server antwortet, nur dieser Schritt geht schief: melden, den Rest senden.
                    stand.serverFehler(sendung, status: status, text: text, jetzt: uhr())
                    try? speicher.schlangeSchreiben(stand.schlange)
                    continue
                }
                // Erst prüfen, ob der Server überhaupt antwortet (Holen); dann den Schritt noch einmal versuchen.
                do {
                    try await holen()
                } catch NetzFehler.abgemeldet {
                    return .abgemeldet
                } catch {
                    return spaeter
                }
                serverAntwortet = true
            } catch let fehler as NetzFehler {
                return .keinNetz(fehler.spaeterText)
            } catch {
                return .keinNetz(String(describing: error))
            }
        }
        try? speicher.schlangeSchreiben(stand.schlange)
        await entscheidungenMelden()
        return .fertig(bestaetigt)
    }

    /// Holt alles Neue vom Server (`GET /stand?seit=`). Neuere Dokumente werden Basis, wartende Schritte neu angewendet.
    /// Liefert die Adressen der Dokumente, die sich dadurch geändert haben.
    @discardableResult
    public func holen() async throws -> [DokumentAdresse] {
        let neu: ServerStand
        do {
            neu = try await netz.standHolen(seit: stand.schlange.bis)
            abgemeldet = false
        } catch NetzFehler.abgemeldet {
            abgemeldet = true
            throw NetzFehler.abgemeldet
        }
        let geaendert = stand.uebernehmen(neu.dokumente, bis: neu.bis, jetzt: uhr())
        try sichern(geaendert)
        try auftraegeMerken(neu.auftraege)
        try laeufeMerken(neu.postlaeufe)
        return geaendert
    }

    /// Senden, dann holen, dann Ereignisse senden. Für den Start und den Vordergrund.
    public func abgleichen() async -> Sendeende {
        let ende = await senden()
        guard case .fertig(let anzahl) = ende else { return ende }
        do {
            try await holen()
        } catch NetzFehler.abgemeldet {
            return .abgemeldet
        } catch let fehler as NetzFehler {
            return .keinNetz(fehler.spaeterText)
        } catch {
            return .keinNetz(String(describing: error))
        }
        // VS12: Claudes Empfehlungen holen (Fehler hier halten den Abgleich nicht auf), dann gehen sie mit den Ereignissen weiter.
        _ = await claudeEmpfehlungenAbholen()
        let ereignisse = await ereignisseSenden()
        guard case .fertig = ereignisse else { return ereignisse }
        return .fertig(anzahl)
    }

    // MARK: Ereignisse eines Drehs

    /// Hängt Ereignisse an die Ereignis-Datei des Drehs an (sofort gespeichert, gesendet wird später).
    public func ereignisseAnhaengen(_ ereignisse: [Ereignis], dreh: Kennung) throws {
        try speicher.ereignisseAnhaengen(ereignisse, dreh: dreh)
    }

    /// Auftrag E03: die Ereignisse eines Drehs aus seiner Ereignis-Datei (kaputte oder abgeschnittene Zeilen übersprungen).
    public func ereignisse(dreh: Kennung) throws -> [Ereignis] {
        try speicher.ereignisDateiLesen(dreh: dreh).ereignisse
    }

    /// Auftrag E03: jeder Dreh (Dokument) mit seinen Ereignissen aus der Ereignis-Datei, in der Reihenfolge der Dokumente.
    /// Ist die Datei eines Drehs nicht lesbar, steht er ohne Ereignisse da (er hält die anderen nicht auf).
    public func drehsMitEreignissen() -> [DrehMitEreignissen] {
        dokumente.compactMap { dokument -> DrehMitEreignissen? in
            guard case .dreh(let dreh) = dokument else { return nil }
            return DrehMitEreignissen(dreh: dreh, ereignisse: (try? ereignisse(dreh: dreh.id)) ?? [])
        }
    }

    /// Wie viele Ereignisse eines Drehs der Server abgelehnt hat (zum Melden).
    public func ereignisseAbgelehnt(dreh: Kennung) -> Int {
        stand.schlange.ereignisseAbgelehnt[dreh.text] ?? 0
    }

    /// Wie viele Ereignisse eines Drehs der Server schon bestätigt hat (Stelle in der Ereignis-Datei, abgelehnte mitgezählt).
    public func ereignisseGesendet(dreh: Kennung) -> Int {
        stand.schlange.ereignisseGesendet[dreh.text] ?? 0
    }

    /// Wie viele Zeilen der Ereignis-Datei eines Drehs kaputt oder abgeschnitten waren (beim letzten Senden gelesen; zum Melden).
    public func ereignisseKaputt(dreh: Kennung) -> Int {
        stand.schlange.ereignisseKaputt[dreh.text] ?? 0
    }

    /// Sendet alle noch nicht bestätigten Ereignisse in Blöcken. Geht eine Antwort verloren, wird der Block noch einmal
    /// gesendet; der Server zählt bekannte Ereignisse als „schon da“.
    /// Kaputte Zeilen der Datei werden übersprungen und in `ereignisseKaputt` gezählt (FKA, M6).
    /// Lehnt der Server einen Block ab (400/413), gehen seine Ereignisse einzeln; nur die einzeln abgelehnten werden
    /// übersprungen und in `ereignisseAbgelehnt` gezählt (FKA, G6, nie still). Alle bleiben in der Datei auf dem Gerät.
    /// Ein Dreh, dessen Datei nicht lesbar ist, hält die anderen Drehs nicht auf.
    public func ereignisseSenden(blockGroesse: Int = DatenAbgleichRegeln.ereignisBlock) async -> Sendeende {
        guard !ereignisseGehenGerade else { return .laeuftSchon }
        ereignisseGehenGerade = true
        defer { ereignisseGehenGerade = false }
        var bestaetigt = 0
        var unlesbar: [String] = []
        do {
            for dreh in try speicher.drehsMitEreignissen() {
                let datei: EreignisDatei.Gelesen
                do {
                    datei = try speicher.ereignisDateiLesen(dreh: dreh)
                } catch {
                    unlesbar.append(dreh.text)
                    continue
                }
                if (stand.schlange.ereignisseKaputt[dreh.text] ?? 0) != datei.uebersprungen {
                    stand.schlange.ereignisseKaputt[dreh.text] = datei.uebersprungen == 0 ? nil : datei.uebersprungen
                    try speicher.schlangeSchreiben(stand.schlange)
                }
                let alle = datei.ereignisse
                var gesendet = min(stand.schlange.ereignisseGesendet[dreh.text] ?? 0, alle.count)
                while gesendet < alle.count {
                    let block = Array(alle[gesendet..<min(gesendet + max(1, blockGroesse), alle.count)])
                    do {
                        _ = try await netz.ereignisseSenden(dreh: dreh, block)
                        abgemeldet = false
                        bestaetigt += block.count
                        try ereignisseBestaetigt(dreh, bis: gesendet + block.count)
                    } catch NetzFehler.abgelehnt {
                        // Einzeln nachsenden: ein ungültiges Ereignis kostet nicht die anderen.
                        for (i, ereignis) in block.enumerated() {
                            do {
                                _ = try await netz.ereignisseSenden(dreh: dreh, [ereignis])
                                abgemeldet = false
                                bestaetigt += 1
                            } catch NetzFehler.abgelehnt {
                                stand.schlange.ereignisseAbgelehnt[dreh.text, default: 0] += 1
                            }
                            try ereignisseBestaetigt(dreh, bis: gesendet + i + 1)
                        }
                    }
                    gesendet += block.count
                }
            }
        } catch NetzFehler.abgemeldet {
            abgemeldet = true
            return .abgemeldet
        } catch let fehler as NetzFehler {
            return .keinNetz(fehler.spaeterText)
        } catch {
            return .keinNetz(String(describing: error))
        }
        if !unlesbar.isEmpty { return .keinNetz("Ereignis-Datei nicht lesbar: \(unlesbar.joined(separator: ", "))") }
        return .fertig(bestaetigt)
    }

    /// Merkt, dass die Ereignisse eines Drehs bis zu dieser Stelle der Datei erledigt sind (gespeichert).
    private func ereignisseBestaetigt(_ dreh: Kennung, bis stelle: Int) throws {
        stand.schlange.ereignisseGesendet[dreh.text] = max(stand.schlange.ereignisseGesendet[dreh.text] ?? 0, stelle)
        try speicher.schlangeSchreiben(stand.schlange)
    }

    // MARK: Claude-Aufträge

    /// Die zuletzt bekannten Claude-Aufträge.
    public var auftraege: [AuftragStand] { auftragListe }

    /// Ob die App alle 30 s nachfragen soll (solange ein Auftrag offen ist).
    /// Läuft ein Post-Lauf, alle 5 s (VK4); sonst wie bisher.
    public var nachfragenAlleMs: Int? { Nachfragen.taktMs(auftraege: auftragListe.map(\.auftrag), laeufe: postAblage.laeufe) }

    /// Legt einen Claude-Auftrag an (braucht Netz). Erst gehen wartende Schritte raus (das Video muss auf dem Server sein).
    /// Ging die Antwort verloren, dieselbe `id` noch einmal schicken: der Server legt dann keinen zweiten an.
    public func auftragAnlegen(video: Kennung, art: ClaudeAuftragArt, angaben: String, id: Kennung = Kennung()) async throws -> AuftragStand {
        _ = await senden()
        let neu = ClaudeAuftrag(id: id, videoId: video, art: art, angaben: angaben, status: .offen, angelegtAm: uhr())
        let antwort = try await mitAnmeldung { try await self.netz.auftragAnlegen(neu) }
        try auftraegeMerken([antwort])
        return antwort
    }

    /// Holt den Status der Claude-Aufträge.
    @discardableResult
    public func auftraegeHolen() async throws -> [AuftragStand] {
        let liste = try await mitAnmeldung { try await self.netz.auftraegeHolen(nurOffene: false) }
        try auftraegeMerken(liste)
        return auftragListe
    }

    /// „Von Hand planen“: setzt den Auftrag auf `von_hand`. Hat Claude ihn inzwischen erledigt, bleibt er erledigt.
    public func vonHandPlanen(_ id: Kennung) async throws -> AuftragStand {
        try await auftragSetzen(id, .vonHand) { $0.status == .offen }
    }

    /// Den Vorschlag eines Claude-Auftrags übernehmen: ein Schritt am Plan (läuft wie jede Änderung über die Schlange).
    /// Die Entscheidung geht an den Server, sobald der Plan gespeichert ist.
    @discardableResult
    public func vorschlagUebernehmen(_ id: Kennung, schritt schrittId: Kennung = Kennung()) throws -> Vormerkung? {
        guard let a = auftragListe.first(where: { $0.auftrag.id == id })?.auftrag, let vorschlag = a.vorschlag else { return nil }
        return try ausfuehren(Schritt(id: schrittId, .vorschlagUebernehmen(video: a.videoId, auftrag: id, abschnitte: vorschlag.abschnitte)))
    }

    /// Den Vorschlag verwerfen (braucht Netz).
    public func vorschlagVerwerfen(_ id: Kennung) async throws -> AuftragStand {
        try await auftragSetzen(id, .entscheidung(.verworfen)) { $0.vorschlag != nil && $0.vorschlagEntscheidung == nil }
    }

    // MARK: Zahlen eines Kanals (VK5)

    /// Holt die Zahlen eines Kanals (braucht Netz) und legt sie je Kanal ab (jeder Kanal hat seine eigenen; nie die Summe mehrerer).
    /// Gehören die Zahlen nicht zu diesem Kanal, werden sie abgelehnt und nichts wird abgelegt.
    @discardableResult
    public func kanalZahlenHolen(kanal: Kennung) async throws -> KanalZahlen {
        let antwort = try await mitAnmeldung { try await self.netz.kanalZahlenHolen(kanal: kanal) }
        guard antwort.kanalId == kanal else { throw NetzFehler.antwortUnlesbar("Zahlen gehören zu einem anderen Kanal.") }
        try speicher.kanalZahlenSchreiben(antwort)
        return antwort
    }

    /// Die zuletzt geholten Zahlen eines Kanals; nil, wenn noch nie geholt.
    public func kanalZahlen(kanal: Kennung) throws -> KanalZahlen? {
        try speicher.kanalZahlenLesen(kanal: kanal)
    }

    /// Die Zahlen für die Start-Seite des gewählten Kanals; ohne Zahlen leer (die Sicht zeigt dann „–“).
    public func uebersicht(kanal: Kennung) throws -> UebersichtZahlen {
        try kanalZahlen(kanal: kanal)?.uebersicht ?? UebersichtZahlen()
    }

    // MARK: Posten (VK4)

    /// Alle bekannten Post-Läufe (alle Videos), wie der Server sie zuletzt geliefert hat.
    public var postlaeufe: [PostLauf] { postAblage.laeufe }

    /// Die Post-Läufe eines Videos.
    public func laeufe(video: Kennung) -> [PostLauf] { postAblage.laeufe.filter { $0.videoId == video } }

    /// Das Post-Blatt eines Videos, wie das Gerät es zeigt (mit noch nicht gesendeten Schritten); nil, wenn es keins gibt.
    public func postblatt(video: Kennung) -> PostBlatt? { stand.ansicht(.postblatt(video: video))?.postblatt }

    /// Alle Post-Blätter, wie das Gerät sie zeigt.
    public var postblaetter: [PostBlatt] { stand.ansichten.compactMap(\.postblatt) }

    /// Die zuletzt geholten Dateien eines Kanals (neueste zuerst, wie der Server sie liefert); leer, wenn nie geholt.
    public func dateien(kanal: Kennung) -> [Datei] { postAblage.dateien(kanal: kanal) }

    /// Alle zuletzt geholten Dateien (aller Kanäle).
    public var alleDateien: [Datei] { postAblage.dateien.flatMap(\.dateien) }

    /// Holt das Post-Blatt eines Videos (es steht am Server nicht in `stand`). Neuere Fassung wird Basis; gibt es keins, bleibt alles.
    @discardableResult
    public func postblattHolen(video: Kennung) async throws -> PostBlatt? {
        let basis = try await mitAnmeldung { try await self.netz.postblattHolen(video: video) }
        if let basis {
            let geaendert = stand.uebernehmen([basis], bis: 0, jetzt: uhr())
            try sichern(geaendert)
        }
        return postblatt(video: video)
    }

    /// Holt die Dateien eines Kanals und legt sie ab (ersetzt die früheren dieses Kanals).
    @discardableResult
    public func dateienHolen(kanal: Kennung) async throws -> [Datei] {
        let liste = try await mitAnmeldung { try await self.netz.dateienHolen(kanal: kanal) }
        postAblage.setzen(dateien: liste, kanal: kanal)
        try speicher.postAblageSchreiben(postAblage)
        return liste
    }

    /// Legt das Post-Blatt eines Videos an (Start: Titel des Videos). Gibt es schon eins, bleibt es.
    public func blattAnlegen(_ blatt: PostBlatt) throws -> PostAusgang {
        try vormerkenAlsPost(Schritt(.blattAnlegen(blatt)), fehlt: "Das Post-Blatt konnte nicht angelegt werden.")
    }

    /// Ändert das Blatt (Datei, Titel, Beschreibung, Vorschaubild, Zeit, Plattformen). Ein festes Blatt lehnt es ab, ebenso
    /// ein Zeitpunkt, der zu früh ist (`PostFreigabe.aendern`); der Satz steht in `.abgelehnt`. War das Blatt freigegeben, ist es danach ein Entwurf.
    public func blattAendern(video: Kennung, _ aenderung: BlattAenderung, zeitzone: TimeZone = Takt.standardZeitzone) throws -> PostAusgang {
        guard let blatt = postblatt(video: video) else { return .abgelehnt(Self.keinBlattSatz) }
        let eigene = laeufe(video: video)
        switch PostFreigabe.aendern(blatt, aenderung, laeufe: eigene, jetzt: uhr(), zeitzone: zeitzone) {
        case .failure(let fehler):
            return .abgelehnt(fehler.satz)
        case .success:
            let aus = PostFreigabe.entwurfAus(blatt, laeufe: eigene)
            return try vormerkenAlsPost(Schritt(.blattAendern(video: video, aenderung: aenderung, entwurfAus: aus)), fehlt: Self.keinBlattSatz)
        }
    }

    /// Nimmt die Freigabe zurück (das Blatt ist wieder ein Entwurf). Ein festes Blatt lehnt es ab.
    public func blattZuruecknehmen(video: Kennung) throws -> PostAusgang {
        guard let blatt = postblatt(video: video) else { return .abgelehnt(Self.keinBlattSatz) }
        let eigene = laeufe(video: video)
        switch PostFreigabe.zuruecknehmen(blatt, laeufe: eigene) {
        case .failure(let fehler):
            return .abgelehnt(fehler.satz)
        case .success:
            let aus = PostFreigabe.entwurfAus(blatt, laeufe: eigene)
            return try vormerkenAlsPost(Schritt(.blattZuruecknehmen(video: video, aus: aus)), fehlt: Self.keinBlattSatz)
        }
    }

    /// Den Vorschlag von Claude für Titel und Beschreibung übernehmen (`uebernehmen: true`) oder verwerfen.
    /// Ein festes Blatt lehnt beides ab; ohne Vorschlag gibt es nichts zu tun.
    public func postVorschlag(video: Kennung, uebernehmen: Bool) throws -> PostAusgang {
        guard let blatt = postblatt(video: video) else { return .abgelehnt(Self.keinBlattSatz) }
        guard blatt.vorschlag != nil else { return .abgelehnt("Es gibt keinen Vorschlag von Claude.") }
        let eigene = laeufe(video: video)
        if PostFreigabe.istFest(blatt, laeufe: eigene) { return .abgelehnt(BlattFehler.fest.satz) }
        let aus = uebernehmen ? PostFreigabe.entwurfAus(blatt, laeufe: eigene) : []
        return try vormerkenAlsPost(Schritt(.blattVorschlag(video: video, uebernehmen: uebernehmen, entwurfAus: aus)), fehlt: Self.keinBlattSatz)
    }

    /// „Posten“ bzw. „Planen“: gibt das Blatt frei (`PostFreigabe.freigeben`), sendet es und startet den Post (`POST …/posten`)
    /// mit der Version des Blatts, wie der Server sie gespeichert hat. Braucht Netz (ohne: `.keinNetz`, die Freigabe bleibt vorgemerkt
    /// und geht beim nächsten Mal mit). Der Server legt je eingeschalteter Plattform einen Post-Lauf an; ein zweiter Aufruf liefert dieselben.
    /// `verbindungen` und `grenzen` gibt der Aufrufer mit (Kanal und Tabelle der Grenzen), `art` die Art des Videos.
    public func freigebenUndPosten(
        video: Kennung,
        art: VideoArt,
        grenzen: PlattformGrenzen,
        verbindungen: [Verbindung],
        zeitzone: TimeZone = Takt.standardZeitzone
    ) async throws -> PostAusgang {
        guard let blatt = postblatt(video: video) else { return .abgelehnt(Self.keinBlattSatz) }
        let jetzt = uhr()
        if blatt.freigegebenAm == nil {
            let datei = blatt.dateiId.flatMap { id in alleDateien.first { $0.id == id } }
            switch PostFreigabe.freigeben(blatt, art: art, datei: datei, verbindungen: verbindungen, grenzen: grenzen,
                                          laeufe: laeufe(video: video), jetzt: jetzt, zeitzone: zeitzone) {
            case .failure(let fehler):
                return .abgelehnt(fehler.satz)
            case .success:
                if case .abgelehnt(let satz) = try vormerkenAlsPost(Schritt(.blattFreigeben(video: video, am: jetzt)), fehlt: Self.keinBlattSatz) {
                    return .abgelehnt(satz)
                }
            }
        }
        switch await senden() {
        case .fertig: break
        case .keinNetz(let text): return .keinNetz(text)
        case .abgemeldet: return .abgemeldet
        case .laeuftSchon: return .keinNetz("Es wird gerade gesendet. Bitte noch einmal.")
        }
        // Der Server hat das Blatt gespeichert, oder er hat es abgelehnt (Satz in „nicht übernommen“).
        let adresse = DokumentAdresse.postblatt(video: video)
        guard let basis = stand.basis[adresse], basis.dokument.postblatt?.freigegebenAm != nil else {
            return .abgelehnt(abgelehntSatz(adresse) ?? "Das Blatt ist nicht freigegeben.")
        }
        do {
            let antwort = try await mitAnmeldung { try await self.netz.postenStarten(video: video, version: basis.version) }
            switch antwort {
            case .gestartet(let laeufe):
                try laeufeMerken(laeufe)
                return .gestartet(laeufe)
            case .abgewiesen(let satz, let hinweise):
                let saetze = hinweise.map(\.satz).joined(separator: " ")
                return .abgelehnt(saetze.isEmpty ? satz : saetze)
            }
        } catch {
            return Self.ausgang(fuer: error)
        }
    }

    /// Absagen eines Posts (YouTube, Instagram). Ob es geht, sagt `PostZustandSatz.absagenGrund` (derselbe Satz wie beim Server);
    /// der Server entscheidet am Ende allein. Der Satz in `.abgesagt(satz:)` sagt, wenn Cutr nicht sicher weiß, ob der Post draußen ist.
    public func absagen(video: Kennung, plattform: Plattform, zeitzone: TimeZone = Takt.standardZeitzone) async throws -> PostAusgang {
        guard plattform == .youtube || plattform == .instagram else {
            return .abgelehnt("\(plattform.name) gibt es hier noch nicht.")
        }
        let jetzt = uhr()
        let derzeit = laeufe(video: video).filter { $0.plattform == plattform }.max { $0.geaendertAm < $1.geaendertAm }
        if let derzeit, let grund = PostZustandSatz.absagenGrund(derzeit, jetzt: jetzt, zeitzone: zeitzone) {
            return .abgelehnt(grund)
        }
        do {
            let antwort = try await mitAnmeldung { try await self.netz.absagen(video: video, plattform: plattform) }
            switch antwort {
            case .abgesagt(let lauf, let satz):
                if let lauf { try laeufeMerken([lauf]) }
                return .abgesagt(satz: satz)
            case .nichtMoeglich(let satz, let lauf):
                if let lauf { try laeufeMerken([lauf]) }
                return .abgelehnt(satz)
            }
        } catch {
            return Self.ausgang(fuer: error)
        }
    }

    /// „Link eintragen“ (z. B. YouTube/Instagram von Hand): der Post steht danach im Video (ein Schritt am Video, geht mit der Schlange).
    public func linkEintragen(video: Kennung, plattform: Plattform, link: String, am: Zeitpunkt) throws -> PostAusgang {
        try vormerkenAlsPost(Schritt(.postEintragen(video: video, post: Post(plattform: plattform, zeit: am, link: link))),
                             fehlt: "Das Video gibt es nicht mehr.")
    }

    /// TikTok „gepostet“: der Nutzer hat in der TikTok-App fertig gepostet; der Post steht danach im Video (ohne Link, wenn keiner da ist).
    public func tiktokGepostet(video: Kennung, link: String? = nil, am: Zeitpunkt) throws -> PostAusgang {
        try vormerkenAlsPost(Schritt(.postEintragen(video: video, post: Post(plattform: .tiktok, zeit: am, link: link))),
                             fehlt: "Das Video gibt es nicht mehr.")
    }

    /// Die Verbindungen eines Kanals (`GET …/verbindungen`). Nur der Server schreibt Status, Name und Link.
    public func verbindungenHolen(kanal: Kennung) async throws -> [Verbindung] {
        try await mitAnmeldung { try await self.netz.verbindungenHolen(kanal: kanal) }
    }

    /// Startet das Verbinden: die Einmal-Adresse, die die App im Browser öffnet.
    public func verbindungStarten(kanal: Kennung, plattform: Plattform) async throws -> VerbindungStart {
        try await mitAnmeldung { try await self.netz.verbindungStarten(kanal: kanal, plattform: plattform) }
    }

    /// Trennt die Verbindung (der Server widerruft bei der Plattform und löscht den Schlüssel). Cutr löscht dabei nichts bei der Plattform.
    public func verbindungTrennen(kanal: Kennung, plattform: Plattform) async throws -> VerbindungGetrennt {
        try await mitAnmeldung { try await self.netz.verbindungTrennen(kanal: kanal, plattform: plattform) }
    }

    // MARK: Claude verbinden (E01)

    /// Die verbundenen Claude-Clients (`GET /api/v1/claude_verbindungen`).
    public func claudeVerbindungenHolen() async throws -> [ClaudeVerbindung] {
        try await mitAnmeldung { try await self.netz.claudeVerbindungenHolen() }
    }

    /// Trennt einen Client endgültig. Die App ruft das erst nach der Rückgängig-Frist (`ClaudeVerbinden.rueckgaengigSekunden`).
    public func claudeVerbindungTrennen(id: String) async throws {
        try await mitAnmeldung { try await self.netz.claudeVerbindungTrennen(id: id) }
    }

    // MARK: Claude sieht den Dreh (VS12)

    /// Hängt die gehörten Wörter der Takes, die stehen, als `take_woerter` an die Ereignis-Datei ihres Drehs an (leise; gesendet wird
    /// mit den anderen Ereignissen, auch später und ohne Netz). Was der Server schon hat, kommt nicht noch einmal.
    /// - Returns: wie viele Ereignisse neu angehängt wurden.
    @discardableResult
    public func woerterAnhaengen(clips: [Clip], transkripte: [Transkript], uhren: [Kennung: DrehUhren] = [:]) throws -> Int {
        var anzahl = 0
        let jetzt = uhr()
        for d in drehsMitEreignissen() where d.dreh.art == .dynamisch {
            let neue = TakeWoerterAbleitung.neue(dreh: d, clips: clips, transkripte: transkripte, uhren: uhren[d.dreh.id], jetzt: jetzt)
            guard !neue.isEmpty else { continue }
            try ereignisseAnhaengen(neue, dreh: d.dreh.id)
            anzahl += neue.count
        }
        return anzahl
    }

    // MARK: Losfilmen (Auftrag OP)

    /// Pflegt die gewachsenen Pläne (`Losfilmen`): Alte Drehs eines Videos ohne Plan werden umgeformt (jede Aufnahme ein Stück; erst
    /// die Ereignisse, dann der Plan, damit ein Abbruch dazwischen beim nächsten Mal dasselbe schreibt), und Stücke ohne Text bekommen
    /// die gehörten Wörter als Text und Namen. Leise; gesendet wird mit dem nächsten Abgleich.
    /// - Returns: wie viele Schritte und Ereignisse neu vorgemerkt wurden.
    @discardableResult
    public func losfilmPlaenePflegen() throws -> Int {
        var anzahl = 0
        let jetzt = uhr()
        let drehs = drehsMitEreignissen()
        for video in dokumente.compactMap(\.video) where video.geloeschtAm == nil {
            var eigene = drehs.filter { $0.dreh.videoId == video.id }
            guard !eigene.isEmpty else { continue }
            var plan = dokument(.plan(video: video.id))?.plan
            if let u = Losfilmen.umformen(video: video, plan: plan, drehs: eigene, jetzt: jetzt) {
                for (drehId, liste) in u.ereignisse.sorted(by: { $0.key < $1.key }) {
                    try ereignisseAnhaengen(liste, dreh: drehId)
                    anzahl += liste.count
                    if let i = eigene.firstIndex(where: { $0.dreh.id == drehId }) { eigene[i].ereignisse += liste }
                }
                try ausfuehren(u.schritt)
                anzahl += 1
                plan = dokument(.plan(video: video.id))?.plan
            }
            guard let plan, plan.geloeschtAm == nil else { continue }
            for schritt in Losfilmen.benennen(plan: plan, drehs: eigene) {
                try ausfuehren(schritt)
                anzahl += 1
            }
        }
        return anzahl
    }

    /// Holt, was Claude zu den Takes empfohlen hat, und hängt es als `take_bewertet` (Quelle `ki`) an die Ereignis-Datei. Nur Drehs,
    /// von denen Wörter beim Server liegen, werden gefragt; ohne verbundenes Claude ist die Antwort leer und nichts ändert sich.
    /// Fehler (kein Netz, abgemeldet) werden verschluckt: die Empfehlung ist ein Zusatz und hält nichts auf.
    /// - Returns: wie viele Ereignisse neu angehängt wurden.
    @discardableResult
    public func claudeEmpfehlungenAbholen() async -> Int {
        var anzahl = 0
        for d in drehsMitEreignissen() where d.ereignisse.contains(where: { $0.art == .takeWoerter }) {
            guard let liste = try? await mitAnmeldung({ try await self.netz.claudeEmpfehlungenHolen(dreh: d.dreh.id) }),
                  !liste.isEmpty else { continue }
            let neue = ClaudeEmpfehlungen.ereignisse(liste, dreh: d, jetzt: uhr())
            guard !neue.isEmpty, (try? ereignisseAnhaengen(neue, dreh: d.dreh.id)) != nil else { continue }
            anzahl += neue.count
        }
        return anzahl
    }

    // MARK: Anmeldung

    public func codeAnfordern(email: String) async throws {
        try await netz.codeAnfordern(email: email)
    }

    public func anmelden(email: String, code: String) async throws {
        try await netz.anmelden(email: email, code: code)
        abgemeldet = false
    }

    /// Abmelden: das Token wird vergessen, alle Daten auf dem Gerät bleiben (auch die Schlange).
    public func abmelden() async throws {
        abgemeldet = true
        try await netz.abmelden()
    }

    public func istAngemeldet() async -> Bool {
        await netz.istAngemeldet()
    }

    // MARK: intern

    /// Erst die Schlange, dann die Dokumente: bricht die App dazwischen ab, fehlt nur ein bestätigter Stand auf dem Gerät;
    /// `bis` ist dann noch nicht weitergezählt, das nächste Holen bringt ihn. (Umgekehrt würde ein Schritt doppelt angewendet.)
    private func sichern(_ adressen: [DokumentAdresse]) throws {
        try speicher.schlangeSchreiben(stand.schlange)
        for adresse in adressen {
            if let b = stand.basis[adresse] {
                try speicher.basisSchreiben(b)
            } else {
                try speicher.basisEntfernen(adresse)
            }
        }
    }

    private func auftraegeMerken(_ neu: [AuftragStand]) throws {
        var liste = auftragListe
        for a in neu {
            if let i = liste.firstIndex(where: { $0.auftrag.id == a.auftrag.id }) {
                if liste[i].version <= a.version { liste[i] = a }
            } else {
                liste.append(a)
            }
        }
        auftragListe = liste
        try speicher.auftraegeSchreiben(liste)
    }

    /// Mischt Post-Läufe in die Ablage: je Lauf (Kennung und Version der Freigabe) gilt die Fassung mit dem jüngsten `geaendertAm`
    /// (bei gleicher Zeit die neuere Lieferung); ein neuer Lauf kommt dazu. Gespeichert wird nur, wenn sich etwas ändert.
    private func laeufeMerken(_ neu: [PostLauf]) throws {
        guard !neu.isEmpty else { return }
        var liste = postAblage.laeufe
        var geaendert = false
        for lauf in neu {
            if let i = liste.firstIndex(where: { $0.id == lauf.id && $0.postblattVersion == lauf.postblattVersion }) {
                if liste[i].geaendertAm <= lauf.geaendertAm, liste[i] != lauf {
                    liste[i] = lauf
                    geaendert = true
                }
            } else {
                liste.append(lauf)
                geaendert = true
            }
        }
        guard geaendert else { return }
        postAblage.laeufe = liste
        try speicher.postAblageSchreiben(postAblage)
    }

    private static let keinBlattSatz = "Für dieses Video gibt es noch kein Post-Blatt."

    /// Merkt einen Schritt am Blatt oder Video vor; geht er nicht (Blatt fehlt), kommt `fehlt` als Satz zurück.
    private func vormerkenAlsPost(_ schritt: Schritt, fehlt: String) throws -> PostAusgang {
        switch try ausfuehren(schritt) {
        case .angewendet, .schonBekannt: return .vorgemerkt
        case .gehtNichtMehr: return .abgelehnt(fehlt)
        case .ungueltig(let maengel): return .abgelehnt(maengel.first?.text ?? fehlt)
        }
    }

    /// Der Satz, mit dem der Server das Blatt zuletzt abgelehnt hat (aus „nicht übernommen“), oder nil.
    private func abgelehntSatz(_ adresse: DokumentAdresse) -> String? {
        for eintrag in stand.schlange.nichtUebernommen.reversed() where eintrag.schritt.adresse == adresse {
            if case .abgelehnt(_, let text) = eintrag.grund { return text }
        }
        return nil
    }

    private static func ausgang(fuer fehler: any Error) -> PostAusgang {
        guard let netz = fehler as? NetzFehler else { return .keinNetz(String(describing: fehler)) }
        switch netz {
        case .abgemeldet: return .abgemeldet
        case .abgelehnt(_, let text): return .abgelehnt(text)
        default: return .keinNetz(netz.spaeterText)
        }
    }

    private func mitAnmeldung<T: Sendable>(_ arbeit: @Sendable () async throws -> T) async throws -> T {
        do {
            let ergebnis = try await arbeit()
            abgemeldet = false
            return ergebnis
        } catch NetzFehler.abgemeldet {
            abgemeldet = true
            throw NetzFehler.abgemeldet
        }
    }

    /// Setzt einen Auftrag; bei „gleichzeitig geändert“ einmal mit dem neuen Stand, falls die Änderung dann noch passt.
    private func auftragSetzen(_ id: Kennung, _ aenderung: AuftragAenderung, passt: (ClaudeAuftrag) -> Bool) async throws -> AuftragStand {
        guard var aktuell = auftragListe.first(where: { $0.auftrag.id == id }) else {
            throw NetzFehler.abgelehnt(status: 404, text: "Auftrag nicht gefunden.")
        }
        for _ in 0..<2 {
            guard passt(aktuell.auftrag) else { return aktuell }
            let basis = aktuell.version
            let antwort = try await mitAnmeldung { try await self.netz.auftragAendern(id, basis: basis, aenderung) }
            switch antwort {
            case .gespeichert(let neu):
                try auftraegeMerken([neu])
                return neu
            case .konflikt(let neu):
                try auftraegeMerken([neu])
                aktuell = neu
            }
        }
        return aktuell
    }

    /// Nach dem Speichern eines übernommenen Vorschlags: die Entscheidung muss an den Server (gespeichert in der Schlange,
    /// damit sie auch ohne Netz oder nach einem Neustart nicht verloren geht).
    private func entscheidungVormerken(_ schritt: Schritt) {
        guard case .vorschlagUebernehmen(_, let auftrag, _) = schritt.aenderung else { return }
        stand.schlange.offeneEntscheidungen[auftrag.text] = .uebernommen
        try? speicher.schlangeSchreiben(stand.schlange)
    }

    /// Schickt die offenen Entscheidungen. Kein Netz oder abgemeldet: sie bleiben für das nächste Mal.
    /// Lehnt der Server ab (z. B. schon entschieden) oder gibt es den Auftrag nicht: erledigt.
    private func entscheidungenMelden() async {
        for (text, entscheidung) in stand.schlange.offeneEntscheidungen.sorted(by: { $0.key < $1.key }) {
            guard let id = Kennung(text: text) else {
                stand.schlange.offeneEntscheidungen[text] = nil
                continue
            }
            do {
                _ = try await auftragSetzen(id, .entscheidung(entscheidung)) { $0.vorschlag != nil && $0.vorschlagEntscheidung == nil }
                stand.schlange.offeneEntscheidungen[text] = nil
            } catch NetzFehler.abgelehnt {
                stand.schlange.offeneEntscheidungen[text] = nil
            } catch {
                return
            }
            try? speicher.schlangeSchreiben(stand.schlange)
        }
    }

    /// Offene Entscheidungen über Vorschläge (Kennung des Claude-Auftrags).
    public var offeneEntscheidungen: [Kennung] {
        stand.schlange.offeneEntscheidungen.keys.compactMap { Kennung(text: $0) }.sorted()
    }
}
