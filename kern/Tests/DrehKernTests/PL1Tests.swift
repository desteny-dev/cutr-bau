import Foundation
import Testing
@testable import DrehKern

/// Auftrag PL1: Erben im Plan (`PlanErbe`, Erb-Tabelle Konzept 12 C1) und der Plan als Baum (`PlanBaum`). Alles erfunden.
@Suite("PL1 Erben und Plan-Baum")
struct PL1Tests {
    // MARK: Hilfen

    static let werkbank = Ort(name: "Werkbank")
    static let garten = Ort(name: "Garten")
    static let werkstatt = Ort(name: "Werkstatt")
    static var orte: [Ort] { [werkbank, garten, werkstatt] }

    /// Das Beispiel des Auftrags: Kapitel 2 „Der Stand“ mit Ort Werkbank und Kamera B; Szene 2.1 nennt nichts, Szene 2.2 nennt
    /// Kamera A und hat zwei Abschnitte, Abschnitt 2.2 b nennt den Ort Garten.
    struct Beispiel {
        var video: Video
        var plan: Plan
        var kapitel2: Abschnitt { plan.abschnitte[1] }
        var szene21: Teil { plan.abschnitte[1].teile[0] }
        var szene22: Teil { plan.abschnitte[1].teile[1] }
        var abschnittA: TeilAbschnitt { plan.abschnitte[1].teile[1].abschnitte![0] }
        var abschnittB: TeilAbschnitt { plan.abschnitte[1].teile[1].abschnitte![1] }
    }

    static func beispiel() -> Beispiel {
        let video = BestandHilfen.video("Guss")
        let hook = Teil(titel: "Hook", art: .sprechen, text: ["Heute gieße ich Bronze."])
        let blick = Teil(titel: "Erster Blick", art: .sprechen, text: ["So sieht es aus.", "Alles liegt bereit."])
        let form = Teil(
            titel: "Die Form", art: .sprechen,
            text: ["Das ist die Form.", "Draußen trocknet sie.", "Morgen wird gegossen."],
            kameraWunsch: .a,
            abschnitte: [
                TeilAbschnitt(titel: "Drinnen", abSatz: 0),
                TeilAbschnitt(titel: "Draußen", abSatz: 1, ortId: garten.id),
            ])
        let plan = Plan(videoId: video.id, abschnitte: [
            Abschnitt(titel: "Hook", farbe: 1, zielDauerMs: 10_000, teile: [hook]),
            Abschnitt(titel: "Der Stand", farbe: 2, zielDauerMs: 30_000, teile: [blick, form],
                      ortId: werkbank.id, kameraWunsch: .b),
        ])
        return Beispiel(video: video, plan: plan)
    }

    static func bestand(_ video: Video, brauchbar: Set<Kennung> = []) -> VideoBestand {
        VideoBestand(video: video, stand: .geplant, bildStand: .geplant, teileMitBrauchbaremTake: brauchbar)
    }

    /// Alle Kapitel und Szenen aufgeklappt.
    static func alleOffen(_ plan: Plan) -> Set<String> {
        var offen = Set(plan.abschnitte.map { $0.id.text })
        for teil in plan.alleTeile { offen.insert(teil.id.text) }
        return offen
    }

