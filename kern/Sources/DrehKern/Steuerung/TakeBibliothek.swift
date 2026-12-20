import Foundation

// Auftrag DA09, Konzept DA 4.4: Die Take-Bibliothek. Sie zeigt immer den gewählten Bereich: Kopf, `[ Bitte prüfen (n) ]`, die Anläufe
// des Bereichs selbst (bei Szene und Kapitel), darunter je Abschnitt (oder Szene) seine Takes, „Gilt: …“ und `drehen >`.
// Alle Texte und Zahlen kommen von hier; die Seite zeichnet sie nur. Ein Tipp ruft eine Fabrik von `TakeLage` auf
// (`besterTakeWaehlen`, `verwerfen` …), die das Ereignis baut.

/// Die Zeile eines Takes: „Take 1   0:17   ganz   (x)   Kam. A   >“.
public struct TakeZeile: Hashable, Sendable, Identifiable {
    /// Die feste Kennung (nur Takes aus dynamischen Drehs); nil bei einem alten Take: Dann gibt es keine Vorschau und keine Wahl.
    public var takeId: Kennung?
    /// Der Bereich, zu dem der Take gehört.
    public var bereichId: Kennung
    /// Die Nummer je Bereich (ab 1).
    public var nummer: Int
    /// „Take 1“.
    public var titel: String
    public var dauerMs: Int
    /// „0:17“.
    public var dauerText: String
    /// Was der Take enthält: „ganz“, „Satz 1, bricht ab“, „Satz 2–3“, „Satz 2 fehlt“.
    public var inhalt: String
    /// Der Kreis `(x)`: dieser Take gilt (beim Zusammensetzen gelten mehrere).
    public var gilt: Bool
    /// ◇ Empfehlung oder ◆ deine Bewertung; nil, wenn es keine gibt.
    public var bewertung: TakeBewertung?
    /// „Kam. A“: die Kamera, die für den Take gilt (Wahl von Hand, Plan oder Haupt-Kamera); nil ohne Kamera-Angaben.
    public var kamera: String?

    public var id: String { (takeId?.text ?? "ohne") + "-" + bereichId.text + "-" + String(nummer) }
}

/// Die Zeile eines Anlaufs bei Szene oder Kapitel: die kleinen Takes, die am Stück gesprochen wurden (Konzept DA 2.4).
public struct AnlaufZeile: Hashable, Sendable, Identifiable {
    /// Der Knoten, zu dem der Anlauf gehört.
    public var knotenId: Kennung
    /// Die Nummer im Knoten (ab 1).
    public var nummer: Int
    /// „Take 1“.
    public var titel: String
    /// Die festen Kennungen der Takes des Anlaufs (die ohne Kennung fehlen).
    public var takeIds: [Kennung]
    /// Die Dauer aller Takes des Anlaufs zusammen.
    public var dauerMs: Int
    public var dauerText: String
    /// „ganz (a, b)“ oder „nur a“.
    public var inhalt: String
    /// Der Kreis: Jeder Abschnitt, den der Anlauf deckt, nimmt diesen Anlauf. Antippen: `waehlenTakeId` am Knoten wählen.
    public var gilt: Bool
    /// Der Take, mit dem `besterTakeWaehlen(takeId:bereichId:)` am Knoten aufzurufen ist (der erste mit Kennung); nil, wenn keiner eine hat.
    public var waehlenTakeId: Kennung?
    /// Die kleinsten Bereiche, die der Anlauf deckt.
    public var bereiche: [Kennung]

    public var id: String { knotenId.text + "-" + String(nummer) }
}

/// Ein verworfener Take („Verworfene zeigen“); `zurueckholen` holt ihn wieder.
public struct VerworfenZeile: Hashable, Sendable, Identifiable {
    public var takeId: Kennung
    public var bereichId: Kennung
    public var dauerMs: Int
    /// „Verworfen · 0:05“.
    public var text: String

    public var id: Kennung { takeId }
}

