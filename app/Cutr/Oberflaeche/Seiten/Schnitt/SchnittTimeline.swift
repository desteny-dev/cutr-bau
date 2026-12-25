import SwiftUI
import DrehKern

// Auftrag SN, neu mit Auftrag TL: die Timeline der Schnitt-Fläche. Oben Zeit und Lineal wie im Dreh, darunter die Bilder des Films,
// darunter die Marken (Pausen, herausgenommene Stellen). Der Zeiger steht fest in der Mitte, der Film läuft darunter.
//
// Ein Finger schiebt, zwei Finger vergrößern um die Stelle zwischen ihnen, ein Tipp wählt ein Stück, eine Schnittstelle oder eine Pause;
// am gewählten Stück zieht man die Kanten (Apple Fotos). Alles, was sich dabei bewegt, wohnt in `TimelineLauf` (wie `DrehTimeline`):
// Der Film-Spieler zieht gedrosselt nach, der Maßstab der Seite ändert sich erst beim Loslassen. Wo was liegt und was ein Finger
// trifft, sagt der Kern (`SchnittLage.swift`); Bilder, Rastpunkte und Grenzen kommen aus dem Kern über `SchnittArbeit`.

/// Was gezeichnet und vorgelesen wird, einmal je Stand der Seite geholt.
private struct SchnittInhalt: Equatable {
    let film: Film
    let stuecke: [SchnittAnsichtStueck]
    /// Diese Stücke haben keine Aufnahme auf dem iPhone.
    let fehlt: Set<Kennung>
    let naehte: [SchnittNaht]
    let pausen: [SchnittPause]
    let stellen: [SchnittStelle]

    init(_ ansicht: SchnittAnsicht) {
        film = ansicht.film
        stuecke = ansicht.stuecke
        fehlt = Set(ansicht.stuecke.map(\.teilId).filter { ansicht.fehlt(teil: $0) })
        naehte = ansicht.naehte
        pausen = ansicht.pausen
        stellen = ansicht.stellen
    }
}

/// Worauf die Timeline von selbst reagiert.
private struct SchnittEingang: Equatable {
    var arbeit: ObjectIdentifier
    var filmMs: Int
    var breite: Double
    var zeigerMs: Int
    var massstab: SchnittMassstab
    var laeuft: Bool

    var soll: SchnittAusschnitt { SchnittAusschnitt(massstab: massstab, zeigerMs: zeigerMs) }
}

/// Was ein Finger hier festhält: eine Kante des gewählten Stücks oder einen Griff von „Stelle raus“.
private enum SchnittGriff: Equatable {
    case kante(RandSeite)
    case raus(RandSeite)
}

/// Was zwischen zwei Fingerbewegungen gemerkt wird; nichts davon zeichnet etwas neu.
@MainActor
private final class SchnittHand {
    /// Der Eingang, auf den die Ansicht schon reagiert hat.
    var gesehen: SchnittEingang?
    var griff: SchnittGriff?
    var fingerX = 0.0
    /// Die Stelle im Film, an der der Finger die Kante anfasste.
    var startMs = 0.0
    /// So weit steht der Griff von „Stelle raus“ neben dem Finger (Punkte).
    var versatz = 0.0
    /// Der Film-Spieler wartet, bis der Finger fertig ist.
    var haelt = false
    var gemeldet = 0.0
}

struct SchnittTimeline: View {
    let arbeit: SchnittArbeit
    let ansicht: SchnittAnsicht
    /// Höhe der Bilder. Nachtrag FP2: Auf der Film-Seite wird die Timeline im Schnitt größer (sie bekommt den Platz des Textes).
    var bildHoehe: CGFloat = SchnittTimeline.grundBildHoehe

    @State private var lauf = TimelineLauf()
    @State private var hand = SchnittHand()
    @Environment(\.ohneBewegung) private var ohneBewegung
    @Environment(\.dynamicTypeSize) private var schriftStufe

    /// Höhe der Bilder, wenn die Seite nichts anderes sagt.
    static let grundBildHoehe: CGFloat = 56
    /// So breit ist ein Vorschaubild etwa (der Kern macht daraus feste Stufen).
    static let bildBreite: CGFloat = 36
    /// Auftrag SL: so viel Abstand halten die Kanten des gewählten Stücks zum Bildschirmrand (Griff und weicher Rand).
    static let randAbstand = CGFloat(SchnittTreffer.griff + TimelineLage.weich)
    /// Beim Schieben springt der Film-Spieler höchstens so oft nach (ms).
    private static let springenAlleMs = 66.0

    static func hoehe(bilder: CGFloat) -> CGFloat { CGFloat(TimelineLage.schnittHoehe(bildHoehe: Double(bilder))) }
    static func bildHoehe(in hoehe: CGFloat) -> CGFloat { CGFloat(TimelineLage.schnittBildHoehe(hoehe: Double(hoehe))) }

    var body: some View {
        GeometryReader { geo in
            ebenen(TimelineLage.schnitt(breite: Double(geo.size.width), bildHoehe: Double(bildHoehe),
                                        schrift: schriftStufe.timelineFaktor))
        }
        .frame(height: Self.hoehe(bilder: bildHoehe))
        // Die Zeiten wachsen, solange sie in ihre Höhe passen (Kern `TimelineLage`); das gilt für die Zeichen auf Marken und Griffen.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.schneiden("timeline"))
        .onDisappear {
            hand.griff = nil
            arbeit.kanteEndet(gilt: false)
        }
    }

