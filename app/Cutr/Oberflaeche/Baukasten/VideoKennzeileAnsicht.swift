import SwiftUI
import DrehKern

/// Das Vorschaubild einer Video-Zeile (R13, Konzept C9 Variante B): im Seitenverhältnis des Videos – quer breit und flach, hoch
/// schmal, quadratisch gleichseitig –, nie als Quadrat gequetscht. Die Maße rechnet der Kern (`VideoKennzeile.bildMass`). Unten
/// links steht die Folge-Nummer klein auf dem Bild („13“), in der Farbe des Formats; sie wird nicht beschnitten. Der Platz um das
/// Bild ist fest, damit der Text in jeder Zeile an derselben Stelle beginnt.
struct KennBild: View {
    let kennzeile: VideoKennzeile
    var platz: CGSize = Mass.kennBild

    var body: some View {
        let mass = VideoKennzeile.bildMass(kennzeile.bildformat, breite: Double(platz.width), hoehe: Double(platz.height))
        let farbe = kennzeile.formatFarbe ?? .grau
        TitelBild(farbe: farbe, bildformat: kennzeile.bildformat, radius: Radius.vorschau)
            .frame(width: CGFloat(mass.breite), height: CGFloat(mass.hoehe))
            .overlay(alignment: .bottomLeading) {
                if let folge = kennzeile.folge {
                    FolgePlakette(plakette: folge, farbe: farbe)
                        .fixedSize()
                        .padding(Abstand.winzig)
                }
            }
            .frame(width: platz.width, height: platz.height)
    }
}

/// Der Inhalt der einen Video-Zeile (R13): überall gleich – Dashboard, Archiv, Dreh, Kanal. Vorne das Bild mit der Folge-Nummer
/// (`KennBild`), dann der Titel und darunter das Format ausgeschrieben in seiner Farbe (`FormatMarke`), das Zeichen für das
/// Bildformat, die Angabe (z. B. „Heute“) und die Zeichen der Plattformen; hinten der Stand als Ring (`StandPunkt`) und der Pfeil.
/// Alles kommt aus dem Kern (`VideoKennzeile`); die Zeile setzt nur zusammen. Das Antippen (`Taste`) und die Kennung setzt, wer die
/// Zeile benutzt. `knapp` (Tab Dreh): genau `DrehFlaeche.zeilenHoehe` hoch, Titel und Unterzeile je einzeilig.
struct VideoKennzeileAnsicht: View {
    let kennzeile: VideoKennzeile
    /// Die Angabe unter dem Titel („Heute“, „3,2k Aufrufe · vor 3 Tagen“); leer = keine.
    var angabe: String = ""
    var plattformen: [Plattform] = []
    var knapp: Bool = false
    var mitPfeil: Bool = true

    var body: some View {
        Group {
            if knapp {
                knappeZeile
            } else {
                Zeile(
                    kennzeile.titel,
                    vorne: { KennBild(kennzeile: kennzeile) },
                    unten: { unterzeile },
                    hinten: { hinten })
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(vorlesetext)
    }

    /// „Titel, Format, Folge 13, Hochformat, Online, Heute“.
    private var vorlesetext: String {
        angabe.isEmpty ? kennzeile.vorlesetext : kennzeile.vorlesetext + ", " + angabe
    }

    private var hinten: some View {
        HStack(spacing: Abstand.mittel) {
            StandPunkt(zeichen: kennzeile.zeichen)
            if mitPfeil { ZeilenPfeil() }
        }
    }

    private var formatTeil: some View {
        HStack(spacing: Abstand.mittel) {
            if let name = kennzeile.formatName {
                FormatMarke(name: name, farbe: kennzeile.formatFarbe ?? .grau)
            }
            BildformatZeichen(bildformat: kennzeile.bildformat)
        }
    }

    private var hatAngabe: Bool { !angabe.isEmpty || !plattformen.isEmpty }

    private var angabeTeil: some View {
        HStack(spacing: Abstand.mittel) {
            if !angabe.isEmpty { Nebentext(angabe) }
            if !plattformen.isEmpty { PlattformReihe(plattformen: plattformen) }
        }
    }

    /// Alles in einer Reihe; wird es zu eng (kleines iPhone, große Schrift), steht die Angabe in einer zweiten.
    private var unterzeile: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Abstand.mittel) {
                formatTeil
                if hatAngabe { angabeTeil }
            }
            VStack(alignment: .leading, spacing: Abstand.winzig) {
                formatTeil
                if hatAngabe { angabeTeil }
            }
        }
    }

    /// Die knappe Zeile: gleiche Teile wie `Zeile`, aber feste Höhe, damit die Fläche weiß, wie viele passen.
    private var knappeZeile: some View {
        HStack(spacing: Abstand.normal) {
            KennBild(kennzeile: kennzeile, platz: Mass.kennBildKnapp)
            VStack(alignment: .leading, spacing: Abstand.winzig) {
                Text(kennzeile.titel)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                HStack(spacing: Abstand.mittel) {
                    formatTeil
                    if !angabe.isEmpty {
                        Text(angabe)
                            .font(Schrift.nebentext.font)
                            .foregroundStyle(Farbe.nebentext.wert)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: Abstand.mittel)
            hinten
        }
        .padding(.horizontal, Abstand.rand)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: CGFloat(DrehFlaeche.zeilenHoehe))
        .dynamicTypeSize(...Werte.groessteSchriftLeiste)
        .contentShape(Rectangle())
    }
}

extension Mass {
    /// Der feste Platz des Vorschaubilds in einer Video-Zeile; das Bild passt sich darin seinem Seitenverhältnis an (`KennBild`).
    /// Hoch bleibt schmal (27 pt breit), damit die Folge-Nummer („13“, „113“) daraufpasst.
    static let kennBild = CGSize(width: 64, height: 48)
    /// Dasselbe in der knappen Zeile des Tabs Dreh (feste Zeilenhöhe 52).
    static let kennBildKnapp = CGSize(width: 64, height: 44)
}