/// Ein Abschnitt (oder eine Szene) in der Bibliothek: Überschrift, Takes, „Gilt: …“ oder `drehen >`.
public struct BibliothekBereich: Hashable, Sendable, Identifiable {
    public var knotenId: Kennung
    public var ebene: PlanEbene
    /// „Abschnitt a · „Heute bauen wir …““ (der Name, wenn der Nutzer einen eingegeben hat).
    public var titel: String
    /// „3 Takes“; nil ohne Take.
    public var takesText: String?
    public var stand: AufnahmeStellenStand
    /// Die Anläufe, wenn der Knoten Abschnitte (oder Szenen) hat; sonst leer.
    public var anlaeufe: [AnlaufZeile]
    /// Die eigenen Takes, wenn der Knoten ein kleinster Bereich ist; sonst leer.
    public var zeilen: [TakeZeile]
    /// „Gilt: Satz 1 aus Take 1, Rest aus Take 2“; steht nur, wenn zusammengesetzt wird.
    public var giltText: String?
    /// `drehen >`: ein kleinster Bereich ohne Take. Antippen wählt ihn; der Hauptknopf heißt dann `drehenKnopfText`.
    public var drehen: Bool
    /// „Abschnitt c drehen“; nur bei `drehen`.
    public var drehenKnopfText: String?

    public var id: Kennung { knotenId }
}

/// Die Take-Bibliothek eines Knotens.
public struct TakeBibliothek: Hashable, Sendable {
    public var knotenId: Kennung
    public var ebene: PlanEbene
    /// „Szene 1.1 · Begrüßung“.
    public var name: String
    /// „0:17 gedreht · Ziel 0:15 · +0:02“.
    public var kopfText: String
    public var stand: AufnahmeStellenStand
    /// Wie viel in diesem Bereich unklar ist (nur „Unklar“, nicht „Sonst gesagt“).
    public var pruefenAnzahl: Int
    /// „Bitte prüfen (1)“; nil, wenn nichts unklar ist (dann gibt es den Knopf nicht).
    public var pruefenKnopf: String?
    /// Der Knoten selbst: bei Szene und Kapitel seine Anläufe, bei einem kleinsten Bereich seine Takes.
    public var selbst: BibliothekBereich
    /// Darunter: je Abschnitt (bei einem Kapitel je Szene) ein Teil mit Überschrift.
    public var kinder: [BibliothekBereich]
    /// Die verworfenen Takes des Bereichs.
    public var verworfene: [VerworfenZeile]
}

extension TakeLage {
    /// Die Bibliothek eines Knotens; nil, wenn es ihn im Plan nicht gibt.
    public func bibliothek(_ knotenId: Kennung) -> TakeBibliothek? {
        guard let k = knoten(knotenId) else { return nil }
        let lage = uebersicht.knoten(knotenId)
        let gedreht = lage?.gedrehtMs ?? 0
        let soll = lage?.sollMs ?? 0
        let abweichung = lage?.abweichungText ?? DauerText.abweichung(ms: 0)
        let kopf = DauerText.uhr(ms: gedreht) + " gedreht \u{00B7} Ziel " + DauerText.uhr(ms: soll) + " \u{00B7} " + abweichung
        let anzahl = pruefAnzahl(knoten: knotenId)
        let unterSzene = k.ebene == .szene
        return TakeBibliothek(
            knotenId: knotenId, ebene: k.ebene, name: k.ebenenName, kopfText: kopf, stand: lage?.stand ?? .offen,
            pruefenAnzahl: anzahl, pruefenKnopf: anzahl > 0 ? "Bitte prüfen (" + String(anzahl) + ")" : nil,
            selbst: bereich(k, unterSzene: false),
            kinder: k.kinder.compactMap { id in knoten(id).map { bereich($0, unterSzene: unterSzene) } },
            verworfene: verworfeneZeilen(unter: k))
    }

    /// Ein Abschnitt der Bibliothek: Anläufe (große Knoten) oder Take-Zeilen (kleinster Bereich).
    func bereich(_ k: TakeKnoten, unterSzene: Bool) -> BibliothekBereich {
        let stand = uebersicht.knoten(k.id)?.stand ?? .offen
        if !k.istBlatt {
            let anlaeufe = anlaufZeilen(k)
            return BibliothekBereich(
                knotenId: k.id, ebene: k.ebene, titel: k.zeilenTitel(unterSzene: unterSzene), takesText: Self.takesText(anlaeufe.count),
                stand: stand, anlaeufe: anlaeufe, zeilen: [], giltText: nil, drehen: false, drehenKnopfText: nil)
        }
        let gilt = uebersicht.bereich(k.id)
        let zeilen = (gilt?.takes ?? []).map { zeile($0, gilt: gilt) }
        let ohneTake = zeilen.isEmpty
        return BibliothekBereich(
            knotenId: k.id, ebene: k.ebene, titel: k.zeilenTitel(unterSzene: unterSzene), takesText: Self.takesText(zeilen.count),
            stand: stand, anlaeufe: [], zeilen: zeilen, giltText: gilt.flatMap { giltText($0) },
            drehen: ohneTake, drehenKnopfText: ohneTake ? k.ebene.wort + " " + (unterSzene ? (k.buchstabe ?? k.kurzname) : k.kurzname) + " drehen" : nil)
    }

