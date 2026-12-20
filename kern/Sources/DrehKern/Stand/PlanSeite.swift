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
    /// Ein Auftrag läuft: „Claude plant…“.
    case plant(PlanQuelle)
    /// Ein Vorschlag liegt vor: übernehmen oder verwerfen.
    case vorschlag(PlanQuelle)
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
    /// „Von Hand planen“ steht immer da (nichts wird gesperrt).
    public var vonHandKnopf: String { "Von Hand planen" }
    /// Die Sprech-Art kann man wählen, solange nicht geplant wird.
    public var modusWaehlbar: Bool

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
        guard let quelle else { return .keineKI }
        guard let auftrag, auftrag.art == .planErstellen else { return .bereit(quelle) }
        switch auftrag.status {
        case .offen: return .plant(quelle)
        case .erledigt:
            if auftrag.vorschlag != nil && auftrag.vorschlagEntscheidung == nil { return .vorschlag(quelle) }
            return .bereit(quelle)
        case .vonHand: return .bereit(quelle)
        }
    }

    public static func bauen(stand: PlanErstellenStand, modus: DrehTextModus) -> PlanErstellen {
        switch stand {
        case .keineKI:
            return PlanErstellen(
                stand: stand, modus: modus, titel: "Keine KI verbunden",
                zeile: "Zum Planen lassen: Konto → Claude verbinden", hauptKnopf: "Claude verbinden", modusWaehlbar: true)
        case .bereit(let quelle):
            return PlanErstellen(
                stand: stand, modus: modus, titel: "Plan erstellen",
                zeile: quelle.name + " schreibt Kapitel, Szenen und Text", hauptKnopf: "Planen lassen", modusWaehlbar: true)
        case .plant(let quelle):
            return PlanErstellen(
                stand: stand, modus: modus, titel: quelle.name + " plant…",
                zeile: "Du kannst die Seite verlassen", hauptKnopf: nil, modusWaehlbar: false)
        case .vorschlag(let quelle):
            return PlanErstellen(
                stand: stand, modus: modus, titel: "Vorschlag von " + quelle.name,
                zeile: "Ansehen und übernehmen", hauptKnopf: "Vorschlag ansehen", modusWaehlbar: false)
        }
    }

    /// Der Auftrag, den „Planen lassen“ anlegt (die Sprech-Art steht in den Angaben).
    public static func auftrag(videoId: Kennung, modus: DrehTextModus, jetzt: Zeitpunkt, id: Kennung = Kennung()) -> ClaudeAuftrag {
        ClaudeAuftrag(id: id, videoId: videoId, art: .planErstellen, angaben: "Sprech-Art: " + modusWort(modus), angelegtAm: jetzt)
    }
}

// MARK: - Schneiden (Platzhalter bis D11)

/// Der Einstieg „Schneiden“ auf der Video-Seite (D10): nur ein Platzhalter, der Schnitt kommt mit D11.
public enum SchneidenEinstieg {
    public static let titel = "Schneiden"
    public static let zeile = "Kommt mit dem nächsten Bau"
    /// Der Einstieg ist sichtbar, sobald es einen Take gibt (vorher gibt es nichts zu schneiden).
    public static func sichtbar(zaehlung: SzenenZaehlung?) -> Bool { (zaehlung?.gedreht ?? 0) > 0 }
}
