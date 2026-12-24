import SwiftUI
import DrehKern

/// Archiv (Version 10): alles, was schon da ist – Videos, Clips, Sounds. Ganz oben die Suchleiste (sucht im gewählten Bereich und
/// trennt den Kopf vom Inhalt) und rechts daneben der Umschalter Liste · Kacheln (D10: eine Einstellung für Videos, Clips und
/// Sounds), darunter die Art (Videos · Clips · Sounds), darunter immer die Ordner: bei Videos die Formate, darin die Videos
/// (neueste zuerst), darin die Shorts eines Videos; bei Clips die Tätigkeiten, bei Sounds das, was zu hören ist. Clips lassen sich
/// nach Ort filtern: eine Pille im Kopf, aus der das Pop-up mit den Orten wächst (D10). Mit Suchtext stehen statt der Ordner die
/// Treffer da. Ohne Kanal steht „Kanal anlegen“.
/// Die Seite rechnet nichts: Treffer, Orte, Ordner, Ebenen, Reihenfolge und Texte kommen aus dem Kern (`Archiv`, `ArchivDarstellung`).
struct VideosSeite: View {
    @Environment(AppZustand.self) private var zustand
    /// Die gewählte Art; gezeigt wird `art` (fehlt die gewählte, weil sie leer ist, stehen die Videos da).
    @State private var gewaehlteArt: ArchivArt
    @State private var suche: String
    /// Liste oder Kacheln: eine Einstellung für alle Arten (D10).
    @State private var darstellung: ArchivDarstellung
    /// Nur Clips: der gewählte Ort (nil = alle) und ob sein Pop-up offen ist. Sie liegen bei der Seite, weil das Pop-up die ganze
    /// Seite deckt; wer die Art wechselt, startet ohne Ort.
    @State private var ort: String?
    @State private var ortOffen: Bool
    /// Pille und Pop-up des Ort-Filters teilen sich diesen Raum (das Pop-up wächst aus der Pille).
    @Namespace private var raum
    private let anfang: ArchivStart
    private let oeffne: (Ziel) -> Void

    /// - Parameters:
    ///   - anfang: Art, Suchtext, Ort, Ordner und Darstellung, mit denen die Seite startet (für die Bilder); normal Videos, ganz oben.
    ///   - oeffne: geht tiefer (Seite von rechts).
    init(anfang: ArchivStart = ArchivStart(), oeffne: @escaping (Ziel) -> Void) {
        _gewaehlteArt = State(initialValue: anfang.art)
        _suche = State(initialValue: anfang.suche)
        _darstellung = State(initialValue: anfang.darstellung)
        _ort = State(initialValue: anfang.ort)
        _ortOffen = State(initialValue: anfang.ortOffen)
        self.anfang = anfang
        self.oeffne = oeffne
    }

    /// Die gezeigte Art (Kern: Auftrag PE, leere Clips und Sounds fallen weg).
    private var art: ArchivArt {
        Archiv.gezeigteArt(gewaehlteArt, sichtbar: zustand.archivArten)
    }

