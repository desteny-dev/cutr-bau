import Foundation

// Auftrag SC2: erfundene Beispiel-Daten für die Schnitt-Seite (Katalog, Bilder, Beispiel-Modus), im Kern gebaut, damit die Seite
// dieselbe Rechnung benutzt wie mit echten Daten. Das Video „Der Tisch“: sechs Stücke in zwei Abschnitten, gedreht in drei
// Drehs (Kamera D ist die Regie, Kamera B steht daneben). Stück 2 hat drei Takes und einen Kamera-Wechsel, Stück 5 zwei Takes und
// einen Wechsel, in Stück 4 und 6 liegt eine Pause (Stille), in Stück 5 ist eine Stelle von Hand herausgenommen. Das Ziel: 40 s.

public struct SchnittBeispiel: Sendable {
    public let stand: SchnittStand
    /// Die Teile in der Reihenfolge des Plans (Stück 1 bis 6).
    public let teile: [Kennung]
    /// Die Dateien, die es in diesem Beispiel auf dem iPhone gibt (leer, wenn nichts abzuspielen ist).
    public let dateien: Set<String>

    public static let titel = "Der Tisch"
    public static let zielMs = 40_000

    /// Eine feste Uhrzeit für Änderungen am Beispiel: streng steigend, nach dem Dreh.
    public static func jetzt(_ n: Int) -> Zeitpunkt { Zeitpunkt(millisekunden: 1_000_000 + n * 1_000) }

