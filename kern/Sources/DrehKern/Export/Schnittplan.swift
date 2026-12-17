import Foundation

/// Umrechnung Millisekunden → ganze Bilder. Regel: auf das nächste Bild runden, genau die Hälfte nach oben.
/// Nur ganze Zahlen, keine Gleitkommazahl. Bei 25 Bildern/s ist ein Bild 40 ms: 20 ms → Bild 1, 19 ms → Bild 0.
public enum Bilder {
    public static func aus(ms: Int, bildrate: Int) -> Int {
        Kalenderrechnung.abgerundet(ms * bildrate + 500, 1000)
    }

    /// Wie viele ganze Bilder in eine Dauer passen (abgerundet): 30 020 ms bei 25 Bildern/s → 750.
    /// So viele Bilder hat die Datei; ein angefangenes Bild am Ende zählt nicht (FP2 M6).
    public static func ganze(ms: Int, bildrate: Int) -> Int {
        Kalenderrechnung.abgerundet(ms * bildrate, 1000)
    }

    /// Beginn eines Bildes in ms (abgerundet), nur zum Anzeigen.
    public static func ms(bild: Int, bildrate: Int) -> Int {
        Kalenderrechnung.abgerundet(bild * 1000, bildrate)
    }
}

/// Warum eine Schnittliste nicht exportiert werden kann.
public enum ExportFehler: Error, Equatable, Sendable, CustomStringConvertible {
    case bildrateUngueltig(Int)
    case bildgroesseUngueltig
    case keineStuecke
    case clipDoppelt(String)
    case clipDauerUngueltig(String)
    case geraetPasstNicht(String)
    case clipUnbekannt(String)
    /// Stück (Nummer ab 1) ist nach dem Runden kürzer als ein Bild.
    case stueckLeer(Int)
    /// Stück (Nummer ab 1) reicht vor den Anfang oder über das Ende seines Clips.
    case stueckAusserhalb(Int)
    /// Marker (Name) liegt nicht auf der Timeline bzw. nicht im Clip.
    case markerAusserhalb(String)
    /// Übergabe: Video-Kürzel folgt nicht der Regel (z. B. `D13`).
    case kuerzelUngueltig(String)
    /// Übergabe: kein Dreh oder kein Clip zum Video.
    case keineClips
    /// Übergabe: die Clips haben nicht alle dieselbe Bildrate; genannt wird der erste Clip (nach Namen), der von der
    /// Bildrate des ersten Clips abweicht.
    case bildratenVerschieden(String)
    /// Übergabe: Clip-Name folgt nicht der Regel `<Kürzel>_L<nn>_<A–D>_<nnn>.mov` oder hat ein anderes Kürzel.
    case clipnameFalsch(String)
    /// Übergabe: kein Teil hat einen Take mit Clip-Datei; genannt wird der erste Teil des Plans (Name).
    /// (Fehlt nur zu einzelnen Teilen die Datei, entsteht die Mappe mit „FEHLT: …“, FP2 M6.)
    case keinTeilGedreht(String)
    /// Stück (Nummer ab 1) auf Spur 2 oder höher: es gibt kein Stück auf Spur 1 davor, die Spur folgt nicht auf die
    /// vorige (2, 3, …) oder die Länge in Bildern ist nicht die des Stücks auf Spur 1.
    case spurFalsch(Int)
    /// Übergabe: in einem Dreh mit mehreren Geräten ist unklar, welche Clips von der Regie stammen.
    case regieUnklar
    /// Geräte-Ordner: die Clips stammen nicht alle von einem Gerät.
    case geraeteGemischt
    /// Übergabe: unter diesem Namen liegt am Ziel schon eine Datei, die nicht dieser Clip ist; sie wird nie überschrieben.
    case dateiFremd(String)

    public var description: String {
        switch self {
        case .bildrateUngueltig(let wert): return "Bildrate \(wert) ist keine positive ganze Zahl"
        case .bildgroesseUngueltig: return "Bildgröße muss größer als 0 sein"
        case .keineStuecke: return "Die Schnittliste hat keine Stücke"
        case .clipDoppelt(let name): return "Clip \(name) steht zweimal in der Liste"
        case .clipDauerUngueltig(let name): return "Clip \(name) ist kürzer als ein Bild"
        case .geraetPasstNicht(let name): return "Gerät von \(name) passt nicht zum Dateinamen"
        case .clipUnbekannt(let name): return "Clip \(name) steht nicht in der Clip-Liste"
        case .stueckLeer(let nummer): return "Stück \(nummer) ist kürzer als ein Bild"
        case .stueckAusserhalb(let nummer): return "Stück \(nummer) liegt nicht ganz in seinem Clip"
        case .markerAusserhalb(let name): return "Marker „\(name)“ liegt außerhalb"
        case .kuerzelUngueltig(let kuerzel): return "Video-Kürzel „\(kuerzel)“ folgt nicht der Regel"
        case .keineClips: return "Zum Video gibt es keinen Dreh mit Clip"
        case .bildratenVerschieden(let name): return "Clip \(name) hat eine andere Bildrate als die übrigen Clips"
        case .clipnameFalsch(let name): return "Clip \(name) folgt nicht der Namensregel"
        case .keinTeilGedreht(let teil): return "Kein Teil hat einen Take mit Datei (es beginnt mit „\(teil)“)"
        case .spurFalsch(let nummer): return "Stück \(nummer) liegt nicht genau über einem Stück auf Spur 1"
        case .regieUnklar: return "Im Dreh ist unklar, welche Clips von der Regie stammen"
        case .geraeteGemischt: return "Die Clips stammen von mehreren Geräten"
        case .dateiFremd(let name): return "Die Datei \(name) liegt schon im Ziel und ist nicht dieser Clip; sie wird nicht überschrieben"
        }
    }
}

