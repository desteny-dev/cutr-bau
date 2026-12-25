import SwiftUI
import DrehKern

// Auftrag KE: das Kamera-Blatt der Dreh-Seite. Ein kleines Kamera-Zeichen oben rechts im Kamerabild öffnet es von unten; das Bild
// bleibt darüber sichtbar, jede Änderung ist sofort im Bild. Wenige Gruppen (Bild, Objektiv, Belichtung, Weiß/Fokus, Hilfen),
// Werte und Symbole statt Sätzen, Regler zum Ziehen. Was angeboten wird, was sich anpasst und was während der Aufnahme geht,
// rechnet der Kern (`KameraBlattAnsicht`, `KameraRegel`); die Kamera setzt es (`KameraBedienung`). Hier wird nur gezeigt.

extension Mass {
    /// So hoch ist das Kamera-Blatt (auf kleinen Bildschirmen weniger; der Rest läuft zum Scrollen); darüber bleibt das Bild frei.
    static let kameraBlattHoehe: CGFloat = 380
}

/// Der Zustand des Blatts für eine Kamera: was es zeigt (vom Kern gerechnet, nie auf dem Haupt-Faden) und was gerade gilt.
/// Eine Wahl ist sofort sichtbar; zur Kamera geht immer nur eine Anfrage, die letzte Wahl wartet (beim Ziehen eines Reglers
/// kommt die Kamera so nie ins Stocken). Was die Kamera danach wirklich tut, gilt.
@MainActor
@Observable
final class KameraBlattStand {
    /// Was das Blatt zeigt; nil = die Kamera ist noch nicht so weit (dann fehlt auch das Kamera-Zeichen).
    private(set) var ansicht: KameraBlattAnsicht?
    private(set) var aufnahmeLaeuft = false

    @ObservationIgnored private var bedienung: KameraBedienung?
    @ObservationIgnored private var festeLesen: (@MainActor () async -> Int?)?
    @ObservationIgnored private var faehigkeiten: KameraFaehigkeiten?
    @ObservationIgnored private var anpassung: KameraAnpassung?
    @ObservationIgnored private var festeBildrate: Int?
    /// Zählt jede neue Kamera: Antworten einer alten werden nicht mehr übernommen.
    @ObservationIgnored private var runde = 0
    @ObservationIgnored private var unterwegs = false
    @ObservationIgnored private var wartend: (einstellung: KameraEinstellung, feld: KameraFeld?)?
    @ObservationIgnored private var rechnet = false

    init() {}

    /// Für den Katalog: schon gerechnet (ohne Warten).
    init(bedienung: KameraBedienung, aufnahmeLaeuft: Bool = false) {
        self.bedienung = bedienung
        self.aufnahmeLaeuft = aufnahmeLaeuft
        let f = bedienung.faehigkeiten()
        let a = bedienung.anpassung()
        faehigkeiten = f
        anpassung = a
        if let f, let a {
            ansicht = KameraBlattAnsicht.bauen(a, f, aufnahmeLaeuft: aufnahmeLaeuft, festeBildrate: nil)
        }
    }

    /// Eine neue Kamera (oder keine). Der Melder hört ab jetzt, was die Kamera selbst ändert (Tippen und Zoomen im Bild, Wechsel
    /// vorn/hinten oder der Linse).
    /// - Parameter festeBildrateLesen: welche Bildrate die Clips des Videos schon haben (nil = frei).
    func verbinden(_ neu: KameraBedienung?, festeBildrateLesen: (@MainActor () async -> Int?)?) {
        bedienung?.melderSetzen(nil)
        runde += 1
        bedienung = neu
        festeLesen = festeBildrateLesen
        faehigkeiten = nil
        anpassung = nil
        festeBildrate = nil
        unterwegs = false
        wartend = nil
        ansicht = nil
        guard let neu else { return }
        neu.melderSetzen { [weak self] a in
            Task { @MainActor [weak self] in self?.angekommen(a) }
        }
        lesen()
    }

    /// Die Kamera ist bereit: alles neu lesen und die Bildrate festlegen, die das Video schon hat.
    func kameraBereit() {
        lesen()
        festeAuffrischen()
    }

    /// Die Aufnahme läuft (oder nicht mehr): Das Blatt zeigt dann nur, was sie nicht beendet. Danach hat das Video vielleicht
    /// seinen ersten Clip, also gilt dessen Bildrate.
    func aufnahmeSetzen(_ laeuft: Bool) {
        guard laeuft != aufnahmeLaeuft else { return }
        aufnahmeLaeuft = laeuft
        neuRechnen()
        if !laeuft { festeAuffrischen() }
    }