    var body: some View {
        // Für das Pop-up des Ort-Filters: die Orte der Art und der gültige Ort (der Kern sagt beides).
        let alle = zustand.archivEintraege(art)
        let orte = Archiv.orte(art: art, eintraege: alle)
        let gewaehlterOrt = Archiv.gueltigerOrt(ort, art: art, eintraege: alle)
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.box) {
                AbgelehntHinweis()
                if zustand.gewaehlterKanal == nil {
                    Eingang("Kanal anlegen", kennung: Bedienkennung.kanalNeu) {
                        zustand.zeigeAnlegen(.kanal)
                    }
                } else {
                    // Wer die Art wechselt, startet ganz oben; der Suchtext bleibt und sucht im neuen Bereich.
                    ArchivInhalt(
                        art: art, suche: suche, darstellung: darstellung, ort: $ort, ortOffen: $ortOffen, raum: raum,
                        pfad: art == anfang.art ? anfang.pfad : [], oeffne: oeffne
                    )
                    .id(art)
                    // Auftrag E09: Was im Papierkorb liegt, steht hier unter den Videos (nur wenn etwas drin liegt).
                    if art == .videos, !zustand.videosImPapierkorb.isEmpty {
                        papierkorbKarte
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Abstand.seite)
            .padding(.top, Abstand.box)
            .padding(.bottom, Mass.platzUnten)
        }
        // D12: Suchleiste und Art bleiben oben fest, nur der Inhalt darunter rollt (und läuft unter ihnen weich aus).
        .safeAreaInset(edge: .top, spacing: 0) {
            if zustand.gewaehlterKanal != nil {
                festerKopf
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: art) {
            ort = nil
            ortOffen = false
        }
        // Das Pop-up des Ort-Filters deckt die ganze Seite (unscharf und abgedunkelt) und wächst aus der Pille im Kopf.
        .pillenPopup(offen: $ortOffen, titel: "Ort", raum: raum, kennung: Bedienkennung.archivOrtKnopf) {
            ArchivOrtListe(
                orte: orte, gewaehlt: gewaehlterOrt,
                waehle: { neu in
                    Bewegung.mit(.ueberlagerung) {
                        ort = neu
                        ortOffen = false
                    }
                })
        }
    }

    /// „Papierkorb“ mit der Zahl der Videos darin; ein Tipp öffnet die Seite, auf der man sie zurückholt.
    private var papierkorbKarte: some View {
        Karte {
            Taste(haptik: .leicht, stil: .zeile, aktion: { oeffne(.papierkorb) }) {
                Zeile(PapierkorbText.liste, unten: {
                    Nebentext(PapierkorbText.anzahlText(zustand.videosImPapierkorb.count))
                }, hinten: {
                    ZeilenPfeil()
                })
            }
            .accessibilityIdentifier(Bedienkennung.papierkorbListe)
        }
    }

    /// Der feste Kopf (D12): Suchleiste mit Liste · Kacheln, darunter die Art. Dahinter deckt der Hintergrund, darunter läuft der
    /// Inhalt auf `Abstand.box` aus; der Inhalt beginnt `Abstand.box` darunter und steht in Ruhe ganz im Klaren.
    private var festerKopf: some View {
        VStack(alignment: .leading, spacing: Abstand.box) {
            HStack(spacing: Abstand.mittel) {
                Suchleiste(platzhalter: art.suchHinweis, text: $suche)
                darstellungKnopf
            }
            // Auftrag PE: Gibt es nur Videos, fehlt die Wahl (leere Clips und Sounds wären eine Sackgasse).
            if Archiv.zeigtArtWahl(zustand.archivArten) {
                artWahl
            }
        }
        .padding(.horizontal, Abstand.seite)
        .padding(.top, Abstand.box)
        .weicherRand(.oben)
    }

    /// Liste · Kacheln, rechts neben der Suche, so hoch wie sie (D12: sichtbar 44, wie die Suchleiste gefasst). Das Zeichen zeigt, wohin ein Tipp schaltet (wie Ton an/aus): Was gerade
    /// gilt, sieht man am Inhalt darunter; zeigte der Knopf dasselbe noch einmal, sagte er nichts Neues.
    private var darstellungKnopf: some View {
        SucheNebenKnopf(
            symbol: darstellung.umgeschaltet.symbol, vorlesen: "Als " + darstellung.umgeschaltet.wort + " zeigen",
            kennung: Bedienkennung.archivDarstellung
        ) {
            Bewegung.mit(.wechsel) { darstellung = darstellung.umgeschaltet }
        }
    }

    /// Videos · Clips · Sounds (nur die, in denen etwas liegt).
    private var artWahl: some View {
        GlasSchalter(
            plaetze: zustand.archivArten.map { art in
                SchalterPlatz(art.titel, wert: art, symbol: nil, kennung: Bedienkennung.bibliothek(art.rawValue))
            },
            gewaehlt: $gewaehlteArt)
    }
}

/// Der Inhalt des Archivs für eine Art: die Ordner (oder mit Suchtext die Treffer) und bei Clips die Ort-Pille im Kopf.
/// Der Weg durch die Ordner gehört zu dieser Art; Ort und Darstellung kommen von der Seite.
struct ArchivInhalt: View {
    @Environment(AppZustand.self) private var zustand
    let art: ArchivArt
    let suche: String
    let darstellung: ArchivDarstellung
    @Binding var ort: String?
    @Binding var ortOffen: Bool
    let raum: Namespace.ID
    private let oeffne: (Ziel) -> Void
    @State private var pfad: [ArchivSchritt]
    /// D12: Mitte jeder Ordner-Kachel (im Raum des Inhalts); daraus wächst der geöffnete Ordner.
    @State private var kachelMitten: [String: CGPoint] = [:]
    /// Die Mitte der Kachel, aus der der offene Ordner gewachsen ist (zurück schrumpft er wieder hinein).
    @State private var ursprung: CGPoint = .zero
    private static let raumName = "archivInhalt"

