import Foundation

// Auftrag VK3: die Kamera-Seite der Kopplung. Die `KameraSteuerung` läuft auf dem iPhone, das als Kamera mitdreht.
// Sie führt `KameraAblauf` (alle Regeln), die Leitung (VG2) und die Kamera (VG1) zusammen. Der Ablauf entscheidet,
// die Steuerung führt aus: Nachrichten senden, die Kamera starten und stoppen, Ereignisse weitergeben.
//
// Abriss: Die Aufnahme läuft weiter, ob die Regie da ist oder nicht (die Regeln stehen im `KameraAblauf`). Was nicht
// ankam, bleibt im Ausgang des Ablaufs und geht nach dem Wiederfinden der Reihe nach noch einmal; die Regie nimmt jedes
// Ereignis und jeden Clip nur einmal an (Kennung). Die Leitung baut die Strecke nach einem Abriss selbst wieder auf
// (`Leitung`); diese Steuerung merkt es an `.verbunden` und meldet sich sofort wieder.
//
// Live-Bild (Auftrag VK9): Die App liefert fertige Bilder mit `bildFertig`. Der Ablauf entscheidet, ob es gesendet wird (Stufe,
// Größe); die Steuerung sendet es über den Bild-Weg der Leitung und nur, wenn der Sendeweg der Befehle ruhig ist (eine wichtige
// Nachricht wartet nie hinter einem Bild). Ging das Bild nicht, ist es weg; es gibt keine Warteschlange für Bilder.
// Welche Stufe die App liefern soll, sagt die `liveSenke` (jede Änderung) und `liveAuftrag()` (der jetzige Stand).
//
// Zeit: `uhrMs` ist die gleichmäßige Uhr dieses Geräts (nicht die Uhrzeit). Wer die Steuerung bedient (die App, ein
// Test), ruft `tick()` regelmäßig auf (etwa alle 250 ms); es gibt keine eigene Zeitschleife.

/// Werte der Kamera für die Kopplung: Umrechnung ihres Zustands und ihrer Abbrüche in die Wörter der Nachrichten.
public enum KameraWerte {
    /// Wie viel Speicher eine Minute Aufnahme braucht (Annahme für 4K, 25 Bilder/s, HEVC), in Bytes. Daraus wird
    /// `reichtMinuten`; die echte Kamera kann es später genauer sagen.
    public static let bytesJeMinute = 150_000_000

    /// Der Zustand der Kamera als Zustand des Geräts, wie er an die Regie geht.
    public static func geraetZustand(_ z: KameraZustand, lage: Lage = .quer, kameraBereit: Bool = true) -> GeraetZustand {
        GeraetZustand(akkuProzent: z.akkuProzent, laedt: z.laedt, speicherFreiBytes: z.speicherFreiBytes,
                      reichtMinuten: max(0, z.speicherFreiBytes) / bytesJeMinute, hitze: z.hitze, lage: lage,
                      kameraBereit: kameraBereit, nimmtAuf: z.nimmtAuf)
    }

    /// Welcher Fehler zu einem Abbruch der Aufnahme gehört: Speicher voll bleibt Speicher voll, Hitze bleibt Hitze,
    /// Anruf und Hintergrund nehmen die Kamera weg.
    public static func fehler(fuer abbruch: KameraAbbruch) -> KameraFehler {
        switch abbruch {
        case .speicherVoll: return .speicherVoll
        case .hitze: return .hitze
        case .anruf, .hintergrund: return .kameraWeg
        }
    }
}

