import Foundation

// Auftrag FS1 (Konzept 13, 3.1; Skizzen 01, 02, 03, 05, 09; Rückmeldung 24.12.): die Info-Zone der Film-Seite. Ein Blick, und man weiß,
// wo man steht. Nach Jonathans Rückmeldung steht IMMER zuerst der Name der Stelle als eine durchgehende Zeile (das Kennmerkmal), darunter
// die Details. Die Werte reichen für alle drei Darstellungen (A: eine große Zeile und das Take-Feld; B: der Weg durch den Plan; C: die
// Klappe); welche es wird, wählt Jonathan am Gerät. Die Seite rechnet nichts.
// Was nicht in ihr steht (Regel 9): Format, Datum, Ziellänge, Summen, Akku, Speicher, Werte der Kamera, Hinweis-Sätze.

/// Die Ebene, deren Name groß steht (Regel 1).
public enum InfoZonenEbene: String, Hashable, Sendable, CaseIterable {
    /// Normal: die Szene.
    case szene
    /// Ein Kapitel ohne Szenen: das Kapitel groß, klein der Video-Titel.
    case kapitel
    /// Ohne Plan: der Video-Titel groß, daneben nur das Take-Feld.
    case video
}

/// Zwei feste Höhen (Regel 7).
public enum InfoZonenForm: String, Hashable, Sendable, CaseIterable {
    /// Bereit, Aufnahme, Wiedergabe.
    case voll
    /// Quer und im Schnitt: Name, Abschnitte, Take.
    case zeile
}

/// Was gerade geschieht.
public enum InfoZonenLage: Hashable, Sendable {
    case bereit
    /// Die Aufnahme läuft seit so vielen ms (nur die Zeit ändert sich).
    case aufnahme(gelaufenMs: Int)
    /// Der Film am Zeiger wird angesehen; dieser Take ist im Bild.
    case wiedergabe(take: Int)
}

/// Ein Abschnitt der Szene als Kreis (Regel 3).
public struct InfoKreis: Hashable, Sendable {
    /// „a“, „b“ … wie auf der Plan-Seite.
    public var buchstabe: String
    public var bereichId: Kennung
    /// Grüner Haken: ein ganzer Take ist im Film.
    public var gedreht: Bool
    /// Hell: dieser Abschnitt ist dran.
    public var istDran: Bool
}

/// Das Take-Feld (Regel 5). Es ist ein Knopf: Antippen zeigt unten die Takes.
public struct InfoTake: Hashable, Sendable {
    /// Bereit und Aufnahme: der Take, den die (laufende) Aufnahme macht (vorhandene + 1). Wiedergabe: der Take im Bild.
    public var nummer: Int
    /// Die höchste Take-Nummer, die es im Bereich schon gibt (0 = keiner).
    public var vorhandene: Int
    /// Roter Punkt: die Aufnahme läuft.
    public var aufnahme: Bool
    /// Wiedergabe: dieser Take ist im Bild.
    public var imBild: Bool
    /// Was gezählt wird: „Take“, ohne Plan „Stück“ (Auftrag DR: dort zählt das Feld die Stücke).
    public var wort: String = InfoTake.take

    public static let take = "Take"
    public static let stueck = "Stück"

    /// „Take 3“.
    public var text: String { wort + " " + String(nummer) }

    /// Der Stand der Stelle in Worten (Nachtrag FP2, „eine Stelle, ein Stand“): Im Bild und bei der Aufnahme der Take; liegt noch
    /// keiner, dasselbe Wort wie auf der Titelkarte (`Titelkarte.nochNichtGedreht`); sonst der Take der nächsten Aufnahme, ausdrücklich
    /// als nächster („Als Nächstes Take 3“, Auftrag SL: Der Schnitt zeigt den Take im Film, etwa „Take 2“; ohne das Wort sah es nach einem
    /// Widerspruch aus). Info-Zone (zu und offen) und Titelkarte lesen ihn aus dieser einen Regel.
    public var stand: String {
        if imBild || aufnahme { return text }
        if vorhandene > 0 { return Self.naechsterVor + text }
        return Titelkarte.nochNichtGedreht
    }