    /// Ein Tipp auf ein Angebot (z. B. „120“): sofort zeigen, dann setzen.
    func waehlen(_ angebot: KameraAngebot, feld: KameraFeld) {
        guard let f = faehigkeiten else { return }
        anpassung = angebot.ergebnis
        ansicht?.nachfuehren(angebot.ergebnis, f)
        senden(angebot.ergebnis.einstellung, feld)
    }

    /// Ein Regler wird gezogen (`anteil` 0…1).
    func regeln(_ art: KameraReglerArt, anteil: Double) {
        guard let f = faehigkeiten, var a = anpassung else { return }
        a.einstellung = KameraRegel.regeln(art, anteil: anteil, a, f)
        a.angepasst = []
        anpassung = a
        ansicht?.nachfuehren(a, f)
        senden(a.einstellung, art.feld)
    }

    /// Ein Tipp zurück zum Standard (alles automatisch).
    func standard() {
        guard let b = bedienung else { return }
        let r = runde
        wartend = nil
        Task { [weak self] in
            let ergebnis = await b.standard()
            guard let self, self.runde == r else { return }
            self.anpassung = b.anpassung() ?? ergebnis ?? self.anpassung
            self.neuRechnen()
        }
    }

    // MARK: Intern

    private func lesen() {
        guard let b = bedienung else { return }
        faehigkeiten = b.faehigkeiten()
        anpassung = b.anpassung()
        neuRechnen()
    }

    /// Die Kamera hat sich selbst geändert. Eigene Anfragen bringen ihre Antwort selbst mit.
    private func angekommen(_ a: KameraAnpassung) {
        guard let b = bedienung else { return }
        let f = b.faehigkeiten()
        if f != faehigkeiten {
            faehigkeiten = f
            anpassung = a
            neuRechnen()
            return
        }
        guard !unterwegs, wartend == nil, a != anpassung else { return }
        anpassung = a
        neuRechnen()
    }

    private func senden(_ e: KameraEinstellung, _ feld: KameraFeld?) {
        guard let b = bedienung else { return }
        if unterwegs {
            wartend = (e, feld)
            return
        }
        unterwegs = true
        let r = runde
        Task { [weak self] in
            let ergebnis = await b.einstellen(e, feld)
            guard let self, self.runde == r else { return }
            self.unterwegs = false
            if let naechste = self.wartend {
                self.wartend = nil
                self.senden(naechste.einstellung, naechste.feld)
                return
            }
            self.anpassung = b.anpassung() ?? ergebnis ?? self.anpassung
            self.neuRechnen()
        }
    }

    private func festeAuffrischen() {
        guard let b = bedienung, let leser = festeLesen else { return }
        let r = runde
        Task { [weak self] in
            let rate = await leser()
            guard let self, self.runde == r else { return }
            self.festeBildrate = rate
            let neu = await b.festeBildrate(rate)
            guard self.runde == r else { return }
            if let neu { self.anpassung = neu }
            self.neuRechnen()
        }
    }

    /// Rechnet das Blatt abseits des Haupt-Fadens. Ändert sich währenddessen etwas, wird das Ergebnis nachgeführt und noch
    /// einmal gerechnet.
    private func neuRechnen() {
        guard let f = faehigkeiten, let a = anpassung else {
            ansicht = nil
            return
        }
        if rechnet {
            ansicht?.nachfuehren(a, f)
            return
        }
        rechnet = true
        let laeuft = aufnahmeLaeuft
        let feste = festeBildrate
        let r = runde
        Task { [weak self] in
            let neu = await Task.detached {
                KameraBlattAnsicht.bauen(a, f, aufnahmeLaeuft: laeuft, festeBildrate: feste)
            }.value
            guard let self else { return }
            self.rechnet = false
            guard self.runde == r, self.faehigkeiten == f, let jetzt = self.anpassung else {
                self.neuRechnen()
                return
            }
            var gezeigt = neu
            if jetzt != a { gezeigt.nachfuehren(jetzt, f) }
            self.ansicht = gezeigt
            if jetzt != a || laeuft != self.aufnahmeLaeuft || feste != self.festeBildrate {
                self.neuRechnen()
            }
        }
    }
}

