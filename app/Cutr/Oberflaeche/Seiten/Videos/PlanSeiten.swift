import SwiftUI
import DrehKern

// Auftrag D10, Video-Seite: die Seiten hinter der Video-Seite. „Plan“ zeigt den ganzen Plan (Kapitel → Szene → Abschnitt mit
// Text, Dauer, Kamera-Wunsch und Stand je Bereich); „Plan erstellen“ lässt Claude planen und fragt die Sprech-Art. „Schneiden“
// ist seit D11 die Schnitt-Seite (`Seiten/Schnitt/`). Alle Texte, Zeiten und Stände kommen aus dem Kern (`PlanSeite`, `PlanErstellen`,
// `SchneidenEinstieg`); die Seiten zeichnen nur.

// MARK: - Plan

/// Die Plan-Seite eines Videos: oben Länge und Stand des ganzen Plans, darunter je Kapitel eine Karte mit seinen Szenen und
/// deren Abschnitten. Ohne Plan steht dort der Eingang „Plan erstellen“; mit Plan unten „Neu planen lassen“.
struct PlanSeiteAnsicht: View {
    @Environment(AppZustand.self) private var zustand
    let videoId: Kennung
    let oeffne: (Ziel) -> Void

    init(videoId: Kennung, oeffne: @escaping (Ziel) -> Void = { _ in }) {
        self.videoId = videoId
        self.oeffne = oeffne
    }

