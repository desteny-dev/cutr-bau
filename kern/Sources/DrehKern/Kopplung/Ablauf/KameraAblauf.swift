import Foundation

// Ablauf einer Kamera (Stufe 1, S03). Reine Zustandsmaschine: `verarbeiten(eingabe, jetztMs:)` → Aufgaben.
//
// Regeln:
// - `hallo` jede Sekunde (dieselbe Nachricht), bis die eigene Regie `willkommen` sagt; Buchstabe und Platz von dort.
//   `willkommen` einer fremden Regie → `tschuess` an sie. `tschuess` der eigenen Regie → abgewiesen, Ruhe.
// - Danach `zustand` alle 2 s; `uhr_frage` sofort beantworten.
// - Befehle ausführen und quittieren. Dieselbe nr wirkt nur einmal (die Quittung geht wieder).
//   Ein älterer Dreh-Befehl (kleinere nr) wirkt nicht mehr, ebenso ein älterer Live-Befehl.
// - Neu gestartete Regie (FK3B H2): Sie zählt wieder ab nr 1. Die Kamera erkennt das an einer nr, die schon mit anderer Zeit
//   da war, oder einer kleineren nr mit späterer Zeit (nr und Zeit wachsen gemeinsam, Wiederholungen tragen beide unverändert).
//   Dann vergisst sie, was sie „schon erledigt“ hat, und meldet sich mit `hallo` neu; die Aufnahme läuft dabei weiter.
// - Kann die Kamera keinen Clip-Namen bilden (Kürzel, Dreh-Nummer), quittiert sie `start` und `fortsetzen` mit `kein_name`.
// - Aufnahme: `aufnahme_start` mit der Zeit des ersten Bilds, beim Stopp `aufnahme_ende`, dann der Clip.
// - Ohne Regie nimmt die Kamera weiter auf (auch nach 10 min); sie stoppt nur bei `ende`, `pause` oder dem eigenen Knopf.
//   Ereignisse und Clips gehen der Reihe nach, jedes bis zur Quittung (Ausgang); was nicht ankam, kommt später.
// - Fehler (speicher_voll, kamera_weg, hitze) stehen im Zustand als Wort. Speicher voll und Kamera weg stoppen
//   nur die eigene Aufnahme.
// - Vorschau-Stücke gehen nur, wenn sonst nichts zu senden ist, höchstens 2 ohne Quittung.
// - Live-Bild (Auftrag VK9): `live_an` und `live_aus` setzen nur den Wunsch der Regie. Welche Stufe gilt (normal, sparsam,
//   nur Standbild, aus), entscheidet `LiveBildKamera` aus Wunsch, Auslassen, Hitze und Akku; jede Änderung geht als
//   `.liveBild(Auftrag)` an die App. Ein fertiges Bild (`bildFertig`) wird nur gesendet, wenn die Stufe es zulässt; ging es nicht
//   (Bild-Weg belegt, wichtige Nachricht wartet), meldet die Steuerung `bildVerworfen`. Bilder stören nichts anderes.

public enum KameraMeldung: Hashable, Sendable {
    /// Das erste Bild ist da: Zeit auf der gleichmäßigen Uhr der Kamera (für die Dreh-Zeit) und Uhrzeit (für `Clip.start`).
    case gestartet(erstesBildMs: Int, uhrzeit: Zeitpunkt)
    /// Die Datei ist zu, Länge des Clips.
    /// KE: mit der Bildrate, die die Kamera wirklich aufgenommen hat (vorher stand jeder Clip der Kopplung auf 25).
    case gestoppt(dauerMs: Int, bildrate: Int = KameraFormat.zielBildrate)
    case vorschauFertig(VorschauStueck)
    /// Auftrag E08: Die Vorschau dieses Clips gibt es nicht und kommt nicht mehr (Export ging nicht oder die Datei ist zu groß).
    /// Die Regie, die sie nachfordert, bekommt das Fehlerwort `Fehlerwort.vorschauFehlt` und hört auf.
    case vorschauAufgegeben(Kennung)
    /// Ein Live-Bild ist fertig (die Bytes bleiben bei der App; der Ablauf braucht nur Größe, Maße und Aufnahme-Zeit).
    /// `aufnahmeMs` ist die Uhr der Kamera, als das Bild aufgenommen wurde.
    case bildFertig(groesse: Int, breite: Int, hoehe: Int, aufnahmeMs: Int)
    /// Das freigegebene Bild ging nicht (Bild-Weg belegt oder eine wichtige Nachricht wartet): ausgelassen.
    case bildVerworfen
    case fehler(KameraFehler)
    case fehlerVorbei
    /// Akku, Speicher, Hitze, Lage … für den nächsten `zustand`.
    case werte(GeraetZustand)
}

