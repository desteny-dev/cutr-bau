import SwiftUI
import DrehKern

// Auftrag TL: die Timeline im Dreh (`soll_1` bereit, `soll_2` flach bei der Aufnahme, `soll_3` ohne Plan). Oben das Lineal, darunter
// Kapitel, Szenen und Abschnitte in Farbe, zwei rote Striche um das, was die nächste Aufnahme dreht, und der Zeiger mit seiner Zeit.
//
// Ein Finger schiebt, zwei Finger vergrößern um die Stelle zwischen ihnen, ein Tipp wählt. Alles, was sich dabei bewegt, wohnt in
// `TimelineLauf` und nicht in der Seite: Die Seite zeichnet sich beim Schieben nicht neu und erfährt nur Ergebnisse (gewählt, Strich
// losgelassen, neuer Maßstab). Wo was liegt und was ein Finger trifft, sagt der Kern (`TimelineLage`); gezeichnet wird in
// `TimelineZeichnung.swift`.

/// Ein Stück wird gezogen: welches und wie weit (Punkte).
struct StueckZug: Equatable {
    let id: Kennung
    var um: CGFloat
}

/// Was die Seite der Timeline gibt und worauf sie von selbst reagiert.
private struct TimelineEingang: Equatable {
    var gesamtMs: Int
    var vonMs: Int?
    var bisMs: Int?
    var zeigerMs: Int
    var laeuftBisMs: Int?
    var anlauf: Int
    var neuGewaehlt: Bool
    var mitPlan: Bool
    var zurueck: Bool
    var breite: Double
}

/// Was zwischen zwei Fingerbewegungen gemerkt wird; nichts davon zeichnet etwas neu.
@MainActor
private final class TimelineHand {
    /// Der Eingang, auf den die Ansicht schon reagiert hat.
    var gesehen: TimelineEingang?
    var mitlauf = TimelineMitlauf()
    var griff: TimelineGriff?
    /// So weit steht der Strich neben dem Finger, der ihn hält (Punkte).
    var versatz = 0.0
    var fingerX = 0.0
    /// Die Stelle im Film, an der ein Stück angefasst wurde.
    var stueckMs = 0.0
    var gemeldet = 0.0
}

struct DrehTimeline: View {
    let reihe: FilmReihe
    let massstab: SchnittMassstab
    /// Die gedrehten Stücke als Film für die Bilder (Kern `FilmSeite.drehFilm`); nil = keine Bilder. Nur ohne Plan zu sehen.
    var bildFilm: Film? = nil
    var bilder: FilmBilder? = nil
    /// Ohne Plan: Stücke lassen sich gedrückt halten und ziehen.
    var ziehbar = false
    /// Während der Aufnahme: Striche und Zeiger lassen sich nicht anfassen; die Ansicht läuft mit.
    var zurueck = false
    let aktionen: FilmSeitenAktionen
    /// Nur für die Bilder: dieses Stück wird gerade gezogen.
    var zugVorgabe: StueckZug? = nil
    /// Nur für die Bilder: so nah geht sie auf (Punkte je Sekunde), auch näher, als sie es in der App von selbst täte.
    var nahVorgabe: Double? = nil

    @State private var lauf = TimelineLauf()
    @State private var hand = TimelineHand()
    @State private var zug: StueckZug?
    /// Solange ein Strich gezogen wird, gilt diese Spanne; die Seite erfährt sie beim Loslassen.
    @State private var zugSpanne: AufnahmeSpanne?
    @Environment(\.ohneBewegung) private var ohneBewegung
    @Environment(\.dynamicTypeSize) private var schriftStufe

    /// Beim Ziehen des Zeigers zeigt die Seite das Bild dazu, höchstens so oft (ms).
    private static let meldenAlleMs = 100.0

    private var mitPlan: Bool { reihe.spanneVonMs != nil || reihe.zeilen.count > 1 }

