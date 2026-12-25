import Foundation

// Auftrag SN: was im Film gesprochen wird, Wort für Wort und Satz für Satz, mit den Zeiten im Film. Daraus zeichnet der Schnitt den
// mitlaufenden Text, die durchgestrichenen Wörter beim Ziehen einer Kante und die roten Wörter bei „Stelle raus“. Die Wörter kommen aus
// dem Transkript der Aufnahme, deren Ton im Film liegt; gibt es keines, gibt es keinen Text.

/// Ein gesprochenes Wort an seiner Stelle.
public struct SchnittWort: Hashable, Sendable, Identifiable {
    /// Die Stelle in der Liste.
    public var id: Int
    public var text: String
    /// Das Stück, in dem es liegt.
    public var teil: Kennung
    public var drehVonMs: Int
    public var drehBisMs: Int
    public var filmVonMs: Int
    public var filmBisMs: Int
    /// false = herausgenommen (Pause, Stelle raus), im Film nicht zu hören.
    public var imFilm: Bool

    /// Danach richtet sich, auf welcher Seite einer Kante das Wort liegt.
    public var mitteDrehMs: Int { (drehVonMs + drehBisMs) / 2 }
}

/// Ein gesprochener Satz im Film.
public struct SchnittSatz: Hashable, Sendable, Identifiable {
    public var id: Int
    public var teil: Kennung
    public var text: String
    public var filmVonMs: Int
    public var filmBisMs: Int
}

/// Die Sätze des Films und welcher gerade zu hören ist.
public struct SchnittRede: Hashable, Sendable {
    /// Eine so lange Lücke trennt zwei Sätze auch ohne Punkt.
    static let satzLueckeMs = 900
    /// Ohne Satzzeichen wird ein Satz höchstens so viele Wörter lang.
    static let satzWoerter = 24

    public var saetze: [SchnittSatz]

    public init(saetze: [SchnittSatz]) { self.saetze = saetze }

    /// Der Satz an dieser Stelle: der letzte, der schon begonnen hat (davor der erste); nil ohne Sätze.
    public func satz(beiMs ms: Int) -> Int? {
        guard !saetze.isEmpty else { return nil }
        // Die Sätze stehen in der Reihenfolge des Films: halbieren statt alle ansehen (wird beim Abspielen ständig gefragt).
        var links = 0
        var rechts = saetze.count
        while links < rechts {
            let mitte = (links + rechts) / 2
            if saetze[mitte].filmVonMs <= ms { links = mitte + 1 } else { rechts = mitte }
        }
        return max(0, links - 1)
    }

    /// Aus Wörtern (Reihenfolge des Films) Sätze machen: neu nach Punkt, Frage- oder Ausrufezeichen, nach einer langen Lücke, im
    /// nächsten Stück.
    static func saetze(_ woerter: [SchnittWort]) -> [SchnittSatz] {
        var aus: [SchnittSatz] = []
        var offen: [SchnittWort] = []
        func schliessen() {
            guard let erstes = offen.first, let letztes = offen.last else { return }
            aus.append(SchnittSatz(id: aus.count, teil: erstes.teil, text: offen.map { $0.text }.joined(separator: " "),
                                   filmVonMs: erstes.filmVonMs, filmBisMs: letztes.filmBisMs))
            offen = []
        }
        for w in woerter where w.imFilm {
            if let letztes = offen.last {
                let luecke = w.filmVonMs - letztes.filmBisMs
                if letztes.teil != w.teil || luecke >= satzLueckeMs || offen.count >= satzWoerter { schliessen() }
            }
            offen.append(w)
            if let ende = w.text.last, ".!?\u{2026}".contains(ende) { schliessen() }
        }
        schliessen()
        return aus
    }
}

extension SchnittAnsicht {
    /// So weit neben einer Kante stehen die Wörter noch da, die beim Ziehen dazukommen können.
    static let redeUmgebungMs = 3_000

    /// Alle Sätze des Films.
    public var rede: SchnittRede {
        SchnittRede(saetze: SchnittRede.saetze(stuecke.flatMap { woerter(in: $0, umMs: 0) }))
    }

    /// Die Wörter eines Stücks in der Reihenfolge, auch die herausgenommenen. `mitUmgebung`: dazu die Wörter bis 3 s vor dem Anfang und
    /// nach dem Ende, so weit sich die Kante ziehen lässt.
    public func woerter(teil: Kennung, mitUmgebung: Bool = false) -> [SchnittWort] {
        guard let s = stueck(teil: teil) else { return [] }
        return woerter(in: s, umMs: mitUmgebung ? Self.redeUmgebungMs : 0)
    }

