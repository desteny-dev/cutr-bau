import Foundation

// Auftrag KE: die Regeln der Kamera-Einstellungen. Aus der Liste der Fähigkeiten (`KameraFaehigkeiten`) rechnet der Kern, welche
// Kombinationen gehen, was das Blatt anbietet und was sich anpasst, wenn zwei Wünsche nicht zusammenpassen. Die App setzt nur das
// Ergebnis und liest zurück, was das Gerät wirklich nimmt.

public enum KameraRegel {
    /// Bildraten, die das Blatt anbietet (wenn die Kamera sie kann).
    public static let bildraten = [24, 25, 30, 50, 60, 100, 120]
    /// Korrektur der Belichtung in Blenden.
    public static let korrekturVon = -2.0
    public static let korrekturBis = 2.0
    /// Farbtemperatur von Hand in Kelvin.
    public static let kelvinVon = 2500.0
    public static let kelvinBis = 8000.0

    /// Eine Kombination, die das Gerät kann.
    public struct Kombination: Hashable, Sendable {
        public var linsenIndex: Int
        public var formatIndex: Int
        public var aufloesung: Int
        public var bildrate: Int
        public var farbe: KameraFarbe
        public var stabilisierung: KameraStabilisierung
        public var codec: KameraCodec
        public var ausschnitt: Bool
    }

    // MARK: - Kombinationen

    /// Alle Kombinationen aus Film-Formaten (16:9 oder wählbarer Ausschnitt, Full HD bis 4K) und den angebotenen Bildraten.
    /// H.264 kann nur SDR (HDR und Log brauchen 10 Bit).
    /// `nur` = nur dieses Gerät (Index in `linsen`): während der Aufnahme darf es nicht wechseln.
    public static func kombinationen(_ f: KameraFaehigkeiten, nur: Int? = nil) -> [Kombination] {
        var alle: [Kombination] = []
        for (li, linse) in f.linsen.enumerated() where nur == nil || nur == li {
            for (fi, format) in linse.formate.enumerated() where format.kandidat.istFilm {
                for rate in bildraten where format.kandidat.kann(rate) {
                    for farbe in format.farbenOderSDR {
                        for stabi in format.stabilisierungOderAus {
                            for codec in f.codecs where codecKann(codec, farbe) {
                                alle.append(Kombination(
                                    linsenIndex: li, formatIndex: fi, aufloesung: format.kandidat.langeSeite, bildrate: rate,
                                    farbe: farbe, stabilisierung: stabi, codec: codec, ausschnitt: format.ausschnitt))
                            }
                        }
                    }
                }
            }
        }
        return alle
    }

    static func codecKann(_ codec: KameraCodec, _ farbe: KameraFarbe) -> Bool {
        codec != .h264 || farbe == .sdr
    }

    // MARK: - Standard

    /// Standard: hinten die Weitwinkel-Linse (1×), vorn die erste; 4K, 25 Bilder/s, HEVC, SDR, alles automatisch.
    public static func standard(_ f: KameraFaehigkeiten) -> KameraAnpassung {
        let linse = f.linse(.weit)?.linse ?? f.linsen.first?.linse ?? (f.seite == .vorn ? .vorn : .weit)
        return anpassen(KameraEinstellung(linse: linse), an: f)
    }

    // MARK: - Anpassen