public enum KameraEingabe: Hashable, Sendable {
    case nachricht(Nachricht)
    /// Der eigene Stopp-Knopf am iPhone.
    case knopfStopp
    case leitungsFehler(von: Kennung, NachrichtFehler)
    case zeit
    case eigeneKamera(KameraMeldung)
}

public enum KameraAufgabe: Hashable, Sendable {
    case senden(an: Kennung, Nachricht)
    /// Vorschau-Stück senden; die App hängt die Bytes des Stücks an.
    case vorschauSenden(an: Kennung, Nachricht)
    case kameraStarten(clipId: Kennung, dateiname: String)
    case kameraStoppen
    case protokoll(Ereignis)
    /// „Bilder liefern, Stufe …“: Die App liefert Bilder in dieser Stufe (oder „nur Standbild“, oder gar keine).
    case liveBild(LiveAuftrag)
    /// Ein Live-Bild senden; die App hängt die Bytes des Bilds an und sendet es über den Bild-Weg (`Leitung.bildSenden`).
    case bildSenden(an: Kennung, Nachricht)
    case trennen(Kennung)
    case hinweis(String)
}

/// Aufnahme der Kamera.
public enum KameraAufnahme: Hashable, Sendable {
    case aus
    case startet(clipId: Kennung, dateiname: String)
    case laeuft(clipId: Kennung, dateiname: String, erstesBildMs: Int)
    case stoppt(clipId: Kennung, dateiname: String, erstesBildMs: Int)
}

struct UnterwegsStueck: Hashable, Sendable {
    let stueck: VorschauStueck
    let nr: Int
    let gesendetMs: Int
}

public struct KameraAblauf: Sendable {
    public let eigeneId: Kennung
    public let regieId: Kennung
    public let hallo: Hallo
    public private(set) var willkommen: Willkommen?
    public private(set) var abgewiesen = false
    public private(set) var vorbereiten: DrehVorbereiten?
    public private(set) var beendet = false
    public private(set) var aufnahme: KameraAufnahme = .aus
    public private(set) var fehler: KameraFehler?
    public private(set) var naechsteClipNummer: Int
    /// Noch nicht quittierte Ereignisse und Clips, in Reihenfolge.
    public private(set) var ausgang: [Nachricht] = []
    /// Alle Clips, die diese Kamera fertig aufgenommen hat (seit dem Start des Ablaufs), in Reihenfolge (Auftrag E07:
    /// die App trägt jeden in die eigene Ablage ein; der Film bleibt auf diesem Gerät).
    public private(set) var fertigeClips: [Clip] = []
    public private(set) var jetztMs = 0
    /// Uhrzeit des ersten Bilds der laufenden Aufnahme.
    var startUhrzeit: Zeitpunkt?

