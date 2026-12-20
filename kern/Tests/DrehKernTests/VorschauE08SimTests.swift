import Foundation
import Testing
@testable import DrehKern

// Auftrag E08: die Vorschau-Filme im ganzen Lauf. Erst die Nachbildung der Leitung (`KopplungSim`): ein Dreh von 5 Minuten, die
// Vorschau-Datei entsteht erst nach dem Stopp, alle Stücke stehen dann auf einmal bereit. Dann der Weg mit den echten
// Steuerungen (`KopplungsSpiel`) und der Ablage im Speicher: Die Datei der Regie ist byte-gleich der Datei der Kamera.

@Suite("Vorschau-Filme im Lauf (E08)")
struct VorschauE08SimTests {
    typealias K = Kopplung

    /// Ende des Drehs und Dauer des Exports der Vorschau-Datei in der Nachbildung.
    static let endeMs = 310_000
    static let exportMs = 20_000
    /// Auftrag E08: 5 Minuten Aufnahme sind in weniger als 2 Minuten (nach dem Dreh-Ende) bei der Regie.
    static let budgetMs = 120_000

    static func fertig(_ sim: KopplungSim, _ ids: [Kennung]) -> Bool {
        ids.allSatisfy { sim.regie.vorschauText($0) == "Vorschau von \(sim.regie.buchstabe($0)?.rawValue ?? "?") vollständig" }
    }

    /// Läuft in Schritten bis `bedingung` gilt, höchstens bis `bisMs`. Rückgabe: die Zeit, zu der sie galt (nil: nie).
    static func bis(_ sim: KopplungSim, ab: Int, bisMs: Int, schritt: Int = 250, _ bedingung: () -> Bool) -> Int? {
        var t = ab
        while t <= bisMs {
            sim.laufen(bisMs: t)
            if bedingung() { return t }
            t += schritt
        }
        return nil
    }

    @Test("5 Minuten Aufnahme: die Vorschau von B und C ist in weniger als 2 Minuten nach dem Dreh-Ende vollständig")
    func fuenfMinuten() {
        let sim = KopplungSim(kameras: 2, saat: 21)
        sim.vorschauExportMs = Self.exportMs
        sim.ueblicherDreh(endeMs: Self.endeMs)
        let ids = [K.b, K.c]
        let zeit = Self.bis(sim, ab: Self.endeMs, bisMs: Self.endeMs + 400_000) { Self.fertig(sim, ids) }
        #expect(zeit != nil)
        let dauer = (zeit ?? Int.max) - Self.endeMs
        #expect(dauer < Self.budgetMs)
        // Mehr als 20 Stücke je Kamera: so lang war der Clip.
        let n = VorschauRegel.anzahl(dauerMs: sim.clips(0).first?.dauerMs ?? 0)
        #expect(n > 20)
        #expect(sim.nachforderungNichtRuhig == 0)
        #expect(sim.vorschauNebenAnderem == 0)
        #expect(sim.grundpruefung() == [])
    }

    @Test("Abriss mitten in der Übertragung: nach dem Abriss kommen die fehlenden Stücke nach, es fehlt nichts")
    func abrissWaehrendDerUebertragung() {
        var leitung = LeitungsEinstellung()
        // Der Export ist bei Ende + 20 s fertig; die Übertragung beginnt dann. 8,7 s Abriss kurz nach dem Beginn (B und C).
        leitung.abrisse = [SimAbriss(geraet: nil, vonMs: Self.endeMs + Self.exportMs + 300, bisMs: Self.endeMs + Self.exportMs + 9000)]
        let sim = KopplungSim(kameras: 2, saat: 22, leitung: leitung)
        sim.vorschauExportMs = Self.exportMs
        sim.ueblicherDreh(endeMs: Self.endeMs)
        let ids = [K.b, K.c]
        let zeit = Self.bis(sim, ab: Self.endeMs, bisMs: Self.endeMs + 600_000) { Self.fertig(sim, ids) }
        #expect(zeit != nil)
        let dauer = (zeit ?? Int.max) - Self.endeMs
        #expect(dauer < 2 * Self.budgetMs)
        #expect(sim.verloren > 0)
        #expect(sim.nachforderungNichtRuhig == 0)
    }

