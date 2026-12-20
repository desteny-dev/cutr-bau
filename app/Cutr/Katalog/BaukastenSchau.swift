import SwiftUI
import DrehKern

// Muster aller Bausteine für die Bilder (`baukasten_*` im Katalog). Nur für die Bilder, keine Seite der App.
// Alle Zahlen (Stand, Takt, Plakette, Säulen) rechnet der Kern aus den Beispiel-Daten `beispiele/day13/`;
// die Uhr steht fest auf `BeispielDaten.jetzt`.

/// Eine Video-Zeile im Muster, mit den Werten aus dem Kern.
private struct VideoMuster: Identifiable {
    let id: Kennung
    let titel: String
    let stand: BildStand
    let bildformat: Bildformat
    let plakette: Plakette?

    @MainActor
    static func aus(_ zustand: AppZustand) -> [VideoMuster] {
        let daten = zustand.daten
        // Online, im Schnitt, fertig (nicht gepostet), wartet auf den geplanten Post: je ein Video aus den Beispiel-Daten.
        let titel = ["Day 12 · First Pour", "Workshop Tour", "Pouring in slow motion", "Cleaning the casting"]
        return titel.compactMap { gesucht in
            guard let video = daten.videos.first(where: { $0.titel == gesucht }) else { return nil }
            return VideoMuster(
                id: video.id,
                titel: video.titel,
                stand: zustand.bildStand(von: video),
                bildformat: video.art.bildformat,
                plakette: FolgeFarbe.plakette(von: video, formate: daten.formate, videos: daten.videos)
            )
        }
    }
}

/// Muster 1: Kopf (Kanal-Pille, Konto), Leiste unten, Karte mit Zeilen, Format-Punkt, Takt-Balken, Folge-Plakette, Stand-Füllung in der Zeile.
struct BaukastenSeite: View {
    @Environment(AppZustand.self) private var zustand
    @State private var ort: TabOrt = .dashboard
    @State private var kanalOffen = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Abstand.normal) {
                    Karte {
                        ForEach(taktZeilen, id: \.self) { zeile in
                            TaktReihe(zeile: zeile, farbe: zustand.formatFarbe(zeile.formatId))
                        }
                    }
                    Karte {
                        ForEach(VideoMuster.aus(zustand)) { muster in
                            Zeile(
                                muster.titel,
                                vorne: { StandFuellung(stand: muster.stand, bildformat: muster.bildformat) },
                                unten: {
                                    HStack(spacing: Abstand.mittel) {
                                        if let plakette = muster.plakette {
                                            FolgePlakette(plakette: plakette)
                                        }
                                        Nebentext(muster.stand.kurzWort)
                                    }
                                }
                            )
                        }
                    }
                }
                .padding(.horizontal, Abstand.seite)
                .padding(.bottom, Mass.platzUnten)
            }
            // Platz für Kopf und Leiste, wie im Gerüst (`TabStapel`).
            .safeAreaPadding(.top, Mass.kopfPlatz)
            .safeAreaPadding(.bottom, Mass.leisteHoehe)
            .background(Farbe.hintergrund.wert)
            .toolbar(.hidden, for: .navigationBar)
        }
        .overlay(alignment: .top) {
            KopfLeiste(
                kanalName: zustand.gewaehlterKanal?.name,
                andere: zustand.kanaele
                    .filter { $0.id != zustand.gewaehlterKanal?.id }
                    .map { KanalEintrag(id: $0.id, name: $0.name) },
                kontoBuchstabe: zustand.kontoBuchstabe,
                offen: $kanalOffen,
                waehle: { _ in },
                hinzufuegen: {},
                kontoOeffnen: {}
            )
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            LeisteUnten(ort: $ort)
        }
        .tint(Farbe.akzent.wert)
    }

    private var taktZeilen: [TaktZeile] {
        guard let kanal = zustand.gewaehlterKanal else { return [] }
        return Takt.zeilen(kanal: kanal, formate: zustand.formate, videos: zustand.videos, jetzt: zustand.jetzt)
    }
}

/// Muster 1b: alle Stand-Füllungen (5 Stände × 3 Bildformate), das Zeichen auf dem Bild (5 Stände, hoch und quer) und die
/// Folge-Plakette in allen sieben Format-Farben.
struct BaukastenStand: View {
    private let spalten = Array(repeating: GridItem(.flexible(), spacing: Abstand.mittel, alignment: .leading), count: 4)

