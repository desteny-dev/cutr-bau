import SwiftUI
import DrehKern

/// Zeile eines Videos, überall gleich: vorne das Bild mit festem Platz und Stand (`StandFuellung`), der Titel, darunter
/// Folge-Plakette, Angaben (z. B. „Heute · Geplant“) und die Zeichen der Plattformen, auf denen es online ist, hinten der Pfeil.
/// Antippen öffnet das Video (Seite von rechts). Langes Drücken hebt alle Videos desselben Formats hervor: Sie bekommen einen
/// Rahmen in der Farbe des Formats, die übrigen bleiben wie sie sind (`AppZustand.hervorhebung`). Die Plakette trägt die
/// Farbe des Formats.
/// Stand, Plakette und alle Texte kommen aus dem Kern; die Zeile setzt die Angaben nur mit „ · “ zusammen.
struct VideoZeile: View {
    @Environment(AppZustand.self) private var zustand
    let video: Video
    let stand: BildStand
    let plakette: Plakette?
    let angaben: String
    let plattformen: [Plattform]
    let oeffne: () -> Void

    init(
        video: Video,
        stand: BildStand,
        plakette: Plakette?,
        angaben: [String],
        plattformen: [Plattform] = [],
        oeffne: @escaping () -> Void
    ) {
        self.video = video
        self.stand = stand
        self.plakette = plakette
        self.angaben = angaben.joined(separator: " · ")
        self.plattformen = plattformen
        self.oeffne = oeffne
    }

    var body: some View {
        Taste(
            haptik: .leicht, stil: .zeile,
            aktion: oeffne,
            lang: {
                Bewegung.mit(.wechsel) { zustand.hebeHervor(formatId: video.formatId) }
            }
        ) {
            Zeile(
                video.titel,
                vorne: { StandFuellung(stand: stand, bildformat: video.art.bildformat) },
                unten: {
                    HStack(spacing: Abstand.mittel) {
                        if let plakette {
                            FolgePlakette(plakette: plakette, farbe: zustand.formatFarbe(video.formatId))
                        }
                        if !angaben.isEmpty {
                            Nebentext(angaben)
                        }
                        if !plattformen.isEmpty {
                            PlattformReihe(plattformen: plattformen)
                        }
                    }
                },
                hinten: { ZeilenPfeil() }
            )
        }
        .formatRahmen(
            zustand.istHervorgehoben(video), farbe: zustand.formatFarbe(video.formatId), radius: Radius.kachelBild,
            einzug: Abstand.klein)
        .accessibilityIdentifier(Bedienkennung.video(kennung: video.id.text))
    }
}