    @Test("Stücke gehen unterwegs verloren: sie werden nachgefordert, bis alles da ist")
    func verlorenUndNachgefordert() {
        let sim = KopplungSim(kameras: 2, saat: 23)
        sim.vorschauExportMs = Self.exportMs
        sim.vorschauVerwerfen = 6
        sim.ueblicherDreh(endeMs: Self.endeMs)
        let zeit = Self.bis(sim, ab: Self.endeMs, bisMs: Self.endeMs + 600_000) { Self.fertig(sim, [K.b, K.c]) }
        #expect(zeit != nil)
        #expect(sim.vorschauVerwerfen == 0)
        let dauer = (zeit ?? Int.max) - Self.endeMs
        #expect(dauer < 2 * Self.budgetMs)
        #expect(sim.nachforderungen >= 1)
    }

    @Test("Die App der Kamera B startet neu, bevor alles bei der Regie ist: B ist „nicht möglich“, das Nachfordern endet, C ist da")
    func kameraNeustart() {
        let sim = KopplungSim(kameras: 2, saat: 24)
        sim.vorschauExportMs = Self.exportMs
        sim.ueblicherDreh(endeMs: Self.endeMs)
        // Warten, bis von B die ersten Stücke angekommen sind, aber noch nicht alle: dann stürzt die App ab.
        let ab = Self.endeMs + Self.exportMs
        let teilweise = Self.bis(sim, ab: ab, bisMs: ab + 60_000, schritt: 20) {
            let erhalten = sim.regie.vorschauStaende[K.b]?.first?.erhalten.count ?? 0
            return erhalten >= 3
        }
        #expect(teilweise != nil)
        let t = (teilweise ?? ab) + 50
        sim.planen(Double(t), .appBeenden(0))
        sim.planen(Double(t + 1500), .appStarten(0, naechsteClipNummer: 2))
        let zeit = Self.bis(sim, ab: t, bisMs: t + 200_000) {
            sim.regie.vorschauText(K.b) == "Vorschau von B nicht möglich" && sim.regie.vorschauText(K.c) == "Vorschau von C vollständig"
        }
        #expect(zeit != nil)
        // Danach fordert die Regie für B nichts mehr nach.
        let davor = sim.nachforderungen
        sim.laufen(bisMs: (zeit ?? t) + 60_000)
        #expect(sim.nachforderungen == davor)
        #expect(sim.regie.vorschauText(K.b) == "Vorschau von B nicht möglich")
        #expect(sim.grundpruefung(ende: false) == [])
    }
}

@Suite("Vorschau-Filme mit den echten Steuerungen (E08)", .serialized)
struct VorschauE08SpielTests {
    typealias K = Kopplung

    @Test("Nach dem Dreh liegt bei der Regie je Kamera eine Vorschau-Datei, byte-gleich mit der der Kamera")
    func ganzerWeg() async throws {
        let bytes = 180_000
        let quelleB = SpeicherVorschauQuelle(bytes: bytes)
        let ablage = SpeicherVorschauAblage()
        let sammler = FertigSammler()
        let empfang = VorschauEmpfang(ablage: ablage.ablage(), fertig: { c in await sammler.dazu(c) })
        let s = try await KopplungsSpiel.gekoppelt(vorschauQuelle: quelleB.quelle())
        await s.regie.vorschauEmpfangSetzen(empfang)
        try await s.teilStarten()
        await s.vor(3000)
        await s.vor(14_000)
        try await s.regie.nochmal()
        await s.ruhe()
        await s.vor(17_000)
        try await s.weiter()
        await s.vor(9000)
        try await s.weiter()
        await s.vor(20_000)
        try await s.weiter()
        // Nachlauf, Stopp, Export, Stücke.
        await s.vor(8000)
        var fertig = 0
        for _ in 0..<60 where fertig < 2 {
            await s.vor(1000)
            fertig = await sammler.clips.count
        }
        #expect(fertig == 2)
        let clips = await s.regie.clips()
        let sichtbar = await sammler.clips
        for kamera in [K.b, K.c] {
            let clip = clips.first { $0.geraetId == kamera }
            #expect(clip != nil)
            guard let clip else { continue }
            let name = VorschauRegel.dateiname(zu: clip.dateiname)
            let datei = await ablage.datei(name)
            #expect(datei == SpeicherVorschauQuelle.inhalt(clip, bytes))
            let fertigerClip = sichtbar.first { $0.id == clip.id }
            #expect(fertigerClip?.vorschauDateiname == name)
            let teile = await ablage.teileZahl(clip.id)
            #expect(teile == 0)
        }
        // Der Ablauf der Regie und der Empfang zählen dasselbe.
        let stand = await empfang.staende()
        let vollstaendig = stand.values.flatMap { $0 }.allSatisfy { $0.fehlende.isEmpty }
        #expect(vollstaendig)
    }
}