    private var spanne: TimelineSpanne? {
        if let zugSpanne { return TimelineSpanne(vonMs: zugSpanne.vonMs, bisMs: zugSpanne.bisMs) }
        guard let von = reihe.spanneVonMs, let bis = reihe.spanneBisMs else { return nil }
        return TimelineSpanne(vonMs: von, bisMs: bis)
    }

    var body: some View {
        GeometryReader { geo in
            inhalt(TimelineLage(breite: Double(geo.size.width), hoehe: Double(geo.size.height),
                                reihen: reihe.zeilen.count, mitPlan: mitPlan, schrift: schriftStufe.timelineFaktor))
        }
        // Namen und Zeiten wachsen, solange sie in ihre Reihe passen (Kern `TimelineLage`); das gilt für die Nummern auf den Bildern.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .contain)
    }

    private func inhalt(_ lage: TimelineLage) -> some View {
        let start = anfang(lage)
        let eingang = TimelineEingang(
            gesamtMs: reihe.gesamtMs, vonMs: reihe.spanneVonMs, bisMs: reihe.spanneBisMs, zeigerMs: reihe.zeigerMs,
            laeuftBisMs: ohneBewegung || Bewegung.reduziert ? nil : reihe.laeuftBisMs, anlauf: reihe.anlauf,
            neuGewaehlt: reihe.neuGewaehlt, mitPlan: mitPlan, zurueck: zurueck, breite: lage.breite)
        return ZStack(alignment: .topLeading) {
            TimelineGrundEbene(lauf: lauf, lage: lage, start: start, reihe: reihe, spanne: spanne)
                .mask(TimelineKanten())
            if lage.art == .ohnePlan {
                TimelineKachelEbene(lauf: lauf, lage: lage, start: start, zeile: reihe.zeilen.first ?? [], film: bildFilm,
                                    bilder: bilder, zug: zug ?? zugVorgabe, zurueck: zurueck)
                    .mask(TimelineKanten())
            }
            TimelineVornEbene(lauf: lauf, lage: lage, start: start, zeigerMs: reihe.zeigerMs, spanne: spanne, mitGriffen: !zurueck)
            TimelineVorlesen(lauf: lauf, lage: lage, start: start, reihe: reihe, spanne: spanne, mitGriffen: !zurueck,
                             aktionen: aktionen)
            TimelineFlaeche(lauf: lauf, bedienung: bedienung(lage))
                .accessibilityHidden(true)
        }
        .frame(width: CGFloat(lage.breite), height: CGFloat(lage.hoehe), alignment: .topLeading)
        .clipped()
        .onChange(of: eingang, initial: true) { _, neu in abgleichen(neu, lage) }
        .onChange(of: lauf.bewegt) { _, bewegt in
            if bewegt {
                hand.mitlauf.beruehrungBeginnt()
            } else {
                hand.mitlauf.beruehrungEndet(jetztMs: Int(TimelineLauf.uhr))
                abgleichen(eingang, lage)
            }
        }
    }

    // MARK: Was von selbst nachrückt

    /// Womit die Timeline aufgeht (Kern): die Spanne vorn im Bild; ohne Plan das Ende mit dem nächsten Stück.
    private func anfang(_ lage: TimelineLage) -> TimelineAusschnitt {
        let von = reihe.spanneVonMs ?? reihe.gesamtMs
        let bis = reihe.spanneBisMs ?? reihe.gesamtMs
        let a = lage.anfang(gesamtMs: reihe.gesamtMs, gemerkt: massstab, vonMs: von, bisMs: bis,
                            stuecke: reihe.zeilen.first?.count ?? 0)
        if let nahVorgabe { return a.haltend(ms: Double(von), beiX: a.x(ms: Double(von)), punkte: nahVorgabe) }
        guard !mitPlan else { return a }
        return a.gerueckt(zuVonMs: reihe.zeigerMs, bisMs: reihe.zeigerMs, luftPt: TimelineLage.weich)
    }