    private func ebenen(_ lage: TimelineLage) -> some View {
        let inhalt = SchnittInhalt(ansicht)
        // Nur für das erste Bild; danach steht alles im Lauf (und die Timeline hängt nicht am Zeiger des Spielers).
        let start = lauf.bereit ? TimelineAusschnitt(gesamtMs: 0, breitePt: 0) : anfang(filmMs: inhalt.film.dauerMs, breite: lage.breite)
        let hoehe = Self.hoehe(bilder: bildHoehe)
        return ZStack(alignment: .topLeading) {
            SchnittWaechter(arbeit: arbeit, lauf: lauf, filmMs: inhalt.film.dauerMs, breite: lage.breite) { abgleichen($0) }
            ZStack(alignment: .topLeading) {
                SchnittLinealEbene(lauf: lauf, lage: lage, start: start)
                SchnittFilmEbene(lauf: lauf, lage: lage, start: start, inhalt: inhalt, auswahl: arbeit.auswahl,
                                 bilder: arbeit.bilder, bildBreite: Double(Self.bildBreite * bildHoehe / Self.grundBildHoehe))
                SchnittGriffEbene(arbeit: arbeit, lauf: lauf, lage: lage, start: start, stuecke: inhalt.stuecke)
            }
            .mask(TimelineKanten())
            SchnittZeigerEbene(lauf: lauf, lage: lage, start: start)
            SchnittVorlesen(arbeit: arbeit, lauf: lauf, lage: lage, start: start, ansicht: ansicht, inhalt: inhalt,
                            waehle: { waehle($0) }, zurueckholen: { zurueckholen($0) })
            TimelineFlaeche(lauf: lauf, bedienung: bedienung(lage))
                .accessibilityHidden(true)
        }
        .frame(width: CGFloat(lage.breite), height: hoehe, alignment: .topLeading)
        .clipped()
    }

    // MARK: Was von selbst nachrückt

    private func mitte(_ s: SchnittAusschnitt, filmMs: Int, breite: Double) -> TimelineAusschnitt {
        .mitte(s, filmMs: filmMs, breite: breite, rand: Double(Self.randAbstand))
    }

    /// Auftrag WG: Womit der Schnitt aufgeht (Kern `SchnittAusschnitt.start`); danach vergrößert nur der Nutzer.
    private func startStelle(filmMs: Int, breite: Double) -> SchnittAusschnitt {
        SchnittAusschnitt.start(gemerkt: arbeit.massstab, zeigerMs: arbeit.zeigerMs, filmMs: filmMs, breite: breite,
                                rand: Double(Self.randAbstand))
    }

    private func anfang(filmMs: Int, breite: Double) -> TimelineAusschnitt {
        mitte(startStelle(filmMs: filmMs, breite: breite), filmMs: filmMs, breite: breite)
    }

    /// Die Seite hat etwas geändert (gewählt, abgespielt, geschnitten): Die Ansicht rückt nach. Liegt ein Finger auf, wartet das bis danach.
    private func abgleichen(_ neu: SchnittEingang) {
        guard neu.breite > 0, neu.filmMs > 0 else { return }
        guard lauf.bereit, let alt = hand.gesehen, alt.arbeit == neu.arbeit else {
            beginnen(neu)
            return
        }
        guard !lauf.bewegt else { return }
        hand.gesehen = neu
        let soll = neu.soll
        if neu.filmMs != alt.filmMs || neu.breite != alt.breite {
            lauf.setze(mitte(soll, filmMs: neu.filmMs, breite: neu.breite))
            return
        }
        let sofort = ohneBewegung || Bewegung.reduziert
        let schritt = neu.zeigerMs - alt.zeigerMs
        if neu.laeuft, neu.massstab == alt.massstab, schritt >= 0, schritt <= ZeigerGleiten.schrittHoechstensMs {
            // Der Film läuft. Rückt die Ansicht gerade noch irgendwohin, holt sie ihn danach ein.
            if schritt > 0, lauf.ziel == lauf.ausschnitt { lauf.zeiger(neu.zeigerMs, gleitet: !sofort, folgt: false) }
        } else if !lauf.ziel.steht(soll) {
            lauf.fahre(zu: mitte(soll, filmMs: neu.filmMs, breite: neu.breite), sofort: sofort)
        }
    }

    private func beginnen(_ neu: SchnittEingang) {
        let start = startStelle(filmMs: neu.filmMs, breite: neu.breite)
        lauf.name = "Schnitt"
        lauf.mittig = true
        verbinden()
        lauf.setze(mitte(start, filmMs: neu.filmMs, breite: neu.breite))
        var gesehen = neu
        gesehen.zeigerMs = start.zeigerMs
        gesehen.massstab = start.massstab
        hand.gesehen = gesehen
        if start != neu.soll { arbeit.zeige(start) }
    }

