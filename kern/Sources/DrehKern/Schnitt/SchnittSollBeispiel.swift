import Foundation

/// Auftrag SN: der erfundene Film aus den Soll-Bildern (`plan/soll_schnitt/schnitt_1` bis `schnitt_6`): sechs Stücke, 0:58, vier
/// Pausen. Daraus zeichnet der Katalog seine Bilder, und Tests prüfen, dass die Regeln genau das ergeben, was im Soll-Bild steht.
public struct SchnittSollBeispiel: Sendable {
    /// Was im Abschnitt 2.1 b gesagt wird.
    public enum Versprecher: Hashable, Sendable {
        case keiner
        /// „Riss, also, äh, quer“ (Soll-Bild 4).
        case mitte
        /// Nach dem letzten Satz, hinter dem Ende des Stücks (Soll-Bild 3).
        case danach
    }

    /// Szene 1.1, 1.2, Abschnitt 2.1 a, b, c, Szene 2.2.
    public static let stuecke = [k(11), k(12), k(21), k(22), k(23), k(31)]
    /// Das gewählte Stück der Soll-Bilder.
    public static let b = k(22)

    public let stand: SchnittStand
    /// Der Pegel jedes Clips, nach Dateiname.
    public let pegel: [String: Pegel]

    static func k(_ nummer: Int) -> Kennung {
        let ende = (nummer < 10 ? "0" : "") + String(nummer)
        return Kennung(text: "e7a0b1c2-0000-4000-8000-0000000002" + ende) ?? Kennung()
    }

    /// Ein Stück Rede: gleichmäßig von `von` bis `bis` gesprochen (ms ab Beginn des Takes).
    private struct Rede {
        var text: String
        var von: Int
        var bis: Int
    }

    private struct Aufnahme {
        var take: Kennung
        var teil: Kennung
        var von: Int
        var bis: Int
        var rede: [Rede]
        var ganz = true
    }

    public static var plan: Plan {
        let hier = Teil(id: k(11), titel: "Worum es geht", art: .sprechen,
                        text: ["Vor drei Wochen habe ich angefangen, eine eigene Form zu gießen."])
        let heute = Teil(id: k(12), titel: "Was heute kommt", art: .sprechen,
                         text: ["Heute zeige ich, was ich falsch gemacht habe und wie es sicher klappt."])
        let stehen = Teil(
            id: k(20), titel: "Wo stehen wir", art: .sprechen,
            text: ["Seit Montag steht die Form auf der Werkbank.", "Der erste Guss hatte einen Riss, quer durch die Form.",
                   "Heute gieße ich neu, und diesmal wärme ich die Form vor."],
            abschnitte: [TeilAbschnitt(id: k(21), abSatz: 0), TeilAbschnitt(id: k(22), abSatz: 1), TeilAbschnitt(id: k(23), abSatz: 2)])
        let ofen = Teil(id: k(31), titel: "In den Ofen", art: .sprechen,
                        text: ["Als Nächstes kommt die Form in den Ofen, dann warte ich eine Stunde und gieße alles noch einmal."])
        return Plan(id: k(1), videoId: k(2), abschnitte: [
            Abschnitt(id: k(3), titel: "Der Anfang", farbe: 1, zielDauerMs: 15_000, teile: [hier, heute]),
            Abschnitt(id: k(4), titel: "Der Stand", farbe: 2, zielDauerMs: 45_000, teile: [stehen, ofen]),
        ])
    }

    private static func aufnahmen(_ versprecher: Versprecher) -> [Aufnahme] {
        let rede: [Rede]
        switch versprecher {
        case .keiner:
            rede = [Rede(text: "Der erste Guss hatte einen Riss, quer durch die Form.", von: 300, bis: 8_200)]
        case .mitte:
            rede = [Rede(text: "Der erste Guss hatte einen Riss,", von: 300, bis: 3_650), Rede(text: "also, äh,", von: 3_750, bis: 5_400),
                    Rede(text: "quer durch die Form.", von: 5_600, bis: 8_200)]
        case .danach:
            rede = [Rede(text: "Der erste Guss hatte einen Riss, quer durch die Form.", von: 300, bis: 8_200),
                    Rede(text: "Also, äh", von: 9_000, bis: 10_200)]
        }
        // Vier Stücke haben eine Pause von zwei Sekunden; eine halbe bleibt stehen (`Auslassungen`).
        return [
            Aufnahme(take: k(61), teil: k(11), von: 1_000, bis: 8_900, rede: [
                Rede(text: "Vor drei Wochen habe ich angefangen,", von: 300, bis: 3_500),
                Rede(text: "eine eigene Form zu gießen.", von: 5_500, bis: 7_600),
            ]),
            Aufnahme(take: k(62), teil: k(12), von: 12_000, bis: 20_900, rede: [
                Rede(text: "Heute zeige ich, was ich falsch gemacht habe", von: 300, bis: 4_500),
                Rede(text: "und wie es sicher klappt.", von: 6_500, bis: 8_600),
            ]),
            Aufnahme(take: k(63), teil: k(21), von: 24_000, bis: 30_400,
                     rede: [Rede(text: "Seit Montag steht die Form auf der Werkbank.", von: 300, bis: 6_100)]),
            Aufnahme(take: k(64), teil: k(22), von: 34_000, bis: 45_000,
                     rede: [Rede(text: "Der erste Guss hatte einen Riss, quer", von: 300, bis: 10_700)], ganz: false),
            Aufnahme(take: k(65), teil: k(22), von: 48_000, bis: 56_500, rede: rede),
            Aufnahme(take: k(66), teil: k(23), von: 62_000, bis: 74_900, rede: [
                Rede(text: "Heute gieße ich neu,", von: 300, bis: 5_000),
                Rede(text: "und diesmal wärme ich die Form vor.", von: 7_000, bis: 12_600),
            ]),
            Aufnahme(take: k(67), teil: k(31), von: 78_000, bis: 93_900, rede: [
                Rede(text: "Als Nächstes kommt die Form in den Ofen,", von: 300, bis: 6_000),
                Rede(text: "dann warte ich eine Stunde und gieße alles noch einmal.", von: 8_000, bis: 15_600),
            ]),
        ]
    }

