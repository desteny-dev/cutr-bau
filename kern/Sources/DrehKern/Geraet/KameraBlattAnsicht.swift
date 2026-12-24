import Foundation

// Auftrag KE: was das Kamera-Blatt zeigt. Wenige Gruppen (Bild, Objektiv, Belichtung, Weiß und Fokus, Hilfen), je Feld der Wert,
// die Angebote dieser Kamera (`KameraRegel.angebot`) und die Regler zum Ziehen. Die Seite rechnet nichts: Sie zeigt eine Zeile mit
// bis zu drei Angeboten als Schalter, mit mehr als Regler in Stufen, mit einem nur als Wert.

/// Eine Gruppe im Kamera-Blatt (oben als Symbol zu wählen).
public enum KameraGruppe: String, CaseIterable, Hashable, Sendable {
    case bild
    case objektiv
    case belichtung
    case weissFokus
    case hilfen

    public var wort: String {
        switch self {
        case .bild: return "Bild"
        case .objektiv: return "Objektiv"
        case .belichtung: return "Belichtung"
        case .weissFokus: return "Weiß · Fokus"
        case .hilfen: return "Hilfen"
        }
    }

    public var symbol: String {
        switch self {
        case .bild: return "film"
        case .objektiv: return "camera.aperture"
        case .belichtung: return "sun.max"
        case .weissFokus: return "thermometer.sun"
        case .hilfen: return "grid"
        }
    }

    /// Die Felder der Gruppe (die Hilfen sind keine Kamera-Felder, sie kommen von der Seite).
    public var felder: [KameraFeld] {
        switch self {
        case .bild: return [.aufloesung, .bildrate, .codec, .farbe, .stabilisierung]
        case .objektiv: return [.linse, .zoom]
        case .belichtung: return [.belichtung]
        case .weissFokus: return [.weiss, .fokus]
        case .hilfen: return []
        }
    }
}

/// Ein stufenloser Regler im Blatt.
public enum KameraReglerArt: String, CaseIterable, Hashable, Sendable {
    case zoom
    case korrektur
    case verschluss
    case iso
    case kelvin
    case fokusLage

    /// Das Feld, zu dem der Regler gehört (es gilt zuerst, wenn sich etwas anpassen muss).
    public var feld: KameraFeld {
        switch self {
        case .zoom: return .zoom
        case .korrektur, .verschluss, .iso: return .belichtung
        case .kelvin: return .weiss
        case .fokusLage: return .fokus
        }
    }

    public var wort: String {
        switch self {
        case .zoom: return "Zoom"
        case .korrektur: return "Korrektur"
        case .verschluss: return "Verschluss"
        case .iso: return "ISO"
        case .kelvin: return "Kelvin"
        case .fokusLage: return "Fokus"
        }
    }

    public var symbol: String {
        switch self {
        case .zoom: return "plus.magnifyingglass"
        case .korrektur: return "plusminus"
        case .verschluss: return "timer"
        case .iso: return "camera.filters"
        case .kelvin: return "thermometer.medium"
        case .fokusLage: return "scope"
        }
    }
}

/// Ein Regler, wie er jetzt steht: Wert als Text, Lage von 0 bis 1, die Worte an beiden Enden.
public struct KameraRegler: Hashable, Sendable {
    public var art: KameraReglerArt
    public var wert: String
    public var anteil: Double
    public var vonWort: String
    public var bisWort: String
}

/// Eine Zeile des Blatts: ein Feld mit Wert, Angeboten und Reglern.
public struct KameraBlattZeile: Hashable, Sendable {
    public var feld: KameraFeld
    public var wert: String
    public var angebote: [KameraAngebot]
    /// Jetzt änderbar (während der Aufnahme nur, was sie nicht beendet).
    public var aenderbar: Bool
    /// Warum das Feld fest ist, obwohl die Kamera mehr könnte (z. B. Bildrate, weil das Video schon Clips hat).
    public var festGrund: String?
    public var regler: [KameraRegler]

    /// Mehr als drei Angebote: ein Regler in Stufen statt eines Schalters.
    public var alsStufen: Bool { angebote.count > 3 }
    /// Etwas zu wählen (sonst steht nur der Wert da).
    public var waehlbar: Bool { aenderbar && angebote.count > 1 }
    /// Der Platz des gewählten Angebots (für Schalter und Stufen-Regler).
    public var gewaehltIndex: Int { angebote.firstIndex { $0.gewaehlt } ?? 0 }
}