    /// Was die Finger bewegen, erfahren Spieler (gedrosselt) und Seite (am Ende).
    private func verbinden() {
        let arbeit = self.arbeit
        let hand = self.hand
        let lauf = self.lauf
        func springe(_ lauf: TimelineLauf) {
            let ms = Int(lauf.zeigerMs.rounded())
            if ms != arbeit.zeigerMs { arbeit.springen(zuMs: ms) }
            hand.gesehen?.zeigerMs = ms
        }
        lauf.beiBewegung = { [weak lauf] _ in
            guard let lauf else { return }
            if !hand.haelt {
                hand.haelt = true
                arbeit.spieler.ziehenBeginnt()
            }
            let jetzt = TimelineLauf.uhr
            guard jetzt - hand.gemeldet >= Self.springenAlleMs else { return }
            hand.gemeldet = jetzt
            springe(lauf)
        }
        lauf.beiEnde = { [weak lauf] in
            guard let lauf else { return }
            springe(lauf)
            let massstab = SchnittMassstab(punkteJeSekunde: lauf.ausschnitt.punkteJeSekunde)
            if massstab != arbeit.massstab { arbeit.massstab = massstab }
            hand.gesehen?.massstab = massstab
            if hand.haelt {
                hand.haelt = false
                arbeit.spieler.ziehenEndet()
            }
        }
    }

    // MARK: Finger

    private func bedienung(_ lage: TimelineLage) -> TimelineBedienung {
        TimelineBedienung(
            fasstAn: { griffUnter($0, lage) != nil },
            griff: { finger, ort in ziehen(finger, ort, lage) },
            tipp: { tippen($0, lage) })
    }

    private func finger(_ lage: TimelineLage) -> SchnittFinger {
        var gewaehlt: Kennung?
        if case .stueck(let teil) = arbeit.auswahl, arbeit.raus == nil { gewaehlt = teil }
        return SchnittFinger(ansicht: ansicht, lage: lage, ausschnitt: lauf.ausschnitt, gewaehlt: gewaehlt)
    }

    private func griffUnter(_ ort: CGPoint, _ lage: TimelineLage) -> SchnittGriff? {
        guard lauf.bereit else { return nil }
        let f = finger(lage)
        if let r = arbeit.raus {
            return f.rausGriff(x: Double(ort.x), y: Double(ort.y), vonMs: r.vonMs, bisMs: r.bisMs).map { .raus($0) }
        }
        return f.kante(x: Double(ort.x), y: Double(ort.y)).map { .kante($0) }
    }

    private func tippen(_ ort: CGPoint, _ lage: TimelineLage) {
        guard lauf.bereit, griffUnter(ort, lage) == nil else { return }
        switch finger(lage).tipp(x: Double(ort.x), y: Double(ort.y)) {
        case .waehlen(let ziel):
            waehle(ziel)
        case .zurueckholen(let stelle):
            zurueckholen(stelle)
        case .stelle(let ms):
            Haptik.gib(.auswahl)
            arbeit.springen(zuMs: ms)
        case .griff:
            break
        case .leer:
            // Auftrag SL: Ein Tipp ins Leere hebt die Wahl auf.
            if arbeit.auswahl != .nichts { waehle(nil) }
        }
    }

    /// Ein Tipp wählt (Kern `SchnittAuswahl.nachTipp`; nil = ins Leere). Bei einem Stück rückt die Timeline weich, bis beide Kanten mit
    /// Griff zu sehen sind (Kern `SchnittAusschnitt.passend`).
    private func waehle(_ ziel: SchnittAuswahl?) {
        Haptik.gib(.auswahl)
        arbeit.waehle(ziel)
        guard let breite = hand.gesehen?.breite,
              let neu = arbeit.passenderAusschnitt(breite: breite, rand: Double(Self.randAbstand)) else { return }
        arbeit.zeige(neu)
    }

    private func zurueckholen(_ s: SchnittStelle) {
        Haptik.gib(.leicht)
        let id = s.id
        arbeit.aendern { a, jetzt in
            guard let jetzige = a.stellen.first(where: { $0.id == id }) else { return nil }
            return a.zurueckholen(jetzige, jetzt: jetzt)
        }
    }

    // MARK: Kante und „Stelle raus“ ziehen

    private func ziehen(_ finger: TimelineFinger, _ ort: CGPoint, _ lage: TimelineLage) {
        hand.fingerX = Double(ort.x)
        switch finger {
        case .beginnt:
            guard let griff = griffUnter(ort, lage) else { return }
            greifen(griff)
        case .zieht:
            guard hand.griff != nil else { return }
            nachziehen()
            lauf.amRand(fingerX: hand.fingerX) { nachziehen() }
        case .endet, .abgebrochen:
            loslassen(gilt: finger == .endet)
        }
    }

    private func greifen(_ griff: SchnittGriff) {
        switch griff {
        case .kante(let seite):
            guard case .stueck(let teil) = arbeit.auswahl else { return }
            // Das Stück kann länger werden als der Film: Solange läuft die Timeline auch über seine Enden hinaus.
            lauf.setze(lauf.ausschnitt.mitLuft(TimelineLage.schnittLuft))
            lauf.ziehenBeginnt("Kante", fingerX: hand.fingerX)
            hand.startMs = lauf.ausschnitt.ms(beiX: hand.fingerX)
            arbeit.kanteBeginnt(teil: teil, seite: seite)
        case .raus(let seite):
            guard let r = arbeit.raus else { return }
            lauf.ziehenBeginnt("Griff", fingerX: hand.fingerX)
            hand.versatz = lauf.ausschnitt.x(ms: Double(seite == .anfang ? r.vonMs : r.bisMs)) - hand.fingerX
        }
        hand.griff = griff
    }

