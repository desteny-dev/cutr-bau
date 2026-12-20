import Foundation

// Ablauf der Regie (Stufe 1, S03): hält die Geräte-Liste und je Kamera da/weg, letzten Zustand, Uhr und offene Befehle.
// Reine Zustandsmaschine: `verarbeiten(eingabe, jetztMs:)` → neue Aufgaben (senden, Protokoll, Clip speichern …).
//
// Regeln:
// - Lebenszeichen ist jede Nachricht des Geräts; 5 s Stille → `geraet_weg`, Anzeige „C nicht erreichbar · nimmt weiter auf“.
//   Kommt es wieder: `geraet_da`, Uhr 8-mal messen, offene Befehle in ihrer letzten Fassung von vorn senden.
// - Befehle je Gerät in Fächern: vorbereiten · Dreh-Befehl (start/pause/fortsetzen/ende, der neuere ersetzt den älteren)
//   · ton_marke · live. Jedes Fach geht bis zur Quittung wieder (Wiederholung); Dreh-Befehle erst nach der Quittung zu vorbereiten.
// - Uhr: vor dem Start jede Sekunde, im Dreh alle 10 s; nach Finden/Wiederfinden 8 Fragen im Abstand von 200 ms.
//   Je 8 gültige Messungen ein `uhr_gemessen`, dazu eins, wenn die Kamera `ende` quittiert. Danach keine Fragen mehr.
// - Ereignisse und Clips der Kameras kommen genau einmal ins Protokoll (Kennung); jede Lieferung wird quittiert.
// - Live: höchstens ein Gerät hat live_an. Beim Wechsel erst live_aus an das alte, dann live_an an das neue.
// - Live-Bild (Auftrag VK9): `standbild` einer Kamera → Aufgabe `bildZeigen`; je Kamera zählt nur die höchste Nummer
//   (ein älteres Bild, das später ankommt, fällt weg). Alter = Regie-Uhr jetzt minus Aufnahme-Zeit des Bilds (über die
//   gemessene Uhr). `bildStand(_:)` sagt je Kamera: live · verzögert · steht · kein Bild (mit Satz), `LiveBildRegeln.stand`.
//   Die erste gekoppelte Kamera ist gewählt, wenn `ersteKameraLive` an ist (ohne Ereignis; nur ein Wechsel per `liveWaehlen`
//   ist eine Wahl des Nutzers). Bilder haben auf die Befehle, Quittungen und die Uhr keinen Einfluss.
// - Vorschau: je Clip die erhaltenen Stücke; fehlende werden nachgefordert, wenn kein Befehl offen ist.
// - Die eigenen Ereignisse der Regie (Aufnahme, Ton-Marke) schreibt der Dreh-Ablauf (S05), nicht dieser Ablauf.
// - Dreh-Zeit (`zeit_ms`) zählt ab `regieNullMs` auf der Uhr der Regie: Ende des Countdowns, dort startet die Regie
//   ihre Aufnahme und der Dreh-Ablauf zählt ab 0 (FP2 M9). Vorher ist die Dreh-Zeit 0.
//   Ereignisse der Kameras tragen ihre eigene Uhr in `geraet_zeit_ms`; `drehZeit(_:)` rechnet sie um.
// - Neustart der Regie-App (FK3B H2): `init(wiederherstellen:…)` stellt Geräte, Buchstaben, Nullpunkt und schon empfangene
//   Ereignisse aus dem Protokoll her. Der Nullpunkt steht (ab dem Start) in jedem Kopplungs-Ereignis der Regie (`regie_null_ms`).
//   Die Kameras bemerken die neue Regie (kleinere nr bei späterer Zeit), melden sich mit `hallo` neu und bekommen
//   `vorbereiten` und den Dreh-Befehl noch einmal; ihre Ereignisse kommen genau einmal ins Protokoll (Kennung).
// - Buchstaben (FK3B M11): ein Gerät behält seinen Buchstaben und Platz über Drehs (`gedaechtnis`); in „Bereit“ lassen sie
//   sich tauschen (`buchstabeSetzen`, `platzSetzen`). Neues `hallo` desselben Geräts ändert den Buchstaben nie.
// - Fehler-Quittung einer Kamera (FK3B G1): `nicht_vorbereitet` → vorbereiten und Dreh-Befehl noch einmal; jeder andere Fehler
//   → kein Wiederholen, Hinweis „B nimmt nicht auf: kein Name“.

public enum RegieBedienung: Hashable, Sendable {
    /// „Bereit“ öffnet: alle Kameras bekommen `vorbereiten`.
    case bereitOeffnen(DrehVorbereiten)
    /// Kameras starten sofort, die Regie nach dem Countdown.
    case drehenStarten(countdownMs: Int)
    case pause
    case fortsetzen
    case ende
    case tonMarke
    /// nil = kein Live-Bild.
    case liveWaehlen(Kennung?)
    /// „Bereit“: dem Gerät einen anderen Buchstaben geben; hat ihn ein anderes Gerät, tauschen beide. Nur vor dem Start.
    case buchstabeSetzen(Kennung, KameraBuchstabe)
    /// „Bereit“: dem Gerät ein anderes Platz-Wort geben. Nur vor dem Start.
    case platzSetzen(Kennung, String)
}

/// Meldung der eigenen Kamera der Regie.
public enum RegieKameraMeldung: Hashable, Sendable {
    /// Der Clip läuft: `erstesBildMs` = Zeit seines ersten Bildes auf der Uhr der Regie (wie `jetztMs`).
    case gestartet(clipId: Kennung, erstesBildMs: Int)
    case gestoppt
}

public enum RegieEingabe: Hashable, Sendable {
    case nachricht(Nachricht)
    case leitungsFehler(von: Kennung, NachrichtFehler)
    case bedienung(RegieBedienung)
    case zeit
    case eigeneKamera(RegieKameraMeldung)
}

public enum RegieAufgabe: Hashable, Sendable {
    case senden(an: Kennung, Nachricht)
    case trennen(Kennung)
    case kameraStarten
    case kameraStoppen
    case protokoll(Ereignis)
    case clipSpeichern(Clip)
    case vorschauSpeichern(geraet: Kennung, VorschauStueck, Data)
    /// Das Bild dieser Kamera zeigen (JPEG-Bytes); die App ersetzt das vorige Bild.
    case bildZeigen(geraet: Kennung, daten: Data, breite: Int, hoehe: Int)
    case piep
    case hinweis(String)
}

/// Vorschau eines Clips bei der Regie: erwartete und erhaltene Stücke.
public struct VorschauStand: Hashable, Sendable {
    public let clipId: Kennung
    public var erwartet: Int?
    public var erhalten: Set<Int> = []
    /// Auftrag E08: Die Kamera sagte, dass es diese Vorschau nicht (mehr) gibt: nicht weiter nachfordern.
    public var aufgegeben = false

