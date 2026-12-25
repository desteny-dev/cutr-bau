import Foundation

// Auftrag SN: die Schnitt-Fläche (groß der Film, darunter die Timeline). Was angetippt ist (`SchnittAuswahl`), welche
// Möglichkeiten es dafür gibt (`moeglichkeiten`), die Schnittstellen zwischen zwei Stücken (`naehte`), wohin eine gezogene Kante
// einrastet (`rastpunkte`, `einrasten`), welches Bild an einer Stelle oder Kante zu sehen ist (`bild`, `kantenBild`) und der
// Maßstab der Timeline (`SchnittMassstab`). Die Seite hält Auswahl und Maßstab nur und zeichnet; gerechnet wird hier.

/// Die Wirkung einer gezogenen Kante (`SchnittAnsicht.kantenZiel`).
public struct KantenZiel: Hashable, Sendable {
    public enum Art: Hashable, Sendable {
        /// Dynamischer Dreh: neue Grenzen des Takes (Dreh-Zeit).
        case take(takeId: Kennung, vonMs: Int, bisMs: Int)
        /// Sonst: die Verschiebungen der Korrektur `schnitt`.
        case korrektur(anfangMs: Int, endeMs: Int)
        /// Auftrag SN: Der Teil ist getrennt; Anfang und Ende dieses Stücks (Dreh-Zeit).
        case stueck(vonMs: Int, bisMs: Int)
    }

    /// Die Verschiebung, die wirkt (positiv = länger); 0 = nichts ändert sich.
    public var umMs: Int
    public var art: Art
}

/// Was auf der Schnitt-Fläche angetippt ist.
public enum SchnittAuswahl: Hashable, Sendable {
    /// Nichts: abspielen, Film sichern.
    case nichts
    /// Ein Stück (`SchnittAnsichtStueck.id`).
    case stueck(Kennung)
    /// Die Schnittstelle vor dem Stück dieses Teils (der Übergang gehört zum Anfang des Stücks).
    case schnittstelle(Kennung)
    /// Eine Pause (Stille) in einem Stück: Teil und Beginn in Dreh-Zeit (bleibt beim Umschalten raus/bleibt dieselbe).
    case pause(teil: Kennung, drehVonMs: Int)

    /// Nach einer Änderung am Film: bleibt, wenn es das Gewählte noch gibt; sonst nichts.
    public func angepasst(an a: SchnittAnsicht) -> SchnittAuswahl {
        switch self {
        case .nichts:
            return .nichts
        case .stueck(let teil):
            return a.stueck(teil: teil) == nil ? .nichts : self
        case .schnittstelle(let teil):
            return a.naehte.contains { $0.teilId == teil } ? self : .nichts
        case .pause(let teil, let von):
            return a.pause(teil: teil, drehVonMs: von) == nil ? .nichts : self
        }
    }

    /// Auftrag SL: Was nach einem Tipp gewählt ist. Ein Tipp auf etwas (`ziel`) wählt es – auch wenn es schon gewählt ist, bleibt
    /// es gewählt (früher hob der zweite Tipp die Wahl auf; ein Griff am Bildschirmrand, der ein Tipp aufs Stück wurde, ließ sie
    /// so verschwinden). Ein Tipp ins Leere (`ziel` nil) hebt die Wahl auf. Schieben und Zoomen sind kein Tipp: Sie ändern die
    /// Wahl nie.
    public func nachTipp(auf ziel: SchnittAuswahl?) -> SchnittAuswahl {
        ziel ?? .nichts
    }

    /// Das gewählte Stück selbst; nil bei allem anderen.
    public var stueck: Kennung? {
        if case .stueck(let teil) = self { return teil }
        return nil
    }

    /// Der Teil des gewählten Stücks (auch bei Schnittstelle und Pause: das Stück, zu dem sie gehören).
    public var teil: Kennung? {
        switch self {
        case .nichts: return nil
        case .stueck(let t), .schnittstelle(let t), .pause(let t, _): return t
        }
    }
}