    /// Kante oder Griff folgen dem Finger; false = an der Grenze, weiter geht es nicht.
    @discardableResult
    private func nachziehen() -> Bool {
        switch hand.griff {
        case .kante?:
            let weg = lauf.ausschnitt.ms(beiX: hand.fingerX) - hand.startMs
            guard weg.isFinite else { return false }
            let bewegungMs = Int(weg.rounded())
            if arbeit.kanteZieht(bewegungMs: bewegungMs) { Haptik.gib(.auswahl) }
            return arbeit.kanteFolgt(bewegungMs: bewegungMs)
        case .raus(let seite)?:
            let stelle = lauf.ausschnitt.ms(beiX: hand.fingerX + hand.versatz)
            guard stelle.isFinite else { return false }
            let ms = Int(stelle.rounded())
            arbeit.rausGriff(anfang: seite == .anfang, ms: ms)
            return (seite == .anfang ? arbeit.raus?.vonMs : arbeit.raus?.bisMs) == ms
        case nil:
            return false
        }
    }

    private func loslassen(gilt: Bool) {
        guard let griff = hand.griff else { return }
        hand.griff = nil
        lauf.ziehenEndet()
        switch griff {
        case .kante:
            if let s = hand.gesehen {
                lauf.fahre(zu: mitte(s.soll, filmMs: s.filmMs, breite: s.breite), sofort: ohneBewegung || Bewegung.reduziert)
            }
            arbeit.kanteEndet(gilt: gilt)
        case .raus:
            arbeit.rausGriffEndet()
        }
    }
}

// MARK: - Ebenen
// Jede Ebene liest den Lauf selbst: Beim Schieben zeichnen sich nur diese neu.

/// Sieht als Einziger den Zeiger des Spielers (20-mal je Sekunde) und sagt der Timeline, wenn sich etwas geändert hat.
private struct SchnittWaechter: View {
    let arbeit: SchnittArbeit
    let lauf: TimelineLauf
    let filmMs: Int
    let breite: Double
    let abgleichen: (SchnittEingang) -> Void

    var body: some View {
        let eingang = SchnittEingang(arbeit: ObjectIdentifier(arbeit), filmMs: filmMs, breite: breite, zeigerMs: arbeit.zeigerMs,
                                     massstab: arbeit.massstab, laeuft: arbeit.spieler.laeuft)
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: eingang, initial: true) { _, neu in abgleichen(neu) }
            .onChange(of: lauf.bewegt) { _, bewegt in
                if !bewegt { abgleichen(eingang) }
            }
    }
}

private struct SchnittLinealEbene: View {
    let lauf: TimelineLauf
    let lage: TimelineLage
    let start: TimelineAusschnitt

    var body: some View {
        let a = lauf.bereit ? lauf.ausschnitt : start
        let ms = lauf.bereit ? lauf.zeigerMs : start.mitteMs
        Canvas { ctx, _ in
            let kapsel = TimelineMaler.kapsel(ctx, lage: lage, zeigerX: lage.breite / 2, ms: ms)
            TimelineMaler.lineal(ctx, lage: lage, a, kapsel: kapsel)
        }
        .accessibilityHidden(true)
    }
}

/// Der Zeiger mit seiner Zeit: fest in der Mitte.
private struct SchnittZeigerEbene: View {
    let lauf: TimelineLauf
    let lage: TimelineLage
    let start: TimelineAusschnitt

    var body: some View {
        let ms = lauf.bereit ? lauf.zeigerMs : start.mitteMs
        Canvas { ctx, _ in
            TimelineMaler.zeiger(ctx, lage: lage, x: lage.breite / 2, ms: ms)
        }
        .accessibilityHidden(true)
    }
}

/// Bilder, Nähte und Marken. Beim Schieben wandert die fertige Ebene nur; neu gebaut wird sie erst eine halbe Breite weiter oder beim
/// Vergrößern (Kern `TimelineLage.fenster`).
private struct SchnittFilmEbene: View {
    let lauf: TimelineLauf
    let lage: TimelineLage
    let start: TimelineAusschnitt
    let inhalt: SchnittInhalt
    let auswahl: SchnittAuswahl
    let bilder: FilmBilder?
    let bildBreite: Double

    var body: some View {
        let a = lauf.bereit ? lauf.ausschnitt : start
        let fest = lage.fenster(a)
        SchnittFilm(lage: fest.lage, ausschnitt: fest.ausschnitt, inhalt: inhalt, auswahl: auswahl, bilder: bilder,
                    bildBreite: bildBreite)
            .equatable()
            .offset(x: CGFloat(fest.ausschnitt.versatzPt - a.versatzPt))
            .frame(width: CGFloat(lage.breite), alignment: .topLeading)
            .accessibilityHidden(true)
    }
}

private struct SchnittFilm: View, Equatable {
    let lage: TimelineLage
    let ausschnitt: TimelineAusschnitt
    let inhalt: SchnittInhalt
    let auswahl: SchnittAuswahl
    let bilder: FilmBilder?
    let bildBreite: Double
    @Environment(\.displayScale) private var displayScale

