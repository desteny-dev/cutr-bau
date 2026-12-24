import SwiftUI
import DrehKern

// Die Aufnahme-Seite „wie DaVinci mitten im Dreh“ (Auftrag D6, Punkt 8; D8, Punkt 7): drei Bereiche, die immer zu sehen sind – oben
// die Kameras, in der Mitte die Timeline, unten der Text. Einer ist groß (Antippen oder Hochwischen macht einen Bereich groß, die
// anderen werden klein, bleiben aber lesbar). D10: Zwischen den Bereichen liegt nur je ein Griff; ihn ziehen verschiebt die Grenze.
// Darunter die Pille mit der Wahl, was gedreht wird (ein Tipp springt in den Bereich unter der großen Timeline), und die großen
// Glas-Knöpfe. Menü „Optionen“ und Pop-up zum Take liegen als Glas-Karten über der Seite.
// Die Seite rechnet nichts: Höhen (`AufnahmeZonen.start`, `.gezogen`), Kopf (`AufnahmeKopf`), Menü (`AufnahmeMenueTeil.teile`),
// Stellen (`AufnahmeStellenBau`), Takes und Zeiten (`AufnahmeTimelineBau`),
// Auswahl (`AufnahmeAuswahl`), Wiedergabe (`AufnahmeWiedergabe`), Stufen des Texts (`AufnahmeTextStil`), Durchlauf
// (`AufnahmeDurchlauf`), Kamera-Wahl (`AufnahmeKameraAnzeige`) und alle Texte kommen aus dem Kern.
// Ohne Plan (die Probe) gibt es keine Timeline: Kameras und Text teilen sich die Höhe.

struct AufnahmeSeite: View {
    let daten: AufnahmeSeiteDaten

    @State private var gross: AufnahmeBereich
    /// Die Stelle im Video mit „mehr Zeit“ (wie die Timeline sie zeigt).
    @State private var zeigerMs: Int
    @State private var auswahl: AufnahmeAuswahl
    @State private var kameraWahl: [KameraBuchstabe]
    @State private var zoom: Int
    @State private var takes: [Kennung: [AufnahmeTakeEingabe]]
    @State private var gewaehlteTakes: [Kennung: Int]
    @State private var zugaben: [Kennung: Int]
    @State private var kameraMenueOffen: Bool
    @State private var takesOffen: Bool
    @State private var bildHilfen: Set<AufnahmeBildHilfe>
    /// Auftrag KE: das Kamera-Blatt und seine Gruppe.
    @State private var kameraBlattOffen: Bool
    @State private var kameraGruppe: KameraGruppe
    @State private var zurueckgescrollt: Bool
    /// E06: woher die Wiedergabe den Film eines Takes holt (die Dreh-Seite setzt es; ohne bleibt die ruhige Fläche).
    @Environment(\.wiedergabeQuelle) private var wiedergabeQuelle
    /// Ein Tipp auf die Pille: Die große Timeline springt zum Bereich mit den Takes und der Wahl.
    @State private var zumDetail = false
    /// Die Höhen nach dem Ziehen eines Griffs; nil = die Start-Höhen des großen Bereichs (`AufnahmeZonen.start`).
    @State private var gezogeneZonen: AufnahmeZonen?
    /// Die Höhen beim Beginn des Ziehens (das Ziehen rechnet vom Beginn aus).
    @State private var zugBeginn: AufnahmeZonen?
    /// Nur für die Bilder: so weit sind die Griffe am Anfang gezogen (bis ein Bereich groß gemacht wird).
    @State private var startZug: [AufnahmeGriff: Double]
    @Environment(\.ohneBewegung) private var ohneBewegung

    init(daten: AufnahmeSeiteDaten) {
        self.daten = daten
        let start = daten.start
        let verfuegbar = daten.ansicht.kameras.map(\.buchstabe)
        var wahl = verfuegbar
        if let gewaehlt = daten.ansicht.gewaehlteKamera {
            wahl = [gewaehlt.buchstabe]
        }
        if let gesetzt = start.kameras {
            wahl = gesetzt
        }
        self._gross = State(initialValue: start.gross)
        self._zeigerMs = State(initialValue: start.zeigerMs)
        self._auswahl = State(initialValue: start.auswahl)
        self._kameraWahl = State(initialValue: wahl)
        self._zoom = State(initialValue: start.zoom)
        self._takes = State(initialValue: daten.plan?.takes ?? [:])
        self._gewaehlteTakes = State(initialValue: daten.plan?.gewaehlteTakes ?? [:])
        self._zugaben = State(initialValue: start.zugaben)
        self._kameraMenueOffen = State(initialValue: start.kameraMenueOffen)
        self._takesOffen = State(initialValue: start.takesOffen)
        self._bildHilfen = State(initialValue: start.bildHilfen)
        self._kameraBlattOffen = State(initialValue: start.kameraBlattOffen && daten.kameraBlatt != nil)
        self._kameraGruppe = State(initialValue: start.kameraGruppe)
        self._zurueckgescrollt = State(initialValue: start.zurueckgescrollt)
        self._startZug = State(initialValue: start.gezogen)
    }