/// Eine Möglichkeit für das Gewählte (ein Symbol in der Leiste unter der Timeline).
public enum SchnittMoeglichkeit: Hashable, Sendable {
    case abspielen
    /// „Film sichern“: steht nicht in der Leiste, sondern immer oben rechts neben Dreh | Schnitt (Auftrag SI); hier nur Symbol
    /// und Wort.
    case sichern
    /// Anderen Take nehmen (Blatt mit Bildern, Liste | Raster).
    case takes
    /// Eine Stelle herausnehmen (zwei Griffe auf der Timeline).
    case raus
    /// Kamera wechseln (nur mit mehr als einer Kamera mit Bild).
    case kamera
    /// Den Take bewerten (nur dynamische Drehs).
    case bewerten
    /// Übergang an der Schnittstelle.
    case uebergang(UebergangArt)
    /// Diese Pause raus oder bleibt.
    case pause
    /// Alle Pausen im Film mit einem Tipp (raus oder bleibt).
    case stilleUeberall

    /// Das Symbol (SF Symbols).
    public var symbol: String {
        switch self {
        case .abspielen: return "play.fill"
        case .sichern: return "square.and.arrow.down"
        case .takes: return "square.stack"
        case .raus: return "scissors"
        case .kamera: return "video"
        case .bewerten: return "star"
        case .uebergang(let art): return art.symbol
        case .pause: return "waveform"
        case .stilleUeberall: return "waveform.badge.minus"
        }
    }

    /// Das Wort dazu (kurz unter dem Symbol und für VoiceOver).
    public var wort: String {
        switch self {
        case .abspielen: return "Abspielen"
        case .sichern: return "Film sichern"
        case .takes: return "Take"
        case .raus: return "Stelle raus"
        case .kamera: return "Kamera"
        case .bewerten: return "Bewerten"
        case .uebergang(let art): return art.wort
        case .pause: return "Pause"
        case .stilleUeberall: return "Alle Pausen"
        }
    }
}

/// Die Schnittstelle zwischen zwei Stücken: vor dem Stück `teilId`, an `filmMs`.
public struct SchnittNaht: Hashable, Sendable, Identifiable {
    public var id: Kennung { teilId }
    /// Die Kennung des Stücks (`SchnittAnsichtStueck.id`).
    public var teilId: Kennung
    /// Das Stück davor.
    public var vorherTeilId: Kennung
    public var filmMs: Int
    public var art: UebergangArt
}

/// Ein Bild aus einer Datei auf dem iPhone: Dateiname und Stelle darin (ms).
public struct SchnittBild: Hashable, Sendable {
    public var dateiname: String
    public var ms: Int

    public init(dateiname: String, ms: Int) {
        self.dateiname = dateiname
        self.ms = ms
    }
}

/// Eine Stelle für ein Vorschaubild auf der Timeline: wo im Film, wie breit (ms) und welches Bild (nil = die Aufnahme fehlt).
public struct FilmBildStelle: Hashable, Sendable, Identifiable {
    public var id: Int { filmMs }
    public var filmMs: Int
    public var dauerMs: Int
    public var bild: SchnittBild?
}

extension Film {
    /// Das Bild an einer Stelle des Films; nil ohne Stück oder ohne Datei.
    public func bild(beiMs ms: Int) -> SchnittBild? {
        guard let p = position(beiMs: ms), let name = stuecke[p.stueck].bild?.dateiname, let dateiMs = p.dateiMs else { return nil }
        return SchnittBild(dateiname: name, ms: dateiMs)
    }