    /// Die nächste mögliche Kombination zu `einstellung`.
    ///
    /// Regel: Das zuletzt geänderte Feld (`geaendert`) gilt zuerst, dann Linse, Bildrate, Auflösung, Farbe, Stabilisierung, Codec;
    /// jedes Feld bleibt so nah wie möglich am Wunsch (Bildrate: nächste, bei Gleichstand die kleinere; Auflösung: nächste, bei
    /// Gleichstand die größere). Bei Gleichstand gewinnt ein Format mit wählbarem Ausschnitt, dann das erste des Geräts – wie die
    /// alte `FormatWahl`. `festeBildrate` (das Video hat schon Clips mit dieser Rate) gilt vor allem anderen.
    /// Zoom, Belichtung, Weißabgleich und Fokus werden in die Grenzen der gewählten Linse und des Formats gesetzt.
    ///
    /// Auftrag KB, der Verbund (alle Linsen als eine Kamera): Er gilt, solange er alles kann, was gewählt ist – dann ist der
    /// Linsen-Wechsel unsichtbar. Was er nicht von Hand kann (Apple: eigene Belichtung, Fokus-Lage, Weißabgleich) oder nicht als
    /// Format hat, übernimmt die einzelne Linse, die zur Anzeige passt; ist alles wieder automatisch, gilt wieder der Verbund.
    /// Was das Bild zeigt (`anzeige`), bleibt dabei gleich, soweit das Gerät es kann. `halten` = dieses Gerät läuft und darf nicht
    /// wechseln (Aufnahme).
    public static func anpassen(_ einstellung: KameraEinstellung, an f: KameraFaehigkeiten, geaendert: KameraFeld? = nil,
                                festeBildrate: Int? = nil, halten: Int? = nil) -> KameraAnpassung {
        var wunsch = einstellung
        if let festeBildrate { wunsch.bildrate = festeBildrate }
        let wunschLinse = f.linsen.firstIndex { $0.linse == wunsch.linse && !$0.istVerbund }
        let anzeigeWunsch = geaendert == .linse ? linsenFaktor(wunsch.linse, f) : anzeige(wunsch, f)
        var reihenfolge: [KameraFeld] = [.linse, .bildrate, .aufloesung, .farbe, .stabilisierung, .codec]
        if let geaendert, let stelle = reihenfolge.firstIndex(of: geaendert) {
            reihenfolge.remove(at: stelle)
            reihenfolge.insert(geaendert, at: 0)
        }
        if festeBildrate != nil, let stelle = reihenfolge.firstIndex(of: .bildrate) {
            reihenfolge.remove(at: stelle)
            reihenfolge.insert(.bildrate, at: 0)
        }

        var beste: (kosten: [Double], k: Kombination)?
        for k in kombinationen(f, nur: halten) {
            let geraet = f.linsen[k.linsenIndex]
            if halten == nil, geraet.istVerbund, !kannVonHand(geraet, wunsch) { continue }
            var kosten = reihenfolge.map { feld in
                feld == .linse && geraet.istVerbund ? 0 : abstand(feld, k, wunsch, wunschLinse: wunschLinse)
            }
            kosten.append(geraet.istVerbund ? 0 : 1)
            kosten.append(k.ausschnitt ? 0 : 1)
            kosten.append(Double(k.linsenIndex * 10_000 + k.formatIndex))
            if let b = beste, !kosten.lexicographicallyPrecedes(b.kosten) { continue }
            beste = (kosten, k)
        }

        var neu = wunsch
        var linsenIndex: Int?
        var formatIndex: Int?
        if let k = beste?.k {
            neu.aufloesung = k.aufloesung
            neu.bildrate = k.bildrate
            neu.farbe = k.farbe
            neu.stabilisierung = k.stabilisierung
            neu.codec = k.codec
            linsenIndex = k.linsenIndex
            formatIndex = k.formatIndex
        } else if let li = halten ?? wunschLinse ?? (f.linsen.isEmpty ? nil : 0), f.linsen.indices.contains(li),
                  let alt = FormatWahl.beste(f.linsen[li].formate.map(\.kandidat), zielRate: wunsch.bildrate) {
            // Kein Film-Format: die alte Regel (meiste Bildpunkte mit der Rate) – so nimmt die Kamera wenigstens auf.
            let format = f.linsen[li].formate[alt.index]
            neu.aufloesung = format.kandidat.langeSeite
            neu.bildrate = alt.bildrate
            neu.farbe = .sdr
            neu.stabilisierung = .aus
            if !f.codecs.contains(neu.codec) { neu.codec = f.codecs.first ?? .hevc }
            linsenIndex = li
            formatIndex = alt.index
        }

        // Eine gewählte Linse beginnt bei ihrem Zoom 1. Sonst bleibt, was das Bild zeigt; der Zoom in der Linse rechnet sich um und
        // gilt nicht als Anpassung.
        if let li = linsenIndex, let fi = formatIndex {
            let geraet = f.linsen[li]
            (neu.linse, neu.zoom) = zoomIn(geraet, anzeige: anzeigeWunsch, f)
            grenzen(&neu, linse: geraet, format: geraet.formate[fi])
        }
        var angepasst = unterschiede(einstellung, neu, ausser: geaendert)
        if geaendert == .linse || neu.linse != einstellung.linse { angepasst.removeAll { $0 == .zoom } }
        // Mit Verbund sieht niemand, welche Linse arbeitet: Es zählt nur, ob das Bild noch dasselbe zeigt.
        if f.linsen.contains(where: \.istVerbund), abs(anzeige(neu, f) - anzeigeWunsch) < 0.01 {
            angepasst.removeAll { $0 == .linse || $0 == .zoom }
        }
        return KameraAnpassung(einstellung: neu, angepasst: angepasst, linsenIndex: linsenIndex, formatIndex: formatIndex)
    }

