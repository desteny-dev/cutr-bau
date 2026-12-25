import Foundation

// Auftrag DA09, Konzept DA 4.5 und 4.6: die Take-Vorschau mit eigener Timeline und die Kamera-Zeile. Der Kern sagt, wie weit
// ein Griff gezogen werden darf (Stopp am Nachbarn, mindestens eine Sekunde), was die kleine Timeline zeigt (dieser Take, freie
// Aufnahme, Nachbar-Takes, Prüf-Stücke), welche Wörter wann gehört wurden und welche Kamera für den Take gilt.
// Alle Zeiten sind Dreh-Zeit (ms ab Start des Drehs).

/// Ein gehörtes Wort an seiner Zeit (Dreh-Zeit).
public struct GehoertesWort: Hashable, Sendable {
    public var text: String
    public var vonMs: Int
    public var bisMs: Int
    /// Das Wort liegt im Take (seine Mitte zwischen den Griffen). Ein Wort außerhalb ist das, was beim Ziehen dazukäme.
    public var drin: Bool

    public var mitteMs: Int { (vonMs + bisMs) / 2 }
}

/// Der Ausschnitt der langen Aufnahme, den die kleine Timeline zeigt.
public struct VorschauFenster: Hashable, Sendable {
    public var vonMs: Int
    public var bisMs: Int

    public var dauerMs: Int { bisMs - vonMs }
}

/// Die beiden Griffe eines Takes: wo sie stehen, wie weit sie gezogen werden dürfen und ob schon gezogen wurde.
public struct VorschauGriffe: Hashable, Sendable {
    /// Wo die Griffe jetzt stehen (die Grenzen, die gelten).
    public var vonMs: Int
    public var bisMs: Int
    /// Was die App ursprünglich erkannt hat.
    public var erkanntVonMs: Int
    public var erkanntBisMs: Int
    /// So weit darf der linke Griff nach links und der rechte nach rechts (Ende des Takes davor oder Beginn der Aufnahme; Beginn des
    /// Takes danach oder Ende der Aufnahme). Prüf-Stücke und Stille halten nicht auf.
    public var freiVonMs: Int
    public var freiBisMs: Int

    /// Der Take muss mindestens so lang bleiben.
    public static let kuerzesteMs = Belegung.kuerzesteSpanneMs

    /// „Zurück auf erkannt“ erscheint, sobald die Grenzen von dem abweichen, was die App fand.
    public var geaendert: Bool { vonMs != erkanntVonMs || bisMs != erkanntBisMs }

    /// Wohin der linke Griff gezogen werden darf, wenn der Finger bei `ms` ist: höchstens bis eine Sekunde vor den rechten Griff,
    /// höchstens bis zum Nachbarn.
    public func linkerGriff(_ ms: Int) -> Int {
        max(freiVonMs, min(ms, bisMs - Self.kuerzesteMs))
    }

    /// Dasselbe für den rechten Griff.
    public func rechterGriff(_ ms: Int) -> Int {
        min(freiBisMs, max(ms, vonMs + Self.kuerzesteMs))
    }
}

/// Was ein Streifen der kleinen Timeline ist.
public enum VorschauStreifenArt: String, Hashable, Sendable, CaseIterable {
    /// Dieser Take (`####`).
    case dieser
    /// Freie Aufnahme: Stille oder „Sonst gesagt“ (`....`). Dorthin kann gezogen werden.
    case frei
    /// Ein Nachbar-Take (`[Take 2]`, `[1.1 b]`). Dort stoppt der Griff.
    case nachbar
    /// Ein Prüf-Stück (offen, „Bitte prüfen“).
    case pruefen
}

/// Ein Streifen der kleinen Timeline (immer ganz im Fenster).
public struct VorschauStreifen: Hashable, Sendable {
    public var art: VorschauStreifenArt
    public var vonMs: Int
    public var bisMs: Int
    /// Beschriftung eines Nachbarn: „Take 2“ im selben Bereich, sonst der Kurzname des Bereichs („1.1 b“).
    public var text: String?
    /// Der Take, den der Streifen zeigt (Nachbar und dieser).
    public var takeId: Kennung?

    public var dauerMs: Int { bisMs - vonMs }
}