    /// Das Transkript zum Ton des Stücks und wie weit seine Zeit neben der des Drehs liegt. Nie zwei Kameras gemischt.
    private func gehoert(_ s: SchnittAnsichtStueck) -> (transkript: Transkript, umMs: Int)? {
        let stellen = (s.roh.ton.map { [$0] } ?? []) + s.roh.bild
        for stelle in stellen {
            if let t = stand.transkripte.first(where: { $0.clipId == stelle.clipId && !$0.woerter.isEmpty }) {
                return (t, s.roh.drehVonMs - stelle.vonImClipMs)
            }
        }
        for c in stand.clips where c.drehId == s.drehId {
            if let t = stand.transkripte.first(where: { $0.clipId == c.id && !$0.woerter.isEmpty }) { return (t, c.startDrehMs ?? 0) }
        }
        return nil
    }

    private func woerter(in s: SchnittAnsichtStueck, umMs: Int) -> [SchnittWort] {
        guard let (transkript, um) = gehoert(s) else { return [] }
        var von = s.roh.drehVonMs
        var bis = s.roh.drehBisMs
        if umMs > 0 {
            von -= max(0, kantenZiel(teil: s.id, seite: .anfang, umMs: umMs)?.umMs ?? 0)
            bis += max(0, kantenZiel(teil: s.id, seite: .ende, umMs: umMs)?.umMs ?? 0)
        }
        var aus: [SchnittWort] = []
        for w in transkript.woerter {
            let text = w.wort.trimmingCharacters(in: .whitespacesAndNewlines)
            let a = w.vonMs + um
            let b = max(a, w.bisMs + um)
            let mitte = (a + b) / 2
            guard !text.isEmpty, mitte >= von, mitte < bis else { continue }
            let drin = mitte >= s.roh.drehVonMs && mitte < s.roh.drehBisMs
            let weg = s.roh.auslassungen.contains { $0.vonMs <= mitte && mitte < $0.bisMs }
            aus.append(SchnittWort(
                id: aus.count, text: text, teil: s.id, drehVonMs: a, drehBisMs: b, filmVonMs: s.roh.filmMs(drehMs: a),
                filmBisMs: s.roh.filmMs(drehMs: b), imFilm: drin && !weg))
        }
        return aus
    }

    /// Fällt dieses Wort heraus, wenn die Kante um `umMs` gezogen ist (positiv = länger)?
    public func faelltRaus(_ w: SchnittWort, teil: Kennung, seite: RandSeite, umMs: Int) -> Bool {
        guard let s = stueck(teil: teil) else { return false }
        if s.roh.auslassungen.contains(where: { $0.vonMs <= w.mitteDrehMs && w.mitteDrehMs < $0.bisMs }) { return true }
        let von = s.roh.drehVonMs - (seite == .anfang ? umMs : 0)
        let bis = s.roh.drehBisMs + (seite == .ende ? umMs : 0)
        return w.mitteDrehMs < von || w.mitteDrehMs >= bis
    }

    /// Über Wörter gewischt: die Stelle von `a` bis `b` im Film (in jeder Richtung), nie über das Stück hinaus; nil, wenn sie zu kurz ist.
    /// Das Ende reicht bis an das nächste Wort, höchstens 200 ms: So bleibt kein Rest des Wortes stehen.
    public func stelle(von a: SchnittWort, bis b: SchnittWort, in liste: [SchnittWort]) -> (vonMs: Int, bisMs: Int)? {
        let erstes = a.id <= b.id ? a : b
        let letztes = a.id <= b.id ? b : a
        guard let s = stueck(teil: erstes.teil) else { return nil }
        let danach = liste.first { $0.id > letztes.id && $0.imFilm }?.filmVonMs ?? s.filmBisMs
        let von = max(erstes.filmVonMs, s.filmVonMs)
        var bis = min(max(letztes.filmBisMs, min(danach, letztes.filmBisMs + Self.kuerzesteStelleMs)), s.filmBisMs)
        if bis - von < Self.kuerzesteStelleMs { bis = min(von + Self.kuerzesteStelleMs, s.filmBisMs) }
        return bis - von >= Self.kuerzesteStelleMs ? (von, bis) : nil
    }

    /// Die herausgenommene Stelle, in der dieses Wort liegt.
    public func stelle(zu w: SchnittWort) -> SchnittStelle? {
        stellen.first { $0.teilId == w.teil && $0.drehVonMs <= w.mitteDrehMs && w.mitteDrehMs < $0.drehBisMs }
    }

    // MARK: Wie ein Stück heißt

    /// Der Name über den Werkzeugen: der eingegebene; ein Abschnitt ohne eigenen Namen heißt wie seine Szene. Ohne Plan der erste
    /// gesprochene Satz des Stücks.
    public func titel(teil: Kennung) -> String {
        guard let s = stueck(teil: teil) else { return "" }
        if ohnePlan(s) {
            if let satz = SchnittRede.saetze(woerter(in: s, umMs: 0)).first?.text { return satz }
        }
        let knoten = lage.knoten(s.teilId)
        if let eigener = knoten?.titel { return eigener }
        if let szene = knoten?.vorfahren.first.flatMap({ lage.knoten($0) }), knoten?.ebene == .abschnitt, let name = szene.titel {
            return name
        }
        return s.name.isEmpty ? (knoten?.ebenenName ?? "") : s.name
    }

