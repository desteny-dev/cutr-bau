import Foundation
import Testing
@testable import DrehKern

/// Auftrag PF1: Daten-Format 3 (Ort, Erben, Aufnahme-Spanne, Geräte-Art, Abgleich, Kamera) und unbekannte Felder.
/// Erwartet wird, was aus den Eingaben folgt oder was der Kern selbst liefert (keine im Kopf gerechneten Zahlen).
@Suite("PF1: Daten-Format 3")
struct PF1Tests {
    // MARK: Hilfen

    private static let repo: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private static func format3(_ ding: String, _ name: String) throws -> Data {
        let pfad = repo.appendingPathComponent("beispiele").appendingPathComponent("format3")
            .appendingPathComponent(ding).appendingPathComponent(name + ".json")
        return try Data(contentsOf: pfad)
    }

    private static func probe(_ art: String, _ name: String) throws -> Data {
        let pfad = repo.appendingPathComponent("schema").appendingPathComponent("proben")
            .appendingPathComponent(art).appendingPathComponent(name + ".json")
        return try Data(contentsOf: pfad)
    }

    private static func wert(_ daten: Data) throws -> JSONWert {
        try JSONDecoder().decode(JSONWert.self, from: daten)
    }

    /// Laden und wieder Speichern: was dabei herauskommt, als JSON-Wert.
    private static func rundlauf<T: Codable>(_ typ: T.Type, _ daten: Data) throws -> JSONWert {
        let modell = try Kodierung.lesen(typ, aus: daten)
        return try wert(Kodierung.schreiben(modell))
    }

    /// Setzt in einem JSON-Objekt (bzw. dem Objekt unter `pfad`) ein zusätzliches, dem Kern unbekanntes Feld.
    private static func mitZusatz(_ w: JSONWert, pfad: [String], name: String, zusatz: JSONWert) -> JSONWert {
        guard case .objekt(var felder) = w else { return w }
        if let erster = pfad.first {
            felder[erster] = mitZusatz(felder[erster] ?? .leer, pfad: Array(pfad.dropFirst()), name: name, zusatz: zusatz)
        } else {
            felder[name] = zusatz
        }
        return .objekt(felder)
    }

    /// Ein unbekanntes Feld mit verschachteltem Inhalt (ohne Kommazahlen, die beim Schreiben anders aussehen könnten).
    private static let zusatz: JSONWert = .objekt([
        "a": .liste([.ganzzahl(1), .text("zwei"), .wahrheit(true), .leer]),
        "b": .objekt(["c": .objekt(["d": .text("tief")])]),
    ])

    private func schreibeWert(_ w: JSONWert) throws -> Data {
        try Kodierung.schreiben(w)
    }

    // MARK: Alte Daten bleiben gültig

    @Test("Ein alter Plan ist lesbar; die neuen Felder sind leer und stehen nicht im Geschriebenen")
    func alterPlanBleibtGueltig() throws {
        for name in ["day13", "day14"] {
            let daten = try Beispiele.daten("plan", name)
            let plan = try Kodierung.lesen(Plan.self, aus: daten)
            #expect(plan.ortId == nil)
            #expect(plan.kameraWunsch == nil)
            #expect(plan.unbekannteFelder.isEmpty)
            let geschrieben = try Self.wert(Kodierung.schreiben(plan))
            let vorher = try Self.wert(daten)
            #expect(geschrieben == vorher)
        }
    }

    @Test("Alte Beispiele (Geräte, Clips, Formate, Videos) laufen unverändert hin und zurück")
    func alteBeispieleLaufenRund() throws {
        for ding in ["geraet", "clip", "format", "video"] {
            for datei in try Beispiele.dateien(ding) {
                let daten = try Data(contentsOf: datei)
                let vorher = try Self.wert(daten)
                let nachher: JSONWert
                switch ding {
                case "geraet": nachher = try Self.rundlauf(Geraet.self, daten)
                case "clip": nachher = try Self.rundlauf(Clip.self, daten)
                case "format": nachher = try Self.rundlauf(Format.self, daten)
                default: nachher = try Self.rundlauf(Video.self, daten)
                }
                #expect(nachher == vorher, "\(datei.lastPathComponent)")
            }
        }
    }

    // MARK: Unbekannte Felder gehen nicht verloren

