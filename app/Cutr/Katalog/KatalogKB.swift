import SwiftUI
import UIKit
import DrehKern

/// Katalog-Einträge zu Auftrag KB: die Kamera-Hilfen über einem echten Foto (der Simulator hat keine Kamera), das Kamera-Blatt mit
/// verschiedenen offenen Zeilen und die Zoom-Kapsel beim Ziehen. Schärfe und Zu hell rechnet dieselbe Regel wie auf dem iPhone
/// (`BildHilfenAnalyse`), gezeichnet von derselben Ansicht (`KameraHilfenAnsicht`).
enum KatalogKB {
    @MainActor
    static var eintraege: [KatalogEintrag] {
        [
            eintrag("kamera_schaerfe", zustand: "„Schärfe“ ist an: Die Kanten der scharfen Flocke leuchten grün, der unscharfe Hintergrund nicht") {
                seite([.schaerfe])
            },
            eintrag("kamera_zu_hell", zustand: "„Zu hell“ ist an: dunkle Streifen genau auf dem überbelichteten Schnee unten links, sonst nirgends") {
                seite([.zebra])
            },
            eintrag("kamera_waage_schief", zustand: "Die Wasserwaage, das iPhone ist drei Grad verdreht: Die weiße Linie steht schräg zu den Marken") {
                seite([.waage], waage: WaageAnzeige(abweichung: 3, quer: false, gerade: false))
            },
            eintrag("kamera_waage_gerade", zustand: "Die Wasserwaage, das iPhone steht gerade: eine durchgehende gelbe Linie") {
                seite([.waage], waage: WaageAnzeige(abweichung: 0, quer: false, gerade: true))
            },
            eintrag("kamera_alle_61", zustand: "Alle vier Hilfen an auf 6,1 Zoll (393 × 852 Punkte, oben links gezeichnet): Hilfen, Zoom, Werte und Wenden berühren sich nicht") {
                seite(alle, waage: gerade, schirm: klein)
            },
            eintrag("kamera_alle_61_gross", zustand: "Wie kamera_alle_61 mit der größten Schrift: Hilfen, Zoom, Werte und Wenden berühren sich nicht") {
                seite(alle, waage: gerade, schirm: klein).dynamicTypeSize(.accessibility5)
            },
            eintrag("kamera_blatt_fokus", zustand: "Das Kamera-Blatt mit offener Zeile „Fokus“: Automatisch und ein Regler; das Bild bleibt frei") {
                seite([], blatt: .fokus)
            },
            eintrag("kamera_blatt_weiss", zustand: "Das Kamera-Blatt mit offener Zeile „Weißabgleich“: Automatisch und ein Regler") {
                seite([], blatt: .weiss)
            },
            eintrag("kamera_blatt_61_gross", zustand: "Das Kamera-Blatt auf 6,1 Zoll mit der größten Schrift: Es lässt sich schieben, nichts überlappt") {
                seite([], blatt: .belichtung, schirm: klein).dynamicTypeSize(.accessibility5)
            },
            eintrag("kamera_zoom_ziehen", zustand: "Die Zoom-Kapsel beim feinen Ziehen: Lineal mit gelbem Zeiger, darüber der Wert") {
                zoomZiehen()
            },
        ]
    }

    private static let alle: Set<AufnahmeBildHilfe> = [.gitter, .waage, .zebra, .schaerfe]
    private static let gerade = WaageAnzeige(abweichung: 0, quer: false, gerade: true)
    /// Das iPhone mit 6,1 Zoll, oben links in das größere Bild gezeichnet.
    private static let klein = DrehBildschirm(breite: 393, hoehe: 852, obenFrei: 59, untenFrei: 34)

    // MARK: - Die Seiten

