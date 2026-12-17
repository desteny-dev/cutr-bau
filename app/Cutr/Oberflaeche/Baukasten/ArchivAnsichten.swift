import SwiftUI
import DrehKern

// Die Einträge des Archivs (Auftrag D6, Punkt 4): als Kachel (Raster, zwei Spalten) oder als Zeile (Liste).
// Alle Texte kommen aus dem Kern (`ArchivEintrag`); die Ansichten rechnen nichts.
// Ein Video öffnet beim Antippen seine Seite; Clips und Sounds öffnen noch nichts (das Modell kennt sie noch nicht) und sind
// darum keine Knöpfe.

/// Das Bild eines Eintrags im Raster: Videos zeigen ihren Stand (geplant = gestrichelter Rahmen, sonst die Platte in der Farbe
/// des Formats mit dem Stand-Zeichen), Clips und Sounds das Zeichen ihrer Art. Das Bild hat sein echtes Seitenverhältnis (hoch bleibt
/// hoch); die Fläche darum ist immer 16 : 9, damit die Kacheln einer Reihe gleich hoch bleiben.
private struct ArchivBild: View {
    let eintrag: ArchivEintrag
    let symbol: String
    let farbe: FormatFarbe

    /// Die Fläche der Kachel (16 : 9); das Bild steht darin in seinem eigenen Seitenverhältnis.
    private static let flaeche: CGFloat = 16.0 / 9.0

    private var form: RoundedRectangle {
        RoundedRectangle(cornerRadius: Radius.kachelBild, style: .continuous)
    }

    var body: some View {
        Color.clear
            .aspectRatio(Self.flaeche, contentMode: .fit)
            .overlay {
                ZStack {
                    if eintrag.bildStand == .geplant {
                        Color.clear
                            .aspectRatio(eintrag.bildformat.seitenverhaeltnis, contentMode: .fit)
                            .overlay {
                                form.strokeBorder(
                                    Farbe.vorschauFigur.wert,
                                    style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strich, Mass.strichLuecke]))
                            }
                    } else {
                        TitelBild(farbe: farbe, bildformat: eintrag.bildformat, radius: Radius.kachelBild)
                    }
                    if let stand = eintrag.bildStand {
                        StandZeichen(stand: stand)
                    } else {
                        Image(systemName: symbol)
                            .font(.system(size: Mass.sonderSymbol, weight: .semibold))
                            .foregroundStyle(Farbe.nebentext.wert)
                            .accessibilityHidden(true)
                    }
                }
            }
    }
}

/// Der Satz für VoiceOver und die Zeile unter dem Titel: „Titel, 1:20 · Mo 14:00, Im Schnitt“.
private func archivBeschreibung(_ eintrag: ArchivEintrag) -> String {
    [eintrag.titel, eintrag.angabenText, eintrag.bildStand?.wort ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
}

/// Kachel eines Eintrags (Raster, zwei Spalten): oben das Bild, darunter Titel, Dauer · Datum und der Stand als Wort.
struct ArchivKachelAnsicht: View {
    let eintrag: ArchivEintrag
    let symbol: String
    let farbe: FormatFarbe
    /// nil = keine Wirkung (Clips und Sounds): dann ist die Kachel kein Knopf.
    let oeffne: (() -> Void)?

    var body: some View {
        if let oeffne {
            Taste(haptik: .leicht, aktion: oeffne) { inhalt }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(archivBeschreibung(eintrag))
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(Bedienkennung.archivKennung(videoId: eintrag.videoId?.text, eintrag: eintrag.id))
        } else {
            inhalt
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(archivBeschreibung(eintrag))
                .accessibilityIdentifier(Bedienkennung.archivKennung(videoId: eintrag.videoId?.text, eintrag: eintrag.id))
        }
    }

    private var inhalt: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            ArchivBild(eintrag: eintrag, symbol: symbol, farbe: farbe)
            VStack(alignment: .leading, spacing: Abstand.winzig) {
                Text(eintrag.titel)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !eintrag.angabenText.isEmpty {
                    HStack(spacing: Abstand.mittel) {
                        if eintrag.art == .videos { BildformatZeichen(bildformat: eintrag.bildformat) }
                        Nebentext(eintrag.angabenText)
                    }
                }
                if let stand = eintrag.bildStand {
                    Nebentext(stand.wort)
                }
            }
            .padding(.horizontal, Abstand.mittel)
            .padding(.bottom, Abstand.klein)
        }
        .padding(Abstand.mittel)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .kartenFlaeche()
    }
}