    /// Die Vorschaubilder der Timeline: je Stück ab seinem Anfang alle `abstandMs` eins (das letzte bis zum Ende des Stücks),
    /// das Bild jeweils aus der Mitte seiner Strecke.
    /// - Parameter sicht: nur Bilder, die in diese Strecke des Films reichen; nil = alle.
    public func bildStellen(abstandMs: Int, sicht: Range<Int>? = nil) -> [FilmBildStelle] {
        let schritt = max(abstandMs, 100)
        var aus: [FilmBildStelle] = []
        for s in stuecke where s.dauerMs > 0 {
            var von = s.filmVonMs
            var ende = s.filmBisMs
            if let sicht {
                guard s.filmBisMs > sicht.lowerBound, s.filmVonMs < sicht.upperBound else { continue }
                von += max(0, sicht.lowerBound - von) / schritt * schritt
                ende = min(ende, sicht.upperBound)
            }
            while von < ende {
                let bis = min(von + schritt, s.filmBisMs)
                let mitte = von + (bis - von) / 2
                let bild = s.bild.map { SchnittBild(dateiname: $0.dateiname, ms: min($0.vonMs + mitte - s.filmVonMs, $0.bisMs)) }
                aus.append(FilmBildStelle(filmMs: von, dauerMs: bis - von, bild: bild))
                von = bis
            }
        }
        return aus
    }
}

extension SchnittAnsicht {
    /// Die Schnittstellen zwischen zwei Stücken, in Reihenfolge.
    public var naehte: [SchnittNaht] {
        guard stuecke.count > 1 else { return [] }
        return (1..<stuecke.count).map { i in
            SchnittNaht(teilId: stuecke[i].id, vorherTeilId: stuecke[i - 1].id, filmMs: stuecke[i].filmVonMs,
                        art: stuecke[i].uebergang)
        }
    }

    /// Eine Pause nach Teil und Beginn in Dreh-Zeit (raus oder bleibt).
    public func pause(teil: Kennung, drehVonMs: Int) -> SchnittPause? {
        pausen.first { $0.teilId == teil && $0.drehVonMs == drehVonMs }
    }

    /// Die Kameras an einer Stelle des Stücks, die ein Bild haben (zur Wahl; leer oder eine = keine Wahl).
    public func kamerasMitBild(teil: Kennung, filmMs: Int? = nil) -> [KameraWahl] {
        kameras(teil: teil, filmMs: filmMs).filter { $0.hatBild }
    }

    /// Was es für das Gewählte gibt, in dieser Reihenfolge. Nichts gewählt: abspielen, mehr nicht. „Film sichern“ steht immer
    /// oben rechts (Auftrag SI), auch wenn ein Stück gewählt ist.
    public func moeglichkeiten(_ auswahl: SchnittAuswahl, zeigerMs: Int? = nil) -> [SchnittMoeglichkeit] {
        switch auswahl.angepasst(an: self) {
        case .nichts:
            return [.abspielen]
        case .stueck(let teil):
            guard let s = stueck(teil: teil) else { return [] }
            var aus: [SchnittMoeglichkeit] = []
            if takes(teil: teil).count > 1 { aus.append(.takes) }
            aus.append(.raus)
            if kamerasMitBild(teil: teil, filmMs: zeigerMs).count > 1 { aus.append(.kamera) }
            if s.dynamisch, s.takeId != nil { aus.append(.bewerten) }
            return aus
        case .schnittstelle:
            return UebergangArt.angeboten.map { .uebergang($0) }
        case .pause(let teil, let von):
            // Stille aus: die Pausen stehen da, einzeln umschalten geht nicht (nur alle wieder heraus).
            guard let p = pause(teil: teil, drehVonMs: von), p.raus || p.korrekturId != nil else { return [.stilleUeberall] }
            return [.pause, .stilleUeberall]
        }
    }