    public init(clipId: Kennung, erwartet: Int? = nil, erhalten: Set<Int> = [], aufgegeben: Bool = false) {
        self.clipId = clipId
        self.erwartet = erwartet
        self.erhalten = erhalten
        self.aufgegeben = aufgegeben
    }

    /// Fehlende Stücke: bis zur erwarteten Zahl, oder (Clip noch unbekannt) die Lücken unter dem höchsten erhaltenen.
    var fehlende: [Int] {
        guard !aufgegeben else { return [] }
        let bis = erwartet ?? ((erhalten.max() ?? 1) - 1)
        guard bis >= 1 else { return [] }
        return (1...bis).filter { !erhalten.contains($0) }
    }
}

/// Eine Kamera aus Sicht der Regie.
struct RegieGeraet: Sendable {
    let id: Kennung
    var buchstabe: KameraBuchstabe
    /// Nummer und Zeit des letzten `hallo`: dasselbe `hallo` (beides gleich) ist eine Wiederholung, jedes andere ein Neustart.
    var halloZeitMs: Int
    var halloNr: Int
    var da = true
    var zuletztMs: Int
    var zustand: GeraetZustand?
    var zustandMs: Int?
    var verlauf = UhrVerlauf()
    var gueltigeMessungen = 0
    /// Offene Uhr-Fragen: nr → gesendet (Regie-Uhr).
    var uhrOffen: [Int: Int] = [:]
    var naechsteUhrMs: Int
    var schnellRest = KopplungTakt.uhrSchnellAnzahl
    var vorbereitet = false
    var vorbereitenFach: Befehlsfach?
    var zustandFach: Befehlsfach?
    var tonMarkeFach: Befehlsfach?
    var liveFach: Befehlsfach?
    var liveGilt = false
    /// Regie-Uhr, seit `live_an` an dieses Gerät ging (nil = nicht gewählt).
    var liveSeitMs: Int?
    /// Das letzte gezeigte Bild: Nummer, Regie-Uhr beim Ankommen, Alter beim Ankommen.
    var bildNr: Int?
    var bildMs: Int?
    var bildAlterMs: Int?
    var wiederholt = 0
    var letzterFehler: String?
    /// Das Gerät war bei einer Änderung von Buchstabe oder Platz nicht da: `willkommen` geht, sobald es wieder da ist.
    var willkommenOffen = false
    var endeQuittiert = false
    var vorschau: [VorschauStand] = []
    /// Nummer eines offenen `vorschau_nachfordern` → Clip (aus der Quittung weiß die Regie, für welchen Clip sie galt).
    var nachfordernOffen: [Int: Kennung] = [:]
    var letztesStueckMs: Int?
    var letzteNachforderungMs: Int?

    init(id: Kennung, buchstabe: KameraBuchstabe, halloZeitMs: Int, halloNr: Int, jetztMs: Int) {
        self.id = id
        self.buchstabe = buchstabe
        self.halloZeitMs = halloZeitMs
        self.halloNr = halloNr
        self.zuletztMs = jetztMs
        self.naechsteUhrMs = jetztMs
    }

    var ruhig: Bool { vorbereitenFach == nil && zustandFach == nil && tonMarkeFach == nil && liveFach == nil }
}

public struct RegieAblauf: Sendable {
    public let eigeneId: Kennung
    public let drehId: Kennung
    /// Geräte-Liste nach S01 (die Regie zuerst, dann die Kameras in der Reihenfolge ihres ersten `hallo`).
    public private(set) var liste: [Geraet]
    /// Alle Ereignisse, die dieser Ablauf ins Protokoll gegeben hat (eigene Kopplungs-Ereignisse und die der Kameras).
    public private(set) var protokoll: [Ereignis] = []
    /// Clips der Kameras, wie empfangen.
    public private(set) var empfangeneClips: [Clip] = []
    /// Erstes Bild je Clip auf der Uhr seines Geräts (Kameras: aus dem `aufnahme_start`; Regie: aus der Meldung der eigenen Kamera).
    public private(set) var erstesBild: [Kennung: Int] = [:]
    /// Regie-Uhr bei Dreh-Zeit 0: Ende des Countdowns (gesetzt bei „Drehen starten“, wie im Dreh-Ablauf). nil = noch nicht gestartet.
    public private(set) var regieNullMs: Int?
    /// Die eigene Kamera nimmt auf (nach ihrer Meldung).
    public private(set) var eigeneNimmtAuf = false
    public private(set) var jetztMs = 0

    var kennungen: KennungQuelle
    var absender: Absender
    /// Geräte früherer Drehs mit Buchstabe und Platz (gibt die App beim Start mit, speichert `gemerkteGeraete`).
    var gedaechtnis: [Geraet] = []
    var kameras: [RegieGeraet] = []
    var vorbereiten: DrehVorbereiten?
    var zustandBefehl: Befehl?
    var gestartet = false
    var countdownEndeMs: Int?
    var eigeneLaeuft = false
    var liveWunsch: Kennung?
    /// Die erste gekoppelte Kamera gilt als gewählt (ohne Ereignis), solange keine gewählt ist. Die Steuerung schaltet es ein.
    public var ersteKameraLive = false
    /// Zähler des Live-Bilds der gewählten Kamera (gezeigte Bilder mit Alter und Bytes).
    public private(set) var liveZaehler = LiveBildZaehler()
    var ereignisIds: Set<Kennung> = []
    var clipIds: Set<Kennung> = []
    var aufgaben: [RegieAufgabe] = []

    public init(eigeneId: Kennung, name: String, drehId: Kennung, kennungen: KennungQuelle = .zufall,
                gedaechtnis: [Geraet] = []) {
        self.eigeneId = eigeneId
        self.drehId = drehId
        self.kennungen = kennungen
        self.gedaechtnis = gedaechtnis
        self.absender = Absender(von: eigeneId)
        self.liste = (try? GeraeteListe.hinzufuegen([], id: eigeneId, name: name, rolle: .regie, gedaechtnis: gedaechtnis))
            ?? [Geraet(id: eigeneId, name: name, rolle: .regie, buchstabe: .d, platz: GeraeteListe.vorgabePlatz(.d))]
    }

