import SwiftUI
import UIKit
import DrehKern

// Auftrag SN: der Film-Streifen des Schnitts aus festen Ebenen, gebaut wie die Timeline des Drehs (`TimelineBrett`). Beim Schieben und
// Vergrößern entsteht nichts neu: Die Bilder, die Tonkurve, die Schilder und die Griffe wandern nur. Neue Bilder kommen erst dazu, wenn
// die Ansicht in eine andere Stufe wechselt (Kern `SchnittMassstab.bildAbstandMs`), und gelesen werden sie nebenher.

/// Was auf dem Streifen steht, einmal je Stand des Films geholt.
struct SchnittInhalt {
    struct Stueck {
        let id: Kennung
        let vonMs: Int
        let bisMs: Int
        let schild: String
        let lautstaerke: Int
        let stumm: Bool
    }

    let ansicht: SchnittAnsicht
    let stuecke: [Stueck]
    let naehte: [SchnittNaht]

    init(_ a: SchnittAnsicht) {
        ansicht = a
        stuecke = a.stuecke.map {
            Stueck(id: $0.id, vonMs: $0.filmVonMs, bisMs: $0.filmBisMs, schild: a.schild(teil: $0.id),
                   lautstaerke: $0.lautstaerke, stumm: $0.stumm)
        }
        naehte = a.naehte
    }
}

/// Die festen Maße des Streifens (Soll-Bilder `schnitt_1` bis `schnitt_6`).
private enum StreifenMass {
    static let bildBreite = 62.0
    static let rund = 12.0
    static let luecke = 1.0
    static let griff = 14.0
    static let rahmen = 3.0
    static let dunkler: CGFloat = 0.45
    static let raus: CGFloat = 0.35
    static let kurve: CGFloat = 0.85
    static let schildGrund: CGFloat = 0.6
    static let schildHoehe = 20.0
    static let schildRand = 7.0
    static let schildAb = 46.0
    static let naht = 12.0
    static let nahtGewaehlt = 17.0
    static let nahtGrund: CGFloat = 0.96
    /// Näher zusammen stehen zwei Kreise nicht; der spätere wartet, bis man näher herangeht.
    static let nahtAbstand = 28.0
    /// Weiter reicht keine Fläche über den Rand hinaus (eine Stunde Film wäre sonst eine riesige Ebene).
    static let ueberstand = 48.0
}

struct SchnittBrett: UIViewRepresentable {
    let inhalt: SchnittInhalt
    let kurven: [Kennung: TonKurve]
    let bilder: FilmBilder?
    let lage: TimelineLage
    let ausschnitt: TimelineAusschnitt
    let auswahl: SchnittAuswahl
    let zug: KantenZug?
    let raus: RausGriffe?

    func makeUIView(context: Context) -> SchnittBrettAnsicht { SchnittBrettAnsicht(frame: .zero) }

    func updateUIView(_ brett: SchnittBrettAnsicht, context: Context) {
        brett.zeige(self, TimelineLook(context.environment))
    }

    static func dismantleUIView(_ brett: SchnittBrettAnsicht, coordinator: ()) { brett.verlassen() }

    /// So weit rückt ein Stück, solange eine Kante gezogen wird (ms): Hinter einem verlängerten Ende rückt alles nach rechts, vor einem
    /// verlängerten Anfang alles nach links; die Kante bleibt unter dem Finger.
    func strecke(_ stelle: Int, gezogen: Int?) -> (vonMs: Double, bisMs: Double) {
        let s = inhalt.stuecke[stelle]
        let von = Double(s.vonMs)
        let bis = Double(s.bisMs)
        guard let zug, let gezogen else { return (von, bis) }
        let um = Double(zug.umMs)
        switch zug.seite {
        case .ende:
            if stelle == gezogen { return (von, bis + um) }
            return stelle > gezogen ? (von + um, bis + um) : (von, bis)
        case .anfang:
            if stelle == gezogen { return (von - um, bis) }
            return stelle < gezogen ? (von - um, bis - um) : (von, bis)
        }
    }
}

