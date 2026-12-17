import Foundation

// Auftrag VK8: die Werte der Seite „Zuordnen“ nach „In einem durch“. Die Seite (VA17) zeigt nur diese Werte und rechnet
// nichts: Kopf-Satz, Nummern, Zeiten, Prozent, Sätze zu den Gründen, gehörter Text und die Frage, ob „Alles bestätigen“
// geht, kommen fertig aus dem Kern. Sie entsteht nur in `DrehSteuerung.zuordnung()`.

/// Wo ein Vorschlag steht.
public enum VorschlagZustand: String, Hashable, Sendable, CaseIterable {
    /// Unsicher und noch nicht geprüft: muss angenommen, geändert oder verworfen werden.
    case offen
    /// Sicher von Anfang an oder geprüft: wird beim Bestätigen ein Take.
    case angenommen
    /// Von Hand verworfen: wird kein Take (Zurückholen geht bis zum Bestätigen).
    case verworfen
}

/// Ein Vorschlag, so wie ihn die Seite zeigt.
public struct VorschlagZeile: Hashable, Sendable {
    /// Nummer in der Zuordnung (ab 1); an ihr hängen alle Befehle. Sie ändert sich nie, solange die Zuordnung offen ist.
    public var nummer: Int
    public var teilId: Kennung
    /// Nummer des Takes im Teil (ab 1, über alle Drehs des Videos gezählt); nil bei einem verworfenen Vorschlag.
    public var takeNummer: Int?
    /// Beginn und Ende in ms ab Start des Drehs.
    public var vonMs: Int
    public var bisMs: Int
    /// „0:42 – 1:05“ (Zeit im Dreh).
    public var zeitText: String
    /// „23 s“
    public var dauerText: String
    /// „92 %“, „–“ ohne Text.
    public var abdeckungText: String
    public var sicher: Bool
    /// Die Gründe, warum er unsicher war (leer, wenn er sicher ist oder schon geprüft wurde).
    public var gruende: [UnsicherGrund]
    /// Ein Satz je Grund, in der Reihenfolge der Gründe (`SteuerungsSaetze.grund`).
    public var gruendeSaetze: [String]
    /// Was die Spracherkennung in diesem Zeitraum gehört hat (höchstens 200 Zeichen, sonst mit „…“); leer ohne Wörter.
    public var gehoertText: String
    /// Nummer des Clips (ab 1); nil, wenn der Vorschlag in keinem Clip liegt.
    public var clip: Int?
    /// „0:12 – 0:35“ (Zeit im Clip); nil ohne Clip.
    public var clipZeitText: String?
    public var zustand: VorschlagZustand
}

/// Ein Teil des Bereichs mit seinen Vorschlägen.
public struct ZuordnungsTeil: Hashable, Sendable {
    public var teilId: Kennung
    /// Nummer des Teils zum Anzeigen („Teil 4“), Stelle im ganzen Plan ab 1.
    public var nummer: Int
    public var titel: String
    /// Ton 1–5 der Farbe seines Abschnitts.
    public var farbe: Int
    /// Seine Vorschläge nach Zeit (also nach Take-Nummer, verworfene dazwischen).
    public var vorschlaege: [VorschlagZeile]
    /// „Kein Take gefunden.“, wenn es für den Teil gar keinen Vorschlag gibt; sonst nil.
    public var keinTakeSatz: String?
}

/// Alles, was die Seite „Zuordnen“ zeigt.
public struct ZuordnungsAnsicht: Hashable, Sendable {
    /// „7 Takes für 5 Teile · 2 prüfen“ · „… · alles sicher“; leer, wenn es nichts zuzuordnen gibt.
    public var kopfSatz: String
    /// Die Teile des Bereichs in Plan-Reihenfolge; leer, wenn es nichts zuzuordnen gibt.
    public var teile: [ZuordnungsTeil]
    /// Nummer des nächsten unsicheren, noch nicht geprüften Vorschlags (kleinste Nummer); nil, wenn keiner offen ist.
    public var naechsterOffener: Int?
    /// Zahl der Vorschläge, die noch geprüft werden müssen.
    public var offene: Int
    /// „Alles bestätigen“ geht jetzt.
    public var bestaetigenMoeglich: Bool
    /// „Noch 2 Vorschläge prüfen.“; nil, wenn es geht (oder nichts zuzuordnen ist).
    public var bestaetigenSatz: String?

    /// Es gibt nichts zuzuordnen (Dreh „Teil für Teil“, Dreh läuft noch, Zuordnung schon bestätigt).
    public var istLeer: Bool { teile.isEmpty }

    public static let leer = ZuordnungsAnsicht(kopfSatz: "", teile: [], naechsterOffener: nil, offene: 0,
                                               bestaetigenMoeglich: false, bestaetigenSatz: nil)

    /// Längster gehörter Text in Zeichen (mit dem „…“).
    static let gehoertMaxZeichen = 200
    /// Kürzester Take in ms (eine Sekunde; wie `Zuordnen.kuerzesterMs`).
    public static let kuerzesterTakeMs = 1000

