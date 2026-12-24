import SwiftUI
import DrehKern

// Die alte Aufnahme-Seite (D10/E04) nur noch für die Hör-Probe (`ProbeSeite`). Der echte Dreh zeigt seit Auftrag FP die Film-Seite
// (`FilmLaufSeite`); was hier nur der Dreh brauchte (Kameras [A][B][C], Erkennung, Kamera-Blatt, Zeile ohne Plan), ist weg.
// Das Menü „Optionen“ zeigt Text (Ablesen/Frei, Größe) und den Teil „Probe“.

/// Was die Probe-Seite zeigt: der Stand der Probe als Stand der Steuerung und was dazu gehört. Die Werte daraus rechnet der Kern (`DrehSeite`).
struct DrehSeitenEingabe {
    /// Der Stand der Steuerung; nil = noch kein Dreh auf dieser Seite.
    var stand: DrehSeitenStand?
    var plan: Plan
    var tempo: Int?
    var takes: [Kennung: [AufnahmeTakeEingabe]]
    var textModus: DrehTextModus = .ablesen
    /// Schriftgröße in drei Stufen: 0, 1, 2 (`ProbeSeite.schriftGroessen`).
    var schriftStufe = 1
    var geraetZustand: GeraetZustand?
    /// Fehler oder Hinweis der Steuerung (`DrehSeite.meldung`).
    var meldung: String?
    /// Ein Befehl läuft: Die Knöpfe warten.
    var beschaeftigt = false
    /// Die Kamera ist vorbereitet (sonst kein Start).
    var kameraBereit = true
    /// Die Timeline der Probe (Kern: `ProbePlan.timeline`); nil = die alte Timeline.
    var timeline: DrehTimelineStand? = nil
    /// G1 (A5): Die Seite zeigt die Hör-Probe (kein Kamera-Wechsel, im Menü der Teil „Probe“). Eine Seite für Katalog, Probe und Dreh.
    var probe = false
    /// G1 (A6/A7): was über dem Live-Bild liegt (von der echten Kamera); nil = keine.
    var bildHilfen: BildHilfenQuelle? = nil

    var phase: SteuerungsPhase? { stand?.phase }

    var ansicht: AufnahmeAnsicht {
        let jetzt = stand ?? DrehSeitenStand(phase: .bereit, textModus: textModus)
        let saetze = DrehSeite.saetze(stand: jetzt, plan: plan)
        return DrehSeite.aufnahmeAnsicht(stand: jetzt, zustand: geraetZustand, saetze: saetze)
    }

    /// Wo der Zeiger der Timeline steht (während der Aufnahme folgt er der Steuerung).
    var zeigerMs: Int? {
        guard let stand else { return nil }
        return DrehSeite.zeigerMs(stand: stand, plan: plan, tempo: tempo)
    }
}

/// Was die Bedienung der Probe-Seite tut.
struct DrehSeitenAktionen {
    var knopf: (AufnahmeKnopf, AufnahmeAuswahl) -> Void = { _, _ in }
    var merken: () -> Void = {}
    /// „Dreh beenden“; nil = die Seite hat keinen Weg zurück (die Probe), dann fehlt der Teil im Menü.
    var beenden: (() -> Void)? = {}
    var textModus: (DrehTextModus) -> Void = { _ in }
    var schrift: (Int) -> Void = { _ in }
    /// G1 (A5): Inhalt des Teils „Probe“ im Menü (Sprache, Ton, Dauer); nil = der Teil fehlt.
    var probe: (() -> AnyView)? = nil
    /// Die Kennung eines Knopfs (die Probe behält ihre Kennungen für die Vorführung).
    var kennung: (AufnahmeKnopf) -> String = { Bedienkennung.aufnahme("knopf_" + $0.rawValue) }
}

