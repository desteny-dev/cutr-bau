import Foundation
import Testing
@testable import DrehKern

/// Auftrag FK3A (Befunde FP3 H1, M4, G3, G7): Übergabe und Rohschnitt rechnen Dreh-Zeit, Stelle im Clip und
/// Kamera-Wahl nach denselben Regeln (`DrehZeit`, `Kamerawahl`).
@Suite("FK3A: Dreh-Zeit, Stelle im Clip und Kamera-Wahl – Übergabe und Rohschnitt rechnen gleich")
struct NachtragFK3ATests {
    typealias Bau = RohBau

    static let kuerzel = "D13"
    /// Ein Bild bei 25 Bildern je Sekunde (Vorgabe der Clips).
    static let bildMs = Bilder.ms(bild: 1, bildrate: 25)

    // MARK: Hilfen

    static func buchstabe(_ dateiname: String) -> KameraBuchstabe? {
        Clipname(text: dateiname)?.geraet
    }

    /// Das Stück der Übergabe, das eine Kamera zu einem Teil zeigt.
    static func uebergabeStueck(_ liste: Schnittliste, _ name: String, _ kamera: KameraBuchstabe) -> Stueck? {
        liste.stuecke.first { $0.name == name && buchstabe($0.clip) == kamera }
    }

    /// Alle Kameras, die in der Übergabe zu einem Teil ein Stück haben.
    static func uebergabeKameras(_ liste: Schnittliste, _ name: String) -> Set<KameraBuchstabe> {
        Set(liste.stuecke.filter { $0.name == name }.compactMap { buchstabe($0.clip) })
    }

    /// Die Kamera auf der obersten Spur.
    static func uebergabeOben(_ liste: Schnittliste, _ name: String) -> KameraBuchstabe? {
        let alle = liste.stuecke.filter { $0.name == name }
        guard let oben = alle.max(by: { $0.spur < $1.spur }) else { return nil }
        return buchstabe(oben.clip)
    }

    /// Die Kamera, deren Ton hörbar bleibt (das Stück ohne „stumm“).
    static func uebergabeTon(_ liste: Schnittliste, _ name: String) -> KameraBuchstabe? {
        guard let hoerbar = liste.stuecke.first(where: { $0.name == name && !$0.stumm }) else { return nil }
        return buchstabe(hoerbar.clip)
    }

    // MARK: Beweis: Regie-Ablauf → Übergabe → Rohschnitt

