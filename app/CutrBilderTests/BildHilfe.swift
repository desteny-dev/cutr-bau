import XCTest
import SwiftUI
import UIKit
import SnapshotTesting
@testable import Cutr

/// Hilfen zum Zeichnen (Auftrag VB1, vorher in `BilderTests`): ein Bild einer Ansicht in einer Geräte-Größe zeichnen,
/// prüfen und schreiben. Ein zweiter Test kann damit ein Bild schreiben, ohne den Katalog zu berühren.
/// Ziel-Ordner: Umgebung `BILDER_ORDNER` (beim Aufruf als `TEST_RUNNER_BILDER_ORDNER=…` an xcodebuild),
/// sonst ein Ordner im Temp-Verzeichnis.
/// Gezeichnet wird im Fenster der App, damit Liquid Glass, Navigationsleiste, Listen und scrollende Seiten wie auf
/// dem Gerät aussehen. Das Fenster bekommt dafür die Größe des Geräts und wird so gelegt, dass seine Ränder
/// (Statusbereich oben, Strich unten) zu dem Gerät passen; die Seite liegt wie in der App an ihrem echten Platz.
/// (Bis Bau 5 lag die Seite beim Zeichnen weit außerhalb des Bildschirms. Dann rechnet iOS die Ränder des echten
/// Geräts an manchen Stellen doppelt: 62 pt Lücke unter jedem großen Titel, die Leiste unten zu hoch.)
@MainActor
enum BildHilfe {

    struct Geraet {
        let name: String
        let breite: CGFloat
        let hoehe: CGFloat
        let oben: CGFloat
        let unten: CGFloat
        let skala: CGFloat
    }

    /// Die drei Größen aus BESCHLOSSEN.md (Punkte, Rand oben/unten in Punkten, Pixel je Punkt wie das echte Gerät).
    static let geraete: [Geraet] = [
        Geraet(name: "klein", breite: 375, hoehe: 667, oben: 20, unten: 0, skala: 2),
        Geraet(name: "13promax", breite: 428, hoehe: 926, oben: 47, unten: 34, skala: 3),
        Geraet(name: "18promax", breite: 440, hoehe: 956, oben: 62, unten: 34, skala: 3),
    ]

    static var ordner: URL {
        let pfad = ProcessInfo.processInfo.environment["BILDER_ORDNER"]
            ?? (NSTemporaryDirectory() as NSString).appendingPathComponent("cutr_bilder")
        return URL(fileURLWithPath: pfad, isDirectory: true)
    }

    // MARK: - Hilfen

    private final class Kasten: @unchecked Sendable {
        var bild: UIImage?
    }

    /// Ränder des Simulators, auf dem der Test läuft (einmal gemessen, solange das Fenster den Bildschirm füllt).
    private static var echteRaender: UIEdgeInsets?

    private static func hauptFenster() throws -> UIWindow {
        let szenen = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let alle = szenen.flatMap { $0.windows }
        let fenster = alle.first(where: { $0.isKeyWindow }) ?? alle.first
        return try XCTUnwrap(fenster, "Die App hat kein Fenster")
    }