    private var staende: [BildStand] {
        BildStand.allCases.sorted { $0.stufe < $1.stufe }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                Karte("Stand-Füllung in der Zeile") {
                    KartenBlock {
                        ForEach(staende, id: \.self) { stand in
                            HStack(spacing: Abstand.mittel) {
                                Text(stand.wort)
                                    .font(Schrift.nebentext.font)
                                    .foregroundStyle(Farbe.text.wert)
                                    .lineLimit(2)
                                Spacer(minLength: 0)
                                StandFuellung(stand: stand, bildformat: .quer)
                                StandFuellung(stand: stand, bildformat: .hoch)
                                StandFuellung(stand: stand, bildformat: .quadratisch)
                            }
                        }
                    }
                }
                Karte("Zeichen auf dem Bild · hoch und quer") {
                    KartenBlock {
                        ForEach(staende, id: \.self) { stand in
                            HStack(spacing: Abstand.mittel) {
                                Text(stand.wort)
                                    .font(Schrift.nebentext.font)
                                    .foregroundStyle(Farbe.text.wert)
                                    .lineLimit(2)
                                Spacer(minLength: 0)
                                FeldBild(stand: stand, farbe: .violett, seitenverhaeltnis: Mass.rasterHoch)
                                    .frame(width: Mass.musterHoch)
                                FeldBild(stand: stand, farbe: .violett, seitenverhaeltnis: Mass.rasterQuer)
                                    .frame(width: Mass.musterQuer)
                            }
                        }
                    }
                }
                Karte("Folge-Plakette in den Format-Farben") {
                    KartenBlock {
                        LazyVGrid(columns: spalten, alignment: .leading, spacing: Abstand.mittel) {
                            ForEach(Array(FormatFarbe.allCases.enumerated()), id: \.offset) { stelle, farbe in
                                let nummer = 11 + stelle
                                FolgePlakette(
                                    plakette: Plakette(text: "D\(nummer)", ton: FolgeFarbe.ton(folgeNummer: nummer)),
                                    farbe: farbe)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.vertical, Abstand.gross)
        }
        .background(Farbe.hintergrund.wert)
    }
}

/// Muster 2: Knöpfe, Schalter, Chips.
struct BaukastenKnoepfe: View {
    @State private var modus = 0
    @State private var stufe = 1
    @State private var filter = "Alle"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                Nebentext("Knopf · Haupt")
                Knopf("Weiter", art: .haupt) {}
                Nebentext("Knopf · Neben")
                Knopf("Merken", symbol: "bookmark", art: .neben) {}

                Nebentext("Schalter · 2 Plätze")
                Schalter(plaetze: [
                    SchalterPlatz("Planen", wert: 0, kennung: Bedienkennung.musterSchalter(1)),
                    SchalterPlatz("Drehen", wert: 1, kennung: Bedienkennung.musterSchalter(2)),
                ], gewaehlt: $modus)
                Nebentext("Schalter · 3 Plätze")
                Schalter(plaetze: [
                    SchalterPlatz("Weit", wert: 0, kennung: Bedienkennung.musterSchalter(3)),
                    SchalterPlatz("Mittel", wert: 1, kennung: Bedienkennung.musterSchalter(4)),
                    SchalterPlatz("Nah", wert: 2, kennung: Bedienkennung.musterSchalter(5)),
                ], gewaehlt: $stufe)

                Nebentext("Chip (Filter)")
                ScrollView(.horizontal) {
                    HStack(spacing: Abstand.mittel) {
                        ForEach(["Alle", "60 Days", "Einzeln"], id: \.self) { name in
                            Chip(name, gewaehlt: filter == name) { filter = name }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                // Die Chips laufen bis zum Bildrand weiter, statt am Seitenrand abgeschnitten zu werden.
                .scrollClipDisabled()
            }
            .padding(.horizontal, Abstand.seite)
            .padding(.vertical, Abstand.gross)
        }
        .background(Farbe.hintergrund.wert)
        .tint(Farbe.akzent.wert)
    }
}

/// Muster 2b: Symbol + Wert, Warn-Zeile, Rückgängig-Hinweis, Eingabefeld.
struct BaukastenAnzeigen: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                Nebentext("Symbol + Wert")
                HStack(spacing: Abstand.rand) {
                    SymbolWert(symbol: "timer", wert: "6:40", vorlesen: "Dauer 6 Minuten 40")
                    SymbolWert(symbol: "rectangle.ratio.16.to.9", wert: "16:9", vorlesen: "Bildformat quer")
                    SymbolWert(symbol: "video", wert: "3", vorlesen: "3 Kameras")
                }

                Nebentext("Warn-Zeile")
                WarnZeile("Zu lang · Abschnitt 2 · 0:40 über dem Ziel")

                Nebentext("Rückgängig-Hinweis (5 s)")
                RueckgaengigHinweis(text: "Take gelöscht") {}

                Nebentext("Eingabefeld (Adresse, E-Mail, Ziffern)")
                EingabefeldMuster()
            }
            .padding(.horizontal, Abstand.seite)
            .padding(.vertical, Abstand.gross)
        }
        .background(Farbe.hintergrund.wert)
        .tint(Farbe.akzent.wert)
    }
}

