import SwiftUI
import DrehKern

// Auftrag D10, Video-Seite: „Plan erstellen“ lässt Claude planen und fragt die Sprech-Art. Die Plan-Seite selbst ist seit Auftrag PE
// zum Anfassen (`PlanEditorAnsicht.swift`). Alle Texte und Stände kommen aus dem Kern (`PlanErstellen`, `PlanVergleich`); die Seite
// zeichnet nur.

// MARK: - Plan erstellen

/// Die Seite „Plan erstellen“: oben, was passiert oder was fehlt (Titel und Zeile aus dem Kern), darunter die Sprech-Art
/// (Ablesen · Frei sprechen) und der Hauptknopf. Ohne KI führt er zu „Claude verbinden“ (daneben „Trotzdem planen lassen“: nichts
/// wird gesperrt); verbunden legt „Planen lassen“ einen Auftrag für Claude an (G2, A11: mit dem Pflicht-Feld „Worum geht's?“).
/// Dann steht ehrlich „Wartet auf Claude“ mit dem Satz zum Sagen, „Satz kopieren“ und „Abbrechen“. Hat Claude den Auftrag erledigt,
/// zeigt die Seite seine Antwort (auch „kein Plan geschrieben, weil …“); steht der Plan, führt der Knopf zur Plan-Seite.
/// Der Stand kommt aus den Daten des Abgleichs (`AppZustand.planErstellenStand`).
/// PE: Wartet ein Vorschlag von Claude, steht er hier lesbar wie ein Plan mit seinen Änderungen (neu · geändert · weg); Annehmen
/// oder Verwerfen geht mit einem Tipp, danach ist der Plan normal bearbeitbar. „Selbst schreiben“ führt immer zur Plan-Seite:
/// Schreiben geht auch ohne Claude.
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
    /// PE: Die Frage vor dem Annehmen (der Vorschlag entfernt Stücke mit Aufnahmen).
    @State private var annehmenFrage = false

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
        let vorschlag = zustand.planVorschlag(videoId: videoId)?.vergleich
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.box) {
                kopf(seite)
                if let antwort = seite.antwort {
                    claudeAntwort(antwort)
                }
                if case .vorschlag = seite.stand, let vorschlag {
                    vorschlagKarte(vorschlag)
                    Knopf(PlanVergleich.annehmenKnopf, symbol: "checkmark", art: .haupt) {
                        if vorschlag.frage != nil {
                            annehmenFrage = true
                        } else {
                            annehmen()
                        }
                    }
                    .accessibilityIdentifier(Bedienkennung.planErstellen("annehmen"))
                    Knopf(PlanVergleich.verwerfenKnopf, symbol: "xmark", art: .neben) {
                        Task { await zustand.vorschlagVerwerfen(videoId: videoId) }
                    }
                    .accessibilityIdentifier(Bedienkennung.planErstellen("verwerfen"))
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
                if zeigtSelbstSchreiben(seite.stand) {
                    Knopf(seite.vonHandKnopf, symbol: "square.and.pencil", art: .neben) { oeffne(.plan(videoId)) }
                        .accessibilityIdentifier(Bedienkennung.planErstellen("selbst_schreiben"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .background(Farbe.hintergrund.wert)
        .navigationTitle("Plan erstellen")
        .navigationBarTitleDisplayMode(.inline)
        .bestaetigung(
            istOffen: $annehmenFrage, titel: vorschlag?.frage?.titel ?? "", text: vorschlag?.frage?.zeile ?? "",
            bestaetigenTitel: vorschlag?.frage?.knopf ?? PlanVergleich.annehmenKnopf,
            kennung: Bedienkennung.planErstellen("annehmen_ja"), bestaetigen: annehmen)
    }

    /// PE: Der Vorschlag, lesbar wie ein Plan: je Stück Art und Text; neue, geänderte und entfernte Stücke sind markiert.
    private func vorschlagKarte(_ vergleich: PlanVergleich) -> some View {
        Karte(PlanVergleich.titel, verweis: vergleich.zahlenText) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(vergleich.zeilen) { zeile in
                    PlanVergleichZeilenAnsicht(zeile: zeile)
                }
            }
        }
        .accessibilityIdentifier(Bedienkennung.planErstellen("vorschlag"))
    }

    /// PE: „Annehmen“; danach geht es auf die Plan-Seite, dort ist der Plan normal bearbeitbar.
    private func annehmen() {
        Task {
            await zustand.vorschlagAnnehmen(videoId: videoId)
            if zustand.planVorschlag(videoId: videoId) == nil {
                oeffne(.plan(videoId))
            }
        }
    }

    /// „Selbst schreiben“ steht, wo man sonst nur auf Claude warten oder ihn erst verbinden müsste.
    private func zeigtSelbstSchreiben(_ stand: PlanErstellenStand) -> Bool {
        switch stand {
        case .keineKI, .bereit, .plant, .fehler, .keinPlanGeschrieben: return true
        case .planDa, .vorschlag: return false
        }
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
                    }, gewaehlt: Binding(get: { modus }, set: { neu in Bewegung.mit(.wechsel) { modusWahl = neu } }))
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
            // Beim Vorschlag stehen Annehmen und Verwerfen direkt unter ihm (PE).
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

/// PE: Eine Zeile im Vorschlag von Claude: vorne ein Zeichen der Änderung (＋ neu, ● geändert, − weg), dann Art und Text.
/// Entfernte Stücke sind durchgestrichen; hängen Aufnahmen daran, steht ein Warnzeichen dabei.
struct PlanVergleichZeilenAnsicht: View {
    let zeile: PlanVergleichZeile

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            if let kapitel = zeile.kapitel {
                Text(kapitel)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Abstand.mittel)
            }
            HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                Image(systemName: zeichen)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(farbe)
                    .frame(minWidth: Mass.planNummerBreite)
                Image(systemName: zeile.artSymbol)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                Text(zeile.zeile.isEmpty ? zeile.titel : zeile.zeile)
                    .font(Schrift.text.font)
                    .foregroundStyle(zeile.art == .entfernt ? Farbe.nebentext.wert : Farbe.text.wert)
                    .strikethrough(zeile.art == .entfernt)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if zeile.hatAufnahmen {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.orange.wert)
                }
            }
        }
        .padding(.horizontal, Abstand.rand)
        .padding(.vertical, Abstand.mittel)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(vorlesen + ": " + (zeile.zeile.isEmpty ? zeile.titel : zeile.zeile))
    }

    private var zeichen: String {
        switch zeile.art {
        case .gleich: return "circle"
        case .neu: return "plus.circle.fill"
        case .geaendert: return "circle.fill"
        case .entfernt: return "minus.circle.fill"
        }
    }

    private var farbe: Color {
        switch zeile.art {
        case .gleich: return Farbe.trennlinie.wert
        case .neu: return Farbe.akzent.wert
        case .geaendert: return Farbe.orange.wert
        case .entfernt: return Farbe.rot.wert
        }
    }

    private var vorlesen: String {
        switch zeile.art {
        case .gleich: return "Gleich"
        case .neu: return "Neu"
        case .geaendert: return "Geändert"
        case .entfernt: return "Weg"
        }
    }
}