    // MARK: Werte aus dem Kern

    private var mitTimeline: Bool { daten.plan != nil }

    private var zeigtText: Bool { mitTimeline || daten.hatTextInhalt }

    /// Die drei Ebenen Kapitel · Szene · Abschnitt mit „mehr Zeit“ (Stand, Name, Zeiger).
    private var stellen: AufnahmeStellenTimeline? {
        guard let plan = daten.plan else { return nil }
        return AufnahmeStellenBau.bauen(
            plan: plan.plan, tempo: plan.tempo, zeigerMs: zeigerMs, takes: takes, gewaehlteTakes: gewaehlteTakes,
            zugaben: zugaben, auswahl: auswahl, takeNummer: daten.takeNummer ?? geltenderTake?.nummer)
    }

    /// Takes, Szene und Text am Zeiger (Zeiten im Plan ohne „mehr Zeit“).
    private var timeline: AufnahmeTimeline? {
        guard let plan = daten.plan else { return nil }
        let ohneZugabe = AufnahmeZugabe.zurueck(
            ms: zeigerMs, gliederung: PlanGliederung.bauen(plan: plan.plan, tempo: plan.tempo), zugaben: zugaben)
        return AufnahmeTimelineBau.bauen(
            plan: plan.plan, tempo: plan.tempo, zeigerMs: ohneZugabe, takes: takes, gewaehlteTakes: gewaehlteTakes,
            auswahl: auswahl, takeNummer: daten.takeNummer, textModus: daten.textModus)
    }

    private var durchlauf: AufnahmeDurchlauf? {
        guard let plan = daten.plan else { return nil }
        return AufnahmeDurchlauf.bauen(plan: plan.plan, takes: takes, gewaehlt: gewaehlteTakes)
    }

    private var verfuegbar: [KameraBuchstabe] { daten.ansicht.kameras.map(\.buchstabe) }

    private var sichtbareKameras: [KameraBuchstabe] {
        AufnahmeKameraAnzeige.sichtbar(kameraWahl, verfuegbar: verfuegbar)
    }

    /// Die Kamera, deren Live-Bild gezeigt wird.
    private var bildKamera: KameraBuchstabe? {
        let sichtbar = sichtbareKameras
        if let gewaehlt = daten.ansicht.gewaehlteKamera?.buchstabe, sichtbar.contains(gewaehlt) { return gewaehlt }
        return sichtbar.first
    }

    /// Der Take, der an der Stelle des Zeigers gilt.
    private var geltenderTake: AufnahmeTakeEingabe? {
        guard let id = timeline?.szene?.teilId else { return nil }
        return AufnahmeTakes.gewaehlt(takes[id] ?? [], wunsch: gewaehlteTakes[id])
    }

    /// Wiedergabe statt Live: Der Zeiger wurde zurückgescrollt, und die Stelle hat einen Take (Regel im Kern).
    private var wiedergabe: AufnahmeWiedergabe? {
        guard let szene = stellen?.aktiveSzene else { return nil }
        return AufnahmeWiedergabe.pruefen(
            zurueckgescrollt: zurueckgescrollt, aufnahmeLaeuft: daten.ansicht.zustand == .waehrend, take: geltenderTake,
            szeneVonMs: szene.knoten.vonMs, zeigerMs: zeigerMs)
    }

    /// Der Durchlauf wird angesehen: nach dem Take, mit Plan.
    private var imDurchlauf: Bool { mitTimeline && daten.ansicht.zustand == .nach }

    private var ueberlagerungOffen: Bool { kameraMenueOffen || takesOffen }

    /// Der Kopf der Timeline: drei Bereich-Pillen und der Take (Kern).
    private func kopf(_ stellen: AufnahmeStellenTimeline) -> AufnahmeKopf {
        AufnahmeKopf.bauen(stellen, takeNummer: daten.takeNummer ?? geltenderTake?.nummer, fassung: daten.start.ebenenFassung)
    }

    /// Die Teile des Menüs „Optionen“ (Kern). Die Sprech-Art fehlt, bis die Timeline der Aufnahme sie umsetzt (Bericht D10).
    private var menueTeile: [AufnahmeMenueTeil] {
        if let eigene = daten.menueTeile { return eigene }
        return AufnahmeMenueTeil.teile(
            hatWarnung: daten.ansicht.hatWarnung, kameraAnzahl: daten.ansicht.kameras.count, mitText: false)
    }

    // MARK: Aufbau