    /// Die Seite hat etwas geändert: Die Ansicht rückt so wenig wie nötig nach. Liegt ein Finger auf, wartet das bis danach.
    private func abgleichen(_ neu: TimelineEingang, _ lage: TimelineLage) {
        guard lage.breite > 0 else { return }
        guard lauf.bereit, let alt = hand.gesehen, alt.mitPlan == neu.mitPlan, alt.gesamtMs > 0 else {
            lauf.setze(anfang(lage))
            lauf.zeiger(neu.zeigerMs, gleitet: false, folgt: neu.zurueck, laeuftBis: neu.laeuftBisMs, anlauf: neu.anlauf)
            hand.gesehen = neu
            return
        }
        if lauf.bewegt {
            if hand.griff != .zeiger {
                lauf.zeiger(neu.zeigerMs, gleitet: true, folgt: false, laeuftBis: neu.laeuftBisMs, anlauf: neu.anlauf)
            }
            return
        }
        hand.gesehen = neu
        if neu.zurueck, !alt.zurueck { hand.mitlauf.zuruecksetzen() }
        let sofort = ohneBewegung || Bewegung.reduziert

        let schritt = neu.zeigerMs - alt.zeigerMs
        let laeuft = neu.zurueck || (schritt > 0 && schritt <= ZeigerGleiten.schrittHoechstensMs)
        let folgt = hand.mitlauf.folgt(jetztMs: Int(TimelineLauf.uhr), aufnahmeLaeuft: laeuft)
        lauf.zeiger(neu.zeigerMs, gleitet: laeuft && !sofort, folgt: folgt, laeuftBis: neu.laeuftBisMs, anlauf: neu.anlauf)

        var ziel = lauf.ziel
        if neu.gesamtMs != alt.gesamtMs || neu.breite != alt.breite {
            let passend = ziel.angepasst(gesamtMs: neu.gesamtMs, breitePt: neu.breite)
            // Bleibt der Maßstab, ist nichts zu sehen; sonst gleitet er.
            if neu.breite != alt.breite || passend.punkteJeSekunde == ziel.punkteJeSekunde { lauf.setze(passend) }
            ziel = passend
        }
        if let von = neu.vonMs, let bis = neu.bisMs, neu.vonMs != alt.vonMs || neu.bisMs != alt.bisMs {
            ziel = ziel.zeigtSpanne(vonMs: von, bisMs: bis, vorherVonMs: alt.vonMs, vorherBisMs: alt.bisMs,
                                    luftPt: TimelineLage.tippBreite)
        } else if !laeuft, neu.neuGewaehlt, schritt != 0 || !alt.neuGewaehlt {
            // Ohne Plan ist das nächste Stück dran: Es steht ganz im Bild.
            ziel = ziel.gescrollt(um: ziel.inhaltPt)
        } else if !laeuft, schritt != 0 {
            ziel = ziel.gerueckt(zuVonMs: neu.zeigerMs, bisMs: neu.zeigerMs, luftPt: TimelineLage.weich)
        }
        lauf.fahre(zu: ziel, sofort: sofort)
    }

    // MARK: Finger

    private func bedienung(_ lage: TimelineLage) -> TimelineBedienung {
        TimelineBedienung(
            fasstAn: { griffUnter($0, lage) != nil },
            griff: { finger, ort in ziehen(finger, ort, lage) },
            tipp: { tippen($0, lage) },
            haelt: { ziehbar && !zurueck && stueck(bei: $0, lage) != nil },
            halten: { finger, ort in stueckZiehen(finger, ort, lage) },
            vergroessert: { aktionen.massstab(SchnittMassstab(punkteJeSekunde: $0.punkteJeSekunde)) })
    }

    private func griffUnter(_ ort: CGPoint, _ lage: TimelineLage) -> TimelineGriff? {
        guard !zurueck, lauf.bereit, reihe.gesamtMs > 0 else { return nil }
        let a = lauf.ausschnitt
        let striche = spanne.map { (von: a.x(ms: Double($0.vonMs)), bis: a.x(ms: Double($0.bisMs))) }
        return lage.griff(x: Double(ort.x), y: Double(ort.y), zeigerX: a.x(ms: lauf.zeigerMs), spanneX: striche)
    }

