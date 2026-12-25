import Foundation
import Testing
@testable import DrehKern

// Auftrag FKA, Befund M5: Jeder Schritt wird vor der Schlange gegen dieselben Grenzen wie `schema/` geprüft.
// Gegenstück am PC: `node kern/Tests/proben_pruefen.mjs` prüft die Kern-Proben gegen das Daten-Format,
// `node schema/pruefen.mjs` die Beispiele und die Proben in `schema/proben/`. Hier urteilt der Kern über dieselben Dateien.

@Suite("Prüfen: Kern und Daten-Format urteilen gleich (FKA, M5)")
struct PruefenTests {
    typealias H = AbgleichHilfe

    /// Repo-Wurzel (aus `beispiele/day13`).
    static let repo: URL = Beispiele.ordner.deletingLastPathComponent().deletingLastPathComponent()
    /// Je Art ein kaputtes Dokument, das auch das Daten-Format ablehnt (kern/Tests/Proben/falsch).
    static let kernProben: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Proben")
        .appendingPathComponent("falsch")
    /// Die Arten, die der Kern schreibt und darum prüft.
    static let dinge: Set<String> = ["kanal", "format", "video", "plan", "dreh", "ereignis", "schnitt"]
    /// Proben aus `schema/proben/falsch`, die der Kern absichtlich annimmt: Er liest großzügig und schreibt immer die
    /// feste Form (Kennung klein, Zeitpunkt mit ms). Ein solches Dokument geht nie so zum Server zurück.
    /// Auftrag SN: Trennen in der alten Liste liest der Kern; geschrieben wird es immer in die eigene (`SNStueckeTests`).
    static let liestGrosszuegig: Set<String> = ["video__kennung_gross.json", "video__zeit_ohne_millisekunden.json",
                                                "schnitt__trennen_in_korrekturen.json"]

    /// Mängel eines Dokuments dieser Art; `nil` = der Kern kann es gar nicht lesen (gilt als abgelehnt).
    static func maengel(_ ding: String, _ daten: Data) -> [Mangel]? {
        do {
            switch ding {
            case "kanal": return try Kodierung.lesen(Kanal.self, aus: daten).maengel
            case "format": return try Kodierung.lesen(Format.self, aus: daten).maengel
            case "video": return try Kodierung.lesen(Video.self, aus: daten).maengel
            case "plan": return try Kodierung.lesen(Plan.self, aus: daten).maengel
            case "dreh": return try Kodierung.lesen(Dreh.self, aus: daten).maengel
            case "ereignis": return try Kodierung.lesen(Ereignis.self, aus: daten).maengel
            case "schnitt": return try Kodierung.lesen(SchnittDokument.self, aus: daten).maengel
            default: return nil
            }
        } catch {
            return nil
        }
    }

    /// Alle Dateien mit dieser Endung unter `ordner` (auch in Unterordnern), sortiert.
    static func dateien(_ ordner: URL, endung: String) -> [URL] {
        guard let pfade = try? FileManager.default.subpathsOfDirectory(atPath: ordner.path) else { return [] }
        return pfade.filter { $0.hasSuffix("." + endung) }.sorted().map { ordner.appendingPathComponent($0) }
    }

    /// Die Art einer Probe steht vor „__“ im Namen (wie in `schema/pruefen.mjs`).
    static func art(_ probe: URL) -> String {
        probe.lastPathComponent.components(separatedBy: "__").first ?? ""
    }

    static func text(_ maengel: [Mangel]?) -> String {
        maengel.map { $0.map { "\($0.pfad): \($0.text)" }.joined(separator: "; ") } ?? "nicht lesbar"
    }

    // MARK: Gleiches Urteil wie das Daten-Format

    @Test("Alle Beispiele und alle richtigen Proben: der Kern findet keinen Mangel")
    func beispieleOhneMangel() throws {
        var geprueft = 0
        let beispiele = Self.repo.appendingPathComponent("beispiele")
        for datei in Self.dateien(beispiele, endung: "json") {
            let ding = datei.deletingLastPathComponent().lastPathComponent
            guard Self.dinge.contains(ding) else { continue }
            let m = Self.maengel(ding, try Data(contentsOf: datei))
            #expect(m == [], "\(datei.lastPathComponent): \(Self.text(m))")
            geprueft += 1
        }
        // Zeilen-Dateien: außer im Ordner „nachricht“ ist jede Zeile ein Ereignis.
        for datei in Self.dateien(beispiele, endung: "jsonl") where datei.deletingLastPathComponent().lastPathComponent != "nachricht" {
            for zeile in try Data(contentsOf: datei).split(separator: 0x0A) {
                var bytes = Data(zeile)
                if bytes.last == 0x0D { bytes.removeLast() }
                guard !bytes.isEmpty else { continue }
                let m = Self.maengel("ereignis", bytes)
                #expect(m == [], "\(datei.lastPathComponent): \(Self.text(m))")
                geprueft += 1
            }
        }
        for datei in Self.dateien(Self.repo.appendingPathComponent("schema/proben/richtig"), endung: "json") {
            let ding = Self.art(datei)
            guard Self.dinge.contains(ding) else { continue }
            let m = Self.maengel(ding, try Data(contentsOf: datei))
            #expect(m == [], "\(datei.lastPathComponent): \(Self.text(m))")
            geprueft += 1
        }
        #expect(geprueft > 30)
    }

