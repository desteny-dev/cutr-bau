import SwiftUI
import DrehKern

// Auftrag E04: die Dreh-Seite eines Videos (Vollbild, dunkel). Sie ist die Aufnahme-Seite (D10) mit dem Plan des Videos; was sie
// zeigt und was die Knöpfe tun, kommt aus dem `DrehLauf` (der die Dreh-Steuerung bedient) und dem Kern (`DrehSeite`). Das Menü
// „Optionen“ zeigt nur, was hier wirkt (`AufnahmeMenueTeil.imDreh`): Kamera vorn/hinten (nur vor dem Start), Text (Ablesen/Frei,
// Größe) und Dreh beenden. Die App und die Bilder (Katalog) zeichnen dieselbe Ansicht (`DrehSeitenAnsicht`).

/// Die Dreh-Seite mit dem echten Dreh-Lauf.
struct DrehLaufSeite: View {
    @Bindable var lauf: DrehLauf

    var body: some View {
        Group {
            if lauf.bereit {
                // Nachtrag KE: dieselbe Vorschau für vorn und hinten (die Kamera tauscht nur ihren Eingang, die Ansicht bleibt).
                DrehSeitenAnsicht(eingabe: lauf.eingabe, bild: AnyView(bild), aktionen: aktionen)
            } else {
                // Bis ein offener Dreh wiedergefunden ist: die ruhige, dunkle Fläche; das Kamerabild schon darauf, sobald die
                // Kamera läuft (Nachtrag KE: das Bild zuerst, alles andere kommt danach).
                ZStack {
                    Farbe.hintergrund.wert
                    if lauf.ausruestung != nil { bild }
                }
                .ignoresSafeArea()
                .accessibilityIdentifier(Bedienkennung.aufnahme("dreh_vorbereiten"))
            }
        }
        .task { await lauf.oeffnen() }
    }

    private var aktionen: DrehSeitenAktionen {
        DrehSeitenAktionen(
            knopf: { knopf, wahl in lauf.knopf(knopf, wahl: wahl) },
            merken: { lauf.merken() },
            beenden: { lauf.beenden() },
            kamera: { lauf.kameraWechseln($0) },
            textModus: { lauf.textModusSetzen($0) },
            schrift: { lauf.schriftStufe = $0 },
            erkennung: { lauf.erkennungSetzen($0) },
            pille: { lauf.pille($0) })
    }

    @ViewBuilder
    private var bild: some View {
        if let vorschau = lauf.ausruestung?.vorschau {
            switch vorschau {
            case .kamera(let kamera): KameraVorschau(kamera: kamera)
            case .testvideo: SimulatorVorschau()
            case .keine: AufnahmeBildPlatzhalter()
            }
        } else {
            AufnahmeBildPlatzhalter()
        }
    }
}