    /// - Parameter mitLuecke: Die Aufnahme von Stück 3 liegt nicht auf diesem iPhone (die Dateien des mittleren Drehs fehlen).
    /// - Parameter leer: Das Video ist angelegt und geplant, aber noch nichts gedreht.
    /// - Parameter einIPhone: Gedreht nur mit dem Regie-iPhone (Kamera D): keine Kamera B, kein Kamera-Wechsel.
    /// - Parameter kurz: Auftrag WG: ein kurzer Film – nur der Einstieg (Stück 1 bis 3) in einem Dreh, zusammen wenige Sekunden,
    ///   das erste Stück sehr kurz (Rundgang Build 16: kurze Stücke trafen nicht).
    public static func bauen(mitLuecke: Bool = false, leer: Bool = false, einIPhone: Bool = false, kurz: Bool = false) -> SchnittBeispiel {
        let t1 = Teil(titel: "Begrüßung", art: .sprechen, text: ["Hallo, heute bauen wir einen Tisch."])
        let t2 = Teil(titel: "Das Werkzeug", art: .sprechen, text: ["Das braucht ihr dafür."])
        let t3 = Teil(titel: "Das Holz", art: .sprechen, text: ["Einen Tisch aus altem Holz."])
        let t4 = Teil(titel: "Der Leim", art: .sprechen, text: ["Zuerst kommt der Leim."])
        let t5 = Teil(titel: "Pressen", art: .sprechen, text: ["Dünn auftragen, dann pressen."])
        let t6 = Teil(titel: "Trocknen", art: .sprechen, text: ["Über Nacht trocknen lassen."])
        let videoId = Kennung()
        let einstieg = Abschnitt(titel: "Einstieg", farbe: 1, zielDauerMs: 20_000, teile: [t1, t2, t3])
        let plan = Plan(videoId: videoId, abschnitte: kurz ? [einstieg] : [
            einstieg,
            Abschnitt(titel: "Bau", farbe: 2, zielDauerMs: 20_000, teile: [t4, t5, t6]),
        ])
        let video = Video(id: videoId, kanalId: Kennung(), titel: titel, zielLaengeMs: zielMs, stilleAuslassen: true,
                          angelegtAm: Zeitpunkt(millisekunden: 0))
        let teile = (kurz ? [t1, t2, t3] : [t1, t2, t3, t4, t5, t6]).map { $0.id }
        let regie = Kennung()
        let gD = Geraet(id: regie, name: "Regie", rolle: .regie, buchstabe: .d)
        let gB = Geraet(name: "Kamera B", rolle: .kamera, buchstabe: .b)
        let geraete = einIPhone ? [gD] : [gD, gB]
        if leer {
            let stand = SchnittStand(plan: plan, video: video, drehs: [], clips: [], geraete: geraete, dokument: nil)
            return SchnittBeispiel(stand: stand, teile: teile, dateien: [])
        }

        /// Ein Take: wo er im Dreh liegt, und die Pause darin (Stille; ab Beginn des Takes), falls es eine gibt.
        struct Lage { var von: Int; var bis: Int; var pause: (Int, Int)? = nil }
        struct Stueck { var teil: Teil; var takes: [Lage]; var bester: Int }
        struct DrehLage { var stuecke: [Stueck]; var ende: Int }
        let kurzLagen = [
            DrehLage(stuecke: [
                Stueck(teil: t1, takes: [Lage(von: 1_000, bis: 2_200)], bester: 0),
                Stueck(teil: t2, takes: [Lage(von: 3_000, bis: 6_000)], bester: 0),
                Stueck(teil: t3, takes: [Lage(von: 7_000, bis: 9_000)], bester: 0),
            ], ende: 10_000),
        ]
        let langLagen = [
            DrehLage(stuecke: [
                Stueck(teil: t1, takes: [Lage(von: 1_000, bis: 6_000)], bester: 0),
                Stueck(teil: t2, takes: [Lage(von: 8_000, bis: 14_200), Lage(von: 16_000, bis: 21_800), Lage(von: 23_000, bis: 28_400)],
                       bester: 2),
            ], ende: 30_000),
            DrehLage(stuecke: [Stueck(teil: t3, takes: [Lage(von: 1_000, bis: 5_400)], bester: 0)], ende: 7_000),
            DrehLage(stuecke: [
                Stueck(teil: t4, takes: [Lage(von: 1_000, bis: 8_400, pause: (4_000, 7_200))], bester: 0),
                Stueck(teil: t5, takes: [Lage(von: 10_000, bis: 18_600), Lage(von: 20_000, bis: 28_200)], bester: 1),
                Stueck(teil: t6, takes: [Lage(von: 30_000, bis: 36_800, pause: (2_200, 5_400))], bester: 0),
            ], ende: 38_000),
        ]
        let drehLagen = kurz ? kurzLagen : langLagen

        var drehs: [DrehMitEreignissen] = []
        var clips: [Clip] = []
        var dateien: Set<String> = []
        var sprechstellen: [Sprechstelle] = []
        var stueckKamera: [(Kennung, Int, Int)] = []   // (Dreh, von, bis) der Strecke auf Kamera B
        var handDreh: Kennung?
        for (stelle, lage) in drehLagen.enumerated() {
            let drehId = Kennung()
            let nummer = stelle + 1
            var ereignisse = [Ereignis.aufnahmeStart(drehId: drehId, regieId: regie, zeitMs: 0, bereichId: lage.stuecke[0].teil.id)]
            ereignisse.append(Ereignis(drehId: drehId, geraetId: regie, zeitMs: lage.ende, art: .aufnahmeEnde))
            var erkannt: [ErkannterTake] = []
            var besterEreignisse: [Ereignis] = []
            var nummern = 0
            for s in lage.stuecke {
                var ids: [Kennung] = []
                for t in s.takes {
                    let id = Kennung()
                    ids.append(id)
                    nummern += 1
                    erkannt.append(ErkannterTake(
                        takeId: id, bereichId: s.teil.id, vonMs: t.von, bisMs: t.bis,
                        saetze: [TakeSatz(satz: 0, vonMs: t.von + 500, bisMs: t.bis - 500, abdeckung: 95)], abdeckung: 95, ganz: true))
                    if let p = t.pause {
                        sprechstellen.append(Sprechstelle(drehId: drehId, vonMs: t.von + 500, bisMs: t.von + p.0, quelle: .wort))
                        sprechstellen.append(Sprechstelle(drehId: drehId, vonMs: t.von + p.1, bisMs: t.bis - 500, quelle: .wort))
                    } else {
                        sprechstellen.append(Sprechstelle(drehId: drehId, vonMs: t.von + 500, bisMs: t.bis - 500, quelle: .wort))
                    }
                }
                if s.takes.count > 1 || s.teil.id == t1.id {
                    besterEreignisse.append(Ereignis.besterTake(drehId: drehId, regieId: regie, zeitMs: lage.ende, takeId: ids[s.bester],
                                                                bereichId: s.teil.id))
                }
                // Der Kamera-Wechsel: in Stück 2 und 5 schaltet der gewählte Take nach 2,6 s auf Kamera B.
                if !einIPhone, s.teil.id == t2.id || s.teil.id == t5.id {
                    let gewaehlt = s.takes[s.bester]
                    stueckKamera.append((drehId, gewaehlt.von + 2_600, gewaehlt.bis))
                }
                if s.teil.id == t5.id { handDreh = drehId }
            }
            ereignisse.append(Ereignis.takesErkannt(drehId: drehId, regieId: regie, zeitMs: lage.ende,
                                                    inhalt: TakesErkannt(clip: 1, takes: erkannt, pruefen: [])))
            ereignisse.append(contentsOf: besterEreignisse)
            // Die Kamera-Wechsel dieses Drehs kommen nach den Takes (die Strecke gehört zu einem Take).
            for (dreh, von, bis) in stueckKamera where dreh == drehId {
                if let take = erkannt.first(where: { $0.vonMs + 2_600 == von && $0.bisMs == bis }) {
                    ereignisse.append(Ereignis.takeKamera(drehId: drehId, regieId: regie, zeitMs: lage.ende, inhalt: TakeKamera(
                        takeId: take.takeId, geraetId: gB.id, vonMs: von, bisMs: bis)))
                }
            }
            let dreh = Dreh(id: drehId, videoId: videoId, nummer: nummer, art: .dynamisch, teilIds: [], start: Zeitpunkt(millisekunden: 0))
            drehs.append(DrehMitEreignissen(dreh: dreh, ereignisse: ereignisse))
            for g in geraete {
                let buchstabe = g.buchstabe.rawValue
                let name = "SC2_L0\(nummer)_\(buchstabe)_001.mov"
                clips.append(Clip(drehId: drehId, geraetId: g.id, dateiname: name, start: Zeitpunkt(millisekunden: 0),
                                  dauerMs: lage.ende, startDrehMs: 0))
                if !(mitLuecke && nummer == 2) { dateien.insert(name) }
            }
        }
        // Stück 5, Take 2: eine Stelle von Hand herausgenommen.
        var dokument = SchnittDokument.neu(video: videoId)
        if let handDreh {
            dokument = dokument.mitKorrektur(Korrektur(
                teilId: nil, art: .auslassen, angelegtAm: Zeitpunkt(millisekunden: 90_000), drehId: handDreh, vonMs: 24_000, clip: 1,
                bisMs: 25_200, quelle: .hand, zustand: .gilt))
        }
        let stand = SchnittStand(
            plan: plan, video: video, drehs: drehs, clips: clips, geraete: geraete, dokument: dokument,
            sprechstellen: sprechstellen, vorhandeneDateien: dateien)
        return SchnittBeispiel(stand: stand, teile: teile, dateien: dateien)
    }
}
