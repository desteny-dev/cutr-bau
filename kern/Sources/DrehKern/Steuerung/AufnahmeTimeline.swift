import Foundation

// Auftrag D6, Punkt 8 (mit Nachtrag 21:05): die Timeline der Aufnahme-Seite. Ebenen von oben nach unten: Abschnitte, Teile,
// Sätze (die dritte, feinere Ebene; sie bleibt leer, wenn nichts gesprochen wird), darunter die Takes des Teils, an dem der
// Zeiger steht. Der Zeiger läuft senkrecht durch alle Ebenen: alle Positionen sind Promille der ganzen Länge.
// Die Länge kommt aus `PlanRechnung` (Text und Tempo); die Oberfläche rechnet nichts.

public enum AufnahmeEbenenArt: String, Hashable, Sendable, CaseIterable {
    case abschnitt
    case teil
    case satz

    /// Die Überschrift der Ebene in der großen Timeline. Die Wörter der Wörterliste: Abschnitt, Teil.
    public var ueberschrift: String {
        switch self {
        case .abschnitt: return "Abschnitte"
        case .teil: return "Teile"
        case .satz: return "Sätze"
        }
    }
}

/// Ein Stück einer Ebene: ein Abschnitt, ein Teil oder ein Satz.
public struct AufnahmeStueck: Hashable, Sendable {
    /// Bei Abschnitt und Teil die Kennung als Text; beim Satz „<Kennung des Teils>-<Nummer ab 0>“.
    public var id: String
    public var titel: String
    public var vonMs: Int
    public var bisMs: Int
    public var vonPromille: Int
    public var bisPromille: Int
    /// Der Zeiger steht in diesem Stück.
    public var aktuell: Bool
    /// Bewertung des Takes, der gilt (nur bei Teilen); nil = noch keine.
    public var bewertung: AufnahmeBewertung?
    /// Nur bei Teilen: Kennung des Teils (zum Antippen).
    public var teilId: Kennung?
    /// Nur bei Teilen: in der Auswahl, die jetzt gedreht wird.
    public var gewaehlt: Bool
}

public struct AufnahmeEbene: Hashable, Sendable {
    public var art: AufnahmeEbenenArt
    public var stuecke: [AufnahmeStueck]

    public var ueberschrift: String { art.ueberschrift }
    /// Eine leere Ebene wird nicht gezeigt.
    public var istLeer: Bool { stuecke.isEmpty }
}

/// Ein Take unter der Timeline.
public struct AufnahmeTakeZeile: Hashable, Sendable {
    public var nummer: Int
    public var dauerText: String
    public var bewertung: AufnahmeBewertung?
    /// Dieser Take gilt.
    public var gewaehlt: Bool
    public var vonPromille: Int
    public var bisPromille: Int
}

/// Die Angaben zum Teil, an dem der Zeiger steht (das Info-Blatt unter der großen Timeline).
public struct AufnahmeSzeneInfo: Hashable, Sendable {
    public var teilId: Kennung
    public var abschnittTitel: String
    public var titel: String
    /// Stelle im ganzen Plan ab 1.
    public var nummer: Int
    /// Geplante Dauer, „0:24“.
    public var dauerText: String
    /// „Noch kein Take“, „1 Take“, „3 Takes“.
    public var takesText: String
    /// Bewertung des Takes, der gilt.
    public var bewertung: AufnahmeBewertung?
    public var takes: [AufnahmeTakeZeile]
    /// Der Teil wird nicht vor der Kamera gedreht (B-Roll, Bildschirm-Aufnahme).
    public var bleibtFuerSpaeter: Bool
}

/// Eine Zeile des Texts mit ihrer Zeit.
public struct AufnahmeTextZeile: Hashable, Sendable {
    /// Stelle im Text des Teils ab 0.
    public var nummer: Int
    public var teilId: Kennung
    public var teilTitel: String
    /// Der erste Satz seines Teils (davor steht der Name des Teils).
    public var istErster: Bool
    /// Zeit im ganzen Video, „1:05“.
    public var zeitText: String
    public var text: String
    /// Vor, bei oder nach dem Satz, an dem der Zeiger steht.
    public var rolle: AufnahmeZeilenRolle
}