    /// Die Regie-App wurde mitten im Dreh neu gestartet (FK3B H2): Geräte, Buchstaben, Nullpunkt und die schon empfangenen
    /// Ereignisse kommen aus dem Protokoll des Drehs; die App gibt dazu `vorbereiten` und den Dreh-Befehl mit
    /// (`befehl(fuer:)` aus dem Stand des Dreh-Ablaufs), dazu die gespeicherten Clips und ihr Gedächtnis.
    /// `regieNullMs` ist ein Ersatz, falls im Protokoll noch kein Kopplungs-Ereignis mit dem Nullpunkt steht (die App merkt
    /// sich `regieNullMs` beim Start). `jetztMs` ist die Regie-Uhr jetzt, auf derselben Uhr wie vor dem Neustart.
    /// Die Kameras gelten als da; sobald sie sich mit `hallo` neu melden, bekommen sie `vorbereiten` und den Dreh-Befehl noch einmal.
    /// `erstesBild`: erste Bilder der Clips der eigenen Kamera (Regie-Uhr), wie die App sie sich bei `eigeneKamera(.gestartet)` gemerkt
    /// hat; sie stehen nicht im Protokoll. Die ersten Bilder der anderen Kameras kommen aus dem Protokoll und gehen vor.
    public init(wiederherstellen protokoll: [Ereignis], eigeneId: Kennung, name: String, drehId: Kennung,
                vorbereiten: DrehVorbereiten?, zustandBefehl: Befehl?, empfangeneClips: [Clip] = [],
                gedaechtnis: [Geraet] = [], regieNullMs: Int? = nil, erstesBild: [Kennung: Int] = [:],
                kennungen: KennungQuelle = .zufall, jetztMs: Int) {
        self.init(eigeneId: eigeneId, name: name, drehId: drehId, kennungen: kennungen, gedaechtnis: gedaechtnis)
        self.jetztMs = jetztMs
        self.erstesBild = erstesBild
        self.vorbereiten = vorbereiten
        self.zustandBefehl = zustandBefehl
        let eigene = protokoll.filter { $0.drehId == drehId }
        self.protokoll = eigene
        self.ereignisIds = Set(eigene.map(\.id))
        self.empfangeneClips = empfangeneClips.filter { $0.drehId == drehId }
        self.clipIds = Set(self.empfangeneClips.map(\.id))
        var nullpunkt = regieNullMs
        var buchstabeJeGeraet: [Kennung: KameraBuchstabe] = [:]
        var reihenfolge: [Kennung] = []
        for e in eigene {
            if e.geraetId != eigeneId {
                if e.art == .aufnahmeStart, let clip = e.daten[DatenSchluessel.clipId]?.kennung,
                   let erstes = e.daten[DatenSchluessel.geraetZeitMs]?.ganzzahl {
                    self.erstesBild[clip] = erstes
                }
                continue
            }
            if let n = e.daten[DatenSchluessel.regieNullMs]?.ganzzahl { nullpunkt = n }
            guard e.art == .geraetDa, let id = e.betroffenesGeraet,
                  let wort = e.daten[DatenSchluessel.buchstabe]?.textWert, let b = KameraBuchstabe(rawValue: wort)
            else { continue }
            if buchstabeJeGeraet.updateValue(b, forKey: id) == nil { reihenfolge.append(id) }
        }
        self.regieNullMs = nullpunkt
        self.gestartet = nullpunkt != nil
        // Die Geräte-Liste: Regie zuerst, dann die Kameras in der Reihenfolge ihres ersten `geraet_da`, der letzte Buchstabe gilt.
        let regieEintrag = self.liste[0]
        var kandidat = [GeraeteListe.erinnern(id: eigeneId, name: regieEintrag.name, rolle: .regie,
                                              buchstabe: buchstabeJeGeraet[eigeneId] ?? regieEintrag.buchstabe,
                                              gedaechtnis: gedaechtnis)]
        for id in reihenfolge where id != eigeneId {
            guard let b = buchstabeJeGeraet[id] else { continue }
            let bekannt = gedaechtnis.first { $0.id == id }
            kandidat.append(GeraeteListe.erinnern(id: id, name: bekannt?.name ?? "Kamera", rolle: b == .a ? .fremd : .kamera,
                                                  buchstabe: b, gedaechtnis: gedaechtnis))
        }
        do {
            try GeraeteListe.pruefen(kandidat)
            self.liste = kandidat
        } catch {
            // Das Protokoll gibt keine gültige Liste her: die Kameras der Reihe nach nach den Regeln der Liste aufnehmen.
            var ersatz = self.liste
            for id in reihenfolge where id != eigeneId {
                let bekannt = gedaechtnis.first { $0.id == id }
                if let neu = try? GeraeteListe.hinzufuegen(ersatz, id: id, name: bekannt?.name ?? "Kamera", rolle: .kamera,
                                                           gedaechtnis: gedaechtnis) {
                    ersatz = neu
                }
            }
            self.liste = ersatz
        }
        // Halbe Sentinel: kein echtes `hallo` hat diese Nummer und Zeit, das nächste `hallo` gilt also als Neustart des Geräts.
        for g in self.liste where g.id != eigeneId && g.rolle != .fremd {
            self.kameras.append(RegieGeraet(id: g.id, buchstabe: g.buchstabe, halloZeitMs: Int.min, halloNr: Int.min,
                                            jetztMs: jetztMs))
        }
    }

    /// Auftrag E05 (Seite „Geräte“, außerhalb eines Drehs): Regie mit den gekoppelten Kameras, die sie aus dem Gedächtnis kennt.
    /// Diese stehen mit ihrem Buchstaben in der Liste, gelten aber als nicht erreichbar, bis eine Nachricht von ihnen kommt
    /// (nach einem Neustart der Regie-App findet die Kamera-Leitung die Regie von selbst wieder). Dann ist das Gerät wieder da
    /// (`geraet_da`); an den Uhr-Fragen erkennt die Kamera die neue Regie und sagt `hallo` neu (wie bei `init(wiederherstellen:…)`).
    /// Kennungen ohne Eintrag im Gedächtnis oder mit einer anderen Rolle als Kamera bleiben weg: Sie bekommen ihren Buchstaben,
    /// sobald sie `hallo` sagen.
    public init(eigeneId: Kennung, name: String, drehId: Kennung, kennungen: KennungQuelle = .zufall, gedaechtnis: [Geraet],
                bekannteKameras: [Kennung], jetztMs: Int) {
        self.init(eigeneId: eigeneId, name: name, drehId: drehId, kennungen: kennungen, gedaechtnis: gedaechtnis)
        bekannteDazu(bekannteKameras, jetztMs: jetztMs)
    }