    /// Wie weit eine Kombination vom Wunsch weg ist, für ein Feld (0 = genau).
    private static func abstand(_ feld: KameraFeld, _ k: Kombination, _ w: KameraEinstellung, wunschLinse: Int?) -> Double {
        switch feld {
        case .linse:
            guard let wunschLinse else { return 0 }
            return Double(abs(k.linsenIndex - wunschLinse))
        case .bildrate:
            let unterschied = Double(abs(k.bildrate - w.bildrate)) * 2
            return unterschied + (k.bildrate > w.bildrate ? 1 : 0)
        case .aufloesung:
            let unterschied = Double(abs(k.aufloesung - w.aufloesung)) * 2
            return unterschied + (k.aufloesung < w.aufloesung ? 1 : 0)
        case .farbe:
            return stufe(k.farbe, w.farbe, KameraFarbe.allCases)
        case .stabilisierung:
            return stufe(k.stabilisierung, w.stabilisierung, KameraStabilisierung.allCases)
        case .codec:
            return k.codec == w.codec ? 0 : 1
        case .zoom, .belichtung, .weiss, .fokus:
            return 0
        }
    }

    private static func stufe<T: Equatable>(_ a: T, _ b: T, _ alle: [T]) -> Double {
        guard let i = alle.firstIndex(of: a), let j = alle.firstIndex(of: b) else { return 0 }
        return Double(abs(i - j))
    }

    /// Kann dieses Gerät alles von Hand, was gerade von Hand steht?
    private static func kannVonHand(_ g: LinsenFaehigkeit, _ e: KameraEinstellung) -> Bool {
        (e.belichtung != .hand || g.belichtungVonHand) && (e.weiss != .hand || g.weissVonHand)
            && (e.fokus != .hand || g.fokusVonHand)
    }

    /// Belichtung, Weißabgleich und Fokus in die Grenzen von Linse und Format.
    private static func grenzen(_ e: inout KameraEinstellung, linse: LinsenFaehigkeit, format: FormatFaehigkeit) {
        e.korrektur = klemmen(e.korrektur, korrekturVon, korrekturBis)
        if e.belichtung == .hand && !linse.belichtungVonHand { e.belichtung = .auto }
        let verschluss = verschlussBereich(format: format, bildrate: e.bildrate)
        e.verschlussS = klemmen(e.verschlussS, verschluss.von, verschluss.bis)
        e.iso = klemmen(e.iso, format.isoVon, max(format.isoVon, format.isoBis))
        if e.weiss == .hand && !linse.weissVonHand { e.weiss = .auto }
        e.kelvin = klemmen(e.kelvin, kelvinVon, kelvinBis)
        if e.fokus == .hand && !linse.fokusVonHand { e.fokus = .auto }
        e.fokusLage = klemmen(e.fokusLage, 0, 1)
    }