    var body: some View {
        let seite = zustand.video(kennung: videoId).flatMap { zustand.planSeite(von: $0) }
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                if let seite {
                    kopf(seite)
                    ForEach(seite.kapitel, id: \.id) { kapitel in
                        Karte { PlanKapitelBlock(kapitel: kapitel) }
                    }
                    Knopf("Neu planen lassen", art: .neben) { oeffne(.planErstellen(videoId)) }
                        .accessibilityIdentifier(Bedienkennung.planSeite("neu_planen"))
                } else {
                    Eingang("Plan erstellen", kennung: Bedienkennung.planSeite("erstellen")) {
                        oeffne(.planErstellen(videoId))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .weicheKanten(.bottom)
        .background(Farbe.hintergrund.wert)
        .navigationTitle("Plan")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func kopf(_ seite: PlanSeite) -> some View {
        Karte {
            KartenBlock {
                HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                    Text(seite.laengeText)
                        .font(Schrift.abschnitt.font)
                        .monospacedDigit()
                        .foregroundStyle(Farbe.text.wert)
                    Spacer(minLength: Abstand.mittel)
                    Nebentext(seite.standText)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.planSeite("kopf"))
    }
}

/// Ein Kapitel auf der Plan-Seite: Kopf (Farbpunkt, Name, Dauer; darunter von–bis und Stand), danach seine Szenen.
struct PlanKapitelBlock: View {
    let kapitel: PlanSeiteKapitel

    var body: some View {
        KartenBlock {
            VStack(alignment: .leading, spacing: Abstand.klein) {
                HStack(spacing: Abstand.mittel) {
                    Circle()
                        .fill(KapitelFarbe.wert(kapitel.farbe))
                        .frame(width: Abstand.mittel, height: Abstand.mittel)
                        .frame(width: Mass.timelineZeichenPlatz)
                    Text(kapitel.name)
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                        .multilineTextAlignment(.leading)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Abstand.mittel)
                    Text(kapitel.dauerText)
                        .font(Schrift.zeilenTitel.font)
                        .monospacedDigit()
                        .foregroundStyle(Farbe.text.wert)
                        .fixedSize()
                }
                HStack(spacing: Abstand.mittel) {
                    Color.clear
                        .frame(width: Mass.timelineZeichenPlatz, height: 0)
                    Text(kapitel.zeitText)
                        .font(Schrift.nebentext.font)
                        .monospacedDigit()
                        .foregroundStyle(Farbe.nebentext.wert)
                        .fixedSize()
                    Spacer(minLength: Abstand.mittel)
                    Nebentext(kapitel.standText)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(Bedienkennung.planSeite("kapitel_" + String(kapitel.nummer)))
            ForEach(kapitel.szenen, id: \.id) { szene in
                PlanSzeneBlock(szene: szene)
            }
        }
    }
}

/// Eine Szene auf der Plan-Seite: Stand, Nummer, Name und Dauer; darunter von–bis, Art und Kamera-Wunsch, die Stichworte,
/// der Text (Sätze) und die Abschnitte. Die Szene, die dran ist, trägt wie auf der Video-Seite einen orangen Rahmen.
struct PlanSzeneBlock: View {
    let szene: PlanSeiteSzene

    var body: some View {
        let dran = szene.stand == .dran
        HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
            SzenenStandZeichen(stand: szene.stand)
                .frame(width: Mass.timelineZeichenPlatz, height: Mass.timelineZeichenPlatz)
                .alignmentGuide(.firstTextBaseline) { mass in mass[VerticalAlignment.center] + Mass.planZeichenVersatz }
            Text(String(szene.nummer))
                .font(Schrift.zeilenTitel.font)
                .monospacedDigit()
                .foregroundStyle(Farbe.nebentext.wert)
                .frame(minWidth: Mass.planNummerBreite, alignment: .trailing)
            VStack(alignment: .leading, spacing: Abstand.klein) {
                HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                    Text(szene.name)
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: Abstand.mittel)
                    Text(szene.dauerText)
                        .font(Schrift.zeilenTitel.font)
                        .monospacedDigit()
                        .foregroundStyle(Farbe.text.wert)
                        .fixedSize()
                }
                angaben(dran: dran)
                if !szene.stichworte.isEmpty {
                    Nebentext(szene.stichworte.joined(separator: " · "))
                }
                ForEach(Array(szene.saetze.enumerated()), id: \.offset) { _, satz in
                    PlanSatz(satz: satz)
                }
                ForEach(szene.abschnitte, id: \.id) { abschnitt in
                    PlanAbschnittBlock(abschnitt: abschnitt)
                }
            }
        }
        .padding(Abstand.mittel)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            if dran {
                RoundedRectangle(cornerRadius: Radius.kachelBild, style: .continuous)
                    .strokeBorder(StandFarbe.dran.wert, lineWidth: Mass.auswahlRahmen)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.planSeite("szene_" + String(szene.nummer)))
    }

    /// von–bis, Art, Kamera-Wunsch und (wenn dran) das Wort des Stands.
    private func angaben(dran: Bool) -> some View {
        HStack(alignment: .center, spacing: Abstand.mittel) {
            Text(szene.zeitText)
                .font(Schrift.nebentext.font)
                .monospacedDigit()
                .foregroundStyle(Farbe.nebentext.wert)
                .fixedSize()
            KartenMarke(szene.artWort)
            if let kamera = szene.kameraText {
                KartenMarke(kamera)
            }
            if dran {
                Text(szene.stand.wort)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(StandFarbe.dran.wert)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Ein Abschnitt (dritte Ebene) unter seiner Szene: Name, Dauer, Kamera-Wunsch und seine Sätze.
struct PlanAbschnittBlock: View {
    let abschnitt: PlanSeiteAbschnitt

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.winzig) {
            HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                Text(abschnitt.name)
                    .font(Schrift.text.font)
                    .foregroundStyle(Farbe.text.wert)
                    .multilineTextAlignment(.leading)
                if let kamera = abschnitt.kameraText {
                    KartenMarke(kamera)
                }
                Spacer(minLength: Abstand.mittel)
                Text(abschnitt.dauerText)
                    .font(Schrift.nebentext.font)
                    .monospacedDigit()
                    .foregroundStyle(Farbe.nebentext.wert)
                    .fixedSize()
            }
            ForEach(Array(abschnitt.saetze.enumerated()), id: \.offset) { _, satz in
                PlanSatz(satz: satz)
            }
        }
        .padding(.top, Abstand.klein)
    }
}

/// Ein Satz des Plan-Texts (zum Ablesen), in der Textschrift.
struct PlanSatz: View {
    let satz: String

    var body: some View {
        Text(satz)
            .font(Schrift.text.font)
            .foregroundStyle(Farbe.text.wert)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Plan erstellen

/// Die Seite „Plan erstellen“: oben, was passiert oder was fehlt (Titel und Zeile aus dem Kern), darunter die Sprech-Art
/// (Ablesen · Frei sprechen) und der Hauptknopf. Ohne KI führt er zu „Claude verbinden“ (daneben „Trotzdem planen lassen“: nichts
/// wird gesperrt); verbunden legt „Planen lassen“ einen Auftrag für Claude an (G2, A11: mit dem Pflicht-Feld „Worum geht's?“).
/// Dann steht ehrlich „Wartet auf Claude“ mit dem Satz zum Sagen, „Satz kopieren“ und „Abbrechen“. Hat Claude den Auftrag erledigt,
/// zeigt die Seite seine Antwort (auch „kein Plan geschrieben, weil …“); steht der Plan, führt der Knopf zur Plan-Seite.
/// Der Stand kommt aus den Daten des Abgleichs (`AppZustand.planErstellenStand`).
/// „Von Hand planen“ fehlt mit Absicht: Einen Plan-Editor gibt es in der App noch nicht (kein Knopf ohne Wirkung).
struct PlanErstellenSeite: View {
    @Environment(AppZustand.self) private var zustand
    let videoId: Kennung
    let oeffne: (Ziel) -> Void
    /// Fester Stand für Bilder und Tests; nil = aus den Daten.
    private let festerStand: PlanErstellenStand?
    /// Fester Auftrag für Bilder (G2, A11: Thema und Antwort von Claude); nil = der jüngste aus den Daten.
    private let festerAuftrag: ClaudeAuftrag?
    /// Die Wahl der Sprech-Art auf dieser Seite; nil = die am Video, sonst die Vorgabe des Nutzers.
    @State private var modusWahl: DrehTextModus?
    /// G2 (A11): Die Antwort auf „Worum geht's?“.
    @State private var thema = ""
    /// G2 (A11): Ob der Satz gerade als kopiert gezeigt wird (zwei Sekunden lang).
    @State private var kopiert = false

    init(
        videoId: Kennung, stand: PlanErstellenStand? = nil, auftrag: ClaudeAuftrag? = nil,
        oeffne: @escaping (Ziel) -> Void = { _ in }
    ) {
        self.videoId = videoId
        self.oeffne = oeffne
        self.festerStand = stand
        self.festerAuftrag = auftrag
    }

    private var stand: PlanErstellenStand {
        festerStand ?? zustand.planErstellenStand(videoId: videoId)
    }

    private var modus: DrehTextModus {
        modusWahl ?? zustand.planModus(videoId: videoId)
    }

    /// Darf „Planen lassen“ jetzt wirken? Nur mit einem Thema (Pflicht-Feld, Regel im Kern).
    private var planenOffen: Bool {
        PlanErstellen.planenErlaubt(thema: thema)
    }

    var body: some View {
        let auftrag = festerAuftrag ?? (festerStand == nil ? zustand.planAuftrag(videoId: videoId) : nil)
        let seite = PlanErstellen.bauen(stand: stand, modus: modus, auftrag: auftrag)
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                kopf(seite)
                if let antwort = seite.antwort {
                    claudeAntwort(antwort)
                }
                if seite.fragtThema {
                    themaFeld()
                } else if let gesagt = seite.thema {
                    Karte(PlanErstellen.themaTitel) {
                        Zeile(gesagt)
                            .accessibilityIdentifier(Bedienkennung.planErstellen("thema_gesagt"))
                    }
                }
                sprechArt(seite)
                if let satz = seite.abholSatz, let kopieren = seite.kopierKnopf {
                    Knopf(kopiert ? seite.kopiertText : kopieren, symbol: kopiert ? "checkmark" : "doc.on.doc", art: .haupt) {
                        satzKopieren(satz)
                    }
                    .accessibilityIdentifier(Bedienkennung.planErstellen("kopieren"))
                }
                // Knöpfe, die einen Auftrag anlegen, stehen erst da, wenn ein Thema im Feld steht (kein Knopf ohne Wirkung).
                if let titel = seite.hauptKnopf, let aktion = hauptAktion(seite.stand),
                   planenOffen || !fuehrtZumPlanen(seite.stand)
                {
                    Knopf(titel, art: .haupt, aktion: aktion)
                        .accessibilityIdentifier(Bedienkennung.planErstellen("haupt"))
                }
                if let titel = seite.trotzdemKnopf, planenOffen {
                    Knopf(titel, art: .neben) { planenLassen() }
                        .accessibilityIdentifier(Bedienkennung.planErstellen("trotzdem"))
                }
                if let titel = seite.abbrechenKnopf {
                    Knopf(titel, art: .neben) { planAbbrechen() }
                        .accessibilityIdentifier(Bedienkennung.planErstellen("abbrechen"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .weicheKanten(.bottom)
        .background(Farbe.hintergrund.wert)
        .navigationTitle("Plan erstellen")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func kopf(_ seite: PlanErstellen) -> some View {
        Karte {
            KartenBlock {
                HStack(alignment: .center, spacing: Abstand.normal) {
                    VStack(alignment: .leading, spacing: Abstand.klein) {
                        Text(seite.titel)
                            .font(Schrift.abschnitt.font)
                            .foregroundStyle(Farbe.text.wert)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Nebentext(seite.zeile)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.planErstellen("stand"))
    }

    /// G2 (A11): Claudes Antwort zum erledigten Auftrag, wörtlich.
    private func claudeAntwort(_ antwort: String) -> some View {
        Karte {
            KartenBlock {
                Text(antwort)
                    .font(Schrift.text.font)
                    .foregroundStyle(Farbe.text.wert)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .accessibilityIdentifier(Bedienkennung.planErstellen("antwort"))
    }

    /// G2 (A11): Das Pflicht-Feld „Worum geht's?“.
    private func themaFeld() -> some View {
        Karte(PlanErstellen.themaTitel) {
            Eingabefeld(
                PlanErstellen.themaHinweis, text: $thema, art: .name, vorlesen: PlanErstellen.themaTitel,
                kennung: Bedienkennung.planErstellen("thema"))
        }
    }

    @ViewBuilder
    private func sprechArt(_ seite: PlanErstellen) -> some View {
        Karte("Sprech-Art") {
            KartenBlock {
                if seite.modusWaehlbar {
                    Schalter(plaetze: DrehTextModus.allCases.map { art in
                        SchalterPlatz<DrehTextModus>(
                            PlanErstellen.modusWort(art), wert: art,
                            kennung: Bedienkennung.planErstellen("modus_" + art.rawValue))
                    }, gewaehlt: Binding(get: { modus }, set: { modusWahl = $0 }))
                } else {
                    Text(PlanErstellen.modusWort(modus))
                        .font(Schrift.zeilenTitel.font)
                        .foregroundStyle(Farbe.text.wert)
                }
                Nebentext(PlanErstellen.modusZeile(modus))
            }
        }
    }

    /// Was der Hauptknopf tut; nil, wo er (noch) nichts tun kann – dann steht er nicht da.
    private func hauptAktion(_ stand: PlanErstellenStand) -> (() -> Void)? {
        switch stand {
        case .keineKI:
            return { oeffne(.claudeVerbinden) }
        case .bereit, .keinPlanGeschrieben:
            return { planenLassen() }
        case .fehler(let fehler):
            if fehler == .abgemeldet {
                return { Task { await zustand.anmeldung?.abmelden() } }
            }
            return { planenLassen() }
        case .planDa:
            return { oeffne(.plan(videoId)) }
        case .plant, .vorschlag:
            // „Vorschlag ansehen“ braucht die Ansicht des Vorschlags; die gibt es noch nicht.
            return nil
        }
    }

    /// Legt der Hauptknopf dieses Stands einen Auftrag an (dann braucht er das Thema)?
    private func fuehrtZumPlanen(_ stand: PlanErstellenStand) -> Bool {
        switch stand {
        case .bereit, .keinPlanGeschrieben: return true
        case .fehler(let fehler): return fehler != .abgemeldet
        case .keineKI, .planDa, .plant, .vorschlag: return false
        }
    }

    private func planenLassen() {
        guard planenOffen else { return }
        let gewaehlt = modus
        let gesagt = PlanErstellen.themaBereinigt(thema)
        Task { await zustand.planenLassen(videoId: videoId, modus: gewaehlt, thema: gesagt) }
    }

    /// G2 (A11): „Abbrechen“ beim wartenden Auftrag.
    private func planAbbrechen() {
        Task { await zustand.planAbbrechen(videoId: videoId) }
    }

    private func satzKopieren(_ satz: String) {
        UIPasteboard.general.string = satz
        Bewegung.mit(.wechsel) { kopiert = true }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            Bewegung.mit(.wechsel) { kopiert = false }
        }
    }
}