/// Alles, was das Kamera-Blatt zeigt.
public struct KameraBlattAnsicht: Hashable, Sendable {
    /// Neben dem Kamera-Zeichen, z. B. „4K · 25“.
    public var kurz: String
    /// „Angepasst: …“, wenn sich bei der letzten Wahl etwas anderes ändern musste.
    public var hinweis: String?
    public var aufnahmeLaeuft: Bool
    public var zeilen: [KameraBlattZeile]

    public func zeilen(_ gruppe: KameraGruppe) -> [KameraBlattZeile] {
        let felder = gruppe.felder
        return zeilen.filter { felder.contains($0.feld) }
    }

    /// Rechnet das Blatt (teuer: probiert jedes Angebot durch; nicht auf dem Haupt-Faden).
    public static func bauen(_ a: KameraAnpassung, _ f: KameraFaehigkeiten, aufnahmeLaeuft: Bool,
                             festeBildrate: Int?) -> KameraBlattAnsicht {
        let felder = KameraGruppe.allCases.flatMap(\.felder)
        let zeilen = felder.map { feld -> KameraBlattZeile in
            let frei = KameraRegel.aenderbar(feld, aufnahmeLaeuft: aufnahmeLaeuft)
            let angebote = frei ? KameraRegel.angebot(feld, a.einstellung, f, festeBildrate: festeBildrate) : []
            let grund = feld == .bildrate ? festeBildrate.map { KameraRegel.bildrateFestGrund($0) } : nil
            return KameraBlattZeile(feld: feld, wert: KameraRegel.wort(feld, a.einstellung, f), angebote: angebote,
                                    aenderbar: frei, festGrund: grund, regler: KameraRegel.regler(feld: feld, a, f))
        }
        return KameraBlattAnsicht(kurz: KameraRegel.kurz(a.einstellung), hinweis: KameraRegel.hinweis(a, f),
                                  aufnahmeLaeuft: aufnahmeLaeuft, zeilen: zeilen)
    }

    /// Billig nachführen, während ein Regler gezogen wird: Werte, Regler und Kurz-Text; die Angebote bleiben bis zum nächsten
    /// `bauen`.
    public mutating func nachfuehren(_ a: KameraAnpassung, _ f: KameraFaehigkeiten) {
        kurz = KameraRegel.kurz(a.einstellung)
        hinweis = KameraRegel.hinweis(a, f)
        for i in zeilen.indices {
            let feld = zeilen[i].feld
            zeilen[i].wert = KameraRegel.wort(feld, a.einstellung, f)
            zeilen[i].regler = KameraRegel.regler(feld: feld, a, f)
            for j in zeilen[i].angebote.indices {
                let ergebnis = zeilen[i].angebote[j].ergebnis.einstellung
                zeilen[i].angebote[j].gewaehlt = KameraRegel.gleicherWert(feld, ergebnis, a.einstellung)
            }
        }
    }
}

// MARK: - Regler

extension KameraRegel {
    /// Die Regler eines Felds, wie sie jetzt stehen: Zoom (wenn die Linse zoomen kann), Korrektur oder (von Hand) Verschluss und
    /// ISO, Kelvin und Fokus-Lage nur von Hand.
    public static func regler(feld: KameraFeld, _ a: KameraAnpassung, _ f: KameraFaehigkeiten) -> [KameraRegler] {
        let e = a.einstellung
        let arten: [KameraReglerArt]
        switch feld {
        case .zoom: arten = [.zoom]
        case .belichtung: arten = e.belichtung == .hand ? [.verschluss, .iso] : [.korrektur]
        case .weiss: arten = e.weiss == .hand ? [.kelvin] : []
        case .fokus: arten = e.fokus == .hand ? [.fokusLage] : []
        case .linse, .aufloesung, .bildrate, .codec, .farbe, .stabilisierung: arten = []
        }
        return arten.compactMap { regler($0, a, f) }
    }

