import Foundation

// Auftrag VK3: die Werte der Kopplungs-Steuerung (`KopplungsSteuerung` bei der Regie, `KameraSteuerung` bei der Kamera).
// Die Seiten zeigen nur diese Werte und rechnen nichts: Gerät, Buchstabe, Stand und der Hinweis-Satz kommen fertig aus dem Kern.

/// Wie ein Gerät in der Liste der Regie dasteht.
public enum KopplungsGeraetStand: String, Hashable, Sendable, CaseIterable {
    /// Die Kamera ist da, hat aber noch keinen Zustand gemeldet.
    case verbindet
    /// Das Gerät ist da und nimmt nicht auf.
    case bereit
    /// Das Gerät nimmt auf.
    case nimmtAuf
    /// Seit 5 s nichts gehört, nahm zuletzt nicht auf.
    case nichtErreichbar
    /// Seit 5 s nichts gehört, nahm zuletzt auf (und tut es nach aller Wahrscheinlichkeit weiter).
    case nichtErreichbarNimmtAuf
}

/// Ein Gerät in der Liste der Regie.
public struct KopplungsGeraet: Hashable, Sendable {
    public var id: Kennung
    public var buchstabe: KameraBuchstabe
    /// „B nah“ (`GeraeteListe.anzeigeName`).
    public var name: String
    /// Name des Geräts selbst, z. B. „iPhone 18 Pro Max“.
    public var geraetName: String
    public var istRegie: Bool
    public var stand: KopplungsGeraetStand
    /// Die Zeile, so wie die Seite sie zeigt: „B nah · nimmt auf“, „C nicht erreichbar · nimmt weiter auf“.
    public var zeile: String
    /// Letzter Zustand (Akku, Speicher …); nil, solange keiner gemeldet wurde.
    public var zustand: GeraetZustand?
    /// Fehler-Wort des Geräts (`speicher_voll`, `kamera_weg`, `hitze`); nil = kein Fehler.
    public var fehler: String?
    /// Das Bild dieser Kamera (Auftrag VK9): Zustand (live · verzögert · steht · kein Bild · Standbild), der Satz dazu
    /// („Bild von B steht seit 5 s.“, „kein Live-Bild: B ist zu heiß.“), die Stufe und ob sie die gewählte ist.
    /// nil bei der Regie selbst und bei fremden Kameras (sie liefern kein Bild über die Kopplung).
    public var bild: LiveBildStand?
}

/// Alles, was die Dreh-Seite der Regie mit mehreren Geräten zeigt.
public struct KopplungsAnsicht: Hashable, Sendable {
    /// Die Werte der Dreh-Steuerung der Regie (Teil, Take, Zeit, Phase …).
    public var drehen: SteuerungsAnsicht
    /// Die Regie zuerst, dann die Kameras nach Buchstabe in der Reihenfolge der Geräte-Liste.
    public var geraete: [KopplungsGeraet]
    /// Ein Satz für den Nutzer („C nicht erreichbar · nimmt weiter auf“, „B nimmt nicht auf: kein Name“); nil = nichts zu sagen.
    public var hinweis: String?
    /// Alle Kameras mit Verbindung sind erreichbar.
    public var alleErreichbar: Bool

    /// Baut die Ansicht aus der Dreh-Ansicht, dem Stand des `RegieAblauf` und dem Zustand der eigenen Kamera.
    /// Hier steht, wie eine Zeile entsteht: einmal, für alle Seiten (auch die Seite „Geräte“, E05, über `zeile`).
    static func bauen(drehen: SteuerungsAnsicht, regie: RegieAblauf, eigenerZustand: GeraetZustand?,
                      hinweis: String?) -> KopplungsAnsicht {
        var geraete: [KopplungsGeraet] = []
        var ersterWeg: String?
        var alle = true
        for g in regie.liste where g.ein {
            let z = zeile(g, regie: regie, aufnahmeLaeuft: drehen.aufnahmeLaeuft, eigenerZustand: eigenerZustand)
            if z.stand == .nichtErreichbar || z.stand == .nichtErreichbarNimmtAuf {
                alle = false
                if ersterWeg == nil { ersterWeg = z.zeile }
            }
            geraete.append(z)
        }
        return KopplungsAnsicht(drehen: drehen, geraete: geraete, hinweis: ersterWeg ?? hinweis, alleErreichbar: alle)
    }

