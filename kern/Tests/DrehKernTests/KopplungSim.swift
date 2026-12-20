import Foundation
@testable import DrehKern

// Nachgestellte Leitung (S03, nur für Tests): eine Regie und 1–3 Kameras, jedes Gerät mit eigener Uhr.
// Wahre Zeit = Uhr der Regie (ms). Die Kamera-Uhren haben Versatz und laufen auseinander (`SimUhr`).
// Alles geht über eine Termin-Liste; keine Rückrufe, kein Zufall außer `FesterZufall` (feste Saat).

/// Abriss: Nachrichten von und zu `geraet` (nil = alle Geräte) gehen zwischen `vonMs` und `bisMs` verloren
/// (geprüft beim Senden und beim Ankommen).
struct SimAbriss {
    var geraet: Kennung?
    var vonMs: Int
    var bisMs: Int
}

/// Einstellung der Leitung.
struct LeitungsEinstellung {
    /// Grund-Laufzeit Regie → Kamera und Kamera → Regie (ms).
    var hinMs: Double = 8
    var zurueckMs: Double = 8
    /// Zusätzliche Laufzeit, gleich verteilt in 0…schwankungMs.
    var schwankungMs: Double = 10
    /// Anteil verlorener Nachrichten (0…1).
    var verlust: Double = 0
    /// Anteil doppelt zugestellter Nachrichten.
    var doppelt: Double = 0
    /// Anteil Nachrichten, die 50–350 ms später kommen (und so andere überholen lassen).
    var vertauscht: Double = 0
    var abrisse: [SimAbriss] = []
}

/// Ein wahrer Aufnahme-Start (für die Prüfung der Uhr).
struct SimStart {
    let geraet: Kennung
    /// nil = die eigene Kamera der Regie.
    let clipId: Kennung?
    let wahrMs: Double
}

final class KopplungSim {
    static let regieId = Kopplung.regie
    /// Kamera-Kennungen in der Reihenfolge, in der die Geräte angehen (B vor C vor dem dritten).
    static let moeglicheKameras = [Kopplung.b, Kopplung.c, Kopplung.k(5)]
    static let namen = ["iPhone 18 Pro Max", "iPhone 13 Pro Max", "iPhone 15"]
    static let vorbereiten = DrehVorbereiten(videoKuerzel: "D13", drehNummer: 1, drehId: Kopplung.dreh, videoArt: .langvideo)!
    static let startVerzoegerungMs: Double = 120
    static let stoppVerzoegerungMs: Double = 80
    static let taktMs: Double = 100

    enum Termin {
        case nachricht(von: Kennung, an: Kennung, Nachricht)
        case bedienung(RegieBedienung)
        case kameraEingabe(Int, KameraEingabe)
        case modulGestartet(Int, instanz: Int, clipId: Kennung)
        case modulGestoppt(Int, instanz: Int)
        case vorschauTakt(Int, instanz: Int, clipId: Kennung)
        /// Auftrag E08: Die Vorschau-Datei ist fertig; alle Stücke stehen auf einmal bereit.
        case vorschauExport(Int, instanz: Int, clipId: Kennung, anzahl: Int)
        case regieGestartet
        case regieGestoppt
        case appBeenden(Int)
        case appStarten(Int, naechsteClipNummer: Int)
    }

    struct Eintrag {
        let zeit: Double
        let folge: Int
        let termin: Termin
    }

    /// Laufende Aufnahme im nachgestellten Kamera-Modul.
    struct Modul {
        let clipId: Kennung
        let erstesBildMs: Int
        var stueck: Int
    }

    let einstellung: LeitungsEinstellung
    let kameraIds: [Kennung]
    let uhren: [SimUhr]
    var zufall: FesterZufall
    private(set) var jetzt: Double = 0
    var termine: [Eintrag] = []
    var folge = 0
    var regieTakt: Double = 0
    var kameraTakt: [Double]

    var regie: RegieAblauf
    var kameras: [KameraAblauf?]
    var instanz: [Int]
    var module: [Modul?]
    var regieModulLaeuft = false
    /// Die Clips der eigenen Kamera der Regie, wie die App sie ablegt (ohne `start_dreh_ms`).
    var regieClips: [Clip] = []