    /// Auftrag E07: Kameras, die schon gekoppelt sind und die das Gedächtnis kennt, kommen mit ihrem Buchstaben in die Liste und
    /// gelten als nicht erreichbar, bis eine Nachricht von ihnen kommt (wie bei `init(…bekannteKameras:jetztMs:)`). So findet ein
    /// neuer Dreh die Kameras, die schon bei der Seite „Geräte“ verbunden waren: Ihre nächste Nachricht macht sie wieder da, an
    /// den Uhr-Fragen erkennen sie den neuen Ablauf und sagen `hallo` neu (dann bekommen sie `vorbereiten` und den Dreh-Befehl).
    /// Geräte, die schon in der Liste stehen, bleiben, wie sie sind.
    public mutating func bekannteDazu(_ bekannteKameras: [Kennung], jetztMs: Int) {
        self.jetztMs = jetztMs
        for id in bekannteKameras where id != eigeneId && index(id) == nil {
            guard let bekannt = gedaechtnis.first(where: { $0.id == id }), bekannt.rolle == .kamera,
                  let neueListe = try? GeraeteListe.hinzufuegen(liste, id: id, name: bekannt.name, rolle: .kamera,
                                                                gedaechtnis: gedaechtnis),
                  let eintrag = neueListe.last
            else { continue }
            liste = neueListe
            // Halbe Sentinel wie beim Herstellen: Das nächste `hallo` gilt als Neustart des Geräts (Buchstabe bleibt).
            var g = RegieGeraet(id: id, buchstabe: eintrag.buchstabe, halloZeitMs: Int.min, halloNr: Int.min, jetztMs: jetztMs)
            g.da = false
            g.schnellRest = 0
            kameras.append(g)
        }
    }

    /// Der Dreh-Befehl, der zum Stand des Dreh-Ablaufs passt (für `init(wiederherstellen:…)`): nil vor dem Start.
    public static func befehl(fuer zustand: DrehZustand) -> Befehl? {
        switch zustand {
        case .bereit: return nil
        case .laeuft: return .fortsetzen
        case .pause: return .pause
        case .fertig: return .ende
        }
    }

    /// Das Gedächtnis für den nächsten Dreh: die Geräte dieses Drehs mit Buchstabe und Platz, dazu die früher bekannten.
    public var gemerkteGeraete: [Geraet] { GeraeteListe.merken(gedaechtnis, nach: liste) }

    // MARK: Eingang

    public mutating func verarbeiten(_ eingabe: RegieEingabe, jetztMs: Int) -> [RegieAufgabe] {
        aufgaben = []
        self.jetztMs = jetztMs
        switch eingabe {
        case .nachricht(let n):
            empfangen(n)
        case .leitungsFehler(let von, let fehler):
            if case .versionPasstNicht(let v) = fehler {
                aufgaben.append(.trennen(von))
                aufgaben.append(.hinweis("Version passt nicht (\(v)) · App auf beiden Geräten aktualisieren"))
            }
        case .bedienung(let b):
            bedienen(b)
        case .zeit:
            break
        case .eigeneKamera(let m):
            switch m {
            case .gestartet(let clipId, let erstesBildMs):
                eigeneNimmtAuf = true
                erstesBild[clipId] = erstesBildMs
            case .gestoppt: eigeneNimmtAuf = false
            }
        }
        faelliges()
        let ergebnis = aufgaben
        aufgaben = []
        return ergebnis
    }

    // MARK: Lesen

    /// Dreh-Zeit zur Regie-Uhr (vor dem Start des Drehs 0, `zeit_ms` ist nie negativ).
    public func drehMs(regieMs: Int) -> Int {
        guard let nullpunkt = regieNullMs else { return 0 }
        return max(0, regieMs - nullpunkt)
    }

    public var drehJetztMs: Int { drehMs(regieMs: jetztMs) }

    /// Die Kameras in der Reihenfolge ihres ersten `hallo`.
    public var kameraIds: [Kennung] { kameras.map(\.id) }

    public func istDa(_ id: Kennung) -> Bool? { kamera(id)?.da }
    public func buchstabe(_ id: Kennung) -> KameraBuchstabe? { kamera(id)?.buchstabe }
    public func zustand(_ id: Kennung) -> GeraetZustand? { kamera(id)?.zustand }
    public func letzterFehler(_ id: Kennung) -> String? { kamera(id)?.letzterFehler }
    public func befehleWiederholt(_ id: Kennung) -> Int? { kamera(id)?.wiederholt }
    public func uhrVerlauf(_ id: Kennung) -> UhrVerlauf? { kamera(id)?.verlauf }
    public func uhrStand(_ id: Kennung) -> UhrStand? { kamera(id)?.verlauf.stand(regieJetztMs: jetztMs) }

    /// Geräte-Liste mit dem Uhr-Stand von jetzt (für „Bereit“).
    public var geraete: [Geraet] {
        liste.map { (g: Geraet) -> Geraet in
            guard g.id != eigeneId, let s = uhrStand(g.id) else { return g }
            return g.mitUhr(s)
        }
    }

    /// Letzter Zustand je Kamera mit Alter (für „Bereit“).
    public var zustaende: [Kennung: ZustandMitAlter] {
        var ergebnis: [Kennung: ZustandMitAlter] = [:]
        for k in kameras {
            if let z = k.zustand, let um = k.zustandMs { ergebnis[k.id] = ZustandMitAlter(zustand: z, alterMs: jetztMs - um) }
        }
        return ergebnis
    }

    /// Die gewählte Kamera (die Live-Bild liefern soll); nil = keine.
    public var gewaehlteKamera: Kennung? { liveWunsch }

    /// Bild-Zustand einer Kamera: live · verzögert · steht · kein Bild, dazu der Satz, die Stufe und „ist gewählt“.
    public func bildStand(_ id: Kennung) -> LiveBildStand? {
        guard let k = kamera(id) else { return nil }
        let lage = LiveBildLage(buchstabe: k.buchstabe, gewaehlt: liveWunsch == k.id, da: k.da, zustand: k.zustand,
                                letztesBildMs: k.bildMs, alterMs: k.bildAlterMs, nummer: k.bildNr, liveSeitMs: k.liveSeitMs)
        return LiveBildRegeln.stand(lage, jetztMs: jetztMs)
    }

    /// Zeile für ein nicht erreichbares Gerät, sonst nil: „C nicht erreichbar · nimmt weiter auf“.
    public func anzeige(_ id: Kennung) -> String? {
        guard let k = kamera(id), !k.da else { return nil }
        return Self.wegText(k.buchstabe, nimmtAuf: k.zustand?.nimmtAuf == true)
    }

    /// Der Satz zu einer Kamera, die nicht erreichbar ist: „B nicht erreichbar“, nahm sie zuletzt auf, mit „· nimmt weiter auf“.
    public static func wegText(_ buchstabe: KameraBuchstabe, nimmtAuf: Bool) -> String {
        let text = buchstabe.rawValue + " nicht erreichbar"
        return nimmtAuf ? text + " · nimmt weiter auf" : text
    }