    var body: some View {
        ZStack {
            inhalt
                .hinterUeberlagerung(ueberlagerungOffen)
            if kameraMenueOffen {
                AufnahmeOptionenMenue(
                    ansicht: daten.ansicht, teile: menueTeile, sichtbar: sichtbareKameras, bildBei: bildKamera,
                    bild: daten.bild, bildHilfen: bildHilfen,
                    kameraTipp: kameraUmschalten,
                    hilfeTipp: { bildHilfen = AufnahmeBildHilfe.umschalten(bildHilfen, $0) },
                    beenden: daten.beenden,
                    schliessen: { Bewegung.mit(.ueberlagerung) { kameraMenueOffen = false } },
                    zusatz: daten.menueInhalt)
            }
            if takesOffen, let szene = timeline?.szene {
                AufnahmeTakesPopup(
                    szene: szene, take: geltenderTake, zugabeMs: zugaben[szene.teilId] ?? 0,
                    kante: { seite, schritte in kanteVerschieben(szene: szene, seite: seite, schritte: schritte) },
                    mehrZeit: { ms in zugaben = AufnahmeZugabe.mehrZeit(zugaben, szene: szene.teilId, ms: ms) },
                    fixieren: { fixieren(szene: szene) },
                    schliessen: { Bewegung.mit(.ueberlagerung) { takesOffen = false } })
            }
            if kameraBlattOffen, let blatt = daten.kameraBlatt {
                // Auftrag KE: Das Blatt liegt unten über Timeline und Text, ohne die Seite abzudunkeln (Ausnahme von Regel 8),
                // weil der Auftrag verlangt: „die Kamera bleibt darüber sichtbar, jede Änderung ist sofort im Bild“.
                KameraBlatt(
                    daten: blatt, gruppe: $kameraGruppe, bildHilfen: $bildHilfen,
                    schliessen: { Bewegung.mit(.ueberlagerung) { kameraBlattOffen = false } })
                    .padding(.horizontal, Abstand.rand)
                    .padding(.bottom, Abstand.mittel)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .transition(Bewegung.vonUnten)
            }
        }
        .background(Farbe.hintergrund.wert)
        .preferredColorScheme(Werte.drehModus)
        // Auftrag KE: Menü „Optionen“ und Kamera-Blatt sind nie zugleich offen.
        .onChange(of: kameraMenueOffen) { _, offen in
            if offen { kameraBlattOffen = false }
        }
        .onChange(of: kameraBlattOffen) { _, offen in
            if offen { kameraMenueOffen = false }
        }
        // E04: Takes und Zeiger kommen während des Drehs neu aus der Steuerung.
        .onChange(of: daten.plan?.takes) { _, neu in
            takes = neu ?? [:]
        }
        .onChange(of: daten.liveZeigerMs) { _, neu in
            if let neu, daten.ansicht.zustand == .waehrend {
                zeigerMs = neu
                zurueckgescrollt = false
            }
        }
    }

    private var inhalt: some View {
        VStack(spacing: Abstand.mittel) {
            let kopfzeile = AufnahmeKopfzeile(ansicht: daten.ansicht, merken: daten.merken)
            if !kopfzeile.istLeer {
                kopfzeile
            }
            bereiche
            unten
        }
        .padding(.horizontal, Abstand.rand)
        .padding(.top, Abstand.mittel)
        .padding(.bottom, Abstand.mittel)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Die drei Bereiche untereinander, dazwischen je ein Griff; ihre Höhen kommen aus dem Kern (`AufnahmeZonen`).
    private var bereiche: some View {
        GeometryReader { geo in
            let griffe = CGFloat(zahlBereiche - 1) * Mass.aufnahmeGriffLuecke
            let gesamt = Double(max(0, geo.size.height - griffe))
            let jetzt = zonen(gesamt: gesamt)
            VStack(spacing: 0) {
                bereich(.kameras, hoehe: zeigtText ? CGFloat(jetzt.video) : geo.size.height) {
                    kamerasInhalt(gross: effektivGross == .kameras)
                }
                if mitTimeline {
                    griff(.videoTimeline, zonen: jetzt)
                    bereich(.timeline, hoehe: CGFloat(jetzt.timeline)) {
                        timelineInhalt(gross: effektivGross == .timeline)
                    }
                }
                if zeigtText {
                    // Ohne Timeline gibt es nur den Griff zwischen Video und Text (im Kern ist das jeder Griff).
                    griff(mitTimeline ? .timelineText : .videoTimeline, zonen: jetzt)
                    bereich(.text, hoehe: CGFloat(jetzt.text)) {
                        textInhalt(gross: effektivGross == .text)
                    }
                }
            }
        }
    }

    /// Die Höhen jetzt: gezogen, sonst die Start-Höhen des großen Bereichs (im Bild-Katalog schon gezogen).
    private func zonen(gesamt: Double) -> AufnahmeZonen {
        if let gezogeneZonen, abs(gezogeneZonen.gesamt - gesamt) < 1 {
            return gezogeneZonen
        }
        var ergebnis = AufnahmeZonen.start(gesamt: gesamt, mitTimeline: mitTimeline, gross: effektivGross)
        for art in AufnahmeGriff.allCases {
            if let um = startZug[art] {
                ergebnis = ergebnis.gezogen(art, um: um, mitTimeline: mitTimeline)
            }
        }
        return ergebnis
    }

    /// Ein Griff zwischen zwei Bereichen: ein kleiner Strich in der Lücke, die Tippfläche 44 pt hoch. Ziehen verschiebt die
    /// Grenze; mit VoiceOver wischt man sie hoch und runter (Anpassen).
    private func griff(_ art: AufnahmeGriff, zonen: AufnahmeZonen) -> some View {
        Capsule()
            .fill(Farbe.nebentext.wert)
            .frame(width: Mass.aufnahmeGriffStrich.width, height: Mass.aufnahmeGriffStrich.height)
            .frame(maxWidth: .infinity)
            .frame(height: Mass.tippMin)
            .contentShape(Rectangle())
            // Im Aufbau nur so hoch wie die Lücke; die Tippfläche reicht darüber hinaus in die Bereiche.
            .padding(.vertical, -(Mass.tippMin - Mass.aufnahmeGriffLuecke) / 2)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { wert in
                        let beginn = zugBeginn ?? zonen
                        if zugBeginn == nil { zugBeginn = zonen }
                        gezogeneZonen = beginn.gezogen(art, um: Double(wert.translation.height), mitTimeline: mitTimeline)
                    }
                    .onEnded { _ in zugBeginn = nil }
            )
            .accessibilityElement()
            .accessibilityLabel(griffName(art))
            .accessibilityHint("Hoch- oder runterwischen verschiebt die Grenze")
            .accessibilityAdjustableAction { richtung in
                let schritt = Double(Mass.aufnahmeGriffSchritt)
                switch richtung {
                case .increment:
                    gezogeneZonen = zonen.gezogen(art, um: schritt, mitTimeline: mitTimeline)
                case .decrement:
                    gezogeneZonen = zonen.gezogen(art, um: -schritt, mitTimeline: mitTimeline)
                @unknown default:
                    break
                }
            }
            .accessibilityIdentifier(Bedienkennung.aufnahmeGriff(art.rawValue))
            // Über den Bereichen, damit die Tippfläche, die in sie hineinreicht, beim Griff ankommt.
            .zIndex(1)
    }

