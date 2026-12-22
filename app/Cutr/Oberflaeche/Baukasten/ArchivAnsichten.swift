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

    /// D12: parallel zur Kachel (Einzug `Abstand.normal`), damit die Kachel oben und unten gleich rund wirkt.
    static let radius = Radius.innen(einzug: Abstand.normal)

    private var form: RoundedRectangle {
        RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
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
                        TitelBild(farbe: farbe, bildformat: eintrag.bildformat, radius: Self.radius)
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

/// Kachel eines Eintrags (Raster, zwei Spalten): oben das Bild, darunter Titel und Dauer · Datum. D12: kein Stand-Wort mehr –
/// den Stand zeigt das Bild (gestrichelt, Schere, unscharf …), VoiceOver liest ihn vor (`archivBeschreibung`).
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
                        if eintrag.zeigtBildformat { BildformatZeichen(bildformat: eintrag.bildformat) }
                        Nebentext(eintrag.angabenText)
                    }
                }
            }
            .padding(.horizontal, Abstand.klein)
            .padding(.bottom, Abstand.klein)
        }
        // D9, Grundregel 3: Bild und Text halten Abstand zum Rand und zum Eckradius der Karte (früher 8 pt, das Bild klebte).
        .padding(Abstand.normal)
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
                // D12: ohne Stand-Wort, den Stand zeigt die Füllung vorn.
                HStack(spacing: Abstand.mittel) {
                    if eintrag.zeigtBildformat { BildformatZeichen(bildformat: eintrag.bildformat) }
                    if !eintrag.angabenText.isEmpty { Nebentext(eintrag.angabenText) }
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

/// Ein Ordner im 2er-Raster der Ordner-Ansicht (D8): das Zeichen eines Ordners (bei Videos in der Farbe des Formats), der Name
/// und wie viel darin liegt. Das Zeichen Hochkant/Quer steht nur am einzelnen Video, nicht am Ordner (D10,
/// `ArchivEintrag.zeigtBildformat`). Name und Anzahl kommen aus dem Kern (`ArchivOrdnerKachel`); die Kachel rechnet nichts.
/// Antippen öffnet den Ordner.
struct ArchivOrdnerAnsicht: View {
    let kachel: ArchivOrdnerKachel
    /// Die Farbe des Formats; nil bei Clips und Sounds (dort ist das Zeichen ruhig grau).
    let farbe: FormatFarbe?
    let oeffne: () -> Void

    var body: some View {
        Taste(haptik: .leicht, aktion: oeffne) {
            VStack(alignment: .leading, spacing: Abstand.mittel) {
                OrdnerZeichen(farbe: farbe)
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

/// Ein Ordner als Zeile (Darstellung Liste, D10): vorne das Zeichen des Ordners, der Name, darunter wie viel darin liegt, hinten
/// der Pfeil. Gleiche Kennung und gleicher Satz für VoiceOver wie die Kachel; Antippen öffnet den Ordner.
struct ArchivOrdnerZeile: View {
    let kachel: ArchivOrdnerKachel
    /// Die Farbe des Formats; nil bei Clips und Sounds.
    let farbe: FormatFarbe?
    let oeffne: () -> Void

    var body: some View {
        Taste(haptik: .leicht, stil: .zeile, aktion: oeffne) {
            Zeile(
                kachel.name,
                vorne: {
                    OrdnerZeichen(farbe: farbe)
                        .frame(width: Mass.bildPlatz.width, height: Mass.bildPlatz.height)
                },
                unten: { Nebentext(kachel.anzahlText) },
                hinten: { ZeilenPfeil() })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kachel.name + ", " + kachel.anzahlText)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(Bedienkennung.archivOrdner(kachel.id))
    }
}

/// Das Zeichen eines Ordners: bei Videos in der Farbe des Formats, sonst ruhig grau.
private struct OrdnerZeichen: View {
    let farbe: FormatFarbe?

    var body: some View {
        Image(systemName: "folder.fill")
            .font(.system(size: Mass.ordnerSymbol, weight: .semibold))
            .foregroundStyle(farbe?.wert ?? Farbe.nebentext.wert)
            .accessibilityHidden(true)
    }
}

/// Die Suchleiste ganz oben im Archiv (D9): eine deckende Kapsel mit Lupe, Eingabe (16 pt) und – sobald Text drin steht – dem ✕
/// zum Leeren. Sie sucht im gewählten Bereich; was gefunden wird, entscheidet der Kern (`Archiv.treffer`).
struct Suchleiste: View {
    let platzhalter: String
    @Binding var text: String

    @FocusState private var fokus: Bool

    init(platzhalter: String, text: Binding<String>) {
        self.platzhalter = platzhalter
        self._text = text
    }

    private var form: Capsule { Capsule(style: .continuous) }

    var body: some View {
        HStack(spacing: Abstand.mittel) {
            Image(systemName: "magnifyingglass")
                .font(Schrift.knopf.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .accessibilityHidden(true)
            TextField(platzhalter, text: $text, prompt: Text(platzhalter).foregroundStyle(Farbe.nebentext.wert))
                .font(Schrift.eingabe.font)
                .foregroundStyle(Farbe.text.wert)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($fokus)
                .accessibilityLabel(platzhalter)
                .accessibilityIdentifier(Bedienkennung.archivSuche)
            if !text.isEmpty {
                // D12: Leeren blendet die Treffer weich aus und die Ordner ein (statt zu springen).
                Taste(haptik: .leicht, aktion: { Bewegung.mit(.wechsel) { text = "" } }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(Schrift.knopf.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .frame(width: Mass.tippMin, height: Mass.tippMin)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Suche leeren")
                .accessibilityIdentifier(Bedienkennung.archivSucheLeeren)
            }
        }
        .padding(.leading, Abstand.rand)
        .padding(.trailing, text.isEmpty ? Abstand.rand : 0)
        .frame(maxWidth: .infinity, minHeight: Mass.tippMin, alignment: .leading)
        .background(Farbe.karte.wert, in: form)
        .overlay {
            form
                .strokeBorder(Farbe.kartenKante.wert, lineWidth: Mass.haarlinie)
                .allowsHitTesting(false)
        }
        // Die ganze Kapsel nimmt den Tipp an, nicht nur der Text.
        .contentShape(form)
        .onTapGesture { fokus = true }
    }
}

/// Knopf neben der Suchleiste (D12, Rückmeldung 20.12.: „Raster-Knopf so hoch wie die Suchleiste“): ein Kreis so hoch wie die
/// Suchleiste (44) und genauso gefasst (deckende Karte, Haarlinie), darin ein Symbol.
struct SucheNebenKnopf: View {
    let symbol: String
    let vorlesen: String
    let kennung: String
    let aktion: () -> Void

    var body: some View {
        Taste(haptik: .leicht, aktion: aktion) {
            Image(systemName: symbol)
                .font(Schrift.knopf.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .background(Farbe.karte.wert, in: Circle())
                .overlay {
                    Circle()
                        .strokeBorder(Farbe.kartenKante.wert, lineWidth: Mass.haarlinie)
                        .allowsHitTesting(false)
                }
                .contentShape(Circle())
        }
        .accessibilityLabel(vorlesen)
        .accessibilityIdentifier(kennung)
    }
}

/// Die Liste des Ort-Filters (D9; D10 im Pop-up aus der Pille `PopupPille`): „Alle Orte“ und jeder Ort mit seiner Zahl, der
/// gewählte mit Haken. Antippen wählt und schließt. Die Karte stellt das Pop-up; hier stehen nur die Zeilen. Die Orte und ihre
/// Zahl kommen aus dem Kern (`Archiv.orte`).
struct ArchivOrtListe: View {
    let orte: [ArchivFilterWert]
    let gewaehlt: String?
    let waehle: (String?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            zeile(Archiv.alleOrte, anzahl: nil, wert: nil)
            ForEach(orte, id: \.name) { ort in
                zeile(ort.name, anzahl: ort.anzahl, wert: ort.name)
            }
        }
    }

    private func zeile(_ titel: String, anzahl: Int?, wert: String?) -> some View {
        let istGewaehlt = gewaehlt == wert
        return Taste(haptik: .auswahl, stil: .zeile, aktion: { waehle(wert) }) {
            Zeile(
                titel,
                hinten: {
                    HStack(spacing: Abstand.mittel) {
                        if let anzahl { Nebentext(String(anzahl)) }
                        Image(systemName: "checkmark")
                            .font(Schrift.knopf.font)
                            .foregroundStyle(Farbe.akzent.wert)
                            .opacity(istGewaehlt ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                })
        }
        .accessibilityAddTraits(istGewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(Bedienkennung.archivOrtWert(wert))
    }
}

extension Mass {
    /// Das Zeichen eines Ordners im Archiv.
    static let ordnerSymbol: CGFloat = 28
    /// Mindesthöhe einer Ordner-Kachel (alle Kacheln einer Reihe gleich hoch).
    static let ordnerHoehe: CGFloat = 112
}