    nonisolated static func == (a: SchnittFilm, b: SchnittFilm) -> Bool {
        a.lage == b.lage && a.ausschnitt == b.ausschnitt && a.inhalt == b.inhalt && a.auswahl == b.auswahl
            && a.bilder === b.bilder && a.bildBreite == b.bildBreite
    }

    var body: some View {
        let band = lage.reihen[0]
        ZStack(alignment: .topLeading) {
            ForEach(stellen) { b in
                FilmBildKachel(bild: b.bild, bilder: bilder, kante: CGFloat(band.hoehe) * displayScale)
                    .frame(width: CGFloat(max(ausschnitt.breite(vonMs: b.filmMs, bisMs: b.filmMs + b.dauerMs), 1)),
                           height: CGFloat(band.hoehe))
                    .clipped()
                    .offset(x: CGFloat(ausschnitt.x(ms: Double(b.filmMs))), y: CGFloat(band.y))
            }
            Canvas { ctx, _ in
                SchnittMaler.stuecke(ctx, lage: lage, ausschnitt, inhalt)
                SchnittMaler.marken(ctx, lage: lage, ausschnitt, inhalt, auswahl)
                SchnittMaler.naehte(ctx, lage: lage, ausschnitt, inhalt, auswahl)
            }
        }
        .frame(width: CGFloat(lage.breite), height: CGFloat(TimelineLage.schnittHoehe(bildHoehe: band.hoehe)), alignment: .topLeading)
    }

    /// Die Vorschaubilder in diesem Fenster.
    private var stellen: [FilmBildStelle] {
        let abstand = SchnittMassstab(punkteJeSekunde: ausschnitt.punkteJeSekunde).bildAbstandMs(bildBreite: bildBreite)
        return inhalt.film.bildStellen(abstandMs: abstand).filter {
            Double($0.filmMs + $0.dauerMs) >= ausschnitt.sichtbarVonMs && Double($0.filmMs) <= ausschnitt.sichtbarBisMs
        }
    }
}

/// Das gewählte Stück mit seinen zwei Griffen oder die Strecke von „Stelle raus“. Wird eine Kante gezogen, folgt der Rahmen ihr
/// (losgelassen ändert sich der Film).
private struct SchnittGriffEbene: View {
    let arbeit: SchnittArbeit
    let lauf: TimelineLauf
    let lage: TimelineLage
    let start: TimelineAusschnitt
    let stuecke: [SchnittAnsichtStueck]

    var body: some View {
        let a = lauf.bereit ? lauf.ausschnitt : start
        let raus = arbeit.raus
        let rahmen = raus == nil ? gewaehlt : nil
        Canvas { ctx, _ in
            if let raus { SchnittMaler.raus(ctx, lage: lage, a, vonMs: raus.vonMs, bisMs: raus.bisMs) }
            if let rahmen { SchnittMaler.rahmen(ctx, lage: lage, a, vonMs: rahmen.vonMs, bisMs: rahmen.bisMs) }
        }
        .accessibilityHidden(true)
    }

    private var gewaehlt: TimelineSpanne? {
        guard case .stueck(let teil) = arbeit.auswahl, let s = stuecke.first(where: { $0.teilId == teil }) else { return nil }
        var spanne = TimelineSpanne(vonMs: s.filmVonMs, bisMs: s.filmBisMs)
        if let zug = arbeit.zug, zug.teil == teil {
            switch zug.seite {
            case .anfang: spanne.vonMs -= zug.umMs
            case .ende: spanne.bisMs += zug.umMs
            }
        }
        return spanne
    }
}

/// Zeichnet die Teile, die nur der Schnitt hat.
@MainActor
private enum SchnittMaler {
    private static func symbol(_ ctx: GraphicsContext, _ name: String, _ schrift: Font, _ farbe: Color) -> GraphicsContext.ResolvedText {
        ctx.resolve(Text(Image(systemName: name)).font(schrift).foregroundStyle(farbe))
    }

