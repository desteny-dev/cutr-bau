import Foundation
import Observation
import DrehKern

/// Was auf der Probe-Seite „Kopplung“ gemessen wird.
enum KopplungLauf: Equatable, Sendable {
    /// „Aufnahme mit Piep“: kurze Aufnahme auf beiden Geräten, ein Piep am Anfang, einer am Ende.
    case aufnahme
    /// „Dauerlauf 20 min“: 20 Minuten, ein Piep je Minute.
    case dauerlauf

    /// So lange läuft die Aufnahme (ms).
    var dauerMs: Int {
        switch self {
        case .aufnahme: return 11_000
        case .dauerlauf: return 1_200_000
        }
    }

    /// Wann die Pieps gespielt werden (ms nach dem Start der Regie-Aufnahme). Dauerlauf: der erste nach 3 s, dann einer je Minute.
    var piepZeitenMs: [Int] {
        switch self {
        case .aufnahme:
            return [3_000, 8_000]
        case .dauerlauf:
            var zeiten: [Int] = []
            var zeit = 3_000
            while zeit < 1_200_000 {
                zeiten.append(zeit)
                zeit += 60_000
            }
            return zeiten
        }
    }
}

/// Der Ablauf der Probe-Seite „Kopplung“ (Auftrag VG2): Rolle wählen, koppeln, gemeinsam aufnehmen, messen.
/// Er benutzt nur die Schnittstelle `Leitung` und die Ausrüstung der Probe; die Rechnungen der Uhr sind die des Kerns (`UhrMessung`).
/// Er schreibt je Gerät einen Ordner `Probe_<Datum>_<Buchstabe>/` mit Clip, `ereignisse.jsonl` und `messung.json`.
/// Weder der Code noch der Schlüssel stehen in einem Text, den dieser Ablauf anzeigt oder schreibt.
@MainActor
@Observable
final class KopplungAblauf {
    // Für die Seite
    private(set) var rolle: LeitungsRolle?
    var funkweg: Funkweg = .direkt
    private(set) var verbunden = false
    private(set) var gegenstelle: Gegenstelle?
    private(set) var gefundene: [Gegenstelle] = []
    var gewaehlt: Gegenstelle?
    /// Der Code, den die Regie zeigt (sonst leer).
    private(set) var code = ""
    private(set) var codeRestS = 0
    private(set) var gesperrt = false
    /// Was die Kamera eingibt.
    var eingabe = ""
    private(set) var status = ""
    private(set) var lauf: KopplungLauf?
    private(set) var aufnahmeLaeuft = false
    private(set) var dauerS = 0
    private(set) var ordnerName = ""
    private(set) var zaehler = KopplungZaehler()
    private(set) var piepeGespielt = 0
    private(set) var gekoppeltInS: Int?
    private(set) var bekannteGeraete = 0

    let ausruestung: ProbeAusruestung
    let eigeneId: Kennung
    let geraetName: String

    /// Bereitet die Kamera des Geräts vor (Erlaubnisse, Format); nil = ok, sonst ein Satz.
    @ObservationIgnored private let kameraVorbereiten: @MainActor () async -> String?
    @ObservationIgnored private let leitungBauen: @MainActor (LeitungsRolle, Funkweg, Kennung, String) -> any Leitung

    // Für den Durchgang
    @ObservationIgnored private var leitung: (any Leitung)?
    @ObservationIgnored private var meldungenTask: Task<Void, Never>?
    @ObservationIgnored private var uhrTask: Task<Void, Never>?
    @ObservationIgnored private var taktTask: Task<Void, Never>?
    @ObservationIgnored private var laufTask: Task<Void, Never>?
    @ObservationIgnored private var sicherheitsTask: Task<Void, Never>?
    @ObservationIgnored private var endeTask: Task<Bool, Never>?
    @ObservationIgnored private var sitzungNullUhr = 0
    @ObservationIgnored private var codeBisUhr = 0
    @ObservationIgnored private var nachrichtenNr = 0
    @ObservationIgnored private var quittiert: Set<Int> = []
    @ObservationIgnored private var gesehenBefehle: Set<Int> = []
    @ObservationIgnored private var bekannte: Set<Kennung> = []
    @ObservationIgnored private var vorfaelle: [ProbeAblauf.Vorfall] = []
    @ObservationIgnored private var hitzeVerlauf: [ProbeMessung.Hitzepunkt] = []
    @ObservationIgnored private var naechsteHitzeMs = 0
    @ObservationIgnored private var aufnahmeOrdner: URL?
    @ObservationIgnored private var aufnahmeNullUhr = 0
    @ObservationIgnored private var aufnahmeBuchstabe: KameraBuchstabe = .a
    @ObservationIgnored private var akkuVorher = 0
    @ObservationIgnored private var format = KameraFormat(breite: 0, hoehe: 0, bildrate: 0, codec: "", istZiel: false)
    @ObservationIgnored private var dauerlaufZeile: KopplungMessung.DauerlaufZeile?
    @ObservationIgnored private var kameraBereit = false
    @ObservationIgnored private var beendet = false

