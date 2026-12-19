import SwiftUI
import DrehKern

/// Archiv (Version 9): alles, was schon da ist – Videos, Clips, Sounds. Ganz oben die Suchleiste (sucht im gewählten Bereich und
/// trennt den Kopf vom Inhalt), darunter die Art (Videos · Clips · Sounds), darunter immer die Ordner: bei Videos die Formate,
/// darin die Videos (neueste zuerst), darin die Shorts eines Videos; bei Clips die Tätigkeiten, bei Sounds das, was zu hören ist.
/// Es gibt keine Sicht zum Umschalten und keine Chips mehr (D9). Einziger Zusatz: Clips lassen sich nach Ort filtern (ein ruhiger
/// Knopf im Kopf). Mit Suchtext stehen statt der Ordner die Treffer als flache Liste da. Ohne Kanal steht „Kanal anlegen“.
/// Die Seite rechnet nichts: Treffer, Orte, Ordner, Ebenen, Reihenfolge und Texte kommen aus dem Kern (`Archiv`).
struct VideosSeite: View {
    @Environment(AppZustand.self) private var zustand
    @State private var art: ArchivArt
    @State private var suche: String
    private let anfang: ArchivStart
    private let oeffne: (Ziel) -> Void

    /// - Parameters:
    ///   - anfang: Art, Suchtext, Ort und Ordner, mit denen die Seite startet (für die Bilder); normal Videos, ganz oben.
    ///   - oeffne: geht tiefer (Seite von rechts).
    init(anfang: ArchivStart = ArchivStart(), oeffne: @escaping (Ziel) -> Void) {
        _art = State(initialValue: anfang.art)
        _suche = State(initialValue: anfang.suche)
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
                    Suchleiste(platzhalter: art.suchHinweis, text: $suche)
                    artWahl
                    // Wer die Art wechselt, startet ohne Ort-Filter und ganz oben; der Suchtext bleibt und sucht im neuen Bereich.
                    ArchivInhalt(
                        art: art, suche: suche, anfang: art == anfang.art ? anfang : ArchivStart(art: art), oeffne: oeffne
                    )
                    .id(art)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.mittel)
            .padding(.bottom, Mass.platzUnten)
        }
        .scrollDismissesKeyboard(.immediately)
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

/// Der Inhalt des Archivs für eine Art: die Ordner (oder mit Suchtext die Treffer) und bei Clips der Ort-Filter im Kopf.
/// Der Weg durch die Ordner und der gewählte Ort gehören zu dieser Art.
struct ArchivInhalt: View {
    @Environment(AppZustand.self) private var zustand
    let art: ArchivArt
    let suche: String
    private let oeffne: (Ziel) -> Void
    @State private var pfad: [ArchivSchritt]
    @State private var ort: String?
    @State private var ortOffen: Bool

    init(art: ArchivArt, suche: String, anfang: ArchivStart, oeffne: @escaping (Ziel) -> Void) {
        self.art = art
        self.suche = suche
        self.oeffne = oeffne
        _pfad = State(initialValue: anfang.pfad)
        _ort = State(initialValue: anfang.ort)
        _ortOffen = State(initialValue: anfang.ortOffen)
    }

    var body: some View {
        let alle = zustand.archivEintraege(art)
        // Ein Ort, den es nicht (mehr) gibt, gilt nicht (der Kern sagt es).
        let gewaehlterOrt = Archiv.gueltigerOrt(ort, art: art, eintraege: alle)
        VStack(alignment: .leading, spacing: Abstand.normal) {
            if alle.isEmpty {
                Eingang("Neues Video", kennung: Bedienkennung.neuesVideoImKanal) {
                    zustand.zeigeAnlegen(.video(formatId: nil))
                }
            } else if Archiv.sucht(suche) {
                trefferAnsicht(alle, ort: gewaehlterOrt)
            } else {
                ordnerAnsicht(alle, ort: gewaehlterOrt)
            }
        }
    }

