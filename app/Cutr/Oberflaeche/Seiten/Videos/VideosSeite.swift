import SwiftUI
import DrehKern

/// Archiv (Version 8): alles, was schon da ist – Videos, Clips, Sounds. Oben die Art (Videos · Clips · Sounds, je mit festem
/// Zeichen), darunter ein kleiner eigener Filter je Art (Videos: Ordner · Chronologisch; Clips: Ordner · Orte · Chronologisch;
/// Sounds: Ordner · Chronologisch), den die App sich merkt. Die Ordner-Ansicht ist ein Raster aus Ordnern (zwei Spalten): bei
/// Videos die Formate, darin die Videos, darin die Shorts eines Videos; bei Clips die Tätigkeiten (oder Orte), bei Sounds das, was
/// zu hören ist. Chronologisch ist die flache Liste mit Filter-Chips wie bisher. Ohne Kanal steht „Kanal anlegen“. Die Seite rechnet
/// nichts: Ordner, Ebenen, Reihenfolge, Filter-Werte und Texte kommen aus dem Kern (`Archiv`, `ArchivSicht`).
struct VideosSeite: View {
    @Environment(AppZustand.self) private var zustand
    @State private var art: ArchivArt
    private let anfang: ArchivStart
    private let oeffne: (Ziel) -> Void

    /// - Parameters:
    ///   - anfang: Art, Sicht, Ordner und Filter, mit denen die Seite startet (für die Bilder); normal Videos, Ordner.
    ///   - oeffne: geht tiefer (Seite von rechts).
    init(anfang: ArchivStart = ArchivStart(), oeffne: @escaping (Ziel) -> Void) {
        _art = State(initialValue: anfang.art)
        self.anfang = anfang
        self.oeffne = oeffne
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                AbgelehntHinweis()
                if zustand.gewaehlterKanal == nil {
                    Eingang("Kanal anlegen", kennung: Bedienkennung.kanalNeu) {
                        zustand.zeigeAnlegen(.kanal)
                    }
                } else {
                    artWahl
                    // Wer die Art wechselt, startet in der gemerkten Sicht dieser Art, ohne Filter und ganz oben.
                    ArchivInhalt(art: art, anfang: art == anfang.art ? anfang : ArchivStart(art: art), oeffne: oeffne)
                        .id(art)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
    }

    /// Videos · Clips · Sounds.
    private var artWahl: some View {
        GlasSchalter(
            plaetze: ArchivArt.allCases.map { art in
                SchalterPlatz(art.titel, wert: art, symbol: nil, kennung: Bedienkennung.bibliothek(art.rawValue))
            },
            gewaehlt: $art)
    }
}

/// Der Inhalt des Archivs für eine Art: der kleine Filter (Ordner · Orte · Chronologisch, gemerkt unter `ArchivArt.sichtSchluessel`)
/// und darunter die Ordner-Ansicht oder die Liste. Der Weg durch die Ordner und die Chips der Liste gehören zu dieser Art.
struct ArchivInhalt: View {
    @Environment(AppZustand.self) private var zustand
    let art: ArchivArt
    private let oeffne: (Ziel) -> Void
    @AppStorage private var sichtText: String
    @State private var pfad: [ArchivSchritt]
    @State private var gruppe: String?
    @State private var taetigkeit: String?

    init(art: ArchivArt, anfang: ArchivStart, oeffne: @escaping (Ziel) -> Void) {
        self.art = art
        self.oeffne = oeffne
        // Für die Bilder: Eine Sicht aus dem Start gilt wie eine gewählte (der Speicher bleibt sonst, wie er war).
        if let sicht = anfang.sicht { UserDefaults.standard.set(sicht.rawValue, forKey: art.sichtSchluessel) }
        _sichtText = AppStorage(wrappedValue: art.standardSicht.rawValue, art.sichtSchluessel)
        _pfad = State(initialValue: anfang.pfad)
        _gruppe = State(initialValue: anfang.gruppe)
        _taetigkeit = State(initialValue: anfang.taetigkeit)
    }