    /// Wohin eine gezogene Kante einrastet (Verschiebungen wie bei `kante`, positiv = länger), sortiert, mit 0 (wo sie jetzt
    /// ist). Dynamisch oder getrennt: die erkannten Grenzen des Takes und Anfang und Ende jeder Sprechstelle des Drehs in der Nähe
    /// (so rastet die Kante an Wort- und Pausengrenzen); sonst die Schritte der Korrektur (0,5 s).
    public func rastpunkte(teil: Kennung, seite: RandSeite) -> [Int] {
        guard let s = stueck(teil: teil) else { return [0] }
        var punkte: Set<Int> = [0]
        let take = s.dynamisch ? s.takeId.flatMap { lage.take($0) } : nil
        if s.roh.eigenes.getrennt || take != nil {
            let vonMs = s.roh.eigenes.getrennt ? s.roh.drehVonMs : take?.vonMs ?? s.roh.drehVonMs
            let bisMs = s.roh.eigenes.getrennt ? s.roh.drehBisMs : take?.bisMs ?? s.roh.drehBisMs
            let rand = seite == .anfang ? vonMs : bisMs
            func um(_ drehMs: Int) -> Int { seite == .anfang ? rand - drehMs : drehMs - rand }
            var stellen: [Int] = []
            if let id = s.takeId, let e = lage.erkanntJe[id] { stellen.append(seite == .anfang ? e.vonMs : e.bisMs) }
            var sprechen = stand.sprechstellen.filter { $0.drehId == s.drehId }
            for t in stand.transkripte {
                guard let c = stand.clips.first(where: { $0.id == t.clipId && $0.drehId == s.drehId }) else { continue }
                sprechen += Auslassungen.sprechstellen(t, drehId: s.drehId, startDrehMs: c.startDrehMs ?? 0)
            }
            for p in sprechen { stellen += [p.vonMs, p.bisMs] }
            for p in pausen where p.drehId == s.drehId { stellen += [p.drehVonMs, p.drehBisMs] }
            for d in stellen where abs(d - rand) <= Self.rastFensterMs {
                let u = um(d)
                if kantenZiel(teil: teil, seite: seite, umMs: u)?.umMs == u { punkte.insert(u) }
            }
        } else {
            let schritt = SchnittDokument.schrittMs
            let grenze = SchnittDokument.verschiebungMaxMs
            for k in stride(from: -2 * grenze, through: 2 * grenze, by: schritt) {
                if let z = kantenZiel(teil: teil, seite: seite, umMs: k), z.umMs == k { punkte.insert(k) }
            }
        }
        return punkte.sorted()
    }

    /// So weit um die Kante herum werden Rastpunkte gesucht (Dreh-Zeit).
    public static let rastFensterMs = 6_000

    /// Eine gezogene Verschiebung einrasten: liegt ein Rastpunkt näher als `fangMs`, gilt er (und wird zurückgegeben);
    /// sonst bleibt die Verschiebung frei.
    public static func einrasten(_ umMs: Int, an punkte: [Int], fangMs: Int) -> (umMs: Int, rast: Int?) {
        guard let naechster = punkte.min(by: { abs($0 - umMs) < abs($1 - umMs) }), abs(naechster - umMs) <= fangMs else {
            return (umMs, nil)
        }
        return (naechster, naechster)
    }

    /// Aus einer Bewegung auf der Timeline (ms, nach rechts positiv) die Verschiebung der Kante (positiv = länger).
    public static func kantenUm(seite: RandSeite, bewegungMs: Int) -> Int {
        seite == .anfang ? -bewegungMs : bewegungMs
    }

    /// Das Bild genau an der Kante, wenn man sie um `umMs` zieht (wie `kantenZiel`): am Anfang das erste Bild, am Ende das
    /// letzte vor der Kante. Die Stelle im Clip folgt der Dreh-Zeit der Kamera, die dort zu sehen ist (über das Stück hinaus die
    /// erste oder letzte Strecke). nil ohne Stück, ohne Bild oder ohne Datei auf dem iPhone.
    public func kantenBild(teil: Kennung, seite: RandSeite, umMs: Int) -> SchnittBild? {
        guard let s = stueck(teil: teil), let z = kantenZiel(teil: teil, seite: seite, umMs: umMs) else { return nil }
        let r = s.roh
        let drehMs = seite == .anfang ? r.drehVonMs - z.umMs : r.drehBisMs + z.umMs - Self.bildVorKanteMs
        let strecken = r.kameraStrecken
        let strecke = strecken.first { drehMs >= $0.vonMs && drehMs < $0.bisMs }
            ?? (drehMs < r.drehVonMs ? strecken.first : strecken.last)
        let stelle: StelleImClip
        let bezugMs: Int
        if let st = strecke, let b = st.bild {
            stelle = b
            bezugMs = st.vonMs
        } else if let b = r.bild.first {
            stelle = b
            bezugMs = r.drehVonMs
        } else {
            return nil
        }
        guard let clip = stand.clips.first(where: { $0.id == stelle.clipId }),
              let name = BauPlan.dateiname(clip, vorhanden: stand.vorhandeneDateien) else { return nil }
        let imClip = min(max(stelle.vonImClipMs + drehMs - bezugMs, 0), max(clip.dauerMs - 1, 0))
        return SchnittBild(dateiname: name, ms: imClip)
    }

