import SwiftUI
import DrehKern

// Auftrag FP2: die Timeline der Film-Seite im Dreh, aus denselben Bausteinen wie die Schnitt-Timeline (`ZeitAchse`,
// `ZeitLeistenGesten`, `ZeitLeistenBilder`, `ZeitLeistenKanten`, `ZeitLeistenZeiger`): Der Zeiger steht fest in der Mitte, ein Finger
// schiebt, zwei Finger vergrößern (der Maßstab gilt auch im Schnitt), gedrehte Stücke zeigen ihr Bild. Ohne Plan: eine Zeile mit den
// Stücken; antippen wählt, gedrückt halten und ziehen verschiebt. Sie rechnet nichts: Lage, Zeiger und Bilder kommen aus dem Kern
// (`FilmReihe`, `FilmSeite.drehFilm`), wohin ein gezogenes Stück fällt, entscheidet der Kern beim Loslassen (`FilmLosReihe.zielStelle`).
//
// Nachtrag FP2 (ruhiger): Offenes ist eine zarte Fläche, Gedrehtes hat Bild und Farbe. Mit Plan: das Kapitel als schmale Zeile darüber,
// die Szenen, darunter die Abschnitte nur der gewählten Szene (Regel im Kern). Die Auswahl ist ein Rahmen über den ganzen gewählten
// Bereich mit einem Griff an jedem Ende; ein Zeiger. Die Beschriftungen liegen über dem Zeiger und werden nie durchgestrichen; ist ein
// Stück zu schmal, steht nur die Nummer da.

/// Ein Stück wird gezogen: welches und wie weit (Punkte).
struct StueckZug: Equatable {
    let id: Kennung
    var um: CGFloat
}

struct DrehTimeline: View {
    let reihe: FilmReihe
    let massstab: SchnittMassstab
    /// Die gedrehten Stücke als Film für die Bilder (Kern `FilmSeite.drehFilm`); nil = keine Bilder.
    var bildFilm: Film? = nil
    var bilder: FilmBilder? = nil
    /// Ohne Plan: Stücke lassen sich gedrückt halten und ziehen.
    var ziehbar = false
    /// Während der Aufnahme: die Auswahl ruhig zurückgenommen, die Griffe ruhen.
    var zurueck = false
    let aktionen: FilmSeitenAktionen
    /// Nur für die Bilder: dieses Stück wird gerade gezogen.
    var zugVorgabe: StueckZug? = nil

    @State private var zug: StueckZug?
    /// Wo der gezogene Griff beim Anfassen stand; nil = keiner.
    @State private var griffAnfangMs: Int?
    /// Auftrag SL: die gemessene Breite und ob der Start-Maßstab schon gesetzt ist (einmal, sobald es einen Film gibt).
    @State private var gemesseneBreite: CGFloat = 0
    @State private var startGesetzt = false

    /// So lange hält man ein Stück, bevor es sich ziehen lässt.
    static let haltenSekunden = 0.35
    /// So weit laufen die Ränder weich aus.
    static let weich: CGFloat = 28

    private var aktuellerZug: StueckZug? { zug ?? zugVorgabe }