/// Zeile eines Eintrags (Liste): vorne das Bild mit festem Platz, Titel, Dauer · Datum · Stand, bei Videos der Pfeil.
struct ArchivZeileAnsicht: View {
    let eintrag: ArchivEintrag
    let symbol: String
    let oeffne: (() -> Void)?

    var body: some View {
        if let oeffne {
            Taste(haptik: .leicht, stil: .zeile, aktion: oeffne) { zeile(mitPfeil: true) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(archivBeschreibung(eintrag))
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(Bedienkennung.archivKennung(videoId: eintrag.videoId?.text, eintrag: eintrag.id))
        } else {
            zeile(mitPfeil: false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(archivBeschreibung(eintrag))
                .accessibilityIdentifier(Bedienkennung.archivKennung(videoId: eintrag.videoId?.text, eintrag: eintrag.id))
        }
    }

    private func zeile(mitPfeil: Bool) -> some View {
        Zeile(
            eintrag.titel,
            vorne: { vorne },
            unten: {
                let angaben = [eintrag.angabenText, eintrag.bildStand?.wort ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
                HStack(spacing: Abstand.mittel) {
                    if eintrag.art == .videos { BildformatZeichen(bildformat: eintrag.bildformat) }
                    if !angaben.isEmpty { Nebentext(angaben) }
                }
            },
            hinten: {
                if mitPfeil { ZeilenPfeil() }
            })
    }

    @ViewBuilder
    private var vorne: some View {
        if let stand = eintrag.bildStand {
            StandFuellung(stand: stand, bildformat: eintrag.bildformat)
        } else {
            Image(systemName: symbol)
                .font(.system(size: Mass.sonderSymbol * 0.6, weight: .semibold))
                .foregroundStyle(Farbe.nebentext.wert)
                .frame(width: Mass.bildPlatz.width, height: Mass.bildPlatz.height)
                .background(Farbe.fuellung.wert, in: RoundedRectangle(cornerRadius: Radius.vorschau, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}

/// Ein Ordner im 2er-Raster der Ordner-Ansicht (D8): das Zeichen eines Ordners (bei Videos in der Farbe des Formats), der Name,
/// wie viel darin liegt und bei Videos das Zeichen für das Bildformat des Formats. Name, Anzahl und Bildformat kommen aus dem Kern
/// (`ArchivOrdnerKachel`); die Kachel rechnet nichts. Antippen öffnet den Ordner.
struct ArchivOrdnerAnsicht: View {
    let kachel: ArchivOrdnerKachel
    /// Die Farbe des Formats; nil bei Clips und Sounds (dort ist das Zeichen ruhig grau).
    let farbe: FormatFarbe?
    let oeffne: () -> Void

    var body: some View {
        Taste(haptik: .leicht, aktion: oeffne) {
            VStack(alignment: .leading, spacing: Abstand.mittel) {
                HStack(alignment: .top) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: Mass.ordnerSymbol, weight: .semibold))
                        .foregroundStyle(farbe?.wert ?? Farbe.nebentext.wert)
                        .accessibilityHidden(true)
                    Spacer(minLength: Abstand.mittel)
                    if let bildformat = kachel.bildformat { BildformatZeichen(bildformat: bildformat) }
                }
                Text(kachel.name)
                    .font(Schrift.zeilenTitel.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Nebentext(kachel.anzahlText)
            }
            .padding(Abstand.rand)
            .frame(maxWidth: .infinity, minHeight: Mass.ordnerHoehe, alignment: .topLeading)
            .kartenFlaeche()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kachel.name + ", " + kachel.anzahlText)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(Bedienkennung.archivOrdner(kachel.id))
    }
}

extension Mass {
    /// Das Zeichen eines Ordners im Archiv.
    static let ordnerSymbol: CGFloat = 28
    /// Mindesthöhe einer Ordner-Kachel (alle Kacheln einer Reihe gleich hoch).
    static let ordnerHoehe: CGFloat = 112
}