public struct AufnahmeTimeline: Hashable, Sendable {
    public var gesamtMs: Int
    /// „1:56“.
    public var gesamtText: String
    public var zeigerMs: Int
    /// „0:42“.
    public var zeigerText: String
    public var zeigerPromille: Int
    public var ebenen: [AufnahmeEbene]
    /// Das Info-Blatt zum Teil am Zeiger; nil bei einem Plan ohne Teile.
    public var szene: AufnahmeSzeneInfo?
    public var textZeilen: [AufnahmeTextZeile]
    /// Der Satz am Zeiger; bei einem Teil ohne Sprechtext der Name des Teils.
    public var aktuellerSatz: String
    /// „SpaceX · Elon · Take 3“ (ohne Take: „SpaceX · Elon“).
    public var kopf: String
    /// Takes unter dem Teil am Zeiger.
    public var takes: [AufnahmeTakeZeile] { szene?.takes ?? [] }

    /// Die Ebenen, die gezeigt werden (leere fallen weg).
    public var sichtbareEbenen: [AufnahmeEbene] { ebenen.filter { !$0.istLeer } }
}

public enum AufnahmeTimelineBau {
    /// - Parameters:
    ///   - tempo: Wörter je Minute (nil = Standard).
    ///   - zeigerMs: Stelle im ganzen Video; wird auf 0…Länge geklemmt.
    ///   - takes: die Takes je Teil.
    ///   - gewaehlteTakes: der Take, der je Teil gilt (fehlt er: der letzte).
    ///   - auswahl: was gedreht wird (für die Markierung der Teile).
    ///   - takeNummer: Nummer des Takes, der gerade läuft oder gilt; nil = im Titel keiner.
    ///   - textModus: Schalter Ablesen/Frei im Dreh (E04). nil = die Text-Zeilen zeigen immer die Sätze (D10); sonst je Teil, was
    ///     `PlanRechnung.gezeigt` sagt: Sätze oder Stichworte (ohne Stichworte: der Titel des Teils).
    public static func bauen(
        plan: Plan, tempo: Int?, zeigerMs: Int, takes: [Kennung: [AufnahmeTakeEingabe]] = [:],
        gewaehlteTakes: [Kennung: Int] = [:], auswahl: AufnahmeAuswahl = .alles, takeNummer: Int? = nil,
        textModus: DrehTextModus? = nil
    ) -> AufnahmeTimeline {
        let gesamt = PlanRechnung.dauerMs(plan: plan, tempo: tempo)
        let zeiger = min(max(0, zeigerMs), gesamt)
        func promille(_ ms: Int) -> Int { gesamt > 0 ? min(1000, ms * 1000 / gesamt) : 0 }

        let gewaehlteIds = Set(auswahl.teilIds(plan: plan))

        // Erst alle Teile mit ihrer Stelle im Video.
        struct Platz {
            var abschnitt: Abschnitt
            var teil: Teil
            var nummer: Int
            var vonMs: Int
            var bisMs: Int
        }
        var plaetze: [Platz] = []
        var abschnittStuecke: [AufnahmeStueck] = []
        var ort = 0
        var nummer = 0
        for abschnitt in plan.abschnitte {
            let abschnittVon = ort
            let abschnittDauer = PlanRechnung.dauerMs(abschnitt: abschnitt, tempo: tempo)
            var teilOrt = abschnittVon
            for teil in abschnitt.teile {
                nummer += 1
                let dauer = PlanRechnung.dauerMs(teil: teil, tempo: tempo)
                plaetze.append(Platz(abschnitt: abschnitt, teil: teil, nummer: nummer, vonMs: teilOrt, bisMs: teilOrt + dauer))
                teilOrt += dauer
            }
            ort = abschnittVon + abschnittDauer
            abschnittStuecke.append(
                AufnahmeStueck(
                    id: abschnitt.id.text, titel: abschnitt.titel, vonMs: abschnittVon, bisMs: ort,
                    vonPromille: promille(abschnittVon), bisPromille: promille(ort),
                    aktuell: false, bewertung: nil, teilId: nil, gewaehlt: false))
        }

        // Der Teil am Zeiger: der letzte, der nicht nach dem Zeiger beginnt.
        let aktuellPlatz: Platz? = plaetze.last { $0.vonMs <= zeiger } ?? plaetze.first

        func gilt(_ teilId: Kennung) -> AufnahmeTakeEingabe? {
            AufnahmeTakes.gewaehlt(takes[teilId] ?? [], wunsch: gewaehlteTakes[teilId])
        }

        // Abschnitte: aktuell, wo der Teil am Zeiger liegt.
        abschnittStuecke = abschnittStuecke.map { stueck in
            var s = stueck
            s.aktuell = aktuellPlatz?.abschnitt.id.text == stueck.id
            return s
        }

        // Teile und Sätze.
        var teilStuecke: [AufnahmeStueck] = []
        var satzStuecke: [AufnahmeStueck] = []
        var textZeilen: [AufnahmeTextZeile] = []
        var aktuellerSatz = aktuellPlatz?.teil.titel ?? ""
        var aktuelleZeile: Int?
        for platz in plaetze {
            let istAktuell = aktuellPlatz?.teil.id == platz.teil.id
            teilStuecke.append(
                AufnahmeStueck(
                    id: platz.teil.id.text, titel: platz.teil.titel, vonMs: platz.vonMs, bisMs: platz.bisMs,
                    vonPromille: promille(platz.vonMs), bisPromille: promille(platz.bisMs),
                    aktuell: istAktuell, bewertung: gilt(platz.teil.id)?.bewertung, teilId: platz.teil.id,
                    gewaehlt: gewaehlteIds.contains(platz.teil.id)))
            guard PlanRechnung.wirdGesprochen(platz.teil) else { continue }
            let alsText = textModus.map { PlanRechnung.gezeigt(platz.teil, schalter: $0) == .text } ?? true
            var woerter = 0
            var satzVon = platz.vonMs
            for (stelle, satz) in platz.teil.text.enumerated() {
                woerter += PlanRechnung.woerter(in: satz)
                // Der letzte Satz endet genau am Ende des Teils.
                let satzBis = stelle == platz.teil.text.count - 1
                    ? platz.bisMs : platz.vonMs + PlanRechnung.dauerMs(woerter: woerter, tempo: tempo)
                let imSatz = istAktuell && zeiger >= satzVon && (zeiger < satzBis || stelle == platz.teil.text.count - 1)
                satzStuecke.append(
                    AufnahmeStueck(
                        id: platz.teil.id.text + "-" + String(stelle), titel: satz, vonMs: satzVon, bisMs: satzBis,
                        vonPromille: promille(satzVon), bisPromille: promille(satzBis),
                        aktuell: imSatz, bewertung: nil, teilId: platz.teil.id, gewaehlt: false))
                if alsText {
                    textZeilen.append(
                        AufnahmeTextZeile(
                            nummer: stelle, teilId: platz.teil.id, teilTitel: platz.teil.titel, istErster: stelle == 0,
                            zeitText: DauerText.uhr(ms: satzVon), text: satz, rolle: .danach))
                    if imSatz && aktuelleZeile == nil {
                        aktuelleZeile = textZeilen.count - 1
                        aktuellerSatz = satz
                    }
                }
                satzVon = satzBis
            }
            // Frei sprechen: statt der Sätze die Stichworte des Teils; das erste ist „jetzt“, wenn der Teil dran ist.
            if !alsText {
                let stichworte = platz.teil.stichworte.isEmpty ? [platz.teil.titel] : platz.teil.stichworte
                for (stelle, wort) in stichworte.enumerated() {
                    textZeilen.append(
                        AufnahmeTextZeile(
                            nummer: stelle, teilId: platz.teil.id, teilTitel: platz.teil.titel, istErster: stelle == 0,
                            zeitText: DauerText.uhr(ms: platz.vonMs), text: wort, rolle: .danach))
                    if istAktuell && stelle == 0 && aktuelleZeile == nil {
                        aktuelleZeile = textZeilen.count - 1
                        aktuellerSatz = wort
                    }
                }
            }
        }
        // Rollen: vor dem Satz am Zeiger „vorher“, er selbst „jetzt“, danach „danach“.
        if let aktuelleZeile {
            for stelle in textZeilen.indices {
                textZeilen[stelle].rolle = stelle < aktuelleZeile ? .vorher : (stelle == aktuelleZeile ? .jetzt : .danach)
            }
        }

        // Info zum Teil am Zeiger.
        var szene: AufnahmeSzeneInfo?
        if let platz = aktuellPlatz {
            let liste = (takes[platz.teil.id] ?? []).sorted { $0.nummer < $1.nummer }
            let geltend = gilt(platz.teil.id)
            let teilDauer = platz.bisMs - platz.vonMs
            let zeilen = liste.map { take -> AufnahmeTakeZeile in
                // Der Balken eines Takes beginnt am Anfang des Teils und ist so lang wie der Take (höchstens bis zum Ende des Videos).
                let ende = min(gesamt, platz.vonMs + max(take.dauerMs, 0))
                return AufnahmeTakeZeile(
                    nummer: take.nummer, dauerText: DauerText.uhr(ms: take.dauerMs), bewertung: take.bewertung,
                    gewaehlt: take.nummer == geltend?.nummer, vonPromille: promille(platz.vonMs), bisPromille: promille(ende))
            }
            szene = AufnahmeSzeneInfo(
                teilId: platz.teil.id, abschnittTitel: platz.abschnitt.titel, titel: platz.teil.titel, nummer: platz.nummer,
                dauerText: DauerText.uhr(ms: teilDauer), takesText: AufnahmeTakes.text(anzahl: liste.count),
                bewertung: geltend?.bewertung, takes: zeilen, bleibtFuerSpaeter: DrehBereich.bleibtFuerSpaeter(platz.teil.art))
        }

        var kopfTeile: [String] = []
        if let platz = aktuellPlatz { kopfTeile = [platz.abschnitt.titel, platz.teil.titel] }
        if let takeNummer, !kopfTeile.isEmpty { kopfTeile.append("Take " + String(takeNummer)) }

        return AufnahmeTimeline(
            gesamtMs: gesamt, gesamtText: DauerText.uhr(ms: gesamt), zeigerMs: zeiger, zeigerText: DauerText.uhr(ms: zeiger),
            zeigerPromille: promille(zeiger),
            ebenen: [
                AufnahmeEbene(art: .abschnitt, stuecke: abschnittStuecke),
                AufnahmeEbene(art: .teil, stuecke: teilStuecke),
                AufnahmeEbene(art: .satz, stuecke: satzStuecke),
            ],
            szene: szene, textZeilen: textZeilen, aktuellerSatz: aktuellerSatz, kopf: kopfTeile.joined(separator: " · "))
    }

