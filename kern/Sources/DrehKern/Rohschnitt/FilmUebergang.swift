import Foundation

// Auftrag SN: Blende und Über Schwarz, Lautstärke je Stück. Alle Zahlen dafür stehen hier; Spieler und „Film sichern“ legen nur ab.
// - Ein Übergang ändert die Länge des Films nie. Seine Dauer liegt je zur Hälfte vor und hinter dem Schnitt.
// - Blende: Unter dem Film liegt eine zweite Bild-Spur (`blendSpur`): vor dem Schnitt schon das neue Stück, danach noch das alte. Die
//   obere Spur wird bis zum Schnitt halb durchsichtig und danach wieder voll. Hat die Datei dort nichts mehr, steht ihr letztes Bild.
// - Über Schwarz: Es gibt keine zweite Spur, die obere geht ganz auf und wieder zu.

/// Ein sichtbarer Übergang im Film, an dem Schnitt bei `beiMs`.
public struct FilmUebergang: Hashable, Sendable {
    public var beiMs: Int
    public var art: UebergangArt
    /// Die ganze Dauer, beide Seiten zusammen.
    public var dauerMs: Int

    public init(beiMs: Int, art: UebergangArt, dauerMs: Int? = nil) {
        self.beiMs = beiMs
        self.art = art
        self.dauerMs = dauerMs ?? art.vorgabeMs
    }
}

/// Eine Blende im Film: von `vonMs` bis `bisMs` geht der Wert (Deckkraft oder Lautstärke) gleichmäßig von `vonWert` zu `bisWert`.
public struct FilmBlende: Hashable, Sendable {
    public var vonMs: Int
    public var bisMs: Int
    public var vonWert: Double
    public var bisWert: Double

    public init(vonMs: Int, bisMs: Int, vonWert: Double, bisWert: Double) {
        self.vonMs = vonMs
        self.bisMs = bisMs
        self.vonWert = vonWert
        self.bisWert = bisWert
    }

    func wert(beiMs ms: Int) -> Double {
        guard bisMs > vonMs else { return bisWert }
        return vonWert + (bisWert - vonWert) * Double(ms - vonMs) / Double(bisMs - vonMs)
    }
}

extension Film {
    /// So lange blendet das Bild vor einem Schnitt „Über Schwarz“ ab und danach wieder auf (je Seite), wenn keine Dauer gewählt ist.
    public static let blendeMs = 400
    /// Bei einer Blende wird der Ton nur so kurz leiser (je Seite): kein Wort geht verloren, und der Schnitt knackt nicht.
    static let tonBlendeMs = 80

    /// Ein Übergang, wie er wirklich wirkt: je Seite höchstens das halbe Stück.
    struct Wirkung {
        var art: UebergangArt
        var schnittMs: Int
        var ab: Int
        var auf: Int
        /// Index des letzten Teils vor und des ersten nach dem Schnitt.
        var vorher: Int
        var danach: Int
    }

    var wirkungen: [Wirkung] {
        var gesehen = Set<Int>()
        var aus: [Wirkung] = []
        for u in uebergaenge.sorted(by: { $0.beiMs < $1.beiMs }) where u.art != .schnitt && u.beiMs > 0 && u.beiMs < dauerMs {
            guard gesehen.insert(u.beiMs).inserted,
                  let vorher = stuecke.lastIndex(where: { $0.filmBisMs == u.beiMs }),
                  let danach = stuecke.firstIndex(where: { $0.filmVonMs == u.beiMs }) else { continue }
            let ab = min(u.dauerMs / 2, laenge(vorher, richtung: -1) / 2)
            let auf = min(u.dauerMs / 2, laenge(danach, richtung: 1) / 2)
            guard ab > 0, auf > 0 else { continue }
            aus.append(Wirkung(art: u.art, schnittMs: u.beiMs, ab: ab, auf: auf, vorher: vorher, danach: danach))
        }
        return aus
    }

    /// Die Länge des ganzen Stücks ab Index `i`: Eine Pause raus oder ein Wechsel der Kamera teilt es im Film, bleibt aber ein Stück.
    private func laenge(_ i: Int, richtung: Int) -> Int {
        var summe = 0
        var k = i
        while stuecke.indices.contains(k), stuecke[k].id == stuecke[i].id {
            summe += stuecke[k].dauerMs
            k += richtung
        }
        return summe
    }

    /// Die Deckkraft des Films an allen Übergängen, nach Lage: Über Schwarz 1 → 0 → 1, Blende 1 → 0,5 → 1 (darunter `blendSpur`).
    public var blenden: [FilmBlende] {
        wirkungen.flatMap { w -> [FilmBlende] in
            let mitte = w.art == .blende ? 0.5 : 0
            return [FilmBlende(vonMs: w.schnittMs - w.ab, bisMs: w.schnittMs, vonWert: 1, bisWert: mitte),
                    FilmBlende(vonMs: w.schnittMs, bisMs: w.schnittMs + w.auf, vonWert: mitte, bisWert: 1)]
        }
    }

    /// Wie deckend der Film an einer Stelle ist (1 = voll).
    public func deckkraft(beiMs ms: Int) -> Double {
        blenden.first { ms >= $0.vonMs && ms < $0.bisMs }?.wert(beiMs: ms) ?? 1
    }

