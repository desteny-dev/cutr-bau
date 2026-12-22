import SwiftUI
import DrehKern

/// Zeile eines Videos, überall gleich (R13, Variante B; der Inhalt ist `VideoKennzeileAnsicht`): vorne das Bild im Seitenverhältnis
/// des Videos mit der Folge-Nummer, der Titel, darunter das Format ausgeschrieben (`FormatMarke`), Angaben (z. B. „Heute“) und die
/// Zeichen der Plattformen, auf denen es online ist, hinten der Stand als Ring und der Pfeil. Kein Kürzel („D13“) und kein
/// Stand-Wort – den Stand zeigt der Ring, VoiceOver liest ihn vor.
/// Antippen öffnet das Video (Seite von rechts). Langes Drücken hebt alle Videos desselben Formats hervor: Sie bekommen einen
/// Rahmen in der Farbe des Formats, die übrigen bleiben wie sie sind (`AppZustand.hervorhebung`). Die Marke trägt die
/// Farbe des Formats.
/// Stand, Format und alle Texte kommen aus dem Kern; die Zeile setzt die Angaben nur mit „ · “ zusammen.
struct VideoZeile: View {
    @Environment(AppZustand.self) private var zustand
    let video: Video
    let stand: BildStand
    let angaben: String
    let plattformen: [Plattform]
    let oeffne: () -> Void

    init(
        video: Video,
        stand: BildStand,
        angaben: [String],
        plattformen: [Plattform] = [],
        oeffne: @escaping () -> Void
    ) {
        self.video = video
        self.stand = stand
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
            VideoKennzeileAnsicht(
                kennzeile: zustand.kennzeile(von: video, bildStand: stand), angabe: angaben, plattformen: plattformen)
        }
        .formatRahmen(
            zustand.istHervorgehoben(video), farbe: zustand.formatFarbe(video.formatId), radius: Radius.kachelBild,
            einzug: Abstand.klein)
        .accessibilityIdentifier(Bedienkennung.video(kennung: video.id.text))
    }
}