    /// Die Stelle (ms) zu einer Stelle in Promille der ganzen Länge.
    public static func ms(promille: Int, gesamtMs: Int) -> Int {
        min(gesamtMs, max(0, promille * gesamtMs / 1000))
    }

    /// Die Stelle (ms) am Anfang eines Teils; nil, wenn es ihn nicht gibt. Ein Tipp auf einen Teil setzt den Zeiger dorthin.
    public static func anfangMs(teil: Kennung, plan: Plan, tempo: Int?) -> Int? {
        var ort = 0
        for abschnitt in plan.abschnitte {
            var teilOrt = ort
            for t in abschnitt.teile {
                if t.id == teil { return teilOrt }
                teilOrt += PlanRechnung.dauerMs(teil: t, tempo: tempo)
            }
            ort += PlanRechnung.dauerMs(abschnitt: abschnitt, tempo: tempo)
        }
        return nil
    }
}

/// Der Zoom der großen Timeline: Stufen und der Ausschnitt, der den Zeiger zeigt.
public enum AufnahmeZoom {
    public static let stufen: [Int] = [1, 2, 4]

    /// Die nächste Stufe; nach der letzten wieder die erste.
    public static func naechste(_ stufe: Int) -> Int {
        guard let stelle = stufen.firstIndex(of: stufe) else { return stufen[0] }
        return stufen[(stelle + 1) % stufen.count]
    }

