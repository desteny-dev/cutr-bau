import Foundation

// Auftrag E05: die Steuerung der Seite „Geräte“, außerhalb eines Drehs.
//
// Regie (`GeraeteRegie`): Dieses iPhone ist sichtbar, zeigt auf Wunsch einen 6-stelligen Code und führt einen `RegieAblauf`
// ohne Dreh. Der Ablauf gibt jeder Kamera ihren Buchstaben, hört ihren Zustand (Akku, Speicher) und merkt Ausfall
// (5 s Stille → `geraet_weg`) und Rückkehr (`geraet_da`). Die `KopplungsSteuerung` passt hier nicht: Sie braucht einen Dreh,
// einen Plan und eine laufende Kamera. Die Regeln bleiben trotzdem an einer Stelle: im `RegieAblauf`.
//
// Kamera (`GeraeteKamera`): Dieses iPhone sucht die Regie, koppelt mit dem Code und läuft danach über die `KameraSteuerung`
// (Buchstabe, `zustand` alle 2 s, Aufnahme-Befehle). Beide hören dieselbe Leitung über den `LeitungsVerteiler`.
//
// Neustart der App: Die Kamera kennt ihre Regie aus dem Schlüssel-Bund der Leitung (`gekoppelte()`) und verbindet sich ohne Code,
// sobald die Regie in Sicht ist (`.gefunden`), sonst alle `GeraeteTakt.verbindenAlleMs`, bis die erste Verbindung steht.
// Danach baut die Leitung die Strecke nach einem Abriss selbst wieder auf. Die Regie kennt ihre Kameras aus ihrem Gedächtnis
// (`Geraet`-Liste, die App speichert sie) und zeigt sie als „getrennt“, bis sie sich melden; der Buchstabe bleibt.
//
// Zeit: `uhrMs` ist die gleichmäßige Uhr des Geräts. Wer die Steuerung bedient (die Seite, ein Test), ruft `tick()` regelmäßig
// (etwa alle 250 ms); es gibt keine eigene Zeitschleife.

