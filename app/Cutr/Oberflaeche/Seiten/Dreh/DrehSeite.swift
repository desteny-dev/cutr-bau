import SwiftUI
import DrehKern

/// Anfangs-Zustand der Seite Dreh, für die Bilder: das ⓘ-Pop-up mit den Zeichen offen.
struct DrehAnfang: Equatable, Sendable {
    var infoOffen: Bool

    init(infoOffen: Bool = false) {
        self.infoOffen = infoOffen
    }
}

/// Dreh (Auftrag D10): eine feste Fläche, die nicht scrollt. Von oben nach unten:
/// · die Woche: ‹ KW 51 › symmetrisch (Pfeile je 44 pt außen), darunter die wischbare Reihe der Format-Ringe genau dieser Woche
///   (groß „2“, klein „von 3“);
/// · der Kalender: oben rechts das ⓘ (was die Zeichen bedeuten; das Pop-up wächst aus dem Knopf) und der Schalter Woche · Monat;
///   darunter Woche als Streifen oder Monat; wechselt die Woche, blendet der Inhalt über;
/// · D12: der geöffnete Tag in einer eigenen Karte unter dem Kalender (der Abstand zwischen den Karten trennt Wochentage und
///   Videos; kein ＋ mehr, dafür gibt es „Neues Video“): so viele Videos, wie Platz haben (Regel im Kern:
///   `DrehFlaeche.teilung`); darunter (Auftrag SL) die offenen Videos ohne Termin, das zuletzt benutzte zuerst. Was nicht passt,
///   steht als „+ 2 weitere“ in der letzten Zeile und öffnet ein Blatt mit allen. Ein leerer Tag (heute oder später) zeigt den
///   Eingang „Video für diesen Tag“ (ganz ausgefüllt nur, wenn es auch nichts ohne Termin gibt);
/// · unten fest (D12): „Neues Video“ · Geräte (Symbol); die Hör-Probe ist seit Auftrag FP2 nicht mehr in der App.
/// Der Rhythmus steht seit D10 nur noch auf dem Dashboard; seitliches Wischen über den Kalender gibt es nicht mehr (die Pfeile
/// blättern). Passt die Fläche nicht (Monat auf dem kleinen iPhone, größte Schrift), rollt dieselbe Fläche, statt etwas
/// abzuschneiden. Die Seite rechnet nichts: Zahlen, Zeichen, Zeilen und alle Texte kommen aus dem Kern (`DrehUebersicht`,
/// `RhythmusAnsicht`, `DrehFlaeche`).
struct DrehTabSeite: View {   // Name ≠ Kern-Typ DrehSeite (20.12.: Schatten machte DrehSeite.meldung im App-Modul unerreichbar)
    @Environment(AppZustand.self) private var zustand
    @State private var infoOffen: Bool
    @State private var neuesOffen = false
    @State private var tagOffen = false
    /// Das Blatt, das nach dem Blatt „Neues Video“ kommt (zwei Blätter zugleich gehen nicht: erst schließt das eine).
    @State private var wartend: AnlegeBlatt?
    /// Auftrag OP: „Losfilmen“ im Blatt „Neues Video“ – nach dem Schließen des Blatts legt der Zustand das Video an (Format dabei).
    @State private var losfilmenWartet = false
    @State private var losfilmenFormat: Kennung?
    /// Auftrag PE: Der Tag, für den „Neues Video“ geöffnet wurde („Video für diesen Tag“); nil = ohne Termin.
    @State private var neuerTermin: Kalendertag?
    /// Freie Höhe für die Videos des Tags (gemessen; daraus rechnet der Kern, wie viele Zeilen passen).
    @State private var frei: CGFloat = 0
    @Namespace private var raum
    private let oeffne: (Ziel) -> Void

    /// - Parameters:
    ///   - anfang: Anfangs-Zustand (für die Bilder).
    ///   - oeffne: geht tiefer (Seite von rechts).
    init(anfang: DrehAnfang = DrehAnfang(), oeffne: @escaping (Ziel) -> Void) {
        _infoOffen = State(initialValue: anfang.infoOffen)
        self.oeffne = oeffne
    }