    private func stueck(bei ort: CGPoint, _ lage: TimelineLage) -> Kennung? {
        guard lauf.bereit else { return nil }
        let treffer = lage.treffer(x: Double(ort.x), y: Double(ort.y), reihe: reihe, lauf.ausschnitt)
        if case .stueck(let id) = treffer { return id }
        return nil
    }

    private func tippen(_ ort: CGPoint, _ lage: TimelineLage) {
        guard lauf.bereit else { return }
        switch lage.treffer(x: Double(ort.x), y: Double(ort.y), reihe: reihe, lauf.ausschnitt) {
        case .stueck(let id):
            Haptik.gib(.auswahl)
            aktionen.antippen(id)
        case .neu:
            Haptik.gib(.auswahl)
            aktionen.neu()
        case .stelle(let ms):
            guard !zurueck else { return }
            Haptik.gib(.auswahl)
            aktionen.zeiger(ms)
        case .leer:
            break
        }
    }

    // MARK: Strich und Zeiger ziehen

    private func ziehen(_ finger: TimelineFinger, _ ort: CGPoint, _ lage: TimelineLage) {
        hand.fingerX = Double(ort.x)
        switch finger {
        case .beginnt:
            guard let griff = griffUnter(ort, lage) else { return }
            hand.griff = griff
            hand.versatz = stelleX(griff) - hand.fingerX
            switch griff {
            case .strich:
                zugSpanne = reihe.spanne
                lauf.ziehenBeginnt("Strich", fingerX: hand.fingerX)
            case .zeiger:
                lauf.ziehenBeginnt("Zeiger", fingerX: hand.fingerX)
            }
            Haptik.gib(.leicht)
        case .zieht:
            guard hand.griff != nil else { return }
            nachziehen()
            lauf.amRand(fingerX: hand.fingerX) {
                nachziehen()
                return true
            }
        case .endet, .abgebrochen:
            guard let griff = hand.griff else { return }
            switch griff {
            case .strich(let art):
                if finger == .endet { strichMelden(art) }
                zugSpanne = nil
            case .zeiger:
                zeigerMelden(immer: true)
            }
            hand.griff = nil
            lauf.ziehenEndet()
        }
    }

    private func stelleX(_ griff: TimelineGriff) -> Double {
        let a = lauf.ausschnitt
        switch griff {
        case .strich(.von): return a.x(ms: Double(spanne?.vonMs ?? 0))
        case .strich(.bis): return a.x(ms: Double(spanne?.bisMs ?? 0))
        case .zeiger: return a.x(ms: lauf.zeigerMs)
        }
    }

    /// Der Griff folgt dem Finger; der Strich rastet an Sätzen und Abschnitten ein (Kern `AufnahmeSpanne`), jedes Einrasten ist zu spüren.
    private func nachziehen() {
        let ms = lauf.ausschnitt.ms(beiX: hand.fingerX + hand.versatz)
        guard ms.isFinite else { return }
        let stelle = Int(min(max(ms, 0), Double(reihe.gesamtMs)).rounded())
        switch hand.griff {
        case .strich(let art)?:
            guard let alt = zugSpanne else { return }
            var neu = alt
            neu.strichZiehen(art, zuMs: stelle)
            guard neu.vonMs != alt.vonMs || neu.bisMs != alt.bisMs else { return }
            zugSpanne = neu
            Haptik.gib(.auswahl)
        case .zeiger?:
            lauf.zeiger(stelle, gleitet: false, folgt: false)
            zeigerMelden(immer: false)
        case nil:
            break
        }
    }

    private func strichMelden(_ art: SpannenStrich) {
        guard let neu = zugSpanne, neu.vonMs != reihe.spanneVonMs || neu.bisMs != reihe.spanneBisMs else { return }
        // Der Strich steht schon dort, wo der Finger ihn losließ: Die Ansicht rückt nicht nach.
        hand.gesehen?.vonMs = neu.vonMs
        hand.gesehen?.bisMs = neu.bisMs
        aktionen.strich(art, art == .von ? neu.vonMs : neu.bisMs)
    }