    /// Eine feine Linie am Anfang jedes Stücks; gestrichelt umrandet, wo die Aufnahme fehlt.
    static func stuecke(_ ctx: GraphicsContext, lage: TimelineLage, _ a: TimelineAusschnitt, _ inhalt: SchnittInhalt) {
        let band = lage.reihen[0]
        for s in inhalt.stuecke {
            let von = a.x(ms: Double(s.filmVonMs))
            let bis = a.x(ms: Double(s.filmBisMs))
            guard bis >= 0, von <= lage.breite else { continue }
            if inhalt.fehlt.contains(s.teilId) {
                // Nur so breit, wie das Fenster reicht: Ein langes Stück hätte sonst Tausende Striche.
                let links = max(von, -10)
                let r = CGRect(x: links, y: band.y, width: max(min(bis, lage.breite + 10) - links, 1), height: band.hoehe)
                let innen = r.insetBy(dx: Mass.gestrichelt / 2, dy: Mass.gestrichelt / 2)
                ctx.stroke(Path(innen), with: .color(Farbe.nebentext.wert),
                           style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strich, Mass.strichLuecke]))
            }
            ctx.fill(Path(CGRect(x: von, y: band.y, width: 1, height: band.hoehe)), with: .color(Farbe.hintergrund.wert))
        }
    }

    /// Die Schnittstellen: ein kleiner Kreis mit dem Zeichen des Übergangs, mitten auf der Naht.
    static func naehte(_ ctx: GraphicsContext, lage: TimelineLage, _ a: TimelineAusschnitt, _ inhalt: SchnittInhalt,
                       _ auswahl: SchnittAuswahl) {
        let band = lage.reihen[0]
        let halb = SchnittTreffer.naht / 2
        for n in inhalt.naehte {
            let x = a.x(ms: Double(n.filmMs))
            guard x >= -halb, x <= lage.breite + halb else { continue }
            let gewaehlt = auswahl == .schnittstelle(n.teilId)
            let mitte = CGPoint(x: x, y: band.y + band.hoehe / 2)
            let kreis = CGRect(x: x - halb, y: band.y + band.hoehe / 2 - halb, width: 2 * halb, height: 2 * halb)
            ctx.fill(Path(ellipseIn: kreis), with: .color(gewaehlt ? Farbe.akzent.wert : Farbe.karte.wert))
            ctx.stroke(Path(ellipseIn: kreis), with: .color(Farbe.kartenKante.wert), lineWidth: Mass.haarlinie)
            let zeichen = symbol(ctx, n.art.symbol, Schrift.plakette.font, gewaehlt ? Farbe.aufAkzent.wert : Farbe.text.wert)
            ctx.draw(zeichen, at: mitte, anchor: .center)
        }
    }

    /// Unter den Bildern: die Pausen (raus: eine kurze gestrichelte Marke; bleibt: so lang wie sie ist) und die Stellen, die man selbst
    /// herausgenommen hat.
    static func marken(_ ctx: GraphicsContext, lage: TimelineLage, _ a: TimelineAusschnitt, _ inhalt: SchnittInhalt,
                       _ auswahl: SchnittAuswahl) {
        let mitte = lage.reihen[0].ende + TimelineLage.schnittMarken / 2
        for p in inhalt.pausen {
            let m = SchnittFinger.marke(p, a)
            guard m.x + m.breite >= 0, m.x <= lage.breite else { continue }
            let gewaehlt = auswahl == .pause(teil: p.teilId, drehVonMs: p.drehVonMs)
            let farbe = GraphicsContext.Shading.color(gewaehlt ? Farbe.akzent.wert : Farbe.nebentext.wert)
            let r = CGRect(x: m.x, y: mitte - TimelineLage.schnittMarke / 2, width: m.breite, height: TimelineLage.schnittMarke)
            if p.raus {
                let innen = r.insetBy(dx: Mass.gestrichelt / 2, dy: Mass.gestrichelt / 2)
                ctx.stroke(Rundung.rund(innen.height / 2).path(in: innen), with: farbe,
                           style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strichLuecke, Mass.strichLuecke]))
            } else {
                ctx.fill(Rundung.rund(r.height / 2).path(in: r), with: farbe)
            }
        }
        for s in inhalt.stellen where !s.gestrichelt {
            let x = a.x(ms: Double(s.filmMs))
            guard x >= -TimelineLage.tippBreite, x <= lage.breite + TimelineLage.tippBreite else { continue }
            ctx.draw(symbol(ctx, "scissors", Schrift.plakette.font, Farbe.nebentext.wert), at: CGPoint(x: x, y: mitte), anchor: .center)
        }
    }

    static func rahmen(_ ctx: GraphicsContext, lage: TimelineLage, _ a: TimelineAusschnitt, vonMs: Int, bisMs: Int) {
        let band = lage.reihen[0]
        let griff = SchnittTreffer.griff
        let links = a.x(ms: Double(vonMs)) - griff
        let rechts = max(a.x(ms: Double(bisMs)) + griff, links + 2 * griff)
        guard rechts >= 0, links <= lage.breite else { return }
        let r = CGRect(x: links, y: band.y, width: rechts - links, height: band.hoehe)
        let akzent = GraphicsContext.Shading.color(Farbe.akzent.wert)
        let innen = r.insetBy(dx: Mass.auswahlRahmen / 2, dy: Mass.auswahlRahmen / 2)
        ctx.stroke(Rundung.rund(Radius.vorschau).path(in: innen), with: akzent, lineWidth: Mass.auswahlRahmen)
        let vorn = CGRect(x: links, y: band.y, width: griff, height: band.hoehe)
        let hinten = CGRect(x: rechts - griff, y: band.y, width: griff, height: band.hoehe)
        ctx.fill(Rundung.ungleich(obenLinks: Radius.vorschau, untenLinks: Radius.vorschau).path(in: vorn), with: akzent)
        ctx.fill(Rundung.ungleich(untenRechts: Radius.vorschau, obenRechts: Radius.vorschau).path(in: hinten), with: akzent)
        let nachLinks = symbol(ctx, "chevron.compact.left", Schrift.beschriftung.font, Farbe.aufAkzent.wert)
        let nachRechts = symbol(ctx, "chevron.compact.right", Schrift.beschriftung.font, Farbe.aufAkzent.wert)
        ctx.draw(nachLinks, at: CGPoint(x: vorn.midX, y: vorn.midY), anchor: .center)
        ctx.draw(nachRechts, at: CGPoint(x: hinten.midX, y: hinten.midY), anchor: .center)
    }

    /// „Stelle raus“: die Strecke, die herausgeht, und ihre zwei Griffe.
    static func raus(_ ctx: GraphicsContext, lage: TimelineLage, _ a: TimelineAusschnitt, vonMs: Int, bisMs: Int) {
        let band = lage.reihen[0]
        let von = a.x(ms: Double(vonMs))
        let bis = a.x(ms: Double(bisMs))
        let flaeche = CGRect(x: von, y: band.y, width: max(bis - von, 1), height: band.hoehe)
        ctx.fill(Path(flaeche), with: .color(Farbe.akzent.wert.opacity(Mass.schnittRausGrund)))
        let breite = SchnittTreffer.griff / 2
        for x in [von, bis] {
            let r = CGRect(x: x - breite / 2, y: band.y, width: breite, height: band.hoehe)
            ctx.fill(Rundung.rund(r.width / 2).path(in: r), with: .color(Farbe.akzent.wert))
        }
    }
}