    /// Was VoiceOver beim Griff sagt.
    private func griffName(_ art: AufnahmeGriff) -> String {
        if !mitTimeline { return "Grenze zwischen Video und Text" }
        switch art {
        case .videoTimeline: return "Grenze zwischen Video und Timeline"
        case .timelineText: return "Grenze zwischen Timeline und Text"
        }
    }

    /// Ohne Timeline gibt es nur Kameras und Text; dann ist „Timeline groß“ nicht möglich.
    private var effektivGross: AufnahmeBereich {
        (!mitTimeline && gross == .timeline) ? .kameras : gross
    }

    private var zahlBereiche: Int {
        1 + (mitTimeline ? 1 : 0) + (zeigtText ? 1 : 0)
    }

    private func bereich<Inhalt: View>(
        _ art: AufnahmeBereich, hoehe: CGFloat, @ViewBuilder inhalt: () -> Inhalt
    ) -> some View {
        let istGross = effektivGross == art
        return inhalt()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .frame(height: max(0, hoehe), alignment: .top)
            .clipShape(Rundung.rund(Radius.karte))
            .contentShape(Rectangle())
            .onTapGesture {
                if !istGross { macheGross(art) }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 24).onEnded { wert in
                    if !istGross && wert.translation.height < 0 { macheGross(art) }
                },
                including: istGross ? .none : .all
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(Bedienkennung.aufnahme("bereich_" + art.rawValue))
    }

    private func macheGross(_ art: AufnahmeBereich) {
        guard gross != art else { return }
        // Groß machen gilt vor dem Ziehen: Die Höhen beginnen wieder bei den Start-Höhen des großen Bereichs.
        let wechsel = {
            gross = art
            gezogeneZonen = nil
            startZug = [:]
        }
        if ohneBewegung {
            wechsel()
        } else {
            Bewegung.mit(.aufklappen, wechsel)
        }
    }

    // MARK: Kameras

    private func kamerasInhalt(gross: Bool) -> some View {
        let sichtbar = sichtbareKameras
        let bildBei = bildKamera
        return Group {
            if gross {
                grosseKameras(sichtbar, bildBei: bildBei)
            } else {
                kleineKameras(sichtbar, bildBei: bildBei)
            }
        }
        .overlay(alignment: .topLeading) {
            if let wiedergabe {
                wiedergabeHinweis(wiedergabe)
                    .padding(Abstand.mittel)
            }
        }
        .overlay(alignment: .topTrailing) {
            // Oben rechts in der Ecke der Kamera-Box: Live bzw. die Marke der Bildhilfen, dann der Knopf „Optionen“ (D9, D10).
            HStack(spacing: Abstand.mittel) {
                if wiedergabe != nil {
                    liveKnopf
                } else {
                    AufnahmeBildHilfenMarke(hilfen: bildHilfen)
                }
                if let blatt = daten.kameraBlatt {
                    KameraBlattKnopf(stand: blatt.stand, offen: $kameraBlattOffen)
                }
                AufnahmeOptionenKnopf(hatWarnung: daten.ansicht.hatWarnung, offen: $kameraMenueOffen)
            }
            // Etwas mehr Abstand als sonst: Das „!“ auf der Ecke des Knopfs bleibt innerhalb der runden Ecke der Box.
            .padding(Abstand.normal)
        }
    }