    /// Die Zeile eines Geräts der Liste: Regie, fremde Kamera (Sony) oder Kamera der Kopplung.
    static func zeile(_ g: Geraet, regie: RegieAblauf, aufnahmeLaeuft: Bool, eigenerZustand: GeraetZustand?) -> KopplungsGeraet {
        let name = GeraeteListe.anzeigeName(g)
        if g.id == regie.eigeneId {
            let stand: KopplungsGeraetStand = aufnahmeLaeuft ? .nimmtAuf : .bereit
            let wort = aufnahmeLaeuft ? KopplungsSaetze.nimmtAuf : KopplungsSaetze.bereit
            return KopplungsGeraet(id: g.id, buchstabe: g.buchstabe, name: name, geraetName: g.name,
                                   istRegie: true, stand: stand,
                                   zeile: name + " · " + KopplungsSaetze.regie + " · " + wort,
                                   zustand: eigenerZustand, fehler: eigenerZustand?.fehler)
        }
        if g.rolle == .fremd {
            return KopplungsGeraet(id: g.id, buchstabe: g.buchstabe, name: name, geraetName: g.name,
                                   istRegie: false, stand: .bereit, zeile: name + " · " + Bereit.sonyText,
                                   zustand: nil, fehler: nil)
        }
        let zustand = regie.zustand(g.id)
        if let weg = regie.anzeige(g.id) {
            let stand: KopplungsGeraetStand = zustand?.nimmtAuf == true ? .nichtErreichbarNimmtAuf : .nichtErreichbar
            return KopplungsGeraet(id: g.id, buchstabe: g.buchstabe, name: name, geraetName: g.name,
                                   istRegie: false, stand: stand, zeile: weg, zustand: zustand,
                                   fehler: zustand?.fehler, bild: regie.bildStand(g.id))
        }
        guard let z = zustand else {
            return KopplungsGeraet(id: g.id, buchstabe: g.buchstabe, name: name, geraetName: g.name,
                                   istRegie: false, stand: .verbindet,
                                   zeile: name + " · " + KopplungsSaetze.verbindet,
                                   zustand: nil, fehler: nil, bild: regie.bildStand(g.id))
        }
        var zeile = name + " · " + (z.nimmtAuf ? KopplungsSaetze.nimmtAuf : KopplungsSaetze.bereit)
        if let f = z.fehler { zeile += " · " + KopplungsSaetze.fehlerText(f) }
        return KopplungsGeraet(id: g.id, buchstabe: g.buchstabe, name: name, geraetName: g.name,
                               istRegie: false, stand: z.nimmtAuf ? .nimmtAuf : .bereit, zeile: zeile,
                               zustand: z, fehler: z.fehler, bild: regie.bildStand(g.id))
    }
}

/// Alles, was die Seite der Kamera zeigt.
public struct KameraAnsicht: Hashable, Sendable {
    /// Buchstabe von der Regie; nil, solange sie noch nicht „willkommen“ gesagt hat.
    public var buchstabe: KameraBuchstabe?
    /// Platz-Wort von der Regie („nah“).
    public var platz: String?
    /// Die Verbindung zur Regie steht.
    public var verbunden: Bool
    public var nimmtAuf: Bool
    /// Die Regie hat dieses Gerät weggeschickt.
    public var abgewiesen: Bool
    /// Die Regie hat `ende` gesagt.
    public var beendet: Bool
    /// Zahl der Clips, die diese Kamera in diesem Dreh aufgenommen hat.
    public var clipZahl: Int
    /// Ein Satz für den Nutzer; nil = nichts zu sagen.
    public var hinweis: String?
}

/// Die Sätze der Kopplungs-Steuerung, an einer Stelle.
public enum KopplungsSaetze {
    public static let regie = "Regie"
    public static let nimmtAuf = "nimmt auf"
    public static let bereit = "bereit"
    public static let verbindet = "verbindet"

    /// Die Kamera hat keine Verbindung zur Regie (nach einem Abriss), die Aufnahme läuft weiter.
    public static let keineVerbindungAufnahme = "Keine Verbindung zur Regie · die Aufnahme läuft weiter"
    public static let keineVerbindung = "Keine Verbindung zur Regie"

    /// Das Fehler-Wort eines Geräts als Satzteil („Speicher voll“, „Kamera weg“, „heiß“).
    public static func fehlerText(_ wort: String) -> String {
        if let klar = Fehlerwort.klartext(wort) { return klar }
        return wort == KameraFehler.hitze.rawValue ? "heiß" : wort
    }

    /// Warum das Koppeln nicht ging, als Satz für die Kamera.
    public static func koppelnAbgelehnt(_ grund: KoppelAblehnung) -> String {
        switch grund {
        case .gesperrt: return "Die Regie ist gesperrt · dort einen neuen Code holen"
        case .abgelaufen: return "Der Code ist abgelaufen · einen neuen holen"
        case .keinCode: return "Auf der Regie ist kein Code offen"
        case .falsch: return "Der Code stimmt nicht"
        case .unbekannt: return "Die Regie kennt dieses Gerät nicht · neu koppeln"
        case .protokoll: return "Die Regie spricht eine andere Version · App aktualisieren"
        case .abgebrochen: return "Die Verbindung brach ab · noch einmal versuchen"
        }
    }
}