@MainActor
final class SchnittBrettAnsicht: UIView {
    /// Ein Bild auf dem Streifen: sein Platz ab dem festen Rand des Stücks.
    private struct BildPlatz: Hashable {
        let ms: Int
        let schritt: Int
        /// Kommt beim Ziehen der Kante erst dazu.
        let neu: Bool
    }

    @MainActor
    private final class BildEbene {
        let ebene = CALayer()
        var bild: SchnittBild?
        var fertig = false
        var laeuft = false
        var versuche = 0
        var frueh = 0.0
        var runde = 0

        init() {
            ebene.contentsGravity = .resizeAspectFill
            ebene.masksToBounds = true
        }
    }

    @MainActor
    private final class StueckEbene {
        let flaeche = CALayer()
        let kurve = CAShapeLayer()
        let schleier = CALayer()
        let schildGrund = CALayer()
        let schild = TimelineWortEbene()
        var bilder: [BildPlatz: BildEbene] = [:]
        var runde = 0

        init() {
            flaeche.masksToBounds = true
            flaeche.cornerCurve = .continuous
            kurve.fillColor = nil
            kurve.lineCap = .round
            kurve.lineWidth = CGFloat(TonKurve.balkenBreite)
            kurve.zPosition = 1
            schleier.zPosition = 2
            schildGrund.zPosition = 3
            schildGrund.cornerCurve = .continuous
            schildGrund.addSublayer(schild.ebene)
            flaeche.addSublayer(kurve)
            flaeche.addSublayer(schleier)
            flaeche.addSublayer(schildGrund)
        }
    }

    @MainActor
    private final class NahtEbene {
        let kreis = CALayer()
        let zeichen = CALayer()
        var art: UebergangArt?
        var gewaehlt: Bool?
        var runde = 0

        init() {
            zeichen.contentsGravity = .center
            kreis.addSublayer(zeichen)
        }
    }

    /// So oft bekam das Brett einen neuen Ausschnitt (für den App-Test).
    private(set) var gezeigt = 0
    /// So viele Bild-Ebenen sind entstanden (für den App-Test).
    private(set) var gebaut = 0

    private let reihe = CALayer()
    private let naehteGrund = CALayer()
    private let rahmen = CAShapeLayer()
    private let rahmenPfeile = CAShapeLayer()
    private let rausFlaeche = CALayer()
    private let rausGriffe = CAShapeLayer()
    private let rausStriche = CAShapeLayer()
    private var stuecke: [Kennung: StueckEbene] = [:]
    private var naehte: [Kennung: NahtEbene] = [:]
    private var look: TimelineLook?
    private var runde = 0

    private var bilder: FilmBilder?
    /// Schon gelesene Bilder je Datei: Bis das genaue Bild da ist, steht das nächstliegende da (kein Aufblitzen beim Vergrößern).
    private var bekannt: [String: [Int: CGImage]] = [:]
    private var bekanntZahl = 0
    private var leser = 0
    private var wecker: Task<Void, Never>?