    /// Auftrag SL: so beginnt der Take der nächsten Aufnahme (ohne Doppelpunkt: der steht nur in Zeiten).
    public static let naechsterVor = "Als Nächstes "
}

/// Was an dieser Stelle neu ist (Regel 6).
public enum InfoNeuArt: String, Hashable, Sendable, CaseIterable {
    case ort
    case kamera
    case art
}

public struct InfoNeu: Hashable, Sendable {
    public var art: InfoNeuArt
    /// „Werkbank“, „Kamera B“, „Handlung“.
    public var text: String
}

/// Eine Zeile unter dem Namen, in der Reihenfolge, in der B und C sie zeigen.
public enum InfoDetailArt: Hashable, Sendable {
    case abschnitt
    case art
    case dauer
    case take
    case neu(InfoNeuArt)
}

public struct InfoDetail: Hashable, Sendable {
    public var art: InfoDetailArt
    public var text: String
}

public struct InfoZone: Hashable, Sendable {
    /// Zeile 1, das Kennmerkmal: der Name der Stelle als eine Zeile („Wo stehen wir“). Zu lang endet er auf der Seite mit „…“.
    public var name: String
    public var ebene: InfoZonenEbene
    /// Die Nummer im Kreis vor dem Namen („2.1“), nie gekürzt; nil ohne Plan.
    public var nummer: String?
    /// Klein darüber: das Kapitel („Der Stand“) bzw. beim Kapitel ohne Szenen der Video-Titel; nil ohne Plan und in der Zeile.
    public var ueber: String?
    /// Die Nummer dazu („2“); nil beim Video-Titel.
    public var ueberNummer: String?
    /// Die Abschnitte der Szene; leer, wenn sie nur einen hat. Bei mehr als sechs der aktuelle und je zwei davor und danach.
    public var kreise: [InfoKreis]
    /// Links bzw. rechts gibt es weitere Kreise (weich ausblenden).
    public var weitereDavor: Bool
    public var weitereDanach: Bool
    /// Der Abschnitt, der dran ist („b“), und wie viele die Szene hat (3); nil, wenn sie nur einen hat.
    public var abschnitt: String?
    public var abschnittAnzahl: Int?
    /// Die Art der Szene („Sprechen“); nil ohne Plan, beim Kapitel und in der Zeile.
    public var art: String?
    /// Die Dauer des Bereichs, der dran ist („0:09“; läuft die Aufnahme „0:04 / 0:09“). Nie eine Warnung.
    public var dauer: String?
    /// Das SF-Zeichen der Art (`PlanTafel.artSymbol`); nil wie `art`.
    public var artSymbol: String? = nil
    /// Nur die geplante Dauer („0:09“), auch während der Aufnahme: Die laufende Zeit daneben zählt die Seite für sich.
    public var geplant: String? = nil
    public var take: InfoTake
    /// Was neu ist; leer = ihr Platz bleibt leer (in der Form `voll` hat er trotzdem seinen festen Platz).
    public var neu: [InfoNeu]
    /// Der Bereich hat keinen Sprechtext (Handlung, B-Roll): unten steht die Notiz groß.
    public var ohneText: Bool
    public var form: InfoZonenForm
    /// Der Bereich, dem sie folgt (nil ohne Plan).
    public var bereichId: Kennung?

    /// Der feste Platz der Zeile „Neu“ (nur in der Form `voll`).
    public var hatNeuPlatz: Bool { form == .voll }

    /// Die Details unter dem Namen, in Reihenfolge: Abschnitt, Art, Dauer, Take, Neu.
    public var details: [InfoDetail] {
        var liste: [InfoDetail] = []
        if let abschnitt, let abschnittAnzahl {
            liste.append(InfoDetail(art: .abschnitt, text: "Abschnitt " + abschnitt + " von " + String(abschnittAnzahl)))
        }
        if let art { liste.append(InfoDetail(art: .art, text: art)) }
        if let dauer { liste.append(InfoDetail(art: .dauer, text: dauer)) }
        liste.append(InfoDetail(art: .take, text: take.stand))
        for eintrag in neu { liste.append(InfoDetail(art: .neu(eintrag.art), text: eintrag.text)) }
        return liste
    }

