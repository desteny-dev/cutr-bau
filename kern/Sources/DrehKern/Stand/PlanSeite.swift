import Foundation

// Auftrag D10, Video-Seite: Die Video-Seite zeigt vom Plan nur Gliederung und Thema. Ein Tipp auf den Plan öffnet die eigene
// Plan-Seite: Kapitel → Szene → Abschnitt mit Text, Dauer, Kamera-Wunsch und Stand je Bereich. Eine zweite Seite „Plan erstellen“
// lässt Claude über MCP planen (Zustand „Claude plant…“) und fragt die Sprech-Art (Ablesen · Frei). Ohne KI zeigt sie, was fehlt
// und wie man verbindet (Konto → Claude verbinden). Eine spätere eingebaute KI ist eine weitere Quelle (`PlanQuelle`), ohne Umbau;
// heute wird nichts gesperrt. Zeiten, Stand und Zählung kommen aus `VideoSeiteTimeline` (eine Quelle). Die Oberfläche rechnet nichts.

// MARK: - Plan-Seite

/// Ein Abschnitt (dritte Ebene) auf der Plan-Seite.
public struct PlanSeiteAbschnitt: Hashable, Sendable {
    public var id: String
    public var name: String
    public var dauerText: String
    /// „Kamera B“; nil, wenn es keinen Wunsch gibt (es gilt der der Szene, der steht dann an der Szene).
    public var kameraText: String?
    /// Die Sätze des Abschnitts.
    public var saetze: [String]
}

/// Eine Szene auf der Plan-Seite.
public struct PlanSeiteSzene: Hashable, Sendable {
    public var id: Kennung
    public var name: String
    public var nummer: Int
    /// „0:08–0:20“
    public var zeitText: String
    public var dauerText: String
    public var stand: VideoSeiteSzenenStand
    /// Was für eine Szene: „Sprechen“, „Handlung“, „B-Roll“, „Bildschirm“.
    public var artWort: String
    /// „Kamera A“; nil ohne Wunsch.
    public var kameraText: String?
    public var stichworte: [String]
    /// Die Sätze der Szene, wenn sie keine Abschnitte hat; sonst leer (die Sätze stehen in den Abschnitten).
    public var saetze: [String]
    public var abschnitte: [PlanSeiteAbschnitt]
}

/// Ein Kapitel auf der Plan-Seite.
public struct PlanSeiteKapitel: Hashable, Sendable {
    public var id: String
    public var name: String
    public var nummer: Int
    /// Ton 1–5.
    public var farbe: Int
    public var zeitText: String
    public var dauerText: String
    /// Stand des Bereichs: „2 von 3 gedreht“; „ohne Dreh“, wenn keine Szene gedreht wird.
    public var standText: String
    public var szenen: [PlanSeiteSzene]
}

/// Die ganze Plan-Seite.
public struct PlanSeite: Hashable, Sendable {
    public var kapitel: [PlanSeiteKapitel]
    /// „2:15“
    public var laengeText: String
    /// „Gedreht 1 von 4“
    public var standText: String
    public var zaehlung: SzenenZaehlung

    /// Das Wort einer Szenen-Art.
    public static func artWort(_ art: TeilArt) -> String {
        switch art {
        case .sprechen: return "Sprechen"
        case .handlung: return "Handlung"
        case .bRoll: return "B-Roll"
        case .bildschirm: return "Bildschirm"
        }
    }

    /// „Kamera A“; nil ohne Wunsch.
    public static func kameraText(_ kamera: KameraBuchstabe?) -> String? {
        kamera.map { "Kamera " + $0.rawValue }
    }

    /// „2 von 3 gedreht“ oder „ohne Dreh“.
    public static func standText(zuDrehen: Int, gedreht: Int) -> String {
        zuDrehen == 0 ? "ohne Dreh" : String(gedreht) + " von " + String(zuDrehen) + " gedreht"
    }