/// Ein Clip, in Bildern.
public struct GeplanterClip: Hashable, Sendable {
    public var dateiname: String
    /// Name in Resolve (Dateiname ohne Endung).
    public var name: String
    public var dauerBilder: Int
    public var geraet: KameraBuchstabe
}

/// Ein Stück, in Bildern. `quelleBis` ist das Bild nach dem letzten (wie bei einem halboffenen Bereich).
public struct GeplantesStueck: Hashable, Sendable {
    /// Nummer ab 1, in Reihenfolge der Schnittliste (nach Platz, dann Spur).
    public var nummer: Int
    public var name: String
    public var clip: String
    public var quelleVon: Int
    public var quelleBis: Int
    /// Erstes Bild auf der Timeline.
    public var platz: Int
    /// Spur ab 1 (unten); Spur 1 ist die Haupt-Spur der Timeline.
    public var spur: Int = 1
    public var stumm: Bool = false
    /// Bei Spur 2 und höher: Nummer des Stücks auf Spur 1, über dem es liegt.
    public var traeger: Int? = nil

    public var laenge: Int { quelleBis - quelleVon }
}

/// Wo ein Marker auf der Timeline zu sehen ist.
public struct MarkerStelle: Hashable, Sendable {
    /// Nummer des Stücks ab 1.
    public var stueck: Int
    /// Bild auf der Timeline.
    public var bild: Int
}

/// Ein Marker, in Bildern.
public struct GeplanterMarker: Hashable, Sendable {
    public enum Ort: String, Hashable, Sendable {
        /// Stelle auf der Timeline (Marker ohne `clip`).
        case timeline
        /// Stelle im Clip (Marker mit `clip`), auch wenn sie nicht im Schnitt ist.
        case clip
    }

    public var name: String
    public var art: SchnittMarkerArt
    public var ort: Ort
    /// Der Clip, in dem der Marker steckt.
    public var clip: String
    public var bildImClip: Int
    /// Alle Stellen auf der Timeline: bei `timeline` genau eine, bei `clip` jede, an der der Clip im Schnitt zu sehen ist (auch keine).
    public var stellen: [MarkerStelle]
}

/// Die Schnittliste in ganzen Bildern: daraus entstehen FCPXML und `erwartet.json`.
/// Die Stücke auf Spur 1 liegen ohne Lücke hintereinander, das erste bei Bild 0; Stücke auf höheren Spuren liegen
/// genau über ihrem Stück auf Spur 1. Marker auf der Timeline hängen immer an Spur 1.
public struct Schnittplan: Hashable, Sendable {
    public var name: String
    public var bildrate: Int
    public var breite: Int
    public var hoehe: Int
    public var clips: [GeplanterClip]
    public var stuecke: [GeplantesStueck]
    public var marker: [GeplanterMarker]
    public var dauerBilder: Int