    /// Klein: ein Streifen je Kamera, nebeneinander.
    private func kleineKameras(_ kameras: [KameraBuchstabe], bildBei: KameraBuchstabe?) -> some View {
        HStack(spacing: Abstand.klein) {
            ForEach(kameras, id: \.self) { buchstabe in
                kameraBild(buchstabe, bildBei: bildBei)
            }
        }
    }

    /// Groß: eine Kamera füllt alles, zwei stehen nebeneinander, drei als 2 + 1 (Zeilen vom Kern).
    private func grosseKameras(_ kameras: [KameraBuchstabe], bildBei: KameraBuchstabe?) -> some View {
        VStack(spacing: Abstand.klein) {
            ForEach(Array(AufnahmeKameraAnzeige.zeilen(kameras).enumerated()), id: \.offset) { _, zeile in
                HStack(spacing: Abstand.klein) {
                    ForEach(zeile, id: \.self) { buchstabe in
                        kameraBild(buchstabe, bildBei: bildBei)
                    }
                }
            }
        }
    }

    /// Das Bild einer Kamera: das Live-Bild bei der gewählten (bei der Wiedergabe die ruhige Fläche mit dem Abspiel-Zeichen), bei den
    /// anderen die ruhige Fläche; mit Buchstabe und, wenn sie warnt, „!“. Das Gitter liegt über dem Live-Bild.
    private func kameraBild(_ buchstabe: KameraBuchstabe, bildBei: KameraBuchstabe?) -> some View {
        let warnt = daten.ansicht.kameras.first { $0.buchstabe == buchstabe }?.hatWarnung ?? false
        let live = buchstabe == bildBei && wiedergabe == nil
        return ZStack(alignment: .bottomLeading) {
            if live {
                daten.bild
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                AufnahmeBildUeberlagerung(hilfen: bildHilfen, quelle: daten.bildHilfen)
            } else if buchstabe == bildBei, let wiedergabe, let teilId = timeline?.szene?.teilId, let quelleFuer = wiedergabeQuelle {
                // Auftrag E06: der Take läuft hier wirklich (Spieler-Modul); „Live“ steht schon oben rechts.
                TakeWiedergabeAnsicht(teilId: teilId, takeNummer: wiedergabe.takeNummer, startMs: wiedergabe.positionMs, quelleFuer: quelleFuer)
            } else {
                AufnahmeBildPlatzhalter()
                if buchstabe == bildBei {
                    Image(systemName: "play.fill")
                        .font(Schrift.plus.font)
                        .foregroundStyle(Farbe.text.wert)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityHidden(true)
                }
            }
            Text(buchstabe.rawValue)
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(minWidth: Mass.aufnahmePunkt - Abstand.mittel)
                .padding(.horizontal, Abstand.mittel)
                .padding(.vertical, Abstand.klein)
                .glassEffect(.regular, in: .capsule)
                .overlay(alignment: .topTrailing) {
                    // Das „!“ sitzt auf der Ecke der Buchstaben-Pille, nicht in ihr (D9).
                    if warnt {
                        AufnahmeEckWarnung()
                    }
                }
                .padding(Abstand.mittel)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(Rundung.rund(Radius.kachelBild))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.aufnahme("bild_" + buchstabe.rawValue))
    }

