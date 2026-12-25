import Foundation

// Auftrag KB: was das Kamera-Blatt zeigt (Soll-Bild 4). Oben Auflösung und Bilder je Sekunde, darunter Belichtung, Fokus,
// Weißabgleich und Stabilisierung, unter „Mehr“ das Seltene. Zoom, Linse und Bild-Hilfen stehen im Bild, nicht hier. Die Seite
// rechnet nichts: Sie zeigt Zeilen, und eine davon ist offen.

/// Eine Karte im Kamera-Blatt.
public enum KameraGruppe: String, CaseIterable, Hashable, Sendable {
    case bild
    case werte
    case mehr

    public var felder: [KameraFeld] {
        switch self {
        case .bild: return [.aufloesung, .bildrate]
        case .werte: return [.belichtung, .fokus, .weiss, .stabilisierung]
        case .mehr: return [.codec, .farbe]
        }
    }
}

extension KameraFeld {
    /// Der volle Name in der Zeile des Blatts.
    public var zeilenWort: String {
        switch self {
        case .bildrate: return "Bilder je Sekunde"
        case .stabilisierung: return "Stabilisierung"
        case .weiss: return "Weißabgleich"
        default: return wort
        }
    }
}

/// Ein stufenloser Regler im Blatt.
public enum KameraReglerArt: String, CaseIterable, Hashable, Sendable {
    case korrektur
    case iso
    case verschluss
    case kelvin
    case fokusLage

    /// Das Feld, zu dem der Regler gehört (es gilt zuerst, wenn sich etwas anpassen muss).
    public var feld: KameraFeld {
        switch self {
        case .korrektur, .verschluss, .iso: return .belichtung
        case .kelvin: return .weiss
        case .fokusLage: return .fokus
        }
    }

    public var wort: String {
        switch self {
        case .korrektur: return "Helligkeit"
        case .verschluss: return "Zeit"
        case .iso: return "ISO"
        case .kelvin: return "Farbton"
        case .fokusLage: return "Entfernung"
        }
    }

    /// Ziehen stellt das Feld auf „von Hand“ (die Korrektur nicht: sie verschiebt nur die Automatik).
    public var vonHand: Bool { self != .korrektur }
}

/// Ein Regler, wie er jetzt steht: Wert als Text, Lage von 0 bis 1, die Worte an beiden Enden.
public struct KameraRegler: Hashable, Sendable {
    public var art: KameraReglerArt
    public var wert: String
    public var anteil: Double
    public var vonWort: String
    public var bisWort: String
    /// Dieser Wert gilt gerade. Bei Automatik steht der Regler bereit, der Wert kommt aber von der Kamera.
    public var gilt: Bool
}

/// Eine Zeile des Blatts: ein Feld mit Wert, Angeboten und Reglern.
public struct KameraBlattZeile: Hashable, Sendable {
    public var feld: KameraFeld
    public var wert: String
    /// Feste Werte zur Wahl (Auflösung, Bilder je Sekunde, Stabilisierung, Codec, Farbe).
    public var angebote: [KameraAngebot]
    /// „Automatisch“ bei Belichtung, Fokus und Weißabgleich; `gewaehlt`, solange die Kamera selbst regelt.
    public var automatisch: KameraAngebot?
    /// Jetzt änderbar (während der Aufnahme nur, was sie nicht beendet).
    public var aenderbar: Bool
    /// Warum etwas gerade fest ist, obwohl die Kamera mehr könnte.
    public var festGrund: String?
    public var regler: [KameraRegler]

    /// Etwas zu wählen (sonst steht nur der Wert da).
    public var waehlbar: Bool { aenderbar && (angebote.count > 1 || automatisch != nil) }
    /// Der Platz des gewählten Angebots.
    public var gewaehltIndex: Int { angebote.firstIndex { $0.gewaehlt } ?? 0 }
}

/// Alles, was das Kamera-Blatt zeigt.
public struct KameraBlattAnsicht: Hashable, Sendable {
    /// Auf dem Knopf „Werte“ im Bild, z. B. „4K · 25“.
    public var kurz: String
    /// „Angepasst: …“, wenn sich bei der letzten Wahl etwas anderes ändern musste.
    public var hinweis: String?
    public var aufnahmeLaeuft: Bool
    /// Belichtung, Fokus und Weißabgleich regelt die Kamera, ohne Korrektur: „Alles wieder automatisch“ hätte keine Wirkung.
    public var allesAutomatisch: Bool
    public var zeilen: [KameraBlattZeile]