    init(
        art: ArchivArt, suche: String, darstellung: ArchivDarstellung, ort: Binding<String?>, ortOffen: Binding<Bool>,
        raum: Namespace.ID, pfad: [ArchivSchritt], oeffne: @escaping (Ziel) -> Void
    ) {
        self.art = art
        self.suche = suche
        self.darstellung = darstellung
        self._ort = ort
        self._ortOffen = ortOffen
        self.raum = raum
        self.oeffne = oeffne
        _pfad = State(initialValue: pfad)
    }

    var body: some View {
        let alle = zustand.archivEintraege(art)
        // Ein Ort, den es nicht (mehr) gibt, gilt nicht (der Kern sagt es).
        let gewaehlterOrt = Archiv.gueltigerOrt(ort, art: art, eintraege: alle)
        VStack(alignment: .leading, spacing: Abstand.normal) {
            if alle.isEmpty {
                // Auftrag PE: „Neues Video“ gehört nur zu den Videos (leere Clips und Sounds zeigt die Seite gar nicht).
                if art == .videos {
                    Eingang("Neues Video", kennung: Bedienkennung.neuesVideoImKanal) {
                        zustand.zeigeAnlegen(.video(formatId: nil))
                    }
                }
            } else if Archiv.sucht(suche) {
                trefferAnsicht(alle, ort: gewaehlterOrt)
            } else {
                ordnerAnsicht(alle, ort: gewaehlterOrt)
            }
        }
        .coordinateSpace(.named(Self.raumName))
        // D12: Treffer und Ordner wechseln weich, sobald die Suche beginnt oder endet (nicht bei jedem Buchstaben).
        .animation(Bewegung.wechsel.animation, value: Archiv.sucht(suche))
        // Ein neuer Ort startet ganz oben: der Ordner von vorher hat dort vielleicht nichts.
        .onChange(of: ort) { pfad = [] }
        // Auftrag PE: Die Leiste muss wissen, ob Ordner offen sind; ein erneuter Tipp auf den Archiv-Tab schließt sie.
        .onAppear { zustand.archivOrdnerTiefe = pfad.count }
        .onChange(of: pfad) { zustand.archivOrdnerTiefe = pfad.count }
        .onChange(of: zustand.archivZurWurzel) { Bewegung.mit(.wechsel) { pfad = [] } }
    }

    // MARK: - Kopf

    /// Links die Zahl („4 Ordner“, „12 Clips“), rechts bei Clips die Ort-Pille; ein Tipp lässt aus ihr das Pop-up der Orte wachsen.
    private func kopf(_ anzahlText: String, ort gewaehlterOrt: String?) -> some View {
        HStack(spacing: Abstand.mittel) {
            Nebentext(anzahlText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if art.hatOrtFilter {
                ortPille(Archiv.ortFilterText(gewaehlterOrt))
            }
        }
    }

    private func ortPille(_ text: String) -> some View {
        PopupPille(offen: $ortOffen, raum: raum, kennung: Bedienkennung.archivOrtKnopf, vorlesen: "Ort wählen, " + text) {
            HStack(spacing: Abstand.klein) {
                Image(systemName: "mappin.and.ellipse")
                    .accessibilityHidden(true)
                Text(text)
                Image(systemName: "chevron.down")
                    .accessibilityHidden(true)
            }
        }
    }

    // MARK: - Suche

    /// Die Treffer im gewählten Bereich als flache Liste (neueste zuerst); ohne Treffer nur „Kein Treffer“.
    @ViewBuilder
    private func trefferAnsicht(_ alle: [ArchivEintrag], ort gewaehlterOrt: String?) -> some View {
        let treffer = Archiv.treffer(art: art, text: suche, ort: gewaehlterOrt, eintraege: alle)
        kopf(Archiv.trefferText(art: art, anzahl: treffer.count), ort: gewaehlterOrt)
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
            VStack(alignment: .leading, spacing: Abstand.normal) {
                kopf(ebene.anzahlText, ort: gewaehlterOrt)
                ordnerListe(ebene.ordner)
            }
            .transition(.opacity)
        } else {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                ebenenInhalt(ebene, sichtbar: sichtbar, ort: gewaehlterOrt)
            }
            // D12: Der Ordner wächst aus seiner Kachel und schrumpft beim Zurück wieder hinein.
            .transition(Bewegung.ausKachel(ursprung))
        }
    }

