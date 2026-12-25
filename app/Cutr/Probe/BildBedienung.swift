import SwiftUI
import DrehKern

// Auftrag KB: alles, womit man die Kamera direkt im Bild bedient (`plan/soll_dreh/soll_1`, während der Aufnahme `soll_2`): rechts die
// vier Hilfen, unten Wenden, Zoom und Werte. Die Plätze rechnet der Kern (`DrehAufteilung`); die leere Fläche dazwischen gehört dem
// Bild (Tippen, lange drücken, zwei Finger). Zurück, Dreh | Schnitt, die rote Zeit und die Buchstaben mehrerer Kameras gehören der
// Dreh-Seite (`DrehBildFlaeche`).

struct BildBedienung: View {
    /// Die Werte dieser Kamera; nil = keine einstellbare Kamera.
    let kamera: KameraBlattDaten?
    /// Das Blatt mit den Werten (es liegt unten über der Seite, die Seite zeichnet es).
    @Binding var blattOffen: Bool
    let hilfen: Set<AufnahmeBildHilfe>
    let hilfenSetzen: (Set<AufnahmeBildHilfe>) -> Void
    /// Vorn oder hinten; nil = geht jetzt nicht (während der Aufnahme, bei mehreren Kameras): Dann steht der Knopf nicht da.
    let wenden: (() -> Void)?
    /// Die Aufnahme läuft (Soll-Bild 2: Zoom und Werte bleiben, die Hilfen treten zurück).
    let laeuft: Bool
    /// Wo was steht, in Punkten der ganzen Seite; jede Fläche ist mindestens 44 hoch und überlappt keine andere (Kern `DrehAufteilung`).
    let plaetze: DrehBildPlaetze

    /// Der Name der zuletzt angetippten Hilfe steht kurz neben ihr.
    @State private var name: Name?

    private struct Name: Hashable {
        let platz: Int
        let hilfe: AufnahmeBildHilfe
        /// Zählt weiter, damit ein zweiter Tipp auf dieselbe Hilfe die Zeit neu beginnt.
        let nummer: Int
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Mit offenem Blatt bleibt das Bild frei bis auf den Zoom (Soll-Bild 4).
            if !blattOffen {
                vierHilfen
                    .transition(.opacity)
                if let name { schild(name) }
                if let wenden {
                    Taste(haptik: .leicht, aktion: wenden) {
                        BildZeichenKreis(zeichen: BildZeichen(.wenden))
                    }
                    .accessibilityLabel("Kamera vorn oder hinten")
                    .accessibilityIdentifier(Bedienkennung.film("wenden"))
                    .platz(plaetze.wenden)
                    .transition(.opacity)
                }
                if let kamera {
                    KameraBlattKnopf(stand: kamera.stand, offen: $blattOffen)
                        .platz(plaetze.werte)
                        .transition(.opacity)
                }
            }
            if let kamera {
                ZoomKapsel(stand: kamera.stand, platz: plaetze.zoom, wertPlatz: plaetze.zoomWert)
            }
        }
        .task(id: name) {
            guard name != nil else { return }
            try? await Task.sleep(for: .milliseconds(Self.nameMs))
            guard !Task.isCancelled else { return }
            Bewegung.mit(.wechsel) { name = nil }
        }
        .onChange(of: blattOffen) { name = nil }
    }

    // MARK: Hilfen

    private var vierHilfen: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(AufnahmeBildHilfe.imBild.enumerated()), id: \.element) { nummer, hilfe in
                if plaetze.hilfen.indices.contains(nummer) {
                    Taste(haptik: .auswahl, aktion: { schalten(hilfe, platz: nummer) }) {
                        BildZeichenKreis(zeichen: BildZeichen(hilfe), aktiv: hilfen.contains(hilfe), leise: laeuft)
                    }
                    .accessibilityLabel(hilfe.wort)
                    .accessibilityHint(hilfe.zeile)
                    .accessibilityAddTraits(hilfen.contains(hilfe) ? .isSelected : [])
                    .accessibilityIdentifier(Bedienkennung.aufnahme("hilfe_" + hilfe.rawValue))
                    .platz(plaetze.hilfen[nummer])
                }
            }
        }
    }

    private func schalten(_ hilfe: AufnahmeBildHilfe, platz: Int) {
        hilfenSetzen(AufnahmeBildHilfe.umschalten(hilfen, hilfe))
        Bewegung.mit(.wechsel) { name = Name(platz: platz, hilfe: hilfe, nummer: (name?.nummer ?? 0) + 1) }
    }

    private func schild(_ name: Name) -> some View {
        Text(name.hilfe.wort)
            .font(Schrift.dreh(14, .semibold))
            .foregroundStyle(Farbe.text.wert)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, Abstand.normal)
            .frame(minHeight: Self.schildHoehe)
            .background(Farbe.karte.wert.opacity(BildKreis.glas), in: Capsule())
            .platz(plaetze.hilfeName(name.platz), ausrichtung: .trailing)
            .id(name.platz)
            .transition(.opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private static let nameMs = 1200
    private static let schildHoehe: CGFloat = 32
}