extension Mass {
    /// „Stelle raus“: Deckkraft über den Bildern, die herausgehen.
    static let schnittRausGrund: Double = 0.35
}

// MARK: - Vorlesen

/// Für VoiceOver (und den Rundgang): Zeiger, Stücke, Schnittstellen, Marken und Griffe als eigene Elemente. Sie folgen der Ansicht,
/// sobald sie steht, nicht jedem Bild der Bewegung.
private struct SchnittVorlesen: View {
    let arbeit: SchnittArbeit
    let lauf: TimelineLauf
    let lage: TimelineLage
    let start: TimelineAusschnitt
    let ansicht: SchnittAnsicht
    let inhalt: SchnittInhalt
    let waehle: (SchnittAuswahl) -> Void
    let zurueckholen: (SchnittStelle) -> Void

    var body: some View {
        let a = lauf.bereit ? lauf.stand : start
        let f = SchnittFinger(ansicht: ansicht, lage: lage, ausschnitt: a, gewaehlt: gewaehlt)
        ZStack(alignment: .topLeading) {
            // Zuunterst: Ein Stück in der Mitte bleibt antippbar.
            SchnittZeigerElement(arbeit: arbeit, flaeche: lage.zeigerFlaeche(x: lage.breite / 2))
            stuecke(f)
            naehte(f)
            pausen(f)
            stellen(f)
            if let r = arbeit.raus {
                rausGriff(anfang: true, r, a)
                rausGriff(anfang: false, r, a)
            } else if let gewaehlt {
                kante(teil: gewaehlt, seite: .anfang, f)
                kante(teil: gewaehlt, seite: .ende, f)
            }
        }
        .frame(width: CGFloat(lage.breite), alignment: .topLeading)
    }

    private var gewaehlt: Kennung? {
        guard case .stueck(let teil) = arbeit.auswahl, arbeit.raus == nil else { return nil }
        return teil
    }

    private func imBild(_ r: BildRechteck) -> Bool { r.x + r.breite > 0 && r.x < lage.breite }

    private func stuecke(_ f: SchnittFinger) -> some View {
        ForEach(Array(inhalt.stuecke.enumerated()), id: \.element.teilId) { stelle in
            if let r = f.flaeche(.stueck(stelle.offset)) {
                let s = stelle.element
                SchnittElement(flaeche: r)
                    .accessibilityLabel(s.name)
                    .accessibilityValue(inhalt.fehlt.contains(s.teilId) ? SchneidenInhalt.fehltWort : s.zeile)
                    .accessibilityAddTraits(merkmale(arbeit.auswahl == .stueck(s.teilId)))
                    .accessibilityAction { waehle(.stueck(s.teilId)) }
                    .accessibilityIdentifier(Bedienkennung.schneiden("stueck_" + String(stelle.offset)))
            }
        }
    }

    private func naehte(_ f: SchnittFinger) -> some View {
        ForEach(Array(inhalt.naehte.enumerated()), id: \.element.teilId) { stelle in
            if let r = f.flaeche(.naht(stelle.offset)) {
                let n = stelle.element
                SchnittElement(flaeche: r)
                    .accessibilityLabel(SchnittText.naht(n.art))
                    .accessibilityAddTraits(merkmale(arbeit.auswahl == .schnittstelle(n.teilId)))
                    .accessibilityAction { waehle(.schnittstelle(n.teilId)) }
                    .accessibilityIdentifier(Bedienkennung.schneiden("naht_" + String(stelle.offset)))
            }
        }
    }

    private func pausen(_ f: SchnittFinger) -> some View {
        ForEach(Array(inhalt.pausen.enumerated()), id: \.element.id) { stelle in
            let p = stelle.element
            let r = f.flaeche(p)
            let ziel = SchnittAuswahl.pause(teil: p.teilId, drehVonMs: p.drehVonMs)
            if imBild(r) {
                SchnittElement(flaeche: r)
                    .accessibilityLabel(SchnittText.pauseVorlesen(raus: p.raus, ms: p.dauerMs))
                    .accessibilityAddTraits(merkmale(arbeit.auswahl == ziel))
                    .accessibilityAction { waehle(ziel) }
                    .accessibilityIdentifier(Bedienkennung.schneiden("pause_" + String(stelle.offset)))
            }
        }
    }