    // MARK: - Kopf

    /// Links die Zahl („4 Ordner“, „12 Clips“), rechts bei Clips der Ort-Filter und – wo Einträge stehen – Liste · Raster.
    /// Ist der Ort-Filter offen, steht seine kleine Liste direkt darunter.
    @ViewBuilder
    private func kopf(_ anzahlText: String, alle: [ArchivEintrag], ort gewaehlterOrt: String?, mitAnsicht: Bool) -> some View {
        HStack(spacing: Abstand.mittel) {
            Nebentext(anzahlText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if art.hatOrtFilter {
                ArchivOrtKnopf(
                    text: Archiv.ortFilterText(gewaehlterOrt), gewaehlt: gewaehlterOrt != nil, offen: ortOffen,
                    aktion: { ortOffen.toggle() })
            }
            if mitAnsicht {
                AnsichtWahl(
                    gewaehlt: Binding(
                        get: { zustand.videosAnsicht },
                        set: { zustand.waehle(videosAnsicht: $0) }),
                    kennungListe: Bedienkennung.videosListe, kennungRaster: Bedienkennung.videosRaster)
            }
        }
        if art.hatOrtFilter && ortOffen {
            ArchivOrtListe(
                orte: Archiv.orte(art: art, eintraege: alle), gewaehlt: gewaehlterOrt,
                waehle: { neu in
                    // Ein neuer Ort startet ganz oben: der Ordner von vorher hat dort vielleicht nichts.
                    ort = neu
                    ortOffen = false
                    pfad = []
                })
        }
    }

    // MARK: - Suche

    /// Die Treffer im gewählten Bereich als flache Liste (neueste zuerst); ohne Treffer nur „Kein Treffer“.
    @ViewBuilder
    private func trefferAnsicht(_ alle: [ArchivEintrag], ort gewaehlterOrt: String?) -> some View {
        let treffer = Archiv.treffer(art: art, text: suche, ort: gewaehlterOrt, eintraege: alle)
        kopf(
            Archiv.trefferText(art: art, anzahl: treffer.count), alle: alle, ort: gewaehlterOrt,
            mitAnsicht: !treffer.isEmpty)
        if !treffer.isEmpty {
            eintraegeAnsicht(treffer, oeffnen: { oeffnenAktion($0) })
        }
    }

    // MARK: - Ordner

    @ViewBuilder
    private func ordnerAnsicht(_ alle: [ArchivEintrag], ort gewaehlterOrt: String?) -> some View {
        // Der Ort-Filter wirkt auf Ordner und Inhalt (nur Clips; sonst bleiben alle).
        let sichtbar = Archiv.nurArt(art, ort: gewaehlterOrt, eintraege: alle)
        let ebene = Archiv.ebene(art: art, sicht: .ordner, pfad: pfad, eintraege: sichtbar, formate: zustand.formate)
        if ebene.pfad.isEmpty {
            kopf(ebene.anzahlText, alle: alle, ort: gewaehlterOrt, mitAnsicht: false)
            KachelRaster(kacheln: ebene.ordner.map { kachel in AnyView(ordner(kachel)) })
        } else {
            ebenenKopf(ebene)
            if let video = ebene.video {
                Karte { ArchivZeileAnsicht(eintrag: video, symbol: video.art.symbol, oeffne: oeffnenAktion(video)) }
            }
            kopf(ebene.anzahlText, alle: alle, ort: gewaehlterOrt, mitAnsicht: true)
            eintraegeAnsicht(
                ebene.eintraege,
                oeffnen: { eintrag in
                    // Ein Video mit Shorts öffnet erst seine Shorts; ein Video ohne Shorts öffnet seine Seite.
                    guard ebene.video == nil, let videoId = eintrag.videoId,
                        !Archiv.shorts(aus: videoId, in: sichtbar).isEmpty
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