/// Was die Aufnahme-Seite für das Blatt braucht.
struct KameraBlattDaten {
    let stand: KameraBlattStand
    /// Vorn oder hinten.
    var seite: KameraSeite
    /// Wechsel vorn/hinten; nil = geht gerade nicht (während der Aufnahme, in der Probe).
    var seiteWechseln: ((KameraSeite) -> Void)?
}

/// Das Kamera-Zeichen oben rechts im Kamerabild: Symbol und das Kurze (z. B. „4K · 25“).
struct KameraBlattKnopf: View {
    let stand: KameraBlattStand
    @Binding var offen: Bool

    var body: some View {
        if let ansicht = stand.ansicht {
            Taste(haptik: .leicht, aktion: {
                Bewegung.mit(.ueberlagerung) { offen.toggle() }
            }) {
                HStack(spacing: Abstand.klein) {
                    Image(systemName: "camera")
                        .font(Schrift.nebentext.font)
                        .accessibilityHidden(true)
                    Text(ansicht.kurz)
                        .font(Schrift.beschriftung.font.monospacedDigit())
                        .lineLimit(1)
                }
                .foregroundStyle(Farbe.text.wert)
                .padding(.horizontal, Abstand.normal)
                .frame(minWidth: Mass.tippMin, minHeight: Mass.tippMin)
                .contentShape(Capsule())
            }
            .glassEffect(.regular.interactive(), in: .capsule)
            .accessibilityLabel("Kamera, " + ansicht.kurz)
            .accessibilityAddTraits(offen ? [.isSelected, .isButton] : .isButton)
            .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_zeichen"))
        }
    }
}

/// Das Blatt selbst: Kopf (das Kurze, Standard, Schließen), der Hinweis, wenn sich etwas angepasst hat, die Gruppen als Symbole
/// und die Zeilen der gewählten Gruppe.
struct KameraBlatt: View {
    let daten: KameraBlattDaten
    @Binding var gruppe: KameraGruppe
    @Binding var bildHilfen: Set<AufnahmeBildHilfe>
    let schliessen: () -> Void