    @Test("Unbekannte Felder auf allen Ebenen des Plans kommen nach Laden und Speichern gleich zurück")
    func unbekannteFelderImPlan() throws {
        let daten = try Self.probe("richtig", "plan__unbekannte_felder_auf_allen_ebenen")
        let vorher = try Self.wert(daten)
        let nachher = try Self.rundlauf(Plan.self, daten)
        #expect(nachher == vorher)
        let plan = try Kodierung.lesen(Plan.self, aus: daten)
        #expect(plan.unbekannteFelder["zukunft_plan"] != nil)
        #expect(plan.abschnitte.first?.unbekannteFelder["zukunft_kapitel"] != nil)
        #expect(plan.abschnitte.first?.teile.first?.unbekannteFelder["zukunft_szene"] != nil)
    }

    @Test("Unbekannte Felder in Dazu, Marker und Szenen-Abschnitten bleiben erhalten")
    func unbekannteFelderInDenUnterdingen() throws {
        var w = try Self.wert(Self.format3("plan", "werkstatt"))
        // Kapitel 2 (Werkstatt), Szene 2.1 mit Abschnitten
        guard case .objekt(var wurzel) = w,
              case .liste(var kapitel)? = wurzel["abschnitte"],
              case .objekt(var werkstatt) = kapitel[1],
              case .liste(var szenen)? = werkstatt["teile"],
              case .objekt(var szene) = szenen[0],
              case .liste(var abschnitte)? = szene["abschnitte"],
              case .objekt(var abschnitt) = abschnitte[1] else {
            Issue.record("Beispiel hat nicht die erwartete Form")
            return
        }
        szene["dazu"] = .liste([.objekt(["art": .text("tafel"), "text": .text("Skizze"), "zukunft_dazu": Self.zusatz])])
        szene["marker"] = .liste([.objekt(["text": .text("Hier"), "zukunft_marker": Self.zusatz])])
        abschnitt["zukunft_abschnitt"] = Self.zusatz
        abschnitte[1] = .objekt(abschnitt)
        szene["abschnitte"] = .liste(abschnitte)
        szenen[0] = .objekt(szene)
        werkstatt["teile"] = .liste(szenen)
        kapitel[1] = .objekt(werkstatt)
        wurzel["abschnitte"] = .liste(kapitel)
        w = .objekt(wurzel)

        let daten = try schreibeWert(w)
        // Nur prüfen, was die unbekannten Felder betrifft: sie müssen unverändert zurückkommen.
        let nachher = try Self.rundlauf(Plan.self, daten)
        guard case .objekt(let nWurzel) = nachher,
              case .liste(let nKapitel)? = nWurzel["abschnitte"],
              case .objekt(let nWerkstatt) = nKapitel[1],
              case .liste(let nSzenen)? = nWerkstatt["teile"],
              case .objekt(let nSzene) = nSzenen[0],
              case .liste(let nAbschnitte)? = nSzene["abschnitte"],
              case .objekt(let nAbschnitt) = nAbschnitte[1] else {
            Issue.record("Geschriebenes hat nicht die erwartete Form")
            return
        }
        #expect(nAbschnitt["zukunft_abschnitt"] == Self.zusatz)
        if case .liste(let dazu)? = nSzene["dazu"], case .objekt(let eins) = dazu[0] {
            #expect(eins["zukunft_dazu"] == Self.zusatz)
        } else {
            Issue.record("Dazu fehlt")
        }
        if case .liste(let marker)? = nSzene["marker"], case .objekt(let eins) = marker[0] {
            #expect(eins["zukunft_marker"] == Self.zusatz)
        } else {
            Issue.record("Marker fehlt")
        }
    }

    @Test("Unbekannte Felder an Gerät, Clip, Format, Vorlage, Video, Kamera-Auswahl, Ort und Material bleiben erhalten")
    func unbekannteFelderAnDenDokumenten() throws {
        struct Fall {
            var ding: String
            var name: String
            var pfade: [[String]]
            var lesen: (Data) throws -> JSONWert
        }
        let faelle: [Fall] = [
            Fall(ding: "geraet", name: "sony_kamera", pfade: [[]], lesen: { try Self.rundlauf(Geraet.self, $0) }),
            Fall(ding: "clip", name: "D13_L01_A_001", pfade: [[]], lesen: { try Self.rundlauf(Clip.self, $0) }),
            Fall(ding: "format", name: "mit_kamera", pfade: [[], ["vorlage"], ["vorlage", "kamera"]],
                 lesen: { try Self.rundlauf(Format.self, $0) }),
            Fall(ding: "video", name: "mit_kamera", pfade: [[], ["kamera"]], lesen: { try Self.rundlauf(Video.self, $0) }),
            Fall(ding: "ort", name: "werkbank", pfade: [[]], lesen: { try Self.rundlauf(Ort.self, $0) }),
            Fall(ding: "material", name: "hobelbank", pfade: [[]], lesen: { try Self.rundlauf(Material.self, $0) }),
        ]
        for fall in faelle {
            var w = try Self.wert(Self.format3(fall.ding, fall.name))
            for pfad in fall.pfade {
                w = Self.mitZusatz(w, pfad: pfad, name: "zukunft_feld", zusatz: Self.zusatz)
            }
            let nachher = try fall.lesen(schreibeWert(w))
            #expect(nachher == w, "\(fall.ding)/\(fall.name)")
        }
    }

