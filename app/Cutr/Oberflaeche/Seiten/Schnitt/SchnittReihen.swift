import SwiftUI
import DrehKern

// Auftrag D11: die Reihen der Schnitt-Seite unter dem Bild (Konzept DA 4.12). Oben der Zeiger (ziehen oder tippen), darunter
// Kapitel, Stücke und Kamera, alle im selben Maß (Sekunden nebeneinander), seitlich zu schieben. Das gewählte Stück hat einen
// Rahmen in Akzent und an beiden Enden einen Griff (Kante ziehen). Herausgenommene Stellen stehen als dünner Strich an ihrer
// Stelle im Stück (gestrichelt = Stille, voll = von Hand); ein Tipp darauf holt sie zurück. Bei „Stelle raus“ stehen statt der
// Kanten zwei Griffe um den Zeiger. Die Reihen rechnen nichts: Lagen und Längen kommen aus dem Modell (Platzhalter bis SC1).

extension Mass {
    /// So breit ist eine Sekunde Film in den Reihen (pt).
    static let schnittSekunde: CGFloat = 18
    /// Breite der Spalte mit den Namen der Reihen links.
    static let schnittNamen: CGFloat = 64
    /// Höhe der Reihe „Kapitel“ (nur zum Lesen, nicht zum Tippen).
    static let schnittKapitel: CGFloat = 28
    /// Höhe der Reihe „Stücke“ (Name und Zeichen der Bewertung, zum Tippen).
    static let schnittStuecke: CGFloat = 56
    /// Durchmesser des Knopfs oben am Zeiger.
    static let schnittZeigerKnopf: CGFloat = 16
}

struct SchnittReihen: View {
    let modell: SchnittModell
    /// Gesetzt = „Stelle raus“ läuft: die zwei Griffe statt der Kanten.
    let spanne: RausSpanne?
    let zeiger: (Int) -> Void
    let waehle: (Int) -> Void
    /// Tipp auf ein Stück der Kamera-Reihe: welches Stück, ab wo (ms im Film).
    let kamera: (Int, Int) -> Void
    /// Kante des gewählten Stücks: vorne?, um wie viele ms länger (+) oder kürzer (−).
    let kante: (Bool, Int) -> Void
    let zurueckholen: (Int) -> Void
    let neueSpanne: (RausSpanne) -> Void

    /// Wie weit eine Kante gerade gezogen wird (pt); erst beim Loslassen ändert sich der Film.
    @State private var kantenZug: CGFloat = 0
    @State private var kantenSeite: Bool?

    private static let raum = "schnittReihen"

    private var lagen: [StueckLage] { modell.lagen }
    private var breite: CGFloat { x(max(modell.dauerMs, 1)) }
    private var gewaehlteLage: StueckLage? { modell.lage(modell.gewaehlt) }

    private func x(_ ms: Int) -> CGFloat { CGFloat(ms) / 1000 * Mass.schnittSekunde }
    private func ms(_ x: CGFloat) -> Int { Int((x / Mass.schnittSekunde * 1000).rounded()) }

    var body: some View {
        HStack(alignment: .top, spacing: Abstand.mittel) {
            namen
            ScrollViewReader { leser in
                ScrollView(.horizontal) {
                    flaeche
                        .padding(.horizontal, Mass.tippMin / 2)
                }
                .scrollIndicators(.hidden)
                .onAppear { leser.scrollTo(modell.gewaehlt, anchor: .center) }
                .onChange(of: modell.gewaehlt) { _, neu in
                    Bewegung.mit(.wechsel) { leser.scrollTo(neu, anchor: .center) }
                }
            }
        }
    }

    // MARK: Namen links