    @Test("Beweis: Countdown, erstes Bild der Regie 180 ms danach, Kamera B, Regie-Uhr seit 3 Tagen – Übergabe und Rohschnitt rechnen gleich")
    func beweis() throws {
        // Der Dreh geht durch `RegieAblauf` (nachgestellte Leitung): „Drehen starten“ bei 10 s, Countdown 3 s.
        let sim = KopplungSim(kameras: 1, saat: 21)
        sim.regieUhrNull = 3 * 86_400_000
        sim.regieStartMs = 180
        sim.ueblicherDreh(endeMs: 100_000)
        sim.laufen(bisMs: 140_000)
        #expect(sim.grundpruefung() == [])

        // Der Clip der Regie bekommt `start_dreh_ms` aus seinem ersten Bild: wahre Zeit des Bildes minus Ende des Countdowns.
        let null = try #require(sim.nullMs)
        let start = try #require(sim.starts.first(where: { $0.clipId == nil }))
        let regieClipOhne = try #require(sim.regieClips.first)
        #expect(regieClipOhne.startDrehMs == nil)
        var regieClip = sim.regie.eigenerClip(regieClipOhne)
        regieClip.dauerMs = 80_000
        var alterClip = regieClipOhne
        alterClip.dauerMs = 80_000
        let startRegie = try #require(regieClip.startDrehMs)
        let wahrerStart = sim.regieUhr(start.wahrMs) - null
        #expect(startRegie == wahrerStart)
        #expect(startRegie >= 180)

        let kameraClips = sim.clips(0)
        #expect(kameraClips.count == 1)
        let clipB = try #require(kameraClips.first)
        let startB = try #require(clipB.startDrehMs)
        #expect(Self.buchstabe(clipB.dateiname) == .b)

        let regie = Geraet(id: KopplungSim.regieId, name: "iPhone 16 Pro", rolle: .regie, buchstabe: .d)
        let kameraB = Geraet(id: Kopplung.b, name: "iPhone 18 Pro Max", rolle: .kamera, buchstabe: .b)
        // Die Takes der Regie in Dreh-Zeit: die Aufnahme beginnt bei 0 (Ende des Countdowns), das erste Bild kommt später.
        let dreh = Bau.dreh(Kopplung.dreh, regie: regie, [
            .aufnahmeStart(0),
            .take(1, 10_000, 20_000, .gut),
            .take(2, 25_000, 33_000, .gut),
            .take(3, 40_000, 52_000, .gut),
            .aufnahmeEnde(60_000),
        ])
        let plan = Bau.plan([[Bau.teil(1), Bau.teil(2, wunsch: .b), Bau.teil(3, wunsch: .b)]])
        let clips = [regieClip] + kameraClips
        let roh = Rohschnitt.rechnen(RohschnittEingabe(
            plan: plan, drehs: [dreh], clips: clips, geraete: [regie, kameraB]))
        let liste = try Uebergabe.schnittliste(UebergabeEingabe(
            videoKuerzel: Self.kuerzel, plan: plan, drehs: [dreh], clips: clips))
        // Dasselbe mit einem alten Dreh: der Clip der Regie hat kein `start_dreh_ms`, es gilt der Beginn der Aufnahme.
        let alt = try Uebergabe.schnittliste(UebergabeEingabe(
            videoKuerzel: Self.kuerzel, plan: plan, drehs: [dreh], clips: [alterClip] + kameraClips))

        let teile = plan.alleTeile
        #expect(roh.stuecke.count == teile.count)
        let arten = roh.unsicher.flatMap { $0.gruende.map(\.art) }
        #expect(!arten.contains(.keinBild))
        for (i, teil) in teile.enumerated() {
            guard i < roh.stuecke.count else { continue }
            let stueck = roh.stuecke[i]
            let name = Uebergabe.teilName(abschnitt: 1, teil: i + 1, titel: teil.titel)
            // Der Rohschnitt findet für jeden Teil eine Kamera; D und B haben das ganze Stück.
            #expect(stueck.kamera.geraetId != nil, "\(name)")
            #expect(Set(stueck.bild.map(\.kamera)) == Set<KameraBuchstabe>([.b, .d]), "\(name)")
            // Nichts wird von den Take-Zeiten abgezogen: Take ± Zugabe in Dreh-Zeit.
            let sollVon = stueck.take.vonMs - Uebergabe.zugabeMs
            let sollBis = stueck.take.bisMs + Uebergabe.zugabeMs
            #expect(stueck.drehVonMs == sollVon, "\(name)")
            #expect(stueck.drehBisMs == sollBis, "\(name)")
            guard let d = stueck.bild.first(where: { $0.kamera == .d }),
                  let b = stueck.bild.first(where: { $0.kamera == .b }),
                  let uD = Self.uebergabeStueck(liste, name, .d),
                  let uB = Self.uebergabeStueck(liste, name, .b),
                  let uAlt = Self.uebergabeStueck(alt, name, .d)
            else {
                Issue.record("\(name): ein Stück fehlt in Rohschnitt oder Übergabe")
                continue
            }
            // Rohschnitt: Stelle im Clip = Dreh-Zeit minus erstes Bild des Clips (Regie 180 ms, B eigener Wert).
            let dErwartet = stueck.drehVonMs - startRegie
            let bErwartet = stueck.drehVonMs - startB
            #expect(d.vonImClipMs == dErwartet, "\(name)")
            #expect(b.vonImClipMs == bErwartet, "\(name)")
            // Übergabe: gleiche Stelle auf ein Bild genau.
            let abwD = abs(uD.vonMs - d.vonImClipMs)
            let abwB = abs(uB.vonMs - b.vonImClipMs)
            #expect(abwD <= Self.bildMs, "\(name): D")
            #expect(abwB <= Self.bildMs, "\(name): B")
            // D und B zeigen in der Übergabe denselben Augenblick der Dreh-Zeit (auf ein Bild genau).
            let augenblickD = uD.vonMs + startRegie
            let augenblickB = uB.vonMs + startB
            let ungleich = abs(augenblickD - augenblickB)
            #expect(ungleich <= Self.bildMs, "\(name): D und B")
            // Der Abstand von D und B im Clip ist in beiden Wegen derselbe (auf ein Bild genau).
            let abstandRoh = b.vonImClipMs - d.vonImClipMs
            let abstandUebergabe = uB.vonMs - uD.vonMs
            let abstandUnterschied = abs(abstandRoh - abstandUebergabe)
            #expect(abstandUnterschied <= Self.bildMs, "\(name): Abstand")
            // Gleiche Länge in beiden Clips (Übergabe: B in ganzen Bildern, D in ms), und wie im Rohschnitt auf ein Bild genau.
            let laengeD = uD.bisMs - uD.vonMs
            let laengeB = uB.bisMs - uB.vonMs
            let laengeUnterschied = abs(laengeD - laengeB)
            #expect(laengeUnterschied <= Self.bildMs, "\(name): Länge D und B")
            let laengeRoh = d.bisImClipMs - d.vonImClipMs
            let laengeAbweichung = abs(laengeRoh - laengeD)
            #expect(laengeAbweichung <= Self.bildMs, "\(name)")
            // Ohne `start_dreh_ms` am Clip der Regie (alter Dreh) liegt das Stück um dessen Start weiter hinten im Clip.
            let verschoben = uAlt.vonMs - uD.vonMs
            let verschiebung = abs(verschoben - startRegie)
            #expect(verschiebung <= Self.bildMs, "\(name): alter Dreh")
            // Gleiche Kamera in beiden Wegen.
            #expect(Self.uebergabeOben(liste, name) == stueck.kamera.buchstabe, "\(name)")
        }
    }