    /// Setzt in jedem Objekt des Baums ein unbekanntes Feld.
    private static func ueberall(_ w: JSONWert) -> JSONWert {
        switch w {
        case .objekt(let felder):
            var neu: [String: JSONWert] = [:]
            for (name, inhalt) in felder { neu[name] = ueberall(inhalt) }
            neu["zukunft_feld"] = zusatz
            return .objekt(neu)
        case .liste(let eintraege):
            return .liste(eintraege.map { ueberall($0) })
        default:
            return w
        }
    }

    /// Wo zwei JSON-Werte sich unterscheiden (Pfad der Stelle), für die Fehlermeldung.
    private static func unterschiede(_ soll: JSONWert, _ ist: JSONWert, pfad: String) -> [String] {
        switch (soll, ist) {
        case (.objekt(let a), .objekt(let b)):
            var stellen: [String] = []
            for name in a.keys.sorted() {
                if let andere = b[name] {
                    stellen += unterschiede(a[name] ?? .leer, andere, pfad: pfad + "/" + name)
                } else {
                    stellen.append(pfad + "/" + name + " fehlt")
                }
            }
            return stellen
        case (.liste(let a), .liste(let b)) where a.count == b.count:
            var stellen: [String] = []
            for (index, eintrag) in a.enumerated() {
                stellen += unterschiede(eintrag, b[index], pfad: pfad + "[" + String(index) + "]")
            }
            return stellen
        default:
            return soll == ist ? [] : [pfad + " anders"]
        }
    }

