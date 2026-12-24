import Foundation

// Auftrag PL1, Konzept 12 C1, Rückmeldung 22.12. „Plan“: Die Plan-Seite zeigt den Plan als Baum Kapitel → Szene → Abschnitt,
// jede Zeile klappt auf und zu. Oben steht, was für das ganze Video gilt („Gilt für alles“: Ort, Kamera, Sprech-Art).
// **Eine Zeile zeigt nur, was an ihr neu ist:** Ort, Kamera oder Sprech-Art stehen nur dort, wo der wirksame Wert (`PlanErbe`)
// anders ist als bei der Ebene darüber. Was gleich ist wie oben, steht nicht da, auch wenn die Ebene es selbst noch einmal nennt;
// es gibt keine „wie oben“-Plaketten. Eine zugeklappte Zeile fasst zusammen, was darunter liegt („3 Szenen“) und was darunter
// neu ist. Die Dauer kommt von unten nach oben (`PlanGliederung`), der Stand aus `VideoSeiteTimeline`. Die Oberfläche rechnet
// nichts; was auf- oder zugeklappt ist, merkt sich das Gerät je Video (`offen`, wird nicht abgeglichen).

/// Welche Angabe eine Plakette zeigt.
public enum PlanAngabeArt: String, Hashable, Sendable, CaseIterable {
    case ort
    case kamera
    case sprechArt
}

/// Eine Plakette an einer Zeile des Plan-Baums: „Garten“, „Kamera A“, „Frei“.
public struct PlanAngabe: Hashable, Sendable {
    public var art: PlanAngabeArt
    public var text: String

    public init(art: PlanAngabeArt, text: String) {
        self.art = art
        self.text = text
    }
}

/// Eine sichtbare Zeile des Plan-Baums.
public struct PlanBaumZeile: Hashable, Sendable {
    public var ebene: PlanEbene
    /// Schlüssel der Zeile (wie `PlanKnoten.id`; beim Abschnitt die Szene mit „-a“ und der Stelle). Damit merkt sich das Gerät auf/zu.
    public var id: String
    /// Die Kennung im Plan: Kapitel `Abschnitt.id`, Szene `Teil.id`, Abschnitt `TeilAbschnitt.id`.
    public var kennung: Kennung
    /// Einrückung: Kapitel 0, Szene 1, Abschnitt 2.
    public var tiefe: Int
    /// Was im Kreis steht: Kapitel „2“, Szene „2.1“, Abschnitt „b“.
    public var nummer: String
    /// Die ganze Kurznummer: „2“, „2.1“, „2.1 b“ (`PlanNamen.kurzname`).
    public var kurzname: String
    /// Der Name (eingegeben oder „Szene 2“).
    public var name: String
    /// Ton 1–5 des Kapitels.
    public var farbe: Int
    public var vonMs: Int
    public var bisMs: Int
    /// „1:20“
    public var dauerText: String
    /// Die Zeile hat Zeilen darunter.
    public var kannAufklappen: Bool
    /// Die Zeile ist aufgeklappt (nur, wenn sie aufklappen kann).
    public var istOffen: Bool
    /// Ort, Kamera, Sprech-Art, die an dieser Stelle neu sind (anders als bei der Ebene darüber); sonst leer.
    public var angaben: [PlanAngabe]
    /// Nur zugeklappt: was darunter liegt („3 Szenen“, „2 Abschnitte“).
    public var zusammenfassung: String?
    /// Nur zugeklappt: was darunter neu ist (jede Plakette einmal, in Reihenfolge des Plans).
    public var darunterNeu: [PlanAngabe]
    /// Nur beim Kapitel: „2 von 3 gedreht“ oder „ohne Dreh“.
    public var standText: String?
    /// Nur bei der Szene: ihr Stand.
    public var stand: VideoSeiteSzenenStand?
    /// Nur bei der Szene: „Sprechen“, „Handlung“, „B-Roll“, „Bildschirm“.
    public var artWort: String?
    /// Der Anfang des Textes: beim Abschnitt seine Sätze, bei der Szene ohne Abschnitte ihr Text oder ihre Stichworte.
    public var textAnfang: String?