    /// So viele Bilder werden zugleich gelesen, so viele bleiben hier bekannt.
    private static let leserMax = 3
    private static let bekanntMax = 500
    /// Eine Aufnahme, die gerade erst fertig geschrieben wird, lässt sich einen Moment später lesen.
    private static let pausenMs = [1_000.0, 3_000.0]

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        rahmen.fillRule = .evenOdd
        rausGriffe.fillRule = .evenOdd
        for ebene in [rahmenPfeile, rausStriche] {
            ebene.fillColor = nil
            ebene.lineWidth = 2.5
            ebene.lineCap = .round
            ebene.lineJoin = .round
        }
        rausStriche.lineWidth = 3
        for ebene in [reihe, rausFlaeche, naehteGrund, rahmen, rahmenPfeile, rausGriffe, rausStriche] as [CALayer] {
            layer.addSublayer(ebene)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func verlassen() {
        wecker?.cancel()
        wecker = nil
        bilder = nil
    }

    func zeige(_ b: SchnittBrett, _ neuerLook: TimelineLook) {
        gezeigt += 1
        bilder = b.bilder
        sofort {
            if look != neuerLook {
                look = neuerLook
                verwirf(neuerLook)
            }
            runde += 1
            let gezogen = b.zug.flatMap { z in b.inhalt.stuecke.firstIndex { $0.id == z.teil } }
            zeigeStuecke(b, gezogen, neuerLook)
            zeigeNaehte(b, gezogen, neuerLook)
            zeigeRahmen(b, gezogen)
            zeigeRaus(b)
        }
        lies()
    }

    /// Hell statt dunkel oder fetter Text: Alle Ebenen entstehen neu.
    private func verwirf(_ look: TimelineLook) {
        for s in stuecke.values { s.flaeche.removeFromSuperlayer() }
        for n in naehte.values { n.kreis.removeFromSuperlayer() }
        stuecke = [:]
        naehte = [:]
        rahmen.fillColor = look.farbe(Farbe.akzent.ui).cgColor
        rahmenPfeile.strokeColor = look.farbe(Farbe.aufAkzent.ui).cgColor
        let rot = look.farbe(Farbe.rot.ui)
        rausFlaeche.backgroundColor = rot.withAlphaComponent(StreifenMass.raus).cgColor
        rausGriffe.fillColor = rot.cgColor
        rausStriche.strokeColor = UIColor.white.cgColor
    }

    // MARK: Stücke

    private func zeigeStuecke(_ b: SchnittBrett, _ gezogen: Int?, _ look: TimelineLook) {
        let band = b.lage.reihen[0]
        let a = b.ausschnitt
        let schritt = SchnittMassstab(punkteJeSekunde: a.punkteJeSekunde).bildAbstandMs(bildBreite: StreifenMass.bildBreite)
        for stelle in b.inhalt.stuecke.indices {
            let strecke = b.strecke(stelle, gezogen: gezogen)
            let vonX = a.x(ms: strecke.vonMs)
            let bisX = a.x(ms: strecke.bisMs)
            guard bisX > -StreifenMass.ueberstand, vonX < b.lage.breite + StreifenMass.ueberstand, bisX > vonX else { continue }
            let s = b.inhalt.stuecke[stelle]
            let e = ebene(s.id, look)
            e.runde = runde
            let links = max(vonX, -StreifenMass.ueberstand)
            let rechts = min(bisX, b.lage.breite + StreifenMass.ueberstand)
            // Am sichtbaren Rand je ein halber Punkt Luft; so schmal, wie ein Stück auch ist, bleibt etwas von ihm zu sehen.
            let luft = min(StreifenMass.luecke, (rechts - links) / 4)
            let r = CGRect(x: look.pixel(links + luft), y: look.pixel(band.y),
                           width: max(look.pixel(rechts - links - 2 * luft), 1), height: look.pixel(band.hoehe))
            e.flaeche.frame = r
            e.flaeche.cornerRadius = min(CGFloat(StreifenMass.rund), min(r.width, r.height) / 2)

            legeBilder(b, s, e, r, schritt: schritt, istGezogen: stelle == gezogen, verschobenMs: strecke.vonMs - Double(s.vonMs))
            legeKurve(b, s, e, r, links: vonX, rechts: bisX)
            e.schleier.frame = CGRect(origin: .zero, size: r.size)
            e.schleier.isHidden = b.auswahl.stueck == nil || b.auswahl.stueck == s.id
            legeSchild(b, s, e, r, links: vonX, breite: bisX - vonX, look)
        }
        for (id, e) in stuecke where e.runde != runde {
            e.flaeche.removeFromSuperlayer()
            stuecke[id] = nil
        }
    }

    private func ebene(_ id: Kennung, _ look: TimelineLook) -> StueckEbene {
        if let da = stuecke[id] { return da }
        let neu = StueckEbene()
        neu.flaeche.backgroundColor = look.farbe(Farbe.vorschau.ui).cgColor
        neu.kurve.strokeColor = UIColor.white.withAlphaComponent(StreifenMass.kurve).cgColor
        neu.schleier.backgroundColor = UIColor.black.withAlphaComponent(StreifenMass.dunkler).cgColor
        neu.schildGrund.backgroundColor = UIColor.black.withAlphaComponent(StreifenMass.schildGrund).cgColor
        reihe.addSublayer(neu.flaeche)
        stuecke[id] = neu
        return neu
    }

    /// Die Bilder hängen am Film: Verschiebt sich das Stück, wandern sie mit; an der gezogenen Kante bleiben sie stehen und das Stück
    /// deckt sie auf oder zu.
    private func legeBilder(_ b: SchnittBrett, _ s: SchnittInhalt.Stueck, _ e: StueckEbene, _ r: CGRect, schritt: Int,
                            istGezogen: Bool, verschobenMs: Double) {
        let a = b.ausschnitt
        let um = istGezogen ? 0 : verschobenMs
        let vonMs = max(s.vonMs, Int((a.ms(beiX: -StreifenMass.ueberstand) - um).rounded(.down)))
        let bisMs = min(s.bisMs, Int((a.ms(beiX: b.lage.breite + StreifenMass.ueberstand) - um).rounded(.up)))
        if bisMs > vonMs {
            for k in b.inhalt.ansicht.film.bildStellen(abstandMs: schritt, sicht: vonMs..<bisMs) {
                let platz = BildPlatz(ms: k.filmMs - s.vonMs, schritt: schritt, neu: false)
                lege(bild(platz, in: e), k.bild, vonMs: Double(k.filmMs) + um, dauerMs: k.dauerMs, a, r)
            }
        }
        if istGezogen, let zug = b.zug, zug.umMs > 0 {
            var ab = 0
            while ab < zug.umMs {
                let bis = min(ab + schritt, zug.umMs)
                let platz = BildPlatz(ms: ab, schritt: schritt, neu: true)
                let neu = b.inhalt.ansicht.kantenBild(teil: s.id, seite: zug.seite, umMs: ab + (bis - ab) / 2)
                let filmMs = zug.seite == .ende ? s.bisMs + ab : s.vonMs - bis
                // Einmal gewählt, bleibt das Bild: Es soll nicht mit jedem Bild der Bewegung wechseln.
                let k = bild(platz, in: e)
                lege(k, k.bild ?? neu, vonMs: Double(filmMs), dauerMs: bis - ab, a, r)
                ab = bis
            }
        }
        for (platz, k) in e.bilder where k.runde != runde {
            k.ebene.removeFromSuperlayer()
            e.bilder[platz] = nil
        }
    }

    private func bild(_ platz: BildPlatz, in e: StueckEbene) -> BildEbene {
        if let da = e.bilder[platz] { return da }
        let neu = BildEbene()
        gebaut += 1
        e.flaeche.addSublayer(neu.ebene)
        e.bilder[platz] = neu
        return neu
    }

    private func lege(_ e: BildEbene, _ bild: SchnittBild?, vonMs: Double, dauerMs: Int, _ a: TimelineAusschnitt, _ r: CGRect) {
        e.runde = runde
        guard let look else { return }
        let links = look.pixel(a.x(ms: vonMs)) - r.minX
        let rechts = look.pixel(a.x(ms: vonMs + Double(dauerMs))) - r.minX
        e.ebene.frame = CGRect(x: links, y: 0, width: max(rechts - links, 0), height: r.height)
        guard e.bild != bild else { return }
        e.bild = bild
        e.fertig = false
        e.versuche = 0
        e.frueh = 0
        guard let bild else {
            e.ebene.contents = nil
            return
        }
        if let fest = bilder?.beispiel(bild) {
            e.ebene.contents = fest.bild
            e.fertig = true
        } else if let genau = bekannt[bild.dateiname]?[bild.ms] {
            e.ebene.contents = genau
            e.fertig = true
        } else if let nah = bekannt[bild.dateiname]?.min(by: { abs($0.key - bild.ms) < abs($1.key - bild.ms) }) {
            e.ebene.contents = nah.value
        }
    }

    private func legeKurve(_ b: SchnittBrett, _ s: SchnittInhalt.Stueck, _ e: StueckEbene, _ r: CGRect, links: Double, rechts: Double) {
        e.kurve.frame = CGRect(origin: .zero, size: r.size)
        guard let kurve = b.kurven[s.id] else {
            e.kurve.path = nil
            return
        }
        // Wird der Anfang gezogen, bleibt der Ton am Film stehen wie die Bilder.
        let zug = b.zug?.teil == s.id && b.zug?.seite == .anfang ? b.zug : nil
        let anker = zug == nil ? links : b.ausschnitt.x(ms: Double(s.vonMs))
        let mitteY = Double(r.height) - TonKurve.vomBoden
        let weg = CGMutablePath()
        for k in kurve.balken(links: anker, rechts: rechts, punkteJeSekunde: b.ausschnitt.punkteJeSekunde,
                              vonX: max(links, Double(r.minX)), bisX: Double(r.maxX), lautstaerke: s.lautstaerke, stumm: s.stumm) {
            let x = k.x - Double(r.minX)
            // Die runden Enden zählen zur Höhe.
            let halb = max(k.hoehe - TonKurve.balkenBreite, 0.1) / 2
            weg.move(to: CGPoint(x: x, y: mitteY - halb))
            weg.addLine(to: CGPoint(x: x, y: mitteY + halb))
        }
        e.kurve.path = weg
    }

    /// „2.1 b“ klein auf dem Stück; bei schmalen Stücken fehlt es. Ist der Anfang aus dem Bild, bleibt es am Rand stehen.
    private func legeSchild(_ b: SchnittBrett, _ s: SchnittInhalt.Stueck, _ e: StueckEbene, _ r: CGRect, links: Double, breite: Double,
                            _ look: TimelineLook) {
        let groesse = 12.0
        let schrift = TimelineSchrift.breite(s.schild, groesse, .semibold)
        let kapsel = schrift + 14
        let ab = max(links + StreifenMass.schildRand, TimelineLage.weich)
        let passt = breite > StreifenMass.schildAb && ab + kapsel + StreifenMass.schildRand <= links + breite && !s.schild.isEmpty
        e.schildGrund.isHidden = !passt
        guard passt else { return }
        e.schildGrund.frame = CGRect(x: look.pixel(ab) - r.minX, y: 5, width: look.pixel(kapsel), height: StreifenMass.schildHoehe)
        e.schildGrund.cornerRadius = StreifenMass.schildHoehe / 2
        e.schild.zeige(TimelineWort(text: s.schild, groesse: groesse, gewicht: .semibold, farbe: .text), look)
        e.schild.lege(x: 7, mitteY: StreifenMass.schildHoehe / 2, look)
    }

    // MARK: Übergänge

    private func zeigeNaehte(_ b: SchnittBrett, _ gezogen: Int?, _ look: TimelineLook) {
        let band = b.lage.reihen[0]
        let gewaehltesStueck = b.auswahl.stueck
        var letztes = -Double.infinity
        for (stelle, n) in b.inhalt.naehte.enumerated() {
            let x = b.ausschnitt.x(ms: b.strecke(stelle + 1, gezogen: gezogen).vonMs)
            let gewaehlt = b.auswahl == .schnittstelle(n.teilId)
            guard x > 10, x < b.lage.breite - 10, gewaehlt || x - letztes >= StreifenMass.nahtAbstand else { continue }
            // Am gewählten Stück sind dort die Griffe.
            if let g = gewaehltesStueck, n.teilId == g || n.vorherTeilId == g { continue }
            letztes = x
            let e = naht(n.teilId)
            e.runde = runde
            let halb = gewaehlt ? StreifenMass.nahtGewaehlt : StreifenMass.naht
            e.kreis.frame = CGRect(x: look.pixel(x - halb), y: look.pixel(band.y + band.hoehe / 2 + 4 - halb),
                                   width: 2 * halb, height: 2 * halb)
            guard e.art != n.art || e.gewaehlt != gewaehlt else { continue }
            e.art = n.art
            e.gewaehlt = gewaehlt
            e.kreis.cornerRadius = halb
            e.kreis.borderWidth = 1.5
            e.kreis.borderColor = look.farbe(Farbe.akzent.ui).cgColor
            let grund = gewaehlt ? look.farbe(Farbe.akzent.ui) : look.farbe(Farbe.karteInnen.ui).withAlphaComponent(StreifenMass.nahtGrund)
            e.kreis.backgroundColor = grund.cgColor
            e.kreis.zPosition = gewaehlt ? 1 : 0
            e.zeichen.contentsScale = look.skala
            e.zeichen.contents = Self.zeichen(n.art, groesse: gewaehlt ? 15 : 11,
                                              farbe: look.farbe(gewaehlt ? Farbe.aufAkzent.ui : Farbe.akzent.ui), look)
            e.zeichen.frame = CGRect(x: 0, y: 0, width: 2 * halb, height: 2 * halb)
        }
        for (id, e) in naehte where e.runde != runde {
            e.kreis.removeFromSuperlayer()
            naehte[id] = nil
        }
    }

    private func naht(_ id: Kennung) -> NahtEbene {
        if let da = naehte[id] { return da }
        let neu = NahtEbene()
        naehteGrund.addSublayer(neu.kreis)
        naehte[id] = neu
        return neu
    }

    /// Ein harter Schnitt: zwei Dreiecke, die sich berühren (Soll-Bild); sonst das Zeichen des Übergangs.
    private static func zeichen(_ art: UebergangArt, groesse: CGFloat, farbe: UIColor, _ look: TimelineLook) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = look.skala
        format.opaque = false
        guard art == .schnitt else {
            let einstellung = UIImage.SymbolConfiguration(pointSize: groesse, weight: .semibold)
            guard let symbol = UIImage(systemName: art.symbol, withConfiguration: einstellung)?
                .withTintColor(farbe, renderingMode: .alwaysOriginal) else { return nil }
            return UIGraphicsImageRenderer(size: symbol.size, format: format).image { _ in symbol.draw(at: .zero) }.cgImage
        }
        let mass = CGSize(width: groesse * 1.2, height: groesse)
        return UIGraphicsImageRenderer(size: mass, format: format).image { bild in
            let weg = CGMutablePath()
            weg.move(to: CGPoint(x: 0, y: 1))
            weg.addLine(to: CGPoint(x: mass.width / 2, y: mass.height / 2))
            weg.addLine(to: CGPoint(x: 0, y: mass.height - 1))
            weg.closeSubpath()
            weg.move(to: CGPoint(x: mass.width, y: 1))
            weg.addLine(to: CGPoint(x: mass.width / 2, y: mass.height / 2))
            weg.addLine(to: CGPoint(x: mass.width, y: mass.height - 1))
            weg.closeSubpath()
            bild.cgContext.setFillColor(farbe.cgColor)
            bild.cgContext.addPath(weg)
            bild.cgContext.fillPath()
        }.cgImage
    }

