import SwiftUI
import DrehKern

// Auftrag DA14: die Bausteine der Take-Seiten (Bibliothek, Vorschau, Bitte prüfen). Die Oberfläche rechnet nichts: Wo ein Griff
// stehen darf, wie die Wörter liegen und was ein Tipp bewirkt, kommt aus dem Kern (`TakeLage`, `VorschauGriffe`). Hier stehen nur
// das Zeichnen der Leiste mit den zwei Griffen und das Rückgängig nach jedem Tipp.

extension Mass {
    /// Höhe der Leiste mit den zwei Griffen in der Vorschau.
    static let griffLeiste: CGFloat = 64
    /// Höhe des Streifens, über den die Griffe laufen.
    static let griffStreifen: CGFloat = 40
    /// Breite des sichtbaren Griffs (die Tippfläche ist `tippMin` breit).
    static let griffStrich: CGFloat = 6
}

/// Was ein Tipp auf den Take-Seiten tut: die Ereignisse (aus den Fabriken der `TakeLage`) und, wenn der Satz im Rückgängig-Hinweis
/// ein anderer sein soll als der zur Art des Ereignisses, dieser Satz.
typealias TakeTippe = ([Ereignis], String?) -> Void

/// Hängt an eine Seite das Rückgängig nach jedem Tipp (5 s): Der Tipp wird gespeichert, der Hinweis erscheint, und „Rückgängig“
/// schickt zu jedem Ereignis des Tipps das Ereignis, das es aufhebt (`TakeLage.rueckgaengig`). Jedes Blatt und jede Seite hat ihr
/// eigenes, weil das gemeinsame Rückgängig des Gerüsts unter einem Blatt liegt.
struct TakeRueckgaengig<Inhalt: View>: View {
    let lage: TakeLage
    let jetzt: () -> Zeitpunkt
    let tippen: ([Ereignis]) -> Void
    let inhalt: (@escaping TakeTippe) -> Inhalt

    @State private var eintrag: RueckgaengigEintrag?
    @State private var letzte: [Ereignis] = []

    init(
        lage: TakeLage, jetzt: @escaping () -> Zeitpunkt, tippen: @escaping ([Ereignis]) -> Void,
        @ViewBuilder inhalt: @escaping (@escaping TakeTippe) -> Inhalt
    ) {
        self.lage = lage
        self.jetzt = jetzt
        self.tippen = tippen
        self.inhalt = inhalt
    }

    var body: some View {
        inhalt(tippe)
            .rueckgaengigHinweis($eintrag) { _ in zuruecknehmen() }
    }

    private func tippe(_ ereignisse: [Ereignis], _ text: String?) {
        guard let erstes = ereignisse.first else { return }
        tippen(ereignisse)
        letzte = ereignisse
        eintrag = RueckgaengigEintrag(text: text ?? TakeSeitenText.aenderung(erstes.art))
    }

    private func zuruecknehmen() {
        let zeit = jetzt()
        let weg = letzte.compactMap { lage.rueckgaengig($0, jetzt: zeit) }
        letzte = []
        tippen(weg)
    }
}

/// Welcher Take im Blatt „Vorschau“ offen ist.
struct VorschauWahl: Identifiable, Hashable {
    let id: Kennung
}

// MARK: - Wörter

enum TakeWoerter {
    /// Die gehörten Wörter als ein Satz: was im Take liegt, ist fett und in der Textfarbe, was nur daneben liegt, blass.
    /// Fett zusätzlich zur Farbe, damit der Unterschied nicht an der Farbe hängt.
    static func text(_ woerter: [GehoertesWort]) -> AttributedString {
        var ergebnis = AttributedString()
        for (stelle, wort) in woerter.enumerated() {
            var teil = AttributedString(stelle == 0 ? wort.text : " " + wort.text)
            teil.foregroundColor = wort.drin ? Farbe.text.wert : Farbe.nebentext.wert
            if wort.drin { teil.inlinePresentationIntent = .stronglyEmphasized }
            ergebnis.append(teil)
        }
        return ergebnis
    }
}

// MARK: - Leiste mit den zwei Griffen

/// Die kleine Timeline der Take-Vorschau: der Ausschnitt der langen Aufnahme als Streifen (Nachbar-Takes, Prüf-Stücke, freie
/// Aufnahme) und darüber die zwei Griffe des Takes. Ein Griff läuft mit dem Finger; wie weit er darf (Nachbar, mindestens eine
/// Sekunde Take) sagt der Kern. Beim Loslassen kommt genau ein Tipp (`neu`) mit beiden Grenzen. Mit VoiceOver rückt jeder Griff
/// in Schritten (`TakeSeitenText.griffSchrittMs`).
struct GriffLeiste: View {
    let streifen: [VorschauStreifen]
    let fenster: VorschauFenster
    let griffe: VorschauGriffe
    /// Neue Grenzen (Dreh-Zeit, ms), nur wenn sich etwas geändert hat.
    let neu: (Int, Int) -> Void

    /// Wo ein Griff gerade gezogen wird (ms); nil = er steht, wo der Kern ihn hat.
    @State private var links: Int?
    @State private var rechts: Int?