    /// Die Kamera nimmt höchstens so lange auf, auch wenn die Regie das Ende nicht mehr schicken kann (Dauerlauf plus 2 Minuten).
    static let hoechstdauerMs = 1_320_000
    /// Wie oft ein Befehl höchstens neu gesendet wird, und wie lange auf die Quittung gewartet wird.
    static let befehlVersucheMax = 10
    static let quittungWartenMs = 1_500
    /// Die Uhr wird zu Beginn jede Sekunde gemessen (8 Mal), danach alle 10 s.
    static let uhrSchnellAnzahl = 8
    static let uhrTaktMs = 10_000

    init(ausruestung: ProbeAusruestung, eigeneId: Kennung, geraetName: String,
         kameraVorbereiten: @escaping @MainActor () async -> String?,
         leitungBauen: @escaping @MainActor (LeitungsRolle, Funkweg, Kennung, String) -> any Leitung = KopplungAblauf.echteLeitung) {
        self.ausruestung = ausruestung
        self.eigeneId = eigeneId
        self.geraetName = geraetName
        self.kameraVorbereiten = kameraVorbereiten
        self.leitungBauen = leitungBauen
    }

    /// Die echte Leitung: `NetzLeitung` mit Schlüsselbund und CryptoKit.
    static let echteLeitung: @MainActor (LeitungsRolle, Funkweg, Kennung, String) -> any Leitung = { rolle, funkweg, id, name in
        NetzLeitung(rolle: rolle, eigeneId: id, name: name, funkweg: funkweg)
    }

    /// Die beständige Kennung dieses Geräts (einmal angelegt, bleibt bei jedem Start gleich).
    static func geraeteKennung(speicher: UserDefaults = .standard) -> Kennung {
        let schluessel = "kopplung_geraet_id"
        if let text = speicher.string(forKey: schluessel), let id = Kennung(text: text) { return id }
        let neu = Kennung()
        speicher.set(neu.text, forKey: schluessel)
        return neu
    }

    var buchstabe: KameraBuchstabe { rolle == .kamera ? .b : .a }
    var laengsterAbrissS: Double { Double(zaehler.laengsterAbrissMs) / 1000 }

    // MARK: Rolle wählen und beginnen