    static func klemmen(_ x: Double, _ von: Double, _ bis: Double) -> Double {
        min(max(x, von), bis)
    }

    /// Felder, deren Wert sich zwischen `alt` und `neu` unterscheidet (ohne das gewählte), in der Reihenfolge von `KameraFeld`.
    public static func unterschiede(_ alt: KameraEinstellung, _ neu: KameraEinstellung, ausser: KameraFeld?) -> [KameraFeld] {
        KameraFeld.allCases.filter { feld in
            feld != ausser && !gleich(feld, alt, neu)
        }
    }

    private static func gleich(_ feld: KameraFeld, _ a: KameraEinstellung, _ b: KameraEinstellung) -> Bool {
        switch feld {
        case .linse: return a.linse == b.linse
        case .aufloesung: return a.aufloesung == b.aufloesung
        case .bildrate: return a.bildrate == b.bildrate
        case .codec: return a.codec == b.codec
        case .farbe: return a.farbe == b.farbe
        case .stabilisierung: return a.stabilisierung == b.stabilisierung
        case .zoom: return a.zoom == b.zoom
        case .belichtung:
            // Nur, was in der Art gilt: Zeit und ISO bei Hand, Korrektur sonst (eine geklemmte Zeit bei Auto ist keine Änderung).
            guard a.belichtung == b.belichtung else { return false }
            if a.belichtung == .hand { return a.verschlussS == b.verschlussS && a.iso == b.iso }
            return a.korrektur == b.korrektur
        case .weiss: return a.weiss == b.weiss && (a.weiss != .hand || a.kelvin == b.kelvin)
        case .fokus: return a.fokus == b.fokus && (a.fokus != .hand || a.fokusLage == b.fokusLage)
        }
    }

    // MARK: - Angebot

    /// Was das Blatt für ein Feld zur Wahl stellt: nur Werte, die diese Kamera kann; `passt` = geht ohne andere Änderung.
    /// Während der Aufnahme bietet das Blatt Felder, die die Aufnahme beenden würden, nicht an (`aenderbar`).
    public static func angebot(_ feld: KameraFeld, _ e: KameraEinstellung, _ f: KameraFaehigkeiten,
                               festeBildrate: Int? = nil, halten: Int? = nil) -> [KameraAngebot] {
        let alle = kombinationen(f, nur: halten)
        var eintraege: [KameraAngebot] = []
        func dazu(_ wort: String, gewaehlt: Bool, _ aendern: (inout KameraEinstellung) -> Void) {
            var wunsch = e
            aendern(&wunsch)
            let ergebnis = anpassen(wunsch, an: f, geaendert: feld, festeBildrate: festeBildrate, halten: halten)
            eintraege.append(KameraAngebot(wort: wort, gewaehlt: gewaehlt, passt: ergebnis.angepasst.isEmpty, ergebnis: ergebnis))
        }
        switch feld {
        case .linse:
            for l in f.einzelne {
                dazu(linsenWort(l.linse, f), gewaehlt: l.linse == e.linse) { $0.linse = l.linse }
            }
        case .aufloesung:
            let werte = Set(alle.map(\.aufloesung)).sorted()
            for a in werte {
                dazu(aufloesungWort(a), gewaehlt: a == e.aufloesung) { $0.aufloesung = a }
            }
        case .bildrate:
            let moeglich = Set(alle.map(\.bildrate))
            for r in bildraten where moeglich.contains(r) && (festeBildrate == nil || festeBildrate == r) {
                dazu("\(r)", gewaehlt: r == e.bildrate) { $0.bildrate = r }
            }
        case .codec:
            let moeglich = Set(alle.map(\.codec))
            for c in KameraCodec.allCases where moeglich.contains(c) {
                dazu(c.wort, gewaehlt: c == e.codec) { $0.codec = c }
            }
        case .farbe:
            let moeglich = Set(alle.map(\.farbe))
            for c in KameraFarbe.allCases where moeglich.contains(c) {
                dazu(c.wort, gewaehlt: c == e.farbe) { $0.farbe = c }
            }
        case .stabilisierung:
            let moeglich = Set(alle.map(\.stabilisierung))
            for s in KameraStabilisierung.allCases where moeglich.contains(s) {
                dazu(s.wort, gewaehlt: s == e.stabilisierung) { $0.stabilisierung = s }
            }
        case .belichtung, .weiss, .fokus:
            for a in automatiken(feld, e, f, halten: halten) {
                dazu(a.wort, gewaehlt: a == automatik(feld, e)) { setzeAutomatik(feld, a, &$0) }
            }
        case .zoom:
            break
        }
        return eintraege
    }