    /// „Vorschau von B: 14 von 20 Stücken“ oder „Vorschau von B vollständig“; nil, solange kein Clip da ist.
    public func vorschauText(_ id: Kennung) -> String? {
        guard let k = kamera(id) else { return nil }
        var erwartet = 0
        var erhalten = 0
        for v in k.vorschau {
            guard let e = v.erwartet else { continue }
            erwartet += e
            erhalten += v.erhalten.filter { $0 <= e }.count
        }
        if k.vorschau.contains(where: { $0.aufgegeben }) { return "Vorschau von \(k.buchstabe.rawValue) nicht möglich" }
        guard erwartet > 0 else { return nil }
        if erhalten == erwartet { return "Vorschau von \(k.buchstabe.rawValue) vollständig" }
        return "Vorschau von \(k.buchstabe.rawValue): \(erhalten) von \(erwartet) Stücken"
    }

    /// Auftrag E08: Der Stand der Vorschauen je Kamera (für die Seite „Geräte“, die den Ablauf nach einem Dreh neu aufstellt).
    public var vorschauStaende: [Kennung: [VorschauStand]] {
        var s: [Kennung: [VorschauStand]] = [:]
        for k in kameras where !k.vorschau.isEmpty { s[k.id] = k.vorschau }
        return s
    }

    /// Auftrag E08: Übernimmt den Stand der Vorschauen (Kameras, die dieser Ablauf nicht kennt, werden übergangen). Ein Stück,
    /// das hier schon als erhalten gilt, bleibt erhalten; Clips, die der Ablauf neu bekommt, setzen nur ihre erwartete Zahl.
    public mutating func vorschauUebernehmen(_ staende: [Kennung: [VorschauStand]]) {
        for (id, liste) in staende {
            guard let i = index(id) else { continue }
            var g = kameras[i]
            for neu in liste {
                vorschauStand(&g, neu.clipId) {
                    $0.erwartet = $0.erwartet ?? neu.erwartet
                    $0.erhalten.formUnion(neu.erhalten)
                    $0.aufgegeben = $0.aufgegeben || neu.aufgegeben
                }
            }
            kameras[i] = g
        }
    }

    /// Uhren aller Geräte für die Umrechnung in Dreh-Zeit.
    public var uhren: DrehUhren {
        var verlaeufe: [Kennung: UhrVerlauf] = [:]
        for k in kameras { verlaeufe[k.id] = k.verlauf }
        // Vor dem Start gibt es keine Clips; der Nullpunkt ist dann nur ein Platzhalter.
        return DrehUhren(regieNullMs: regieNullMs ?? jetztMs, regieId: eigeneId, verlaeufe: verlaeufe)
    }

    /// Auftrag E07: Der Dreh ist zu Ende, und keine Kamera nimmt mehr auf: Jede hat `ende` quittiert. Eine Kamera, die sich in
    /// diesem Dreh nie gemeldet hat (aus dem Gedächtnis, nicht erreichbar, nie ein `hallo`), hat nichts begonnen und zählt als
    /// beendet. Nach einem Neustart der Regie gelten die Kameras als da: Sie zählen erst, wenn sie `ende` quittiert haben.
    public var alleBeendet: Bool {
        guard zustandBefehl == .ende else { return false }
        return kameras.allSatisfy { k in k.endeQuittiert || (!k.da && k.halloNr == Int.min) }
    }

    /// Clips der Kameras mit `start_dreh_ms` nach dem jetzigen Uhr-Stand.
    public var clips: [Clip] {
        let u = uhren
        return empfangeneClips.map { eintragen($0, u) }
    }

    /// Dreh-Zeit eines Ereignisses: eigene direkt, die der Kameras über `geraet_zeit_ms` und die Uhr.
    public func drehZeit(_ e: Ereignis) -> ZeitMitGenauigkeit? {
        if e.geraetId == eigeneId { return ZeitMitGenauigkeit(ms: e.zeitMs, genauigkeitMs: 0) }
        guard let geraetMs = e.daten[DatenSchluessel.geraetZeitMs]?.ganzzahl else { return nil }
        return uhren.drehZeit(geraetId: e.geraetId, geraetMs: geraetMs)
    }

    /// Der Clip der eigenen Kamera (Regie) mit `start_dreh_ms` aus seinem ersten Bild (Regie-Uhr minus `regieNullMs`),
    /// `uhr_genauigkeit_ms` 0. Das erste Bild kommt mit `eigeneKamera(.gestartet)`; vorher bleibt der Clip unverändert.
    public func eigenerClip(_ c: Clip) -> Clip { eintragen(c, uhren) }

    /// Clip mit `start_dreh_ms`, wenn das erste Bild bekannt ist; sonst unverändert.
    func eintragen(_ c: Clip, _ u: DrehUhren) -> Clip {
        guard let erstes = erstesBild[c.id] else { return c }
        return u.clipEintragen(c, erstesBildMs: erstes)
    }

    // MARK: Bedienung

    mutating func bedienen(_ b: RegieBedienung) {
        switch b {
        case .bereitOeffnen(let v):
            vorbereiten = v
            for i in kameras.indices {
                let f = fach(.vorbereiten(v))
                kameras[i].vorbereitet = false
                kameras[i].vorbereitenFach = f
            }
        case .drehenStarten(let countdownMs):
            guard vorbereiten != nil else { return }
            guard !gestartet else { return }
            gestartet = true
            zustandSetzen(.start)
            countdownEndeMs = jetztMs + max(0, countdownMs)
            regieNullMs = jetztMs + max(0, countdownMs)
            for i in kameras.indices {
                kameras[i].naechsteUhrMs = min(kameras[i].naechsteUhrMs, jetztMs + KopplungTakt.uhrImDrehAlleMs)
            }
        case .pause:
            guard vorbereiten != nil else { return }
            zustandSetzen(.pause)
            eigeneStoppen()
        case .fortsetzen:
            guard vorbereiten != nil else { return }
            zustandSetzen(.fortsetzen)
            countdownEndeMs = nil
            if !eigeneLaeuft {
                eigeneLaeuft = true
                aufgaben.append(.kameraStarten)
            }
        case .ende:
            guard vorbereiten != nil else { return }
            zustandSetzen(.ende)
            eigeneStoppen()
        case .tonMarke:
            aufgaben.append(.piep)
            for i in kameras.indices where kameras[i].da && kameras[i].vorbereitet {
                let f = fach(.tonMarke)
                kameras[i].tonMarkeFach = f
            }
        case .liveWaehlen(let wunsch):
            guard wunsch != liveWunsch else { return }
            if let w = wunsch, kamera(w) == nil { return }
            liveWunsch = wunsch
            for i in kameras.indices where kameras[i].id != wunsch && kameras[i].liveGilt {
                let f = fach(.liveAus)
                kameras[i].liveFach = f
                kameras[i].liveGilt = false
                kameras[i].liveSeitMs = nil
            }
            if let w = wunsch {
                kopplungSchreiben(Ereignis.kameraGewaehlt(id: kennungen.neu(), drehId: drehId, regieId: eigeneId,
                                                          zeitMs: drehJetztMs, geraet: w))
            }
        case .buchstabeSetzen(let id, let buchstabe):
            geraeteAendern { try GeraeteListe.buchstabeSetzen($0, geraet: id, auf: buchstabe) }
        case .platzSetzen(let id, let platz):
            geraeteAendern { try GeraeteListe.platzSetzen($0, geraet: id, platz: platz) }
        }
    }