// MARK: - Zoom

/// Die Zoom-Kapsel. Tippen: Das Bild gleitet zur Zahl. Halten oder ziehen: Aus den Zahlen wird ein Lineal, und der Zoom folgt fein dem
/// Finger. Beim Ziehen zeichnet sich nur diese Ansicht neu; zur Kamera geht je Bild höchstens ein Wert (`EchteKamera`).
struct ZoomKapsel: View {
    let stand: KameraBlattStand
    /// Der ganze Platz (die Kapsel ist so breit wie ihre Zahlen, beim Ziehen ganz).
    let platz: BildRechteck
    /// Hier steht beim Ziehen der Wert, über dem Finger.
    let wertPlatz: BildRechteck
    /// Für den Katalog: so sieht es beim Ziehen aus.
    var immerLineal = false

    @GestureState private var beruehrt = false
    @State private var zug: Zug?

    /// Eine Berührung der Kapsel, von unten bis los.
    private struct Zug {
        /// So weit ist der Finger seit dem Aufsetzen gewandert.
        var weg = 0.0
        var hoch = 0.0
        /// Ab hier wird gezogen: Zoom und Weg in diesem Moment (nil = noch ein Tipp).
        var ab: Double?
        var abWeg = 0.0
        /// Was zuletzt an die Kamera ging.
        var letzte = 1.0
    }

    private var zieht: Bool { immerLineal || zug?.ab != nil }

    var body: some View {
        if let ansicht = stand.zoom.ansicht, ansicht.brauchbar {
            let breite = zieht ? platz.breite : Self.breite(ansicht, hoechstens: platz.breite)
            ZStack(alignment: .topLeading) {
                kapsel(ansicht, breite: breite)
                    .platz(platz)
                if zieht {
                    Text(ansicht.wort)
                        .font(Schrift.dreh(15, .bold).monospacedDigit())
                        .foregroundStyle(BildFarbe.gewaehlt.wert)
                        .lineLimit(1)
                        .frame(width: CGFloat(wertPlatz.breite), height: CGFloat(wertPlatz.hoehe))
                        .background(Farbe.karte.wert.opacity(BildKreis.glas), in: Capsule())
                        .platz(wertPlatz)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .animation(Bewegung.wechsel.animation, value: zieht)
            // Der Finger liegt still auf der Kapsel: Nach einem Moment beginnt das feine Ziehen auch ohne Weg.
            .task(id: beruehrt) {
                guard beruehrt else { return }
                try? await Task.sleep(for: .milliseconds(Self.haltenMs))
                guard !Task.isCancelled, zug != nil, zug?.ab == nil else { return }
                zugBeginnen()
            }
            .onChange(of: beruehrt) { _, jetzt in
                // Das iPhone hat die Berührung abgebrochen (Anruf, Kontrollzentrum): sauber zu Ende bringen.
                if !jetzt { zugBeenden() }
            }
            .onDisappear { zugBeenden() }
        }
    }

    private func kapsel(_ ansicht: ZoomAnsicht, breite: Double) -> some View {
        ZStack {
            if zieht {
                lineal(ansicht)
                    .transition(.opacity)
            } else {
                zahlen(ansicht)
                    .transition(.opacity)
            }
        }
        .frame(width: CGFloat(breite), height: Self.hoehe)
        .background(Farbe.karte.wert.opacity(BildKreis.glas), in: Capsule())
        .clipShape(Capsule())
        .frame(width: CGFloat(platz.breite), height: CGFloat(platz.hoehe))
        // Nur die sichtbare Kapsel nimmt den Finger an, daneben gehört er dem Bild.
        .contentShape(Path(CGRect(x: (platz.breite - breite) / 2, y: 0, width: breite, height: platz.hoehe)))
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .updating($beruehrt) { _, liegt, _ in liegt = true }
                .onChanged { wert in bewegt(Double(wert.translation.width), hoch: Double(wert.translation.height)) }
                .onEnded { wert in losgelassen(Double(wert.startLocation.x), ansicht: ansicht, breite: breite) })
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Zoom")
        .accessibilityIdentifier(Bedienkennung.aufnahme("zoom"))
    }

    private func zahlen(_ ansicht: ZoomAnsicht) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(ansicht.stufen.enumerated()), id: \.offset) { nummer, stufe in
                Text(stufe.wort)
                    .font(stufe.gewaehlt ? Schrift.dreh(14, .bold) : Schrift.dreh(13, .medium))
                    .monospacedDigit()
                    .foregroundStyle(stufe.gewaehlt ? BildFarbe.gewaehlt.wert : Farbe.text.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: Self.kreis, height: Self.kreis)
                    .background(stufe.gewaehlt ? BildFarbe.zoomGrund.wert : Color.clear, in: Circle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Zoom " + stufe.wort)
                    .accessibilityAddTraits(stufe.gewaehlt ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { stand.springen(stufe.anzeige) }
                    .accessibilityIdentifier(Bedienkennung.aufnahme("zoom_" + String(nummer)))
            }
        }
        .padding(.horizontal, Abstand.winzig / 2)
    }