    // MARK: Fünf Fälle für die Kamera-Wahl

    /// Was in einem Fall herauskommen soll.
    struct Soll {
        var kamera: KameraBuchstabe
        var grund: KameraGrund
        /// Kameras, die ein Stück haben (Bild in der Rohschnitt, Spur in der Übergabe).
        var kameras: Set<KameraBuchstabe>
        var ton: KameraBuchstabe
    }

    /// Beide Wege für denselben Dreh: Rohschnitt (Haupt-Kamera und Ton-Gerät D) und Übergabe.
    static func beideWege(_ plan: Plan, _ drehs: [DrehMitEreignissen], _ clips: [Clip]) throws -> (Rohschnitt, Schnittliste) {
        let roh = Bau.rechnen(plan, drehs, clips)
        let liste = try Uebergabe.schnittliste(UebergabeEingabe(
            videoKuerzel: kuerzel, plan: plan, drehs: drehs, clips: clips))
        return (roh, liste)
    }

    /// Vergleicht Teil `n` (1-basiert, ein Abschnitt) in beiden Wegen mit dem Erwarteten und untereinander.
    static func vergleichen(_ roh: Rohschnitt, _ liste: Schnittliste, teil n: Int, _ soll: Soll, _ fall: String) {
        guard roh.stuecke.count >= n else {
            Issue.record("\(fall): Teil \(n) fehlt im Rohschnitt")
            return
        }
        let stueck = roh.stuecke[n - 1]
        let name = Uebergabe.teilName(abschnitt: 1, teil: n, titel: "Teil \(n)")
        #expect(stueck.kamera.buchstabe == soll.kamera, "\(fall): Kamera im Rohschnitt")
        #expect(stueck.kamera.grund == soll.grund, "\(fall): Grund im Rohschnitt")
        #expect(uebergabeOben(liste, name) == soll.kamera, "\(fall): Kamera in der Übergabe")
        #expect(Set(stueck.bild.map(\.kamera)) == soll.kameras, "\(fall): Bilder im Rohschnitt")
        #expect(uebergabeKameras(liste, name) == soll.kameras, "\(fall): Spuren in der Übergabe")
        #expect(stueck.ton?.kamera == soll.ton, "\(fall): Ton im Rohschnitt")
        #expect(uebergabeTon(liste, name) == soll.ton, "\(fall): Ton in der Übergabe")
        // Dieselbe Stelle im Clip, auf ein Bild genau.
        for bild in stueck.bild {
            guard let u = uebergabeStueck(liste, name, bild.kamera) else { continue }
            let abweichungVon = abs(u.vonMs - bild.vonImClipMs)
            #expect(abweichungVon <= bildMs, "\(fall): Stelle von \(bild.kamera.rawValue)")
            let laengeRoh = bild.bisImClipMs - bild.vonImClipMs
            let laengeUebergabe = u.bisMs - u.vonMs
            let abweichungLaenge = abs(laengeRoh - laengeUebergabe)
            #expect(abweichungLaenge <= bildMs, "\(fall): Länge von \(bild.kamera.rawValue)")
        }
    }