    /// Buchstabe oder Platz ändern (nur vor dem Start): jedes geänderte Gerät steht als `geraet_da` im Protokoll (der letzte
    /// Buchstabe gilt beim Wiederherstellen) und eine Kamera bekommt ein neues `willkommen`.
    mutating func geraeteAendern(_ aendern: ([Geraet]) throws -> [Geraet]) {
        guard !gestartet else { return }
        let neu: [Geraet]
        do {
            neu = try aendern(liste)
        } catch {
            aufgaben.append(.hinweis("Buchstabe oder Platz lässt sich so nicht ändern"))
            return
        }
        let alt = liste
        liste = neu
        for g in neu {
            guard alt.first(where: { $0.id == g.id }) != g else { continue }
            geraetDaSchreiben(g, wiederholt: nil)
            guard let i = index(g.id) else { continue }
            kameras[i].buchstabe = g.buchstabe
            if kameras[i].da {
                willkommen(kameras[i])
            } else {
                kameras[i].willkommenOffen = true
            }
        }
    }

    mutating func zustandSetzen(_ b: Befehl) {
        zustandBefehl = b
        for i in kameras.indices {
            let f = fach(b)
            kameras[i].zustandFach = f
            kameras[i].endeQuittiert = false
        }
    }

    mutating func eigeneStoppen() {
        countdownEndeMs = nil
        if eigeneLaeuft {
            eigeneLaeuft = false
            aufgaben.append(.kameraStoppen)
        }
    }

    // MARK: Empfangen

    mutating func empfangen(_ n: Nachricht) {
        guard n.von != eigeneId else { return }
        if case .hallo(let h) = n.inhalt {
            halloEmpfangen(n, h)
            return
        }
        guard let i = index(n.von) else { return }
        var g = kameras[i]
        g.zuletztMs = jetztMs
        if !g.da { wiederDa(&g) }
        switch n.inhalt {
        case .zustand(let z):
            g.zustand = z
            g.zustandMs = jetztMs
        case .uhrAntwort(let a):
            guard g.uhrOffen.removeValue(forKey: a.zuNr) == a.frageZeitMs else { break }
            let m = UhrMessung(t0: a.frageZeitMs, t1: a.empfangenMs, t2: n.zeitMs, t3: jetztMs)
            guard m.gueltig else { break }
            g.verlauf = g.verlauf.mit([m])
            g.gueltigeMessungen += 1
            if g.gueltigeMessungen % KopplungTakt.uhrSchnellAnzahl == 0 { uhrGemessen(g) }
        case .quittung(let q):
            quittung(q, &g)
        case .ereignis(let e):
            // Nur Ereignisse dieses Drehs und des Absenders selbst kommen ins Protokoll (FK3B G1); quittiert wird immer.
            if e.drehId == drehId, e.geraetId == n.von, !ereignisIds.contains(e.id) {
                if e.art == .aufnahmeStart, let clip = e.daten[DatenSchluessel.clipId]?.kennung,
                   let erstes = e.daten[DatenSchluessel.geraetZeitMs]?.ganzzahl {
                    erstesBild[clip] = erstes
                }
                schreiben(e)
            }
            senden(g.id, .quittung(Quittung(zuNr: n.nr)))
        case .clip(let c):
            if clipIds.insert(c.id).inserted {
                empfangeneClips.append(c)
                vorschauStand(&g, c.id) { $0.erwartet = KopplungTakt.erwarteteStuecke(dauerMs: c.dauerMs) }
                kameras[i] = g
                aufgaben.append(.clipSpeichern(eintragen(c, uhren)))
            }
            senden(g.id, .quittung(Quittung(zuNr: n.nr)))
        case .vorschauStueck(let s):
            var neu = false
            vorschauStand(&g, s.clipId) { neu = $0.erhalten.insert(s.stueck).inserted }
            if neu { aufgaben.append(.vorschauSpeichern(geraet: g.id, s, n.anhang)) }
            g.letztesStueckMs = jetztMs
            senden(g.id, .quittung(Quittung(zuNr: n.nr)))
        case .tschuess:
            weg(&g)
        case .standbild(let s):
            standbildEmpfangen(&g, n, s)
        case .hallo, .willkommen, .uhrFrage, .befehl:
            break
        }
        kameras[i] = g
    }

    /// Ein Standbild oder Live-Bild kam an. Ein Bild mit kleinerer oder gleicher Nummer als das letzte derselben Kamera fällt weg
    /// (es kam zu spät); ohne Nummer gilt es immer. Das Alter rechnet über die gemessene Uhr der Kamera; ohne Messung oder ohne
    /// `aufnahme_ms` gibt es kein Alter.
    mutating func standbildEmpfangen(_ g: inout RegieGeraet, _ n: Nachricht, _ s: Standbild) {
        guard !n.anhang.isEmpty else { return }
        if let nr = s.nummer {
            if let hoechste = g.bildNr, nr <= hoechste { return }
            g.bildNr = nr
        }
        var alter: Int?
        if let a = s.aufnahmeMs, let regieMs = g.verlauf.regieZeit(geraetMs: a) { alter = max(0, jetztMs - regieMs) }
        g.bildMs = jetztMs
        g.bildAlterMs = alter
        if liveWunsch == g.id { liveZaehler.gezeigtZaehlen(bytes: n.anhang.count, alterMs: alter, jetztMs: jetztMs) }
        aufgaben.append(.bildZeigen(geraet: g.id, daten: n.anhang, breite: s.breite, hoehe: s.hoehe))
    }

    /// Mit `ersteKameraLive`: die erste Kamera, die sich meldet, ist gewählt (still, ohne Ereignis).
    mutating func ersteKameraWaehlen(_ id: Kennung) {
        if ersteKameraLive, liveWunsch == nil { liveWunsch = id }
    }