/// Die Aufnahme-Seite der Hör-Probe.
struct DrehSeitenAnsicht: View {
    let eingabe: DrehSeitenEingabe
    let bild: AnyView
    let aktionen: DrehSeitenAktionen
    /// Nur für die Bilder: das Menü „Optionen“ ist offen.
    var menueOffen = false

    var body: some View {
        AufnahmeSeite(daten: daten)
    }

    private var daten: AufnahmeSeiteDaten {
        let stufe = min(max(eingabe.schriftStufe, 0), ProbeSeite.schriftGroessen.count - 1)
        let ansicht = eingabe.ansicht
        var merkenAktion: (() -> Void)?
        if eingabe.phase == .aufnahme {
            merkenAktion = aktionen.merken
        }
        var gesperrt: Set<AufnahmeKnopf> = []
        if eingabe.beschaeftigt {
            gesperrt = Set(AufnahmeKnopf.allCases)
        } else if !eingabe.kameraBereit {
            gesperrt = [.start]
        }
        var start = AufnahmeStart()
        start.zeigerMs = eingabe.zeigerMs ?? 0
        start.kameraMenueOffen = menueOffen
        var neu = AufnahmeSeiteDaten(
            ansicht: ansicht,
            bild: bild,
            plan: AufnahmePlanDaten(plan: eingabe.plan, tempo: eingabe.tempo, takes: eingabe.takes),
            takeNummer: eingabe.stand?.takeNummer,
            start: start,
            vorbereitung: vorbereitung,
            jetztGroesse: ProbeSeite.schriftGroessen[stufe],
            gesperrt: gesperrt,
            merken: merkenAktion,
            kennung: aktionen.kennung,
            aktion: aktionen.knopf,
            beenden: aktionen.beenden)
        neu.liveZeigerMs = eingabe.zeigerMs
        neu.textModus = eingabe.textModus
        if let stand = eingabe.timeline {
            neu.drehTimeline = DrehTimelineDaten(
                stand: stand, aufnahmeLaeuft: eingabe.phase == .aufnahme, erkennungAn: false)
        }
        neu.menueTeile = AufnahmeMenueTeil.imDreh(hatWarnung: ansicht.hatWarnung, kameraWechsel: false, probe: eingabe.probe)
        neu.menueInhalt = { teil in menueInhalt(teil) }
        neu.bildHilfen = eingabe.bildHilfen
        return neu
    }

    /// Vor dem Start: ein Fehler oder der Hinweis der Steuerung (z. B. nach einem Neustart; in der Probe sonst, wozu sie da ist); sonst nichts.
    private var vorbereitung: AnyView? {
        guard let meldung = eingabe.meldung else { return nil }
        return AnyView(
            Text(meldung)
                .font(Schrift.chip.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(Bedienkennung.aufnahme("dreh_meldung")))
    }

    // MARK: Menü „Optionen“

    private func menueInhalt(_ teil: AufnahmeMenueTeil) -> AnyView? {
        switch teil {
        case .sprechArt: return AnyView(textEinstellungen)
        case .probe: return aktionen.probe?()
        case .warnungen, .kameras, .kameraSeite, .bildHilfen, .kameraDaten, .beenden: return nil
        }
    }

    /// Ablesen oder Frei (gilt im ganzen Dreh und bleibt am Video) und die Größe des Texts.
    private var textEinstellungen: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            Schalter(
                plaetze: DrehTextModus.allCases.map {
                    SchalterPlatz(PlanErstellen.modusWort($0), wert: $0, kennung: Bedienkennung.aufnahme("text_" + $0.rawValue))
                },
                gewaehlt: Binding(get: { eingabe.textModus }, set: { aktionen.textModus($0) }))
            Schalter(
                plaetze: DrehSeite.schriftWorte.indices.map {
                    SchalterPlatz(DrehSeite.schriftWorte[$0], wert: $0, kennung: Bedienkennung.aufnahme("schrift_" + String($0)))
                },
                gewaehlt: Binding(get: { eingabe.schriftStufe }, set: { aktionen.schrift($0) }))
        }
    }
}