    /// Ein Take von 10 s bis 20 s (Stück mit Zugabe 9,7 s bis 20,3 s), alle Clips ab 0 s.
    static func einDreh() -> DrehMitEreignissen {
        Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 10_000, 20_000, .gut), .aufnahmeEnde(30_000)])
    }

    static let regieD = Bau.clip(Bau.d, start: 0, dauer: 30_000, genauigkeit: 0)
    static let ganzB = Bau.clip(Bau.b, start: 0, dauer: 30_000, genauigkeit: 8)
    static let ganzA = Bau.clip(Bau.a, start: 0, dauer: 30_000, genauigkeit: nil)

    @Test("Kamera-Wahl, fünf Fälle: nur A hat den Take · Wunsch A · B knapp (Rohschnitt nimmt B, Übergabe nicht) · Regie-Wechsel im Nachdreh · B fehlt – sonst wählen beide gleich")
    func fuenfFaelle() throws {
        // 1. Wunsch B, aber B hat den Take nicht, nur A (Sony) hat ihn auch: A wird nie Ersatz, die Regie D bleibt.
        let bKurz = Bau.clip(Bau.b, start: 0, dauer: 5_000, genauigkeit: 8)
        let eins = try Self.beideWege(Bau.plan([[Bau.teil(1, wunsch: .b)]]), [Self.einDreh()],
                                      [Self.regieD, Self.ganzA, bKurz])
        Self.vergleichen(eins.0, eins.1, teil: 1,
                         Soll(kamera: .d, grund: .ersatz, kameras: [.a, .d], ton: .d), "nur A hat den Take")

        // 2. Wunsch A: die Sony hat keine Uhr, es gilt die Haupt-Kamera.
        let zwei = try Self.beideWege(Bau.plan([[Bau.teil(1, wunsch: .a)]]), [Self.einDreh()],
                                      [Self.regieD, Self.ganzB, Self.ganzA])
        Self.vergleichen(zwei.0, zwei.1, teil: 1,
                         Soll(kamera: .d, grund: .vorgabe, kameras: [.a, .b, .d], ton: .d), "Wunsch A")

        // 3. B knapp: B hat den Take, aber nicht die Zugabe davor (Clip beginnt bei 9,9 s, Stück bei 9,7 s).
        //    Rohschnitt (S23): B gilt, das Stück wird auf den Clip von B gekürzt. Übergabe: alle Spuren sind gleich lang,
        //    B hat das Stück der Regie nicht ganz und bekommt keine Spur („B fehlt“).
        let bKnapp = Bau.clip(Bau.b, start: 9_900, dauer: 20_100, genauigkeit: 8)
        let drei = try Self.beideWege(Bau.plan([[Bau.teil(1, wunsch: .b)]]), [Self.einDreh()], [Self.regieD, bKnapp])
        let dreiName = Uebergabe.teilName(abschnitt: 1, teil: 1, titel: "Teil 1")
        #expect(drei.0.stuecke.count == 1, "B knapp: ein Stück")
        if let stueck = drei.0.stuecke.first {
            #expect(stueck.kamera.buchstabe == .b, "B knapp: Rohschnitt nimmt B")
            #expect(stueck.kamera.grund == .plan, "B knapp: Grund Plan")
            #expect(stueck.drehVonMs == bKnapp.startDrehMs, "B knapp: Stück beginnt am ersten Bild von B")
            #expect(stueck.ton?.kamera == .d, "B knapp: Ton von D")
        }
        #expect(Self.uebergabeOben(drei.1, dreiName) == .d, "B knapp: Übergabe oben D")
        #expect(Self.uebergabeKameras(drei.1, dreiName) == [.d], "B knapp: Übergabe nur D")
        let fehlt = Uebergabe.kameraFehltName(.b, titel: "Teil 1")
        #expect(drei.1.marker.contains(where: { $0.name == fehlt }), "B knapp: Marker „B fehlt“")

        // 4. Regie-Wechsel im Nachdreh: Dreh 1 mit Regie D, Dreh 2 (Nachdreh) mit Regie B und Kamera C.
        let nachdreh = Bau.dreh(Bau.dreh2, nummer: 2, teile: [2], regie: Bau.b,
                                [.aufnahmeStart(0), .take(2, 10_000, 20_000, .gut), .aufnahmeEnde(30_000)])
        let erster = Bau.dreh(Bau.dreh1, [.aufnahmeStart(0), .take(1, 10_000, 20_000, .gut), .aufnahmeEnde(30_000)])
        let regieB = Bau.clip(Bau.b, Bau.dreh2, start: 0, dauer: 30_000, genauigkeit: 0)
        let kameraC = Bau.clip(Bau.c, Bau.dreh2, start: 0, dauer: 30_000, genauigkeit: 8)
        let vier = try Self.beideWege(Bau.plan([[Bau.teil(1), Bau.teil(2)]]), [erster, nachdreh],
                                      [Self.regieD, Self.ganzB, regieB, kameraC])
        Self.vergleichen(vier.0, vier.1, teil: 1,
                         Soll(kamera: .d, grund: .vorgabe, kameras: [.b, .d], ton: .d), "Regie-Wechsel, Dreh 1")
        // Im Nachdreh ist B die Regie: ihr Bild und ihr Ton zählen (in der Übergabe ist die Regie die Haupt-Kamera,
        // im Rohschnitt hat die Haupt-Kamera D in diesem Dreh kein Bild, also kommt B als Ersatz).
        Self.vergleichen(vier.0, vier.1, teil: 2,
                         Soll(kamera: .b, grund: .ersatz, kameras: [.b, .c], ton: .b), "Regie-Wechsel, Nachdreh")

        // 5. B fehlt: Wunsch B, aber B hat keinen Clip.
        let fuenf = try Self.beideWege(Bau.plan([[Bau.teil(1, wunsch: .b)]]), [Self.einDreh()], [Self.regieD])
        Self.vergleichen(fuenf.0, fuenf.1, teil: 1,
                         Soll(kamera: .d, grund: .ersatz, kameras: [.d], ton: .d), "B fehlt")
        let gruende = fuenf.0.unsicher.flatMap { $0.gruende.map(\.art) }
        #expect(gruende == [.kamera], "B fehlt: der Rohschnitt sagt es")
    }

    // MARK: G3

    @Test("G3: Eine Zugabe mit fester Kennung behält ihre Korrektur, auch wenn davor eine Zugabe eingefügt wird")
    func overlayKennungBleibt() throws {
        let fest = Bau.kennung(8001)
        let alt = Dazu(art: .overlay, text: "Alt", id: fest)
        let korrektur = Korrektur.neuerOverlayText("Neu", dazu: fest, teil: KorBau.teil1, am: KorBau.spaeter(1))
        let vorher = KorBau.einTake([korrektur], teil: Bau.teil(1, dazu: [alt]))
        let davor = Dazu(art: .overlay, text: "Davor", id: Bau.kennung(8002))
        let nachher = KorBau.einTake([korrektur], teil: Bau.teil(1, dazu: [davor, alt]))
        let a = try #require(vorher.stuecke.first)
        let b = try #require(nachher.stuecke.first)
        let neu = Dazu(art: .overlay, text: "Neu", id: fest)
        #expect(a.dazu == [neu])
        #expect(b.dazu == [davor, neu])
        #expect(vorher.uebersprungen.isEmpty)
        #expect(nachher.uebersprungen.isEmpty)
        // Ohne feste Kennung (alter Plan, Zugabe von Claude) hängt die Kennung an der Stelle: eine Zugabe davor
        // verschiebt sie. Eine feste Kennung hat Vorrang.
        let ohne = Dazu(art: .overlay, text: "Ohne")
        let stelle0 = Dazu.kennung(teil: KorBau.teil1, stelle: 0)
        let stelle1 = Dazu.kennung(teil: KorBau.teil1, stelle: 1)
        #expect(stelle0 != stelle1)
        #expect(ohne.festeKennung(teil: KorBau.teil1, stelle: 1) == stelle1)
        #expect(alt.festeKennung(teil: KorBau.teil1, stelle: 1) == fest)
    }

    @Test("G3: „neuerer Take“ misst in Dreh-Zeit – Wahl vor dem Ende des neueren Takes: „?“, danach nicht (auch bei großem Nullpunkt der Regie-Uhr)")
    func neuererTakeEinMass() throws {
        // Take 2 endet bei 12 s Dreh-Zeit. Die Regie-Uhr (3 Tage Nullpunkt) ändert nichts: verglichen wird in Dreh-Zeit.
        let uhren = [Bau.dreh1: DrehUhren(regieNullMs: 3 * 86_400_000, regieId: Bau.d.id)]
        func rechnen(_ am: Zeitpunkt) -> Rohschnitt {
            Rohschnitt.rechnen(RohschnittEingabe(
                plan: Bau.plan([[Bau.teil(1)]]), drehs: [KorBau.zweiTakeDreh], clips: Bau.ganz([Bau.b, Bau.c, Bau.d]),
                geraete: Bau.alle,
                korrekturen: [Korrektur.neuerTake(dreh: Bau.dreh1, nummer: 1, teil: KorBau.teil1, am: am)],
                uhren: uhren))
        }
        let frueh = rechnen(KorBau.am(5_500))
        let fruehStelle = try #require(frueh.unsicher.first)
        #expect(fruehStelle.gruende.map(\.art) == [.neuerTake])
        #expect(frueh.stuecke.first?.take.nummer == 1)
        let spaet = rechnen(KorBau.am(13_000))
        #expect(spaet.unsicher.isEmpty)
        #expect(spaet.stuecke.first?.take.nummer == 1)
    }

    // MARK: G7

    @Test("G7: Grenzen und Größen haben eine Quelle, die anderen Stellen rufen sie")
    func zahlenEineQuelle() {
        #expect(Uebergabe.uhrGrenzeMs == Bereit.uhrTonMarkeAbMs)
        #expect(Rohschnitt.abdeckungGrenzeProzent == Zuordnen.sicherAb)
    }

    @Test("G7: 256 KB des Schnitt-Dokuments stehen in schema/grenzen.json, der Kern-Wert ist derselbe")
    func dokumentGroesseWieServer() throws {
        let datei = Posten.repo.appendingPathComponent("schema").appendingPathComponent("grenzen.json")
        let roh = try JSONSerialization.jsonObject(with: Data(contentsOf: datei))
        let objekt = try #require(roh as? [String: Any])
        let wert = try #require(objekt["dokument_max_bytes"] as? Int)
        #expect(SchnittDokument.maxBytes == wert)
    }
}