    var kennungen: KennungQuelle
    var absender: Absender
    var werte: GeraetZustand
    var soll = false
    var halloNachricht: Nachricht?
    var halloNaechsteMs: Int?
    var naechsterZustandMs: Int?
    var erledigt: [Int: String?] = [:]
    var letzteZustandNr = 0
    var letzteLiveNr = 0
    var kopfWiederholung: Wiederholung?
    var zuletztVonRegieMs: Int?
    /// Nummer → Zeit der letzten Nachrichten der Regie (zum Erkennen einer neu gestarteten Regie).
    var regieZeiten: [Int: Int] = [:]
    var hoechsteRegieNr: Int?
    var hoechsteRegieZeitMs: Int?
    /// Namen der Clips, die es auf diesem Gerät schon gibt (auch von früheren Starts der App).
    var vorhandeneNamen: [String]
    var vorschauBereit: [VorschauStueck] = []
    var vorschauUnterwegs: [UnterwegsStueck] = []
    var vorschauFertig: [Kennung: Int] = [:]
    var vorschauAufgegeben: Set<Kennung> = []
    var aufgaben: [KameraAufgabe] = []
    /// Das Live-Bild dieser Kamera: Wunsch, Stufe, Nummer, Auslassen.
    public private(set) var live = LiveBildKamera()
    var liveErzwingen = false

    /// Werte, bis die App die echten meldet.
    public static let ohneWerte = GeraetZustand(akkuProzent: 100, laedt: false, speicherFreiBytes: 0, reichtMinuten: 0,
                                                hitze: .normal, lage: .quer, kameraBereit: true, nimmtAuf: false)

    public init(eigeneId: Kennung, regieId: Kennung, hallo: Hallo, kennungen: KennungQuelle = .zufall,
                naechsteClipNummer: Int = 1, vorhandeneDateinamen: [String] = [],
                werte: GeraetZustand = KameraAblauf.ohneWerte) {
        self.eigeneId = eigeneId
        self.regieId = regieId
        self.hallo = hallo
        self.kennungen = kennungen
        self.absender = Absender(von: eigeneId)
        self.naechsteClipNummer = naechsteClipNummer
        self.vorhandeneNamen = vorhandeneDateinamen
        self.werte = werte
    }

    public var nimmtAuf: Bool {
        switch aufnahme {
        case .startet, .laeuft: return true
        case .aus, .stoppt: return false
        }
    }

    /// Der Zustand, wie er an die Regie geht.
    public var zustand: GeraetZustand {
        var z = werte
        z.nimmtAuf = nimmtAuf
        z.fehler = fehler?.rawValue
        if let m = live.meldung {
            z.liveStufe = m.stufe
            z.liveGrund = m.grund
        }
        return z
    }

    var aufnahmeGesperrt: Bool { fehler?.beendetAufnahme == true }

    // MARK: Eingang

    public mutating func verarbeiten(_ eingabe: KameraEingabe, jetztMs: Int) -> [KameraAufgabe] {
        aufgaben = []
        self.jetztMs = jetztMs
        switch eingabe {
        case .nachricht(let n):
            empfangen(n)
        case .knopfStopp:
            soll = false
            abgleichen()
        case .leitungsFehler(let von, let f):
            if case .versionPasstNicht(let v) = f {
                abgewiesen = true
                aufgaben.append(.trennen(von))
                aufgaben.append(.hinweis("Version passt nicht (\(v)) · App auf beiden Geräten aktualisieren"))
            }
        case .zeit:
            break
        case .eigeneKamera(let m):
            meldung(m)
        }
        liveBewerten()
        faelliges()
        let ergebnis = aufgaben
        aufgaben = []
        return ergebnis
    }