    private func zeigerMelden(immer: Bool) {
        let jetzt = TimelineLauf.uhr
        guard immer || jetzt - hand.gemeldet >= Self.meldenAlleMs else { return }
        hand.gemeldet = jetzt
        let ms = Int(lauf.zeigerMs.rounded())
        hand.gesehen?.zeigerMs = ms
        aktionen.zeiger(ms)
    }

    // MARK: Ohne Plan: ein Stück verschieben

    /// Gedrückt halten, dann ziehen; losgelassen sagt die Timeline, wie weit (der Kern entscheidet die neue Stelle).
    private func stueckZiehen(_ finger: TimelineFinger, _ ort: CGPoint, _ lage: TimelineLage) {
        hand.fingerX = Double(ort.x)
        switch finger {
        case .beginnt:
            guard let id = stueck(bei: ort, lage) else { return }
            hand.stueckMs = lauf.ausschnitt.ms(beiX: hand.fingerX)
            zug = StueckZug(id: id, um: 0)
            lauf.ziehenBeginnt("Stück", fingerX: hand.fingerX)
            Haptik.gib(.mittel)
        case .zieht:
            guard zug != nil else { return }
            stueckNachziehen()
            lauf.amRand(fingerX: hand.fingerX) {
                stueckNachziehen()
                return true
            }
        case .endet, .abgebrochen:
            guard let fertig = zug else { return }
            zug = nil
            lauf.ziehenEndet()
            let punkte = SchnittMassstab(punkteJeSekunde: lauf.ausschnitt.punkteJeSekunde)
            if finger == .endet, fertig.um != 0 { aktionen.verschieben(fertig.id, punkte.ms(punkte: Double(fertig.um))) }
        }
    }

    private func stueckNachziehen() {
        zug?.um = CGFloat(hand.fingerX - lauf.ausschnitt.x(ms: hand.stueckMs))
    }
}

// MARK: - Ebenen
// Jede Ebene liest den Lauf selbst: Beim Schieben zeichnen sich nur diese neu, nicht `DrehTimeline` und nicht die Seite.

/// Lineal und Stücke (ohne Plan: das nächste, leere Stück).
private struct TimelineGrundEbene: View {
    let lauf: TimelineLauf
    let lage: TimelineLage
    let start: TimelineAusschnitt
    let reihe: FilmReihe
    let spanne: TimelineSpanne?