    /// Die Plan-Seite; nil ohne Plan oder ohne Szene (dann führt die Video-Seite zu „Plan erstellen“).
    public static func bauen(plan: Plan?, bestand: VideoBestand, tempo: Int?) -> PlanSeite? {
        guard let plan, let timeline = VideoSeiteTimeline.bauen(plan: plan, bestand: bestand, tempo: tempo) else { return nil }
        let teile = Dictionary(plan.alleTeile.map { ($0.id, $0) }, uniquingKeysWith: { erster, _ in erster })
        var kapitelListe: [PlanSeiteKapitel] = []
        for kap in timeline.kapitel {
            var szenen: [PlanSeiteSzene] = []
            for szene in kap.szenen {
                guard let teil = teile[szene.id] else { continue }
                let gueltig = PlanGliederung.gueltigeAbschnitte(von: teil)
                var abschnitte: [PlanSeiteAbschnitt] = []
                for (stelle, unter) in szene.abschnitte.enumerated() {
                    let wunsch = stelle < gueltig.count ? gueltig[stelle].kameraWunsch : nil
                    abschnitte.append(PlanSeiteAbschnitt(
                        id: unter.id, name: unter.name, dauerText: unter.dauerText, kameraText: kameraText(wunsch),
                        saetze: PlanGliederung.saetze(von: teil, abschnitt: stelle)))
                }
                let saetze = abschnitte.isEmpty
                    ? teil.text.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                    : []
                szenen.append(PlanSeiteSzene(
                    id: szene.id, name: szene.name, nummer: szene.nummer, zeitText: szene.zeitText, dauerText: szene.dauerText,
                    stand: szene.stand, artWort: artWort(teil.art), kameraText: kameraText(teil.kameraWunsch),
                    stichworte: teil.stichworte, saetze: saetze, abschnitte: abschnitte))
            }
            kapitelListe.append(PlanSeiteKapitel(
                id: kap.id, name: kap.name, nummer: kap.nummer, farbe: kap.farbe, zeitText: kap.zeitText,
                dauerText: DauerText.uhr(ms: max(0, kap.bisMs - kap.vonMs)),
                standText: standText(zuDrehen: kap.zuDrehen, gedreht: kap.gedreht), szenen: szenen))
        }
        return PlanSeite(
            kapitel: kapitelListe, laengeText: timeline.laengeText, standText: "Gedreht " + timeline.zaehlung.text,
            zaehlung: timeline.zaehlung)
    }
}

// MARK: - Plan erstellen

/// Wer plant. Heute nur Claude über MCP; eine spätere eingebaute KI (Premium) kommt als weiterer Fall dazu, ohne Umbau der Seite.
public enum PlanQuelle: String, Hashable, Sendable, CaseIterable {
    /// Claude über MCP: Die App legt einen `ClaudeAuftrag` an, Claude erledigt ihn in seinem eigenen Konto.
    case claude

    public var name: String {
        switch self {
        case .claude: return "Claude"
        }
    }
}

/// Wo „Plan erstellen“ steht.
public enum PlanErstellenStand: Hashable, Sendable {
    /// Keine KI verbunden: Die Seite zeigt, was fehlt, und den Weg Konto → Claude verbinden. Von Hand planen geht immer.
    case keineKI
    /// Verbunden, noch nicht gestartet: „Planen lassen“.
    case bereit(PlanQuelle)
    /// Ein Auftrag liegt offen (G2, A11): „Wartet auf Claude“. Er wartet, bis Claude ihn in einem Chat abholt; die Seite sagt, wie.
    case plant(PlanQuelle)
    /// Ein Vorschlag liegt vor: übernehmen oder verwerfen.
    case vorschlag(PlanQuelle)
    /// Der Auftrag ist erledigt und der Plan steht im Video (E01).
    case planDa(PlanQuelle)
    /// Der Auftrag ging nicht an den Server (E01): Die Seite sagt warum und bietet „Noch einmal“.
    case fehler(PlanFehler)
    /// Der Auftrag ist erledigt, aber Claude hat keinen Plan geschrieben (G2, A11): Die Seite zeigt Claudes Antwort („kein Plan, weil …“).
    case keinPlanGeschrieben(PlanQuelle)
}

/// Warum „Planen lassen“ nicht ging.
public enum PlanFehler: Hashable, Sendable {
    /// Kein Netz oder der Server antwortet nicht: später noch einmal.
    case keinNetz
    /// Der Server hat den Auftrag nicht angenommen.
    case abgelehnt
    /// Die Sitzung ist abgelaufen: neu anmelden.
    case abgemeldet

    public init(_ fehler: NetzFehler) {
        switch fehler {
        case .keinNetz, .serverFehler: self = .keinNetz
        case .abgemeldet: self = .abgemeldet
        case .abgelehnt, .antwortUnlesbar: self = .abgelehnt
        }
    }

    public var titel: String {
        switch self {
        case .keinNetz, .abgelehnt: return "Planen ging nicht"
        case .abgemeldet: return "Du bist abgemeldet"
        }
    }