    mutating func empfangen(_ n: Nachricht) {
        guard n.von == regieId else {
            if case .willkommen = n.inhalt { senden(.tschuess, an: n.von) }
            return
        }
        let vorher = zuletztVonRegieMs
        zuletztVonRegieMs = jetztMs
        if neuerRegieLauf(n) { regieNeuGestartet() }
        regieNachrichtMerken(n)
        if let v = vorher, jetztMs - v >= KopplungTakt.regieStillAbMs, !ausgang.isEmpty {
            kopfWiederholung = Wiederholung(startMs: jetztMs)
        }
        switch n.inhalt {
        case .willkommen(let w):
            guard w.regieId == regieId else { break }
            if willkommen == nil { naechsterZustandMs = nil }
            willkommen = w
            abgleichen()
        case .uhrFrage:
            senden(.uhrAntwort(UhrAntwort(zuNr: n.nr, frageZeitMs: n.zeitMs, empfangenMs: jetztMs)))
        case .befehl(let b):
            befehl(n, b)
        case .quittung(let q):
            if ausgang.first?.nr == q.zuNr {
                ausgang.removeFirst()
                kopfWiederholung = ausgang.isEmpty ? nil : Wiederholung(startMs: jetztMs)
            } else {
                vorschauUnterwegs.removeAll { $0.nr == q.zuNr }
            }
        case .tschuess:
            abgewiesen = true
        case .hallo, .zustand, .uhrAntwort, .ereignis, .clip, .standbild, .vorschauStueck:
            break
        }
    }

    mutating func befehl(_ n: Nachricht, _ b: Befehl) {
        guard willkommen != nil else { return }
        if let alt = erledigt[n.nr] {
            senden(.quittung(Quittung(zuNr: n.nr, fehler: alt)))
            return
        }
        var fehlerWort: String?
        let neuer = n.nr > letzteZustandNr
        switch b {
        case .vorbereiten(let v):
            // Ein neuer Dreh (Auftrag E07): die Nummern zählen wieder ab 1, ein `ende` des alten Drehs gilt nicht mehr.
            if let alt = vorbereiten, alt.drehId != v.drehId {
                beendet = false
                naechsteClipNummer = 1
            }
            vorbereiten = v
        case .start, .fortsetzen:
            guard vorbereiten != nil else {
                fehlerWort = Fehlerwort.nichtVorbereitet
                break
            }
            guard neuer else { break }
            letzteZustandNr = n.nr
            if aufnahmeGesperrt, let f = fehler {
                fehlerWort = f.rawValue
            } else if naechsterName() == nil {
                fehlerWort = Fehlerwort.keinName
            } else {
                soll = true
            }
        case .pause:
            if neuer {
                letzteZustandNr = n.nr
                soll = false
            }
        case .ende:
            if neuer {
                letzteZustandNr = n.nr
                soll = false
                beendet = true
            }
        case .tonMarke:
            if vorbereiten != nil { eigenesEreignis(.tonMarke, [DatenSchluessel.geraetZeitMs: .ganzzahl(jetztMs)]) }
        case .liveAn, .liveAus:
            if n.nr > letzteLiveNr {
                letzteLiveNr = n.nr
                live.wunschSetzen(b == .liveAn)
                liveErzwingen = true
            }
        case .vorschauNachfordern(let v):
            // Aufgegeben, oder ein Clip, von dem diese Kamera nichts weiß (nach ihrem Neustart ohne Datei): die Regie soll aufhören.
            let bekannt = fertigeClips.contains { $0.id == v.clipId } || vorschauFertig[v.clipId] != nil
            if vorschauAufgegeben.contains(v.clipId) || !bekannt {
                fehlerWort = Fehlerwort.vorschauFehlt
                break
            }
            let fertig = vorschauFertig[v.clipId] ?? 0
            for s in v.stuecke where s >= 1 && s <= fertig {
                let stueck = VorschauStueck(clipId: v.clipId, stueck: s)
                if vorschauBereit.contains(stueck) || vorschauUnterwegs.contains(where: { $0.stueck == stueck }) { continue }
                vorschauBereit.append(stueck)
            }
        }
        erledigt[n.nr] = .some(fehlerWort)
        senden(.quittung(Quittung(zuNr: n.nr, fehler: fehlerWort)))
        abgleichen()
    }