/// Die Seite „Geräte“ auf der Regie. Siehe Kopf der Datei.
public actor GeraeteRegie {
    /// Der Dreh, unter dem die Kopplungs-Ereignisse der Seite „Geräte“ stehen (sie gehören zu keinem echten Dreh).
    public static let drehId = Kennung(text: "00000000-0000-4000-8000-0000000e0005")!

    /// Merkt sich die Geräte (Buchstabe, Platz), damit sie nach einem Neustart der App wieder so heißen.
    public typealias Merken = @Sendable ([Geraet]) async -> Void

    private let leitung: any Leitung
    private let name: String
    private let uhrMs: @Sendable () -> Int
    private let leitungsUhrMs: @Sendable () -> Int
    private let eigenerZustandLesen: @Sendable () async -> GeraetZustand?
    private let merken: Merken?
    private let sendeweg: Sendeweg
    private let kennungen: KennungQuelle
    private var gedaechtnis: [Geraet]

    private var ablauf: RegieAblauf
    private var gegenstellen: [Kennung: Gegenstelle] = [:]
    private var code: KoppelCode?
    private var hinweisText: String?
    private var eigenerZustand: GeraetZustand?
    /// Geräte, die seit dem Start oder ihrem letzten `geraet_weg` nicht wieder da waren.
    private var wegGewesen: Set<Kennung> = []
    /// Seit wann (Uhr des Ablaufs) ein Gerät nach „getrennt“ wieder da ist.
    private var wiederDaSeit: [Kennung: Int] = [:]
    private var gemerkt: [Geraet] = []
    private var meldungsAufgabe: Task<Void, Never>?
    private var verarbeitet = 0

    /// - Parameters:
    ///   - leitung: die Leitung dieses Geräts (Rolle Regie).
    ///   - name: Name dieses iPhones („iPhone 16 Pro“).
    ///   - gedaechtnis: die gemerkten Geräte (aus `Merken`, nach einem Neustart der App).
    ///   - uhrMs: gleichmäßige Uhr des Geräts in ms.
    ///   - leitungsUhrMs: die Uhr, auf der die Leitung die Gültigkeit des Codes misst (`KoppelCode.gueltigBisMs`).
    ///   - eigenerZustand: Akku und Speicher dieses iPhones.
    public init(leitung: any Leitung, name: String, gedaechtnis: [Geraet] = [], kennungen: KennungQuelle = .zufall,
                uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                leitungsUhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                eigenerZustand: @escaping @Sendable () async -> GeraetZustand? = { nil }, merken: Merken? = nil) {
        self.leitung = leitung
        self.name = name
        self.uhrMs = uhrMs
        self.leitungsUhrMs = leitungsUhrMs
        self.eigenerZustandLesen = eigenerZustand
        self.merken = merken
        self.sendeweg = Sendeweg(leitung: leitung)
        self.kennungen = kennungen
        self.gedaechtnis = gedaechtnis
        self.ablauf = RegieAblauf(eigeneId: leitung.eigeneId, name: name, drehId: GeraeteRegie.drehId, kennungen: kennungen,
                                  gedaechtnis: gedaechtnis)
    }

    // MARK: - Bedienen

    /// Beginnt zuzuhören und macht dieses iPhone für Kameras sichtbar. Gemerkte Kameras, die die Leitung noch kennt, stehen
    /// sofort in der Liste (getrennt, bis sie sich melden).
    public func starten() async throws {
        guard meldungsAufgabe == nil else { return }
        let gekoppelt = await leitung.gekoppelte()
        for g in gekoppelt { gegenstellen[g.id] = g }
        let bekannt = gedaechtnis.filter { geraet in gekoppelt.contains { $0.id == geraet.id } }.map { $0.id }
        ablauf = RegieAblauf(eigeneId: leitung.eigeneId, name: name, drehId: GeraeteRegie.drehId, kennungen: kennungen,
                             gedaechtnis: gedaechtnis, bekannteKameras: bekannt, jetztMs: uhrMs())
        wegGewesen = Set(ablauf.kameraIds)
        gemerkt = ablauf.gemerkteGeraete
        let strom = leitung.meldungen
        meldungsAufgabe = Task { [weak self] in
            for await meldung in strom {
                guard let regie = self else { return }
                await regie.behandeln(meldung)
            }
        }
        eigenerZustand = await eigenerZustandLesen()
        try await leitung.anzeigen(name: name)
        await eingeben(.zeit)
    }

    /// Zeigt einen neuen Code (der alte gilt nicht mehr).
    public func koppelnBeginnen() async {
        do {
            code = try await leitung.neuerCode()
            hinweisText = nil
        } catch {
            code = nil
            hinweisText = GeraeteSaetze.fehler(error)
        }
    }

    /// Schließt den Code. Die Leitung bekommt dafür einen neuen, den niemand sieht: der gezeigte gilt nicht mehr.
    public func koppelnAbbrechen() async {
        code = nil
        _ = try? await leitung.neuerCode()
    }

    /// Wird regelmäßig gerufen: frischt den eigenen Zustand auf, gibt dem Ablauf die Zeit (Uhr-Fragen, 5 s Stille) und
    /// lässt einen abgelaufenen Code verschwinden.
    public func tick() async {
        eigenerZustand = await eigenerZustandLesen()
        if let c = code, leitungsUhrMs() >= c.gueltigBisMs { code = nil }
        await eingeben(.zeit)
    }

    /// Hört auf zuzuhören und macht die Leitung zu (App-Ende, Wechsel der Rolle).
    public func schliessen() async {
        meldungsAufgabe?.cancel()
        meldungsAufgabe = nil
        await leitung.stoppen()
    }

    // MARK: - Lesen

    public func ansicht() -> GeraeteAnsicht {
        GeraeteAnsicht.bauen(regie: ablauf, eigenerZustand: eigenerZustand, code: code, leitungJetztMs: leitungsUhrMs(),
                             jetztMs: ablauf.jetztMs, wiederDaSeit: wiederDaSeit, hinweis: hinweisText)
    }

    /// Die Geräte, wie die App sie sich merken soll (Buchstabe, Platz).
    public func gemerkteGeraete() -> [Geraet] { ablauf.gemerkteGeraete }

    /// Wie viele Meldungen der Leitung schon bearbeitet sind (für Tests, die auf Ruhe warten).
    func verarbeiteteMeldungen() -> Int { verarbeitet }

    /// Nichts mehr zu senden (für Tests, die auf Ruhe warten).
    func sendetNichts() async -> Bool { await sendeweg.ruhig() }

    // MARK: - Innen

    private func behandeln(_ meldung: LeitungsMeldung) async {
        switch meldung {
        case .verbunden(let g, _, _, _):
            gegenstellen[g.id] = g
            await eingeben(.zeit)
        case .nachricht(let g, _, let n):
            gegenstellen[g.id] = g
            await eingeben(.nachricht(n))
        case .abriss(let g, _, _):
            // Der Ablauf merkt es an der Stille (5 s, dann „getrennt“); die Kamera baut die Strecke wieder auf.
            gegenstellen[g.id] = g
        case .gekoppelt(let g):
            gegenstellen[g.id] = g
            code = nil
            hinweisText = nil
        case .regieGesperrt:
            code = nil
            hinweisText = GeraeteSaetze.gesperrt
        case .gefunden, .verschwunden, .koppelnAbgelehnt, .vergessen, .fehler:
            break
        }
        verarbeitet += 1
    }

    private func eingeben(_ eingabe: RegieEingabe) async {
        let aufgaben = ablauf.verarbeiten(eingabe, jetztMs: uhrMs())
        for aufgabe in aufgaben {
            switch aufgabe {
            case .senden(let an, let nachricht):
                await sendeweg.senden(nachricht, an: gegenstelle(an))
            case .trennen(let id):
                await leitung.trennen(gegenstelle(id), strecke: .befehle)
            case .protokoll(let e):
                guard let id = e.betroffenesGeraet else { break }
                if e.art == .geraetWeg {
                    wegGewesen.insert(id)
                    wiederDaSeit[id] = nil
                } else if e.art == .geraetDa, wegGewesen.remove(id) != nil {
                    wiederDaSeit[id] = ablauf.jetztMs
                }
            case .hinweis(let satz):
                hinweisText = satz
            case .kameraStarten, .kameraStoppen, .clipSpeichern, .vorschauSpeichern, .bildZeigen, .piep:
                // Auf der Seite „Geräte“ wird nicht gedreht.
                break
            }
        }
        let neu = ablauf.gemerkteGeraete
        if neu != gemerkt {
            gemerkt = neu
            gedaechtnis = neu
            await merken?(neu)
        }
    }

    private func gegenstelle(_ id: Kennung) -> Gegenstelle {
        gegenstellen[id] ?? Gegenstelle(id: id, name: "")
    }
}