    @MainActor
    private static func seite(_ hilfen: Set<AufnahmeBildHilfe>, waage: WaageAnzeige? = nil, blatt: KameraFeld? = nil,
                              schirm: DrehBildschirm? = nil) -> FilmSeitenAnsicht {
        let eingabe = DrehSollBeispiel.bereit(geraete: [KatalogFP.einIPhone(nimmtAuf: false)])
        return FilmSeitenAnsicht(
            stand: FilmSeite.bauen(eingabe), mitPlan: true, kamera: AnyView(foto(hilfen, waage: waage)),
            film: AnyView(AufnahmeBildPlatzhalter()), takes: DrehSollBeispiel.takes, kameraBlatt: KatalogFP.kameraBlatt(),
            bildHilfen: hilfen, massstab: DrehSollBeispiel.massstab, aktionen: FilmSeitenAktionen(wenden: {}),
            kameraBlattVorgabe: blatt, bildschirmVorgabe: schirm)
    }

    /// Nur das Bild mit der Kapsel, an ihrem Platz auf dem iPhone des Soll-Bildes.
    @MainActor
    private static func zoomZiehen() -> some View {
        let platz = DrehAufteilung.rechnen(DrehAufteilungEingabe(breite: 440, hoehe: 956, obenFrei: 62, untenFrei: 34))
        return ZStack(alignment: .topLeading) {
            Farbe.hintergrund.wert
            foto([], waage: nil)
                .platz(platz.bild, rund: Radius.drehBox)
            ZoomKapsel(stand: KatalogFP.kameraBlatt().stand, platz: platz.imBild.zoom, wertPlatz: platz.imBild.zoomWert, immerLineal: true)
        }
        .ignoresSafeArea()
    }

    // MARK: - Das Foto

    @MainActor
    private static func foto(_ hilfen: Set<AufnahmeBildHilfe>, waage: WaageAnzeige?) -> some View {
        ZStack {
            if let bild {
                // Auf der ganzen Fläche, wie die Vorschau der Kamera: Was übersteht, wird abgeschnitten.
                Farbe.vorschau.wert
                    .overlay { Image(uiImage: bild).resizable().scaledToFill() }
                    .clipped()
            } else {
                AufnahmeBildPlatzhalter()
            }
            KameraHilfenBild(ebene: ebene(hilfen), waage: waage)
        }
    }

    @MainActor
    private static let bild: UIImage? = Bundle.main.url(forResource: "schneeflocke", withExtension: "jpg")
        .flatMap { UIImage(contentsOfFile: $0.path) }

    /// Die Helligkeit des Fotos, wie die Kamera sie liefert: ein Byte je Bildpunkt.
    @MainActor
    private static func ebene(_ hilfen: Set<AufnahmeBildHilfe>) -> BildHilfenEbene? {
        guard AufnahmeBildHilfe.brauchtBilder(hilfen), let quelle = bild?.cgImage else { return nil }
        let breite = quelle.width, hoehe = quelle.height
        var hell = [UInt8](repeating: 0, count: breite * hoehe)
        let ergebnis: BildHilfenErgebnis? = hell.withUnsafeMutableBytes { speicher in
            guard let basis = speicher.baseAddress,
                  let flaeche = CGContext(
                    data: basis, width: breite, height: hoehe, bitsPerComponent: 8, bytesPerRow: breite,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
            flaeche.draw(quelle, in: CGRect(x: 0, y: 0, width: breite, height: hoehe))
            return BildHilfenAnalyse.auswerten(
                UnsafePointer(basis.assumingMemoryBound(to: UInt8.self)), breite: breite, hoehe: hoehe, zeilenBytes: breite,
                zebra: hilfen.contains(.zebra), schaerfe: hilfen.contains(.schaerfe))
        }
        guard let gerechnet = ergebnis else { return nil }
        return BildHilfenEbene(BildHilfenStand.vorschau(
            format: KameraFormat(breite: breite, hoehe: hoehe, bildrate: 25, codec: "hevc", istZiel: true), vorschauWinkel: 0,
            spiegeln: false, zebraRoh: gerechnet.zebra, schaerfeRoh: gerechnet.schaerfe, hinweis: nil))
    }

    @MainActor
    private static func eintrag<Seite: View>(
        _ name: String,
        zustand: String,
        @ViewBuilder baue: @escaping @MainActor () -> Seite
    ) -> KatalogEintrag {
        KatalogEintrag(name: name, seite: "Kamera", zustand: zustand, modus: .dunkel) {
            AnyView(baue().environment(AppZustand.beispiel()).environment(\.ohneBewegung, true))
        }
    }
}