    public var zeile: String {
        switch self {
        case .keinNetz: return "Kein Netz oder der Server antwortet nicht. Dein Video bleibt, versuch es gleich noch einmal."
        case .abgelehnt: return "Der Server hat den Auftrag nicht angenommen. Dein Video bleibt, versuch es noch einmal."
        case .abgemeldet: return "Melde dich wieder an, dann kann Claude planen."
        }
    }
}

/// Die Seite „Plan erstellen“: Stand, Texte und welche Knöpfe es gibt.
public struct PlanErstellen: Hashable, Sendable {
    public var stand: PlanErstellenStand
    public var modus: DrehTextModus
    /// Die große Zeile oben.
    public var titel: String
    /// Eine Zeile darunter: was passiert oder was fehlt.
    public var zeile: String
    /// Der Hauptknopf; nil, wenn gerade geplant wird.
    public var hauptKnopf: String?
    /// Ein zweiter Weg, wenn der Hauptknopf zum Verbinden führt: den Auftrag trotzdem anlegen (er wartet, bis Claude verbunden ist).
    /// nil in allen anderen Ständen. Nichts wird gesperrt.
    public var trotzdemKnopf: String?
    /// „Selbst schreiben“ führt zur Plan-Seite, die man von Hand bearbeitet (PE: nichts wird gesperrt, Claude ist kein Muss).
    public var vonHandKnopf: String { "Selbst schreiben" }
    /// Die Sprech-Art kann man wählen, solange nicht geplant wird.
    public var modusWaehlbar: Bool
    /// G2 (A11): Das Feld „Worum geht's?“ steht auf der Seite (überall, wo man einen neuen Auftrag anlegen kann).
    public var fragtThema = false
    /// G2 (A11): Worum es im offenen Auftrag geht (aus seinen Angaben); nil, wenn nichts angegeben ist.
    public var thema: String?
    /// G2 (A11): Der Satz, den man zu Claude sagt, damit er den Auftrag abholt (steht, solange der Auftrag wartet).
    public var abholSatz: String?
    /// G2 (A11): Der Knopf, der diesen Satz kopiert; nil, wenn kein Auftrag wartet.
    public var kopierKnopf: String?
    /// G2 (A11): Was der Kopier-Knopf kurz zeigt, nachdem er kopiert hat.
    public var kopiertText: String { "Kopiert" }
    /// G2 (A11): Der Knopf, der den wartenden Auftrag zurücknimmt („Abbrechen“); nil, wenn kein Auftrag wartet.
    public var abbrechenKnopf: String?
    /// G2 (A11): Claudes Antwort zum erledigten Auftrag, wenn er eine geschrieben hat.
    public var antwort: String?

    /// Die Wörter der Sprech-Art.
    public static func modusWort(_ modus: DrehTextModus) -> String {
        switch modus {
        case .ablesen: return "Ablesen"
        case .frei: return "Frei sprechen"
        }
    }

    /// Eine Zeile zur Sprech-Art: was sie für den Plan bedeutet.
    public static func modusZeile(_ modus: DrehTextModus) -> String {
        switch modus {
        case .ablesen: return "Ganze Sätze zum Ablesen"
        case .frei: return "Nur Stichworte, du sprichst frei"
        }
    }

    /// Der Stand aus den Daten: verbundene Quelle (nil = keine) und der jüngste Auftrag „Plan erstellen“ dieses Videos.
    public static func stand(quelle: PlanQuelle?, auftrag: ClaudeAuftrag?) -> PlanErstellenStand {
        stand(verbindung: quelle.map { .verbunden($0) } ?? .keine, auftrag: auftrag, planVorhanden: false, fehler: nil)
    }