    /// Ob ein Feld jetzt geändert werden darf (während der Aufnahme nur, was sie nicht beendet).
    public static func aenderbar(_ feld: KameraFeld, aufnahmeLaeuft: Bool) -> Bool {
        !aufnahmeLaeuft || feld.waehrendAufnahme
    }

    /// Während der Aufnahme: vom Wunsch gilt nur, was die Aufnahme nicht beendet (Zoom, Belichtung, Weißabgleich, Fokus);
    /// Linse und Format bleiben, wie sie sind. Ohne Aufnahme gilt der ganze Wunsch. `verbund` = der Verbund läuft: Dann gehört die
    /// Linse zum Zoom, denn er wechselt sie selbst.
    public static func zulassen(_ wunsch: KameraEinstellung, jetzt: KameraEinstellung, aufnahmeLaeuft: Bool,
                                verbund: Bool = false) -> KameraEinstellung {
        guard aufnahmeLaeuft else { return wunsch }
        var neu = jetzt
        if verbund { neu.linse = wunsch.linse }
        neu.zoom = wunsch.zoom
        neu.belichtung = wunsch.belichtung
        neu.korrektur = wunsch.korrektur
        neu.verschlussS = wunsch.verschlussS
        neu.iso = wunsch.iso
        neu.weiss = wunsch.weiss
        neu.kelvin = wunsch.kelvin
        neu.fokus = wunsch.fokus
        neu.fokusLage = wunsch.fokusLage
        return neu
    }

    /// Was die Kamera für den Schritt von `alt` zu `neu` tun muss.
    public struct Umstellung: Hashable, Sendable {
        /// Ein anderes Gerät (Linse): die Sitzung wird neu aufgebaut.
        public var linse: Bool
        /// Anderes Format, Bildrate, Farbe, Stabilisierung oder Codec: geht nur ohne laufende Aufnahme.
        public var format: Bool
        /// Felder, die live gesetzt werden (Zoom, Belichtung, Weißabgleich, Fokus).
        public var live: [KameraFeld]
        public var nichts: Bool { !linse && !format && live.isEmpty }
    }

    public static func umstellung(von alt: KameraEinstellung, zu neu: KameraEinstellung) -> Umstellung {
        let felder = unterschiede(alt, neu, ausser: nil)
        let linse = felder.contains(.linse)
        let format = felder.contains { !$0.waehrendAufnahme && $0 != .linse }
        return Umstellung(linse: linse, format: format, live: felder.filter(\.waehrendAufnahme))
    }

    /// Wie oben, mit dem Gerät: Im Verbund ist eine andere Linse nur ein anderer Zoom; ein anderes Gerät ist immer ein Umbau.
    public static func umstellung(von alt: KameraAnpassung, zu neu: KameraAnpassung) -> Umstellung {
        var schritt = umstellung(von: alt.einstellung, zu: neu.einstellung)
        let linseAnders = schritt.linse
        schritt.linse = alt.linsenIndex != neu.linsenIndex
        if linseAnders && !schritt.linse && !schritt.live.contains(.zoom) { schritt.live.insert(.zoom, at: 0) }
        return schritt
    }