/// Eine Kamera in der Kamera-Zeile (Konzept DA 4.6).
public struct KameraEintrag: Hashable, Sendable, Identifiable {
    public var buchstabe: KameraBuchstabe
    /// Das Gerät, das den Take ganz hat; ein Tipp wählt es (`kameraWaehlen`). nil bei `fehlt`.
    public var geraetId: Kennung?
    /// Doppelter Rand: diese Kamera gilt für den Take (und hat ein Bild).
    public var gilt: Bool
    /// Punkt: so steht es im Plan.
    public var plan: Bool
    /// Strich: diese Kamera hat den Take nicht (ganz).
    public var fehlt: Bool

    public var id: String { buchstabe.rawValue }
}

/// Die Kamera-Zeile eines Takes; ohne Kamera-Angaben (kein Gerät) leer.
public struct KameraZeile: Hashable, Sendable {
    public var eintraege: [KameraEintrag]
    /// Die Wahl mit Grund; nil ohne Kamera-Angaben.
    public var wahl: Kamerawahl?

    public static let leer = KameraZeile(eintraege: [], wahl: nil)

    /// Die Kamera, die gilt; nil, wenn keine ein Bild hat.
    public var gilt: KameraBuchstabe? {
        guard let w = wahl, !w.keinBild else { return nil }
        return w.kamera
    }

    public func eintrag(_ buchstabe: KameraBuchstabe) -> KameraEintrag? {
        eintraege.first { $0.buchstabe == buchstabe }
    }
}

/// Die Take-Vorschau.
public struct TakeVorschau: Hashable, Sendable {
    public var takeId: Kennung
    public var bereichId: Kennung
    /// „1.1 a · Take 3 von 3“.
    public var titel: String
    /// Die Stelle unter den Takes des Bereichs (ab 1) und wie viele es sind (ohne verworfene).
    public var nummer: Int
    public var anzahl: Int
    /// `<` und `>`: voriger und nächster Take dieses Bereichs; nil am Ende.
    public var voriger: Kennung?
    public var naechster: Kennung?
    public var vonMs: Int
    public var bisMs: Int
    /// „0:05“: so lang ist der Take zwischen den Griffen.
    public var dauerText: String
    public var griffe: VorschauGriffe
    public var fenster: VorschauFenster
    /// Die Streifen im Fenster, nach Beginn; zusammen füllen sie das Fenster ohne Lücke.
    public var streifen: [VorschauStreifen]
    /// Die gehörten Wörter im Fenster, nach Zeit; leer ohne Transkript.
    public var woerter: [GehoertesWort]
    public var kamera: KameraZeile
    public var bewertung: TakeBewertung?
    /// Dieser Take gilt (für seinen Bereich oder einen kleinsten Bereich darin): `[ Bester Take ]` ist schon gewählt.
    public var gilt: Bool
    /// „Zurück auf erkannt“ steht da (die Griffe wurden gezogen).
    public var zurueckAufErkanntSichtbar: Bool { griffe.geaendert }
}

extension TakeLage {
    /// Die Vorschau eines Takes; nil, wenn es den Take nicht (mehr) gibt oder er nichts belegt.
    public func vorschau(_ takeId: Kennung) -> TakeVorschau? {
        guard let take = takeJe[takeId], let spanne = spanne(take), let ek = spanne.take,
              let belegung = belegungen[take.drehId] else { return nil }
        let gleiche = takes.filter { $0.teilId == take.teilId }
        let stelle = gleiche.firstIndex { $0.takeId == takeId } ?? 0
        let frei = belegung.ziehGrenzen(takeId: takeId) ?? (vonMs: spanne.vonMs, bisMs: spanne.bisMs)
        let griffe = VorschauGriffe(vonMs: spanne.vonMs, bisMs: spanne.bisMs, erkanntVonMs: ek.vonMs, erkanntBisMs: ek.bisMs,
                                    freiVonMs: frei.vonMs, freiBisMs: frei.bisMs)
        let fenster = Self.fenster(take: spanne, frei: frei, aufnahme: belegung.aufnahmen.first { $0.nummer == spanne.clip })
        let worte = woerter(drehId: take.drehId, clip: spanne.clip, vonMs: fenster.vonMs, bisMs: fenster.bisMs,
                            drinVonMs: spanne.vonMs, drinBisMs: spanne.bisMs)
        let kurz = knoten(take.teilId)?.kurzname ?? ""
        return TakeVorschau(
            takeId: takeId, bereichId: take.teilId,
            titel: kurz + " \u{00B7} Take " + String(stelle + 1) + " von " + String(gleiche.count),
            nummer: stelle + 1, anzahl: gleiche.count,
            voriger: stelle > 0 ? gleiche[stelle - 1].takeId : nil,
            naechster: stelle + 1 < gleiche.count ? gleiche[stelle + 1].takeId : nil,
            vonMs: spanne.vonMs, bisMs: spanne.bisMs, dauerText: DauerText.uhr(ms: spanne.dauerMs), griffe: griffe, fenster: fenster,
            streifen: streifen(belegung: belegung, takeId: takeId, bereichId: take.teilId, clip: spanne.clip, fenster: fenster),
            woerter: worte, kamera: kameraZeile(take), bewertung: bewertung(takeId),
            gilt: uebersicht.bereiche.contains { b in b.stuecke.contains { $0.take == take } })
    }