    // MARK: Rahmen und Griffe

    /// Der weiße Rahmen des gewählten Stücks mit je einem Griff außen; bei „Stelle raus“ gehört die Bühne den roten Griffen.
    private func zeigeRahmen(_ b: SchnittBrett, _ gezogen: Int?) {
        guard b.raus == nil, let teil = b.auswahl.stueck,
              let stelle = b.inhalt.stuecke.firstIndex(where: { $0.id == teil }) else {
            rahmen.path = nil
            rahmenPfeile.path = nil
            return
        }
        let strecke = b.strecke(stelle, gezogen: gezogen)
        let von = b.ausschnitt.x(ms: strecke.vonMs)
        let bis = b.ausschnitt.x(ms: strecke.bisMs)
        guard let platz = griffFlaeche(von, bis, b.lage) else {
            rahmen.path = nil
            rahmenPfeile.path = nil
            return
        }
        let innen = platz.insetBy(dx: StreifenMass.griff, dy: StreifenMass.rahmen)
        rahmen.path = Self.weg(aussen: platz, innen: innen)
        let pfeile = CGMutablePath()
        for (mitte, richtung) in [(platz.minX + StreifenMass.griff / 2, 1.0), (platz.maxX - StreifenMass.griff / 2, -1.0)] {
            pfeile.move(to: CGPoint(x: mitte + 2 * richtung, y: platz.midY - 5))
            pfeile.addLine(to: CGPoint(x: mitte - 2 * richtung, y: platz.midY))
            pfeile.addLine(to: CGPoint(x: mitte + 2 * richtung, y: platz.midY + 5))
        }
        rahmenPfeile.path = pfeile
    }