    mutating func quittung(_ q: Quittung, _ g: inout RegieGeraet) {
        if let f = q.fehler { g.letzterFehler = f }
        if g.vorbereitenFach?.nachricht.nr == q.zuNr {
            g.vorbereitenFach = nil
            if let wort = q.fehler {
                // Die Kamera nimmt `vorbereiten` nicht an: nicht wiederholen, nicht als vorbereitet gelten lassen, melden.
                g.vorbereitet = false
                nimmtNichtAuf(g, wort)
            } else {
                g.vorbereitet = true
                g.zustandFach?.neuAnfangen(jetztMs: jetztMs)
            }
        }
        if let f = g.zustandFach, f.nachricht.nr == q.zuNr {
            g.zustandFach = nil
            if q.fehler == Fehlerwort.nichtVorbereitet, let v = vorbereiten {
                // Die Kamera kennt `vorbereiten` nicht (z. B. nach ihrem Neustart): vorbereiten, danach der Dreh-Befehl noch einmal.
                g.vorbereitet = false
                g.vorbereitenFach = fach(.vorbereiten(v))
                g.zustandFach = fach(f.befehl)
            } else {
                if let wort = q.fehler { nimmtNichtAuf(g, wort) }
                if f.befehl == .ende {
                    g.endeQuittiert = true
                    uhrGemessen(g)
                }
            }
        }
        if let clip = g.nachfordernOffen.removeValue(forKey: q.zuNr), q.fehler == Fehlerwort.vorschauFehlt {
            vorschauStand(&g, clip) { $0.aufgegeben = true }
        }
        if g.tonMarkeFach?.nachricht.nr == q.zuNr { g.tonMarkeFach = nil }
        if g.liveFach?.nachricht.nr == q.zuNr { g.liveFach = nil }
    }

    /// Die Kamera hat einen Befehl mit einem Fehlerwort quittiert: die Regie zeigt „B nimmt nicht auf: kein Name“.
    mutating func nimmtNichtAuf(_ g: RegieGeraet, _ wort: String) {
        aufgaben.append(.hinweis("\(g.buchstabe.rawValue) nimmt nicht auf: \(Fehlerwort.klartext(wort) ?? wort)"))
    }

    func vorschauStand(_ g: inout RegieGeraet, _ clipId: Kennung, _ aendern: (inout VorschauStand) -> Void) {
        if let j = g.vorschau.firstIndex(where: { $0.clipId == clipId }) {
            aendern(&g.vorschau[j])
        } else {
            var v = VorschauStand(clipId: clipId)
            aendern(&v)
            g.vorschau.append(v)
        }
    }

    mutating func halloEmpfangen(_ n: Nachricht, _ h: Hallo) {
        if let i = index(n.von) {
            var g = kameras[i]
            g.zuletztMs = jetztMs
            if n.nr == g.halloNr, n.zeitMs == g.halloZeitMs {
                // Dasselbe hallo noch einmal (willkommen ging verloren): nur antworten.
                if !g.da { wiederDa(&g) }
            } else {
                // Anderes hallo derselben Kennung (nr oder Zeit anders, auch eine kleinere Zeit): die App wurde neu gestartet,
                // oder die Regie ist es und kennt das Gerät aus ihrem Protokoll. Alles Offene von vorn, der Buchstabe bleibt.
                g.halloZeitMs = n.zeitMs
                g.halloNr = n.nr
                if let li = liste.firstIndex(where: { $0.id == n.von }) { liste[li].name = h.name }
                g.uhrOffen = [:]
                g.vorbereitet = false
                if let v = vorbereiten {
                    let f = fach(.vorbereiten(v))
                    g.vorbereitenFach = f
                } else {
                    g.vorbereitenFach = nil
                }
                if let b = zustandBefehl {
                    let f = fach(b)
                    g.zustandFach = f
                } else {
                    g.zustandFach = nil
                }
                g.tonMarkeFach = nil
                g.liveFach = nil
                g.liveGilt = false
                g.liveSeitMs = nil
                g.bildNr = nil
                g.schnellRest = KopplungTakt.uhrSchnellAnzahl
                g.naechsteUhrMs = jetztMs
                g.da = true
                geraetDa(g)
            }
            kameras[i] = g
            ersteKameraWaehlen(g.id)
            willkommen(g)
            return
        }
        // Neues Gerät: Buchstabe nach den Regeln der Geräte-Liste (S01).
        let neueListe: [Geraet]
        do {
            neueListe = try GeraeteListe.hinzufuegen(liste, id: n.von, name: h.name, rolle: .kamera, gedaechtnis: gedaechtnis)
        } catch {
            senden(n.von, .tschuess)
            aufgaben.append(.hinweis("\(h.name): kein Platz frei"))
            return
        }
        guard let eintrag = neueListe.last else { return }
        liste = neueListe
        var g = RegieGeraet(id: n.von, buchstabe: eintrag.buchstabe, halloZeitMs: n.zeitMs, halloNr: n.nr, jetztMs: jetztMs)
        if let v = vorbereiten {
            let f = fach(.vorbereiten(v))
            g.vorbereitenFach = f
        }
        if let b = zustandBefehl {
            let f = fach(b)
            g.zustandFach = f
        }
        kameras.append(g)
        ersteKameraWaehlen(g.id)
        geraetDa(g)
        willkommen(g)
    }

    mutating func willkommen(_ g: RegieGeraet) {
        let eintrag = liste.first(where: { $0.id == g.id })
        let platz = eintrag.map { GeraeteListe.platz($0) } ?? GeraeteListe.vorgabePlatz(g.buchstabe)
        senden(g.id, .willkommen(Willkommen(buchstabe: g.buchstabe, platz: platz, regieId: eigeneId)))
    }

    mutating func wiederDa(_ g: inout RegieGeraet) {
        g.da = true
        g.schnellRest = KopplungTakt.uhrSchnellAnzahl
        g.naechsteUhrMs = jetztMs
        g.vorbereitenFach?.neuAnfangen(jetztMs: jetztMs)
        g.zustandFach?.neuAnfangen(jetztMs: jetztMs)
        g.liveFach?.neuAnfangen(jetztMs: jetztMs)
        geraetDa(g)
        if g.willkommenOffen {
            g.willkommenOffen = false
            willkommen(g)
        }
    }

    mutating func geraetDa(_ g: RegieGeraet) {
        guard let eintrag = liste.first(where: { $0.id == g.id }) else { return }
        geraetDaSchreiben(eintrag, wiederholt: g.wiederholt)
    }

    mutating func geraetDaSchreiben(_ eintrag: Geraet, wiederholt: Int?) {
        var e = Ereignis.geraetDa(id: kennungen.neu(), drehId: drehId, regieId: eigeneId, zeitMs: drehJetztMs, geraet: eintrag)
        if let w = wiederholt { e.daten[DatenSchluessel.befehleWiederholt] = .ganzzahl(w) }
        kopplungSchreiben(e)
    }