    private func stellen(_ f: SchnittFinger) -> some View {
        ForEach(Array(inhalt.stellen.enumerated()), id: \.element.id) { stelle in
            let s = stelle.element
            let r = f.flaeche(s)
            if !s.gestrichelt, imBild(r) {
                SchnittElement(flaeche: r)
                    .accessibilityLabel(SchnittText.stelleVorlesen(ms: s.dauerMs))
                    .accessibilityHint(SchnittText.zurueckholen)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { zurueckholen(s) }
                    .accessibilityIdentifier(Bedienkennung.schneiden("stelle_" + String(stelle.offset)))
            }
        }
    }

    @ViewBuilder
    private func kante(teil: Kennung, seite: RandSeite, _ f: SchnittFinger) -> some View {
        if let r = f.flaeche(.griff(seite)) {
            SchnittElement(flaeche: r)
                .accessibilityLabel(seite == .anfang ? SchnittText.griffAnfang : SchnittText.griffEnde)
                .accessibilityAdjustableAction { richtung in
                    let schritt = richtung == .increment ? SchnittText.schrittMs : -SchnittText.schrittMs
                    arbeit.aendern { a, jetzt in a.kante(teil: teil, seite: seite, umMs: schritt, jetzt: jetzt) }
                }
                .accessibilityIdentifier(Bedienkennung.schneiden(seite == .anfang ? "kante_anfang" : "kante_ende"))
        }
    }

    private func rausGriff(anfang: Bool, _ r: RausGriffe, _ a: TimelineAusschnitt) -> some View {
        let ms = anfang ? r.vonMs : r.bisMs
        let band = lage.reihen[0]
        let flaeche = BildRechteck(x: a.x(ms: Double(ms)) - TimelineLage.tippBreite / 2, y: band.y,
                                   breite: TimelineLage.tippBreite, hoehe: band.hoehe)
        return SchnittElement(flaeche: flaeche)
            .accessibilityLabel(anfang ? SchnittText.griffAnfang : SchnittText.griffEnde)
            .accessibilityValue(DauerText.uhr(ms: ms))
            .accessibilityAdjustableAction { richtung in
                let schritt = richtung == .increment ? SchnittText.schrittMs : -SchnittText.schrittMs
                arbeit.rausGriff(anfang: anfang, ms: ms + schritt)
                arbeit.rausGriffEndet()
            }
            .accessibilityIdentifier(Bedienkennung.schneiden(anfang ? "raus_griff_anfang" : "raus_griff_ende"))
    }

    private func merkmale(_ gewaehlt: Bool) -> AccessibilityTraits {
        gewaehlt ? [.isButton, .isSelected] : .isButton
    }
}

/// Eine unsichtbare Fläche, die vorgelesen wird.
private struct SchnittElement: View {
    let flaeche: BildRechteck

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .frame(width: CGFloat(flaeche.breite), height: CGFloat(flaeche.hoehe))
            .offset(x: CGFloat(flaeche.x), y: CGFloat(flaeche.y))
            .accessibilityElement()
    }
}

/// Der Zeiger liest die Zeit selbst: Beim Abspielen ändert sich nur er, nicht alle Elemente daneben.
private struct SchnittZeigerElement: View {
    let arbeit: SchnittArbeit
    let flaeche: BildRechteck

    var body: some View {
        SchnittElement(flaeche: flaeche)
            .accessibilityLabel(SchnittText.zeiger)
            .accessibilityValue(DauerText.uhr(ms: arbeit.zeigerMs))
            .accessibilityAdjustableAction { richtung in
                let schritt = richtung == .increment ? SchnittText.zeigerSchrittMs : -SchnittText.zeigerSchrittMs
                arbeit.springen(zuMs: arbeit.zeigerMs + schritt)
            }
            .accessibilityIdentifier(Bedienkennung.schneiden("zeiger"))
    }
}

/// Ein Bild aus einer Datei (Kern `SchnittBild`), gelesen von `FilmBilder`. Solange es lädt (oder ohne Datei), die ruhige Fläche;
/// kommt ein neues Bild, bleibt das alte stehen, bis das neue da ist (kein Flackern beim Ziehen).
struct FilmBildKachel: View {
    let bild: SchnittBild?
    let bilder: FilmBilder?
    /// Die längere Seite in Pixeln.
    let kante: CGFloat
    /// Genau an der Stelle (Bild an der Kante) statt in der Nähe.
    var genau = false

    @State private var geladen: FilmBildDaten?

    /// Beim Ziehen kommen viele Wünsche hintereinander: erst lesen, wenn der Finger so lange an einer Stelle bleibt.
    private static let ruheMs = 60

    var body: some View {
        ZStack {
            // Genau (über dem Film): durchsichtig, bis das Bild da ist; sonst die ruhige Fläche.
            if genau { Color.clear } else { Farbe.vorschau.wert }
            if let daten = geladen ?? bild.flatMap({ bilder?.beispiele[$0.dateiname] }) {
                Image(decorative: daten.bild, scale: 1)
                    .resizable()
                    .scaledToFill()
            }
        }
        .clipped()
        .task(id: bild) {
            guard let bild, let bilder else {
                geladen = nil
                return
            }
            if genau {
                try? await Task.sleep(for: .milliseconds(Self.ruheMs))
                if Task.isCancelled { return }
            }
            let neu = await bilder.bild(bild, kante: kante, genau: genau)
            if !Task.isCancelled, let neu { geladen = neu }
        }
    }
}