/// Das Eingabefeld in einer Karte, in den drei Tastatur-Arten: leer (Platzhalter gedämpft) und mit Inhalt.
private struct EingabefeldMuster: View {
    @State private var adresse = ""
    @State private var email = "nathan@beispiel.test"
    @State private var ziffern = ""

    var body: some View {
        Karte("Eingabefeld") {
            Eingabefeld("cutr.desteny.at", text: $adresse, art: .adresse, vorlesen: "Adresse", kennung: Bedienkennung.musterAdresse)
            Eingabefeld("name@beispiel.at", text: $email, art: .email, vorlesen: "E-Mail", kennung: Bedienkennung.musterEmail)
            Eingabefeld("123456", text: $ziffern, art: .ziffern, vorlesen: "Code", kennung: Bedienkennung.musterZiffern)
        }
    }
}

/// Muster 3: alle Farben (Oberfläche, Format-Farben).
struct BaukastenFarben: View {
    private let spalten = Array(repeating: GridItem(.flexible(), spacing: Abstand.mittel, alignment: .leading), count: 3)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                Karte("Farben") {
                    KartenBlock {
                        LazyVGrid(columns: spalten, alignment: .leading, spacing: Abstand.mittel) {
                            ForEach(Farbe.allCases, id: \.self) { farbe in
                                FarbMuster(name: farbe.rawValue, farbe: farbe.wert)
                            }
                        }
                    }
                }
                Karte("Format-Farben") {
                    KartenBlock {
                        LazyVGrid(columns: spalten, alignment: .leading, spacing: Abstand.mittel) {
                            ForEach(FormatFarbe.allCases, id: \.self) { farbe in
                                FarbMuster(name: farbe.name, farbe: farbe.wert)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Abstand.seite)
            .padding(.vertical, Abstand.gross)
        }
        .background(Farbe.hintergrund.wert)
    }
}

private struct FarbMuster: View {
    let name: String
    let farbe: Color

    var body: some View {
        HStack(spacing: Abstand.mittel) {
            RoundedRectangle(cornerRadius: Radius.vorschau, style: .continuous)
                .fill(farbe)
                .frame(width: Mass.vorschau(.quadratisch).width, height: Mass.vorschau(.quadratisch).height)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.vorschau, style: .continuous)
                        .strokeBorder(Farbe.trennlinie.wert, lineWidth: Mass.duennerRand)
                }
            Text(name)
                .font(Schrift.nebentext.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(2)
        }
        .frame(minHeight: Mass.tippMin)
    }
}

/// Muster 4: alle Schriften mit Größe.
struct BaukastenSchrift: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                ForEach(Schrift.allCases, id: \.self) { schrift in
                    if schrift == .plakette {
                        FolgePlakette(plakette: Plakette(text: "Plakette \(Int(schrift.groesse))", ton: 1))
                    } else {
                        Text("\(schrift.name) \(Int(schrift.groesse))")
                            .font(schrift.font)
                            .foregroundStyle(Farbe.text.wert)
                    }
                }
            }
            .padding(.horizontal, Abstand.seite)
            .padding(.vertical, Abstand.gross)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Farbe.hintergrund.wert)
    }
}

private extension Schrift {
    var name: String {
        switch self {
        case .grosserTitel: return "Großer Titel"
        case .zahlGross: return "Große Zahl"
        case .abschnitt: return "Überschrift"
        case .zahl: return "Zahl"
        case .zeilenTitel: return "Zeilen-Titel"
        case .text: return "Text"
        case .eingabe: return "Eingabe"
        case .knopf: return "Knopf"
        case .chip: return "Chip"
        case .nebentext: return "Nebentext"
        case .beschriftung: return "Beschriftung"
        case .symbol: return "Symbol"
        case .plus: return "Plus"
        case .plakette: return "Plakette"
        }
    }
}

/// Muster 5: ein Blatt über dem Gerüst. Ein echtes Blatt lässt sich nicht abbilden, darum hier nachgezeichnet.
struct BaukastenBlatt: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            Geruest()
            BlattInhalt(titel: "Neues Video", schliessen: {}) {
                Eingang("Neues Video", kennung: Bedienkennung.musterEingang) {}
            }
            .frame(height: Mass.blattMuster)
            .background(
                Farbe.karte.wert,
                in: UnevenRoundedRectangle(topLeadingRadius: Radius.karte, topTrailingRadius: Radius.karte, style: .continuous)
            )
            .ignoresSafeArea(edges: .bottom)
        }
    }
}