    mutating func weg(_ g: inout RegieGeraet) {
        g.da = false
        g.uhrOffen = [:]
        g.schnellRest = 0
        // Eine Ton-Marke später nachzuholen wäre falsch: sie gilt nur im Augenblick.
        g.tonMarkeFach = nil
        var e = Ereignis.geraetWeg(id: kennungen.neu(), drehId: drehId, regieId: eigeneId, zeitMs: drehJetztMs, geraet: g.id)
        e.daten[DatenSchluessel.seitMs] = .ganzzahl(drehMs(regieMs: g.zuletztMs))
        e.daten[DatenSchluessel.befehleWiederholt] = .ganzzahl(g.wiederholt)
        kopplungSchreiben(e)
    }

    mutating func uhrGemessen(_ g: RegieGeraet) {
        guard let s = g.verlauf.stand(regieJetztMs: jetztMs) else { return }
        var e = Ereignis.uhrGemessen(id: kennungen.neu(), drehId: drehId, regieId: eigeneId, zeitMs: drehJetztMs,
                                     geraet: g.id, stand: s)
        e.daten[DatenSchluessel.befehleWiederholt] = .ganzzahl(g.wiederholt)
        kopplungSchreiben(e)
    }

    // MARK: Fällig

    mutating func faelliges() {
        let j = jetztMs
        if let ende = countdownEndeMs, j >= ende {
            countdownEndeMs = nil
            if !eigeneLaeuft {
                eigeneLaeuft = true
                aufgaben.append(.kameraStarten)
            }
        }
        // Live-Bild erst, wenn kein anderes erreichbares Gerät noch ein live_aus offen hat.
        if let w = liveWunsch, let wi = index(w), !kameras[wi].liveGilt, kameras[wi].da,
           !kameras.indices.contains(where: { $0 != wi && kameras[$0].da && kameras[$0].liveFach != nil }) {
            let f = fach(.liveAn)
            kameras[wi].liveFach = f
            kameras[wi].liveGilt = true
            kameras[wi].liveSeitMs = j
        }
        for i in kameras.indices {
            var g = kameras[i]
            if g.da && j - g.zuletztMs >= KopplungTakt.wegNachMs { weg(&g) }
            if g.da {
                faelligSenden(&g, \.vorbereitenFach)
                if g.vorbereitet { faelligSenden(&g, \.zustandFach) }
                faelligSenden(&g, \.tonMarkeFach)
                faelligSenden(&g, \.liveFach)
                uhrFragen(&g)
                nachfordern(&g)
            }
            kameras[i] = g
        }
    }

    mutating func faelligSenden(_ g: inout RegieGeraet, _ pfad: WritableKeyPath<RegieGeraet, Befehlsfach?>) {
        guard var f = g[keyPath: pfad] else { return }
        guard let nochmal = f.senden(jetztMs: jetztMs) else { return }
        if nochmal { g.wiederholt += 1 }
        g[keyPath: pfad] = f
        aufgaben.append(.senden(an: g.id, f.nachricht))
    }

    mutating func uhrFragen(_ g: inout RegieGeraet) {
        let j = jetztMs
        g.uhrOffen = g.uhrOffen.filter { j - $0.value < KopplungTakt.uhrFrageVerfallMs }
        let fertig = zustandBefehl == .ende && g.endeQuittiert
        guard !fertig, j >= g.naechsteUhrMs else { return }
        let n = senden(g.id, .uhrFrage)
        g.uhrOffen[n.nr] = n.zeitMs
        // schnellRest zählt die schnellen Fragen samt dieser; nach der letzten gilt der übliche Takt.
        if g.schnellRest > 1 {
            g.schnellRest -= 1
            g.naechsteUhrMs = j + KopplungTakt.uhrSchnellAbstandMs
        } else {
            g.schnellRest = 0
            g.naechsteUhrMs = j + (gestartet ? KopplungTakt.uhrImDrehAlleMs : KopplungTakt.uhrVorDrehAlleMs)
        }
    }

    /// Fehlende Vorschau-Stücke nachfordern: nur wenn kein Befehl offen ist, höchstens alle 2 s, erster Clip mit Lücken.
    mutating func nachfordern(_ g: inout RegieGeraet) {
        let j = jetztMs
        guard g.ruhig else { return }
        if let l = g.letzteNachforderungMs, j - l < KopplungTakt.nachfordernAbstandMs { return }
        if let l = g.letztesStueckMs, j - l < KopplungTakt.nachfordernRuheMs { return }
        for v in g.vorschau {
            let fehlende = v.fehlende
            guard !fehlende.isEmpty else { continue }
            let auswahl = Array(fehlende.prefix(KopplungTakt.nachfordernHoechstens))
            let n = senden(g.id, .befehl(.vorschauNachfordern(VorschauNachfordern(clipId: v.clipId, stuecke: auswahl))))
            // Nur die letzten Nummern merken (eine Quittung, die nie kommt, soll den Speicher nicht füllen).
            if g.nachfordernOffen.count >= 8, let alt = g.nachfordernOffen.keys.min() { g.nachfordernOffen[alt] = nil }
            g.nachfordernOffen[n.nr] = v.clipId
            g.letzteNachforderungMs = j
            return
        }
    }

    // MARK: Hilfen

    func index(_ id: Kennung) -> Int? { kameras.firstIndex { $0.id == id } }
    func kamera(_ id: Kennung) -> RegieGeraet? { index(id).map { kameras[$0] } }

    mutating func fach(_ b: Befehl) -> Befehlsfach {
        Befehlsfach(befehl: b, nachricht: absender.nachricht(.befehl(b), zeitMs: jetztMs), startMs: jetztMs)
    }

    @discardableResult
    mutating func senden(_ an: Kennung, _ inhalt: NachrichtInhalt) -> Nachricht {
        let n = absender.nachricht(inhalt, zeitMs: jetztMs)
        aufgaben.append(.senden(an: an, n))
        return n
    }

    /// Ein Kopplungs-Ereignis der Regie: ab dem Start trägt es den Nullpunkt der Regie-Uhr (`regie_null_ms`), damit die Regie ihn
    /// nach einem Neustart der App aus dem Protokoll wiederfindet.
    mutating func kopplungSchreiben(_ ereignis: Ereignis) {
        var e = ereignis
        if let nullpunkt = regieNullMs { e.daten[DatenSchluessel.regieNullMs] = .ganzzahl(nullpunkt) }
        schreiben(e)
    }

    mutating func schreiben(_ e: Ereignis) {
        protokoll.append(e)
        ereignisIds.insert(e.id)
        aufgaben.append(.protokoll(e))
    }
}