    /// Alle Texte der Info-Zone (zum Prüfen von Regel 9).
    public var alleTexte: [String] {
        [name, nummer, ueber, ueberNummer].compactMap { $0 } + kreise.map { $0.buchstabe } + details.map { $0.text }
    }

    /// Ein Name als eine Zeile: Zeilenumbrüche und mehrfacher Leerraum werden ein Leerzeichen.
    public static func eineZeile(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }

    /// Höchstens so viele Kreise ohne Fenster.
    public static let kreiseOhneFenster = 6
    /// Kreise je Seite um den aktuellen im Fenster.
    public static let kreiseUmDenAktuellen = 2

    // MARK: Wem sie folgt (Regel 8)

    /// Läuft die Aufnahme: dem Bereich der Aufnahme. Zeigt das Bild die Kamera: der Spanne (dem ersten Bereich darin, dem noch ein ganzer
    /// Take fehlt; alles gedreht: ihrem ersten). Zeigt das Bild den Film (oder die Titelkarte): dem Zeiger.
    public static func folgt(aufnahmeBereich: Kennung?, bild: FilmBild, spanne: AufnahmeSpanne?, zeiger: Kennung?,
                             stand: FilmTakeStand) -> Kennung? {
        if let aufnahmeBereich { return aufnahmeBereich }
        if bild == .kamera, let spanne { return spanne.ersterOffener(stand: stand) ?? spanne.bereiche.first }
        return zeiger
    }

    // MARK: Bauen

    /// Die Info-Zone.
    /// - Parameters:
    ///   - plan: nil = ohne Plan (der Video-Titel groß, nur das Take-Feld; die Takes zählen dann am Video, `video.id`).
    ///   - bereichId: der Bereich, dem sie folgt (`folgt`); ein kleinster Bereich, eine Szene oder ein Kapitel ohne Szenen.
    ///   - orte: die Orte des Kontos (für den Namen im „Neu“; ein unbekannter Ort wird nicht genannt).
    public static func bauen(plan: Plan?, video: Video, tempo: Int?, stand: FilmTakeStand, bereichId: Kennung?,
                             lage: InfoZonenLage = .bereit, form: InfoZonenForm = .voll, orte: [Ort] = []) -> InfoZone {
        let gliederung = plan.map { PlanGliederung.bauen(plan: $0, tempo: tempo) }
        guard let plan, let gliederung, let bereichId,
              let stelle = PlanStelle.finden(bereichId, plan: plan, gliederung: gliederung) else {
            return InfoZone(
                name: eineZeile(video.titel), ebene: .video, nummer: nil, ueber: nil, ueberNummer: nil, kreise: [],
                weitereDavor: false, weitereDanach: false, abschnitt: nil, abschnittAnzahl: nil, art: nil, dauer: nil,
                take: takeFeld(stand: stand, bereichId: plan == nil ? video.id : (bereichId ?? video.id), lage: lage),
                neu: [], ohneText: false, form: form, bereichId: nil)
        }
        let take = takeFeld(stand: stand, bereichId: bereichId, lage: lage)
        let dauer = dauerText(planMs: stelle.knoten.dauerMs, lage: lage)
        guard let szene = stelle.szene, let szeneKnoten = stelle.szeneKnoten else {
            // Ein Kapitel ohne Szenen: das Kapitel groß, der Video-Titel klein.
            return InfoZone(
                name: eineZeile(stelle.kapitelKnoten.name), ebene: .kapitel, nummer: stelle.kurzname,
                ueber: form == .voll ? eineZeile(video.titel) : nil, ueberNummer: nil, kreise: [], weitereDavor: false,
                weitereDanach: false, abschnitt: nil, abschnittAnzahl: nil, art: nil, dauer: form == .voll ? dauer : nil,
                geplant: form == .voll ? DauerText.uhr(ms: stelle.knoten.dauerMs) : nil, take: take, neu: [], ohneText: true, form: form, bereichId: bereichId)
        }
        let abschnitte = PlanGliederung.gueltigeAbschnitte(von: szene)
        let kreisWahl = kreise(abschnitte: abschnitte, dran: stelle.abschnittStelle, stand: stand)
        let mehrere = abschnitte.count > 1
        let voll = form == .voll
        return InfoZone(
            name: eineZeile(szeneKnoten.name), ebene: .szene,
            nummer: PlanNamen.kurzname(kapitel: stelle.kapitelStelle, szene: stelle.szeneStelle),
            ueber: voll ? eineZeile(stelle.kapitelKnoten.name) : nil,
            ueberNummer: voll ? PlanNamen.kurzname(kapitel: stelle.kapitelStelle) : nil,
            kreise: kreisWahl.kreise, weitereDavor: kreisWahl.davor, weitereDanach: kreisWahl.danach,
            abschnitt: mehrere ? stelle.abschnittStelle.map { PlanNamen.buchstabe($0) } : nil,
            abschnittAnzahl: mehrere && stelle.abschnittStelle != nil ? abschnitte.count : nil,
            art: voll ? PlanSeite.artWort(szene.art) : nil,
            dauer: voll ? dauer : nil,
            artSymbol: voll ? PlanTafel.artSymbol(szene.art) : nil,
            geplant: voll ? DauerText.uhr(ms: stelle.knoten.dauerMs) : nil,
            take: take,
            neu: voll ? neu(plan: plan, bereichId: bereichId, orte: orte) : [],
            ohneText: !PlanRechnung.wirdGesprochen(szene), form: form, bereichId: bereichId)
    }