public actor KameraSteuerung {
    /// Nimmt die Ereignisse dieser Kamera entgegen, sobald sie entstanden sind (die App hängt sie an ihre Datei).
    public typealias Senke = @Sendable ([Ereignis]) async -> Void
    /// Nimmt die Aufträge „Bilder liefern, Stufe …“ entgegen (die App stellt ihren Bild-Ausgang danach ein).
    public typealias LiveSenke = @Sendable (LiveAuftrag) async -> Void
    /// Nimmt jeden fertigen Clip dieser Kamera entgegen (Auftrag E07: die App trägt ihn in die eigene Ablage ein; der Film
    /// bleibt auf diesem Gerät und geht nie über den Server).
    public typealias ClipSenke = @Sendable (Clip) async -> Void

    private let leitung: any Leitung
    private let kamera: any Kamera
    private let regie: Gegenstelle
    private let uhrMs: @Sendable () -> Int
    private let zeitpunkt: @Sendable () -> Zeitpunkt
    private let senke: Senke?
    private let liveSenke: LiveSenke?
    private let clipSenke: ClipSenke?
    private let sendeweg: Sendeweg
    private let vorschauQuelle: VorschauQuelle?

    private var ablauf: KameraAblauf
    private var verbunden = false
    private var hinweisText: String?
    private var protokoll: [Ereignis] = []
    private var kameraClips: [KameraClip] = []
    private var werteStand: GeraetZustand?
    private var meldungsAufgabe: Task<Void, Never>?
    private var abbruchAufgabe: Task<Void, Never>?
    private var verarbeitet = 0
    /// Auftrag E08: Clips, deren Vorschau-Datei noch zu machen ist, und die Größe der fertigen Dateien.
    private var vorschauWarteschlange: [Clip] = []
    private var vorschauDateien: [Kennung: (clip: Clip, bytes: Int)] = [:]
    private var vorschauArbeit: Task<Void, Never>?

    /// - Parameters:
    ///   - leitung: die Leitung dieses Geräts (Rolle Kamera).
    ///   - regie: die Regie, so wie die Leitung sie kennt.
    ///   - hallo: wer dieses Gerät ist (Name, Art, Version).
    ///   - naechsteClipNummer, vorhandeneDateinamen: wie im `KameraAblauf` (nach einem Neustart der App).
    ///   - uhrMs: gleichmäßige Uhr des Geräts in ms.
    ///   - zeitpunkt: die Uhrzeit, die ein Clip als Start bekommt.
    ///   - clipSenke: bekommt jeden fertigen Clip (Kennung, Dreh, Dateiname, Start, Dauer), gleich nach dem Stopp.
    ///   - vorschauQuelle: macht und liest die kleine Vorschau-Datei jedes Clips (Auftrag E08); nil = keine Vorschau.
    public init(leitung: any Leitung, kamera: any Kamera, regie: Gegenstelle, hallo: Hallo,
                kennungen: KennungQuelle = .zufall, naechsteClipNummer: Int = 1, vorhandeneDateinamen: [String] = [],
                uhrMs: @escaping @Sendable () -> Int = DrehSteuerung.echteUhr,
                zeitpunkt: @escaping @Sendable () -> Zeitpunkt = { Zeitpunkt(Date()) },
                senke: Senke? = nil, liveSenke: LiveSenke? = nil, clipSenke: ClipSenke? = nil,
                vorschauQuelle: VorschauQuelle? = nil) {
        self.leitung = leitung
        self.kamera = kamera
        self.regie = regie
        self.uhrMs = uhrMs
        self.zeitpunkt = zeitpunkt
        self.senke = senke
        self.liveSenke = liveSenke
        self.clipSenke = clipSenke
        self.vorschauQuelle = vorschauQuelle
        self.sendeweg = Sendeweg(leitung: leitung)
        self.ablauf = KameraAblauf(eigeneId: leitung.eigeneId, regieId: regie.id, hallo: hallo, kennungen: kennungen,
                                   naechsteClipNummer: naechsteClipNummer, vorhandeneDateinamen: vorhandeneDateinamen)
    }

    // MARK: - Verbinden

    /// Beginnt zuzuhören: den Meldungen der Leitung und den Abbrüchen der Kamera. Vor dem Koppeln oder Verbinden rufen.
    public func starten() async {
        guard meldungsAufgabe == nil else { return }
        let strom = leitung.meldungen
        meldungsAufgabe = Task { [weak self] in
            for await meldung in strom {
                guard let steuerung = self else { return }
                await steuerung.behandeln(meldung)
            }
        }
        let abbrueche = await kamera.abbrueche()
        abbruchAufgabe = Task { [weak self] in
            for await grund in abbrueche {
                guard let steuerung = self else { return }
                await steuerung.abbruch(grund)
            }
        }
        await werteAuffrischen()
        await eingeben(.zeit)
    }

    /// Zum ersten Mal mit der Regie verbinden, mit dem Code von ihrem Bildschirm.
    public func koppeln(code: String) async throws {
        try await leitung.koppeln(mit: regie, code: code, strecke: .befehle)
    }

    /// Die bekannte Regie ohne Code wiederfinden.
    public func verbinden() async throws {
        try await leitung.verbinden(mit: regie, strecke: .befehle)
    }

    /// Hört auf zuzuhören und macht die Leitung zu (App-Ende).
    public func schliessen() async {
        meldungsAufgabe?.cancel()
        meldungsAufgabe = nil
        abbruchAufgabe?.cancel()
        abbruchAufgabe = nil
        await leitung.stoppen()
    }

    // MARK: - Bedienen

    /// Wird regelmäßig gerufen: frischt die Werte der Kamera auf und gibt dem Ablauf die Zeit (`hallo`, `zustand`, Wiederholungen).
    public func tick() async {
        await werteAuffrischen()
        await eingeben(.zeit)
        vorschauAnstossen()
    }

    /// Nach einem Neustart der App: Clips, deren Vorschau-Datei noch da ist, gelten wieder als fertig (die Regie kann ihre
    /// Stücke nachfordern); Clips ohne Datei bekommen eine neue. Vor dem Verbinden rufen.
    public func vorschauWiederaufnehmen(_ clips: [Clip]) async {
        guard let quelle = vorschauQuelle else { return }
        for clip in clips {
            if let bytes = await quelle.vorhanden(clip) {
                await vorschauFertigMelden(clip, bytes: bytes)
            }
        }
    }

    /// Der eigene Stopp-Knopf am iPhone: Die Aufnahme dieser Kamera endet.
    public func knopfStopp() async {
        await eingeben(.knopfStopp)
    }

    /// Der Fehler ist vorbei (z. B. Speicher wurde frei): Die Kamera nimmt wieder Befehle zum Aufnehmen an.
    public func fehlerVorbei() async {
        await eingeben(.eigeneKamera(.fehlerVorbei))
    }

    /// Ein Live-Bild ist fertig (JPEG-Bytes, Maße, Uhr der Kamera bei der Aufnahme). Der Kern entscheidet, ob es gesendet wird;
    /// ist der Bild-Weg belegt oder wartet eine wichtige Nachricht, ist das Bild weg. Die App ruft das für jedes Bild, das sie liefert.
    public func bildFertig(daten: Data, breite: Int, hoehe: Int, aufnahmeMs: Int) async {
        let arbeit = ablauf.verarbeiten(.eigeneKamera(.bildFertig(groesse: daten.count, breite: breite, hoehe: hoehe,
                                                                  aufnahmeMs: aufnahmeMs)), jetztMs: uhrMs())
        var bild: Nachricht?
        var uebrig: [KameraAufgabe] = []
        for a in arbeit {
            if case .bildSenden(_, let n) = a { bild = n } else { uebrig.append(a) }
        }
        await abarbeiten(uebrig)
        guard var n = bild else { return }
        n.anhang = daten
        var genommen = false
        if await sendeweg.ruhig() { genommen = await leitung.bildSenden(n, an: regie) }
        if !genommen { await eingeben(.eigeneKamera(.bildVerworfen)) }
    }

    /// Welche Stufe die App jetzt liefern soll (auch bevor die erste Änderung kommt: nur Standbild).
    public func liveAuftrag() -> LiveAuftrag { ablauf.live.auftrag }

    /// Zähler des Live-Bilds dieser Kamera (Bilder, Auslassen, Zeit je Stufe).
    public func liveZaehler() -> LiveBildZaehler { ablauf.live.zaehlerStand(jetztMs: uhrMs()) }

    // MARK: - Lesen

    public func ansicht() -> KameraAnsicht {
        var satz = hinweisText
        if !verbunden, ablauf.willkommen != nil || ablauf.nimmtAuf {
            satz = ablauf.nimmtAuf ? KopplungsSaetze.keineVerbindungAufnahme : KopplungsSaetze.keineVerbindung
        }
        return KameraAnsicht(buchstabe: ablauf.willkommen?.buchstabe, platz: ablauf.willkommen?.platz,
                             verbunden: verbunden, nimmtAuf: ablauf.nimmtAuf, abgewiesen: ablauf.abgewiesen,
                             beendet: ablauf.beendet, clipZahl: kameraClips.count, hinweis: satz)
    }

    /// Die Ereignisse dieser Kamera (`aufnahme_start`, `aufnahme_ende` …), wie der Ablauf sie schrieb.
    public func ereignisse() -> [Ereignis] { protokoll }

    /// Die fertigen Clips dieser Kamera (Dateien auf diesem Gerät), in der Reihenfolge ihres Entstehens.
    public func abgeschlosseneClips() -> [KameraClip] { kameraClips }

    /// Der Ablauf (Ausgang, Aufnahme, Buchstabe …) zum Nachsehen.
    public func ablaufStand() -> KameraAblauf { ablauf }

    /// Wie viele Meldungen der Leitung schon bearbeitet sind (für Tests, die auf Ruhe warten).
    func verarbeiteteMeldungen() -> Int { verarbeitet }

    /// Nichts mehr zu senden (für Tests, die auf Ruhe warten).
    func sendetNichts() async -> Bool { await sendeweg.ruhig() }

    // MARK: - Innen

    private func behandeln(_ meldung: LeitungsMeldung) async {
        switch meldung {
        case .verbunden(let g, _, _, _):
            if g.id == regie.id {
                verbunden = true
                hinweisText = nil
                await eingeben(.zeit)
            }
        case .abriss(let g, _, _):
            if g.id == regie.id { verbunden = false }
        case .nachricht(let g, _, let n):
            if g.id == regie.id { await eingeben(.nachricht(n)) }
        case .koppelnAbgelehnt(_, let grund):
            hinweisText = KopplungsSaetze.koppelnAbgelehnt(grund)
        case .gefunden, .verschwunden, .gekoppelt, .regieGesperrt, .vergessen, .fehler:
            break
        }
        verarbeitet += 1
    }

    /// Die Kamera beendete die Aufnahme von selbst: Der Ablauf bekommt den Fehler; Hitze beendet im Ablauf nichts,
    /// die Kamera ist aber weg, also stoppt der Ablauf wie bei einem Druck auf den Stopp-Knopf.
    private func abbruch(_ grund: KameraAbbruch) async {
        let f = KameraWerte.fehler(fuer: grund)
        await eingeben(.eigeneKamera(.fehler(f)))
        if !f.beendetAufnahme { await eingeben(.knopfStopp) }
    }

    private func werteAuffrischen() async {
        let z = await kamera.zustand()
        var w = KameraWerte.geraetZustand(z)
        // „nimmt auf“ und der Fehler kommen immer aus dem Ablauf (`KameraAblauf.zustand`).
        w.nimmtAuf = false
        guard w != werteStand else { return }
        werteStand = w
        await eingeben(.eigeneKamera(.werte(w)))
    }

    /// Gibt dem Ablauf die Eingabe und führt alles aus, was er verlangt. Was die Kamera dabei meldet, geht gleich hinein.
    private func eingeben(_ eingabe: KameraEingabe) async {
        await abarbeiten(ablauf.verarbeiten(eingabe, jetztMs: uhrMs()))
    }

    // MARK: - Vorschau (Auftrag E08)

    /// Nichts mehr zu tun für die Vorschau: keine Datei in Arbeit, keine wartet (für Tests).
    func vorschauRuht() -> Bool { vorschauArbeit == nil && vorschauWarteschlange.isEmpty }

    /// Startet die Arbeit an der nächsten Vorschau-Datei, wenn keine läuft und die Kamera nicht aufnimmt (der Export soll
    /// die nächste Aufnahme nicht stören; ein schon laufender Export wird nicht unterbrochen).
    private func vorschauAnstossen() {
        guard vorschauArbeit == nil, !vorschauWarteschlange.isEmpty, !ablauf.nimmtAuf else { return }
        vorschauArbeit = Task { [weak self] in
            await self?.vorschauAbarbeiten()
        }
    }

    private func vorschauAbarbeiten() async {
        while !vorschauWarteschlange.isEmpty, !ablauf.nimmtAuf, let quelle = vorschauQuelle {
            let clip = vorschauWarteschlange.removeFirst()
            var bytes: Int?
            // Zwei Versuche; danach ist die Vorschau dieses Clips aufgegeben.
            for _ in 0..<2 where bytes == nil {
                bytes = await quelle.machen(clip)
            }
            let anzahl = VorschauRegel.anzahl(dauerMs: clip.dauerMs)
            if let b = bytes, VorschauRegel.passt(bytes: b, anzahl: anzahl) {
                await vorschauFertigMelden(clip, bytes: b)
            } else {
                await eingeben(.eigeneKamera(.vorschauAufgegeben(clip.id)))
            }
        }
        vorschauArbeit = nil
    }

    /// Alle Stücke dieser Vorschau stehen bereit (die Datei ist ganz): der Ablauf sendet sie, wenn sonst nichts zu senden ist.
    private func vorschauFertigMelden(_ clip: Clip, bytes: Int) async {
        let anzahl = VorschauRegel.anzahl(dauerMs: clip.dauerMs)
        guard VorschauRegel.passt(bytes: bytes, anzahl: anzahl) else {
            await eingeben(.eigeneKamera(.vorschauAufgegeben(clip.id)))
            return
        }
        vorschauDateien[clip.id] = (clip: clip, bytes: bytes)
        for s in 1...anzahl {
            await eingeben(.eigeneKamera(.vorschauFertig(VorschauStueck(clipId: clip.id, stueck: s))))
        }
    }

    private func abarbeiten(_ aufgaben: [KameraAufgabe]) async {
        var arbeit = aufgaben
        while !arbeit.isEmpty {
            let aufgabe = arbeit.removeFirst()
            let neu = await ausfuehren(aufgabe)
            arbeit.append(contentsOf: neu)
        }
    }

    private func ausfuehren(_ aufgabe: KameraAufgabe) async -> [KameraAufgabe] {
        switch aufgabe {
        case .senden(_, let nachricht):
            await sendeweg.senden(nachricht, an: regie)
            return []
        case .vorschauSenden(_, var nachricht):
            // Auftrag E08: Die Bytes des Stücks kommen aus der Vorschau-Datei; der Ablauf entscheidet nur, wann.
            guard case .vorschauStueck(let s) = nachricht.inhalt, let quelle = vorschauQuelle,
                  let datei = vorschauDateien[s.clipId] else { return [] }
            let anzahl = VorschauRegel.anzahl(dauerMs: datei.clip.dauerMs)
            guard let bereich = VorschauRegel.bereich(stueck: s.stueck, anzahl: anzahl, bytes: datei.bytes),
                  let daten = await quelle.lesen(datei.clip, bereich), daten.count == bereich.count else {
                // Die Datei ist nicht zu lesen: Die Vorschau dieses Clips ist aufgegeben (die Regie hört auf nachzufordern).
                return ablauf.verarbeiten(.eigeneKamera(.vorschauAufgegeben(s.clipId)), jetztMs: uhrMs())
            }
            nachricht.anhang = daten
            await sendeweg.senden(nachricht, an: regie)
            return []
        case .bildSenden:
            // Bilder gehen nur über `bildFertig` (dort steht, was zu senden ist).
            return []
        case .liveBild(let auftrag):
            await liveSenke?(auftrag)
            return []
        case .kameraStarten(_, let dateiname):
            do {
                try await kamera.starten(dateiname: dateiname)
            } catch {
                hinweisText = SteuerungsSaetze.kameraStartetNicht(error)
                return ablauf.verarbeiten(.eigeneKamera(.fehler(.kameraWeg)), jetztMs: uhrMs())
            }
            // Das erste Bild: die Uhr in dem Augenblick, in dem die Kamera „läuft“ sagt (so genau wie die Kamera es kann).
            let jetzt = uhrMs()
            return ablauf.verarbeiten(.eigeneKamera(.gestartet(erstesBildMs: jetzt, uhrzeit: zeitpunkt())), jetztMs: jetzt)
        case .kameraStoppen:
            var dauer = 0
            if case .stoppt(_, _, let erstesBildMs) = ablauf.aufnahme { dauer = max(0, uhrMs() - erstesBildMs) }
            var bildrate = KameraFormat.zielBildrate
            do {
                let clip = try await kamera.stoppen()
                kameraClips.append(clip)
                dauer = clip.dauerMs
                bildrate = clip.bildrate
            } catch {
                hinweisText = SteuerungsSaetze.clipNichtBeendet
                bildrate = await kamera.format().bildrate
            }
            let vorher = ablauf.fertigeClips.count
            let folge = ablauf.verarbeiten(.eigeneKamera(.gestoppt(dauerMs: dauer, bildrate: bildrate)), jetztMs: uhrMs())
            let neue = Array(ablauf.fertigeClips.dropFirst(vorher))
            if let clipSenke {
                for clip in neue { await clipSenke(clip) }
            }
            if vorschauQuelle != nil { vorschauWarteschlange.append(contentsOf: neue) }
            vorschauAnstossen()
            return folge
        case .protokoll(let ereignis):
            protokoll.append(ereignis)
            await senke?([ereignis])
            return []
        case .trennen:
            verbunden = false
            await leitung.trennen(regie, strecke: .befehle)
            return []
        case .hinweis(let satz):
            hinweisText = satz
            return []
        }
    }
}