    @Test("Alle falschen Proben (Daten-Format und Kern, je Art mindestens eine): der Kern lehnt sie ab")
    func falscheProbenAbgelehnt() throws {
        let ausSchema = Self.dateien(Self.repo.appendingPathComponent("schema/proben/falsch"), endung: "json")
        let ausKern = Self.dateien(Self.kernProben, endung: "json")
        #expect(Set(ausKern.map(Self.art)) == Self.dinge)
        var geprueft = 0
        for datei in ausSchema + ausKern {
            let ding = Self.art(datei)
            guard Self.dinge.contains(ding), !Self.liestGrosszuegig.contains(datei.lastPathComponent) else { continue }
            let m = Self.maengel(ding, try Data(contentsOf: datei))
            #expect(m == nil || m?.isEmpty == false, "\(datei.lastPathComponent): der Kern nimmt es an, das Daten-Format nicht")
            geprueft += 1
        }
        #expect(geprueft >= ausKern.count + 10)
    }

    // MARK: Vor der Schlange

    static func maengelAus(_ vormerkung: Vormerkung) -> [Mangel] {
        if case .ungueltig(let m) = vormerkung { return m }
        return []
    }

    @Test("Prüf-Beispiele: leerer Titel, leere Textzeile und der Link „youtu.be/abc“ kommen nicht in die Schlange")
    func pruefBeispiele() async throws {
        let (_, g) = try await H.day13()

        let titel = try await g.dienst.ausfuehren(Schritt(.videoAendern(video: H.videoId, feld: .titel(""))))
        #expect(titel == .ungueltig([Mangel(pfad: "titel", text: "Der Titel fehlt.")]))

        let text = try await g.dienst.ausfuehren(Schritt(.teilAendern(video: H.videoId, teil: H.teil2,
                                                                       feld: .text(["Erster Satz.", ""]))))
        let textMaengel = Self.maengelAus(text)
        #expect(textMaengel.count == 1)
        #expect(textMaengel.first?.pfad.hasSuffix("/text") == true)
        #expect(textMaengel.first?.text.hasPrefix("Im Text von") == true)
        #expect(textMaengel.first?.text.hasSuffix("ist eine leere Zeile.") == true)

        let post = Post(plattform: .youtube, zeit: H.jetzt, link: "youtu.be/abc")
        let link = try await g.dienst.ausfuehren(Schritt(.postEintragen(video: H.videoId, post: post)))
        let linkMaengel = Self.maengelAus(link)
        #expect(linkMaengel.count == 1)
        #expect(linkMaengel.first?.text == "Der Link „youtu.be/abc“ ist nicht vollständig – er muss z. B. mit https:// beginnen.")

        // Nichts davon ist in der Schlange oder auf dem Gerät.
        #expect(await g.dienst.wartend.isEmpty)
        #expect(try g.speicher.schlangeLesen()?.schritte.isEmpty ?? true)
        let alterTitel = try H.video().titel
        #expect(await g.dienst.dokument(H.videoAdresse)?.video?.titel == alterTitel)

        // Ein heiler Schritt geht weiter wie immer.
        let gut = try await g.dienst.ausfuehren(Schritt(.postEintragen(video: H.videoId,
            post: Post(plattform: .youtube, zeit: H.jetzt, link: "https://youtu.be/abc"))))
        #expect(Self.maengelAus(gut).isEmpty)
        #expect(await g.dienst.wartend.count == 1)
    }

    @Test("Hat ein Dokument schon einen Mangel (vom Server), lässt es sich weiter ändern und reparieren")
    func schonKaputtBleibtAenderbar() async throws {
        let server = TestServer(uhr: H.uhr)
        await server.einspielen([.video(try H.video())])
        var plan = try H.plan()
        let teil = plan.abschnitte[0].teile[0].id
        plan.abschnitte[0].teile[0].text.append("")
        #expect(!plan.maengel.isEmpty)
        await server.schreibenOhnePruefung(.plan(plan))
        let g = try await H.geraet(server)
        try await g.dienst.holen()

        let anders = try await g.dienst.ausfuehren(Schritt(.teilAendern(video: H.videoId, teil: teil, feld: .titel("Neuer Titel"))))
        #expect(Self.maengelAus(anders).isEmpty)
        let heil = try await g.dienst.ausfuehren(Schritt(.teilAendern(video: H.videoId, teil: teil, feld: .text(["Ganz."]))))
        #expect(Self.maengelAus(heil).isEmpty)
        #expect(await g.dienst.wartend.count == 2)
        #expect(await g.dienst.dokument(H.planAdresse)?.plan?.maengel.isEmpty == true)
    }
}