    /// Oben links im Kamera-Bereich bei der Wiedergabe: „Wiedergabe Take 1 · 0:07“, bei einem fixierten Take mit Schloss. Kein roter Punkt.
    private func wiedergabeHinweis(_ wiedergabe: AufnahmeWiedergabe) -> some View {
        HStack(spacing: Abstand.klein) {
            Image(systemName: "play.fill")
                .font(Schrift.nebentext.font)
                .accessibilityHidden(true)
            Text(wiedergabe.hinweis + " · " + wiedergabe.positionText)
                .font(Schrift.beschriftung.font.monospacedDigit())
                .lineLimit(1)
            if geltenderTake?.fixiert == true {
                Image(systemName: "lock.fill")
                    .font(Schrift.nebentext.font)
                    .accessibilityLabel("fixiert")
            }
        }
        .foregroundStyle(Farbe.text.wert)
        .padding(.horizontal, Abstand.normal)
        .padding(.vertical, Abstand.mittel)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.aufnahme("wiedergabe"))
    }

    /// „Live“: zurück zum Bild der Kamera.
    private var liveKnopf: some View {
        Taste(haptik: .leicht, aktion: { zurueckgescrollt = false }) {
            Text(AufnahmeWiedergabe.liveWort)
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
                .padding(.horizontal, Abstand.rand)
                .frame(minHeight: Mass.tippMin)
                .contentShape(Capsule())
        }
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityLabel("Zurück zum Live-Bild")
        .accessibilityIdentifier(Bedienkennung.aufnahme("live"))
    }

    private func kameraUmschalten(_ buchstabe: KameraBuchstabe) {
        kameraWahl = AufnahmeKameraAnzeige.umschalten(
            gewaehlt: sichtbareKameras, buchstabe: buchstabe, verfuegbar: verfuegbar)
        daten.kameraWahl(buchstabe)
    }

    // MARK: Timeline

    @ViewBuilder
    private func timelineInhalt(gross: Bool) -> some View {
        if let dreh = daten.drehTimeline {
            // DA12: die freie Timeline des Drehs (Zoom, Scrollen, Mitlaufen, Takes an den Pillen).
            DrehTimelineAnsicht(
                daten: dreh, gross: gross, ruhigerZeigerMs: ruhigerDrehZeiger(dreh),
                kopf: stellen.map { AnyView(AufnahmeKopfPillen(kopf: kopf($0))) },
                pilleTipp: { drehPilleAntippen($0, dreh: dreh) })
        } else if let stellen {
            if gross {
                ScrollViewReader { leser in
                    ScrollView {
                        VStack(spacing: Abstand.mittel) {
                            AufnahmeStellenGross(
                                timeline: stellen, kopf: kopf(stellen), zoom: zoom,
                                stelleTipp: stelleAntippen,
                                zeigerZiehen: { promille in
                                    zeigerMs = AufnahmeStellenBau.ms(promille: promille, gesamtMs: stellen.gesamtMs)
                                    zurueckgescrollt = daten.ansicht.zustand != .waehrend
                                },
                                zoomWechsel: { zoom = AufnahmeZoom.naechste(zoom) })
                            detail(stellen)
                                .id("detail")
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onAppear { zumDetailSpringen(leser) }
                    .onChange(of: zumDetail) { _, _ in zumDetailSpringen(leser) }
                }
            } else {
                AufnahmeStellenKlein(timeline: stellen, kopf: kopf(stellen))
            }
        }
    }

    /// DA12: Wo der Zeiger der freien Timeline steht, solange nicht aufgenommen wird: am Anfang der Szene, an der der Dreh beginnt.
    private func ruhigerDrehZeiger(_ dreh: DrehTimelineDaten) -> Int? {
        guard let id = timeline?.szene?.teilId else { return nil }
        return dreh.stand.timeline.pille(id)?.vonMs
    }

    /// DA12: Ein Tipp auf eine Pille der freien Timeline. Während der Aufnahme geht es dort weiter (die Steuerung setzt den Zeiger);
    /// davor wählt er die Szene, mit der der Dreh beginnt (Regel im Kern: `AufnahmeAuswahl.angetippt`, `DrehSeite.szeneId`).
    private func drehPilleAntippen(_ pille: GrossePille, dreh: DrehTimelineDaten) {
        if daten.ansicht.zustand == .waehrend {
            dreh.pille(pille)
            return
        }
        guard let plan = daten.plan, let id = DrehSeite.szeneId(pille: pille, plan: plan.plan) else { return }
        auswahl = auswahl.angetippt(id)
        if let ms = AufnahmeTimelineBau.anfangMs(teil: id, plan: plan.plan, tempo: plan.tempo) {
            zeigerMs = ms
        }
        zurueckgescrollt = daten.ansicht.zustand != .waehrend
    }

    @ViewBuilder
    private func detail(_ stellen: AufnahmeStellenTimeline) -> some View {
        if let plan = daten.plan, let szene = timeline?.szene {
            AufnahmeDetail(
                szene: szene, kopf: stellen.kopf, stelle: stellen.aktiveSzene, auswahl: auswahl,
                auswahlText: auswahl.text(plan: plan.plan, tempo: plan.tempo),
                takeWaehlen: { gewaehlteTakes[szene.teilId] = $0 },
                bewerten: { bewerten($0, szene: szene) },
                wahl: { art in
                    auswahl = AufnahmeAuswahl.wechsel(zu: art, aktuellerTeil: szene.teilId, plan: plan.plan)
                },
                takeEinstellungen: { Bewegung.mit(.ueberlagerung) { takesOffen = true } })
        }
    }

    private func zumDetailSpringen(_ leser: ScrollViewProxy) {
        guard zumDetail else { return }
        zumDetail = false
        Task { @MainActor in
            if ohneBewegung {
                leser.scrollTo("detail", anchor: .top)
            } else {
                Bewegung.mit(.aufklappen) { leser.scrollTo("detail", anchor: .top) }
            }
        }
    }

    /// Ein Tipp auf eine Pille: Der Zeiger springt an ihren Anfang, die Auswahl folgt (Regel im Kern), und die Stelle wird angesehen
    /// (Wiedergabe, falls sie einen Take hat).
    private func stelleAntippen(_ stelle: AufnahmeStelle) {
        zeigerMs = stelle.knoten.vonMs
        if let id = stelle.szeneId {
            auswahl = auswahl.angetippt(id)
        }
        zurueckgescrollt = daten.ansicht.zustand != .waehrend
    }

    /// Bewertet den Take, der gilt; ein zweiter Tipp auf dieselbe Bewertung nimmt sie zurück.
    private func bewerten(_ bewertung: AufnahmeBewertung, szene: AufnahmeSzeneInfo) {
        guard let gilt = szene.takes.first(where: { $0.gewaehlt }) else { return }
        let neu: AufnahmeBewertung? = gilt.bewertung == bewertung ? nil : bewertung
        takes[szene.teilId] = AufnahmeTakes.bewerten(takes[szene.teilId] ?? [], nummer: gilt.nummer, als: neu)
    }

    private func kanteVerschieben(szene: AufnahmeSzeneInfo, seite: AufnahmeTakeKante, schritte: Int) {
        guard let gilt = geltenderTake else { return }
        takes[szene.teilId] = AufnahmeTakes.kanteVerschieben(
            takes[szene.teilId] ?? [], nummer: gilt.nummer, kante: seite, schritte: schritte)
    }

    private func fixieren(szene: AufnahmeSzeneInfo) {
        guard let gilt = geltenderTake else { return }
        takes[szene.teilId] = AufnahmeTakes.fixieren(takes[szene.teilId] ?? [], nummer: gilt.nummer)
    }

    // MARK: Text

    @ViewBuilder
    private func textInhalt(gross: Bool) -> some View {
        if let timeline {
            AufnahmeTextStufen(
                zeilen: timeline.textZeilen, aktuellerSatz: timeline.aktuellerSatz,
                bilanz: daten.ansicht.zustand == .nach ? daten.ansicht.bilanzText : "",
                gross: gross, jetztGroesse: daten.jetztGroesse)
        } else {
            // Ohne Plan (die Probe) gibt es keine Timeline: Der Kopf steht dann unter dem Video über dem Text.
            VStack(alignment: .leading, spacing: Abstand.mittel) {
                if !daten.ansicht.kopf.isEmpty {
                    AufnahmeTimelineKopf(text: daten.ansicht.kopf)
                }
                ScrollView {
                    AufnahmeTextInhalt(daten: daten)
                }
                .scrollBounceBehavior(.basedOnSize)
                .weicheKanten(.vertical)
            }
        }
    }

    // MARK: Unten: Wahl und Knöpfe

    private var unten: some View {
        VStack(spacing: Abstand.mittel) {
            // Mit Plan steht der Text-Bereich voll mit dem Text; ein Satz vor dem Start (E04: Fehler, Neustart) steht darum hier.
            if mitTimeline, daten.ansicht.zustand == .vor, let vorbereitung = daten.vorbereitung {
                vorbereitung
            }
            wahlZeile
            AufnahmeKnopfReihe(
                knoepfe: knoepfe, haupt: hauptKnopf, daten: daten, aktion: knopfAktion)
        }
        .padding(.vertical, Abstand.mittel)
    }

    private var knoepfe: [AufnahmeKnopf] {
        if imDurchlauf, let durchlauf { return durchlauf.knoepfe }
        return daten.ansicht.knoepfe
    }

    private var hauptKnopf: AufnahmeKnopf? {
        if imDurchlauf, let durchlauf { return durchlauf.hauptKnopf }
        return daten.ansicht.hauptKnopf
    }

    /// Die Pille über dem Aufnahme-Knopf: genau die Wahl, was gedreht wird („Ab hier · 3 Szenen“; vom Kern). Nach dem Durchlauf:
    /// wie viele Szenen nochmal drankommen. Ein Tipp macht die Timeline groß und springt zum Bereich mit der Wahl.
    @ViewBuilder
    private var wahlZeile: some View {
        if let plan = daten.plan, let text = wahlText(plan: plan) {
            Taste(haptik: .auswahl, aktion: {
                zumDetail = true
                macheGross(.timeline)
            }) {
                HStack(spacing: Abstand.mittel) {
                    Text(text)
                        .font(Schrift.chip.font)
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Image(systemName: "chevron.up")
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Abstand.rand)
                .frame(minHeight: Mass.tippMin)
                .contentShape(Capsule())
            }
            .glassEffect(.regular.interactive(), in: .capsule)
            .accessibilityLabel(text)
            .accessibilityIdentifier(Bedienkennung.aufnahme("wahl"))
        }
    }

    private func wahlText(plan: AufnahmePlanDaten) -> String? {
        switch daten.ansicht.zustand {
        case .vor: return auswahl.pillenText(plan: plan.plan, tempo: plan.tempo)
        case .waehrend: return nil
        case .nach: return durchlauf?.nochmalText
        }
    }

    /// Ein Tipp auf einen Knopf. Nach dem Durchlauf stellt „Nochmal“ die schlechten Teile als Auswahl ein, „Von vorn“ alles.
    /// Ein neuer Take beginnt immer live.
    private func knopfAktion(_ knopf: AufnahmeKnopf) {
        var wahl = auswahl
        if imDurchlauf {
            switch knopf {
            case .nochmal:
                if let nochmal = durchlauf?.nochmalAuswahl { wahl = nochmal }
            case .vonVorn:
                wahl = .alles
            case .start, .stopp, .weiter:
                break
            }
        }
        auswahl = wahl
        if knopf == .start { zurueckgescrollt = false }
        daten.aktion(knopf, wahl)
    }
}

// MARK: - Text

/// Der Text in zwei Stufen. Klein: die Zeile, die jetzt dran ist, groß und fett in der Mitte, die davor und danach kleiner und grau;
/// kein großer leerer Platz. Groß: mehr Zeilen, die aktuelle deutlich größer, die Zeitstempel dezent in der Farbe des Nebentexts, die
/// fernen Zeilen blenden weich aus. Wie viele Zeilen, wie groß und wie deutlich: `AufnahmeTextStil` im Kern.
struct AufnahmeTextStufen: View {
    let zeilen: [AufnahmeTextZeile]
    /// Ohne Zeilen (ein Teil ohne Sprechtext): der Name der Szene.
    let aktuellerSatz: String
    let bilanz: String
    let gross: Bool
    let jetztGroesse: CGFloat?
    @ScaledMetric(relativeTo: .title) private var grundKlein: CGFloat = 28
    /// Groß ist die aktuelle Zeile (der Fokus) deutlich größer als in D8 (24); die Nachbarn bleiben bei `AufnahmeTextStil.skala`.
    @ScaledMetric(relativeTo: .title) private var grundGross: CGFloat = 32
    @Environment(\.ohneBewegung) private var ohneBewegung

    private var aktuell: Int? { zeilen.firstIndex { $0.rolle == .jetzt } }

    /// Die Größe der aktuellen Zeile; eine feste Größe aus der Probe hat Vorrang.
    private var grundGroesse: CGFloat { jetztGroesse ?? (gross ? grundGross : grundKlein) }

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            if !bilanz.isEmpty {
                AufnahmeBilanz(text: bilanz)
            }
            if let aktuell {
                if gross {
                    grosseListe(aktuell)
                } else {
                    kleineListe(aktuell)
                }
            } else {
                Text(aktuellerSatz)
                    .font(.system(size: grundGroesse, weight: .bold))
                    .foregroundStyle(Farbe.text.wert)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .minimumScaleFactor(0.6)
                    .accessibilityIdentifier(Bedienkennung.aufnahme("text_satz"))
            }
        }
        .padding(.horizontal, Abstand.mittel)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Die Stellen im Fenster um die aktuelle Zeile (vom Kern).
    private func fenster(_ aktuell: Int) -> [Int] {
        let grenzen = AufnahmeTextStil.fenster(gross: gross)
        let von = max(0, aktuell - grenzen.davor)
        let bis = min(zeilen.count - 1, aktuell + grenzen.danach)
        return Array(von...bis)
    }

    private func schrift(_ abstand: Int) -> Font {
        let groesse = grundGroesse * CGFloat(AufnahmeTextStil.skala(abstand: abstand, gross: gross))
        return .system(size: groesse, weight: abstand == 0 ? .bold : .regular)
    }

    private func farbe(_ abstand: Int) -> Color {
        abstand == 0 ? Farbe.text.wert : Farbe.nebentext.wert
    }

    /// Klein: Die Zeilen stehen oben im Bereich, direkt unter der Timeline (D10: keine Lücke dazwischen).
    private func kleineListe(_ aktuell: Int) -> some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            ForEach(fenster(aktuell), id: \.self) { stelle in
                let abstand = stelle - aktuell
                Text(zeilen[stelle].text)
                    .font(schrift(abstand))
                    .foregroundStyle(farbe(abstand))
                    .opacity(AufnahmeTextStil.deckkraft(abstand: abstand, gross: false))
                    .lineLimit(abstand == 0 ? 3 : 1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(Bewegung.einblenden)
            }
        }
        .animation(ohneBewegung ? nil : Bewegung.wechsel.animation, value: aktuell)
        .frame(maxHeight: .infinity, alignment: .top)
        // Zeilen, die oben und unten am Rand des Bereichs abgeschnitten würden, laufen weich aus (D9, Grundregel 1).
        .weicheKanten(.vertical)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(Bedienkennung.aufnahme("text_satz"))
    }

    /// Groß: mehr Zeilen untereinander; die Zeit jeder Zeile klein und dezent rechts daneben (D9: keine Spalte links mehr, der
    /// Abstand links ist so groß wie rechts). Beginnt eine neue Szene, steht ihr Name über der Zeile.
    private func grosseListe(_ aktuell: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Abstand.normal) {
                ForEach(fenster(aktuell), id: \.self) { stelle in
                    let abstand = stelle - aktuell
                    zeileGross(zeilen[stelle], abstand: abstand)
                        .opacity(AufnahmeTextStil.deckkraft(abstand: abstand, gross: true))
                        .transition(Bewegung.einblenden)
                }
            }
            .padding(.vertical, Abstand.normal)
            .animation(ohneBewegung ? nil : Bewegung.wechsel.animation, value: aktuell)
        }
        .scrollBounceBehavior(.basedOnSize)
        .weicheKanten(.vertical)
        .accessibilityIdentifier(Bedienkennung.aufnahme("text_liste"))
    }

    private func zeileGross(_ zeile: AufnahmeTextZeile, abstand: Int) -> some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            if zeile.istErster {
                Text(zeile.teilTitel)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .accessibilityAddTraits(.isHeader)
            }
            HStack(alignment: .firstTextBaseline, spacing: Abstand.normal) {
                Text(zeile.text)
                    .font(schrift(abstand))
                    .foregroundStyle(farbe(abstand))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(zeile.zeitText)
                    .font(Schrift.nebentext.font.monospacedDigit())
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
    }
}