    /// Die Zeilen einer Karte. Unter „Mehr“ nur, was es hier wirklich zu wählen gibt.
    public func zeilen(_ gruppe: KameraGruppe) -> [KameraBlattZeile] {
        let felder = gruppe.felder
        return zeilen.filter { felder.contains($0.feld) && (gruppe != .mehr || $0.waehlbar || aufnahmeLaeuft) }
    }

    /// Rechnet das Blatt (teuer: probiert jedes Angebot durch; nicht auf dem Haupt-Faden).
    public static func bauen(_ a: KameraAnpassung, _ f: KameraFaehigkeiten, aufnahmeLaeuft: Bool,
                             festeBildrate: Int?) -> KameraBlattAnsicht {
        let felder = KameraGruppe.allCases.flatMap(\.felder)
        let halten = aufnahmeLaeuft ? a.linsenIndex : nil
        let zeilen = felder.map { feld -> KameraBlattZeile in
            let frei = KameraRegel.aenderbar(feld, aufnahmeLaeuft: aufnahmeLaeuft)
            var angebote = frei ? KameraRegel.angebot(feld, a.einstellung, f, festeBildrate: festeBildrate, halten: halten) : []
            var automatisch: KameraAngebot?
            if KameraRegel.automatik(feld, a.einstellung) != nil {
                automatisch = angebote.first { KameraRegel.automatik(feld, $0.ergebnis.einstellung) == .auto }
                automatisch?.wort = KameraRegel.automatischWort
                angebote = []
            }
            return KameraBlattZeile(
                feld: feld, wert: KameraRegel.blattWort(feld, a.einstellung, f), angebote: angebote, automatisch: automatisch,
                aenderbar: frei, festGrund: KameraRegel.festGrund(feld, a, f, halten: halten, festeBildrate: festeBildrate),
                regler: KameraRegel.regler(feld: feld, a, f, halten: halten))
        }
        return KameraBlattAnsicht(kurz: KameraRegel.kurz(a.einstellung), hinweis: KameraRegel.hinweis(a, f),
                                  aufnahmeLaeuft: aufnahmeLaeuft,
                                  allesAutomatisch: KameraRegel.istAutomatisch(a.einstellung), zeilen: zeilen)
    }

    /// Billig nachführen, während ein Regler gezogen wird: Werte, Regler und Kurz-Text; die Angebote bleiben bis zum nächsten
    /// `bauen`.
    public mutating func nachfuehren(_ a: KameraAnpassung, _ f: KameraFaehigkeiten) {
        kurz = KameraRegel.kurz(a.einstellung)
        hinweis = KameraRegel.hinweis(a, f)
        allesAutomatisch = KameraRegel.istAutomatisch(a.einstellung)
        let halten = aufnahmeLaeuft ? a.linsenIndex : nil
        for i in zeilen.indices {
            let feld = zeilen[i].feld
            zeilen[i].wert = KameraRegel.blattWort(feld, a.einstellung, f)
            zeilen[i].regler = KameraRegel.regler(feld: feld, a, f, halten: halten)
            zeilen[i].automatisch?.gewaehlt = KameraRegel.automatik(feld, a.einstellung) == .auto
            for j in zeilen[i].angebote.indices {
                let ergebnis = zeilen[i].angebote[j].ergebnis.einstellung
                zeilen[i].angebote[j].gewaehlt = KameraRegel.gleicherWert(feld, ergebnis, a.einstellung)
            }
        }
    }
}

// MARK: - Regler

extension KameraRegel {
    static let automatischWort = "Automatisch"

    /// Der Wert einer Zeile im Blatt: „Automatisch“, „+0,3“, „1/50 · ISO 100“.
    static func blattWort(_ feld: KameraFeld, _ e: KameraEinstellung, _ f: KameraFaehigkeiten) -> String {
        switch automatik(feld, e) {
        case .auto?:
            return feld == .belichtung && !ohneKorrektur(e) ? korrekturWort(e.korrektur) : automatischWort
        case .fest?:
            return feld == .belichtung && !ohneKorrektur(e) ? "Gehalten \(korrekturWort(e.korrektur))" : "Gehalten"
        case .hand?, nil:
            return wort(feld, e, f)
        }
    }