    /// Die Lautstärke des ganzen Films (0…1): lückenlos von 0 bis zum Ende, Lautstärke je Stück mal Übergänge. Leer = überall
    /// voll, dann braucht es keinen Regler.
    public var tonRampen: [FilmBlende] {
        let leiser = wirkungen.flatMap { w -> [FilmBlende] in
            let ab = w.art == .blende ? min(w.ab, Self.tonBlendeMs) : w.ab
            let auf = w.art == .blende ? min(w.auf, Self.tonBlendeMs) : w.auf
            return [FilmBlende(vonMs: w.schnittMs - ab, bisMs: w.schnittMs, vonWert: 1, bisWert: 0),
                    FilmBlende(vonMs: w.schnittMs, bisMs: w.schnittMs + auf, vonWert: 0, bisWert: 1)]
        }
        guard !leiser.isEmpty || stuecke.contains(where: { $0.lautstaerke < 100 }) else { return [] }
        var kanten = Set([0, dauerMs])
        for b in leiser { kanten.formUnion([b.vonMs, b.bisMs]) }
        for s in stuecke { kanten.formUnion([s.filmVonMs, s.filmBisMs]) }
        let zeiten = kanten.filter { $0 >= 0 && $0 <= dauerMs }.sorted()
        var aus: [FilmBlende] = []
        for (von, bis) in zip(zeiten, zeiten.dropFirst()) {
            let laut = Double(stuecke.first { $0.filmVonMs <= von && $0.filmBisMs >= bis }?.lautstaerke ?? 100) / 100
            let blende = leiser.first { $0.vonMs <= von && $0.bisMs >= bis }
            let neu = FilmBlende(vonMs: von, bisMs: bis, vonWert: laut * (blende?.wert(beiMs: von) ?? 1),
                                 bisWert: laut * (blende?.wert(beiMs: bis) ?? 1))
            // Gleichbleibendes zusammenfassen: Ein Film mit vielen Schnitten braucht nicht für jeden einen Eintrag.
            if let letzte = aus.last, letzte.vonWert == letzte.bisWert, neu.vonWert == neu.bisWert, letzte.bisWert == neu.vonWert {
                aus[aus.count - 1].bisMs = bis
            } else {
                aus.append(neu)
            }
        }
        return aus
    }

    /// Die zweite Bild-Spur unter dem Film: nur an Blenden etwas, sonst leer. Leer als Liste = keine Blende. Am Ende steht nie eine
    /// leere Stelle (AVFoundation nimmt sie dort nicht an).
    public func blendSpur(dateiMs: [String: Int]) -> [SpurTeil] {
        var teile: [SpurTeil] = []
        var stand = 0
        func lege(_ neu: [SpurTeil]) {
            guard let erstes = neu.first, let letztes = neu.last else { return }
            if erstes.anMs > stand { teile.append(.leer(anMs: stand, dauerMs: erstes.anMs - stand)) }
            teile += neu
            stand = letztes.anMs + letztes.dauerMs
        }
        for w in wirkungen where w.art == .blende {
            if let neu = stuecke[w.danach].bild, let datei = dateiMs[neu.dateiname] {
                lege(Self.mitStandbild(neu.dateiname, vonMs: neu.vonMs - w.ab, dauerMs: w.ab, anMs: w.schnittMs - w.ab, dateiMs: datei))
            }
            if let alt = stuecke[w.vorher].bild, let datei = dateiMs[alt.dateiname] {
                lege(Self.mitStandbild(alt.dateiname, vonMs: alt.bisMs, dauerMs: w.auf, anMs: w.schnittMs, dateiMs: datei))
            }
        }
        return teile
    }

    /// Länge eines Standbilds in der Datei: ein Bild bei 25 Bildern je Sekunde.
    static let einBildMs = 40

    /// `dauerMs` lang Bilder ab `vonMs`; was vor dem Anfang oder hinter dem Ende der Datei läge, ist ihr erstes oder letztes Bild.
    private static func mitStandbild(_ name: String, vonMs: Int, dauerMs: Int, anMs: Int, dateiMs: Int) -> [SpurTeil] {
        guard dateiMs > 0, dauerMs > 0 else { return [] }
        let bild = min(einBildMs, dateiMs)
        let vorn = min(max(0, -vonMs), dauerMs)
        let hinten = min(max(0, vonMs + dauerMs - dateiMs), dauerMs)
        let mitte = dauerMs - vorn - hinten
        var aus: [SpurTeil] = []
        if vorn > 0 { aus.append(.standbild(DateiStelle(dateiname: name, vonMs: 0, bisMs: bild), anMs: anMs, dauerMs: vorn)) }
        if mitte > 0 {
            aus.append(.datei(DateiStelle(dateiname: name, vonMs: vonMs + vorn, bisMs: vonMs + vorn + mitte), anMs: anMs + vorn))
        }
        if hinten > 0 {
            aus.append(.standbild(DateiStelle(dateiname: name, vonMs: dateiMs - bild, bisMs: dateiMs), anMs: anMs + dauerMs - hinten,
                                  dauerMs: hinten))
        }
        return aus
    }
}