    private var namen: some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            Nebentext(DauerText.uhr(ms: modell.zeigerMs))
                .frame(height: Mass.tippMin, alignment: .leading)
                .accessibilityHidden(true)
            Beschriftung(SchnittText.reiheKapitel)
                .frame(height: Mass.schnittKapitel, alignment: .leading)
            Beschriftung(SchnittText.reiheStuecke)
                .frame(height: Mass.schnittStuecke, alignment: .leading)
            Beschriftung(SchnittText.reiheKamera)
                .frame(height: Mass.tippMin, alignment: .leading)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(width: Mass.schnittNamen, alignment: .leading)
        .accessibilityHidden(true)
    }

    // MARK: Fläche

    private var flaeche: some View {
        VStack(alignment: .leading, spacing: Abstand.klein) {
            zeigerReihe
            kapitelReihe
            stueckReihe
            kameraReihe
        }
        .frame(width: breite, alignment: .leading)
        .overlay(alignment: .topLeading) { zeigerStrich }
        .coordinateSpace(.named(Self.raum))
    }

    /// Oben: der Knopf des Zeigers. Ziehen oder Tippen setzt ihn (der Film springt mit).
    private var zeigerReihe: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(width: breite, height: Mass.tippMin)
            .overlay(alignment: .topLeading) {
                Circle()
                    .fill(Farbe.akzent.wert)
                    .frame(width: Mass.schnittZeigerKnopf, height: Mass.schnittZeigerKnopf)
                    .position(x: x(modell.zeigerMs), y: Mass.tippMin - Mass.schnittZeigerKnopf / 2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.raum))
                    .onChanged { wert in zeiger(ms(wert.location.x)) }
            )
            .accessibilityElement()
            .accessibilityLabel(SchnittText.zeiger)
            .accessibilityValue(DauerText.uhr(ms: modell.zeigerMs))
            .accessibilityAdjustableAction { richtung in
                zeiger(modell.zeigerMs + (richtung == .increment ? SchnittText.zeigerSchrittMs : -SchnittText.zeigerSchrittMs))
            }
            .accessibilityIdentifier(Bedienkennung.schneiden("zeiger"))
    }

    /// Der Strich des Zeigers durch alle Reihen.
    private var zeigerStrich: some View {
        Rectangle()
            .fill(Farbe.akzent.wert)
            .frame(width: Mass.auswahlRahmen)
            .frame(maxHeight: .infinity)
            .padding(.top, Mass.tippMin - Mass.schnittZeigerKnopf / 2)
            .offset(x: x(modell.zeigerMs) - Mass.auswahlRahmen / 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: Kapitel

    private var kapitelReihe: some View {
        HStack(spacing: 0) {
            ForEach(Array(modell.kapitelLagen.enumerated()), id: \.offset) { stelle in
                let lage = stelle.element
                Text(lage.kapitel.titel)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .padding(.horizontal, Abstand.mittel)
                    .frame(width: max(x(lage.bisMs) - x(lage.vonMs) - Abstand.winzig, 0), height: Mass.schnittKapitel, alignment: .leading)
                    .background(
                        KapitelFarbe.fuellung(lage.kapitel.ton, ebene: .kapitel),
                        in: RoundedRectangle(cornerRadius: Radius.saeule, style: .continuous))
                    .clipped()
                    .padding(.trailing, Abstand.winzig)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Stücke

    private var stueckReihe: some View {
        HStack(spacing: 0) {
            ForEach(felder) { feld in
                stueckFeld(feld.stueck, feld.lage)
                    .id(feld.id)
            }
        }
        .frame(height: Mass.schnittStuecke)
        .overlay(alignment: .topLeading) { auslassungen }
        .overlay(alignment: .topLeading) { griffe }
    }

    /// Ein Stück mit seiner Lage im Film (für die Reihe).
    private struct Feld: Identifiable {
        let stueck: SchnittStueck
        let lage: StueckLage
        var id: Int { stueck.id }
    }

    private var felder: [Feld] {
        zip(modell.stuecke, lagen).map { (paar: (SchnittStueck, StueckLage)) -> Feld in Feld(stueck: paar.0, lage: paar.1) }
    }

    private func stueckFeld(_ s: SchnittStueck, _ lage: StueckLage) -> some View {
        let gewaehlt = s.id == modell.gewaehlt
        let ton = modell.kapitel.indices.contains(s.kapitel) ? modell.kapitel[s.kapitel].ton : 1
        let form = RoundedRectangle(cornerRadius: Radius.saeule, style: .continuous)
        return Taste(haptik: .auswahl, stil: .zeile, aktion: { waehle(s.id) }) {
            VStack(alignment: .leading, spacing: Abstand.winzig) {
                Text(s.name)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                if let zeichen = s.take?.zeichen {
                    Text(zeichen)
                        .font(Schrift.beschriftung.font)
                        .foregroundStyle(Farbe.text.wert)
                }
            }
            .padding(.horizontal, Abstand.mittel)
            .frame(width: max(x(lage.bisMs) - x(lage.vonMs) - Abstand.winzig, 0), height: Mass.schnittStuecke, alignment: .leading)
            .background(s.fehlt ? Farbe.karte.wert : KapitelFarbe.fuellung(ton, ebene: .abschnitt), in: form)
            .overlay {
                if s.fehlt {
                    form.strokeBorder(Farbe.nebentext.wert, style: StrokeStyle(lineWidth: Mass.gestrichelt, dash: [Mass.strich, Mass.strichLuecke]))
                }
            }
            .overlay {
                if gewaehlt {
                    form.strokeBorder(Farbe.akzent.wert, lineWidth: Mass.auswahlRahmen)
                }
            }
            .clipped()
            .contentShape(Rectangle())
        }
        .padding(.trailing, Abstand.winzig)
        .accessibilityLabel(stueckVorlesen(s, lage))
        .accessibilityAddTraits(gewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(Bedienkennung.schneiden("stueck_" + String(s.id)))
    }

    private func stueckVorlesen(_ s: SchnittStueck, _ lage: StueckLage) -> String {
        var teile = [SchnittText.stueckTitel(s), SchnittText.stueckZeile(s, laengeMs: lage.bisMs - lage.vonMs)]
        if let bewertung = s.take?.bewertungKurz { teile.append(bewertung) }
        if s.fehlt { teile.append(SchneidenInhalt.fehltWort) }
        return teile.joined(separator: ", ")
    }

    /// Die herausgenommenen Stellen: ein dünner Strich, 44 pt breit zu tippen; ein Tipp holt die Stelle zurück.
    private var auslassungen: some View {
        ZStack(alignment: .topLeading) {
            ForEach(modell.auslassungLagen) { lage in
                Taste(haptik: .leicht, stil: .zeile, aktion: { zurueckholen(lage.auslassung.id) }) {
                    strich(lage.auslassung.quelle)
                        .frame(width: Mass.tippMin, height: Mass.schnittStuecke)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(SchnittText.auslassungVorlesen(lage.auslassung.quelle, ms: lage.auslassung.dauerMs))
                .accessibilityHint(SchnittText.zurueckholen)
                .accessibilityIdentifier(Bedienkennung.schneiden("auslassung_" + String(lage.auslassung.id)))
                .offset(x: x(lage.filmMs) - Mass.tippMin / 2)
            }
        }
    }

    private func strich(_ quelle: AuslassungQuelle) -> some View {
        Path { pfad in
            pfad.move(to: CGPoint(x: Mass.tippMin / 2, y: 0))
            pfad.addLine(to: CGPoint(x: Mass.tippMin / 2, y: Mass.schnittStuecke))
        }
        .stroke(
            Farbe.text.wert,
            style: StrokeStyle(
                lineWidth: Mass.auswahlRahmen, lineCap: .round,
                dash: quelle == .stille ? [Mass.strich, Mass.strichLuecke] : []))
    }

    // MARK: Griffe

    @ViewBuilder
    private var griffe: some View {
        if let lage = gewaehlteLage {
            if let spanne {
                rausGriffe(spanne, in: lage)
            } else {
                ZStack(alignment: .topLeading) {
                    kantenGriff(vorne: true, x: x(lage.vonMs))
                    kantenGriff(vorne: false, x: x(lage.bisMs) - Abstand.winzig)
                }
            }
        }
    }

    private func griffStrich() -> some View {
        Capsule()
            .fill(Farbe.akzent.wert)
            .overlay { Capsule().strokeBorder(Farbe.hintergrund.wert, lineWidth: 1) }
            .frame(width: Mass.griffStrich, height: Mass.schnittStuecke - Abstand.mittel)
            .frame(width: Mass.tippMin, height: Mass.schnittStuecke)
            .contentShape(Rectangle())
    }

    /// Kante des gewählten Stücks: ziehen macht es länger oder kürzer (erst beim Loslassen).
    private func kantenGriff(vorne: Bool, x mitte: CGFloat) -> some View {
        let zug = kantenSeite == vorne ? kantenZug : 0
        return griffStrich()
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { wert in
                        kantenSeite = vorne
                        kantenZug = wert.translation.width
                    }
                    .onEnded { wert in
                        let um = ms(wert.translation.width)
                        kantenSeite = nil
                        kantenZug = 0
                        if um != 0 { kante(vorne, vorne ? -um : um) }
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(vorne ? SchnittText.griffAnfang : SchnittText.griffEnde)
            .accessibilityAdjustableAction { richtung in
                let schritt = richtung == .increment ? SchnittText.schrittMs : -SchnittText.schrittMs
                kante(vorne, vorne ? -schritt : schritt)
            }
            .accessibilityIdentifier(Bedienkennung.schneiden(vorne ? "kante_anfang" : "kante_ende"))
            .offset(x: mitte + zug - Mass.tippMin / 2)
    }

    /// „Stelle raus“: was zwischen den zwei Griffen liegt, ist hell in Akzent; beide Griffe bleiben im gewählten Stück.
    private func rausGriffe(_ spanne: RausSpanne, in lage: StueckLage) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Farbe.akzent.wert.opacity(0.35))
                .frame(width: max(x(spanne.bisMs) - x(spanne.vonMs), 0), height: Mass.schnittStuecke)
                .offset(x: x(spanne.vonMs))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            rausGriff(links: true, spanne, in: lage)
            rausGriff(links: false, spanne, in: lage)
        }
    }

    private func rausGriff(links: Bool, _ spanne: RausSpanne, in lage: StueckLage) -> some View {
        let stelle = links ? spanne.vonMs : spanne.bisMs
        return griffStrich()
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.raum))
                    .onChanged { wert in setze(links: links, ms(wert.location.x), spanne, in: lage) }
            )
            .accessibilityElement()
            .accessibilityLabel(links ? SchnittText.griffAnfang : SchnittText.griffEnde)
            .accessibilityValue(DauerText.uhr(ms: stelle))
            .accessibilityAdjustableAction { richtung in
                let schritt = richtung == .increment ? SchnittText.schrittMs : -SchnittText.schrittMs
                setze(links: links, stelle + schritt, spanne, in: lage)
            }
            .accessibilityIdentifier(Bedienkennung.schneiden(links ? "raus_anfang" : "raus_ende"))
            .offset(x: x(stelle) - Mass.tippMin / 2)
    }

    /// Ein Griff bleibt im Stück und mindestens `kuerzesteStelleMs` vom anderen entfernt.
    private func setze(links: Bool, _ ziel: Int, _ spanne: RausSpanne, in lage: StueckLage) {
        let abstand = SchnittText.kuerzesteStelleMs
        var neu = spanne
        if links {
            neu.vonMs = min(max(ziel, lage.vonMs), spanne.bisMs - abstand)
        } else {
            neu.bisMs = max(min(ziel, lage.bisMs), spanne.vonMs + abstand)
        }
        if neu != spanne { neueSpanne(neu) }
    }

    // MARK: Kamera

    private var kameraReihe: some View {
        HStack(spacing: 0) {
            ForEach(Array(modell.kameraLagen.enumerated()), id: \.offset) { stelle in
                kameraFeld(stelle.element)
            }
        }
        .frame(height: Mass.tippMin)
    }

    private func kameraFeld(_ lage: SchnittKameraLage) -> some View {
        let gewaehlt = lage.stueckId == modell.gewaehlt
        let form = RoundedRectangle(cornerRadius: Radius.saeule, style: .continuous)
        return Taste(haptik: .leicht, stil: .zeile, aktion: { kamera(lage.stueckId, lage.vonMs) }) {
            Text(lage.kamera.rawValue)
                .font(Schrift.beschriftung.font)
                .foregroundStyle(Farbe.text.wert)
                .padding(.horizontal, Abstand.mittel)
                .frame(width: max(x(lage.bisMs) - x(lage.vonMs) - Abstand.winzig, 0), height: Mass.tippMin, alignment: .leading)
                .background(Farbe.fuellung.wert, in: form)
                .overlay {
                    if gewaehlt {
                        form.strokeBorder(Farbe.akzent.wert, lineWidth: Mass.auswahlRahmen)
                    }
                }
                .clipped()
                .contentShape(Rectangle())
        }
        .padding(.trailing, Abstand.winzig)
        .accessibilityLabel(SchnittText.kameraVorlesen(lage.kamera, abMs: lage.vonMs))
        .accessibilityIdentifier(Bedienkennung.schneiden("kamera_" + String(lage.stueckId) + "_" + String(lage.vonMs)))
    }
}