    private var sicht: ArchivSicht { art.gueltigeSicht(text: sichtText) }

    var body: some View {
        let alle = zustand.archivEintraege(art)
        VStack(alignment: .leading, spacing: Abstand.normal) {
            sichtWahl
            if alle.isEmpty {
                Eingang("Neues Video", kennung: Bedienkennung.neuesVideoImKanal) {
                    zustand.zeigeAnlegen(.video(formatId: nil))
                }
            } else if sicht == .chronologisch {
                chronologisch(alle)
            } else {
                ordnerAnsicht(alle)
            }
        }
    }

    // MARK: - Der kleine Filter

    /// Ordner · (Orte) · Chronologisch. Wer die Sicht wechselt, startet ganz oben und ohne Filter.
    private var sichtWahl: some View {
        Schalter(
            plaetze: art.sichten.map { sicht in
                SchalterPlatz(art.sichtTitel(sicht), wert: sicht, kennung: Bedienkennung.archivSicht(sicht.rawValue))
            },
            gewaehlt: Binding(
                get: { sicht },
                set: { neu in
                    sichtText = neu.rawValue
                    pfad = []
                    gruppe = nil
                    taetigkeit = nil
                })
        )
        .frame(maxWidth: CGFloat(art.sichten.count) * Mass.archivSichtPlatz)
    }

    // MARK: - Chronologisch

    @ViewBuilder
    private func chronologisch(_ alle: [ArchivEintrag]) -> some View {
        let treffer = Archiv.filtern(alle, gruppe: gruppe, taetigkeit: taetigkeit)
        filterReihe(Archiv.gruppen(alle).map(\.name), gewaehlt: $gruppe, reihe: Bedienkennung.archivReiheOrt)
        if art == .clips {
            filterReihe(Archiv.taetigkeiten(alle).map(\.name), gewaehlt: $taetigkeit, reihe: Bedienkennung.archivReiheTaetigkeit)
        }
        kopfMitAnsicht(Archiv.anzahlText(art: art, anzahl: treffer.count))
        eintraegeAnsicht(treffer, oeffnen: { oeffnenAktion($0) })
    }