    public init(_ liste: Schnittliste) throws {
        let rate = liste.bildrate
        guard rate > 0 else { throw ExportFehler.bildrateUngueltig(rate) }
        guard liste.breite > 0, liste.hoehe > 0 else { throw ExportFehler.bildgroesseUngueltig }
        guard !liste.stuecke.isEmpty else { throw ExportFehler.keineStuecke }

        var clips: [GeplanterClip] = []
        var clipNachName: [String: GeplanterClip] = [:]
        for clip in liste.clips {
            guard clipNachName[clip.dateiname] == nil else { throw ExportFehler.clipDoppelt(clip.dateiname) }
            let dauer = Bilder.ganze(ms: clip.dauerMs, bildrate: rate)
            guard dauer > 0 else { throw ExportFehler.clipDauerUngueltig(clip.dateiname) }
            if let name = Clipname(text: clip.dateiname), name.geraet != clip.geraet {
                throw ExportFehler.geraetPasstNicht(clip.dateiname)
            }
            let geplant = GeplanterClip(
                dateiname: clip.dateiname, name: TextRegel.ohneEndung(clip.dateiname),
                dauerBilder: dauer, geraet: clip.geraet)
            clips.append(geplant)
            clipNachName[clip.dateiname] = geplant
        }

        var stuecke: [GeplantesStueck] = []
        var platz = 0
        // Das letzte Stück auf Spur 1 und die höchste Spur darüber.
        var traeger: GeplantesStueck?
        var obersteSpur = 1
        for (index, stueck) in liste.stuecke.enumerated() {
            let nummer = index + 1
            guard let clip = clipNachName[stueck.clip] else { throw ExportFehler.clipUnbekannt(stueck.clip) }
            let von = Bilder.aus(ms: stueck.vonMs, bildrate: rate)
            let bis = Bilder.aus(ms: stueck.bisMs, bildrate: rate)
            guard von >= 0, bis <= clip.dauerBilder else { throw ExportFehler.stueckAusserhalb(nummer) }
            guard bis > von else { throw ExportFehler.stueckLeer(nummer) }
            if stueck.spur == 1 {
                let geplant = GeplantesStueck(
                    nummer: nummer, name: stueck.name, clip: stueck.clip, quelleVon: von, quelleBis: bis, platz: platz,
                    spur: 1, stumm: stueck.stumm)
                stuecke.append(geplant)
                traeger = geplant
                obersteSpur = 1
                platz += bis - von
            } else {
                guard let unten = traeger, stueck.spur == obersteSpur + 1, bis - von == unten.laenge
                else { throw ExportFehler.spurFalsch(nummer) }
                stuecke.append(GeplantesStueck(
                    nummer: nummer, name: stueck.name, clip: stueck.clip, quelleVon: von, quelleBis: bis,
                    platz: unten.platz, spur: stueck.spur, stumm: stueck.stumm, traeger: unten.nummer))
                obersteSpur = stueck.spur
            }
        }
        let dauer = platz
        let spurEins = stuecke.filter { $0.spur == 1 }

        var marker: [GeplanterMarker] = []
        for eingabe in liste.marker {
            let bild = Bilder.aus(ms: eingabe.stelleMs, bildrate: rate)
            if let clipName = eingabe.clip {
                guard let clip = clipNachName[clipName] else { throw ExportFehler.clipUnbekannt(clipName) }
                guard bild >= 0, bild < clip.dauerBilder else { throw ExportFehler.markerAusserhalb(eingabe.name) }
                let stellen = stuecke
                    .filter { $0.clip == clipName && $0.quelleVon <= bild && bild < $0.quelleBis }
                    .map { MarkerStelle(stueck: $0.nummer, bild: $0.platz + bild - $0.quelleVon) }
                marker.append(GeplanterMarker(
                    name: eingabe.name, art: eingabe.art, ort: .clip, clip: clipName, bildImClip: bild, stellen: stellen))
            } else {
                // Ein Marker genau am Ende der Timeline liegt auf ihrem letzten Bild.
                let aufTimeline = bild == dauer ? dauer - 1 : bild
                guard aufTimeline >= 0, aufTimeline < dauer,
                      let stueck = spurEins.first(where: { $0.platz <= aufTimeline && aufTimeline < $0.platz + $0.laenge })
                else { throw ExportFehler.markerAusserhalb(eingabe.name) }
                marker.append(GeplanterMarker(
                    name: eingabe.name, art: eingabe.art, ort: .timeline, clip: stueck.clip,
                    bildImClip: stueck.quelleVon + aufTimeline - stueck.platz,
                    stellen: [MarkerStelle(stueck: stueck.nummer, bild: aufTimeline)]))
            }
        }

        self.name = liste.name
        self.bildrate = rate
        self.breite = liste.breite
        self.hoehe = liste.hoehe
        self.clips = clips
        self.stuecke = stuecke
        self.marker = marker
        self.dauerBilder = dauer
    }

    /// Stücke auf Spur 2 und höher über einem Stück auf Spur 1, von unten nach oben.
    public func darueber(_ nummer: Int) -> [GeplantesStueck] {
        stuecke.filter { $0.traeger == nummer }.sorted { $0.spur < $1.spur }
    }

    /// Wie viele Spuren die Timeline hat.
    public var spuren: Int { stuecke.map(\.spur).max() ?? 1 }

    /// Alle Marker, die in einem Stück zu sehen sind, nach ihrem Bild im Clip sortiert (bei Gleichstand nach Name).
    public func sichtbareMarker(stueck nummer: Int) -> [GeplanterMarker] {
        marker
            .filter { $0.stellen.contains { stelle in stelle.stueck == nummer } }
            .sorted { ($0.bildImClip, $0.name) < ($1.bildImClip, $1.name) }
    }
}