    /// Das letzte Bild vor dem Ende: so weit vor der Kante (ein Bild bei 30 Bildern je Sekunde).
    public static let bildVorKanteMs = 33

    /// Das Bild zu einem Take in der Take-Wahl: die Mitte des Takes in der Aufnahme der Regie; nil, wenn sie nicht auf diesem
    /// iPhone liegt.
    public func takeBild(teil stueck: Kennung, drehId: Kennung, nummer: Int) -> SchnittBild? {
        let teil = teilId(stueck)
        let liste = teilErgebnisse[teil]?.takes ?? TakeAbleitung.teile(stand.drehs, teilIds: [teil]).first?.takes ?? []
        guard let take = liste.first(where: { $0.drehId == drehId && $0.nummer == nummer }),
              let dreh = stand.drehs.first(where: { $0.dreh.id == drehId }),
              let stelle = TakeWiedergabe.stelle(take: take, dreh: dreh, clips: stand.clips,
                                                 vorhandeneDateien: stand.vorhandeneDateien) else { return nil }
        return SchnittBild(dateiname: stelle.dateiname, ms: (stelle.vonMs + stelle.bisMs) / 2)
    }
}

/// Der Maßstab der Timeline: wie viele Punkte eine Sekunde breit ist. Zwei Finger zoomen um die Mitte (der Zeiger bleibt).
public struct SchnittMassstab: Hashable, Sendable {
    /// Auftrag TL: So klein passt auch ein langer Film ganz auf den Bildschirm (400 Punkte = gut eine Stunde).
    public static let kleinst = 0.1
    /// Weiter heraus beginnt die Timeline nie von selbst: eine Minute auf 400 Punkten (`soll_1`), damit die Namen lesbar sind.
    public static let startKleinst = 400.0 / 60
    public static let groesst = 600.0
    public static let anfang = 48.0

    public let punkteJeSekunde: Double

    public init(punkteJeSekunde: Double = SchnittMassstab.anfang) {
        self.punkteJeSekunde = min(max(punkteJeSekunde, Self.kleinst), Self.groesst)
    }

    public func punkte(ms: Int) -> Double { Double(ms) * punkteJeSekunde / 1_000 }

    public func ms(punkte: Double) -> Int { Int((punkte * 1_000 / punkteJeSekunde).rounded()) }

    /// Gezoomt um `faktor` (zwei Finger: größer als 1 = näher heran), in den Grenzen.
    public func gezoomt(_ faktor: Double) -> SchnittMassstab {
        SchnittMassstab(punkteJeSekunde: punkteJeSekunde * max(faktor, 0.01))
    }

    /// So nah fängt ein Rastpunkt die Kante (etwa 12 Punkte auf dem Bildschirm), in ms.
    public var fangMs: Int { ms(punkte: 12) }

    /// Abstand der Vorschaubilder (ms): ein Bild ist etwa `bildBreite` Punkte breit. Feste Stufen, damit beim Zoomen nicht bei
    /// jeder kleinen Bewegung neue Bilder gebraucht werden.
    public func bildAbstandMs(bildBreite: Double) -> Int {
        let wunsch = ms(punkte: bildBreite)
        return Self.bildStufen.first { $0 >= wunsch } ?? Self.bildStufen[Self.bildStufen.count - 1]
    }

    public static let bildStufen = [100, 250, 500, 1_000, 2_000, 4_000, 8_000, 16_000, 32_000, 64_000, 128_000, 256_000, 512_000]
}