    private static func ohneKorrektur(_ e: KameraEinstellung) -> Bool { korrekturWort(e.korrektur) == korrekturWort(0) }

    /// Belichtung, Fokus und Weißabgleich wieder der Kamera überlassen. Auflösung, Bildrate und Stabilisierung sind eine
    /// Entscheidung für das Video und bleiben.
    public static func allesAutomatisch(_ e: KameraEinstellung) -> KameraEinstellung {
        var neu = e
        neu.belichtung = .auto
        neu.korrektur = 0
        neu.weiss = .auto
        neu.fokus = .auto
        return neu
    }

    public static func istAutomatisch(_ e: KameraEinstellung) -> Bool {
        e.belichtung == .auto && e.weiss == .auto && e.fokus == .auto && ohneKorrektur(e)
    }

    /// Warum eine Zeile weniger kann als die Kamera: das Video hat schon Clips, oder die Aufnahme läuft über alle Linsen.
    static func festGrund(_ feld: KameraFeld, _ a: KameraAnpassung, _ f: KameraFaehigkeiten, halten: Int?,
                          festeBildrate: Int?) -> String? {
        if feld == .bildrate { return festeBildrate.map { bildrateFestGrund($0) } }
        guard halten != nil, automatik(feld, a.einstellung) != nil,
              !automatiken(feld, a.einstellung, f, halten: halten).contains(.hand),
              automatiken(feld, a.einstellung, f).contains(.hand) else { return nil }
        return "Von Hand geht nach der Aufnahme."
    }

    /// Die Regler eines Felds: bei der Belichtung die Helligkeit (solange die Kamera regelt) und, wenn die Kamera es kann, ISO und
    /// Zeit; beim Weißabgleich der Farbton, beim Fokus die Entfernung. Ein Regler, den diese Kamera nicht kann, fehlt.
    public static func regler(feld: KameraFeld, _ a: KameraAnpassung, _ f: KameraFaehigkeiten,
                              halten: Int? = nil) -> [KameraRegler] {
        let hand = automatiken(feld, a.einstellung, f, halten: halten).contains(.hand)
        let arten = KameraReglerArt.allCases.filter { art in
            guard art.feld == feld else { return false }
            return art.vonHand ? hand : a.einstellung.belichtung != .hand
        }
        return arten.compactMap { regler($0, a, f) }
    }

    /// Ein Regler, wie er jetzt steht; nil = die Kamera kann ihn nicht.
    public static func regler(_ art: KameraReglerArt, _ a: KameraAnpassung, _ f: KameraFaehigkeiten) -> KameraRegler? {
        let e = a.einstellung
        guard let b = bereich(art, a, f) else { return nil }
        let gilt = !art.vonHand || automatik(art.feld, e) == .hand
        func bauen(_ wert: String, _ anteil: Double, _ von: String, _ bis: String) -> KameraRegler {
            KameraRegler(art: art, wert: gilt ? wert : automatischWort, anteil: anteil, vonWort: von, bisWort: bis, gilt: gilt)
        }
        switch art {
        case .korrektur:
            return bauen(korrekturWort(e.korrektur), linear(e.korrektur, b), korrekturWort(b.von), korrekturWort(b.bis))
        case .verschluss:
            return bauen(verschlussWort(e.verschlussS), anteil(wert: e.verschlussS, von: b.von, bis: b.bis),
                         verschlussWort(b.von), verschlussWort(b.bis))
        case .iso:
            return bauen(isoWort(e.iso), anteil(wert: e.iso, von: b.von, bis: b.bis), isoWort(b.von), isoWort(b.bis))
        case .kelvin:
            return bauen(kelvinWort(e.kelvin), linear(e.kelvin, b), kelvinWort(b.von), kelvinWort(b.bis))
        case .fokusLage:
            return bauen(fokusWort(e.fokusLage), linear(e.fokusLage, b), "nah", "fern")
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