    /// Die Bildrate, die ein Video schon hat (die seines ersten Clips); nil = noch keine Clips. Alle Clips eines Videos brauchen
    /// dieselbe Rate (`Uebergabe`), darum hält das Blatt sie dann fest.
    public static func festeBildrate(clips: [Clip]) -> Int? {
        clips.first { $0.ziel == .video && $0.bildrate > 0 }?.bildrate
    }

    /// Auto, Fest und – wenn die Linse es kann – Hand. `halten` = nur, was dieses laufende Gerät selbst kann (Aufnahme).
    public static func automatiken(_ feld: KameraFeld, _ e: KameraEinstellung, _ f: KameraFaehigkeiten,
                                   halten: Int? = nil) -> [KameraAutomatik] {
        let gehalten = halten.flatMap { f.linsen.indices.contains($0) ? f.linsen[$0] : nil }
        let linse = gehalten ?? f.linse(e.linse)
        let hand: Bool
        switch feld {
        case .belichtung: hand = linse?.belichtungVonHand ?? false
        case .weiss: hand = linse?.weissVonHand ?? false
        case .fokus: hand = linse?.fokusVonHand ?? false
        default: return []
        }
        return hand ? [.auto, .fest, .hand] : [.auto, .fest]
    }

    public static func automatik(_ feld: KameraFeld, _ e: KameraEinstellung) -> KameraAutomatik? {
        switch feld {
        case .belichtung: return e.belichtung
        case .weiss: return e.weiss
        case .fokus: return e.fokus
        default: return nil
        }
    }

    private static func setzeAutomatik(_ feld: KameraFeld, _ a: KameraAutomatik, _ e: inout KameraEinstellung) {
        switch feld {
        case .belichtung: e.belichtung = a
        case .weiss: e.weiss = a
        case .fokus: e.fokus = a
        default: break
        }
    }

    // MARK: - Regler und Gesten

    /// Belichtungszeit, die bei dieser Bildrate geht: höchstens ein Bild lang.
    public static func verschlussBereich(format: FormatFaehigkeit, bildrate: Int) -> (von: Double, bis: Double) {
        let bild = 1.0 / Double(max(1, bildrate))
        let bis = max(format.verschlussVonS, min(format.verschlussBisS, bild))
        return (format.verschlussVonS, bis)
    }

    /// Das Format der Einstellung (für die Grenzen der Regler).
    public static func format(_ e: KameraEinstellung, _ f: KameraFaehigkeiten) -> FormatFaehigkeit? {
        let a = anpassen(e, an: f)
        guard let li = a.linsenIndex, let fi = a.formatIndex else { return nil }
        return f.linsen[li].formate[fi]
    }

    /// Ein Regler von 0 bis 1 auf einen Bereich (logarithmisch: jede Strecke ist dieselbe Zahl Blenden).
    public static func wert(anteil: Double, von: Double, bis: Double) -> Double {
        guard von > 0, bis > von else { return von }
        let a = klemmen(anteil, 0, 1)
        return exp(log(von) + a * (log(bis) - log(von)))
    }

    /// Umkehrung von `wert(anteil:von:bis:)`.
    public static func anteil(wert: Double, von: Double, bis: Double) -> Double {
        guard von > 0, bis > von, wert > 0 else { return 0 }
        return klemmen((log(wert) - log(von)) / (log(bis) - log(von)), 0, 1)
    }


    /// Tippen ins Bild: Fokus und Belichtung regeln auf die Stelle (auto); langes Drücken hält beide dort fest.
    /// Belichtung von Hand bleibt von Hand (der Nutzer hat sie bewusst gesetzt).
    public static func tippen(_ e: KameraEinstellung, halten: Bool) -> KameraEinstellung {
        var neu = e
        neu.fokus = halten ? .fest : .auto
        if neu.belichtung != .hand { neu.belichtung = halten ? .fest : .auto }
        return neu
    }