/// Die Seite „Geräte“, wenn dieses iPhone Kamera ist. Siehe Kopf der Datei.
public actor GeraeteKamera {
    private let leitung: any Leitung
    private let verteiler: LeitungsVerteiler
    private let zweig: LeitungsZweig
    private let kamera: any Kamera
    private let hallo: Hallo
    private let uhrMs: @Sendable () -> Int
    private let zeitpunkt: @Sendable () -> Zeitpunkt

    private var steuerung: KameraSteuerung?
    private var steuerungsZweig: LeitungsZweig?
    /// Die gekoppelte Regie; nil = nicht gekoppelt.
    private var regie: Gegenstelle?
    private var gefunden: [Gegenstelle] = []
    private var koppelt = false
    private var verbunden = false
    private var jeVerbunden = false
    private var getrenntGewesen = false
    private var wiederDaSeit: Int?
    private var neuKoppeln = false
    /// Ein `verbinden` ging ohne Fehler durch: Ab jetzt baut die Leitung die Strecke selbst wieder auf.
    private var angestossen = false
    private var letzterVersuchMs: Int?
    private var buchstabe: KameraBuchstabe?
    private var platz: String?
    private var hinweisText: String?
    private var eigenerZustand: GeraetZustand?
    private var meldungsAufgabe: Task<Void, Never>?
    private var verarbeitet = 0

    /// - Parameters:
    ///   - leitung: die Leitung dieses Geräts (Rolle Kamera). Die Kamera nimmt ihre Meldungen ab (über einen Verteiler).
    ///   - kamera: die Kamera dieses iPhones (für Akku, Speicher und die Aufnahme-Befehle der Regie).
    ///   - hallo: wer dieses Gerät ist (Name, Art, Version).
    public init(leitung: any Leitung, kamera: any Kamera, hallo: Hallo,
                uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                zeitpunkt: @escaping @Sendable () -> Zeitpunkt = { Zeitpunkt(Date()) }) {
        self.leitung = leitung
        let verteiler = LeitungsVerteiler(leitung)
        self.verteiler = verteiler
        self.zweig = verteiler.zweig()
        self.kamera = kamera
        self.hallo = hallo
        self.uhrMs = uhrMs
        self.zeitpunkt = zeitpunkt
    }

    // MARK: - Bedienen

    /// Beginnt zuzuhören und sucht die Regie. Ist dieses iPhone schon gekoppelt, verbindet es sich ohne Code.
    public func starten() async {
        guard meldungsAufgabe == nil else { return }
        let strom = zweig.meldungen
        meldungsAufgabe = Task { [weak self] in
            for await meldung in strom {
                guard let k = self else { return }
                await k.behandeln(meldung)
            }
        }
        eigenerZustand = KameraWerte.geraetZustand(await kamera.zustand())
        if let bekannt = await leitung.gekoppelte().first {
            regie = bekannt
            await steuerungFuer(bekannt)
        }
        try? await leitung.suchen()
        await versuchen()
    }

    /// Koppelt mit der Regie in Reichweite, mit dem Code von ihrem Bildschirm.
    public func koppeln(code: String) async {
        let ziffern = code.filter { !$0.isWhitespace }
        guard KoppelCode.istGueltig(ziffern) else {
            hinweisText = GeraeteSaetze.codeSechsZiffern
            return
        }
        guard let ziel = gefunden.first(where: { $0.id == regie?.id }) ?? gefunden.first else {
            hinweisText = GeraeteSaetze.keineRegie
            return
        }
        let s = await steuerungFuer(ziel)
        koppelt = true
        hinweisText = nil
        do {
            try await s.koppeln(code: ziffern)
        } catch {
            koppelt = false
            hinweisText = GeraeteSaetze.fehler(error)
        }
    }

    /// Wird regelmäßig gerufen: frischt Akku und Speicher auf, gibt der Steuerung die Zeit und versucht die gekoppelte Regie
    /// zu erreichen, solange die erste Verbindung noch nicht steht.
    public func tick() async {
        eigenerZustand = KameraWerte.geraetZustand(await kamera.zustand())
        await steuerung?.tick()
        if let s = steuerung {
            let a = await s.ansicht()
            if let b = a.buchstabe {
                buchstabe = b
                platz = a.platz
            }
        }
        if let letzter = letzterVersuchMs, uhrMs() - letzter < GeraeteTakt.verbindenAlleMs { return }
        await versuchen()
    }

    /// Hört auf zuzuhören und macht die Leitung zu (App-Ende, Wechsel der Rolle).
    public func schliessen() async {
        meldungsAufgabe?.cancel()
        meldungsAufgabe = nil
        steuerungsZweig?.abhaengen()
        zweig.abhaengen()
        await leitung.stoppen()
    }

    // MARK: - Lesen

    public func ansicht() async -> GeraeteKameraAnsicht {
        var satz = hinweisText
        if satz == nil, let s = steuerung {
            let k = await s.ansicht()
            if let h = k.hinweis, h != KopplungsSaetze.keineVerbindung, h != KopplungsSaetze.keineVerbindungAufnahme {
                satz = h
            }
        }
        return GeraeteKameraAnsicht.bauen(gekoppelt: regie, gefunden: gefunden, koppelt: koppelt, verbunden: verbunden,
                                          jeVerbunden: jeVerbunden, wiederDaSeit: wiederDaSeit, jetztMs: uhrMs(),
                                          buchstabe: buchstabe, platz: platz, eigenerZustand: eigenerZustand,
                                          neuKoppeln: neuKoppeln, hinweis: satz)
    }

    /// Die Steuerung der Kamera (für die Aufnahme-Befehle der Regie); nil, solange nicht gekoppelt.
    public func kameraSteuerung() -> KameraSteuerung? { steuerung }

    /// Alles verarbeitet, was die Zweige bekamen, und nichts mehr zu senden (für Tests, die auf Ruhe warten).
    func ruhig() async -> Bool {
        if zweig.zugestellt() != verarbeitet { return false }
        if let s = steuerung, let z = steuerungsZweig {
            let fertig = await s.verarbeiteteMeldungen()
            if z.zugestellt() != fertig { return false }
            let frei = await s.sendetNichts()
            if !frei { return false }
        }
        return true
    }

    /// Wie viele Meldungen der Leitung der Verteiler schon weitergab (für Tests, die auf Ruhe warten).
    nonisolated func verteilteMeldungen() -> Int { verteiler.verteilt() }

    // MARK: - Innen

    /// Die Steuerung für diese Regie; eine neue, wenn es noch keine gibt oder sie zu einer anderen Regie gehört.
    @discardableResult
    private func steuerungFuer(_ ziel: Gegenstelle) async -> KameraSteuerung {
        if let s = steuerung, regieDerSteuerung == ziel.id { return s }
        steuerungsZweig?.abhaengen()
        let z = verteiler.zweig()
        let s = KameraSteuerung(leitung: z, kamera: kamera, regie: ziel, hallo: hallo, uhrMs: uhrMs, zeitpunkt: zeitpunkt)
        steuerungsZweig = z
        steuerung = s
        regieDerSteuerung = ziel.id
        buchstabe = nil
        platz = nil
        await s.starten()
        return s
    }

    private var regieDerSteuerung: Kennung?
    private var versuchLaeuft = false

    /// Ein Versuch, die gekoppelte Regie ohne Code zu erreichen (nur bis die Leitung es selbst übernimmt).
    private func versuchen() async {
        guard regie != nil, let s = steuerung, !verbunden, !angestossen, !neuKoppeln, !koppelt, !versuchLaeuft else { return }
        letzterVersuchMs = uhrMs()
        // Der Actor ist während `verbinden` offen (eine Meldung kann dazwischen kommen): nie zwei Versuche zugleich.
        versuchLaeuft = true
        defer { versuchLaeuft = false }
        do {
            try await s.verbinden()
            angestossen = true
        } catch LeitungsFehler.keinSchluessel {
            neuKoppeln = true
            hinweisText = KopplungsSaetze.koppelnAbgelehnt(.unbekannt)
        } catch {
            // Noch nicht in Sicht: beim nächsten `.gefunden` oder nach `GeraeteTakt.verbindenAlleMs` noch einmal.
        }
    }

    private func behandeln(_ meldung: LeitungsMeldung) async {
        switch meldung {
        case .gefunden(let g):
            if let i = gefunden.firstIndex(where: { $0.id == g.id }) { gefunden[i] = g } else { gefunden.append(g) }
            if g.id == regie?.id {
                regie = g
                // Die Regie ist (wieder) in Sicht, etwa nach ihrem Neustart: gleich verbinden, nicht auf den Takt warten.
                if !verbunden { angestossen = false }
                await versuchen()
            }
        case .verschwunden(let g):
            gefunden.removeAll { $0.id == g.id }
        case .gekoppelt(let g):
            koppelt = false
            neuKoppeln = false
            hinweisText = nil
            regie = g
            angestossen = true
            // Eine Kamera gehört zu einer Regie: andere gekoppelte vergessen.
            for alt in await leitung.gekoppelte() where alt.id != g.id { await leitung.vergessen(alt) }
        case .koppelnAbgelehnt(_, let grund):
            koppelt = false
            hinweisText = KopplungsSaetze.koppelnAbgelehnt(grund)
            if grund == .unbekannt { neuKoppeln = true }
        case .verbunden(let g, _, _, _):
            if g.id == regie?.id || g.id == regieDerSteuerung {
                verbunden = true
                jeVerbunden = true
                angestossen = true
                if getrenntGewesen {
                    getrenntGewesen = false
                    wiederDaSeit = uhrMs()
                }
                if hinweisText == KopplungsSaetze.koppelnAbgelehnt(.unbekannt) { hinweisText = nil }
            }
        case .abriss(let g, _, _):
            if g.id == regie?.id, verbunden {
                verbunden = false
                getrenntGewesen = true
                wiederDaSeit = nil
            }
        case .vergessen(let g):
            if g.id == regie?.id { regie = nil }
        case .nachricht, .regieGesperrt, .fehler:
            break
        }
        verarbeitet += 1
    }
}