    static func takesText(_ anzahl: Int) -> String? {
        anzahl == 0 ? nil : String(anzahl) + (anzahl == 1 ? " Take" : " Takes")
    }

    func zeile(_ take: Take, gilt: BereichGilt?) -> TakeZeile {
        TakeZeile(
            takeId: take.takeId, bereichId: take.teilId, nummer: take.nummer, titel: "Take " + String(take.nummer),
            dauerMs: take.dauerMs, dauerText: DauerText.uhr(ms: take.dauerMs), inhalt: inhaltText(take),
            gilt: gilt?.stuecke.contains { $0.take == take } ?? false,
            bewertung: take.takeId.flatMap { bewertung($0) }, kamera: kameraKuerzel(take))
    }

    /// „Gilt: Satz 1 aus Take 1, Rest aus Take 2“; nil, wenn nicht zusammengesetzt wird.
    func giltText(_ gilt: BereichGilt) -> String? {
        guard gilt.grund == .zusammengesetzt, gilt.stuecke.count > 1 else { return nil }
        var teile: [String] = []
        for (i, s) in gilt.stuecke.enumerated() {
            // Das letzte Stück, das bis zum Ende des Textes reicht, heißt „Rest“.
            let reichtBisEnde = i == gilt.stuecke.count - 1 && s.saetze.last == gilt.saetzeAnzahl - 1
            teile.append((reichtBisEnde ? "Rest" : Self.satzText(s.saetze)) + " aus Take " + String(s.take.nummer))
        }
        return "Gilt: " + teile.joined(separator: ", ")
    }

    /// Die Anläufe eines großen Knotens (Konzept DA 2.4); bei einem kleinsten Bereich keine.
    func anlaufZeilen(_ k: TakeKnoten) -> [AnlaufZeile] {
        guard !k.istBlatt else { return [] }
        return GeltendeTakes.gruppen(plan: plan, drehs: drehs, bereichId: k.id).map { g in
            let ids = g.takes.compactMap { $0.takeId }
            let dauer = g.takes.reduce(0) { $0 + $1.dauerMs }
            let namen = g.bereiche.compactMap { blatt in knoten(blatt).map { Self.blattName($0, unter: k) } }.joined(separator: ", ")
            let gilt = !g.bereiche.isEmpty && g.bereiche.allSatisfy { blatt in
                uebersicht.bereich(blatt)?.stuecke.contains { s in g.takes.contains(s.take) } ?? false
            }
            return AnlaufZeile(
                knotenId: k.id, nummer: g.nummer, titel: "Take " + String(g.nummer), takeIds: ids, dauerMs: dauer,
                dauerText: DauerText.uhr(ms: dauer), inhalt: (g.vollstaendig ? "ganz (" : "nur ") + namen + (g.vollstaendig ? ")" : ""),
                gilt: gilt, waehlenTakeId: ids.first, bereiche: g.bereiche)
        }
    }

    /// Wie ein kleinster Bereich in einer Anlauf-Zeile heißt: unter einer Szene nur der Buchstabe („a“), sonst der Kurzname („1.1 a“).
    static func blattName(_ blatt: TakeKnoten, unter k: TakeKnoten) -> String {
        (k.ebene == .szene ? blatt.buchstabe : nil) ?? blatt.kurzname
    }

    func verworfeneZeilen(unter k: TakeKnoten) -> [VerworfenZeile] {
        let erlaubt = knotenMenge(k)
        var zeilen: [VerworfenZeile] = []
        for d in TakeAbleitung.sortiert(drehs) {
            guard let b = belegungen[d.dreh.id] else { continue }
            for s in b.verworfen {
                guard let t = s.take, erlaubt.contains(t.bereichId) else { continue }
                zeilen.append(VerworfenZeile(takeId: t.takeId, bereichId: t.bereichId, dauerMs: s.dauerMs,
                                             text: "Verworfen \u{00B7} " + DauerText.uhr(ms: s.dauerMs)))
            }
        }
        return zeilen
    }
}