    var body: some View {
        Group {
            if zustand.gewaehlterKanal == nil {
                ScrollView {
                    Eingang("Kanal anlegen", kennung: Bedienkennung.kanalNeu) {
                        zustand.zeigeAnlegen(.kanal)
                    }
                    .padding(.horizontal, Abstand.seite)
                    .padding(.top, Abstand.box)
                }
            } else {
                ViewThatFits(in: .vertical) {
                    flaeche(fest: true)
                    ScrollView {
                        flaeche(fest: false)
                    }
                }
            }
        }
        .infoFenster(offen: $infoOffen, titel: "Zeichen", raum: raum, wachsenAus: Bedienkennung.info("dreh")) {
            StandLegende()
        }
        .blatt(istOffen: $neuesOffen, titel: "Neues Video") {
            ScrollView {
                NeuesVideoWahl(weiter: { blatt in
                    wartend = blatt.mitTermin(neuerTermin)
                    neuesOffen = false
                }, losfilmen: { formatId in
                    losfilmenFormat = formatId
                    losfilmenWartet = true
                    neuesOffen = false
                })
            }
        }
        .blatt(istOffen: $tagOffen, titel: DrehUebersicht.tagesTitel(zustand.drehBezug, heute: zustand.heute)) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(zustand.drehTagesEintraege, id: \.video.id) { eintrag in
                        DrehVideoZeile(eintrag: eintrag) {
                            tagOffen = false
                            oeffne(.video(eintrag.video.id))
                        }
                    }
                    let ohne = zustand.drehOhneTermin
                    if !ohne.isEmpty {
                        ohneTerminKopf(weitere: 0)
                        ForEach(ohne, id: \.video.id) { eintrag in
                            DrehVideoZeile(eintrag: eintrag) {
                                tagOffen = false
                                oeffne(.video(eintrag.video.id))
                            }
                        }
                    }
                }
            }
        }
        .onChange(of: neuesOffen) { _, offen in
            guard !offen else { return }
            if losfilmenWartet {
                losfilmenWartet = false
                let formatId = losfilmenFormat
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(Mass.blattWechselPause))
                    _ = await zustand.losfilmen(formatId: formatId)
                }
                return
            }
            guard let blatt = wartend else { return }
            wartend = nil
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(Mass.blattWechselPause))
                zustand.zeigeAnlegen(blatt)
            }
        }
    }

    /// Die ganze Fläche. `fest`: Der Tag nimmt die freie Höhe und zeigt so viele Zeilen, wie passen; sonst (rollend) alle.
    private func flaeche(fest: Bool) -> some View {
        VStack(alignment: .leading, spacing: Abstand.box) {
            woche
            kalender
            tag(fest: fest)
            knoepfe
        }
        .padding(.horizontal, Abstand.seite)
        .padding(.top, Abstand.box)
        .padding(.bottom, Abstand.box)
        .frame(maxHeight: fest ? .infinity : nil, alignment: .top)
    }

    // MARK: - Woche mit den Ringen

    /// Der Kopf der Woche: ‹ KW 51 › (klein die Spanne) und „Heute“, wenn man woanders ist. Er blättert immer wochenweise, auch
    /// wenn der Kalender den Monat zeigt: Die Ringe gehören zu genau dieser Woche.
    private var wochenKopf: some View {
        let grenzen = RhythmusAnsicht.zeitraum(ansicht: .woche, bezug: zustand.drehBezug)
        let heuteDrin = zustand.heute >= grenzen.von && zustand.heute <= grenzen.bis
        let kopf = RhythmusAnsicht.kopfZeilen(ansicht: .woche, bezug: zustand.drehBezug)
        return ZeitraumKopf(
            titel: kopf.gross, untertitel: kopf.klein, istHeute: heuteDrin,
            kennungen: Bedienkennung.drehTab,
            zurueck: { blaettere(-1) }, weiter: { blaettere(1) },
            heute: { Bewegung.mit(.wechsel) { zustand.waehle(drehTag: nil) } })
    }

    /// Die Ringe der Woche; ohne Format steht in derselben Karte der Eingang „Neues Format“.
    @ViewBuilder
    private var woche: some View {
        let kacheln = zustand.formatAktivitaeten
        if kacheln.isEmpty {
            Karte {
                wochenKopf
                    .padding(Abstand.normal)
                Eingang("Neues Format", kennung: Bedienkennung.neuesFormat) {
                    zustand.zeigeAnlegen(.format)
                }
                .padding(Abstand.rand)
            }
        } else {
            FormatUebersicht(aktivitaeten: kacheln) {
                wochenKopf
            } oeffne: { aktiv in
                oeffne(.format(aktiv.formatId))
            }
        }
    }

    /// Eine Woche vor oder zurück (auch in der Monats-Ansicht: die Woche wählt man oben).
    private func blaettere(_ richtung: Int) {
        let neu = RhythmusAnsicht.geblaettert(zustand.drehBezug, ansicht: .woche, richtung: richtung)
        Bewegung.mit(.wechsel) { zustand.waehle(drehTag: neu) }
    }

    // MARK: - Kalender

    private var ansichtBinding: Binding<KalenderAnsicht> {
        Binding(
            get: { zustand.drehAnsicht == .monat ? .monat : .woche },
            set: { neu in Bewegung.mit(.wechsel) { zustand.waehle(drehAnsicht: neu) } })
    }

    /// Oben rechts im Kalender: das ⓘ links neben dem Schalter Woche · Monat.
    private var kalenderRechts: some View {
        HStack(spacing: Abstand.klein) {
            InfoKnopf(offen: $infoOffen, kennung: Bedienkennung.info("dreh"), raum: raum)
            Schalter(
                plaetze: [
                    SchalterPlatz(
                        RhythmusAnsicht.titel(.woche), wert: KalenderAnsicht.woche,
                        kennung: Bedienkennung.drehTab("ansicht_woche")),
                    SchalterPlatz(
                        RhythmusAnsicht.titel(.monat), wert: KalenderAnsicht.monat,
                        kennung: Bedienkennung.drehTab("ansicht_monat")),
                ],
                gewaehlt: ansichtBinding
            )
            .frame(width: Mass.zeitraumWahlBreite)
        }
    }

    /// Der Kalender. Wechselt der gezeigte Zeitraum (andere Woche, anderer Monat), blendet der Inhalt über, ohne zu schieben:
    /// Alter und neuer Inhalt liegen dabei übereinander (ZStack), die Karte springt nicht. D12: Der geöffnete Tag steht in der
    /// eigenen Karte darunter.
    private var kalender: some View {
        let ansicht = ansichtBinding.wrappedValue
        let zeitraum = RhythmusAnsicht.zeitraum(ansicht: ansicht, bezug: zustand.drehBezug)
        return Karte("Kalender", rechts: AnyView(kalenderRechts)) {
            ZStack(alignment: .top) {
                kalenderInhalt(ansicht)
                    .id(zeitraum.von)
                    .transition(.opacity)
            }
            .padding(.horizontal, Abstand.normal)
            .padding(.top, Abstand.klein)
            .padding(.bottom, Abstand.mittel)
        }
    }

    @ViewBuilder
    private func kalenderInhalt(_ ansicht: KalenderAnsicht) -> some View {
        if ansicht == .monat {
            MonatsKalender(
                monat: zustand.drehMonat, gewaehlt: zustand.drehBezug, tagHoehe: Mass.drehMonatsTag,
                waehle: { tag in Bewegung.mit(.wechsel) { zustand.waehle(drehTag: tag) } })
        } else {
            WochenStreifen(
                woche: zustand.drehWoche, gewaehlt: zustand.drehBezug, hoehe: Mass.drehWochenTag,
                waehle: { tag in Bewegung.mit(.wechsel) { zustand.waehle(drehTag: tag) } })
        }
    }

    // MARK: - Der geöffnete Tag

    /// Der geöffnete Tag als eigene Karte (D12): oben klein „Heute, 19. Dezember“, darunter seine Videos. Fest: so viele Zeilen,
    /// wie in die freie Höhe passen, die letzte wird zu „+ 2 weitere“. Leer: heute und später ist die Fläche der Eingang, früher
    /// steht ein Wort. Kein ＋ (D12): Neue Videos legt „Neues Video“ an.
    private func tag(fest: Bool) -> some View {
        Karte(DrehUebersicht.tagesTitel(zustand.drehBezug, heute: zustand.heute)) {
            tagInhalt(fest: fest)
                .id(zustand.drehBezug)
                .transition(.opacity)
        }
        .frame(maxHeight: fest ? .infinity : nil, alignment: .top)
    }

    /// Auftrag SL: Unter den Videos des Tags stehen immer die offenen Videos ohne Termin (das zuletzt benutzte zuerst), damit man
    /// sieht, woran man weiterarbeiten kann. Leer (nur Eingang bzw. „Nichts“) ist die Karte nur, wenn es beides nicht gibt.
    @ViewBuilder
    private func tagInhalt(fest: Bool) -> some View {
        let liste = zustand.drehTagesEintraege
        let ohne = zustand.drehOhneTermin
        let spaeter = zustand.drehBezug >= zustand.heute
        VStack(alignment: .leading, spacing: 0) {
            if liste.isEmpty && ohne.isEmpty {
                leererTag(spaeter: spaeter)
                    .padding(.horizontal, Abstand.rand)
                    .padding(.bottom, Abstand.rand)
                    .frame(maxHeight: fest ? .infinity : nil, alignment: .top)
            } else if fest {
                Color.clear
                    .frame(minHeight: CGFloat(DrehFlaeche.zeilenHoehe), maxHeight: .infinity)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { frei = $0 })
                    .overlay(alignment: .top) {
                        let teilung = DrehFlaeche.teilung(
                            frei: Double(frei), tag: liste.count, ohneTermin: ohne.count,
                            vorne: liste.isEmpty ? Double(vorneHoehe(spaeter: spaeter)) : 0, kopf: Double(Mass.drehOhneKopf))
                        zeilen(
                            tag: Array(liste.prefix(teilung.tag)), tagLeer: liste.isEmpty,
                            ohne: Array(ohne.prefix(teilung.ohneTermin)), spaeter: spaeter, weitere: teilung.weitere,
                            weitereImKopf: teilung.weitereImKopf)
                    }
                    .padding(.bottom, Abstand.mittel)
            } else {
                zeilen(tag: liste, tagLeer: liste.isEmpty, ohne: ohne, spaeter: spaeter, weitere: 0)
                    .padding(.bottom, Abstand.mittel)
            }
        }
    }

    /// Der leere Tag ohne Videos ohne Termin: heute und später der Eingang „Video für diesen Tag“, früher ein Wort.
    @ViewBuilder
    private func leererTag(spaeter: Bool) -> some View {
        if spaeter {
            Eingang("Video für diesen Tag", kennung: Bedienkennung.drehTab("tag_neu")) {
                neuerTermin = zustand.drehBezug
                neuesOffen = true
            }
        } else {
            Nebentext(KalenderText.nichts)
        }
    }

    /// Höhe der Zeile vor den Videos ohne Termin, wenn der Tag leer ist (Eingang bzw. „Nichts“, siehe `zeilen`).
    private func vorneHoehe(spaeter: Bool) -> CGFloat {
        spaeter ? Mass.eingangHoehe + Abstand.mittel : Mass.drehOhneKopf
    }

    /// Die Zeilen: die des Tags (leer: Eingang bzw. „Nichts“ in fester Höhe), dann Kopf „Ohne Termin“ mit seinen Zeilen, zuletzt
    /// „+ 2 weitere“ (öffnet alle). Wie viele Zeilen je Teil, rechnet der Kern (`DrehFlaeche.teilung`); Auftrag WG: steht der Kopf
    /// „Ohne Termin“, steht „+ 2 weitere“ rechts in ihm statt in einer eigenen Zeile.
    private func zeilen(
        tag: [DrehEintrag], tagLeer: Bool, ohne: [DrehEintrag], spaeter: Bool, weitere: Int, weitereImKopf: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if tagLeer {
                leererTag(spaeter: spaeter)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: spaeter ? Mass.eingangHoehe : Mass.drehOhneKopf, alignment: .leading)
                    .padding(.horizontal, Abstand.rand)
                    .padding(.bottom, spaeter ? Abstand.mittel : 0)
            }
            ForEach(tag, id: \.video.id) { eintrag in
                DrehVideoZeile(eintrag: eintrag, knapp: true) { oeffne(.video(eintrag.video.id)) }
            }
            if !ohne.isEmpty {
                ohneTerminKopf(weitere: weitereImKopf ? weitere : 0)
                ForEach(ohne, id: \.video.id) { eintrag in
                    DrehVideoZeile(eintrag: eintrag, knapp: true) { oeffne(.video(eintrag.video.id)) }
                }
            }
            if !weitereImKopf, let text = DrehFlaeche.weitereText(weitere) {
                Taste(haptik: .leicht, stil: .zeile, aktion: { tagOffen = true }) {
                    HStack(spacing: Abstand.normal) {
                        Text(text)
                            .font(Schrift.chip.font)
                            .foregroundStyle(Farbe.akzent.wert)
                            .lineLimit(1)
                        Spacer(minLength: Abstand.mittel)
                        ZeilenPfeil()
                    }
                    .padding(.horizontal, Abstand.rand)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: CGFloat(DrehFlaeche.zeilenHoehe))
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier(Bedienkennung.drehTab("tag_weitere"))
            }
        }
    }

    /// Der Kopf über den Videos ohne Termin (Wort aus dem Kern); rechts „+ 2 weitere“, wenn nicht alle Videos Platz haben
    /// (Auftrag WG, öffnet alle wie die Zeile).
    private func ohneTerminKopf(weitere: Int) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: Abstand.normal) {
            Beschriftung(DrehFlaeche.ohneTerminKopf)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(Bedienkennung.drehTab("ohne_termin"))
            Spacer(minLength: Abstand.mittel)
            if let text = DrehFlaeche.weitereText(weitere) {
                Taste(haptik: .leicht, aktion: { tagOffen = true }) {
                    HStack(spacing: Abstand.klein) {
                        Text(text)
                            .font(Schrift.chip.font)
                            .foregroundStyle(Farbe.akzent.wert)
                            .lineLimit(1)
                        ZeilenPfeil()
                    }
                    .frame(minHeight: Mass.drehOhneKopf, alignment: .bottom)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier(Bedienkennung.drehTab("tag_weitere"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .bottomLeading)
        .frame(height: Mass.drehOhneKopf, alignment: .bottomLeading)
        .padding(.horizontal, Abstand.rand)
    }

    // MARK: - Unten fest

    /// D12 (Rückmeldung 20.12.): „Neues Video“ (Hauptknopf, nimmt den Platz), rechts die Geräte als runder Symbol-Knopf so hoch
    /// wie der Knopf. Die Probe links ist mit Auftrag FP2 weg (die Hör-Probe ist ein Prüfwerkzeug, kein Teil der App).
    private var knoepfe: some View {
        HStack(spacing: Abstand.mittel) {
            Knopf("Neues Video", symbol: "plus", kompakt: true) {
                neuerTermin = nil
                neuesOffen = true
            }
            .accessibilityIdentifier(Bedienkennung.drehTab("neu"))
            SymbolKnopf(
                symbol: "iphone.gen3.radiowaves.left.and.right", vorlesen: "Geräte", kennung: Bedienkennung.drehTab("geraete")
            ) {
                oeffne(.geraete)
            }
        }
        .dynamicTypeSize(...Werte.groessteSchriftLeiste)
    }
}

extension Mass {
    /// Breite des Schalters „Woche · Monat“ oben rechts in der Karte Kalender.
    static let zeitraumWahlBreite: CGFloat = 156
    /// Höhe einer Spalte des Wochenstreifens im Tab Dreh (D10, feste Fläche; Wochentag, Zahl, 2 × 2 Zeichen).
    static let drehWochenTag: CGFloat = 96
    /// Höhe eines Tags im Monat im Tab Dreh (D10, feste Fläche).
    static let drehMonatsTag: CGFloat = 56
    /// Auftrag SL: Höhe des Kopfs „Ohne Termin“ (und der Zeile „Nichts“ an einem leeren vergangenen Tag davor).
    static let drehOhneKopf: CGFloat = 32
    /// Pause zwischen dem Schließen eines Blatts und dem Öffnen des nächsten (Sekunden; zwei Blätter zugleich gehen nicht).
    static let blattWechselPause: Double = 0.45
}