    // Mitschrift
    /// Ereignisse, die jede Kamera in ihr eigenes Protokoll geschrieben hat (über Neustarts hinweg).
    var kameraProtokoll: [[Ereignis]]
    var liveBild: [(zeit: Double, kamera: Int, an: Bool)] = []
    var starts: [SimStart] = []
    var gespeicherteClips: [Clip] = []
    var vorschauGespeichert = 0
    var regieHinweise: [String] = []
    var kameraHinweise: [[String]]
    var getrennt: [Kennung] = []
    var gesendet = 0
    var verloren = 0
    /// Schritte einer Kamera, in denen ein Vorschau-Stück und eine andere Nachricht zugleich gingen (soll 0 sein).
    var vorschauNebenAnderem = 0
    /// Nachforderungen der Regie; davon während ein Befehl offen war (soll 0 sein).
    var nachforderungen = 0
    var nachforderungNichtRuhig = 0
    var kameraStarts: [Int]
    /// So viele Vorschau-Stücke (Nummer ≥ 2) gehen absichtlich verloren.
    var vorschauVerwerfen = 0
    /// Auftrag E08: nil = die Stücke werden während der Aufnahme fertig (VK3); sonst entsteht die Vorschau-Datei so viele ms
    /// nach dem Stopp, und alle Stücke stehen dann auf einmal bereit.
    var vorschauExportMs: Int?

    init(kameras anzahl: Int = 2, saat: UInt64 = 1, leitung: LeitungsEinstellung = LeitungsEinstellung()) {
        precondition((1...3).contains(anzahl))
        einstellung = leitung
        kameraIds = Array(KopplungSim.moeglicheKameras.prefix(anzahl))
        var z = FesterZufall(saat)
        var u: [SimUhr] = []
        for _ in 0..<anzahl {
            // Versatz 100–700 s (gleichmäßige Uhr seit dem Einschalten), Auseinanderlaufen ±50 Millionstel.
            let versatz = 100_000 + z.zahl() * 600_000
            let drift = (z.zahl() - 0.5) * 100
            u.append(SimUhr(versatz: versatz, driftMillionstel: drift))
        }
        uhren = u
        zufall = z
        regie = RegieAblauf(eigeneId: KopplungSim.regieId, name: "iPhone 16 Pro", drehId: Kopplung.dreh,
                            kennungen: .folge(0x0D))
        kameras = Array(repeating: nil, count: anzahl)
        instanz = Array(repeating: 0, count: anzahl)
        module = Array(repeating: nil, count: anzahl)
        kameraProtokoll = Array(repeating: [], count: anzahl)
        kameraHinweise = Array(repeating: [], count: anzahl)
        kameraStarts = Array(repeating: 0, count: anzahl)
        // Die Kameras gehen nacheinander an (je 500 ms), so ist die Reihenfolge der Buchstaben ohne Verlust fest.
        kameraTakt = (0..<anzahl).map { 1 + 500 * Double($0) }
        for i in 0..<anzahl { appNeu(i, naechsteClipNummer: 1) }
    }

    // MARK: Uhren

    /// Die Uhr der Regie bei wahrer Zeit 0 (Gerät läuft schon lange: groß); ändert nur die Zahlen, nie die Abläufe.
    var regieUhrNull = 0
    /// Vom Ende des Countdowns bis zum ersten Bild der eigenen Kamera der Regie.
    var regieStartMs: Double = KopplungSim.startVerzoegerungMs
    func regieUhr(_ t: Double) -> Int { regieUhrNull + Int(t.rounded(.down)) }
    func kameraUhr(_ i: Int, _ t: Double) -> Int { Int(uhren[i].geraet(t).rounded(.down)) }
    func index(_ id: Kennung) -> Int? { kameraIds.firstIndex(of: id) }

    // MARK: Steuerung von außen

    func planen(_ zeit: Double, _ termin: Termin) {
        let e = Eintrag(zeit: zeit, folge: folge, termin: termin)
        folge += 1
        // Gleiche Zeit: in der Reihenfolge des Planens.
        let stelle = termine.lastIndex(where: { $0.zeit <= zeit }).map { $0 + 1 } ?? 0
        termine.insert(e, at: stelle)
    }

    func bedienen(_ zeitMs: Int, _ b: RegieBedienung) { planen(Double(zeitMs), .bedienung(b)) }
    func kamera(_ zeitMs: Int, _ id: Kennung, _ e: KameraEingabe) {
        guard let i = index(id) else { return }
        planen(Double(zeitMs), .kameraEingabe(i, e))
    }