    /// Auftrag DR, ohne Plan: groß der Name des Videos, darüber, was schon da ist („3 Stücke · 0:17“), und im Feld rechts das Stück, das
    /// angesehen wird, sonst das nächste.
    public static func ohnePlan(video: Video, stuecke: [FilmFreiStueck], stueck: Int, laeuft: Bool, imBild: Bool,
                                form: InfoZonenForm = .voll) -> InfoZone {
        // Ein Stück, das gerade entsteht, hat noch keine Länge und zählt noch nicht.
        let zahl = stuecke.filter { $0.dauerMs > 0 }.count
        let dauer = DauerText.uhr(ms: stuecke.reduce(0) { $0 + max(0, $1.dauerMs) })
        let bisher = zahl == 0 ? nochNichtsGedreht : String(zahl) + (zahl == 1 ? " Stück · " : " Stücke · ") + dauer
        return InfoZone(
            name: eineZeile(video.titel), ebene: .video, nummer: nil, ueber: form == .voll ? bisher : nil, ueberNummer: nil,
            kreise: [], weitereDavor: false, weitereDanach: false, abschnitt: nil, abschnittAnzahl: nil, art: nil, dauer: nil,
            take: InfoTake(nummer: stueck, vorhandene: zahl, aufnahme: laeuft, imBild: imBild && !laeuft, wort: InfoTake.stueck),
            neu: [], ohneText: false, form: form, bereichId: nil)
    }

    /// Ohne Plan, bevor es ein Stück gibt.
    public static let nochNichtsGedreht = "Noch nichts gedreht"

    static func takeFeld(stand: FilmTakeStand, bereichId: Kennung, lage: InfoZonenLage) -> InfoTake {
        let vorhandene = stand.hoechsterTake[bereichId] ?? 0
        switch lage {
        case .bereit:
            return InfoTake(nummer: stand.naechsterTake(bereichId), vorhandene: vorhandene, aufnahme: false, imBild: false)
        case .aufnahme:
            return InfoTake(nummer: stand.naechsterTake(bereichId), vorhandene: vorhandene, aufnahme: true, imBild: false)
        case .wiedergabe(let nummer):
            return InfoTake(nummer: nummer, vorhandene: vorhandene, aufnahme: false, imBild: true)
        }
    }