    /// Lässt der App kurz Zeit (Ränder, Anfangs-Stelle einer scrollenden Seite, Seiten in der Navigation).
    static func warte(_ sekunden: TimeInterval) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: sekunden))
    }

    private static func auslegen(_ wurzel: UIViewController, _ regler: UIViewController) {
        wurzel.view.setNeedsLayout()
        wurzel.view.layoutIfNeeded()
        regler.view.setNeedsLayout()
        regler.view.layoutIfNeeded()
    }

    private static func ersteLeiste(in ansicht: UIView) -> UINavigationBar? {
        if let treffer = ansicht as? UINavigationBar {
            return treffer
        }
        for kind in ansicht.subviews {
            if let treffer = ersteLeiste(in: kind) {
                return treffer
            }
        }
        return nil
    }

    private static func ersteRolle(in ansicht: UIView) -> UIScrollView? {
        if let treffer = ansicht as? UIScrollView {
            return treffer
        }
        for kind in ansicht.subviews {
            if let treffer = ersteRolle(in: kind) {
                return treffer
            }
        }
        return nil
    }

    private static func text(_ rand: UIEdgeInsets) -> String {
        "\(Int(rand.top.rounded()))/\(Int(rand.bottom.rounded()))"
    }

    /// Das Bild einer Seite auf einem Gerät. Liefert das neue Verfahren kein Bild, gilt das alte.
    static func bild(von ansicht: AnyView, modus: KatalogEintrag.Modus, geraet: Geraet, name: String) throws -> UIImage {
        if let neu = try bildImFenster(von: ansicht, modus: modus, geraet: geraet, name: name) {
            return neu
        }
        print("CUTR_RAND \(name) \(geraet.name) kein Bild, altes Verfahren")
        return try bildAlt(von: ansicht, modus: modus, geraet: geraet)
    }

    /// Zeichnet die Seite an ihrem echten Platz im Fenster der App.
    /// 1 · Das Fenster bekommt die Größe des Geräts und rückt so weit nach unten, dass oben genau der Rand des Geräts bleibt.
    /// 2 · Was an den Rändern dann noch fehlt (oder zu viel ist), gleicht `additionalSafeAreaInsets` aus.
    /// 3 · Die Seite wird in der Pixel-Dichte des Geräts gezeichnet.
    private static func bildImFenster(von ansicht: AnyView, modus: KatalogEintrag.Modus, geraet: Geraet, name: String) throws -> UIImage? {
        let stil: UIUserInterfaceStyle = modus == .dunkel ? .dark : .light
        let farbschema: ColorScheme = modus == .dunkel ? .dark : .light
        let fenster = try hauptFenster()
        let bildschirm = fenster.windowScene?.screen.bounds ?? fenster.frame

        let echt: UIEdgeInsets
        if let bekannt = echteRaender {
            echt = bekannt
        } else {
            fenster.frame = bildschirm
            fenster.layoutIfNeeded()
            warte(0.1)
            echt = fenster.safeAreaInsets
            echteRaender = echt
            print("CUTR_RAND bildschirm \(Int(bildschirm.width))x\(Int(bildschirm.height)) echt=\(text(echt))")
        }

        let versatz = max(0, echt.top - geraet.oben)
        let unterDemFenster = bildschirm.height - versatz - geraet.hoehe
        let fensterOben = max(0, echt.top - versatz)
        let fensterUnten = max(0, echt.bottom - unterDemFenster)
        fenster.frame = CGRect(x: 0, y: versatz, width: geraet.breite, height: geraet.hoehe)
        fenster.overrideUserInterfaceStyle = stil

        let regler = UIHostingController(rootView: ansicht.environment(\.colorScheme, farbschema))
        regler.overrideUserInterfaceStyle = stil
        let eigenOben = geraet.oben - fensterOben
        let eigenUnten = geraet.unten - fensterUnten
        regler.additionalSafeAreaInsets = UIEdgeInsets(top: eigenOben, left: 0, bottom: eigenUnten, right: 0)

        // Einhängen wie swift-snapshot-testing: ein leerer Regler als Wurzel des Fensters, die Seite als sein Kind.
        let wurzel = UIViewController()
        wurzel.view.backgroundColor = .clear
        wurzel.view.frame = fenster.bounds
        regler.view.frame = wurzel.view.bounds
        regler.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        wurzel.view.addSubview(regler.view)
        wurzel.addChild(regler)
        regler.didMove(toParent: wurzel)
        fenster.rootViewController = wurzel
        wurzel.beginAppearanceTransition(true, animated: false)
        wurzel.endAppearanceTransition()
        auslegen(wurzel, regler)
        warte(0.05)

        // Ränder nachmessen und ausgleichen (höchstens drei Runden).
        for _ in 0..<3 {
            auslegen(wurzel, regler)
            let ist = regler.view.safeAreaInsets
            let fehltOben = geraet.oben - ist.top
            let fehltUnten = geraet.unten - ist.bottom
            if abs(fehltOben) < 0.5, abs(fehltUnten) < 0.5 {
                break
            }
            var eigen = regler.additionalSafeAreaInsets
            eigen.top += fehltOben
            eigen.bottom += fehltUnten
            regler.additionalSafeAreaInsets = eigen
            auslegen(wurzel, regler)
            warte(0.05)
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = geraet.skala
        format.opaque = true
        format.preferredRange = .standard
        let rahmen = regler.view.bounds
        let seite: UIView = regler.view
        var gezeichnet = false
        let bild = UIGraphicsImageRenderer(bounds: rahmen, format: format).image { _ in
            gezeichnet = seite.drawHierarchy(in: rahmen, afterScreenUpdates: true)
        }

        // Für das Log: Ränder und, wo es sie gibt, Navigationsleiste und scrollende Fläche.
        var zeile = "CUTR_RAND \(name) \(geraet.name) fenster_y=\(Int(versatz)) fenster=\(text(fenster.safeAreaInsets))"
        zeile += " seite=\(text(seite.safeAreaInsets)) eigen=\(text(regler.additionalSafeAreaInsets)) gezeichnet=\(gezeichnet)"
        if let leiste = ersteLeiste(in: seite) {
            let platz = leiste.convert(leiste.bounds, to: seite)
            zeile += " leiste=\(Int(platz.minY))-\(Int(platz.maxY))"
        }
        if let rolle = ersteRolle(in: seite) {
            zeile += " rolle_rand=\(text(rolle.adjustedContentInset)) rolle_y=\(Int(rolle.contentOffset.y))"
            zeile += " rolle_inhalt=\(Int(rolle.contentSize.height)) rolle_hoehe=\(Int(rolle.bounds.height))"
        }
        print(zeile)

        // Aushängen und das Fenster zurückstellen.
        wurzel.beginAppearanceTransition(false, animated: false)
        regler.willMove(toParent: nil)
        regler.view.removeFromSuperview()
        regler.removeFromParent()
        wurzel.endAppearanceTransition()
        fenster.rootViewController = nil
        fenster.overrideUserInterfaceStyle = .unspecified
        fenster.frame = bildschirm

        guard gezeichnet, let cg = bild.cgImage, abweichendePunkte(cg) > 0 else {
            return nil
        }
        return bild
    }

    /// Das alte Verfahren (swift-snapshot-testing zeichnet die Seite außerhalb des Bildschirms): nur noch als Ersatz
    /// und für die Vergleichs-Probe.
    static func bildAlt(von ansicht: AnyView, modus: KatalogEintrag.Modus, geraet: Geraet) throws -> UIImage {
        let stil: UIUserInterfaceStyle = modus == .dunkel ? .dark : .light
        let farbschema: ColorScheme = modus == .dunkel ? .dark : .light
        let regler = UIHostingController(rootView: ansicht.environment(\.colorScheme, farbschema))
        regler.overrideUserInterfaceStyle = stil
        // Das Fenster der App hat in fester Größe keinen Rand (Lauf 48455461155: Knöpfe oben im Statusbereich);
        // darum die Ränder des Geräts (oben/unten) selbst setzen.
        regler.additionalSafeAreaInsets = UIEdgeInsets(top: geraet.oben, left: 0, bottom: geraet.unten, right: 0)
        let merkmale = UITraitCollection { werte in
            werte.userInterfaceStyle = stil
            werte.displayScale = geraet.skala
            werte.userInterfaceIdiom = .phone
            werte.horizontalSizeClass = .compact
            werte.verticalSizeClass = .regular
        }
        // Gezeichnet wird im Fenster der App (drawHierarchyInKeyWindow), sonst fehlen Liquid Glass und die Knöpfe
        // der Navigationsleiste (Auftrag 14).
        let groesse = CGSize(width: geraet.breite, height: geraet.hoehe)
        let kasten = Kasten()
        let fertig = XCTestExpectation(description: "Bild")
        Snapshotting<UIViewController, UIImage>.image(drawHierarchyInKeyWindow: true, size: groesse, traits: merkmale)
            .snapshot(regler).run { bild in
                kasten.bild = bild
                fertig.fulfill()
            }
        _ = XCTWaiter().wait(for: [fertig], timeout: 30)
        let roh = try XCTUnwrap(kasten.bild, "Kein Bild entstanden")
        let rohBreite = roh.cgImage?.width ?? 0, rohHoehe = roh.cgImage?.height ?? 0
        print("CUTR_ROH \(geraet.name) \(rohBreite)x\(rohHoehe)")
        // Der Simulator zeichnet mit seiner eigenen Pixel-Dichte (@3x), `displayScale` aus den Merkmalen wirkt dort nicht.
        // Für „klein“ (@2x wie das echte Gerät) darum auf die Ziel-Pixel umzeichnen – nur verkleinern, nie verzerren.
        if rohBreite == Int(geraet.breite * geraet.skala), rohHoehe == Int(geraet.hoehe * geraet.skala) {
            return roh
        }
        let seitenRoh = Double(rohBreite) / Double(max(rohHoehe, 1))
        let seitenZiel = Double(geraet.breite / geraet.hoehe)
        XCTAssertEqual(seitenRoh, seitenZiel, accuracy: 0.005, "Bild hat falsches Seitenverhältnis: \(rohBreite)x\(rohHoehe)")
        let format = UIGraphicsImageRendererFormat()
        format.scale = geraet.skala
        format.opaque = true
        return UIGraphicsImageRenderer(size: groesse, format: format).image { _ in
            roh.draw(in: CGRect(origin: .zero, size: groesse))
        }
    }

    static func pruefenUndSchreiben(_ bild: UIImage, geraet: Geraet, datei: URL) throws {
        let cg = try XCTUnwrap(bild.cgImage, "Bild ohne Pixel: \(datei.lastPathComponent)")
        XCTAssertEqual(cg.width, Int(geraet.breite * geraet.skala), "Breite in Pixeln: \(datei.lastPathComponent)")
        XCTAssertEqual(cg.height, Int(geraet.hoehe * geraet.skala), "Höhe in Pixeln: \(datei.lastPathComponent)")
        XCTAssertGreaterThan(abweichendePunkte(cg), 0, "Bild ist einfarbig (leer): \(datei.lastPathComponent)")
        let daten = try XCTUnwrap(bild.pngData(), "PNG nicht erzeugt: \(datei.lastPathComponent)")
        try daten.write(to: datei)
    }

    /// Zählt Punkte, die deutlich von der linken oberen Ecke abweichen (auf ein Viertel verkleinert).
    private static func abweichendePunkte(_ cg: CGImage) -> Int {
        let b = max(1, cg.width / 4), h = max(1, cg.height / 4)
        var pixel = [UInt8](repeating: 0, count: b * h * 4)
        let gezeichnet: Bool = pixel.withUnsafeMutableBytes { speicher in
            guard let ctx = CGContext(data: speicher.baseAddress, width: b, height: h, bitsPerComponent: 8, bytesPerRow: b * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: b, height: h))
            return true
        }
        guard gezeichnet else { return 0 }
        let r0 = Int(pixel[0]), g0 = Int(pixel[1]), b0 = Int(pixel[2])
        var anzahl = 0
        for i in stride(from: 0, to: pixel.count, by: 4) {
            if abs(Int(pixel[i]) - r0) > 32 || abs(Int(pixel[i + 1]) - g0) > 32 || abs(Int(pixel[i + 2]) - b0) > 32 {
                anzahl += 1
            }
        }
        return anzahl
    }
}