    var body: some View {
        GeometryReader { geo in
            inhalt(breite: geo.size.width, hoehe: geo.size.height)
        }
        .zeitLeistenGesten(
            massstab: massstab, zeigerMs: reihe.zeigerMs, gesperrt: zug != nil || griffAnfangMs != nil,
            springen: { aktionen.zeiger($0) }, zoomen: { aktionen.massstab($0) })
        .accessibilityElement(children: .contain)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { breite in
            gemesseneBreite = breite
            startMassstab()
        })
        .onChange(of: reihe.gesamtMs) { startMassstab() }
    }

    /// Auftrag SL: Zu Beginn zeigt die Timeline möglichst viel vom Film (Kern `SchnittMassstab.start`); danach zoomt nur der Nutzer.
    private func startMassstab() {
        guard !startGesetzt, gemesseneBreite > 0, reihe.gesamtMs > 0 else { return }
        startGesetzt = true
        let neu = SchnittMassstab.start(gemerkt: massstab, filmMs: reihe.gesamtMs, zeigerMs: reihe.zeigerMs,
                                        breite: Double(gemesseneBreite), rand: Double(Self.weich))
        if neu != massstab { aktionen.massstab(neu) }
    }

    private func inhalt(breite: CGFloat, hoehe: CGFloat) -> some View {
        let achse = ZeitAchse(massstab: massstab, zeigerMs: reihe.zeigerMs, breite: breite)
        let bereich = achse.sichtbar(rand: Mass.tippMin)
        let hoehen = Self.zeilenHoehen(reihe.zeilen, hoehe: hoehe)
        let zeilen = Array(reihe.zeilen.enumerated())
        // Der Rahmen der Auswahl reicht über Szenen und Abschnitte, nicht über die schmale Kapitel-Zeile.
        let kapitelOben = reihe.zeilen.first?.first?.ebene == .kapitel
        let rahmenOben = kapitelOben ? (hoehen.first ?? 0) + Abstand.klein : 0
        return ZStack(alignment: .topLeading) {
            // 1. Die Flächen (mit Bildern), antippen und ziehen.
            VStack(alignment: .leading, spacing: Abstand.klein) {
                ForEach(zeilen, id: \.offset) { nummer, zeile in
                    let h = hoehen[nummer]
                    let mitBild = zeile.first?.ebene == .szene && bildFilm != nil
                    ZStack(alignment: .topLeading) {
                        if mitBild, let bildFilm {
                            ZeitLeistenBilder(film: bildFilm, bilder: bilder, achse: achse, bereich: bereich, hoehe: h)
                        }
                        ForEach(sichtbar(zeile, bereich), id: \.id) { s in
                            flaeche(s, achse: achse, hoehe: h, mitBild: mitBild)
                        }
                    }
                    .frame(width: breite, height: h, alignment: .topLeading)
                    .zIndex(zeile.contains { $0.id == aktuellerZug?.id } ? 1 : 0)
                }
            }
            // Auftrag SL: „Neu“ am Ende der Reihe, wie ein leeres Stück (ohne Plan, Kern `FilmReihe.neu`).
            if reihe.neu {
                neuFlaeche(achse: achse, hoehe: hoehen.first ?? hoehe)
            }
            // 2. Die Auswahl: ein Rahmen über den ganzen gewählten Bereich, ein Griff an jedem Ende.
            if let von = reihe.spanneVonMs, let bis = reihe.spanneBisMs {
                auswahl(von: von, bis: bis, achse: achse, oben: rahmenOben, hoehe: hoehe - rahmenOben)
            }
            // 3. Ein Zeiger.
            ZeitLeistenZeiger(zeigerMs: reihe.zeigerMs, breite: breite, hoehe: hoehe, farbe: Farbe.text.wert,
                              kennung: Bedienkennung.film("zeiger"), springen: { aktionen.zeiger($0) })
            // 4. Die Beschriftungen über dem Zeiger: nie durchgestrichen.
            VStack(alignment: .leading, spacing: Abstand.klein) {
                ForEach(zeilen, id: \.offset) { nummer, zeile in
                    let h = hoehen[nummer]
                    ZStack(alignment: .topLeading) {
                        ForEach(sichtbar(zeile, bereich), id: \.id) { s in
                            beschriftung(s, achse: achse, hoehe: h)
                        }
                    }
                    .frame(width: breite, height: h, alignment: .topLeading)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .frame(width: breite, height: hoehe, alignment: .topLeading)
        .clipped()
        .mask(ZeitLeistenKanten(weich: Self.weich))
    }

    private func sichtbar(_ zeile: [FilmReiheStueck], _ bereich: ClosedRange<Int>) -> [FilmReiheStueck] {
        zeile.filter { $0.bisMs >= bereich.lowerBound && $0.vonMs <= bereich.upperBound }
    }

    /// Die Höhen der Zeilen: das Kapitel schmal, die Szenen am größten, die Abschnitte etwas kleiner.
    static func zeilenHoehen(_ zeilen: [[FilmReiheStueck]], hoehe: CGFloat) -> [CGFloat] {
        guard !zeilen.isEmpty else { return [] }
        let ebenen = zeilen.map { $0.first?.ebene }
        let luecken = CGFloat(zeilen.count - 1) * Abstand.klein
        let fest = CGFloat(ebenen.filter { $0 == .kapitel }.count) * Mass.filmKapitelZeile
        let gewichte: [CGFloat] = ebenen.map { ebene in
            if ebene == .kapitel { return 0 }
            return ebene == .abschnitt ? Mass.filmAbschnittAnteil : 1
        }
        let summe = gewichte.reduce(0, +)
        let rest = max(0, hoehe - luecken - fest)
        return zip(ebenen, gewichte).map { ebene, gewicht in
            if ebene == .kapitel { return Mass.filmKapitelZeile }
            return max(Mass.filmZeileMin, summe > 0 ? rest * gewicht / summe : rest)
        }
    }

    // MARK: Stücke

    private func breite(_ s: FilmReiheStueck, _ achse: ZeitAchse) -> CGFloat {
        max(2, achse.w(s.bisMs - s.vonMs) - 2)
    }

    private func versatz(_ s: FilmReiheStueck, _ achse: ZeitAchse) -> CGFloat {
        achse.x(s.vonMs) + (aktuellerZug?.id == s.id ? aktuellerZug?.um ?? 0 : 0)
    }

    /// Eine Fläche: gedreht = in der Farbe des Kapitels (über seinem Bild durchscheinend), offen = zart mit gestricheltem Rand
    /// (Auftrag SL: ruhig, aber klar erkennbar; wie „fehlt“ in der Schnitt-Timeline). Ohne Plan trägt das gewählte Stück den Rahmen
    /// der Auswahl; mit Plan liegt er über dem ganzen Bereich (`auswahl`).
    private func flaeche(_ s: FilmReiheStueck, achse: ZeitAchse, hoehe: CGFloat, mitBild: Bool) -> some View {
        let gezogen = aktuellerZug?.id == s.id
        let form = Rundung.rund(Radius.plakette)
        let farbe = KapitelFarbe.fuellung(s.farbe, ebene: s.ebene)
        let ohneSpanne = reihe.spanneVonMs == nil
        return ZStack {
            if s.gedreht {
                form.fill(farbe.opacity(mitBild ? Mass.filmFarbeUeberBild : 1))
            } else {
                form.fill(farbe.opacity(Mass.filmOffenZart))
                form.strokeBorder(Farbe.nebentext.wert.opacity(Mass.filmOffenRand),
                                  style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strich, Mass.strichLuecke]))
            }
            if ohneSpanne && (s.gewaehlt || gezogen) {
                form.strokeBorder(Farbe.akzent.wert.opacity(zurueck ? Mass.filmZurueck : 1), lineWidth: Mass.auswahlRahmen)
            }
        }
        .frame(width: breite(s, achse), height: hoehe)
        .contentShape(Rectangle())
        .scaleEffect(gezogen ? 1.06 : 1)
        .shadow(color: .black.opacity(gezogen ? 0.5 : 0), radius: gezogen ? 8 : 0)
        .offset(x: versatz(s, achse))
        .zIndex(gezogen ? 1 : 0)
        .onTapGesture {
            Haptik.gib(.auswahl)
            aktionen.antippen(s.id)
        }
        .highPriorityGesture(stueckZiehen(s), including: ziehbar ? .all : .subviews)
        .accessibilityElement()
        .accessibilityLabel(s.name + (s.gedreht ? ", gedreht" : ", offen"))
        .accessibilityAddTraits(s.gewaehlt ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { aktionen.antippen(s.id) }
        .accessibilityIdentifier(Bedienkennung.film("stueck"))
    }

    /// Auftrag SL: „Neu“ steht hinter dem letzten Stück wie ein leeres Stück: gestrichelt, mit Plus. Gewählt (die nächste Aufnahme
    /// kommt ans Ende) trägt es den Rahmen der Auswahl wie ein Stück. Ein Tipp: zurück zur Kamera, das nächste Stück kommt ans Ende.
    private func neuFlaeche(achse: ZeitAchse, hoehe: CGFloat) -> some View {
        let form = Rundung.rund(Radius.plakette)
        let gewaehlt = reihe.neuGewaehlt
        return Taste(haptik: .auswahl, aktion: aktionen.neu) {
            Label("Neu", systemImage: "plus")
                .font(Schrift.plakette.font)
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .frame(width: Mass.filmNeuBreite, height: hoehe)
                .background(form.fill(Farbe.nebentext.wert.opacity(Mass.filmOffenZart)))
                .overlay(
                    form.strokeBorder(
                        gewaehlt ? Farbe.akzent.wert : Farbe.nebentext.wert,
                        style: StrokeStyle(lineWidth: gewaehlt ? Mass.auswahlRahmen : Mass.gestrichelt,
                                           dash: gewaehlt ? [] : [Mass.strich, Mass.strichLuecke])))
                .contentShape(Rectangle())
        }
        .offset(x: achse.x(reihe.gesamtMs) + Abstand.winzig)
        .accessibilityLabel("Neues Stück")
        .accessibilityAddTraits(gewaehlt ? .isSelected : [])
        .accessibilityIdentifier(Bedienkennung.film("neu"))
    }

    /// Die Beschriftung: der Name, wenn er Platz hat, sonst die Nummer; ist auch die zu breit, nichts.
    @ViewBuilder
    private func beschriftung(_ s: FilmReiheStueck, achse: ZeitAchse, hoehe: CGFloat) -> some View {
        let b = breite(s, achse)
        if b >= Mass.filmNummerAb {
            let kapitel = s.ebene == .kapitel
            Text(b > Mass.filmNameAb ? s.name : s.kurz)
                .font(Schrift.plakette.font)
                .foregroundStyle(kapitel ? Farbe.nebentext.wert : Farbe.text.wert)
                .lineLimit(1)
                .padding(.horizontal, kapitel ? Abstand.winzig : Abstand.klein)
                .padding(.vertical, kapitel ? 0 : Abstand.winzig)
                .background(kapitel ? Color.clear : Farbe.hintergrund.wert.opacity(Mass.filmSchildGrund), in: Capsule())
                .frame(maxWidth: b, maxHeight: hoehe, alignment: kapitel ? .leading : .bottomLeading)
                .padding(kapitel ? 0 : Abstand.winzig)
                .frame(width: b, height: hoehe, alignment: kapitel ? .leading : .bottomLeading)
                .offset(x: versatz(s, achse))
        }
    }

    /// Ohne Plan: gedrückt halten, dann ziehen; losgelassen sagt die Seite, wie weit (der Kern entscheidet die neue Stelle).
    private func stueckZiehen(_ s: FilmReiheStueck) -> some Gesture {
        LongPressGesture(minimumDuration: Self.haltenSekunden)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .onChanged { wert in
                switch wert {
                case .first(true):
                    if zug == nil {
                        Haptik.gib(.mittel)
                        zug = StueckZug(id: s.id, um: 0)
                    }
                case .second(true, let ziehen):
                    if zug == nil { Haptik.gib(.mittel) }
                    zug = StueckZug(id: s.id, um: ziehen?.translation.width ?? 0)
                default:
                    break
                }
            }
            .onEnded { wert in
                zug = nil
                guard case .second(true, let ziehen?) = wert else { return }
                aktionen.verschieben(s.id, massstab.ms(punkte: Double(ziehen.translation.width)))
            }
    }

    // MARK: Auswahl

    /// Der Rahmen über dem gewählten Bereich, an jedem Ende ein Griff zum Ziehen (Tippfläche aus dem Kern, `griffZonen`).
    private func auswahl(von: Int, bis: Int, achse: ZeitAchse, oben: CGFloat, hoehe: CGFloat) -> some View {
        let links = achse.x(von)
        let rechts = achse.x(bis)
        let farbe = Farbe.akzent.wert.opacity(zurueck ? Mass.filmZurueck : 1)
        return ZStack(alignment: .topLeading) {
            Rundung.rund(Radius.plakette)
                .strokeBorder(farbe, lineWidth: Mass.auswahlRahmen)
                .frame(width: max(Mass.auswahlRahmen * 2, rechts - links), height: hoehe)
                .offset(x: links)
                .allowsHitTesting(false)
            if !zurueck {
                let zonen = griffZonen(links: links, rechts: rechts, achse: achse)
                griff(.von, ms: von, x: links, zone: zonen.anfang, hoehe: hoehe)
                griff(.bis, ms: bis, x: rechts, zone: zonen.ende, hoehe: hoehe)
            }
        }
        .offset(y: oben)
    }

    /// Auftrag AS (Rundgang Build 17, Foto 012): wo die Griffe Tipps annehmen, nach derselben Regel wie im Schnitt (Kern
    /// `SchnittTreffer`). Vorher nahm jeder Griff 44 pt um seine Kante an und lag über einem schmalen Randstück der Spanne: Der Tipp
    /// darauf traf den Griff, die Spanne wurde nicht kleiner. Der Griff reicht über alle Zeilen unter dem Kapitel; seine Fläche ist
    /// darum die Schnittmenge der Zonen dieser Zeilen (so deckt er in keiner Zeile ein schmales Stück zu).
    private func griffZonen(links: CGFloat, rechts: CGFloat, achse: ZeitAchse)
        -> (anfang: ClosedRange<CGFloat>, ende: ClosedRange<CGFloat>) {
        let spanne = Double(links)...Double(max(links, rechts))
        var anfang: ClosedRange<Double>?
        var ende: ClosedRange<Double>?
        func schneiden(_ alt: ClosedRange<Double>?, _ zone: SchnittTrefferZone?) -> ClosedRange<Double>? {
            guard let zone else { return alt }
            guard let alt else { return zone.von...zone.bis }
            let von = max(alt.lowerBound, zone.von)
            return von...max(von, min(alt.upperBound, zone.bis))
        }
        for zeile in reihe.zeilen where zeile.first?.ebene != .kapitel {
            let stuecke = zeile.map { s -> ClosedRange<Double> in
                let von = Double(achse.x(s.vonMs))
                return von...max(von, Double(achse.x(s.bisMs)))
            }
            let gewaehlt = stuecke.firstIndex {
                abs($0.lowerBound - spanne.lowerBound) <= 1 && abs($0.upperBound - spanne.upperBound) <= 1
            }
            let treffer = SchnittTreffer(
                stuecke: stuecke, naehte: [], gewaehlt: gewaehlt, spanne: spanne,
                mindest: Double(Mass.tippMin), griff: Double(Mass.tippMin / 2))
            anfang = schneiden(anfang, treffer.zone(.griff(.anfang)))
            ende = schneiden(ende, treffer.zone(.griff(.ende)))
        }
        // Ohne Zeile unter dem Kapitel (oder ohne Zone): wie vorher 44 pt um die Kante.
        let halb = Double(Mass.tippMin / 2)
        let a = anfang ?? (spanne.lowerBound - halb)...(spanne.lowerBound + halb)
        let e = ende ?? (spanne.upperBound - halb)...(spanne.upperBound + halb)
        return (CGFloat(a.lowerBound)...CGFloat(a.upperBound), CGFloat(e.lowerBound)...CGFloat(e.upperBound))
    }

    /// Ein Griff: der Strich an der Kante `x`, angefasst wird er auf seiner Zone (`griffZonen`).
    private func griff(_ art: SpannenStrich, ms: Int, x: CGFloat, zone: ClosedRange<CGFloat>, hoehe: CGFloat) -> some View {
        let flaeche = max(zone.upperBound - zone.lowerBound, 1)
        return Capsule()
            .fill(Farbe.akzent.wert)
            .frame(width: Mass.filmGriffBreite, height: max(Mass.filmZeileMin / 2, hoehe * 0.6))
            .offset(x: x - zone.lowerBound - Mass.filmGriffBreite / 2)
            .frame(width: flaeche, height: hoehe, alignment: .leading)
            .contentShape(Rectangle())
            .offset(x: zone.lowerBound)
            .highPriorityGesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { wert in
                        let anfang = griffAnfangMs ?? ms
                        if griffAnfangMs == nil { griffAnfangMs = ms }
                        aktionen.strich(art, anfang + massstab.ms(punkte: Double(wert.translation.width)))
                    }
                    .onEnded { _ in griffAnfangMs = nil })
            .accessibilityLabel(art == .von ? "Anfang der Aufnahme" : "Ende der Aufnahme")
            .accessibilityIdentifier(Bedienkennung.film("strich_" + art.rawValue))
    }
}