    var body: some View {
        let a = lauf.bereit ? lauf.ausschnitt : start
        let zeigerMs = lauf.bereit ? lauf.zeigerMs : Double(reihe.zeigerMs)
        Canvas { ctx, _ in
            let kapsel = TimelineMaler.kapsel(ctx, lage: lage, zeigerX: a.x(ms: zeigerMs), ms: zeigerMs)
            TimelineMaler.lineal(ctx, lage: lage, a, kapsel: kapsel)
            TimelineMaler.reihen(ctx, lage: lage, zeilen: reihe.zeilen, a, spanne: spanne)
            if reihe.neu {
                TimelineMaler.neu(ctx, lage: lage, a, nummer: (reihe.zeilen.first?.count ?? 0) + 1, gewaehlt: reihe.neuGewaehlt)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Rote Striche und Zeiger, ohne weiche Ränder: Sie bleiben bis an die Kante klar.
private struct TimelineVornEbene: View {
    let lauf: TimelineLauf
    let lage: TimelineLage
    let start: TimelineAusschnitt
    let zeigerMs: Int
    let spanne: TimelineSpanne?
    let mitGriffen: Bool

    var body: some View {
        let a = lauf.bereit ? lauf.ausschnitt : start
        let ms = lauf.bereit ? lauf.zeigerMs : Double(zeigerMs)
        Canvas { ctx, _ in
            if let spanne { TimelineMaler.spanne(ctx, lage: lage, a, spanne, mitGriffen: mitGriffen) }
            TimelineMaler.zeiger(ctx, lage: lage, x: a.x(ms: ms), ms: ms)
        }
        .accessibilityHidden(true)
    }
}

/// Ohne Plan: die Stücke mit ihren Bildern. Beim Schieben wandert die fertige Ebene nur; neu gebaut wird sie erst eine halbe Breite
/// weiter oder beim Vergrößern.
private struct TimelineKachelEbene: View {
    let lauf: TimelineLauf
    let lage: TimelineLage
    let start: TimelineAusschnitt
    let zeile: [FilmReiheStueck]
    let film: Film?
    let bilder: FilmBilder?
    let zug: StueckZug?
    let zurueck: Bool

    var body: some View {
        let a = lauf.bereit ? lauf.ausschnitt : start
        let fest = lage.fenster(a)
        TimelineKacheln(lage: fest.lage, ausschnitt: fest.ausschnitt, zeile: zeile, film: film, bilder: bilder, zug: zug,
                        zurueck: zurueck)
            .equatable()
            .offset(x: CGFloat(fest.ausschnitt.versatzPt - a.versatzPt))
            .frame(width: CGFloat(lage.breite), height: CGFloat(lage.hoehe), alignment: .topLeading)
            .accessibilityHidden(true)
    }
}

private struct TimelineKacheln: View, Equatable {
    let lage: TimelineLage
    let ausschnitt: TimelineAusschnitt
    let zeile: [FilmReiheStueck]
    let film: Film?
    let bilder: FilmBilder?
    let zug: StueckZug?
    let zurueck: Bool
    @Environment(\.displayScale) private var displayScale

    nonisolated static func == (a: TimelineKacheln, b: TimelineKacheln) -> Bool {
        a.lage == b.lage && a.ausschnitt == b.ausschnitt && a.zeile == b.zeile && a.film == b.film && a.bilder === b.bilder
            && a.zug == b.zug && a.zurueck == b.zurueck
    }

    /// So breit ist ein Vorschaubild etwa.
    private static let bildBreite = 36.0

    var body: some View {
        let abstand = SchnittMassstab(punkteJeSekunde: ausschnitt.punkteJeSekunde).bildAbstandMs(bildBreite: Self.bildBreite)
        let stellen = film?.bildStellen(abstandMs: abstand) ?? []
        ZStack(alignment: .topLeading) {
            ForEach(lage.stuecke([zeile], ausschnitt), id: \.stueck.id) { s in
                kachel(s, stellen: stellen.filter { sichtbar($0, in: s.stueck) })
            }
        }
        .frame(width: CGFloat(lage.breite), height: CGFloat(lage.hoehe), alignment: .topLeading)
    }

    private func sichtbar(_ b: FilmBildStelle, in s: FilmReiheStueck) -> Bool {
        b.filmMs >= s.vonMs && b.filmMs < s.bisMs
            && Double(b.filmMs + b.dauerMs) >= ausschnitt.sichtbarVonMs && Double(b.filmMs) <= ausschnitt.sichtbarBisMs
    }

    private func kachel(_ s: TimelineStueckLage, stellen: [FilmBildStelle]) -> some View {
        let r = CGRect(s.flaeche)
        let gezogen = zug?.id == s.stueck.id
        let form = Rundung.rund(CGFloat(TimelineLage.kachelRadius))
        return ZStack(alignment: .topLeading) {
            KapitelFarbe.wert(s.stueck.farbe).opacity(Mass.timelineAnteil(.szene))
            ForEach(stellen) { b in
                FilmBildKachel(bild: b.bild, bilder: bilder, kante: r.height * displayScale)
                    .frame(width: CGFloat(max(ausschnitt.breite(vonMs: b.filmMs, bisMs: b.filmMs + b.dauerMs), 1)), height: r.height)
                    .clipped()
                    .offset(x: CGFloat(ausschnitt.x(ms: Double(b.filmMs))) - r.minX)
            }
            if r.width >= Mass.timelineSchildBreite + 2 * Mass.timelineSchildRand {
                Text(s.stueck.kurz)
                    .font(Schrift.plakette.font)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .frame(width: Mass.timelineSchildBreite, height: Mass.timelineSchildHoehe)
                    .background(.black.opacity(Mass.timelineSchildGrund), in: Rundung.rund(6))
                    .padding(Mass.timelineSchildRand)
                    .frame(width: r.width, height: r.height, alignment: .bottomLeading)
            }
        }
        .frame(width: r.width, height: r.height, alignment: .topLeading)
        .background(Farbe.vorschau.wert)
        .clipShape(form)
        .overlay {
            if s.stueck.gewaehlt || gezogen {
                form.strokeBorder(Farbe.akzent.wert.opacity(zurueck ? Mass.filmZurueck : 1), lineWidth: Mass.auswahlRahmen)
            }
        }
        .scaleEffect(gezogen ? 1.06 : 1)
        .shadow(color: .black.opacity(gezogen ? 0.5 : 0), radius: gezogen ? 8 : 0)
        .offset(x: r.minX + (gezogen ? zug?.um ?? 0 : 0), y: r.minY)
        .zIndex(gezogen ? 1 : 0)
    }
}

/// Für VoiceOver (und den Rundgang): jedes sichtbare Stück, die Striche und der Zeiger als eigenes Element. Es folgt der Ansicht, sobald
/// sie steht, nicht jedem Bild der Bewegung.
private struct TimelineVorlesen: View {
    let lauf: TimelineLauf
    let lage: TimelineLage
    let start: TimelineAusschnitt
    let reihe: FilmReihe
    let spanne: TimelineSpanne?
    let mitGriffen: Bool
    let aktionen: FilmSeitenAktionen

    var body: some View {
        let a = lauf.bereit ? lauf.stand : start
        ZStack(alignment: .topLeading) {
            ForEach(lage.stuecke(reihe.zeilen, a), id: \.stueck.id) { s in
                element(s.flaeche)
                    .accessibilityLabel(s.stueck.name + (s.stueck.gedreht ? ", gedreht" : ", offen"))
                    .accessibilityAddTraits(s.stueck.gewaehlt ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { aktionen.antippen(s.stueck.id) }
                    .accessibilityIdentifier(Bedienkennung.film("stueck"))
            }
            if reihe.neu, let r = lage.neu(a) {
                element(r)
                    .accessibilityLabel("Neues Stück")
                    .accessibilityAddTraits(reihe.neuGewaehlt ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { aktionen.neu() }
                    .accessibilityIdentifier(Bedienkennung.film("neu"))
            }
            if mitGriffen, let spanne {
                ForEach(SpannenStrich.allCases, id: \.self) { art in
                    if let r = lage.griff(art, vonX: a.x(ms: Double(spanne.vonMs)), bisX: a.x(ms: Double(spanne.bisMs))) {
                        element(r)
                            .accessibilityLabel(art == .von ? "Anfang der Aufnahme" : "Ende der Aufnahme")
                            .accessibilityIdentifier(Bedienkennung.film("strich_" + art.rawValue))
                    }
                }
            }
            element(lage.zeigerFlaeche(x: a.x(ms: Double(reihe.zeigerMs))))
                .accessibilityLabel(SchnittText.zeiger)
                .accessibilityValue(DauerText.uhr(ms: reihe.zeigerMs))
                .accessibilityAdjustableAction { richtung in
                    let schritt = richtung == .increment ? SchnittText.zeigerSchrittMs : -SchnittText.zeigerSchrittMs
                    aktionen.zeiger(reihe.zeigerMs + schritt)
                }
                .accessibilityIdentifier(Bedienkennung.film("zeiger"))
        }
        .frame(width: CGFloat(lage.breite), height: CGFloat(lage.hoehe), alignment: .topLeading)
    }

    private func element(_ r: BildRechteck) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .frame(width: CGFloat(r.breite), height: CGFloat(r.hoehe))
            .offset(x: CGFloat(r.x), y: CGFloat(r.y))
            .accessibilityElement()
    }
}