    private func lineal(_ ansicht: ZoomAnsicht) -> some View {
        Canvas { zeichnung, groesse in
            for strich in ansicht.striche(breite: Double(groesse.width)) {
                let hoch: CGFloat = strich.gross ? 16 : 9
                let balken = CGRect(x: CGFloat(strich.x) - 0.75, y: (groesse.height - hoch) / 2, width: 1.5, height: hoch)
                zeichnung.fill(Path(balken), with: .color(Farbe.text.wert.opacity(strich.gross ? 0.95 : 0.5)))
            }
            let zeiger = CGRect(x: groesse.width / 2 - 1.25, y: (groesse.height - 26) / 2, width: 2.5, height: 26)
            zeichnung.fill(Path(zeiger), with: .color(BildFarbe.gewaehlt.wert))
        }
        .accessibilityHidden(true)
    }

    // MARK: Finger

    private func bewegt(_ weg: Double, hoch: Double) {
        var z = zug ?? Zug()
        z.weg = weg
        z.hoch = hoch
        zug = z
        if z.ab == nil {
            guard abs(weg) > Self.ziehenAb else { return }
            zugBeginnen()
        }
        folgen()
    }

    private func zugBeginnen() {
        guard var z = zug, let ab = stand.zoomAnfangen() else { return }
        z.ab = ab
        z.abWeg = z.weg
        z.letzte = ab
        zug = z
        Haptik.gib(.leicht)
    }

    private func folgen() {
        guard var z = zug, let ab = z.ab, let ansicht = stand.zoom.ansicht else { return }
        let ziel = KameraRegel.gezogen(von: ab, weg: z.weg - z.abWeg, ansicht)
        guard ziel != z.letzte else { return }
        if ansicht.ueberStufe(von: z.letzte, nach: ziel) { Haptik.gib(.auswahl) }
        z.letzte = ziel
        zug = z
        stand.zoomen(ziel, fertig: false)
    }

    private func losgelassen(_ x: Double, ansicht: ZoomAnsicht, breite: Double) {
        if let z = zug, z.ab == nil, abs(z.hoch) < Double(Mass.tippMin),
           let stufe = ansicht.stufe(bei: x - (platz.breite - breite) / 2, breite: breite) {
            Haptik.gib(.auswahl)
            stand.springen(stufe.anzeige)
        }
        zugBeenden()
    }

    /// Jeder begonnene Zug endet genau einmal, auch wenn das iPhone ihn abbricht.
    private func zugBeenden() {
        guard let z = zug else { return }
        zug = nil
        if z.ab != nil { stand.zoomen(z.letzte, fertig: true) }
    }

    // MARK: Maße (Soll-Bild 1)

    private static func breite(_ ansicht: ZoomAnsicht, hoechstens: Double) -> Double {
        min(hoechstens, max(Double(Mass.tippMin), Double(ansicht.stufen.count) * 39))
    }

    /// So hoch wie Wenden und Werte daneben (Nachtrag 1; das Soll-Bild hat hier 40 und 34).
    private static let hoehe = Mass.schalterHoehe
    private static let kreis: CGFloat = 32
    private static let ziehenAb = 8.0
    private static let haltenMs = 300
}

// MARK: - Werte

/// „4K · 25“ unten rechts im Bild: öffnet das Kamera-Blatt.
struct KameraBlattKnopf: View {
    let stand: KameraBlattStand
    @Binding var offen: Bool

    var body: some View {
        if let kurz = stand.ansicht?.kurz {
            Taste(haptik: .leicht, aktion: { Bewegung.mit(.ueberlagerung) { offen.toggle() } }) {
                Text(kurz)
                    .font(Schrift.dreh(14, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Farbe.text.wert)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, Abstand.mittel)
                    .frame(width: Self.breite, height: Mass.schalterHoehe)
                    .background(Farbe.karte.wert.opacity(BildKreis.glas), in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Kamera, " + kurz)
            .accessibilityHint("Öffnet Auflösung, Belichtung, Fokus und mehr")
            .accessibilityIdentifier(Bedienkennung.aufnahme("kamera_zeichen"))
        }
    }

    private static let breite: CGFloat = 114
}