    private var stand: KameraBlattStand { daten.stand }

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            kopf
            if let hinweis = stand.ansicht?.hinweis {
                HStack(spacing: Abstand.mittel) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .accessibilityHidden(true)
                    Text(hinweis)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .font(Schrift.nebentext.font)
                .foregroundStyle(Farbe.orange.wert)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_hinweis"))
            }
            Schalter(
                plaetze: KameraGruppe.allCases.map {
                    SchalterPlatz($0.wort, wert: $0, symbol: $0.symbol,
                                  kennung: Bedienkennung.aufnahme("kamera_gruppe_" + $0.rawValue))
                },
                gewaehlt: $gruppe)
            // Das Blatt ist für jede Gruppe gleich hoch (nichts springt beim Wechseln); was nicht passt, läuft zum Scrollen.
            ScrollView { zeilen }
                .scrollBounceBehavior(.basedOnSize)
        }
        .padding(Abstand.rand)
        .frame(maxWidth: Mass.aufnahmeInfoBreite, maxHeight: Mass.kameraBlattHoehe)
        // Nachtrag FP2: eine dichte Fläche wie das Takes-Blatt (durchsichtig schienen Text und Timeline durch).
        .background(Farbe.karte.wert, in: Rundung.rund(Radius.karte))
        .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_blatt"))
    }

    private var kopf: some View {
        HStack(spacing: Abstand.mittel) {
            Image(systemName: "camera")
                .font(Schrift.symbol.font)
                .foregroundStyle(Farbe.text.wert)
                .accessibilityHidden(true)
            Text(stand.ansicht?.kurz ?? "")
                .font(Schrift.abschnitt.font.monospacedDigit())
                .foregroundStyle(Farbe.text.wert)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            if stand.aufnahmeLaeuft {
                Circle()
                    .fill(Farbe.rot.wert)
                    .frame(width: Mass.aufnahmeRec, height: Mass.aufnahmeRec)
                    .accessibilityLabel("Aufnahme läuft")
            }
            Spacer(minLength: Abstand.mittel)
            rundKnopf("arrow.counterclockwise", vorlesen: "Standard", kennung: Bedienkennung.aufnahme("kamera_standard")) { stand.standard() }
            rundKnopf("xmark", vorlesen: "Schließen", kennung: Bedienkennung.aufnahme("kamera_blatt_zu"), aktion: schliessen)
        }
    }

    private func rundKnopf(_ symbol: String, vorlesen: String, kennung: String, aktion: @escaping () -> Void) -> some View {
        Taste(haptik: .leicht, aktion: aktion) {
            Image(systemName: symbol)
                .font(Schrift.symbol.font)
                .foregroundStyle(Farbe.text.wert)
                .frame(width: Mass.tippMin, height: Mass.tippMin)
                .contentShape(Circle())
        }
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(vorlesen)
        .accessibilityIdentifier(kennung)
    }

    private var zeilen: some View {
        VStack(alignment: .leading, spacing: Abstand.normal) {
            inhalt
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var inhalt: some View {
        if gruppe == .hilfen {
            hilfen
        } else {
            if gruppe == .objektiv, let wechseln = daten.seiteWechseln {
                seitenZeile(wechseln)
            }
            if let ansicht = stand.ansicht {
                ForEach(ansicht.zeilen(gruppe), id: \.feld) { zeile in
                    KameraBlattZeilenAnsicht(zeile: zeile, stand: stand)
                }
            }
        }
    }

    /// Vorn oder hinten (nur, wenn der Wechsel gerade geht).
    private func seitenZeile(_ wechseln: @escaping (KameraSeite) -> Void) -> some View {
        HStack(spacing: Abstand.mittel) {
            Image(systemName: "arrow.triangle.2.circlepath.camera")
                .font(Schrift.symbol.font)
                .foregroundStyle(Farbe.nebentext.wert)
                .frame(width: Mass.tippMin)
                .accessibilityHidden(true)
            Schalter(
                plaetze: KameraSeite.allCases.map {
                    SchalterPlatz(DrehSeite.kameraWort($0), wert: $0, kennung: Bedienkennung.aufnahme("kamera_" + $0.rawValue))
                },
                gewaehlt: Binding(get: { daten.seite }, set: { wechseln($0) }))
        }
    }

    /// Gitter, Zebra, Schärfe (die Bildhilfen gehören hierher).
    private var hilfen: some View {
        HStack(spacing: Abstand.mittel) {
            ForEach(AufnahmeBildHilfe.allCases, id: \.self) { hilfe in
                AufnahmeZelle(
                    text: hilfe.wort, symbol: hilfe.symbol, gewaehlt: bildHilfen.contains(hilfe),
                    kennung: Bedienkennung.aufnahme("hilfe_" + hilfe.rawValue),
                    aktion: { bildHilfen = AufnahmeBildHilfe.umschalten(bildHilfen, hilfe) })
            }
        }
    }
}

/// Eine Zeile des Blatts: Symbol, Wort und Wert; darunter die Wahl (Schalter bis drei Werte, sonst ein Stufen-Regler) und die
/// Regler (Zoom, Korrektur, Verschluss, ISO, Kelvin, Fokus). Was gerade nicht geht, trägt ein Schloss.
struct KameraBlattZeilenAnsicht: View {
    let zeile: KameraBlattZeile
    let stand: KameraBlattStand

    var body: some View {
        VStack(alignment: .leading, spacing: Abstand.mittel) {
            HStack(spacing: Abstand.mittel) {
                Image(systemName: zeile.feld.symbol)
                    .font(Schrift.symbol.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .frame(width: Mass.tippMin)
                    .accessibilityHidden(true)
                Text(zeile.feld.wort)
                    .font(Schrift.beschriftung.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(1)
                Spacer(minLength: Abstand.mittel)
                if !zeile.aenderbar || zeile.festGrund != nil {
                    Image(systemName: "lock.fill")
                        .font(Schrift.nebentext.font)
                        .foregroundStyle(Farbe.nebentext.wert)
                        .accessibilityLabel("fest")
                }
                if zeile.waehlbar && !zeile.alsStufen {
                    schalter
                } else {
                    Text(zeile.wert)
                        .font(Schrift.zahl.font.monospacedDigit())
                        .foregroundStyle(Farbe.text.wert)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            if let grund = zeile.festGrund {
                Text(grund)
                    .font(Schrift.nebentext.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            if zeile.waehlbar && zeile.alsStufen {
                KameraStufenRegler(zeile: zeile, stand: stand)
            }
            ForEach(zeile.regler, id: \.art) { regler in
                KameraReglerAnsicht(regler: regler, stand: stand)
            }
        }
        .opacity(zeile.aenderbar ? 1 : Mass.gesperrt)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_zeile_" + zeile.feld.rawValue))
    }

    /// Bis drei Werte: ein Schalter.
    private var schalter: some View {
        Schalter(
            plaetze: zeile.angebote.indices.map { i in
                SchalterPlatz(zeile.angebote[i].wort, wert: i,
                              kennung: Bedienkennung.aufnahme("kamera_" + zeile.feld.rawValue + "_\(i)"))
            },
            gewaehlt: Binding(
                get: { zeile.gewaehltIndex },
                set: { i in
                    guard zeile.angebote.indices.contains(i) else { return }
                    stand.waehlen(zeile.angebote[i], feld: zeile.feld)
                }))
        .fixedSize()
    }
}

/// Mehr als drei Werte (z. B. Bilder/s): ein Regler mit Stufen, die Werte darunter (antippen geht auch).
/// Gewählt wird beim Loslassen; was nur mit einer Anpassung geht, ist blasser.
struct KameraStufenRegler: View {
    let zeile: KameraBlattZeile
    let stand: KameraBlattStand
    @State private var gezogen: Double?

    private var anzahl: Int { zeile.angebote.count }

    var body: some View {
        let jetzt = Int((gezogen ?? Double(zeile.gewaehltIndex)).rounded())
        VStack(spacing: Abstand.klein) {
            Slider(
                value: Binding(get: { gezogen ?? Double(zeile.gewaehltIndex) }, set: { gezogen = $0 }),
                in: 0...Double(max(1, anzahl - 1)), step: 1,
                onEditingChanged: { zieht in
                    guard !zieht, let wert = gezogen else { return }
                    gezogen = nil
                    waehlen(Int(wert.rounded()))
                })
                .tint(Farbe.akzent.wert)
                .accessibilityLabel(zeile.feld.wort)
                .accessibilityValue(zeile.wert)
                .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_stufen_" + zeile.feld.rawValue))
            HStack(spacing: 0) {
                ForEach(zeile.angebote.indices, id: \.self) { i in
                    let angebot = zeile.angebote[i]
                    Taste(haptik: .auswahl, stil: .zeile, aktion: { waehlen(i) }) {
                        Text(angebot.wort)
                            .font(Schrift.chip.font.monospacedDigit())
                            .foregroundStyle(i == jetzt ? Farbe.text.wert : Farbe.nebentext.wert)
                            .opacity(angebot.passt || i == jetzt ? 1 : Mass.gesperrt)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: Mass.tippMin)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(angebot.wort)
                    .accessibilityAddTraits(i == jetzt ? [.isSelected, .isButton] : .isButton)
                    .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_" + zeile.feld.rawValue + "_\(i)"))
                }
            }
        }
    }

    private func waehlen(_ i: Int) {
        guard zeile.angebote.indices.contains(i), i != zeile.gewaehltIndex else { return }
        stand.waehlen(zeile.angebote[i], feld: zeile.feld)
    }
}

/// Ein Regler zum Ziehen (0…1): Symbol, Regler, der Wert; die Grenzen klein darunter. Jede Bewegung geht sofort zur Kamera.
struct KameraReglerAnsicht: View {
    let regler: KameraRegler
    let stand: KameraBlattStand
    @State private var gezogen: Double?

    var body: some View {
        VStack(spacing: Abstand.winzig) {
            HStack(spacing: Abstand.mittel) {
                Image(systemName: regler.art.symbol)
                    .font(Schrift.symbol.font)
                    .foregroundStyle(Farbe.nebentext.wert)
                    .frame(width: Mass.tippMin)
                    .accessibilityHidden(true)
                Slider(
                    value: Binding(
                        get: { gezogen ?? regler.anteil },
                        set: { wert in
                            gezogen = wert
                            stand.regeln(regler.art, anteil: wert)
                        }),
                    in: 0...1,
                    onEditingChanged: { zieht in
                        if !zieht { gezogen = nil }
                    })
                    .tint(Farbe.akzent.wert)
                    .accessibilityLabel(regler.art.wort)
                    .accessibilityValue(regler.wert)
                    .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_regler_" + regler.art.rawValue))
                Text(regler.wert)
                    .font(Schrift.zahl.font.monospacedDigit())
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(minWidth: Mass.tippMin, alignment: .trailing)
            }
            HStack {
                Text(regler.vonWort)
                Spacer(minLength: Abstand.mittel)
                Text(regler.bisWort)
            }
            .font(Schrift.nebentext.font.monospacedDigit())
            .foregroundStyle(Farbe.nebentext.wert)
            .padding(.leading, Mass.tippMin + Abstand.mittel)
            .padding(.trailing, Mass.tippMin + Abstand.mittel)
            .accessibilityHidden(true)
        }
    }
}