    /// „1×“, „2×“, „4×“.
    public static func text(_ stufe: Int) -> String { String(stufe) + "×" }

    /// Der sichtbare Ausschnitt in Promille: mit dem Zeiger in der Mitte, nie über die Enden hinaus.
    public static func ausschnitt(stufe: Int, zeigerPromille: Int) -> (von: Int, bis: Int) {
        let breite = 1000 / max(1, stufe)
        let von = min(max(0, zeigerPromille - breite / 2), 1000 - breite)
        return (von, von + breite)
    }

    /// Wo ein Stück im sichtbaren Ausschnitt liegt, als Anteil der Breite (0…1); nil, wenn es ganz außerhalb liegt.
    /// Ein Stück, das aus dem Ausschnitt ragt, wird an den Rand geschnitten.
    public static func spanne(
        vonPromille: Int, bisPromille: Int, ausschnitt: (von: Int, bis: Int)
    ) -> (von: Double, bis: Double)? {
        let breite = max(1, ausschnitt.bis - ausschnitt.von)
        let links = max(vonPromille, ausschnitt.von)
        let rechts = min(bisPromille, ausschnitt.bis)
        guard rechts > links || (vonPromille == bisPromille && vonPromille >= ausschnitt.von && vonPromille <= ausschnitt.bis) else {
            return nil
        }
        return (Double(links - ausschnitt.von) / Double(breite), Double(rechts - ausschnitt.von) / Double(breite))
    }

    /// Die Stelle (Promille der ganzen Länge) zu einem Anteil der sichtbaren Breite (0…1); wird auf 0…1000 geklemmt.
    public static func promille(anteil: Double, ausschnitt: (von: Int, bis: Int)) -> Int {
        let breite = Double(ausschnitt.bis - ausschnitt.von)
        let wert = Double(ausschnitt.von) + min(max(anteil, 0), 1) * breite
        return min(1000, max(0, Int(wert.rounded())))
    }
}