    static func baum(_ b: Beispiel, offen: Set<String>? = nil, vorgabe: DrehTextModus = .ablesen) throws -> PlanBaum {
        try #require(PlanBaum.bauen(
            plan: b.plan, bestand: bestand(b.video), tempo: 150, vorgabe: vorgabe, orte: orte,
            offen: offen ?? alleOffen(b.plan)))
    }

    static func zeile(_ baum: PlanBaum, _ kennung: Kennung) throws -> PlanBaumZeile {
        try #require(baum.zeilen.first { $0.kennung == kennung })
    }

    // MARK: Erb-Tabelle C1 – Ort: Video → Kapitel → Szene → Abschnitt

    @Test("C1 Ort: der Ort des Videos gilt bis in den Abschnitt; jede Ebene, die selbst einen nennt, gilt ab da")
    func ortKette() {
        var b = Self.beispiel()
        b.plan.ortId = Self.werkstatt.id
        b.plan.abschnitte[1].ortId = nil
        let ohneKapitelOrt = PlanErbe.ort(in: b.plan, stelle: ErbeStelle(kapitel: b.kapitel2, szene: b.szene22, abschnitt: b.abschnittA))
        #expect(ohneKapitelOrt.ortId == Self.werkstatt.id)
        #expect(ohneKapitelOrt.von == .video)
        #expect(ohneKapitelOrt.istGeerbt)

        let mitKapitel = Self.beispiel()
        let kapitel = PlanErbe.ort(in: mitKapitel.plan, stelle: ErbeStelle(kapitel: mitKapitel.kapitel2))
        #expect(kapitel.ortId == Self.werkbank.id)
        #expect(kapitel.istEigen)
        let szene = PlanErbe.ort(in: mitKapitel.plan, stelle: ErbeStelle(kapitel: mitKapitel.kapitel2, szene: mitKapitel.szene21))
        #expect(szene.ortId == Self.werkbank.id)
        #expect(szene.von == .kapitel)
        let abschnittB = PlanErbe.ort(
            in: mitKapitel.plan,
            stelle: ErbeStelle(kapitel: mitKapitel.kapitel2, szene: mitKapitel.szene22, abschnitt: mitKapitel.abschnittB))
        #expect(abschnittB.ortId == Self.garten.id)
        #expect(abschnittB.istEigen)
        // Mit Kennungen kommt dasselbe heraus wie mit den Dingen selbst.
        let perKennung = PlanErbe.ort(in: mitKapitel.plan, szene: mitKapitel.szene22.id, abschnitt: mitKapitel.abschnittB.id)
        #expect(perKennung == abschnittB)
    }

    // MARK: Erb-Tabelle C1 – Kamera: Video → Kapitel → Szene → Abschnitt

    @Test("C1 Kamera: der Wunsch des Kapitels reicht bis in den Abschnitt, Szene und Abschnitt nennen ihren eigenen")
    func kameraKette() {
        let b = Self.beispiel()
        let szene21 = PlanErbe.kamera(in: b.plan, stelle: ErbeStelle(kapitel: b.kapitel2, szene: b.szene21))
        #expect(szene21.wert == .b)
        #expect(szene21.von == .kapitel)
        let szene22 = PlanErbe.kamera(in: b.plan, stelle: ErbeStelle(kapitel: b.kapitel2, szene: b.szene22))
        #expect(szene22.wert == .a)
        #expect(szene22.istEigen)
        let abschnitt = PlanErbe.kamera(in: b.plan, szene: b.szene22.id, abschnitt: b.abschnittB.id)
        #expect(abschnitt.wert == .a)
        #expect(abschnitt.von == .szene)
        #expect(abschnitt.fuer == .abschnitt)

        var eigen = Self.beispiel()
        eigen.plan.abschnitte[1].teile[1].abschnitte![1].kameraWunsch = .c
        let abschnittEigen = PlanErbe.kamera(in: eigen.plan, szene: eigen.szene22.id, abschnitt: eigen.abschnittB.id)
        #expect(abschnittEigen.wert == .c)
        #expect(abschnittEigen.istEigen)
    }

    @Test("C1 Kamera: der Wunsch des Videos gilt überall, wo niemand darunter einen nennt; ohne Wunsch kein Wert")
    func kameraVomVideo() {
        var b = Self.beispiel()
        b.plan.kameraWunsch = .d
        let hook = b.plan.abschnitte[0]
        let ganz = PlanErbe.kamera(in: b.plan, stelle: ErbeStelle(kapitel: hook, szene: hook.teile[0]))
        #expect(ganz.wert == .d)
        #expect(ganz.von == .video)
        #expect(PlanErbe.kamera(in: b.plan, stelle: ErbeStelle()).istEigen)

        let ohne = Self.beispiel()
        let leer = PlanErbe.kamera(in: ohne.plan, stelle: ErbeStelle(kapitel: hook, szene: hook.teile[0]))
        #expect(leer.wert == nil)
        #expect(leer.quelle == nil)
    }

    @Test("Kamera: die alte Sonderregel Szene → Abschnitt geht auf, Dreh und Takes fragen PlanErbe (auch das Kapitel)")
    func kameraInTakeLage() throws {
        let b = Self.beispiel()
        let lage = TakeLage(plan: b.plan, tempo: nil, drehs: [])
        let kapitel = try #require(lage.knoten(b.kapitel2.id))
        #expect(kapitel.kameraWunsch == .b)
        let szene21 = try #require(lage.knoten(b.szene21.id))
        #expect(szene21.kameraWunsch == .b)
        let szene22 = try #require(lage.knoten(b.szene22.id))
        #expect(szene22.kameraWunsch == .a)
        let abschnitt = try #require(lage.knoten(b.abschnittB.id))
        #expect(abschnitt.kameraWunsch == .a)
        let hook = try #require(lage.knoten(b.plan.abschnitte[0].id))
        #expect(hook.kameraWunsch == nil)
    }

    @Test("day13: ohne Wunsch an Kapitel oder Video ist der wirksame Wunsch jeder Szene ihr eigener (nichts ändert sich)")
    func kameraDay13Unveraendert() throws {
        let daten = try Day13.laden()
        let plan = try #require(daten.plaene["day13"])
        #expect(plan.kameraWunsch == nil)
        for kapitel in plan.abschnitte {
            #expect(kapitel.kameraWunsch == nil)
            for szene in kapitel.teile {
                #expect(PlanErbe.kamera(in: plan, szene: szene.id).wert == szene.kameraWunsch)
            }
        }
    }

    // MARK: Erb-Tabelle C1 – Sprech-Art: Konto → Video → Kapitel → Szene

    @Test("C1 Sprech-Art: Konto, dann Video, dann Kapitel, dann Szene; der Abschnitt hat die seiner Szene")
    func sprechArtKette() {
        var b = Self.beispiel()
        let stelle = ErbeStelle(kapitel: b.kapitel2, szene: b.szene21)
        let konto = PlanErbe.sprechArt(in: b.plan, video: b.video, vorgabe: .frei, stelle: stelle)
        #expect(konto.wert == .frei)
        #expect(konto.istVorgabe)

        b.video.drehText = .ablesen
        let video = PlanErbe.sprechArt(in: b.plan, video: b.video, vorgabe: .frei, stelle: stelle)
        #expect(video.wert == .ablesen)
        #expect(video.von == .video)

        b.plan.abschnitte[1].sprechArt = .frei
        let kapitel = PlanErbe.sprechArt(
            in: b.plan, video: b.video, vorgabe: .ablesen, stelle: ErbeStelle(kapitel: b.kapitel2, szene: b.szene21))
        #expect(kapitel.wert == .frei)
        #expect(kapitel.von == .kapitel)

        b.plan.abschnitte[1].teile[1].sprechArt = .ablesen
        let szene = PlanErbe.sprechArt(
            in: b.plan, video: b.video, vorgabe: .frei, stelle: ErbeStelle(kapitel: b.kapitel2, szene: b.szene22))
        #expect(szene.wert == .ablesen)
        #expect(szene.istEigen)
        let abschnitt = PlanErbe.sprechArt(
            in: b.plan, video: b.video, vorgabe: .frei,
            stelle: ErbeStelle(kapitel: b.kapitel2, szene: b.szene22, abschnitt: b.abschnittB))
        #expect(abschnitt.wert == .ablesen)
        #expect(abschnitt.von == .szene)
        #expect(abschnitt.istGeerbt)
    }

    @Test("C1 Sprech-Art: eine Szene nur mit Stichworten ist immer Frei, auch wenn darüber Ablesen gilt")
    func sprechArtOhneText() {
        let video = BestandHilfen.video("Stichworte")
        let stichworte = Teil(titel: "Nur Stichworte", art: .sprechen, stichworte: ["Form", "Ofen"], sprechArt: .ablesen)
        let handlung = Teil(titel: "Gießen", art: .handlung)
        let kapitel = Abschnitt(titel: "Eins", farbe: 1, zielDauerMs: 10_000, teile: [stichworte, handlung], sprechArt: .ablesen)
        let plan = Plan(videoId: video.id, abschnitte: [kapitel])
        let frei = PlanErbe.sprechArt(in: plan, video: video, vorgabe: .ablesen, stelle: ErbeStelle(kapitel: kapitel, szene: stichworte))
        #expect(frei.wert == .frei)
        #expect(frei.quelle == .ohneText)
        // Eine Handlung wird nicht gesprochen: sie erbt einfach.
        let geerbt = PlanErbe.sprechArt(in: plan, video: video, vorgabe: .frei, stelle: ErbeStelle(kapitel: kapitel, szene: handlung))
        #expect(geerbt.wert == .ablesen)
        #expect(geerbt.von == .kapitel)
    }

    // MARK: Erb-Tabelle C1 – Art, Titel, Text erben nicht; Dauer von unten nach oben

    @Test("C1: Art, Titel und Text erben nicht – eine Szene ohne Titel heißt „Szene N“, ihre Art ist ihre eigene")
    func nichtGeerbt() throws {
        var b = Self.beispiel()
        b.plan.abschnitte[1].teile.append(Teil(titel: "", art: .handlung, festeDauerMs: 5_000))
        let baum = try Self.baum(b)
        let ohneTitel = try Self.zeile(baum, b.plan.abschnitte[1].teile[2].id)
        let gliederung = PlanGliederung.bauen(plan: b.plan, tempo: 150)
        #expect(ohneTitel.name == gliederung.kapitel[1].szenen[2].szene.name)
        #expect(ohneTitel.name.hasPrefix(PlanEbene.szene.wort))
        #expect(ohneTitel.artWort == PlanSeite.artWort(.handlung))
        #expect(ohneTitel.textAnfang == nil)
        #expect(try Self.zeile(baum, b.szene21.id).artWort == PlanSeite.artWort(.sprechen))
        // Plaketten gibt es nur für die drei Angaben, die erben.
        let arten = Set(baum.zeilen.flatMap { z in z.angaben.map { $0.art } })
        #expect(arten.isSubset(of: Set(PlanAngabeArt.allCases)))
    }

    @Test("C1 Dauer: von unten nach oben – das Kapitel dauert so lange wie seine Szenen, das Video wie seine Kapitel")
    func dauerVonUnten() throws {
        let b = Self.beispiel()
        let baum = try Self.baum(b)
        let kapitel = try Self.zeile(baum, b.kapitel2.id)
        let szenen = b.kapitel2.teile.map { PlanRechnung.dauerMs(teil: $0, tempo: 150) }.reduce(0, +)
        #expect(kapitel.dauerMs == szenen)
        #expect(kapitel.dauerText == DauerText.uhr(ms: szenen))
        let kapitelSumme = baum.zeilen.filter { $0.ebene == .kapitel }.map { $0.dauerMs }.reduce(0, +)
        #expect(baum.gesamtMs == kapitelSumme)
        #expect(baum.laengeText == DauerText.uhr(ms: kapitelSumme))
        let abschnitte = baum.zeilen.filter { $0.ebene == .abschnitt }.map { $0.dauerMs }.reduce(0, +)
        let szene22 = try Self.zeile(baum, b.szene22.id)
        #expect(abschnitte == szene22.dauerMs)
    }

    // MARK: Plan-Baum – nur was neu ist

    @Test("Beispiel des Auftrags: Kapitel 2 zeigt Werkbank und Kamera B, 2.1 nichts, 2.2 nur Kamera A, 2.2 b nur Garten")
    func beispielDesAuftrags() throws {
        let b = Self.beispiel()
        let baum = try Self.baum(b)
        let kapitel = try Self.zeile(baum, b.kapitel2.id)
        #expect(kapitel.angaben == [PlanAngabe(art: .ort, text: "Werkbank"), PlanAngabe(art: .kamera, text: "Kamera B")])
        #expect(kapitel.kurzname == "2")
        let szene21 = try Self.zeile(baum, b.szene21.id)
        #expect(szene21.angaben.isEmpty)
        #expect(szene21.kurzname == "2.1")
        let szene22 = try Self.zeile(baum, b.szene22.id)
        #expect(szene22.angaben == [PlanAngabe(art: .kamera, text: "Kamera A")])
        let a = try Self.zeile(baum, b.abschnittA.id)
        #expect(a.angaben.isEmpty)
        let zeileB = try Self.zeile(baum, b.abschnittB.id)
        #expect(zeileB.angaben == [PlanAngabe(art: .ort, text: "Garten")])
        #expect(zeileB.kurzname == "2.2 b")
        #expect(zeileB.nummer == "b")
        #expect(zeileB.tiefe == 2)
        // Die wirksamen Werte gelten trotzdem: 2.1 steht an der Werkbank mit Kamera B.
        let stelle = ErbeStelle(kapitel: b.kapitel2, szene: b.szene21)
        #expect(PlanErbe.ort(in: b.plan, stelle: stelle).ortId == Self.werkbank.id)
        #expect(PlanErbe.kamera(in: b.plan, stelle: stelle).wert == .b)
        // Kapitel 1 nennt nichts, die Sprech-Art ist überall die des Kontos: keine Plakette.
        #expect(try Self.zeile(baum, b.plan.abschnitte[0].id).angaben.isEmpty)
        #expect(baum.zeilen.allSatisfy { z in !z.angaben.contains { $0.art == .sprechArt } })
    }

    @Test("Nennt eine Ebene denselben Wert wie darüber, steht keine Plakette da (das ist nichts Eigenes)")
    func gleichWieOben() throws {
        var b = Self.beispiel()
        b.plan.abschnitte[1].teile[0].kameraWunsch = .b
        b.plan.abschnitte[1].teile[0].ortId = Self.werkbank.id
        b.plan.ortId = Self.werkbank.id
        let baum = try Self.baum(b)
        #expect(try Self.zeile(baum, b.szene21.id).angaben.isEmpty)
        #expect(try Self.zeile(baum, b.kapitel2.id).angaben == [PlanAngabe(art: .kamera, text: "Kamera B")])
        #expect(baum.kopf.ort == "Werkbank")
        #expect(baum.kopf.ortId == Self.werkbank.id)
    }

    @Test("Sprech-Art: Plakette nur, wo sie anders ist als darüber; der Kopf zeigt die des Videos oder des Kontos")
    func sprechArtPlakette() throws {
        var b = Self.beispiel()
        b.plan.abschnitte[1].sprechArt = .frei
        let baum = try Self.baum(b, vorgabe: .ablesen)
        #expect(baum.kopf.sprechArt == Bearbeiten.sprechArtWort(.ablesen))
        #expect(baum.kopf.sprechArtVomKonto)
        let kapitel = try Self.zeile(baum, b.kapitel2.id)
        #expect(kapitel.angaben.contains(PlanAngabe(art: .sprechArt, text: Bearbeiten.sprechArtWort(.frei))))
        let szene21 = try Self.zeile(baum, b.szene21.id)
        #expect(!szene21.angaben.contains { $0.art == .sprechArt })

        b.video.drehText = .frei
        let mitVideo = try Self.baum(b, vorgabe: .ablesen)
        #expect(mitVideo.kopf.sprechArt == Bearbeiten.sprechArtWort(.frei))
        #expect(!mitVideo.kopf.sprechArtVomKonto)
        let kapitelMitVideo = try Self.zeile(mitVideo, b.kapitel2.id)
        #expect(!kapitelMitVideo.angaben.contains { $0.art == .sprechArt })
    }

    @Test("Ein Ort, den es nicht gibt, bekommt keine Plakette; PlanErbe nennt ihn trotzdem")
    func unbekannterOrt() throws {
        var b = Self.beispiel()
        let fremd = Kennung()
        b.plan.abschnitte[1].teile[0].ortId = fremd
        let baum = try Self.baum(b)
        #expect(try Self.zeile(baum, b.szene21.id).angaben.isEmpty)
        #expect(PlanErbe.ort(in: b.plan, szene: b.szene21.id).ortId == fremd)
    }

    // MARK: Plan-Baum – auf und zu

    @Test("Zugeklappt: nur die Kapitel, mit Zahl der Szenen und dem, was darunter neu ist")
    func zugeklappt() throws {
        let b = Self.beispiel()
        let baum = try Self.baum(b, offen: [])
        #expect(baum.zeilen.count == b.plan.abschnitte.count)
        #expect(baum.zeilen.allSatisfy { z in z.ebene == .kapitel && z.kannAufklappen && !z.istOffen })
        let kapitel = try Self.zeile(baum, b.kapitel2.id)
        #expect(kapitel.zusammenfassung == "2 Szenen")
        #expect(kapitel.darunterNeu == [PlanAngabe(art: .kamera, text: "Kamera A"), PlanAngabe(art: .ort, text: "Garten")])
        #expect(try Self.zeile(baum, b.plan.abschnitte[0].id).zusammenfassung == "1 Szene")
        #expect(kapitel.standText == PlanSeite.standText(zuDrehen: 2, gedreht: 0))
    }

    @Test("Aufklappen zeigt die Zeilen darunter; eine Szene ohne Abschnitte klappt nicht auf")
    func aufklappen() throws {
        let b = Self.beispiel()
        let offen = PlanBaum.umschalten(b.kapitel2.id.text, offen: [])
        let baum = try Self.baum(b, offen: offen)
        #expect(baum.zeilen.map { $0.kennung } == [b.plan.abschnitte[0].id, b.kapitel2.id, b.szene21.id, b.szene22.id])
        let kapitel = try Self.zeile(baum, b.kapitel2.id)
        #expect(kapitel.istOffen)
        #expect(kapitel.zusammenfassung == nil)
        #expect(kapitel.darunterNeu.isEmpty)
        let szene21 = try Self.zeile(baum, b.szene21.id)
        #expect(!szene21.kannAufklappen)
        #expect(szene21.zusammenfassung == nil)
        #expect(szene21.textAnfang == "So sieht es aus. Alles liegt bereit.")
        let szene22 = try Self.zeile(baum, b.szene22.id)
        #expect(szene22.kannAufklappen)
        #expect(szene22.zusammenfassung == "2 Abschnitte")
        #expect(szene22.darunterNeu == [PlanAngabe(art: .ort, text: "Garten")])
        #expect(szene22.textAnfang == nil)

        let ganz = try Self.baum(b, offen: PlanBaum.umschalten(b.szene22.id.text, offen: offen))
        let abschnittB = try Self.zeile(ganz, b.abschnittB.id)
        #expect(abschnittB.textAnfang == "Draußen trocknet sie. Morgen wird gegossen.")
        #expect(!abschnittB.kannAufklappen)
        // Zuklappen des Kapitels versteckt alles darunter; die offene Szene bleibt gemerkt.
        let zu = PlanBaum.umschalten(b.kapitel2.id.text, offen: PlanBaum.umschalten(b.szene22.id.text, offen: offen))
        #expect(zu.contains(b.szene22.id.text))
        #expect(try Self.baum(b, offen: zu).zeilen.count == b.plan.abschnitte.count)
    }

    @Test("Beim ersten Öffnen ist das erste Kapitel offen, das noch nicht fertig gedreht ist")
    func anfangsOffen() {
        let b = Self.beispiel()
        let ohneTake = PlanBaum.anfangsOffen(plan: b.plan, bestand: Self.bestand(b.video), tempo: 150)
        #expect(ohneTake == [b.plan.abschnitte[0].id.text])
        let hookGedreht = Self.bestand(b.video, brauchbar: [b.plan.abschnitte[0].teile[0].id])
        #expect(PlanBaum.anfangsOffen(plan: b.plan, bestand: hookGedreht, tempo: 150) == [b.kapitel2.id.text])
        let alle = Self.bestand(b.video, brauchbar: Set(b.plan.alleTeile.map { $0.id }))
        #expect(PlanBaum.anfangsOffen(plan: b.plan, bestand: alle, tempo: 150).isEmpty)
    }

    @Test("Ohne Plan, ohne Kapitel oder mit dem Plan eines anderen Videos gibt es keinen Baum")
    func keinBaum() {
        let b = Self.beispiel()
        let bestand = Self.bestand(b.video)
        #expect(PlanBaum.bauen(plan: nil, bestand: bestand, tempo: nil, vorgabe: .ablesen, orte: [], offen: []) == nil)
        let leer = Plan(videoId: b.video.id)
        #expect(PlanBaum.bauen(plan: leer, bestand: bestand, tempo: nil, vorgabe: .ablesen, orte: [], offen: []) == nil)
        let fremd = Self.bestand(BestandHilfen.video("Anderes"))
        #expect(PlanBaum.bauen(plan: b.plan, bestand: fremd, tempo: nil, vorgabe: .ablesen, orte: [], offen: []) == nil)
    }

    // MARK: Plan aus beispiele/day13

    @Test("day13: der Baum hat alle Kapitel und Szenen, jede Szene zeigt ihren eigenen Kamera-Wunsch, keinen Ort")
    func day13Baum() throws {
        let daten = try Day13.laden()
        let plan = try #require(daten.plaene["day13"])
        let video = try #require(daten.videos["day13"])
        let bestand = Self.bestand(video)
        let baum = try #require(PlanBaum.bauen(
            plan: plan, bestand: bestand, tempo: nil, vorgabe: .ablesen, orte: [], offen: Self.alleOffen(plan)))
        #expect(baum.zeilen.filter { $0.ebene == .kapitel }.count == plan.abschnitte.count)
        #expect(baum.zeilen.filter { $0.ebene == .szene }.count == plan.alleTeile.count)
        for teil in plan.alleTeile {
            let zeile = try Self.zeile(baum, teil.id)
            let kamera = zeile.angaben.filter { $0.art == .kamera }.map { $0.text }
            let erwartet = PlanSeite.kameraText(teil.kameraWunsch).map { [$0] } ?? []
            #expect(kamera == erwartet)
            #expect(!zeile.angaben.contains { $0.art == .ort })
        }
        #expect(baum.kopf.ort == nil)
        #expect(baum.kopf.kamera == nil)
        let gliederung = PlanGliederung.bauen(plan: plan, tempo: nil)
        #expect(baum.gesamtMs == gliederung.gesamtMs)
        let timeline = try #require(VideoSeiteTimeline.bauen(plan: plan, bestand: bestand, tempo: nil))
        #expect(baum.zaehlung == timeline.zaehlung)
        // Zugeklappt nur die Kapitel; Kapitel 2 zeigt, welche Kameras darunter gewünscht sind.
        let zu = try #require(PlanBaum.bauen(plan: plan, bestand: bestand, tempo: nil, vorgabe: .ablesen, orte: [], offen: []))
        #expect(zu.zeilen.count == plan.abschnitte.count)
        let zweites = try Self.zeile(zu, plan.abschnitte[1].id)
        var kameras: [String] = []
        for teil in plan.abschnitte[1].teile {
            if let text = PlanSeite.kameraText(teil.kameraWunsch), !kameras.contains(text) { kameras.append(text) }
        }
        #expect(zweites.darunterNeu.filter { $0.art == .kamera }.map { $0.text } == kameras)
    }
}