    public var dauerMs: Int { max(0, bisMs - vonMs) }
}

/// Die Karte „Gilt für alles“ über dem Baum: was für das ganze Video gilt.
public struct PlanBaumKopf: Hashable, Sendable {
    /// Der Name des Orts; nil = kein Ort (dann ist die Stelle ein Eingang).
    public var ort: String?
    public var ortId: Kennung?
    /// „Kamera B“; nil = kein Wunsch (es gilt die Haupt-Kamera).
    public var kamera: String?
    /// „Ablesen“ oder „Frei“.
    public var sprechArt: String
    /// Die Sprech-Art ist die Vorgabe des Kontos (das Video nennt keine eigene).
    public var sprechArtVomKonto: Bool
}

/// Der Plan als Baum.
public struct PlanBaum: Hashable, Sendable {
    public var kopf: PlanBaumKopf
    /// Die sichtbaren Zeilen in Reihenfolge: eine Zeile steht nur da, wenn alle Zeilen darüber aufgeklappt sind.
    public var zeilen: [PlanBaumZeile]
    public var gesamtMs: Int
    /// „6:40“
    public var laengeText: String
    /// Wie viele Szenen gedreht sind; nil ohne Szene.
    public var zaehlung: SzenenZaehlung?

    /// Was an einer Stelle gilt (die drei Angaben, die erben).
    struct Wirksam: Hashable {
        var ort: Kennung?
        var kamera: KameraBuchstabe?
        var sprechArt: DrehTextModus?
    }

    /// Ein Knoten mit allem, bevor entschieden ist, was sichtbar ist.
    private struct Knoten {
        var zeile: PlanBaumZeile
        var kinder: [Knoten]
    }

    /// Der Baum eines Plans; nil ohne Plan, ohne Kapitel oder wenn der Plan zu einem anderen Video gehört.
    /// - Parameters:
    ///   - bestand: Bestand des Videos (Stand je Szene; das Video für die Sprech-Art).
    ///   - tempo: Wörter je Minute des Kanals; nil = Standard.
    ///   - vorgabe: die Sprech-Art des Kontos (`Nutzer.drehText`).
    ///   - orte: die Orte des Kontos (für die Namen; ein Ort, den es nicht gibt, bekommt keine Plakette).
    ///   - offen: die Schlüssel (`PlanBaumZeile.id`) der aufgeklappten Zeilen.
    public static func bauen(
        plan: Plan?, bestand: VideoBestand, tempo: Int?, vorgabe: DrehTextModus, orte: [Ort], offen: Set<String>
    ) -> PlanBaum? {
        guard let plan, plan.videoId == bestand.video.id, !plan.abschnitte.isEmpty else { return nil }
        let video = bestand.video
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: tempo)
        let timeline = VideoSeiteTimeline.bauen(plan: plan, bestand: bestand, tempo: tempo)
        let namen = Dictionary(orte.map { ($0.id, $0.name) }, uniquingKeysWith: { erster, _ in erster })

        func wirksam(_ stelle: ErbeStelle) -> Wirksam {
            Wirksam(
                ort: PlanErbe.ort(in: plan, stelle: stelle).ortId,
                kamera: PlanErbe.kamera(in: plan, stelle: stelle).wert,
                sprechArt: PlanErbe.sprechArt(in: plan, video: video, vorgabe: vorgabe, stelle: stelle).wert)
        }
        func neu(_ hier: Wirksam, oben: Wirksam) -> [PlanAngabe] {
            angaben(hier: hier, oben: oben, ortName: { namen[$0] })
        }

