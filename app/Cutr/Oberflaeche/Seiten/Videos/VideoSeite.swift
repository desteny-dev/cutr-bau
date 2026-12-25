import SwiftUI
import DrehKern

/// Seite eines Videos (Auftrag D8, Punkt 6): Oben eine Karte mit dem Bild des Videos, klein neben dem Format (mit dem Zeichen für das
/// Bildformat) und dem Titel, darunter die Stand-Reihe. Danach die Angaben als Kacheln zu zweit nebeneinander, jede mit der Beschriftung
/// und einer großen Zahl; fehlt ein Wert, steht darunter ein Satz, was fehlt. Geplant und im Dreh folgt die Mini-Timeline des Plans
/// (Kapitel → Szenen → Abschnitte, mit einer Zeile Text je Szene; sie zeigt, was gedreht ist); online folgen die Beschreibung des
/// Posts und die Hook-Kurve. „Gedreht x von y“ und die Timeline kommen aus einer Zählung im Kern (`SzenenZaehlung`).
/// D10: Vom Plan zeigt die Seite nur Gliederung und Thema; ein Tipp auf die Plan-Karte öffnet die Plan-Seite. Ohne Plan steht
/// groß „Planen“. Auftrag WG: Der große Knopf ist immer der nächste sinnvolle Schritt (planen, drehen, schneiden, ansehen); Drehen,
/// Schneiden und der Plan bleiben darunter erreichbar. „Schneiden“ öffnet die Film-Seite gleich im Schnitt. Die Seite ist die Mitte:
/// Plan und Film-Seite führen hierher zurück.
/// Die Seite rechnet nichts: Alle Angaben, Knöpfe und Texte kommen aus dem Kern (`VideoSeiteInhalt`, `VideoKnoepfe`).
/// Die Leiste mit den Tabs steht auch hier (G2, A10: auf allen Ebenen eines Tabs; Kern: `TabLeiste`).
struct VideoSeite: View {
    @Environment(AppZustand.self) private var zustand
    @Environment(\.dismiss) private var zurueck
    @Environment(\.openURL) private var oeffneAdresse
    let videoId: Kennung
    /// Öffnet eine Seite tiefer (Plan, Plan erstellen, Schneiden) im Stapel des Tabs.
    let oeffne: (Ziel) -> Void

    init(videoId: Kennung, oeffne: @escaping (Ziel) -> Void = { _ in }) {
        self.videoId = videoId
        self.oeffne = oeffne
    }