    /// Ein Regler, wie er jetzt steht; nil = die Kamera kann ihn nicht (z. B. Linse ohne Zoom).
    public static func regler(_ art: KameraReglerArt, _ a: KameraAnpassung, _ f: KameraFaehigkeiten) -> KameraRegler? {
        let e = a.einstellung
        guard let b = bereich(art, a, f) else { return nil }
        switch art {
        case .zoom:
            let faktor = linsenFaktor(e.linse, f)
            return KameraRegler(art: art, wert: zoomWort(e, f), anteil: anteil(wert: e.zoom, von: b.von, bis: b.bis),
                                vonWort: faktorWort(faktor * b.von), bisWort: faktorWort(faktor * b.bis))
        case .korrektur:
            return KameraRegler(art: art, wert: korrekturWort(e.korrektur), anteil: linear(e.korrektur, b),
                                vonWort: korrekturWort(b.von), bisWort: korrekturWort(b.bis))
        case .verschluss:
            return KameraRegler(art: art, wert: verschlussWort(e.verschlussS),
                                anteil: anteil(wert: e.verschlussS, von: b.von, bis: b.bis),
                                vonWort: verschlussWort(b.von), bisWort: verschlussWort(b.bis))
        case .iso:
            return KameraRegler(art: art, wert: isoWort(e.iso), anteil: anteil(wert: e.iso, von: b.von, bis: b.bis),
                                vonWort: isoWort(b.von), bisWort: isoWort(b.bis))
        case .kelvin:
            return KameraRegler(art: art, wert: kelvinWort(e.kelvin), anteil: linear(e.kelvin, b),
                                vonWort: kelvinWort(b.von), bisWort: kelvinWort(b.bis))
        case .fokusLage:
            return KameraRegler(art: art, wert: fokusWort(e.fokusLage), anteil: linear(e.fokusLage, b),
                                vonWort: "nah", bisWort: "fern")
        }
    }

    /// Ein Regler wurde gezogen (`anteil` 0…1): die neue Einstellung. Verschluss und ISO stellen die Belichtung auf „von Hand“,
    /// Kelvin den Weißabgleich, die Fokus-Lage den Fokus. Billig (ohne `anpassen`), darum für jede Bewegung des Fingers.
    public static func regeln(_ art: KameraReglerArt, anteil: Double, _ a: KameraAnpassung,
                              _ f: KameraFaehigkeiten) -> KameraEinstellung {
        var e = a.einstellung
        guard let b = bereich(art, a, f) else { return e }
        let x = klemmen(anteil, 0, 1)
        switch art {
        case .zoom: e.zoom = wert(anteil: x, von: b.von, bis: b.bis)
        case .korrektur: e.korrektur = b.von + x * (b.bis - b.von)
        case .verschluss:
            e.verschlussS = wert(anteil: x, von: b.von, bis: b.bis)
            e.belichtung = .hand
        case .iso:
            e.iso = wert(anteil: x, von: b.von, bis: b.bis)
            e.belichtung = .hand
        case .kelvin:
            e.kelvin = b.von + x * (b.bis - b.von)
            e.weiss = .hand
        case .fokusLage:
            e.fokusLage = b.von + x * (b.bis - b.von)
            e.fokus = .hand
        }
        return e
    }

    /// Von–bis eines Reglers bei dieser Einstellung (Format aus den Indizes der Anpassung, ohne neu zu rechnen).
    static func bereich(_ art: KameraReglerArt, _ a: KameraAnpassung, _ f: KameraFaehigkeiten) -> (von: Double, bis: Double)? {
        switch art {
        case .zoom:
            let bis = f.linse(a.einstellung.linse)?.zoomBis ?? 1
            return bis > 1 ? (1, bis) : nil
        case .korrektur: return (korrekturVon, korrekturBis)
        case .kelvin: return (kelvinVon, kelvinBis)
        case .fokusLage: return (0, 1)
        case .verschluss, .iso:
            guard let li = a.linsenIndex, let fi = a.formatIndex, f.linsen.indices.contains(li),
                  f.linsen[li].formate.indices.contains(fi) else { return nil }
            let format = f.linsen[li].formate[fi]
            if art == .iso { return format.isoBis > format.isoVon ? (format.isoVon, format.isoBis) : nil }
            let b = verschlussBereich(format: format, bildrate: a.einstellung.bildrate)
            return b.bis > b.von ? b : nil
        }
    }

    /// Zeigen beide Einstellungen in diesem Feld dasselbe (bei Belichtung, Weiß und Fokus: dieselbe Automatik)?
    public static func gleicherWert(_ feld: KameraFeld, _ a: KameraEinstellung, _ b: KameraEinstellung) -> Bool {
        if let x = automatik(feld, a) { return x == automatik(feld, b) }
        return !unterschiede(a, b, ausser: nil).contains(feld)
    }

    private static func linear(_ x: Double, _ b: (von: Double, bis: Double)) -> Double {
        guard b.bis > b.von else { return 0 }
        return klemmen((x - b.von) / (b.bis - b.von), 0, 1)
    }
}