/// Was die Dreh-Seite zeigt: der Stand der Steuerung und was dazu gehört. Die Werte daraus rechnet der Kern (`DrehSeite`).
struct DrehSeitenEingabe {
    /// Der Stand der Steuerung; nil = noch kein Dreh auf dieser Seite.
    var stand: DrehSeitenStand?
    var plan: Plan
    var tempo: Int?
    var takes: [Kennung: [AufnahmeTakeEingabe]]
    /// Die Auswahl an der Pille beim Öffnen (die des wiedergefundenen Drehs, sonst alles).
    var startAuswahl: AufnahmeAuswahl = .alles
    var textModus: DrehTextModus = .ablesen
    /// Schriftgröße in drei Stufen: 0, 1, 2 (`ProbeSeite.schriftGroessen`).
    var schriftStufe = 1
    var kameraSeite: KameraSeite = .vorn
    var geraetZustand: GeraetZustand?
    /// Fehler oder Hinweis der Steuerung (`DrehSeite.meldung`).
    var meldung: String?
    /// Ein Befehl läuft: Die Knöpfe warten.
    var beschaeftigt = false
    /// Die Kamera ist vorbereitet (sonst kein Start).
    var kameraBereit = true
    /// Auftrag E07: die Punkte [A][B][C] im Dreh mit Kameras (aus der Kopplung); nil = dieses iPhone dreht allein.
    var geraete: [AufnahmeGeraet]? = nil
    /// DA12: die freie Timeline des Drehs (Kern: `DrehSeite.timelineStand`); nil = die alte Timeline (Dreh mit Kameras).
    var timeline: DrehTimelineStand? = nil
    /// DA12: „Takes von selbst erkennen“ ist an; `erkennungSichtbar`: Der Schalter steht im Menü (nicht im Dreh mit Kameras).
    var erkennungAn = false
    var erkennungSichtbar = false
    /// Nur für die Bilder: Zoom der freien Timeline (Punkte je Sekunde) und die Stelle (ms) in der Mitte.
    var zoomPunkte: Double? = nil
    var zoomUmMs: Int? = nil
    /// G1 (A5): Die Seite zeigt die Hör-Probe (kein Kamera-Wechsel, im Menü der Teil „Probe“). Eine Seite für Katalog, Probe und Dreh.
    var probe = false
    /// G1 (A6/A7): was über dem Live-Bild liegt (von der echten Kamera); nil = keine.
    var bildHilfen: BildHilfenQuelle? = nil
    /// G2 (A9): Das Video hat keinen Plan. Statt Text zeigt die Seite diese Zeile (Titel des Videos oder „frei“; Kern: `OhnePlanDrehen`).
    var freiZeile: String? = nil
    /// Auftrag KE: das Kamera-Blatt dieser Kamera; nil = keine einstellbare Kamera (Katalog ohne Blatt, Probe).
    var kameraBlatt: KameraBlattStand? = nil

    var phase: SteuerungsPhase? { stand?.phase }

    var ansicht: AufnahmeAnsicht {
        let jetzt = stand ?? DrehSeitenStand(phase: .bereit, textModus: textModus)
        let saetze = freiZeile.map { [$0] } ?? DrehSeite.saetze(stand: jetzt, plan: plan)
        if let geraete {
            // Das große Bild ist das der Regie (dieses iPhone); hinter den anderen Buchstaben liegt die ruhige Fläche.
            let regie = geraete.first { $0.istRegie }?.buchstabe
            return DrehSeite.aufnahmeAnsicht(stand: jetzt, geraete: geraete, saetze: saetze, gewaehlt: regie)
        }
        return DrehSeite.aufnahmeAnsicht(stand: jetzt, zustand: geraetZustand, saetze: saetze)
    }

    /// Wo der Zeiger der Timeline steht (während der Aufnahme folgt er der Steuerung).
    var zeigerMs: Int? {
        guard let stand else { return nil }
        return DrehSeite.zeigerMs(stand: stand, plan: plan, tempo: tempo)
    }
}

/// Was die Bedienung der Dreh-Seite tut (im Katalog: nichts).
struct DrehSeitenAktionen {
    var knopf: (AufnahmeKnopf, AufnahmeAuswahl) -> Void = { _, _ in }
    var merken: () -> Void = {}
    /// „Dreh beenden“; nil = die Seite hat keinen Weg zurück (die Probe), dann fehlt der Teil im Menü.
    var beenden: (() -> Void)? = {}
    var kamera: (KameraSeite) -> Void = { _ in }
    var textModus: (DrehTextModus) -> Void = { _ in }
    var schrift: (Int) -> Void = { _ in }
    /// DA12: „Takes von selbst erkennen“ an oder aus.
    var erkennung: (Bool) -> Void = { _ in }
    /// DA12: Ein Tipp auf eine Pille während der Aufnahme.
    var pille: (GrossePille) -> Void = { _ in }
    /// G1 (A5): Inhalt des Teils „Probe“ im Menü (Sprache, Ton, Dauer); nil = der Teil fehlt.
    var probe: (() -> AnyView)? = nil
    /// Die Kennung eines Knopfs (die Probe behält ihre Kennungen für die Vorführung).
    var kennung: (AufnahmeKnopf) -> String = { Bedienkennung.aufnahme("knopf_" + $0.rawValue) }
}

/// Die Aufnahme-Seite für einen Dreh mit einem iPhone oder, ab E07, mit den gekoppelten Kameras ([A][B][C]).
struct DrehSeitenAnsicht: View {
    let eingabe: DrehSeitenEingabe
    let bild: AnyView
    let aktionen: DrehSeitenAktionen
    /// Nur für die Bilder: das Menü „Optionen“ ist offen.
    var menueOffen = false
    /// Nur für die Bilder: das Kamera-Blatt ist offen, mit dieser Gruppe.
    var blattGruppe: KameraGruppe? = nil