    /// Beginnt die Sitzung in einer Rolle: Die Regie wird sichtbar und zeigt einen Code, die Kamera sucht.
    func beginnen(als neueRolle: LeitungsRolle) async {
        guard rolle == nil else { return }
        beendet = false
        rolle = neueRolle
        zaehler = KopplungZaehler()
        piepeGespielt = 0
        quittiert = []
        gesehenBefehle = []
        vorfaelle = []
        gefundene = []
        gewaehlt = nil
        eingabe = ""
        code = ""
        gesperrt = false
        gekoppeltInS = nil
        gekoppeltMs = nil
        verbunden = false
        gegenstelle = nil
        sitzungNullUhr = ausruestung.uhrMs()
        status = ""
        let neu = leitungBauen(neueRolle, funkweg, eigeneId, geraetName)
        leitung = neu
        let strom = neu.meldungen
        meldungenTask = Task { [weak self] in
            for await meldung in strom {
                await self?.verarbeiten(meldung)
            }
        }
        taktTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                self?.takt()
            }
        }
        let schonGekoppelt = await neu.gekoppelte()
        bekannte = Set(schonGekoppelt.map(\.id))
        bekannteGeraete = bekannte.count
        do {
            switch neueRolle {
            case .regie:
                try await neu.anzeigen(name: geraetName)
                try await codeAusgeben()
                status = "Die Regie ist sichtbar. Gib den Code auf dem Kamera-iPhone ein."
            case .kamera:
                try await neu.suchen()
                status = "Die Kamera sucht die Regie …"
            }
        } catch {
            status = "Das ging nicht: \(Self.text(error))"
        }
    }

    /// Regie: ein neuer Code (hebt eine Sperre auf).
    func neuerCode() async {
        guard rolle == .regie else { return }
        do {
            try await codeAusgeben()
            status = "Neuer Code. Er gilt 2 Minuten."
        } catch {
            status = "Der Code ließ sich nicht erzeugen: \(Self.text(error))"
        }
    }

    private func codeAusgeben() async throws {
        guard let leitung else { throw LeitungsFehler.nichtBereit }
        let neu = try await leitung.neuerCode()
        code = neu.ziffern
        codeBisUhr = neu.gueltigBisMs
        gesperrt = false
        takt()
    }

    /// Kamera: koppelt mit der gewählten Regie und dem eingegebenen Code.
    func koppeln() async {
        guard rolle == .kamera, let leitung, let ziel = gewaehlt ?? (gefundene.count == 1 ? gefundene.first : nil) else { return }
        guard KoppelCode.istGueltig(eingabe) else {
            status = "Der Code hat 6 Ziffern."
            return
        }
        let text = eingabe
        status = "Koppeln …"
        do {
            try await leitung.koppeln(mit: ziel, code: text, strecke: .befehle)
        } catch {
            status = "Das Koppeln ging nicht: \(Self.text(error))"
        }
        // Der Code steht nicht länger im Eingabefeld als nötig.
        eingabe = ""
    }

    /// Löscht den Schlüssel dieses Geräts für alle gekoppelten Geräte („Vergessen“).
    func vergessen() async {
        guard let leitung else { return }
        for gerat in await leitung.gekoppelte() {
            await leitung.vergessen(gerat)
        }
        bekannte = []
        bekannteGeraete = 0
        verbunden = false
        gegenstelle = nil
        status = "Vergessen. Zum nächsten Verbinden braucht es wieder einen Code."
    }

    /// Beendet die Sitzung (zurück zur Rollen-Wahl). Eine laufende Aufnahme wird beendet und geschrieben.
    func beenden() async {
        beendet = true
        laufTask?.cancel()
        sicherheitsTask?.cancel()
        if aufnahmeLaeuft { await aufnahmeBeenden() }
        uhrTask?.cancel()
        taktTask?.cancel()
        meldungenTask?.cancel()
        laufTask = nil
        sicherheitsTask = nil
        uhrTask = nil
        taktTask = nil
        meldungenTask = nil
        await leitung?.stoppen()
        leitung = nil
        rolle = nil
        verbunden = false
        gegenstelle = nil
        lauf = nil
        code = ""
        status = ""
    }

    // MARK: Meldungen der Leitung

    private func jetztMs() -> Int { ausruestung.uhrMs() - sitzungNullUhr }

    private func verarbeiten(_ meldung: LeitungsMeldung) async {
        guard rolle != nil else { return }
        switch meldung {
        case .gefunden(let g):
            guard rolle == .kamera else { return }
            if !gefundene.contains(g) { gefundene.append(g) }
            if gewaehlt == nil && gefundene.count == 1 { gewaehlt = g }
            if bekannte.contains(g.id), !verbunden {
                status = "Regie gefunden. Verbinden ohne Code …"
                do { try await leitung?.verbinden(mit: g, strecke: .befehle) } catch {
                    status = "Das Verbinden ging nicht: \(Self.text(error))"
                }
            }
        case .verschwunden(let g):
            gefundene.removeAll { $0 == g }
            if gewaehlt == g { gewaehlt = nil }
        case .gekoppelt(let g):
            gegenstelle = g
            bekannte.insert(g.id)
            bekannteGeraete = bekannte.count
            gekoppeltInS = jetztMs() / 1000
            gekoppeltMs = jetztMs()
            gesperrt = false
            status = "Gekoppelt mit \(g.name)."
        case .koppelnAbgelehnt(_, let grund):
            status = Self.text(grund)
        case .regieGesperrt:
            gesperrt = true
            status = "Regie gesperrt: 5 falsche Codes. Tippe auf „Neuer Code“."
        case .verbunden(let g, let strecke, let wiedergefunden, let zeit):
            guard strecke == .befehle else { return }
            gegenstelle = g
            verbunden = true
            status = wiedergefunden ? "Wiedergefunden." : "Verbunden mit \(g.name)."
            zaehler.wiedergefunden(zeitMs: zeit - sitzungNullUhr)
            if rolle == .regie { uhrMessenStarten() }
        case .nachricht(let g, let strecke, let nachricht):
            guard strecke == .befehle else { return }
            await nachrichtKommt(nachricht, von: g)
        case .abriss(let g, let strecke, let zeit):
            guard strecke == .befehle else { return }
            verbunden = false
            zaehler.abriss(beginnMs: zeit - sitzungNullUhr)
            vorfall(.geraetWeg, ["geraet_id": .text(g.id.text)])
            status = "Die Leitung ist abgerissen. Sie sucht sich neu …"
        case .vergessen:
            verbunden = false
            gegenstelle = nil
            bekannte = []
            bekannteGeraete = 0
        case .fehler(_, let text):
            status = text
        }
    }

    private func nachrichtKommt(_ nachricht: Nachricht, von quelle: Gegenstelle) async {
        switch nachricht.inhalt {
        case .uhrFrage:
            // t1 gleich bei Ankunft, t2 gleich beim Bauen der Antwort: dazwischen liegt nur dieses Bauen.
            let t1 = ausruestung.uhrMs()
            let antwort = UhrAntwort(zuNr: nachricht.nr, frageZeitMs: nachricht.zeitMs, empfangenMs: t1)
            _ = await senden(neueNachricht(.uhrAntwort(antwort)))
        case .uhrAntwort(let antwort):
            let t3 = ausruestung.uhrMs()
            let messung = UhrMessung(t0: antwort.frageZeitMs, t1: antwort.empfangenMs, t2: nachricht.zeitMs, t3: t3)
            guard messung.gueltig else { return }
            zaehler.uhr(messung, zeitMs: messung.zeitMs - sitzungNullUhr)
            vorfall(.uhrGemessen, [
                "geraet_id": .text(quelle.id.text),
                "versatz_ms": .ganzzahl(messung.versatzMs),
                "genauigkeit_ms": .ganzzahl(messung.genauigkeitMs),
            ])
        case .quittung(let q):
            quittiert.insert(q.zuNr)
        case .befehl(let befehl):
            let neu = gesehenBefehle.insert(nachricht.nr).inserted
            _ = await senden(neueNachricht(.quittung(Quittung(zuNr: nachricht.nr))))
            guard neu, rolle == .kamera else { return }
            kameraBefehl(befehl)
        default:
            break
        }
    }

    /// Kamera: führt einen Befehl der Regie aus (jeder nur einmal; die Quittung ist schon raus).
    private func kameraBefehl(_ befehl: Befehl) {
        switch befehl {
        case .start:
            Task { [weak self] in await self?.kameraAufnahmeStarten() }
        case .tonMarke:
            vorfall(.tonMarke, ["stelle": .text("regie")])
        case .ende:
            Task { [weak self] in await self?.aufnahmeBeenden() }
        default:
            break
        }
    }

    // MARK: Uhr

    /// Regie: Startet die Uhr-Messung (einmal je Sitzung): die ersten Fragen jede Sekunde, danach alle 10 s.
    private func uhrMessenStarten() {
        guard uhrTask == nil else { return }
        uhrTask = Task { [weak self] in
            var anzahl = 0
            while !Task.isCancelled {
                guard let selbst = self else { return }
                if selbst.verbunden {
                    _ = await selbst.senden(selbst.neueNachricht(.uhrFrage))
                    anzahl += 1
                }
                let schnell = anzahl < KopplungAblauf.uhrSchnellAnzahl
                let warte: UInt64 = schnell ? 1_000_000_000 : UInt64(KopplungAblauf.uhrTaktMs) * 1_000_000
                try? await Task.sleep(nanoseconds: warte)
            }
        }
    }

    // MARK: Senden

    private func neueNachricht(_ inhalt: NachrichtInhalt) -> Nachricht {
        nachrichtenNr += 1
        return Nachricht(von: eigeneId, nr: nachrichtenNr, zeitMs: ausruestung.uhrMs(), inhalt: inhalt)
    }

    private func senden(_ nachricht: Nachricht) async -> Bool {
        guard let leitung, let ziel = gegenstelle else { return false }
        do {
            try await leitung.senden(nachricht, an: ziel, strecke: .befehle)
            return true
        } catch {
            return false
        }
    }

    /// Regie: schickt einen Befehl und wartet auf die Quittung. Ohne Quittung (oder bei Abriss) wird er mit derselben Nummer
    /// noch einmal geschickt; jede Wiederholung zählt. Wahr, wenn die Kamera ihn quittiert hat.
    private func befehlSenden(_ befehl: Befehl) async -> Bool {
        let nachricht = neueNachricht(.befehl(befehl))
        var versuch = 0
        while versuch < Self.befehlVersucheMax, !Task.isCancelled {
            if versuch > 0 { zaehler.wiederholteBefehle += 1 }
            versuch += 1
            if await senden(nachricht) {
                var gewartet = 0
                while gewartet < Self.quittungWartenMs {
                    if quittiert.contains(nachricht.nr) { return true }
                    try? await Task.sleep(nanoseconds: 50_000_000)
                    gewartet += 50
                }
                if quittiert.contains(nachricht.nr) { return true }
            } else {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        return false
    }

    // MARK: Aufnahme

    /// Regie: „Aufnahme mit Piep“ oder „Dauerlauf 20 min“.
    func laufStarten(_ art: KopplungLauf) {
        guard rolle == .regie, verbunden, lauf == nil, laufTask == nil else { return }
        lauf = art
        laufTask = Task { [weak self] in await self?.regieLauf(art) }
    }

    /// Regie: bricht den Lauf ab (die Aufnahme wird beendet und geschrieben).
    func laufAbbrechen() {
        laufTask?.cancel()
    }

    /// Kamera: beendet die Aufnahme von Hand (wenn die Regie das Ende nicht mehr schicken kann).
    func kameraAufnahmeBeendenVonHand() async {
        guard rolle == .kamera else { return }
        await aufnahmeBeenden()
    }

    private func regieLauf(_ art: KopplungLauf) async {
        defer {
            lauf = nil
            laufTask = nil
        }
        if let satz = await kameraBereitMachen() {
            status = "Die Kamera ist nicht bereit: \(satz)"
            return
        }
        status = "Start …"
        guard await befehlSenden(.start) else {
            status = "Die Kamera hat den Start nicht bestätigt."
            return
        }
        do {
            try await aufnahmeBeginnen(buchstabe: .a)
        } catch {
            status = "Die Aufnahme ließ sich nicht starten: \(Self.text(error))"
            _ = await befehlSenden(.ende)
            return
        }
        status = "Es läuft."
        let zeiten = art.piepZeitenMs
        var naechster = 0
        piepeGespielt = 0
        while !Task.isCancelled {
            let t = laufZeitMs()
            if t >= art.dauerMs { break }
            if naechster < zeiten.count, t >= zeiten[naechster] {
                piepen(stelle: art == .dauerlauf ? "minute" : (naechster == 0 ? "start" : "stopp"))
                naechster += 1
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        let istMs = laufZeitMs()
        if art == .dauerlauf {
            dauerlaufZeile = KopplungMessung.DauerlaufZeile(sollMs: art.dauerMs, istMs: istMs, piepe: piepeGespielt)
        }
        // Das Ende geht gleichzeitig mit dem eigenen Stoppen raus; die Quittung wird danach abgewartet.
        endeTask = Task { [weak self] () -> Bool in
            guard let selbst = self else { return false }
            return await selbst.befehlSenden(.ende)
        }
        await aufnahmeBeenden()
        let angekommen = await endeTask?.value ?? false
        endeTask = nil
        if angekommen {
            status = "Fertig. Ordner: \(ordnerName)"
        } else {
            status = "Fertig. Die Kamera hat das Ende nicht bestätigt; sie hört nach 22 Minuten von selbst auf. Ordner: \(ordnerName)"
        }
    }

    /// Spielt den Piep der Regie (beide Geräte stehen nebeneinander und hören ihn) und sagt der Kamera, dass er kam.
    private func piepen(stelle: String) {
        ausruestung.piep()
        piepeGespielt += 1
        vorfall(.tonMarke, ["stelle": .text(stelle)])
        Task { [weak self] in _ = await self?.befehlSenden(.tonMarke) }
    }

    /// Kamera: beginnt die Aufnahme auf den Befehl „start“.
    private func kameraAufnahmeStarten() async {
        guard !aufnahmeLaeuft else { return }
        if let satz = await kameraBereitMachen() {
            status = "Die Kamera ist nicht bereit: \(satz)"
            return
        }
        do {
            try await aufnahmeBeginnen(buchstabe: .b)
            status = "Es läuft. Die Regie beendet es."
        } catch {
            status = "Die Aufnahme ließ sich nicht starten: \(Self.text(error))"
            return
        }
        sicherheitsTask?.cancel()
        sicherheitsTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(KopplungAblauf.hoechstdauerMs) * 1_000_000)
            guard !Task.isCancelled else { return }
            await self?.aufnahmeBeenden()
        }
    }

    private func kameraBereitMachen() async -> String? {
        if kameraBereit { return nil }
        let fehler = await kameraVorbereiten()
        if fehler == nil { kameraBereit = true }
        return fehler
    }

    private func aufnahmeBeginnen(buchstabe: KameraBuchstabe) async throws {
        let name = KopplungOrdner.name(datum: Date(), buchstabe: buchstabe)
        let ziel = ausruestung.basisOrdner.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
        aufnahmeOrdner = ziel
        aufnahmeBuchstabe = buchstabe
        ordnerName = name
        await ausruestung.ordnerSetzen(ziel)
        format = await ausruestung.kamera.format()
        akkuVorher = GeraetWerte.akku().prozent
        hitzeVerlauf = []
        dauerlaufZeile = nil
        // Die Vorfälle von vor der Aufnahme (Abriss, Uhr) gehören nicht in den Clip.
        vorfaelle = []
        try await ausruestung.kamera.starten(dateiname: ausruestung.dateiname)
        aufnahmeNullUhr = ausruestung.uhrMs()
        aufnahmeLaeuft = true
        dauerS = 0
        hitzeAnhaengen(zeitMs: 0)
        naechsteHitzeMs = ProbeAblauf.hitzeTaktMs
    }

    /// Beendet die Aufnahme und schreibt den Ordner. Wirkt nur einmal (ein zweiter Aufruf findet keine Aufnahme mehr).
    private func aufnahmeBeenden() async {
        guard aufnahmeLaeuft else { return }
        aufnahmeLaeuft = false
        sicherheitsTask?.cancel()
        sicherheitsTask = nil
        do {
            let clip = try await ausruestung.kamera.stoppen()
            let zustand = await ausruestung.kamera.zustand()
            zaehler.abschliessen(endeMs: jetztMs())
            try schreiben(clip: clip, verloreneBilder: zustand.verloreneBilder)
            if rolle == .kamera { status = "Fertig. Ordner: \(ordnerName)" }
        } catch {
            status = "Das Stoppen schlug fehl: \(Self.text(error))"
        }
    }

    // MARK: Takt und Vorfälle

    private func takt() {
        if code.isEmpty == false {
            codeRestS = max(0, (codeBisUhr - ausruestung.uhrMs() + 999) / 1000)
        }
        if aufnahmeLaeuft {
            let jetzt = laufZeitMs()
            dauerS = jetzt / 1000
            if jetzt >= naechsteHitzeMs {
                hitzeAnhaengen(zeitMs: jetzt)
                naechsteHitzeMs += ProbeAblauf.hitzeTaktMs
            }
        }
    }

    private func laufZeitMs() -> Int {
        max(0, ausruestung.uhrMs() - aufnahmeNullUhr)
    }

    private func hitzeAnhaengen(zeitMs: Int) {
        hitzeVerlauf.append(ProbeMessung.Hitzepunkt(zeitMs: zeitMs, stufe: GeraetWerte.hitzeJetzt()))
    }

    private func vorfall(_ art: EreignisArt, _ daten: [String: JSONWert]) {
        guard aufnahmeLaeuft else { return }
        vorfaelle.append(ProbeAblauf.Vorfall(uhrMs: ausruestung.uhrMs(), art: art, daten: daten))
    }

    // MARK: Schreiben

    @ObservationIgnored private var gekoppeltMs: Int?

    private func schreiben(clip: KameraClip, verloreneBilder: Int) throws {
        guard let ordner = aufnahmeOrdner else { return }
        let null = clip.erstesBildMs != 0 ? clip.erstesBildMs : aufnahmeNullUhr
        let dreh = Kennung()
        let liste = ProbeAblauf.ereignisse(
            vorfaelle: vorfaelle, nullUhr: null, dauerMs: clip.dauerMs, dreh: dreh, geraet: eigeneId, abbruch: nil)
        try EreignisDatei.schreiben(liste).write(to: ordner.appendingPathComponent(ProbeOrdner.ereignisse), options: .atomic)

        let groesse = (try? clip.datei.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        let messung = KopplungMessung(
            geraet: GeraetWerte.modell(), system: GeraetWerte.system(),
            rolle: rolle == .kamera ? "kamera" : "regie", buchstabe: aufnahmeBuchstabe.rawValue,
            funkweg: funkweg.messungsWort,
            bisGekoppeltMs: gekoppeltMs, aufnahmeBeginnMs: null,
            uhrMessungen: zaehler.uhrMessungen, abrisse: zaehler.abrisse, wiederholteBefehle: zaehler.wiederholteBefehle,
            dauerlauf: dauerlaufZeile,
            dateiname: clip.datei.lastPathComponent, dauerMs: clip.dauerMs, dateigroesseBytes: groesse,
            breite: format.breite > 0 ? format.breite : nil, hoehe: format.hoehe > 0 ? format.hoehe : nil,
            bildrate: format.bildrate > 0 ? format.bildrate : nil, codec: format.codec.isEmpty ? nil : format.codec,
            akkuVorher: min(100, max(0, akkuVorher)), akkuNachher: min(100, max(0, GeraetWerte.akku().prozent)),
            hitze: hitzeVerlauf, verloreneBilder: verloreneBilder)
        try Kodierung.schreiben(messung).write(to: ordner.appendingPathComponent(ProbeOrdner.messung), options: .atomic)
    }

    // MARK: Texte

    static func text(_ grund: KoppelAblehnung) -> String {
        switch grund {
        case .gesperrt: return "Regie gesperrt: 5 falsche Codes. Die Regie braucht einen neuen Code."
        case .abgelaufen: return "Der Code ist abgelaufen (2 Minuten). Die Regie zeigt einen neuen."
        case .keinCode: return "Auf der Regie ist kein Code offen."
        case .falsch: return "Der Code stimmt nicht."
        case .unbekannt: return "Die Regie kennt dieses Gerät nicht mehr. Neu koppeln, mit Code."
        case .protokoll: return "Die Regie spricht eine andere Version."
        case .abgebrochen: return "Die Verbindung brach beim Koppeln ab."
        }
    }

    static func text(_ fehler: any Error) -> String {
        switch fehler {
        case let l as LeitungsFehler:
            switch l {
            case .nichtGefunden: return "Das andere iPhone ist nicht in Reichweite."
            case .nichtVerbunden: return "Es ist keine Verbindung offen."
            case .keinSchluessel: return "Dieses iPhone ist nicht gekoppelt. Erst mit Code koppeln."
            case .codeUngueltig: return "Der Code hat 6 Ziffern."
            case .falscheRolle: return "Das geht nur auf der anderen Seite."
            case .nichtBereit: return "Die Leitung ist noch nicht bereit."
            case .protokoll: return "Die Gegenseite hält das Protokoll nicht ein."
            case .zuGross: return "Die Nachricht ist zu groß."
            }
        case let k as KameraFehlerMeldung:
            return ProbeAblauf.text(k)
        default:
            return fehler.localizedDescription
        }
    }
}