    /// Der übliche Dreh: „Bereit“ bei 5 s, „Drehen starten“ bei 10 s (Countdown 3 s → Dreh-Zeit 0 = Regie-Uhr 13 000),
    /// Pause und Weiterdrehen (0 = weglassen), „ende“.
    func ueblicherDreh(pauseMs: Int = 0, weiterMs: Int = 0, endeMs: Int = 100_000) {
        bedienen(5000, .bereitOeffnen(KopplungSim.vorbereiten))
        bedienen(10_000, .drehenStarten(countdownMs: 3000))
        if pauseMs > 0 { bedienen(pauseMs, .pause) }
        if weiterMs > 0 { bedienen(weiterMs, .fortsetzen) }
        bedienen(endeMs, .ende)
    }

    /// Läuft bis zur wahren Zeit `bisMs` (mehrmals aufrufbar).
    func laufen(bisMs: Int) {
        let bis = Double(bisMs)
        while true {
            var takt = regieTakt
            var wer = -1
            for i in kameraTakt.indices where kameraTakt[i] < takt {
                takt = kameraTakt[i]
                wer = i
            }
            if let kopf = termine.first, kopf.zeit <= takt {
                guard kopf.zeit <= bis else { break }
                termine.removeFirst()
                jetzt = kopf.zeit
                ausfuehren(kopf.termin)
            } else {
                guard takt <= bis else { break }
                jetzt = takt
                if wer < 0 {
                    regieTakt += KopplungSim.taktMs
                    regieEingabe(.zeit)
                } else {
                    kameraTakt[wer] += KopplungSim.taktMs
                    kameraEingabe(wer, .zeit)
                }
            }
        }
        jetzt = max(jetzt, bis)
    }

    // MARK: Termine

    func ausfuehren(_ termin: Termin) {
        switch termin {
        case .nachricht(let von, let an, let n):
            if abgerissen(von, an, jetzt) {
                verloren += 1
                return
            }
            if an == KopplungSim.regieId {
                regieEingabe(.nachricht(n))
            } else if let i = index(an) {
                kameraEingabe(i, .nachricht(n))
            }
        case .bedienung(let b):
            regieEingabe(.bedienung(b))
        case .kameraEingabe(let i, let e):
            kameraEingabe(i, e)
        case .modulGestartet(let i, let inst, let clipId):
            guard inst == instanz[i], kameras[i] != nil else { return }
            let erstes = kameraUhr(i, jetzt)
            module[i] = Modul(clipId: clipId, erstesBildMs: erstes, stueck: 0)
            starts.append(SimStart(geraet: kameraIds[i], clipId: clipId, wahrMs: jetzt))
            let uhrzeit = Zeitpunkt(millisekunden: 1_796_835_600_000 + Int(jetzt.rounded(.down)))
            kameraEingabe(i, .eigeneKamera(.gestartet(erstesBildMs: erstes, uhrzeit: uhrzeit)))
            planen(jetzt + Double(KopplungTakt.vorschauStueckMs), .vorschauTakt(i, instanz: inst, clipId: clipId))
        case .vorschauExport(let i, let inst, let clipId, let anzahl):
            guard inst == instanz[i], kameras[i] != nil else { return }
            for s in 1...anzahl {
                kameraEingabe(i, .eigeneKamera(.vorschauFertig(VorschauStueck(clipId: clipId, stueck: s))))
            }
        case .vorschauTakt(let i, let inst, let clipId):
            guard vorschauExportMs == nil else { return }
            guard inst == instanz[i], var m = module[i], m.clipId == clipId else { return }
            m.stueck += 1
            module[i] = m
            kameraEingabe(i, .eigeneKamera(.vorschauFertig(VorschauStueck(clipId: clipId, stueck: m.stueck))))
            planen(jetzt + Double(KopplungTakt.vorschauStueckMs), .vorschauTakt(i, instanz: inst, clipId: clipId))
        case .modulGestoppt(let i, let inst):
            guard inst == instanz[i], var m = module[i] else { return }
            module[i] = nil
            let dauer = kameraUhr(i, jetzt) - m.erstesBildMs
            let soll = KopplungTakt.erwarteteStuecke(dauerMs: dauer)
            if let export = vorschauExportMs {
                planen(jetzt + Double(export), .vorschauExport(i, instanz: inst, clipId: m.clipId, anzahl: soll))
                m.stueck = soll
            }
            while m.stueck < soll {
                m.stueck += 1
                kameraEingabe(i, .eigeneKamera(.vorschauFertig(VorschauStueck(clipId: m.clipId, stueck: m.stueck))))
            }
            kameraEingabe(i, .eigeneKamera(.gestoppt(dauerMs: dauer)))
        case .regieGestartet:
            regieModulLaeuft = true
            starts.append(SimStart(geraet: KopplungSim.regieId, clipId: nil, wahrMs: jetzt))
            let nummer = regieClips.count + 1
            let clip = Clip(id: Kopplung.k(800 + nummer), drehId: Kopplung.dreh, geraetId: KopplungSim.regieId,
                            dateiname: "D13_L01_D_00\(nummer).mov",
                            start: Zeitpunkt(millisekunden: 1_796_835_600_000 + Int(jetzt.rounded(.down))), dauerMs: 1000)
            regieClips.append(clip)
            regieEingabe(.eigeneKamera(.gestartet(clipId: clip.id, erstesBildMs: regieUhr(jetzt))))
        case .regieGestoppt:
            guard regieModulLaeuft else { return }
            regieModulLaeuft = false
            regieEingabe(.eigeneKamera(.gestoppt))
        case .appBeenden(let i):
            kameras[i] = nil
            module[i] = nil
            instanz[i] += 1
        case .appStarten(let i, let nummer):
            appNeu(i, naechsteClipNummer: nummer)
            kameraTakt[i] = jetzt + 1
        }
    }