    mutating func meldung(_ m: KameraMeldung) {
        switch m {
        case .gestartet(let erstesBildMs, let uhrzeit):
            guard case .startet(let clipId, let dateiname) = aufnahme else { return }
            aufnahme = .laeuft(clipId: clipId, dateiname: dateiname, erstesBildMs: erstesBildMs)
            startUhrzeit = uhrzeit
            eigenesEreignis(.aufnahmeStart, [DatenSchluessel.geraetZeitMs: .ganzzahl(erstesBildMs),
                                             DatenSchluessel.clipId: .text(clipId.text)])
        case .gestoppt(let dauerMs, let bildrate):
            switch aufnahme {
            case .laeuft(let clipId, let dateiname, let erstesBildMs), .stoppt(let clipId, let dateiname, let erstesBildMs):
                eigenesEreignis(.aufnahmeEnde, [DatenSchluessel.geraetZeitMs: .ganzzahl(erstesBildMs + dauerMs),
                                                DatenSchluessel.clipId: .text(clipId.text)])
                if let v = vorbereiten {
                    let clip = Clip(id: clipId, drehId: v.drehId, geraetId: eigeneId, dateiname: dateiname,
                                    start: startUhrzeit ?? Zeitpunkt(millisekunden: 0), dauerMs: dauerMs,
                                    bildrate: bildrate)
                    fertigeClips.append(clip)
                    inAusgang(.clip(clip))
                }
            case .startet, .aus:
                break
            }
            aufnahme = .aus
        case .vorschauFertig(let s):
            vorschauFertig[s.clipId] = max(vorschauFertig[s.clipId] ?? 0, s.stueck)
            vorschauBereit.append(s)
        case .vorschauAufgegeben(let clipId):
            vorschauAufgegeben.insert(clipId)
            vorschauBereit.removeAll { $0.clipId == clipId }
        case .bildFertig(let groesse, let breite, let hoehe, let aufnahmeMs):
            bildFertig(groesse: groesse, breite: breite, hoehe: hoehe, aufnahmeMs: aufnahmeMs)
        case .bildVerworfen:
            live.verworfen(jetztMs: jetztMs)
        case .fehler(let f):
            fehler = f
            if f.beendetAufnahme {
                soll = false
                // Die Kamera ging nicht an (Auftrag VK3): sonst bliebe die Aufnahme für immer „startet“.
                if case .startet = aufnahme { aufnahme = .aus }
            }
        case .fehlerVorbei:
            fehler = nil
        case .werte(let w):
            werte = w
        }
        abgleichen()
    }

    /// Ein Bild ist fertig: gesendet wird nur, was die Stufe zulässt und was nicht zu groß ist. Ohne Regie, nach `ende` und nach
    /// einem Abweisen gibt es keine Bilder.
    mutating func bildFertig(groesse: Int, breite: Int, hoehe: Int, aufnahmeMs: Int) {
        guard willkommen != nil, !abgewiesen, !beendet else { return }
        switch live.bildFertig(groesse: groesse, breite: breite, hoehe: hoehe, aufnahmeMs: aufnahmeMs, jetztMs: jetztMs) {
        case .senden(let bild):
            aufgaben.append(.bildSenden(an: regieId, absender.nachricht(.standbild(bild), zeitMs: jetztMs)))
        case .zuGross:
            if let auftrag = live.verkleinernAuftrag(jetztMs: jetztMs) { aufgaben.append(.liveBild(auftrag)) }
        case .nichts:
            break
        }
    }

    /// Prüft die Stufe des Live-Bilds (Wunsch, Auslassen, Hitze, Akku) und sagt der App, wenn sie sich geändert hat.
    /// Ändert sich der Grund (Hitze, Akku), geht der `zustand` gleich hinaus statt erst nach 2 s.
    mutating func liveBewerten() {
        let erzwingen = liveErzwingen
        liveErzwingen = false
        let grundVorher = live.grund
        guard let auftrag = live.bewerten(jetztMs: jetztMs, werte: werte, fehler: fehler?.rawValue, erzwingen: erzwingen) else { return }
        aufgaben.append(.liveBild(auftrag))
        if auftrag.grund != grundVorher, willkommen != nil, naechsterZustandMs != nil { naechsterZustandMs = jetztMs }
    }