    // MARK: - Texte

    /// Faktor einer Linse gegenüber der Weitwinkel-Linse der Seite (aus dem Sichtfeld), z. B. 0,5 / 1 / 3.
    public static func linsenFaktor(_ linse: KameraLinse, _ f: KameraFaehigkeiten) -> Double {
        guard let l = f.linse(linse) else { return 1 }
        if let faktor = l.faktor, faktor > 0 { return faktor }
        guard let bezug = f.linse(.weit) ?? f.linsen.first, l.sichtfeldGrad > 0, bezug.sichtfeldGrad > 0 else { return 1 }
        let halb = Double.pi / 360
        return tan(bezug.sichtfeldGrad * halb) / tan(l.sichtfeldGrad * halb)
    }

    /// „0,5×“, „1×“, „3×“, „2,4×“.
    public static func faktorWort(_ x: Double) -> String {
        let gerundet = (x * 10).rounded() / 10
        if gerundet == gerundet.rounded() { return "\(Int(gerundet))×" }
        return String(format: "%.1f", gerundet).replacingOccurrences(of: ".", with: ",") + "×"
    }

    public static func linsenWort(_ linse: KameraLinse, _ f: KameraFaehigkeiten) -> String {
        faktorWort(linsenFaktor(linse, f))
    }

    /// Was das Bild zeigt: Faktor der Linse mal Zoom.
    public static func zoomWort(_ e: KameraEinstellung, _ f: KameraFaehigkeiten) -> String {
        faktorWort(anzeige(e, f))
    }

    /// „4K“, „HD“, „720“ oder die lange Seite.
    public static func aufloesungWort(_ langeSeite: Int) -> String {
        switch langeSeite {
        case 3840: return "4K"
        case 1920: return "HD"
        case 1280: return "720"
        default: return "\(langeSeite)"
        }
    }

    /// „1/50“ oder „0,5 s“.
    public static func verschlussWort(_ s: Double) -> String {
        guard s > 0 else { return "–" }
        if s < 0.5 { return "1/\(Int((1 / s).rounded()))" }
        return String(format: "%.1f", s).replacingOccurrences(of: ".", with: ",") + " s"
    }

    public static func isoWort(_ iso: Double) -> String { "ISO \(Int(iso.rounded()))" }

    public static func kelvinWort(_ k: Double) -> String { "\(Int((k / 100).rounded()) * 100) K" }

    /// „±0“, „+0,7“, „−1,3“.
    public static func korrekturWort(_ ev: Double) -> String {
        let gerundet = (ev * 10).rounded() / 10
        if gerundet == 0 { return "±0" }
        let zahl = String(format: "%.1f", abs(gerundet)).replacingOccurrences(of: ".", with: ",")
        return (gerundet > 0 ? "+" : "−") + zahl
    }

    public static func fokusWort(_ lage: Double) -> String { "\(Int((lage * 100).rounded())) %" }

    /// Der Wert eines Felds kurz (für das Blatt und den Hinweis).
    public static func wort(_ feld: KameraFeld, _ e: KameraEinstellung, _ f: KameraFaehigkeiten) -> String {
        switch feld {
        case .linse: return linsenWort(e.linse, f)
        case .aufloesung: return aufloesungWort(e.aufloesung)
        case .bildrate: return "\(e.bildrate)"
        case .codec: return e.codec.wort
        case .farbe: return e.farbe.wort
        case .stabilisierung: return e.stabilisierung.wort
        case .zoom: return zoomWort(e, f)
        case .belichtung:
            switch e.belichtung {
            case .hand: return "\(verschlussWort(e.verschlussS)) · \(isoWort(e.iso))"
            case .auto, .fest: return "\(e.belichtung.wort) \(korrekturWort(e.korrektur))"
            }
        case .weiss: return e.weiss == .hand ? kelvinWort(e.kelvin) : e.weiss.wort
        case .fokus: return e.fokus == .hand ? fokusWort(e.fokusLage) : e.fokus.wort
        }
    }