        let ganz = wirksam(ErbeStelle())
        var kapitelKnoten: [Knoten] = []
        for (k, eintrag) in gliederung.kapitel.enumerated() where k < plan.abschnitte.count {
            let kapitel = plan.abschnitte[k]
            let kapitelWirksam = wirksam(ErbeStelle(kapitel: kapitel))
            let kapitelZeit = timeline?.kapitel.first { $0.id == eintrag.kapitel.id }
            var szenenKnoten: [Knoten] = []
            for (s, szenenEintrag) in eintrag.szenen.enumerated() where s < kapitel.teile.count {
                let szene = kapitel.teile[s]
                let szeneWirksam = wirksam(ErbeStelle(kapitel: kapitel, szene: szene))
                let szeneZeit = timeline?.szenen.first { $0.id == szene.id }
                let gueltig = PlanGliederung.gueltigeAbschnitte(von: szene)
                var abschnittKnoten: [Knoten] = []
                for (a, unter) in szenenEintrag.abschnitte.enumerated() where a < gueltig.count {
                    let abschnitt = gueltig[a]
                    let hier = wirksam(ErbeStelle(kapitel: kapitel, szene: szene, abschnitt: abschnitt))
                    abschnittKnoten.append(Knoten(
                        zeile: zeile(
                            unter, kennung: abschnitt.id, tiefe: 2, nummer: PlanNamen.buchstabe(a),
                            kurzname: PlanNamen.kurzname(kapitel: k, szene: s, abschnitt: a),
                            angaben: neu(hier, oben: szeneWirksam),
                            textAnfang: VideoSeiteTimeline.textAnfang(PlanGliederung.saetze(von: szene, abschnitt: a))),
                        kinder: []))
                }
                var szeneZeile = zeile(
                    szenenEintrag.szene, kennung: szene.id, tiefe: 1, nummer: PlanNamen.kurzname(kapitel: k, szene: s),
                    kurzname: PlanNamen.kurzname(kapitel: k, szene: s), angaben: neu(szeneWirksam, oben: kapitelWirksam),
                    textAnfang: abschnittKnoten.isEmpty ? (szeneZeit?.liedtext ?? szeneZeit?.thema) : nil)
                szeneZeile.stand = szeneZeit?.stand
                szeneZeile.artWort = PlanSeite.artWort(szene.art)
                szenenKnoten.append(Knoten(zeile: szeneZeile, kinder: abschnittKnoten))
            }
            var kapitelZeile = zeile(
                eintrag.kapitel, kennung: kapitel.id, tiefe: 0, nummer: PlanNamen.kurzname(kapitel: k),
                kurzname: PlanNamen.kurzname(kapitel: k), angaben: neu(kapitelWirksam, oben: ganz), textAnfang: nil)
            kapitelZeile.standText = PlanSeite.standText(zuDrehen: kapitelZeit?.zuDrehen ?? 0, gedreht: kapitelZeit?.gedreht ?? 0)
            kapitelKnoten.append(Knoten(zeile: kapitelZeile, kinder: szenenKnoten))
        }