    /// Der Stand aus allen Daten (E01). Die Reihenfolge ist die Regel:
    /// 1. Ein Auftrag liegt offen → „Wartet auf Claude“ (auch wenn die Liste der Verbindungen gerade fehlt).
    /// 2. Ein Vorschlag wartet auf eine Entscheidung → „Vorschlag ansehen“.
    /// 3. Das Senden ging schief → der Fehler mit „Noch einmal“.
    /// 4. Der jüngste Auftrag ist erledigt und der Plan steht → „Plan ist da“.
    /// 5. Der jüngste Auftrag ist erledigt und es gibt keinen Plan → „Kein Plan geschrieben“ mit Claudes Antwort (G2, A11).
    /// 6. Sonst: keine KI verbunden → der Weg zum Verbinden; unbekannt (nicht gefragt, kein Netz) oder verbunden → „Planen lassen“.
    /// `planVorhanden`: Der Plan des Videos hat mindestens einen Abschnitt (`hatPlan`).
    public static func stand(
        verbindung: KIVerbindung, auftrag: ClaudeAuftrag?, planVorhanden: Bool, fehler: PlanFehler?
    ) -> PlanErstellenStand {
        let quelle: PlanQuelle
        switch verbindung {
        case .verbunden(let q): quelle = q
        case .unbekannt, .keine: quelle = .claude
        }
        if let auftrag, auftrag.art == .planErstellen {
            switch auftrag.status {
            case .offen: return .plant(quelle)
            case .erledigt:
                if auftrag.vorschlag != nil && auftrag.vorschlagEntscheidung == nil { return .vorschlag(quelle) }
            case .vonHand: break
            }
        }
        if let fehler { return .fehler(fehler) }
        if let auftrag, auftrag.art == .planErstellen, auftrag.status == .erledigt {
            return planVorhanden ? .planDa(quelle) : .keinPlanGeschrieben(quelle)
        }
        if verbindung == .keine { return .keineKI }
        return .bereit(quelle)
    }

    /// Hat das Video einen Plan, den man ansehen kann (mindestens ein Abschnitt)?
    public static func hatPlan(_ plan: Plan?) -> Bool {
        !(plan?.abschnitte.isEmpty ?? true)
    }

    /// Der jüngste Auftrag „Plan erstellen“ eines Videos aus der Liste der Aufträge.
    public static func juengsterAuftrag(videoId: Kennung, in liste: [AuftragStand]) -> ClaudeAuftrag? {
        liste.map(\.auftrag)
            .filter { $0.videoId == videoId && $0.art == .planErstellen }
            .max { $0.angelegtAm < $1.angelegtAm }
    }

    // MARK: G2 (A11) – ehrlicher Zustand, Thema, Antwort

    /// Der Satz, den man in Claude sagt, damit er den wartenden Auftrag abholt.
    public static let abholSatzText = "Plane mein Video"
    /// Die Beschriftung des Pflicht-Felds und was darin steht, solange es leer ist.
    public static let themaTitel = "Worum geht's?"
    public static let themaHinweis = "Kurz in einem Satz"
    /// So viele Zeichen nimmt das Feld höchstens (der Rest wird abgeschnitten).
    public static let themaMaxZeichen = 200
    private static let themaVorsatz = "Worum geht's: "
    private static let modusVorsatz = "Sprech-Art: "

    /// Das Thema, wie es in den Auftrag kommt: Leerraum und Zeilenumbrüche zu einem Leerzeichen, auf `themaMaxZeichen` gekürzt;
    /// nil, wenn nichts Lesbares drinsteht (dann ist das Pflicht-Feld nicht ausgefüllt).
    public static func themaBereinigt(_ roh: String) -> String? {
        let stuecke = roh.split(whereSeparator: { $0.isWhitespace })
        let text = stuecke.joined(separator: " ")
        guard !text.isEmpty else { return nil }
        return String(text.prefix(themaMaxZeichen))
    }

    /// „Planen lassen“ geht nur mit ausgefülltem Feld „Worum geht's?“.
    public static func planenErlaubt(thema: String) -> Bool {
        themaBereinigt(thema) != nil
    }

    /// Die Angaben im Auftrag (Claude liest sie mit `auftraege_offen`): das Thema und die Sprech-Art, je eine Zeile.
    public static func angaben(thema: String?, modus: DrehTextModus) -> String {
        var zeilen: [String] = []
        if let thema, let bereinigt = themaBereinigt(thema) { zeilen.append(themaVorsatz + bereinigt) }
        zeilen.append(modusVorsatz + modusWort(modus))
        return zeilen.joined(separator: "\n")
    }

    /// Das Thema aus den Angaben eines Auftrags; nil, wenn keins drinsteht (ältere Aufträge).
    public static func thema(ausAngaben angaben: String) -> String? {
        for zeile in angaben.split(separator: "\n", omittingEmptySubsequences: true) where zeile.hasPrefix(themaVorsatz) {
            return themaBereinigt(String(zeile.dropFirst(themaVorsatz.count)))
        }
        return nil
    }

