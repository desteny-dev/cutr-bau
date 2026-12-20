import SwiftUI
import DrehKern

// Ein Video als Feld im Raster (Version 4): Dashboard (Vorschau als Raster), Tab Kanal (so wie auf der Plattform).
// Das Bild trägt den Stand wie in der Zeile (`StandFuellung`): geplant = gestrichelter Rahmen, im Schnitt = Rahmen mit Schere,
// fertig und wartend = unscharf mit Pfeil bzw. Uhr, online = scharf. Der Stand kommt aus dem Kern (`BildStand`).

/// Das Bild eines Felds: füllt die Breite, das Seitenverhältnis gibt das Raster vor.
struct FeldBild: View {
    let stand: BildStand
    let farbe: FormatFarbe
    let seitenverhaeltnis: CGFloat
    var radius: CGFloat = Radius.vorschau
    /// Die Folge-Plakette („D11“) in der Ecke oben links: Das Format ist am Bild immer zu erkennen (Auftrag D4, Punkt 2).
    var plakette: Plakette? = nil
    /// Gehört das Video zum hervorgehobenen Format? Dann liegt ein Rahmen in der Farbe des Formats um das Bild.
    var hervorgehoben = false

    private var form: RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }

    var body: some View {
        grund
            .aspectRatio(seitenverhaeltnis, contentMode: .fit)
            .overlay(alignment: .topLeading) {
                if let plakette {
                    FolgePlakette(plakette: plakette, farbe: farbe)
                        .padding(Abstand.mittel)
                }
            }
            .overlay {
                GeometryReader { flaeche in
                    StandZeichen(stand: stand, platz: flaeche.size)
                        .frame(width: flaeche.size.width, height: flaeche.size.height)
                }
            }
        .formatRahmen(hervorgehoben, farbe: farbe, radius: radius)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stand.wort)
    }

    @ViewBuilder
    private var grund: some View {
        switch stand {
        case .geplant, .imSchnitt:
            form
                .fill(Farbe.fuellung.wert.opacity(Mass.feldLeer))
                .overlay {
                    form.strokeBorder(
                        Farbe.vorschauFigur.wert,
                        style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strich, Mass.strichLuecke]))
                }
        case .fertig, .wartet:
            TitelBild(farbe: farbe, radius: radius, seitenverhaeltnis: seitenverhaeltnis)
                .blur(radius: Mass.unscharf)
                .clipShape(form)
        case .online:
            TitelBild(farbe: farbe, radius: radius, seitenverhaeltnis: seitenverhaeltnis)
        }
    }
}

/// Ein Video im Raster: Bild mit Stand, darunter (wenn `mitTitel`) der Titel und die Folge-Plakette bzw. eine Angabe.
/// Langes Drücken hebt alle Videos desselben Formats hervor: Sie bekommen einen Rahmen (wie in der Zeile, `VideoZeile`).
struct VideoFeldAnsicht: View {
    @Environment(AppZustand.self) private var zustand
    let video: Video
    let stand: BildStand
    let seitenverhaeltnis: CGFloat
    var mitTitel = true
    /// Eine kurze Angabe neben der Plakette (z. B. der Tag „10.12.“); leer = keine.
    var angabe = ""
    let oeffne: () -> Void

    var body: some View {
        Taste(
            haptik: .leicht, stil: .zeile,
            aktion: oeffne,
            lang: {
                Bewegung.mit(.wechsel) { zustand.hebeHervor(formatId: video.formatId) }
            }
        ) {
            VStack(alignment: .leading, spacing: Abstand.mittel) {
                FeldBild(
                    stand: stand, farbe: zustand.formatFarbe(video.formatId), seitenverhaeltnis: seitenverhaeltnis,
                    plakette: zustand.plakette(von: video), hervorgehoben: zustand.istHervorgehoben(video))
                if mitTitel {
                    unten
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(vorlesen)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(Bedienkennung.video(kennung: video.id.text))
    }

    private var unten: some View {
        VStack(alignment: .leading, spacing: Abstand.winzig) {
            Text(video.titel)
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            HStack(spacing: Abstand.mittel) {
                BildformatZeichen(bildformat: video.art.bildformat)
                if !angabe.isEmpty {
                    Nebentext(angabe)
                }
            }
        }
    }

    private var vorlesen: String {
        var teile = [video.titel, stand.wort]
        if !angabe.isEmpty {
            teile.append(angabe)
        }
        return teile.joined(separator: ", ")
    }
}

/// Felder in gleich breiten Spalten (Raster der Vorschau und des Kanals). Die letzte Zeile wird mit leeren Plätzen aufgefüllt.
struct FeldRaster: View {
    let felder: [AnyView]
    let spalten: Int
    var abstand: CGFloat = Abstand.normal

    var body: some View {
        VStack(spacing: abstand) {
            ForEach(Array(zeilen.enumerated()), id: \.offset) { _, gruppe in
                HStack(alignment: .top, spacing: abstand) {
                    ForEach(Array(gruppe.enumerated()), id: \.offset) { _, feld in
                        feld
                            .frame(maxWidth: .infinity, alignment: .top)
                    }
                    ForEach(0..<(spalten - gruppe.count), id: \.self) { _ in
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
    }

    private var zeilen: [[AnyView]] {
        stride(from: 0, to: felder.count, by: spalten).map { Array(felder[$0..<min($0 + spalten, felder.count)]) }
    }
}