    var body: some View {
        let video = zustand.video(kennung: videoId)
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.box) {
                if let video {
                    AbgelehntHinweis()
                    seite(video)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .background(Farbe.hintergrund.wert)
        .navigationTitle(video?.titel ?? "Video")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func seite(_ video: Video) -> some View {
        let inhalt = zustand.videoSeiteInhalt(von: video)
        let plan = zustand.plan(von: video)
        kopf(video, inhalt)
        // Auftrag OP: Ein losgefilmtes Video heißt nach Tag und Uhrzeit; aus dem Gesprochenen kommt ein Vorschlag für den Titel.
        if let vorschlag = Losfilmen.titelVorschlag(video: video, plan: plan) {
            titelVorschlagKarte(video, vorschlag: vorschlag)
        }
        // Auftrag WG: Groß steht der nächste sinnvolle Schritt (planen, drehen, schneiden, ansehen); Drehen, Schneiden und der Plan
        // bleiben darunter immer erreichbar (Kern: `VideoKnoepfe`).
        knoepfe(inhalt.knoepfe)
        if inhalt.karte != .zahlen {
            // Auftrag OP: In ein Video mit Plan ein Stück dazufilmen (jede Aufnahme wird ein neues Stück hinter dem Plan).
            if Losfilmen.dazuMoeglich(plan: plan) {
                Knopf(Losfilmen.dazuKnopf, symbol: "plus.rectangle.on.rectangle", art: .neben) {
                    zustand.dazufilmenWunsch = videoId
                }
                .accessibilityIdentifier(Bedienkennung.videoSeite("dazufilmen"))
            }
        }
        kacheln(inhalt)
        if let timeline = inhalt.timeline {
            Karte {
                Taste(haptik: .leicht, stil: .zeile, aktion: { oeffne(.plan(videoId)) }) {
                    VideoTimelineBlock(timeline: timeline)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier(Bedienkennung.videoSeite("plan"))
            }
        }
        // Takes gibt es, sobald man schneiden kann.
        if inhalt.knoepfe.haupt == .schneiden || inhalt.knoepfe.neben.contains(.schneiden) {
            takesKarte
        }
        if let beschreibung = inhalt.beschreibung {
            Karte { VideoBeschreibungBlock(beschreibung: beschreibung) }
        }
        // Geplant ohne Plan (oder ohne Szenen) führt der Knopf „Planen“ zum Plan; „Fehlt“ steht nur beim Material.
        if inhalt.karte != .plan, !inhalt.fehlend.isEmpty, inhalt.timeline == nil {
            // Die Timeline zeigt selbst, was noch fehlt; „Fehlt“ steht nur, wo es keine Timeline gibt (Material).
            Karte { VideoFehltBlock(titel: inhalt.fehlend, warnt: inhalt.karte == .material) }
        }
        if inhalt.karte == .zahlen {
            Karte { VideoHookBlock(kurve: inhalt.kurve) }
        }
        aendernKarte(video)
    }

    // MARK: - Titel-Vorschlag (Auftrag OP)

    /// Der Vorschlag aus dem Gesprochenen; ein Tipp macht ihn zum Titel (wie „Video ändern“, nur der Titel ändert sich).
    private func titelVorschlagKarte(_ video: Video, vorschlag: String) -> some View {
        Karte {
            Taste(haptik: .leicht, stil: .zeile, aktion: { titelUebernehmen(video, vorschlag) }) {
                Zeile(Losfilmen.vorschlagZeile(vorschlag), unten: {
                    Nebentext(Losfilmen.vorschlagErklaerung)
                })
            }
            .accessibilityIdentifier(Bedienkennung.videoSeite("titel_vorschlag"))
        }
    }

    private func titelUebernehmen(_ video: Video, _ vorschlag: String) {
        var eingabe = Bearbeiten.eingabe(video: video, vorgabe: zustand.sprechArtVorgabe)
        eingabe.titel = vorschlag
        Task { _ = await zustand.aendereVideo(video, eingabe: eingabe) }
    }

    // MARK: - Ändern und Papierkorb (Auftrag E09)

    /// „Video ändern“ öffnet das Blatt; „In den Papierkorb“ legt das Video hinein (nichts wird gelöscht, 5 Sekunden „Rückgängig“)
    /// und geht zurück zur Liste. Der Satz darunter sagt, was passiert.
    private func aendernKarte(_ video: Video) -> some View {
        Karte {
            Taste(haptik: .leicht, stil: .zeile, aktion: { zustand.zeigeAendern(.videoAendern(video.id)) }) {
                Zeile("Video ändern", hinten: {
                    ZeilenPfeil()
                })
            }
            .accessibilityIdentifier(Bedienkennung.videoAendern)
            Taste(haptik: .leicht, stil: .zeile, aktion: { inDenPapierkorb(video) }) {
                Zeile(PapierkorbText.knopf, unten: {
                    Nebentext(PapierkorbText.erklaerung)
                })
            }
            .accessibilityIdentifier(Bedienkennung.papierkorbHinein)
        }
    }

    private func inDenPapierkorb(_ video: Video) {
        Task {
            if await zustand.papierkorb(video, hinein: true) == .gespeichert {
                zurueck()
            }
        }
    }

    // MARK: - Kopf mit Bild und Stand-Reihe

    private func kopf(_ video: Video, _ inhalt: VideoSeiteInhalt) -> some View {
        let formatName = zustand.formate.first { $0.id == video.formatId }?.name ?? Formate.nameEinzeln
        let bildformat = video.art.bildformat
        let breit = bildformat.seitenverhaeltnis > 1
        return Karte {
            KartenBlock {
                HStack(alignment: .top, spacing: Abstand.normal) {
                    bild(video, bildformat)
                        .frame(width: breit ? Mass.videoSeiteBildBreit : Mass.videoSeiteBild)
                    titelBlock(video, formatName, bildformat)
                    Spacer(minLength: 0)
                }
                VideoStandReihe(stufen: inhalt.stufen, mitZeit: false)
            }
        }
    }

    private func bild(_ video: Video, _ bildformat: Bildformat) -> some View {
        FeldBild(
            stand: zustand.bildStand(von: video), farbe: zustand.formatFarbe(video.formatId),
            // D12: parallel zur Karte (Einzug `Abstand.rand` des KartenBlocks), oben und unten gleich rund.
            seitenverhaeltnis: bildformat.seitenverhaeltnis, radius: Radius.innen(einzug: Abstand.rand))
            // D12: ohne Kürzel-Plakette – das Format steht ausgeschrieben daneben.
            .accessibilityIdentifier(Bedienkennung.videoSeite("bild"))
    }

    private func titelBlock(_ video: Video, _ formatName: String, _ bildformat: Bildformat) -> some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            HStack(spacing: Abstand.mittel) {
                BildformatZeichen(bildformat: bildformat)
                Nebentext(formatName)
            }
            Text(video.titel)
                .font(Schrift.abschnitt.font)
                .foregroundStyle(Farbe.text.wert)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    // MARK: - Knöpfe (Auftrag WG)

    /// Der große Knopf und darunter die kleinen in einer Reihe. Welche es gibt, sagt der Kern; hier wird nur verdrahtet.
    @ViewBuilder
    private func knoepfe(_ knoepfe: VideoKnoepfe) -> some View {
        if let haupt = knoepfe.haupt {
            Knopf(haupt.titel, symbol: haupt.symbol) {
                tippe(haupt, adresse: knoepfe.adresse)
            }
            .accessibilityIdentifier(Bedienkennung.videoSeite(haupt.kennungTeil))
        }
        if !knoepfe.neben.isEmpty {
            HStack(spacing: Abstand.normal) {
                ForEach(knoepfe.neben, id: \.self) { knopf in
                    Knopf(knopf.titel, art: .neben, kompakt: true) {
                        tippe(knopf, adresse: knoepfe.adresse)
                    }
                    .accessibilityIdentifier(Bedienkennung.videoSeite(knopf.kennungTeil))
                }
            }
        }
    }

    /// Plan und Plan erstellen öffnen ihre Seite; Drehen und Schneiden die Film-Seite (Schneiden gleich im Schnitt);
    /// Ansehen den Post, ohne Link den Schnitt.
    private func tippe(_ knopf: VideoKnopf, adresse: String?) {
        switch knopf {
        case .planErstellen: oeffne(.planErstellen(videoId))
        case .plan: oeffne(.plan(videoId))
        case .drehen: zustand.drehWunsch = videoId
        case .schneiden: zustand.schnittWunsch = videoId
        case .ansehen:
            if let adresse, let ziel = URL(string: adresse) {
                oeffneAdresse(ziel)
            } else {
                zustand.schnittWunsch = videoId
            }
        }
    }

    // MARK: - Takes (DA14)

    private var takesKarte: some View {
        Karte {
            Taste(haptik: .leicht, stil: .zeile, aktion: { oeffne(.takes(videoId)) }) {
                Zeile(TakeSeitenText.titel, unten: {
                    Nebentext(TakeSeitenText.einstieg)
                }, hinten: {
                    ZeilenPfeil()
                })
            }
            .accessibilityIdentifier(Bedienkennung.videoSeite("takes"))
        }
    }

    // MARK: - Kacheln je Stand

    /// G2 (A12): zwei Kacheln je Zeile, alle gleich breit und je Zeile gleich hoch (auch wenn eine einen Satz mehr hat, z. B.
    /// „Noch kein Termin“). Ein Raster (`LazyVGrid`) gleicht die Höhen nicht an; darum je Zeile ein `HStack`, der so hoch ist
    /// wie seine höchste Kachel (`fixedSize`), und Kacheln, die diese Höhe ausfüllen (`VideoFaktKachel`).
    private func kacheln(_ inhalt: VideoSeiteInhalt) -> some View {
        let zeilen = Array(stride(from: 0, to: inhalt.fakten.count, by: 2))
        return VStack(spacing: Abstand.normal) {
            ForEach(zeilen, id: \.self) { anfang in
                HStack(alignment: .top, spacing: Abstand.normal) {
                    VideoFaktKachel(fakt: inhalt.fakten[anfang], stelle: anfang)
                    if anfang + 1 < inhalt.fakten.count {
                        VideoFaktKachel(fakt: inhalt.fakten[anfang + 1], stelle: anfang + 1)
                    } else {
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