    /// Bringt die Aufnahme dorthin, wo sie sein soll.
    mutating func abgleichen() {
        switch aufnahme {
        case .aus:
            guard soll, !aufnahmeGesperrt, vorbereiten != nil, willkommen != nil else { return }
            guard let name = naechsterName() else {
                // Nach dem Befehl hat sich der Name erledigt (z. B. nach Clip 999): nicht still hängen, nicht wiederholen.
                soll = false
                aufgaben.append(.hinweis("Kein Clip-Name mehr möglich"))
                return
            }
            naechsteClipNummer = name.nummer + 1
            vorhandeneNamen.append(name.text)
            let clipId = kennungen.neu()
            aufnahme = .startet(clipId: clipId, dateiname: name.text)
            aufgaben.append(.kameraStarten(clipId: clipId, dateiname: name.text))
        case .laeuft(let clipId, let dateiname, let erstesBildMs):
            guard !soll else { return }
            aufnahme = .stoppt(clipId: clipId, dateiname: dateiname, erstesBildMs: erstesBildMs)
            aufgaben.append(.kameraStoppen)
        case .startet, .stoppt:
            break
        }
    }

    /// Der nächste Clip: Nummer und Dateiname. nil, wenn sich kein Name bilden lässt (Kürzel, Dreh-Nummer, Nummer über 999).
    /// Die Nummer folgt auf den eigenen Zähler und auf jeden Namen desselben Drehs und Geräts, den es schon gibt:
    /// nach einem Neustart der App ist der Zähler weg, die Dateien nicht (FK3B G1).
    func naechsterName() -> (nummer: Int, text: String)? {
        guard let v = vorbereiten, let w = willkommen else { return nil }
        var hoechste = naechsteClipNummer - 1
        for text in vorhandeneNamen {
            if let n = Self.nummer(im: text, v, w.buchstabe) { hoechste = max(hoechste, n) }
        }
        guard let text = v.clipDateiname(geraet: w.buchstabe, nummer: hoechste + 1) else { return nil }
        return (nummer: hoechste + 1, text: text)
    }

    /// Die Nummer eines vorhandenen Namens, wenn er zu diesem Dreh und Buchstaben gehört.
    static func nummer(im text: String, _ v: DrehVorbereiten, _ buchstabe: KameraBuchstabe) -> Int? {
        if let tag = v.freiTag {
            guard let n = FreiClipname(text: text), n.tag == tag, n.geraet == buchstabe else { return nil }
            return n.nummer
        }
        guard let n = Clipname(text: text), n.videoKuerzel == v.videoKuerzel, n.drehNummer == v.drehNummer,
              n.geraet == buchstabe
        else { return nil }
        return n.nummer
    }

    // MARK: Neu gestartete Regie

    /// Kann die Nachricht nicht aus demselben Lauf der Regie kommen wie die bisherigen?
    func neuerRegieLauf(_ n: Nachricht) -> Bool {
        if let bekannt = regieZeiten[n.nr] { return bekannt != n.zeitMs }
        guard let hoechste = hoechsteRegieNr, let zeit = hoechsteRegieZeitMs else { return false }
        if n.nr + KopplungTakt.regieNachrichtenMerken <= hoechste { return true }
        return n.nr < hoechste && n.zeitMs > zeit
    }

    mutating func regieNachrichtMerken(_ n: Nachricht) {
        regieZeiten[n.nr] = n.zeitMs
        let hoechste = max(hoechsteRegieNr ?? 0, n.nr)
        hoechsteRegieNr = hoechste
        hoechsteRegieZeitMs = max(hoechsteRegieZeitMs ?? n.zeitMs, n.zeitMs)
        if regieZeiten.count > 2 * KopplungTakt.regieNachrichtenMerken {
            let grenze = hoechste - KopplungTakt.regieNachrichtenMerken
            regieZeiten = regieZeiten.filter { $0.key > grenze }
        }
    }