    private func zeigeRaus(_ b: SchnittBrett) {
        guard let r = b.raus else {
            rausFlaeche.isHidden = true
            rausGriffe.path = nil
            rausStriche.path = nil
            return
        }
        let von = b.ausschnitt.x(ms: Double(r.vonMs))
        let bis = b.ausschnitt.x(ms: Double(r.bisMs))
        guard let platz = griffFlaeche(von, bis, b.lage) else {
            rausFlaeche.isHidden = true
            rausGriffe.path = nil
            rausStriche.path = nil
            return
        }
        rausFlaeche.isHidden = false
        rausFlaeche.frame = platz.insetBy(dx: StreifenMass.griff, dy: 2)
        let griffe = CGMutablePath()
        let striche = CGMutablePath()
        for x in [platz.minX, platz.maxX - StreifenMass.griff] {
            let griff = CGRect(x: x, y: platz.minY, width: StreifenMass.griff, height: platz.height)
            griffe.addPath(Rundung.rund(7).path(in: griff).cgPath)
            striche.move(to: CGPoint(x: griff.midX, y: griff.midY - 7.5))
            striche.addLine(to: CGPoint(x: griff.midX, y: griff.midY + 7.5))
        }
        rausGriffe.path = griffe
        rausStriche.path = striche
    }