    /// Baut die Ansicht. `woerter`: alle gehörten Wörter, Zeit ab Anfang des Drehs.
    static func bauen(ablauf: DrehAblauf, plan: Plan, woerter: [Wort]) -> ZuordnungsAnsicht {
        let liste = ablauf.zuordnung
        let teileImDreh = Set(ablauf.teile)
        // Teile des Bereichs in Plan-Reihenfolge, mit Nummer, Titel und Farbe.
        var imBereich: [(nummer: Int, teil: Teil, farbe: Int)] = []
        var nummer = 0
        for abschnitt in plan.abschnitte {
            for teil in abschnitt.teile {
                nummer += 1
                if teileImDreh.contains(teil.id) { imBereich.append((nummer, teil, abschnitt.farbe)) }
            }
        }
        guard !imBereich.isEmpty else { return .leer }

        let clips = TakeAbleitung.clips(TakeAbleitung.gueltig(ablauf.ereignisse))
        let sortierteWoerter = woerter.sorted { $0.vonMs < $1.vonMs }

        // Reihenfolge je Teil: nach Zeit, bei gleicher Zeit nach Nummer.
        func zeilen(fuer teilId: Kennung) -> [VorschlagZeile] {
            let eigene = liste.enumerated().filter { $0.element.teilId == teilId }
                .sorted { a, b in
                    if TakeAbleitung.vorschlagVorher(a.element, b.element) { return true }
                    if TakeAbleitung.vorschlagVorher(b.element, a.element) { return false }
                    return a.offset < b.offset
                }
            var take = ablauf.bisherigeTakes[teilId] ?? 0
            var ergebnis: [VorschlagZeile] = []
            for (index, v) in eigene {
                let begrenzt = TakeAbleitung.clipBegrenzt(von: v.vonMs, bis: v.bisMs, clips: clips)
                var takeNummer: Int?
                if !v.verworfen, begrenzt != nil {
                    take += 1
                    takeNummer = take
                }
                let zustand: VorschlagZustand = v.verworfen ? .verworfen : (v.sicher ? .angenommen : .offen)
                var clipNummer: Int?
                var clipZeit: String?
                if let b = begrenzt, let c = b.clip {
                    clipNummer = c.nummer
                    clipZeit = DauerText.uhr(ms: b.vonMs - c.startMs) + " – " + DauerText.uhr(ms: b.bisMs - c.startMs)
                }
                ergebnis.append(VorschlagZeile(
                    nummer: index + 1, teilId: teilId, takeNummer: takeNummer, vonMs: v.vonMs, bisMs: v.bisMs,
                    zeitText: DauerText.uhr(ms: v.vonMs) + " – " + DauerText.uhr(ms: v.bisMs),
                    dauerText: DauerText.sekunden(ms: v.bisMs - v.vonMs),
                    abdeckungText: v.abdeckung.map { String($0) + " %" } ?? "–",
                    sicher: v.sicher, gruende: v.sicher ? [] : v.gruende,
                    gruendeSaetze: v.sicher ? [] : v.gruende.map { SteuerungsSaetze.grund($0) },
                    gehoertText: gehoert(sortierteWoerter, von: v.vonMs, bis: v.bisMs),
                    clip: clipNummer, clipZeitText: clipZeit, zustand: zustand))
            }
            return ergebnis
        }

        let teile = imBereich.map { eintrag -> ZuordnungsTeil in
            let z = zeilen(fuer: eintrag.teil.id)
            return ZuordnungsTeil(teilId: eintrag.teil.id, nummer: eintrag.nummer, titel: eintrag.teil.titel,
                                  farbe: eintrag.farbe, vorschlaege: z,
                                  keinTakeSatz: z.isEmpty ? SteuerungsSaetze.keinTakeGefunden : nil)
        }
        let alle = teile.flatMap { $0.vorschlaege }
        let offen = alle.filter { $0.zustand == .offen }
        let takes = alle.filter { $0.zustand != .verworfen }.count
        return ZuordnungsAnsicht(
            kopfSatz: SteuerungsSaetze.zuordnungKopf(takes: takes, teile: teile.count, pruefen: offen.count),
            teile: teile,
            naechsterOffener: offen.map { $0.nummer }.min(),
            offene: offen.count,
            bestaetigenMoeglich: offen.isEmpty,
            bestaetigenSatz: offen.isEmpty ? nil : SteuerungsSaetze.nochPruefen(offen.count))
    }

    /// Die Wörter, die in `von` ..< `bis` anfangen, mit Leerzeichen verbunden; zu lang → gekürzt mit „…“.
    static func gehoert(_ woerter: [Wort], von: Int, bis: Int) -> String {
        let drin = woerter.filter { $0.vonMs >= von && $0.vonMs < bis }.map { $0.wort }
        let text = drin.joined(separator: " ")
        guard text.count > gehoertMaxZeichen else { return text }
        var kurz = String(text.prefix(gehoertMaxZeichen - 1))
        while kurz.last == " " { kurz.removeLast() }
        return kurz + "…"
    }
}