    /// Kurz neben dem Kamera-Zeichen, z. B. „4K · 25“.
    public static func kurz(_ e: KameraEinstellung) -> String {
        aufloesungWort(e.aufloesung) + " · \(e.bildrate)"
    }

    /// Was sich angepasst hat, z. B. „Angepasst: 100 B/s“ (nil = nichts).
    public static func hinweis(_ a: KameraAnpassung, _ f: KameraFaehigkeiten) -> String? {
        let teile = a.angepasst.map { feld -> String in
            let wert = wort(feld, a.einstellung, f)
            return feld == .bildrate ? wert + " B/s" : wert
        }
        guard !teile.isEmpty else { return nil }
        return "Angepasst: " + teile.joined(separator: " · ")
    }

    /// Warum die Bildrate fest ist.
    public static func bildrateFestGrund(_ rate: Int) -> String {
        "Das Video hat schon Clips mit \(rate) B/s"
    }

    /// Eine Zeile für das Protokoll (jede gewählte Kombination).
    public static func protokoll(_ e: KameraEinstellung, seite: KameraSeite) -> String {
        let belichtung = "belichtung \(e.belichtung.rawValue) \(korrekturWort(e.korrektur)) \(verschlussWort(e.verschlussS)) \(isoWort(e.iso))"
        var teile: [String] = [seite.rawValue, e.linse.rawValue, "\(e.aufloesung)", "\(e.bildrate) B/s"]
        teile.append(e.codec.rawValue)
        teile.append(e.farbe.rawValue)
        teile.append("stabi \(e.stabilisierung.rawValue)")
        teile.append(String(format: "zoom %.2f", e.zoom))
        teile.append(belichtung)
        teile.append("weiß \(e.weiss.rawValue) \(kelvinWort(e.kelvin))")
        teile.append("fokus \(e.fokus.rawValue) \(fokusWort(e.fokusLage))")
        return teile.joined(separator: " · ")
    }

    // MARK: - Merken

    /// Schlüssel, unter dem die App die Einstellung einer Kamera auf diesem iPhone merkt.
    public static func speicherSchluessel(_ seite: KameraSeite) -> String {
        "cutr.kamera.einstellung." + seite.rawValue
    }

    /// Was von einer gemerkten Einstellung beim nächsten Öffnen gilt: alles außer Zoom (das Bild zeigt wieder 1×, also die
    /// Weitwinkel-Linse) und Festgehaltenem. Werte von Hand bleiben.
    public static func gemerkt(_ e: KameraEinstellung) -> KameraEinstellung {
        var neu = losgelassen(e)
        neu.zoom = 1
        if neu.linse != .vorn { neu.linse = .weit }
        return neu
    }

    /// Festgehaltenes regelt wieder die Kamera: Ein gehaltener Wert gehört zur Szene und zum Gerät von damals. Der Zoom bleibt.
    public static func losgelassen(_ e: KameraEinstellung) -> KameraEinstellung {
        var neu = e
        if neu.belichtung == .fest { neu.belichtung = .auto }
        if neu.weiss == .fest { neu.weiss = .auto }
        if neu.fokus == .fest { neu.fokus = .auto }
        return neu
    }

    public static func daten(_ e: KameraEinstellung) -> Data? {
        try? JSONEncoder().encode(e)
    }

    /// Liest eine gemerkte Einstellung (nil = nichts gemerkt oder altes Format → Standard).
    public static func lesen(_ daten: Data?) -> KameraEinstellung? {
        guard let daten else { return nil }
        return try? JSONDecoder().decode(KameraEinstellung.self, from: daten)
    }
}