    /// Von Griff zu Griff; nil = ganz aus dem Bild. Weit draußen wird die Fläche gekappt, die Griffe liegen dann nicht im Bild.
    private func griffFlaeche(_ von: Double, _ bis: Double, _ lage: TimelineLage) -> CGRect? {
        let links = max(von - StreifenMass.griff, -StreifenMass.ueberstand)
        let rechts = min(bis + StreifenMass.griff, lage.breite + StreifenMass.ueberstand)
        guard rechts - links > 2 * StreifenMass.griff, rechts > 0, links < lage.breite else { return nil }
        let band = lage.reihen[0]
        return CGRect(x: links, y: band.y - 2, width: rechts - links, height: band.hoehe + 4)
    }

    private static func weg(aussen: CGRect, innen: CGRect) -> CGPath {
        let weg = CGMutablePath()
        weg.addPath(Rundung.rund(10).path(in: aussen).cgPath)
        weg.addPath(Rundung.rund(min(8, innen.width / 2)).path(in: innen).cgPath)
        return weg
    }

    // MARK: Bilder lesen

    /// Liest nur, was gerade auf dem Streifen steht; was hinausgeschoben wurde, wird nicht mehr geholt.
    private func lies() {
        guard let bilder, let look else { return }
        let jetzt = TimelineLauf.uhr
        var spaeter: Double?
        suche: for s in stuecke.values {
            for e in s.bilder.values where !e.fertig && !e.laeuft {
                guard let bild = e.bild else { continue }
                guard e.frueh <= jetzt else {
                    spaeter = min(spaeter ?? e.frueh, e.frueh)
                    continue
                }
                guard leser < Self.leserMax else { break suche }
                e.laeuft = true
                leser += 1
                let kante = max(CGFloat(StreifenMass.bildBreite), s.flaeche.bounds.height) * look.skala * 1.8
                Task { [weak self] in
                    let daten = await bilder.bild(bild, kante: kante.rounded(), genau: false)
                    self?.angekommen(e, bild, daten?.bild)
                }
            }
        }
        if let spaeter, wecker == nil {
            wecker = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(max(Int(spaeter - jetzt), 0) + 20))
                guard !Task.isCancelled, let self else { return }
                self.wecker = nil
                self.lies()
            }
        }
    }

    private func angekommen(_ e: BildEbene, _ bild: SchnittBild, _ neu: CGImage?) {
        leser -= 1
        e.laeuft = false
        if let neu {
            if bekanntZahl >= Self.bekanntMax {
                bekannt = [:]
                bekanntZahl = 0
            }
            bekannt[bild.dateiname, default: [:]][bild.ms] = neu
            bekanntZahl += 1
        }
        if e.bild == bild {
            if let neu {
                sofort { e.ebene.contents = neu }
                e.fertig = true
            } else if e.versuche < Self.pausenMs.count {
                e.frueh = TimelineLauf.uhr + Self.pausenMs[e.versuche]
                e.versuche += 1
            } else {
                e.fertig = true
            }
        }
        lies()
    }
}