    /// - Parameter kameras: 1 = nur das Regie-iPhone (wie im Soll-Bild), 2 = dazu Kamera B.
    public static func bauen(_ versprecher: Versprecher = .keiner, kameras: Int = 1, stille: Bool = true) -> SchnittSollBeispiel {
        let regie = k(70)
        var geraete = [Geraet(id: regie, name: "Regie", rolle: .regie, buchstabe: .d)]
        if kameras > 1 { geraete.append(Geraet(id: k(71), name: "Kamera B", rolle: .kamera, buchstabe: .b)) }
        let video = Video(id: k(2), kanalId: k(5), titel: "Der zweite Guss", zielLaengeMs: 60_000, stilleAuslassen: stille,
                          angelegtAm: Zeitpunkt(millisekunden: 1_780_000_000_000))
        let drehId = k(80)
        let ende = 96_000
        let liste = aufnahmen(versprecher)
        let satzNummer = [k(21): 0, k(22): 1, k(23): 2]

        var woerter: [Wort] = []
        var gesprochen: [Sprechstelle] = []
        var erkannt: [ErkannterTake] = []
        for a in liste {
            for r in a.rede {
                let teile = r.text.split(separator: " ").map(String.init)
                let gewicht = teile.map { $0.count + 2 }
                let summe = max(1, gewicht.reduce(0, +))
                var bisher = 0
                for (wort, g) in zip(teile, gewicht) {
                    let von = a.von + r.von + (r.bis - r.von) * bisher / summe
                    bisher += g
                    let bis = a.von + r.von + (r.bis - r.von) * bisher / summe
                    woerter.append(Wort(wort: wort, vonMs: von, bisMs: max(von + 60, bis - 60)))
                }
                gesprochen.append(Sprechstelle(drehId: drehId, vonMs: a.von + r.von, bisMs: a.von + r.bis, quelle: .wort))
            }
            let abdeckung = a.ganz ? 98 : 62
            erkannt.append(ErkannterTake(
                takeId: a.take, bereichId: a.teil, vonMs: a.von, bisMs: a.bis,
                saetze: [TakeSatz(satz: satzNummer[a.teil] ?? 0, vonMs: a.von + 300, bisMs: a.bis - 300, abdeckung: abdeckung)],
                abdeckung: abdeckung, ganz: a.ganz))
        }
        let ereignisse = [
            Ereignis.aufnahmeStart(drehId: drehId, regieId: regie, zeitMs: 0, bereichId: k(11)),
            Ereignis(drehId: drehId, geraetId: regie, zeitMs: ende, art: .aufnahmeEnde),
            Ereignis.takesErkannt(drehId: drehId, regieId: regie, zeitMs: ende,
                                  inhalt: TakesErkannt(clip: 1, takes: erkannt, pruefen: [])),
            Ereignis.besterTake(drehId: drehId, regieId: regie, zeitMs: ende, takeId: k(65), bereichId: b),
        ]
        let dreh = Dreh(id: drehId, videoId: video.id, nummer: 1, art: .dynamisch, teilIds: [], start: Zeitpunkt(millisekunden: 0))

        var clips: [Clip] = []
        var transkripte: [Transkript] = []
        var pegel: [String: Pegel] = [:]
        for (i, g) in geraete.enumerated() {
            // Ein Name wie von der App: Nur an ihm findet ein Take seine Datei und damit sein Bild (`Clipname.nummer`).
            let datei = Clipname.fuerDreh(videoKuerzel: "D13", drehNummer: 1, drehId: drehId, geraet: g.buchstabe, nummer: 1)
            let clip = Clip(id: k(90 + i), drehId: drehId, geraetId: g.id, dateiname: datei, start: Zeitpunkt(millisekunden: 0),
                            dauerMs: ende, startDrehMs: 0)
            clips.append(clip)
            transkripte.append(Transkript(clipId: clip.id, sprache: "de", woerter: woerter))
            pegel[clip.dateiname] = ton(woerter, dauerMs: ende)
        }
        let stand = SchnittStand(
            plan: plan, video: video, drehs: [DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse)], clips: clips, geraete: geraete,
            dokument: SchnittDokument.neu(video: video.id), transkripte: transkripte, sprechstellen: gesprochen,
            vorhandeneDateien: Set(clips.map { $0.dateiname }))
        return SchnittSollBeispiel(stand: stand, pegel: pegel)
    }

    /// Ein erfundener Ton: Jedes Wort ist ein Bogen, dazwischen ist es leise.
    private static func ton(_ woerter: [Wort], dauerMs: Int) -> Pegel {
        let schritt = 10
        var werte = [UInt8](repeating: Pegel.code(db: -62), count: dauerMs / schritt)
        for (n, w) in woerter.enumerated() {
            let von = w.vonMs / schritt
            let bis = min(w.bisMs / schritt, werte.count)
            guard bis > von else { continue }
            let laut = -16.0 - Double((n * 7) % 11)
            for i in von..<bis {
                let stelle = (Double(i - von) + 0.5) / Double(bis - von)
                let silbe = abs(sin(stelle * .pi * Double(1 + w.wort.count / 4)))
                werte[i] = Pegel.code(db: laut - 24 * (1 - silbe))
            }
        }
        return Pegel(schrittMs: schritt, werte: werte)
    }
}