    var body: some View {
        AufnahmeSeite(daten: daten)
            // Auftrag KE: Während der Aufnahme zeigt das Blatt nur, was sie nicht beendet (Regel im Kern); auch wenn das Blatt
            // erst kommt, wenn die Kamera bereit ist.
            .onChange(of: blattAufnahme, initial: true) { _, laeuft in
                eingabe.kameraBlatt?.aufnahmeSetzen(laeuft)
            }
            .onChange(of: eingabe.kameraBlatt != nil) { _, _ in
                eingabe.kameraBlatt?.aufnahmeSetzen(blattAufnahme)
            }
    }

    private var blattAufnahme: Bool { DrehSeite.kameraBlattAufnahme(phase: eingabe.phase) }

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
        start.auswahl = eingabe.startAuswahl
        start.zeigerMs = eingabe.zeigerMs ?? 0
        start.kameraMenueOffen = menueOffen
        if let blattGruppe {
            start.kameraBlattOffen = true
            start.kameraGruppe = blattGruppe
        }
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
                stand: stand, aufnahmeLaeuft: eingabe.phase == .aufnahme, erkennungAn: eingabe.erkennungAn,
                pille: aktionen.pille, zoomPunkte: eingabe.zoomPunkte, zoomUmMs: eingabe.zoomUmMs)
        }
        let kameraWechsel = !eingabe.probe && DrehSeite.kameraWechselMoeglich(phase: eingabe.phase)
        neu.menueTeile = AufnahmeMenueTeil.imDreh(
            hatWarnung: ansicht.hatWarnung, kameraWechsel: kameraWechsel, probe: eingabe.probe,
            kameraBlatt: eingabe.kameraBlatt != nil)
        neu.menueInhalt = { teil in menueInhalt(teil) }
        neu.bildHilfen = eingabe.bildHilfen
        if let stand = eingabe.kameraBlatt {
            neu.kameraBlatt = KameraBlattDaten(
                stand: stand, seite: eingabe.kameraSeite, seiteWechseln: kameraWechsel ? aktionen.kamera : nil)
        }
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
        case .kameraSeite: return AnyView(kameraSchalter)
        case .sprechArt: return AnyView(textEinstellungen)
        case .probe: return aktionen.probe?()
        case .warnungen, .kameras, .bildHilfen, .kameraDaten, .beenden: return nil
        }
    }

    /// Vordere oder hintere Kamera (nur vor dem Start eines Drehs; der Kern entscheidet, ob der Teil da ist).
    private var kameraSchalter: some View {
        Schalter(
            plaetze: KameraSeite.allCases.map {
                SchalterPlatz(DrehSeite.kameraWort($0), wert: $0, kennung: Bedienkennung.aufnahme("kamera_" + $0.rawValue))
            },
            gewaehlt: Binding(get: { eingabe.kameraSeite }, set: { aktionen.kamera($0) }))
    }

    /// DA12: „Takes von selbst erkennen“ (gilt ab der nächsten Aufnahme).
    private var erkennungSchalter: some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            Text(DrehSeite.erkennungWort)
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
            Schalter(
                plaetze: [
                    SchalterPlatz("Aus", wert: false, kennung: Bedienkennung.aufnahme("erkennung_aus")),
                    SchalterPlatz("An", wert: true, kennung: Bedienkennung.aufnahme("erkennung_an")),
                ],
                gewaehlt: Binding(get: { eingabe.erkennungAn }, set: { aktionen.erkennung($0) }))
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
            if eingabe.erkennungSichtbar {
                erkennungSchalter
            }
            Schalter(
                plaetze: DrehSeite.schriftWorte.indices.map {
                    SchalterPlatz(DrehSeite.schriftWorte[$0], wert: $0, kennung: Bedienkennung.aufnahme("schrift_" + String($0)))
                },
                gewaehlt: Binding(get: { eingabe.schriftStufe }, set: { aktionen.schrift($0) }))
        }
    }
}