/// Muster 6: die Bausteine der Übersicht: Karte mit Beschriftung und Verweis, mit großer Zahl und Säulen, Aufklapp-Zeile
/// mit Video-Zeilen, Eingang, Aktions-Leiste. Keine freistehenden Überschriften (VORGABE v4): Die Beschriftung steht in der Karte.
struct BaukastenUebersicht: View {
    @Environment(AppZustand.self) private var zustand
    @State private var offen = true

    var body: some View {
        let woche = Uebersicht.aufrufe(zustand.uebersicht.tage, heute: zustand.heute)
        let online = Array(Verlauf.eintraege(videos: zustand.videos).prefix(2))
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                Karte("Beschriftung", verweis: "Verweis", aktion: {}) {
                    KartenBlock {
                        Text(woche.summeText)
                            .font(Schrift.zahlGross.font)
                            .foregroundStyle(Farbe.text.wert)
                        Saeulen(woche.saeulen)
                    }
                }
                Karte("Aufklapp-Zeile", verweis: KalenderText.woche(zustand.heute.kalenderwoche.woche)) {
                    Aufklapper("Zuletzt online", offen: $offen, kennung: Bedienkennung.aufklapper) {
                        ForEach(online, id: \.video.id) { eintrag in
                            VideoZeile(verlauf: eintrag, zustand: zustand) {}
                        }
                    }
                }
                Karte {
                    Eingang("Neues Video", kennung: Bedienkennung.musterEingang) {}
                }
            }
            .padding(.horizontal, Abstand.seite)
            .padding(.vertical, Abstand.gross)
        }
        .background(Farbe.hintergrund.wert)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AktionsLeiste {
                Knopf("Neben", art: .neben) {}
                Knopf("Haupt") {}
            }
        }
        .tint(Farbe.akzent.wert)
    }
}

/// Muster 7: alle neun Plattform-Zeichen (gleich groß), Filter, Vergleich, Schalter Liste · Raster und Format-Kacheln.
struct BaukastenPlattformen: View {
    @Environment(AppZustand.self) private var zustand
    @State private var ansicht: AnsichtArt = .raster
    private let spalten = Array(repeating: GridItem(.flexible(), spacing: Abstand.normal, alignment: .leading), count: 5)

    var body: some View {
        let sicht = zustand.sicht
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                Karte("Plattformen", plus: PlusZiel(vorlesen: "Neu", kennung: Bedienkennung.musterPlus, aktion: {})) {
                    KartenBlock {
                        LazyVGrid(columns: spalten, alignment: .leading, spacing: Abstand.rand) {
                            ForEach(PlattformArt.allCases, id: \.self) { art in
                                PlattformZeichen(art: art, groesse: Mass.plattformZeichen * 1.5)
                            }
                        }
                    }
                }
                PlattformFilter(optionen: zustand.auswahlOptionen, gewaehlt: sicht.auswahl, waehle: { _ in })
                Karte("Liste · Raster", rechts: AnyView(
                    AnsichtWahl(gewaehlt: $ansicht, kennungListe: "muster_liste", kennungRaster: "muster_raster"))
                ) {
                    KartenBlock {
                        ForEach(sicht.vergleich, id: \.plattform) { zeile in
                            PlattformVergleichReihe(zeile: zeile)
                        }
                    }
                }
                KachelRaster(kacheln: zustand.archivVideos.prefix(3).map { eintrag in
                    AnyView(ArchivKachelAnsicht(
                        eintrag: eintrag, symbol: eintrag.art.symbol, farbe: zustand.formatFarbe(eintrag.formatId), oeffne: {}))
                })
            }
            .padding(.horizontal, Abstand.seite)
            .padding(.vertical, Abstand.gross)
        }
        .background(Farbe.hintergrund.wert)
        .tint(Farbe.akzent.wert)
    }
}

/// Bild-Test der Plattform-Zeichen (Auftrag D10): YouTube, Instagram, TikTok und Pinterest groß nebeneinander, darunter dieselben
/// in normaler Größe. Alle vier haben dieselbe Strichstärke (`Mass.plattformStrich`) und wirken gleich schwer; erkennbar, aber
/// keine Logos.
struct BaukastenPlattformZeichen: View {
    private let arten: [PlattformArt] = [.youtube, .instagram, .tiktok, .pinterest]

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.bereich) {
            HStack(spacing: 0) {
                ForEach(arten, id: \.self) { art in
                    PlattformZeichen(art: art, groesse: Mass.plattformZeichen * 3)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(art.name)
                }
            }
            HStack(spacing: 0) {
                ForEach(arten, id: \.self) { art in
                    PlattformZeichen(art: art)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(art.name)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Abstand.seite)
        .padding(.top, Abstand.bereich)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Farbe.hintergrund.wert)
    }
}