        var zeilen: [PlanBaumZeile] = []
        for knoten in kapitelKnoten { sichtbar(knoten, offen: offen, in: &zeilen) }
        let kopf = PlanBaumKopf(
            ort: ganz.ort.flatMap { namen[$0] }, ortId: ganz.ort, kamera: PlanSeite.kameraText(ganz.kamera),
            sprechArt: Bearbeiten.sprechArtWort(ganz.sprechArt ?? vorgabe),
            sprechArtVomKonto: PlanErbe.sprechArt(in: plan, video: video, vorgabe: vorgabe, stelle: ErbeStelle()).istVorgabe)
        return PlanBaum(
            kopf: kopf, zeilen: zeilen, gesamtMs: gliederung.gesamtMs, laengeText: DauerText.uhr(ms: gliederung.gesamtMs),
            zaehlung: timeline?.zaehlung)
    }

    /// Die Plaketten einer Stelle: jede der drei Angaben, deren wirksamer Wert anders ist als bei der Ebene darüber (die einzige
    /// Stelle dieser Regel). Ein Ort ohne Namen (nicht in der Liste der Orte) bekommt keine.
    static func angaben(hier: Wirksam, oben: Wirksam, ortName: (Kennung) -> String?) -> [PlanAngabe] {
        var liste: [PlanAngabe] = []
        if hier.ort != oben.ort, let ort = hier.ort, let name = ortName(ort) {
            liste.append(PlanAngabe(art: .ort, text: name))
        }
        if hier.kamera != oben.kamera, let text = PlanSeite.kameraText(hier.kamera) {
            liste.append(PlanAngabe(art: .kamera, text: text))
        }
        if hier.sprechArt != oben.sprechArt, let art = hier.sprechArt {
            liste.append(PlanAngabe(art: .sprechArt, text: Bearbeiten.sprechArtWort(art)))
        }
        return liste
    }

    /// Welche Zeilen beim ersten Öffnen aufgeklappt sind: das erste Kapitel, das noch nicht fertig gedreht ist (sonst keins).
    /// Die Video-Seite beginnt ganz zugeklappt (leere Menge).
    public static func anfangsOffen(plan: Plan?, bestand: VideoBestand, tempo: Int?) -> Set<String> {
        guard let timeline = VideoSeiteTimeline.bauen(plan: plan, bestand: bestand, tempo: tempo),
              let erstes = timeline.kapitel.first(where: { $0.gedreht < $0.zuDrehen })
        else { return [] }
        return [erstes.id]
    }

    /// Ein Tipp auf eine Zeile: aufgeklappt wird zugeklappt und umgekehrt. Was darunter offen war, bleibt gemerkt.
    public static func umschalten(_ id: String, offen: Set<String>) -> Set<String> {
        var neu = offen
        if neu.contains(id) { neu.remove(id) } else { neu.insert(id) }
        return neu
    }

    /// „1 Szene“, „3 Szenen“, „2 Abschnitte“.
    static func anzahlText(_ anzahl: Int, ebene: PlanEbene) -> String {
        let wort: String
        switch ebene {
        case .kapitel: wort = "Kapitel"
        case .szene: wort = anzahl == 1 ? "Szene" : "Szenen"
        case .abschnitt: wort = anzahl == 1 ? "Abschnitt" : "Abschnitte"
        }
        return String(anzahl) + " " + wort
    }

    private static func zeile(
        _ knoten: PlanKnoten, kennung: Kennung, tiefe: Int, nummer: String, kurzname: String, angaben: [PlanAngabe],
        textAnfang: String?
    ) -> PlanBaumZeile {
        PlanBaumZeile(
            ebene: knoten.ebene, id: knoten.id, kennung: kennung, tiefe: tiefe, nummer: nummer, kurzname: kurzname,
            name: knoten.name, farbe: knoten.farbe, vonMs: knoten.vonMs, bisMs: knoten.bisMs,
            dauerText: DauerText.uhr(ms: knoten.dauerMs), kannAufklappen: false, istOffen: false, angaben: angaben,
            zusammenfassung: nil, darunterNeu: [], standText: nil, stand: nil, artWort: nil, textAnfang: textAnfang)
    }

    /// Hängt die Zeile an und, wenn sie offen ist, ihre Kinder; zugeklappt bekommt sie die Zusammenfassung.
    private static func sichtbar(_ knoten: Knoten, offen: Set<String>, in zeilen: inout [PlanBaumZeile]) {
        var zeile = knoten.zeile
        zeile.kannAufklappen = !knoten.kinder.isEmpty
        zeile.istOffen = zeile.kannAufklappen && offen.contains(zeile.id)
        if zeile.kannAufklappen && !zeile.istOffen {
            let kinderEbene = knoten.kinder[0].zeile.ebene
            zeile.zusammenfassung = anzahlText(knoten.kinder.count, ebene: kinderEbene)
            var gesehen = Set<PlanAngabe>()
            for angabe in alleAngaben(unter: knoten) where !gesehen.contains(angabe) {
                gesehen.insert(angabe)
                zeile.darunterNeu.append(angabe)
            }
        }
        zeilen.append(zeile)
        guard zeile.istOffen else { return }
        for kind in knoten.kinder { sichtbar(kind, offen: offen, in: &zeilen) }
    }

    /// Alle Plaketten unter einem Knoten, in Reihenfolge des Plans.
    private static func alleAngaben(unter knoten: Knoten) -> [PlanAngabe] {
        var liste: [PlanAngabe] = []
        for kind in knoten.kinder {
            liste.append(contentsOf: kind.zeile.angaben)
            liste.append(contentsOf: alleAngaben(unter: kind))
        }
        return liste
    }
}