    /// „Alle“ und je ein Chip für jeden Wert; ein Tipp auf den gewählten Chip wählt wieder alle.
    private func filterReihe(_ namen: [String], gewaehlt: Binding<String?>, reihe: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Abstand.mittel) {
                Chip("Alle", gewaehlt: gewaehlt.wrappedValue == nil) { gewaehlt.wrappedValue = nil }
                    .accessibilityIdentifier(Bedienkennung.archivFilter(reihe: reihe, wert: "alle"))
                ForEach(namen, id: \.self) { name in
                    Chip(name, gewaehlt: gewaehlt.wrappedValue == name) {
                        gewaehlt.wrappedValue = gewaehlt.wrappedValue == name ? nil : name
                    }
                    .accessibilityIdentifier(Bedienkennung.archivFilter(reihe: reihe, wert: name))
                }
            }
        }
    }

    // MARK: - Ordner

    @ViewBuilder
    private func ordnerAnsicht(_ alle: [ArchivEintrag]) -> some View {
        let ebene = Archiv.ebene(art: art, sicht: sicht, pfad: pfad, eintraege: alle, formate: zustand.formate)
        if ebene.pfad.isEmpty {
            Nebentext(ebene.anzahlText)
            KachelRaster(kacheln: ebene.ordner.map { kachel in AnyView(ordner(kachel)) })
        } else {
            ebenenKopf(ebene)
            if let video = ebene.video {
                Karte { ArchivZeileAnsicht(eintrag: video, symbol: video.art.symbol, oeffne: oeffnenAktion(video)) }
            }
            kopfMitAnsicht(ebene.anzahlText)
            eintraegeAnsicht(
                ebene.eintraege,
                oeffnen: { eintrag in
                    // Ein Video mit Shorts öffnet erst seine Shorts; ein Video ohne Shorts öffnet seine Seite.
                    guard ebene.video == nil, let videoId = eintrag.videoId,
                        !Archiv.shorts(aus: videoId, in: alle).isEmpty
                    else { return oeffnenAktion(eintrag) }
                    return { Bewegung.mit(.wechsel) { pfad = ebene.pfad + [.video(videoId)] } }
                })
        }
    }

    private func ordner(_ kachel: ArchivOrdnerKachel) -> ArchivOrdnerAnsicht {
        ArchivOrdnerAnsicht(
            kachel: kachel, farbe: art == .videos ? zustand.formatFarbe(kachel.formatId) : nil,
            oeffne: { Bewegung.mit(.wechsel) { pfad = [.ordner(kachel.id)] } })
    }

    /// Zurück, der Name der Ebene („60 Days“, der Titel des Videos).
    private func ebenenKopf(_ ebene: ArchivEbene) -> some View {
        HStack(spacing: Abstand.mittel) {
            RundKnopf(symbol: "chevron.left", vorlesen: "Zurück", kennung: Bedienkennung.archivZurueck) {
                Bewegung.mit(.wechsel) { pfad = Array(ebene.pfad.dropLast()) }
            }
            Text(ebene.titel ?? "")
                .font(Schrift.abschnitt.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
    }

    // MARK: - Einträge

    /// Links die Zahl („12 Videos“), rechts Liste · Raster.
    private func kopfMitAnsicht(_ anzahlText: String) -> some View {
        HStack {
            Nebentext(anzahlText)
            Spacer(minLength: 0)
            AnsichtWahl(
                gewaehlt: Binding(
                    get: { zustand.videosAnsicht },
                    set: { zustand.waehle(videosAnsicht: $0) }),
                kennungListe: Bedienkennung.videosListe, kennungRaster: Bedienkennung.videosRaster)
        }
    }

    /// Die Einträge als Raster oder Liste; `oeffnen` sagt je Eintrag, was Antippen tut (nil = nichts, dann ist er kein Knopf).
    @ViewBuilder
    private func eintraegeAnsicht(_ eintraege: [ArchivEintrag], oeffnen: @escaping (ArchivEintrag) -> (() -> Void)?) -> some View {
        if zustand.videosAnsicht == .raster {
            KachelRaster(
                kacheln: eintraege.map { eintrag in
                    AnyView(
                        ArchivKachelAnsicht(
                            eintrag: eintrag, symbol: eintrag.art.symbol, farbe: zustand.formatFarbe(eintrag.formatId),
                            oeffne: oeffnen(eintrag)))
                })
        } else {
            Karte {
                ForEach(eintraege, id: \.id) { eintrag in
                    ArchivZeileAnsicht(eintrag: eintrag, symbol: eintrag.art.symbol, oeffne: oeffnen(eintrag))
                }
            }
        }
    }

    private func oeffnenAktion(_ eintrag: ArchivEintrag) -> (() -> Void)? {
        guard let videoId = eintrag.videoId else { return nil }
        return { oeffne(.video(videoId)) }
    }
}

extension Mass {
    /// Breite eines Platzes im kleinen Filter unter der Wahl der Art (der Filter ist schmaler als die Wahl der Art).
    static let archivSichtPlatz: CGFloat = 108
}

/// Seite eines Formats: Übersicht (Videos, Stände, Leistung), Plan (der Takt dieses Formats) und die Videos des Formats.
/// Die Seite rechnet nichts: Kachel, Takt und Reihenfolge der Videos kommen aus dem Kern.
struct FormatSeite: View {
    @Environment(AppZustand.self) private var zustand
    let formatId: Kennung?
    let oeffne: (Ziel) -> Void
    let neuesVideo: () -> Void

    init(formatId: Kennung?, oeffne: @escaping (Ziel) -> Void, neuesVideo: @escaping () -> Void) {
        self.formatId = formatId
        self.oeffne = oeffne
        self.neuesVideo = neuesVideo
    }

    var body: some View {
        let kachel = zustand.kachel(formatId: formatId)
        let eintraege = Ordner.eintraege(formatId: formatId, videos: zustand.videos)
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.rand) {
                uebersicht(kachel)
                plan
                videos(eintraege)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .background(Farbe.hintergrund.wert)
        .navigationTitle(kachel.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Übersicht

    private func uebersicht(_ kachel: FormatKachel) -> some View {
        Karte {
            KartenBlock {
                Beschriftung("Videos")
                HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                    Text(String(kachel.anzahl))
                        .font(Schrift.zahlGross.font)
                        .foregroundStyle(Farbe.text.wert)
                    if !kachel.standText.isEmpty {
                        Nebentext(kachel.standText)
                    }
                }
                .accessibilityElement(children: .combine)
                if !kachel.staende.isEmpty {
                    VStack(alignment: .leading, spacing: Abstand.mittel) {
                        ForEach(kachel.staende, id: \.bildStand) { eintrag in
                            standZeile(eintrag)
                        }
                    }
                }
                Beschriftung("Aufrufe")
                    .padding(.top, Abstand.normal)
                if kachel.leistung.hatZahlen {
                    HStack(alignment: .firstTextBaseline, spacing: Abstand.mittel) {
                        Text(kachel.leistung.summeText)
                            .font(Schrift.zahlGross.font)
                            .foregroundStyle(Farbe.text.wert)
                        Nebentext(kachel.leistungText)
                    }
                    .accessibilityElement(children: .combine)
                    if let titel = kachel.leistung.besteTitel, let wert = kachel.leistung.besteText {
                        Nebentext("Bestes Video: \(titel) · \(wert)")
                    }
                } else {
                    Nebentext(kachel.leistungText)
                }
            }
        }
    }

    private func standZeile(_ eintrag: StandAnzahl) -> some View {
        HStack(spacing: Abstand.normal) {
            Text(String(eintrag.anzahl))
                .font(Schrift.zeilenTitel.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(minWidth: Abstand.gross, alignment: .leading)
            Text(eintrag.bildStand.wort)
                .font(Schrift.zeilenTitel.font)
                .foregroundStyle(Farbe.nebentext.wert)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Plan

    /// Der Takt dieses Formats: Welche Zeilen es gibt und wie sie heißen, sagt der Kern (`Takt.zeilen`).
    @ViewBuilder
    private var plan: some View {
        let zeilen = taktZeilen
        if !zeilen.isEmpty {
            Karte("Plan") {
                ForEach(zeilen, id: \.self) { zeile in
                    TaktReihe(zeile: zeile, farbe: zustand.formatFarbe(zeile.formatId), mitName: false)
                }
            }
        }
    }

    private var taktZeilen: [TaktZeile] {
        guard let kanal = zustand.gewaehlterKanal, formatId != nil else { return [] }
        return Takt.zeilen(kanal: kanal, formate: zustand.formate, videos: zustand.videos, jetzt: zustand.jetzt)
            .filter { $0.formatId == formatId }
    }

    // MARK: - Videos

    @ViewBuilder
    private func videos(_ eintraege: [OrdnerEintrag]) -> some View {
        if eintraege.isEmpty {
            Eingang("Neues Video", kennung: Bedienkennung.neuesVideoImFormat, aktion: neuesVideo)
        } else {
            Karte(
                "Videos",
                plus: PlusZiel(vorlesen: "Neues Video", kennung: Bedienkennung.neuesVideoImFormat, aktion: neuesVideo)
            ) {
                ForEach(eintraege, id: \.video.id) { eintrag in
                    VideoZeile(ordner: eintrag, zustand: zustand) {
                        oeffne(.video(eintrag.video.id))
                    }
                }
            }
        }
    }
}