    /// Die Regie ist neu gestartet: Befehls-Nummern zählen wieder ab 1, nichts davon ist „schon erledigt“.
    /// Die Kamera meldet sich neu (`hallo`); die Aufnahme läuft weiter, `ende` der neuen Regie stoppt sie.
    mutating func regieNeuGestartet() {
        erledigt = [:]
        letzteZustandNr = 0
        letzteLiveNr = 0
        live.wunschSetzen(false)
        regieZeiten = [:]
        hoechsteRegieNr = nil
        hoechsteRegieZeitMs = nil
        willkommen = nil
        halloNachricht = nil
        halloNaechsteMs = nil
        kopfWiederholung = ausgang.isEmpty ? nil : Wiederholung(startMs: jetztMs)
    }

    // MARK: Fällig

    mutating func faelliges() {
        let j = jetztMs
        guard !abgewiesen else { return }
        guard willkommen != nil else {
            let n: Nachricht
            if let h = halloNachricht {
                n = h
            } else {
                n = absender.nachricht(.hallo(hallo), zeitMs: j)
                halloNachricht = n
            }
            if j >= (halloNaechsteMs ?? j) {
                aufgaben.append(.senden(an: regieId, n))
                halloNaechsteMs = j + KopplungTakt.halloAlleMs
            }
            return
        }
        if j >= (naechsterZustandMs ?? j) {
            senden(.zustand(zustand))
            naechsterZustandMs = j + KopplungTakt.zustandAlleMs
        }
        if let kopf = ausgang.first, var w = kopfWiederholung, j >= w.faelligMs {
            w.gesendet()
            kopfWiederholung = w
            aufgaben.append(.senden(an: regieId, kopf))
        }
        vorschauUnterwegs.removeAll { j - $0.gesendetMs >= KopplungTakt.vorschauFreiNachMs }
        let anderes = aufgaben.contains { a in
            if case .senden = a { return true }
            return false
        }
        guard !anderes, ausgang.isEmpty else { return }
        while vorschauUnterwegs.count < KopplungTakt.vorschauHoechstUnterwegs, !vorschauBereit.isEmpty {
            let s = vorschauBereit.removeFirst()
            let n = absender.nachricht(.vorschauStueck(s), zeitMs: j)
            vorschauUnterwegs.append(UnterwegsStueck(stueck: s, nr: n.nr, gesendetMs: j))
            aufgaben.append(.vorschauSenden(an: regieId, n))
        }
    }

    // MARK: Hilfen

    mutating func senden(_ inhalt: NachrichtInhalt, an: Kennung? = nil) {
        let n = absender.nachricht(inhalt, zeitMs: jetztMs)
        aufgaben.append(.senden(an: an ?? regieId, n))
    }

    mutating func inAusgang(_ inhalt: NachrichtInhalt) {
        let n = absender.nachricht(inhalt, zeitMs: jetztMs)
        ausgang.append(n)
        if ausgang.count == 1 { kopfWiederholung = Wiederholung(startMs: jetztMs) }
    }

    /// Eigenes Ereignis: ins eigene Protokoll und in den Ausgang zur Regie. `zeit_ms` bleibt 0;
    /// die Zeit steht als Uhr der Kamera in `geraet_zeit_ms`, die Regie rechnet sie in Dreh-Zeit um.
    mutating func eigenesEreignis(_ art: EreignisArt, _ daten: [String: JSONWert]) {
        guard let v = vorbereiten else { return }
        let e = Ereignis(id: kennungen.neu(), drehId: v.drehId, geraetId: eigeneId, zeitMs: 0, art: art, daten: daten)
        aufgaben.append(.protokoll(e))
        inAusgang(.ereignis(e))
    }
}