    func appNeu(_ i: Int, naechsteClipNummer: Int) {
        let hallo = Hallo(name: KopplungSim.namen[i], geraetArt: .iphone, appVersion: "0.2 (31)")
        let praefix = UInt32([0xB0, 0xC0, 0xE0][i] + instanz[i])
        kameras[i] = KameraAblauf(eigeneId: kameraIds[i], regieId: KopplungSim.regieId, hallo: hallo,
                                  kennungen: .folge(praefix), naechsteClipNummer: naechsteClipNummer,
                                  werte: Kopplung.gut())
    }

    // MARK: Leitung

    func abgerissen(_ von: Kennung, _ an: Kennung, _ t: Double) -> Bool {
        einstellung.abrisse.contains { a in
            let betrifft = a.geraet.map { $0 == von || $0 == an } ?? true
            return betrifft && t >= Double(a.vonMs) && t < Double(a.bisMs)
        }
    }

    func senden(von: Kennung, an: Kennung, _ n: Nachricht) {
        gesendet += 1
        if vorschauVerwerfen > 0, case .vorschauStueck(let s) = n.inhalt, s.stueck >= 2 {
            vorschauVerwerfen -= 1
            verloren += 1
            return
        }
        let kopien = zufall.zahl() < einstellung.doppelt ? 2 : 1
        for _ in 0..<kopien {
            // Immer vier Zahlen je Kopie, damit die Folge nicht von den Einstellungen abhängt.
            let verlustZahl = zufall.zahl()
            let laufZahl = zufall.zahl()
            let tauschZahl = zufall.zahl()
            let tauschMenge = zufall.zahl()
            if abgerissen(von, an, jetzt) || verlustZahl < einstellung.verlust {
                verloren += 1
                continue
            }
            var dauer = (von == KopplungSim.regieId ? einstellung.hinMs : einstellung.zurueckMs)
                + laufZahl * einstellung.schwankungMs
            if tauschZahl < einstellung.vertauscht { dauer += 50 + tauschMenge * 300 }
            planen(jetzt + dauer, .nachricht(von: von, an: an, n))
        }
    }

    // MARK: Geräte

    func regieEingabe(_ e: RegieEingabe) {
        let uhr = regieUhr(jetzt)
        let aufgaben = regie.verarbeiten(e, jetztMs: uhr)
        for a in aufgaben {
            switch a {
            case .senden(let an, let n):
                if case .befehl(.vorschauNachfordern) = n.inhalt {
                    nachforderungen += 1
                    if regie.kamera(an)?.ruhig != true { nachforderungNichtRuhig += 1 }
                }
                senden(von: KopplungSim.regieId, an: an, n)
            case .trennen(let k):
                getrennt.append(k)
            case .kameraStarten:
                planen(jetzt + regieStartMs, .regieGestartet)
            case .kameraStoppen:
                planen(jetzt + KopplungSim.stoppVerzoegerungMs, .regieGestoppt)
            case .protokoll:
                break
            case .clipSpeichern(let c):
                gespeicherteClips.append(c)
            case .vorschauSpeichern:
                vorschauGespeichert += 1
            case .piep:
                break
            case .bildZeigen:
                break
            case .hinweis(let h):
                regieHinweise.append(h)
            }
        }
    }