    /// Was im farbigen Kreis steht: die Nummer der Szene („2.1“), ohne Plan die Stelle im Film („3“).
    public func nummer(teil: Kennung) -> String {
        guard let s = stueck(teil: teil), !ohnePlan(s), let k = lage.knoten(s.teilId) else {
            return stuecke.firstIndex { $0.id == teil }.map { String($0 + 1) } ?? ""
        }
        guard k.ebene == .abschnitt, let szene = k.vorfahren.first.flatMap({ lage.knoten($0) }) else { return k.kurzname }
        return szene.kurzname
    }

    /// Der Buchstabe des Abschnitts im weißen Kreis („b“); nil, wenn das Stück eine ganze Szene ist.
    public func buchstabe(teil: Kennung) -> String? {
        guard let s = stueck(teil: teil), !ohnePlan(s) else { return nil }
        return lage.knoten(s.teilId)?.buchstabe
    }

    /// Was klein auf dem Stück im Streifen steht: „2.1 b“, ohne Plan „3“.
    public func schild(teil: Kennung) -> String {
        [nummer(teil: teil), buchstabe(teil: teil) ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Die Farbe des Kapitels, in dem das Stück liegt (1 bis 5).
    public func farbe(teil: Kennung) -> Int {
        guard let s = stueck(teil: teil) else { return 1 }
        return stand.plan.abschnitte.first { $0.id == s.abschnittId }?.farbe ?? 1
    }

    private func ohnePlan(_ s: SchnittAnsichtStueck) -> Bool {
        s.abschnittId == OhnePlanDrehen.kapitelId(video: stand.video.id)
    }

    /// Warum man einen Take lieber nicht nimmt („Satz nicht zu Ende“); nil, wenn er ganz ist.
    public func takeHinweis(_ zeile: SchnittTakeZeile) -> String? {
        guard let id = zeile.takeId, let take = lage.take(id) else { return nil }
        return DrehTakes.hinweis(take, lage: lage)
    }
}

/// Wörter in Zeilen: Die App misst nur, wie breit jedes Wort ist; wo es steht und welches ein Finger trifft, sagt der Kern.
public struct WortUmbruch: Hashable, Sendable {
    public let plaetze: [BildRechteck]
    /// In welcher Zeile jedes Wort steht.
    public let zeilen: [Int]
    public let zeilenHoehe: Double
    public var zeilenZahl: Int { (zeilen.last ?? -1) + 1 }
    public var hoehe: Double { Double(zeilenZahl) * zeilenHoehe }

    public init(breiten: [Double], leer: Double, platz: Double, zeile: Double) {
        var orte: [BildRechteck] = []
        var nummern: [Int] = []
        var x = 0.0
        var nummer = 0
        for roh in breiten {
            let b = min(roh, max(0, platz))
            if x > 0, x + b > platz {
                nummer += 1
                x = 0
            }
            orte.append(BildRechteck(x: x, y: Double(nummer) * zeile, breite: b, hoehe: zeile))
            nummern.append(nummer)
            x += b + leer
        }
        plaetze = orte
        zeilen = nummern
        zeilenHoehe = zeile
    }

    /// So viele ganze Zeilen passen in diese Höhe.
    public func passen(platz: Double) -> Int {
        zeilenHoehe > 0 ? max(1, Int((platz / zeilenHoehe + 0.001).rounded(.down))) : 1
    }

    /// Passt nicht alles hin, zählen die Zeilen von diesem Wort `bis` zu jenem: die erste, die zu sehen ist. Eine Zeile davor bleibt nur
    /// stehen, wenn danach noch alle hinpassen.
    public func ersteZeile(um wort: Int?, bis: Int? = nil, platz: Double) -> Int {
        let passen = passen(platz: platz)
        guard passen < zeilenZahl, let wort, zeilen.indices.contains(wort) else { return 0 }
        let erste = zeilen[wort]
        let letzte = bis.flatMap { zeilen.indices.contains($0) ? zeilen[$0] : nil } ?? erste
        let davor = letzte - erste + 2 <= passen ? 1 : 0
        return min(max(0, erste - davor), zeilenZahl - passen)
    }

    /// Das Wort unter dem Finger: in seiner Zeile das nächste. Über der ersten Zeile zählt die erste, darunter die letzte.
    public func treffer(x: Double, y: Double) -> Int? {
        guard zeilenHoehe > 0, zeilenZahl > 0 else { return nil }
        let zeile = min(max(Int((y / zeilenHoehe).rounded(.down)), 0), zeilenZahl - 1)
        var beste: (Int, Double)?
        for (i, p) in plaetze.enumerated() where zeilen[i] == zeile {
            let weg = max(p.x - x, x - p.rechts, 0)
            if weg < beste?.1 ?? .infinity { beste = (i, weg) }
        }
        return beste?.0
    }
}