    /// Claudes Antwort zum Auftrag (ohne Leerraum am Rand); nil, wenn keine da ist.
    public static func antwort(_ auftrag: ClaudeAuftrag?) -> String? {
        guard let text = auftrag?.antwortText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    /// Die Seite zu einem Stand. Mit dem jüngsten Auftrag dieses Videos kommen Thema und Antwort dazu.
    public static func bauen(stand: PlanErstellenStand, modus: DrehTextModus, auftrag: ClaudeAuftrag? = nil) -> PlanErstellen {
        var seite = grundseite(stand: stand, modus: modus)
        switch stand {
        case .keineKI, .bereit, .fehler, .keinPlanGeschrieben:
            seite.fragtThema = true
        case .plant:
            seite.thema = auftrag.flatMap { thema(ausAngaben: $0.angaben) }
            seite.abholSatz = abholSatzText
            seite.kopierKnopf = "Satz kopieren"
            seite.abbrechenKnopf = "Abbrechen"
        case .vorschlag, .planDa:
            break
        }
        switch stand {
        case .planDa, .keinPlanGeschrieben: seite.antwort = antwort(auftrag)
        default: break
        }
        if case .keinPlanGeschrieben = stand, seite.antwort == nil {
            seite.zeile = "Dazu steht keine Antwort da. Versuch es noch einmal."
        }
        return seite
    }

    private static func grundseite(stand: PlanErstellenStand, modus: DrehTextModus) -> PlanErstellen {
        switch stand {
        case .keineKI:
            return PlanErstellen(
                stand: stand, modus: modus, titel: "Keine KI verbunden",
                zeile: "Zum Planen lassen: Konto → Claude verbinden", hauptKnopf: "Claude verbinden",
                trotzdemKnopf: "Trotzdem planen lassen", modusWaehlbar: true)
        case .bereit(let quelle):
            return PlanErstellen(
                stand: stand, modus: modus, titel: "Plan erstellen",
                zeile: quelle.name + " schreibt Kapitel, Szenen und Text", hauptKnopf: "Planen lassen",
                trotzdemKnopf: nil, modusWaehlbar: true)
        case .plant(let quelle):
            return PlanErstellen(
                stand: stand, modus: modus, titel: "Wartet auf " + quelle.name,
                zeile: "Öffne " + quelle.name + " und sag: „" + abholSatzText + "“", hauptKnopf: nil, trotzdemKnopf: nil,
                modusWaehlbar: false)
        case .vorschlag(let quelle):
            return PlanErstellen(
                stand: stand, modus: modus, titel: "Vorschlag von " + quelle.name,
                zeile: "Ansehen und übernehmen", hauptKnopf: "Vorschlag ansehen", trotzdemKnopf: nil, modusWaehlbar: false)
        case .planDa(let quelle):
            return PlanErstellen(
                stand: stand, modus: modus, titel: "Plan ist da",
                zeile: quelle.name + " hat geplant", hauptKnopf: "Plan ansehen", trotzdemKnopf: nil, modusWaehlbar: false)
        case .fehler(let fehler):
            return PlanErstellen(
                stand: stand, modus: modus, titel: fehler.titel, zeile: fehler.zeile,
                hauptKnopf: fehler == .abgemeldet ? "Anmelden" : "Noch einmal", trotzdemKnopf: nil, modusWaehlbar: true)
        case .keinPlanGeschrieben(let quelle):
            return PlanErstellen(
                stand: stand, modus: modus, titel: "Kein Plan geschrieben",
                zeile: quelle.name + " schreibt dazu:", hauptKnopf: "Noch einmal planen lassen", trotzdemKnopf: nil,
                modusWaehlbar: true)
        }
    }

    /// Der Auftrag, den „Planen lassen“ anlegt (Thema und Sprech-Art stehen in den Angaben).
    public static func auftrag(
        videoId: Kennung, modus: DrehTextModus, thema: String? = nil, jetzt: Zeitpunkt, id: Kennung = Kennung()
    ) -> ClaudeAuftrag {
        ClaudeAuftrag(
            id: id, videoId: videoId, art: .planErstellen, angaben: angaben(thema: thema, modus: modus), angelegtAm: jetzt)
    }
}

// MARK: - Schneiden

/// Der Einstieg „Schneiden“ auf der Video-Seite (D10). Seit E06 führt er zum Rohschnitt zum Ansehen (nur Abspielen);
/// das Schneiden von Hand kommt später. Was die Seite zeigt: `SchneidenInhalt` (Rohschnitt/SchneidenInhalt.swift).
public enum SchneidenEinstieg {
    public static let titel = "Schneiden"
    public static let zeile = "Rohschnitt ansehen"
    /// Der Einstieg ist sichtbar, sobald es einen Take gibt (vorher gibt es nichts zu schneiden).
    public static func sichtbar(zaehlung: SzenenZaehlung?) -> Bool { (zaehlung?.gedreht ?? 0) > 0 }
}