    /// Das Fenster: die Griffe-Grenzen mit etwas Rand, höchstens 20 s vom Take nach jeder Seite, nie über die Aufnahme hinaus.
    static func fenster(take: BelegteSpanne, frei: (vonMs: Int, bisMs: Int), aufnahme: BelegungAufnahme?) -> VorschauFenster {
        var von = max(take.vonMs - fensterSeiteMs, frei.vonMs - fensterRandMs)
        var bis = min(take.bisMs + fensterSeiteMs, frei.bisMs + fensterRandMs)
        if let a = aufnahme {
            von = max(von, a.startMs)
            bis = min(bis, a.endeMs)
        }
        von = min(von, take.vonMs)
        bis = max(bis, take.bisMs)
        return VorschauFenster(vonMs: von, bisMs: bis)
    }

    /// Rand um die Stellen, bis zu denen der Griff reicht (zeigt, was dahinter kommt).
    static let fensterRandMs = 2000
    /// So viel von der Aufnahme sieht man höchstens je Seite des Takes.
    static let fensterSeiteMs = 20000

    func streifen(belegung: Belegung, takeId: Kennung, bereichId: Kennung, clip: Int, fenster: VorschauFenster) -> [VorschauStreifen] {
        var liste: [VorschauStreifen] = []
        var stand = fenster.vonMs
        func frei(bis: Int) {
            if bis > stand { liste.append(VorschauStreifen(art: .frei, vonMs: stand, bisMs: bis, text: nil, takeId: nil)) }
        }
        for s in belegung.spannen(clip: clip) where s.bisMs > fenster.vonMs && s.vonMs < fenster.bisMs {
            let von = max(s.vonMs, fenster.vonMs, stand)
            let bis = min(s.bisMs, fenster.bisMs)
            guard bis > von else { continue }
            frei(bis: von)
            if let t = s.take {
                if t.takeId == takeId {
                    liste.append(VorschauStreifen(art: .dieser, vonMs: von, bisMs: bis, text: nil, takeId: t.takeId))
                } else {
                    let nummer = takeJe[t.takeId]?.nummer
                    let text = t.bereichId == bereichId
                        ? "Take " + (nummer.map { String($0) } ?? "")
                        : (knoten(t.bereichId)?.kurzname ?? "")
                    liste.append(VorschauStreifen(art: .nachbar, vonMs: von, bisMs: bis, text: text, takeId: t.takeId))
                }
            } else {
                liste.append(VorschauStreifen(art: .pruefen, vonMs: von, bisMs: bis, text: nil, takeId: nil))
            }
            stand = bis
        }
        frei(bis: fenster.bisMs)
        return liste
    }

    /// Die gehörten Wörter der Regie-Aufnahme zwischen `vonMs` und `bisMs` (Dreh-Zeit; ein Wort zählt mit seiner Mitte).
    /// Clip-Zeit + Beginn der Aufnahme in Dreh-Zeit = Dreh-Zeit. `drin`: die Mitte liegt in `drinVonMs ..< drinBisMs`.
    func woerter(drehId: Kennung, clip: Int, vonMs: Int, bisMs: Int, drinVonMs: Int, drinBisMs: Int) -> [GehoertesWort] {
        guard let zeit = zeiten[drehId], let c = zeit.regieClip(nummer: clip),
              let transkript = material.transkripte.first(where: { $0.clipId == c.id }) else { return [] }
        let start = c.startDrehMs ?? belegungen[drehId]?.aufnahmen.first { $0.nummer == clip }?.startMs ?? 0
        var liste: [GehoertesWort] = []
        for w in transkript.woerter {
            let von = start + w.vonMs
            let bis = start + w.bisMs
            let mitte = (von + bis) / 2
            guard mitte >= vonMs, mitte < bisMs else { continue }
            liste.append(GehoertesWort(text: w.wort, vonMs: von, bisMs: bis, drin: mitte >= drinVonMs && mitte < drinBisMs))
        }
        return liste.sorted { $0.vonMs < $1.vonMs }
    }