    func kameraEingabe(_ i: Int, _ e: KameraEingabe) {
        guard kameras[i] != nil else { return }
        let uhr = kameraUhr(i, jetzt)
        guard let aufgaben = kameras[i]?.verarbeiten(e, jetztMs: uhr) else { return }
        let id = kameraIds[i]
        var vorschau = false
        var anderes = false
        for a in aufgaben {
            switch a {
            case .senden(let an, let n):
                anderes = true
                senden(von: id, an: an, n)
            case .vorschauSenden(let an, let n):
                vorschau = true
                senden(von: id, an: an, n)
            case .kameraStarten(let clipId, _):
                kameraStarts[i] += 1
                planen(jetzt + KopplungSim.startVerzoegerungMs, .modulGestartet(i, instanz: instanz[i], clipId: clipId))
            case .kameraStoppen:
                planen(jetzt + KopplungSim.stoppVerzoegerungMs, .modulGestoppt(i, instanz: instanz[i]))
            case .protokoll(let ereignis):
                kameraProtokoll[i].append(ereignis)
            case .liveBild(let auftrag):
                liveBild.append((zeit: jetzt, kamera: i, an: auftrag.an))
            case .bildSenden:
                break
            case .trennen(let k):
                getrennt.append(k)
            case .hinweis(let h):
                kameraHinweise[i].append(h)
            }
        }
        if vorschau && anderes { vorschauNebenAnderem += 1 }
    }

    // MARK: Prüfen

    /// Regie-Uhr bei Dreh-Zeit 0.
    var nullMs: Int? { regie.regieNullMs }

    /// Wahre Dreh-Zeit eines Kamera-Starts.
    func wahreDrehZeit(_ s: SimStart) -> Double? {
        guard let null = nullMs else { return nil }
        return s.wahrMs - Double(null)
    }

    /// Kamera-Ereignisse im Protokoll der Regie.
    func beiDerRegie(_ i: Int) -> [Ereignis] { regie.protokoll.filter { $0.geraetId == kameraIds[i] } }

    func clips(_ i: Int) -> [Clip] { regie.clips.filter { $0.geraetId == kameraIds[i] } }

    /// Was am Ende eines Laufs immer gelten muss. Ergebnis: Liste der Verstöße (leer = gut).
    /// `ende`: alle nicht abgewiesenen Kameras sind beendet, nehmen nicht auf, haben nichts mehr im Ausgang,
    /// und jeder Aufnahme-Start hat seinen Clip bei der Regie.
    func grundpruefung(ende: Bool = true) -> [String] {
        var fehler: [String] = []
        let ids = regie.protokoll.map(\.id)
        if Set(ids).count != ids.count { fehler.append("Ereignis doppelt im Protokoll der Regie") }
        let clipIds = regie.empfangeneClips.map(\.id)
        if Set(clipIds).count != clipIds.count { fehler.append("Clip doppelt bei der Regie") }
        for c in regie.clips where c.startDrehMs == nil { fehler.append("\(c.dateiname) ohne start_dreh_ms") }
        for c in regieClips where regie.eigenerClip(c).startDrehMs == nil { fehler.append("\(c.dateiname) ohne start_dreh_ms") }
        for i in kameraIds.indices {
            let name = KopplungSim.namen[i]
            let eigene = Set(kameraProtokoll[i].map(\.id))
            let dort = Set(beiDerRegie(i).map(\.id))
            if eigene.count != kameraProtokoll[i].count { fehler.append("\(name): Ereignis doppelt erzeugt") }
            let fehlt = eigene.subtracting(dort).count
            let fremd = dort.subtracting(eigene).count
            if fehlt > 0 { fehler.append("\(name): \(fehlt) Ereignisse fehlen bei der Regie") }
            if fremd > 0 { fehler.append("\(name): \(fremd) Ereignisse bei der Regie, die es nicht gab") }
            guard ende, let k = kameras[i], !k.abgewiesen else { continue }
            if k.aufnahme != .aus { fehler.append("\(name): Aufnahme nicht aus (\(k.aufnahme))") }
            if !k.beendet { fehler.append("\(name): „ende“ nicht angekommen") }
            if !k.ausgang.isEmpty { fehler.append("\(name): \(k.ausgang.count) im Ausgang") }
            let startZahl = kameraProtokoll[i].filter { $0.art == .aufnahmeStart }.count
            let clipZahl = regie.empfangeneClips.filter { $0.geraetId == kameraIds[i] }.count
            if startZahl != clipZahl { fehler.append("\(name): \(startZahl) Starts, \(clipZahl) Clips") }
        }
        return fehler
    }
}