    /// Eine Ebene im Ordner: Zurück und Name, bei den Shorts das Video, darunter die Einträge.
    @ViewBuilder
    private func ebenenInhalt(_ ebene: ArchivEbene, sichtbar: [ArchivEintrag], ort gewaehlterOrt: String?) -> some View {
        ebenenKopf(ebene)
        if let video = ebene.video {
            Karte { ArchivZeileAnsicht(eintrag: video, symbol: video.art.symbol, oeffne: oeffnenAktion(video)) }
        }
        kopf(ebene.anzahlText, ort: gewaehlterOrt)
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

    /// Die Ordner ganz oben als Kacheln (2er-Raster) oder als Zeilen, je nach Darstellung.
    @ViewBuilder
    private func ordnerListe(_ ordner: [ArchivOrdnerKachel]) -> some View {
        if darstellung == .kacheln {
            KachelRaster(
                kacheln: ordner.map { kachel in
                    AnyView(
                        ArchivOrdnerAnsicht(kachel: kachel, farbe: ordnerFarbe(kachel), oeffne: oeffneOrdner(kachel))
                            .modifier(KachelMitte(id: kachel.id, raum: Self.raumName, mitten: $kachelMitten)))
                })
        } else {
            Karte {
                ForEach(ordner, id: \.id) { kachel in
                    ArchivOrdnerZeile(kachel: kachel, farbe: ordnerFarbe(kachel), oeffne: oeffneOrdner(kachel))
                        .modifier(KachelMitte(id: kachel.id, raum: Self.raumName, mitten: $kachelMitten))
                }
            }
        }
    }

    /// Bei Videos die Farbe des Formats; Clips und Sounds haben keine.
    private func ordnerFarbe(_ kachel: ArchivOrdnerKachel) -> FormatFarbe? {
        art == .videos ? zustand.formatFarbe(kachel.formatId) : nil
    }

    private func oeffneOrdner(_ kachel: ArchivOrdnerKachel) -> () -> Void {
        {
            ursprung = kachelMitten[kachel.id] ?? .zero
            Bewegung.mit(.aufklappen) { pfad = [.ordner(kachel.id)] }
        }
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

    /// Die Einträge als Kacheln oder Liste (für Videos, Clips und Sounds gleich); `oeffnen` sagt je Eintrag, was Antippen tut
    /// (nil = nichts, dann ist er kein Knopf).
    @ViewBuilder
    private func eintraegeAnsicht(_ eintraege: [ArchivEintrag], oeffnen: @escaping (ArchivEintrag) -> (() -> Void)?) -> some View {
        if darstellung == .kacheln {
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

/// D12: merkt sich die Mitte einer Ordner-Kachel (oder -Zeile) im Raum des Archiv-Inhalts; aus ihr wächst der geöffnete Ordner.
private struct KachelMitte: ViewModifier {
    let id: String
    let raum: String
    @Binding var mitten: [String: CGPoint]

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(raum)) }, action: { rahmen in
            mitten[id] = CGPoint(x: rahmen.midX, y: rahmen.midY)
        })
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
            VStack(alignment: .leading, spacing: Abstand.box) {
                // E09: Hat jemand anderes das Format inzwischen geändert, steht der Satz dazu hier.
                AbgelehntHinweis()
                uebersicht(kachel)
                plan
                videos(eintraege)
                aendernKarte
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

    // MARK: - Ändern (Auftrag E09)

    /// „Format ändern“ öffnet das Blatt (Name, Takt, Länge, Hoch/Quer); „Einzeln“ ist kein Format und hat nichts zu ändern.
    @ViewBuilder
    private var aendernKarte: some View {
        if let formatId {
            Karte {
                Taste(haptik: .leicht, stil: .zeile, aktion: { zustand.zeigeAendern(.formatAendern(formatId)) }) {
                    Zeile("Format ändern", hinten: {
                        ZeilenPfeil()
                    })
                }
                .accessibilityIdentifier(Bedienkennung.formatAendern)
            }
        }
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