    // MARK: - Kamera-Zeile (4.6)

    /// Die Geräte, die beim Dreh mitliefen.
    private var laufendeGeraete: [Geraet] { material.geraete.filter { $0.ein } }

    /// Die Kamera-Zeile eines Takes: je Buchstabe mit Gerät `gilt` / `plan` / `fehlt`.
    /// Es gilt: die Wahl von Hand, wenn die Kamera den Take ganz hat; sonst die Kamera aus dem Plan; sonst die Haupt-Kamera
    /// (`Kamerawahl.waehlen`, dieselbe Regel wie im Rohschnitt).
    func kameraZeile(_ take: Take) -> KameraZeile {
        let geraete = laufendeGeraete
        guard !geraete.isEmpty, let zeit = zeiten[take.drehId] else { return .leer }
        func ganz(_ b: KameraBuchstabe) -> (geraet: Geraet, stueck: ClipStueck)? {
            Kamerawahl.geraetDasGanzHat(b, in: geraete, zeit: zeit, take: take)
        }
        let teil = Kamerawahl.dateiDesTakes(take, in: geraete, zeit: zeit)
        var hand: KameraBuchstabe?
        if let id = take.takeId, let geraetId = handKamera[id],
           let g = geraete.first(where: { $0.id == geraetId }),
           Kamerawahl.geraetDasGanzHat(g.buchstabe, in: [g], zeit: zeit, take: take) != nil {
            hand = g.buchstabe
        }
        let wunsch = knoten(take.teilId)?.kameraWunsch
        let wahl = Kamerawahl.waehlen(wunsch: wunsch, haupt: material.hauptKamera, tonGeraet: material.tonGeraet,
                                      vonHand: hand, teil: teil?.geraet.buchstabe, hat: { ganz($0) != nil })
        var eintraege: [KameraEintrag] = []
        for b in KameraBuchstabe.allCases where geraete.contains(where: { $0.buchstabe == b }) {
            let treffer = ganz(b) ?? (wahl.nurTeil && wahl.kamera == b ? teil : nil)
            eintraege.append(KameraEintrag(
                buchstabe: b, geraetId: treffer?.geraet.id, gilt: !wahl.keinBild && wahl.kamera == b,
                plan: wunsch == b, fehlt: treffer == nil))
        }
        return KameraZeile(eintraege: eintraege, wahl: wahl)
    }

    /// „Kam. B“ für die Zeile in der Bibliothek; „kein Bild“, wenn keine Kamera den Take hat; nil ohne Kamera-Angaben.
    func kameraKuerzel(_ take: Take) -> String? {
        guard let wahl = kameraZeile(take).wahl else { return nil }
        return wahl.keinBild ? "kein Bild" : "Kam. " + wahl.kamera.rawValue
    }

    /// Ein Tipp auf die Kamera-Zeile: diese Kamera für den ganzen Take (`take_kamera` ohne Zeitraum). nil, wenn die Kamera den Take
    /// nicht ganz hat (dann gibt es keinen Tipp) oder es den Take nicht gibt.
    public func kameraWaehlen(takeId: Kennung, buchstabe: KameraBuchstabe, jetzt: Zeitpunkt) -> Ereignis? {
        guard let t = takeJe[takeId], let k = ereignisKopf(drehId: t.drehId, jetzt: jetzt),
              let geraetId = kameraZeile(t).eintrag(buchstabe)?.geraetId else { return nil }
        return Ereignis.takeKamera(drehId: t.drehId, regieId: k.regieId, zeitMs: k.zeitMs,
                                   inhalt: TakeKamera(takeId: takeId, geraetId: geraetId))
    }
}