    private static let raum = "griffLeiste"

    private enum Seite {
        case links
        case rechts
    }

    private var vonMs: Int { links ?? griffe.vonMs }
    private var bisMs: Int { rechts ?? griffe.bisMs }
    private var streifenOben: CGFloat { (Mass.griffLeiste - Mass.griffStreifen) / 2 }

    var body: some View {
        GeometryReader { platz in
            let breite = max(platz.size.width, 1)
            ZStack(alignment: .topLeading) {
                rinne(breite)
                auswahl(breite)
                griff(.links, breite)
                griff(.rechts, breite)
            }
            .frame(width: platz.size.width, height: Mass.griffLeiste, alignment: .topLeading)
            .coordinateSpace(.named(Self.raum))
        }
        .frame(height: Mass.griffLeiste)
        .onChange(of: griffe.vonMs) { _, _ in links = nil }
        .onChange(of: griffe.bisMs) { _, _ in rechts = nil }
    }

    // MARK: Zeichnen

    private func rinne(_ breite: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(streifen.enumerated()), id: \.offset) { stelle in
                let anfang = breite * CGFloat(fenster.anteil(stelle.element.vonMs))
                let ende = breite * CGFloat(fenster.anteil(stelle.element.bisMs))
                form(stelle.element.art)
                    .frame(width: max(ende - anfang, 0), height: Mass.griffStreifen)
                    .offset(x: anfang, y: streifenOben)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func form(_ art: VorschauStreifenArt) -> some View {
        switch art {
        case .dieser, .frei:
            Rectangle().fill(Farbe.fuellung.wert)
        case .nachbar:
            Rectangle().fill(Farbe.balken.wert)
        case .pruefen:
            Rectangle()
                .fill(Farbe.vorschau.wert)
                .overlay {
                    Rectangle().strokeBorder(Farbe.vorschauFigur.wert, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
        }
    }

    private func auswahl(_ breite: CGFloat) -> some View {
        let anfang = breite * CGFloat(fenster.anteil(vonMs))
        let ende = breite * CGFloat(fenster.anteil(bisMs))
        return Rectangle()
            .fill(Farbe.akzent.wert.opacity(0.35))
            .frame(width: max(ende - anfang, 0), height: Mass.griffStreifen)
            .offset(x: anfang, y: streifenOben)
            .accessibilityHidden(true)
    }

    private func griff(_ seite: Seite, _ breite: CGFloat) -> some View {
        let ms = seite == .links ? vonMs : bisMs
        let mitte = breite * CGFloat(fenster.anteil(ms))
        return Capsule()
            .fill(Farbe.akzent.wert)
            .overlay { Capsule().strokeBorder(Farbe.hintergrund.wert, lineWidth: 1) }
            .frame(width: Mass.griffStrich, height: Mass.griffLeiste - Abstand.mittel)
            .frame(width: Mass.tippMin, height: Mass.griffLeiste)
            .contentShape(Rectangle())
            .gesture(zieher(seite, breite))
            .accessibilityElement()
            .accessibilityLabel(seite == .links ? TakeSeitenText.griffAnfang : TakeSeitenText.griffEnde)
            .accessibilityValue(DauerText.uhr(ms: ms))
            .accessibilityAdjustableAction { richtung in schritt(seite, richtung) }
            .accessibilityIdentifier(Bedienkennung.takes(seite == .links ? "griff_links" : "griff_rechts"))
            .position(x: mitte, y: Mass.griffLeiste / 2)
    }

    // MARK: Ziehen

    private func zieher(_ seite: Seite, _ breite: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.raum))
            .onChanged { wert in setze(seite, bei: wert.location.x, breite: breite, fertig: false) }
            .onEnded { wert in setze(seite, bei: wert.location.x, breite: breite, fertig: true) }
    }

    private func setze(_ seite: Seite, bei x: CGFloat, breite: CGFloat, fertig: Bool) {
        let ms = fenster.ms(anteil: Double(x / breite))
        var jetzt = griffe
        jetzt.vonMs = vonMs
        jetzt.bisMs = bisMs
        var neuVon = vonMs
        var neuBis = bisMs
        switch seite {
        case .links:
            neuVon = jetzt.linkerGriff(ms)
            links = neuVon
        case .rechts:
            neuBis = jetzt.rechterGriff(ms)
            rechts = neuBis
        }
        guard fertig, neuVon != griffe.vonMs || neuBis != griffe.bisMs else { return }
        neu(neuVon, neuBis)
    }

    private func schritt(_ seite: Seite, _ richtung: AccessibilityAdjustmentDirection) {
        let weite = richtung == .increment ? TakeSeitenText.griffSchrittMs : -TakeSeitenText.griffSchrittMs
        switch seite {
        case .links:
            let ms = griffe.linkerGriff(griffe.vonMs + weite)
            if ms != griffe.vonMs { neu(ms, griffe.bisMs) }
        case .rechts:
            let ms = griffe.rechterGriff(griffe.bisMs + weite)
            if ms != griffe.bisMs { neu(griffe.vonMs, ms) }
        }
    }
}