    static func dauerText(planMs: Int, lage: InfoZonenLage) -> String {
        let geplant = DauerText.uhr(ms: planMs)
        if case .aufnahme(let gelaufen) = lage { return DauerText.uhr(ms: max(0, gelaufen)) + " / " + geplant }
        return geplant
    }

    /// Die Kreise einer Szene (Regel 3). Nur ein Abschnitt (oder keiner): keine Kreise.
    static func kreise(abschnitte: [TeilAbschnitt], dran: Int?, stand: FilmTakeStand)
        -> (kreise: [InfoKreis], davor: Bool, danach: Bool) {
        guard abschnitte.count > 1 else { return ([], false, false) }
        var von = 0
        var bis = abschnitte.count - 1
        if abschnitte.count > kreiseOhneFenster {
            let mitte = dran ?? 0
            von = max(0, mitte - kreiseUmDenAktuellen)
            bis = min(abschnitte.count - 1, mitte + kreiseUmDenAktuellen)
        }
        let kreise = (von...bis).map { stelle in
            InfoKreis(buchstabe: PlanNamen.buchstabe(stelle), bereichId: abschnitte[stelle].id,
                      gedreht: stand.istGedreht(abschnitte[stelle].id), istDran: stelle == dran)
        }
        return (kreise, von > 0, bis < abschnitte.count - 1)
    }

    /// Was an diesem Bereich anders ist als im Kapitel darüber (Auftrag FP: „nur, was sich gegenüber dem Kapitel ändert“): Ort und
    /// Kamera, je der wirksame Wert (`PlanErbe`), wenn er nicht der des Kapitels ist. Hat das Kapitel selbst keinen Wert, gilt der
    /// am Anfang des Kapitels (sein erster kleinster Bereich). Die Art steht schon als eigenes Feld da. Ein unbekannter Ort oder
    /// keiner wird nicht genannt.
    public static func neu(plan: Plan, bereichId: Kennung, orte: [Ort]) -> [InfoNeu] {
        guard let stelle = erbe(plan: plan, bereichId: bereichId), let kapitel = stelle.kapitel else { return [] }
        let imKapitel = ErbeStelle(kapitel: kapitel)
        let anfang = kapitel.teile.first.map { szene in
            ErbeStelle(kapitel: kapitel, szene: szene, abschnitt: PlanGliederung.gueltigeAbschnitte(von: szene).first)
        }
        var liste: [InfoNeu] = []
        let ortId = PlanErbe.ort(in: plan, stelle: stelle).ortId
        let ortKapitel = PlanErbe.ort(in: plan, stelle: imKapitel).ortId ?? anfang.flatMap { PlanErbe.ort(in: plan, stelle: $0).ortId }
        if let ortId, ortId != ortKapitel, let ort = orte.first(where: { $0.id == ortId }) {
            liste.append(InfoNeu(art: .ort, text: eineZeile(ort.name)))
        }
        let kamera = PlanErbe.kamera(in: plan, stelle: stelle).wert
        let kameraKapitel = PlanErbe.kamera(in: plan, stelle: imKapitel).wert ?? anfang.flatMap { PlanErbe.kamera(in: plan, stelle: $0).wert }
        if let kamera, kamera != kameraKapitel, let text = PlanSeite.kameraText(kamera) {
            liste.append(InfoNeu(art: .kamera, text: text))
        }
        return liste
    }

    /// Die Stelle eines kleinsten Bereichs (Szene oder Abschnitt) für `PlanErbe`; nil, wenn der Plan ihn nicht kennt.
    static func erbe(plan: Plan, bereichId: Kennung) -> ErbeStelle? {
        for kapitel in plan.abschnitte {
            for szene in kapitel.teile {
                let abschnitt = szene.abschnitte?.first { $0.id == bereichId }
                guard szene.id == bereichId || abschnitt != nil else { continue }
                return ErbeStelle(kapitel: kapitel, szene: szene, abschnitt: abschnitt)
            }
        }
        return nil
    }
}