    @Test("Ein unbekanntes Feld an jedem Objekt jedes Dokuments kommt zurück")
    func unbekannteFelderUeberall() throws {
        let lesen: [String: (Data) throws -> JSONWert] = [
            "kanal": { try Self.rundlauf(Kanal.self, $0) },
            "format": { try Self.rundlauf(Format.self, $0) },
            "video": { try Self.rundlauf(Video.self, $0) },
            "plan": { try Self.rundlauf(Plan.self, $0) },
            "dreh": { try Self.rundlauf(Dreh.self, $0) },
            "geraet": { try Self.rundlauf(Geraet.self, $0) },
            "clip": { try Self.rundlauf(Clip.self, $0) },
            "material": { try Self.rundlauf(Material.self, $0) },
            "ort": { try Self.rundlauf(Ort.self, $0) },
        ]
        let beispiele = Self.repo.appendingPathComponent("beispiele")
        var geprueft = 0
        for sammlung in ["day13", "format3", "material"] {
            for (ding, rundlauf) in lesen.sorted(by: { $0.key < $1.key }) {
                let ordner = beispiele.appendingPathComponent(sammlung).appendingPathComponent(ding)
                guard let dateien = try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil) else {
                    continue
                }
                for datei in dateien.filter({ $0.pathExtension == "json" }).sorted(by: { $0.path < $1.path }) {
                    let w = try Self.ueberall(Self.wert(Data(contentsOf: datei)))
                    let nachher = try rundlauf(schreibeWert(w))
                    if nachher != w {
                        let stellen = Self.unterschiede(w, nachher, pfad: "")
                        Issue.record("\(sammlung)/\(ding)/\(datei.lastPathComponent): \(stellen.prefix(6).joined(separator: " | "))")
                    }
                    geprueft += 1
                }
            }
        }
        #expect(geprueft > 10)
    }

    // MARK: Die Beispiele von Format 3

    @Test("Alle Beispiele von Format 3 laufen unverändert hin und zurück")
    func formatDreiBeispieleLaufenRund() throws {
        let faelle: [(String, String, (Data) throws -> JSONWert)] = [
            ("ort", "werkstatt_bregenz", { try Self.rundlauf(Ort.self, $0) }),
            ("ort", "werkbank", { try Self.rundlauf(Ort.self, $0) }),
            ("ort", "garten", { try Self.rundlauf(Ort.self, $0) }),
            ("plan", "werkstatt", { try Self.rundlauf(Plan.self, $0) }),
            ("geraet", "sony_kamera", { try Self.rundlauf(Geraet.self, $0) }),
            ("geraet", "iphone_regie", { try Self.rundlauf(Geraet.self, $0) }),
            ("clip", "D13_L01_A_001", { try Self.rundlauf(Clip.self, $0) }),
            ("format", "mit_kamera", { try Self.rundlauf(Format.self, $0) }),
            ("video", "mit_kamera", { try Self.rundlauf(Video.self, $0) }),
            ("ereignis", "aufnahme_start_spanne", { try Self.rundlauf(Ereignis.self, $0) }),
            ("material", "hobelbank", { try Self.rundlauf(Material.self, $0) }),
        ]
        for (ding, name, lesen) in faelle {
            let daten = try Self.format3(ding, name)
            let vorher = try Self.wert(daten)
            let nachher = try lesen(daten)
            #expect(nachher == vorher, "\(ding)/\(name)")
        }
    }

    @Test("Die neuen Felder werden gelesen")
    func neueFelderGelesen() throws {
        let kamera = try Kodierung.lesen(Geraet.self, aus: Self.format3("geraet", "sony_kamera"))
        #expect(kamera.art == .kamera)
        #expect(kamera.modell != nil)
        let regie = try Kodierung.lesen(Geraet.self, aus: Self.format3("geraet", "iphone_regie"))
        #expect(regie.art == .iphone)

        let clip = try Kodierung.lesen(Clip.self, aus: Self.format3("clip", "D13_L01_A_001"))
        #expect(clip.ortId != nil)
        #expect(clip.abgleich != nil)
        #expect(clip.versatzMs != nil)

        let format = try Kodierung.lesen(Format.self, aus: Self.format3("format", "mit_kamera"))
        #expect(format.vorlage.kamera != nil)
        let video = try Kodierung.lesen(Video.self, aus: Self.format3("video", "mit_kamera"))
        #expect(video.kamera != nil)

        let garten = try Kodierung.lesen(Ort.self, aus: Self.format3("ort", "garten"))
        #expect(garten.name == "Garten")
        #expect(garten.breite == nil)
        #expect(garten.laenge == nil)
        let werkbank = try Kodierung.lesen(Ort.self, aus: Self.format3("ort", "werkbank"))
        #expect(werkbank.ueberId != nil)
    }

    @Test("Die Aufnahme-Spanne steht im Ereignis und wird als Zugriff gelesen")
    func aufnahmeSpanne() throws {
        let ereignis = try Kodierung.lesen(Ereignis.self, aus: Self.format3("ereignis", "aufnahme_start_spanne"))
        #expect(ereignis.aufnahmeBisBereichId != nil)
        #expect(ereignis.aufnahmeVonSatz != nil)
        #expect(ereignis.aufnahmeBisSatz != nil)

        let drehId = Kennung()
        let regie = Kennung()
        let bereich = Kennung()
        let bis = Kennung()
        let neu = Ereignis.aufnahmeStart(drehId: drehId, regieId: regie, zeitMs: 10, bereichId: bereich,
                                         bisBereichId: bis, vonSatz: 2, bisSatz: 5)
        #expect(neu.aufnahmeBisBereichId == bis)
        #expect(neu.aufnahmeVonSatz == 2)
        #expect(neu.aufnahmeBisSatz == 5)
        let ohne = Ereignis.aufnahmeStart(drehId: drehId, regieId: regie, zeitMs: 10, bereichId: bereich)
        #expect(ohne.aufnahmeBisBereichId == nil)
        #expect(ohne.aufnahmeVonSatz == nil)
        #expect(ohne.aufnahmeBisSatz == nil)
        #expect(ohne.daten["bis_bereich_id"] == nil)
    }

    @Test("Ein Ort prüft sich selbst: Name, Über-Ort, Lage nur ganz und im Bereich")
    func ortMaengel() {
        let gut = Ort(name: "Garten")
        #expect(gut.maengel.isEmpty)
        var leer = gut
        leer.name = ""
        #expect(!leer.maengel.isEmpty)
        var selbst = gut
        selbst.ueberId = gut.id
        #expect(!selbst.maengel.isEmpty)
        var halb = gut
        halb.breite = 10
        #expect(!halb.maengel.isEmpty)
        var ausserhalb = gut
        ausserhalb.breite = 91
        ausserhalb.laenge = 10
        #expect(!ausserhalb.maengel.isEmpty)
        var voll = gut
        voll.breite = 47
        voll.laenge = 9
        #expect(voll.maengel.isEmpty)
    }

    // MARK: Erben

    @Test("Szene ohne Ort erbt vom Kapitel, Szene mit Ort überschreibt nur dort")
    func ortErbenImBeispiel() throws {
        let plan = try Kodierung.lesen(Plan.self, aus: Self.format3("plan", "werkstatt"))
        let werkstatt = try Kodierung.lesen(Ort.self, aus: Self.format3("ort", "werkstatt_bregenz"))
        let garten = try Kodierung.lesen(Ort.self, aus: Self.format3("ort", "garten"))
        let werkbank = try Kodierung.lesen(Ort.self, aus: Self.format3("ort", "werkbank"))

        let hook = plan.abschnitte[0]
        let kapitel = plan.abschnitte[1]
        let szene21 = kapitel.teile[0]
        let szene22 = kapitel.teile[1]
        let abschnitte = szene21.abschnitte ?? []
        #expect(abschnitte.count == 2)

        // Das Kapitel nennt den Ort selbst.
        let k = PlanErbe.ort(in: plan, kapitel: kapitel.id)
        #expect(k.ortId == werkstatt.id)
        #expect(k.istEigen)
        #expect(!k.istGeerbt)

        // Szene 2.1 nennt keinen Ort: sie erbt „Werkstatt Bregenz“ vom Kapitel.
        #expect(szene21.ortId == nil)
        let s21 = PlanErbe.ort(in: plan, szene: szene21.id)
        #expect(s21.ortId == werkstatt.id)
        #expect(s21.istGeerbt)
        #expect(s21.von == .kapitel)
        #expect(s21.fuer == .szene)

        // Szene 2.2 nennt „Garten“ und überschreibt nur dort.
        let s22 = PlanErbe.ort(in: plan, szene: szene22.id)
        #expect(s22.ortId == garten.id)
        #expect(s22.istEigen)

        // Abschnitte von Szene 2.1: der erste erbt über die Szene vom Kapitel, der zweite nennt die Werkbank.
        let a1 = PlanErbe.ort(in: plan, szene: szene21.id, abschnitt: abschnitte[0].id)
        #expect(a1.ortId == werkstatt.id)
        #expect(a1.istGeerbt)
        #expect(a1.von == .kapitel)
        let a2 = PlanErbe.ort(in: plan, szene: szene21.id, abschnitt: abschnitte[1].id)
        #expect(a2.ortId == werkbank.id)
        #expect(a2.istEigen)

        // Der Hook nennt keinen Ort, und das Video auch nicht.
        let h = PlanErbe.ort(in: plan, szene: hook.teile[0].id)
        #expect(h.ortId == nil)
        #expect(!h.istEigen)
        #expect(!h.istGeerbt)
        #expect(h.von == nil)
    }

    @Test("Ein Ort am Plan gilt für alles darunter, bis eine Ebene einen eigenen nennt")
    func ortVomVideo() throws {
        var plan = try Kodierung.lesen(Plan.self, aus: Self.format3("plan", "werkstatt"))
        let vomVideo = Kennung()
        plan.ortId = vomVideo
        let hook = plan.abschnitte[0]
        let h = PlanErbe.ort(in: plan, szene: hook.teile[0].id)
        #expect(h.ortId == vomVideo)
        #expect(h.von == .video)
        #expect(h.istGeerbt)
        let video = PlanErbe.ort(in: plan)
        #expect(video.ortId == vomVideo)
        #expect(video.istEigen)
        // Das Kapitel „Werkstatt“ überschreibt weiter.
        let kapitel = plan.abschnitte[1]
        let k = PlanErbe.ort(in: plan, kapitel: kapitel.id)
        #expect(k.ortId == kapitel.ortId)
        #expect(k.ortId != vomVideo)
    }

    @Test("Was es im Plan nicht gibt, nennt keinen Ort")
    func unbekannteStelle() throws {
        let plan = try Kodierung.lesen(Plan.self, aus: Self.format3("plan", "werkstatt"))
        let r = PlanErbe.ort(in: plan, szene: Kennung())
        #expect(r.ortId == nil)
    }
}
