import SwiftUI
import DrehKern

/// Seite eines Videos (Auftrag D8, Punkt 6): Oben eine Karte mit dem Bild des Videos, klein neben dem Format (mit dem Zeichen für das
/// Bildformat) und dem Titel, darunter die Stand-Reihe. Danach die Angaben als Kacheln zu zweit nebeneinander, jede mit der Beschriftung
/// und einer großen Zahl; fehlt ein Wert, steht darunter ein Satz, was fehlt. Geplant und im Dreh folgt die Mini-Timeline des Plans
/// (Kapitel → Szenen → Abschnitte, mit einer Zeile Text je Szene; sie zeigt, was gedreht ist); online folgen die Beschreibung des
/// Posts und die Hook-Kurve. „Gedreht x von y“ und die Timeline kommen aus einer Zählung im Kern (`SzenenZaehlung`).
/// Die Seite rechnet nichts: Alle Angaben und Texte kommen aus dem Kern (`VideoSeiteInhalt`).
/// Die Leiste mit den Tabs ist hier nicht zu sehen (`Ziel.zeigtLeiste`).
struct VideoSeite: View {
    @Environment(AppZustand.self) private var zustand
    let videoId: Kennung

    init(videoId: Kennung) {
        self.videoId = videoId
    }

    private let spalten = [
        GridItem(.flexible(), spacing: Abstand.normal, alignment: .top),
        GridItem(.flexible(), spacing: Abstand.normal, alignment: .top),
    ]

    var body: some View {
        let video = zustand.video(kennung: videoId)
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                if let video {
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
        kopf(video, inhalt)
        kacheln(inhalt)
        if let timeline = inhalt.timeline {
            Karte { VideoTimelineBlock(timeline: timeline) }
        }
        if let beschreibung = inhalt.beschreibung {
            Karte { VideoBeschreibungBlock(beschreibung: beschreibung) }
        }
        // Die Timeline zeigt selbst, was noch fehlt; „Fehlt“ steht nur, wo es keine Timeline gibt (Material, Plan ohne Szenen).
        if !inhalt.fehlend.isEmpty, inhalt.timeline == nil {
            Karte { VideoFehltBlock(titel: inhalt.fehlend, warnt: inhalt.karte == .material) }
        }
        if inhalt.karte == .zahlen {
            Karte { VideoHookBlock(kurve: inhalt.kurve) }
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
            seitenverhaeltnis: bildformat.seitenverhaeltnis, radius: Radius.kachelBild,
            plakette: zustand.plakette(von: video))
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

    // MARK: - Kacheln je Stand

    private func kacheln(_ inhalt: VideoSeiteInhalt) -> some View {
        LazyVGrid(columns: spalten, spacing: Abstand.normal) {
            ForEach(Array(inhalt.fakten.enumerated()), id: \.offset) { stelle, fakt in
                VideoFaktKachel(fakt: fakt, stelle: stelle)
            }
        }
    }
}
