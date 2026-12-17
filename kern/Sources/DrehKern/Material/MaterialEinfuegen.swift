import Foundation

/// Material eines Videos für die Übergabe: die Einträge, die der Plan nennt.
public struct MaterialDesVideos: Hashable, Sendable {
    /// In der Reihenfolge des Plans, jeder Eintrag einmal (auch wenn er im Papierkorb liegt: der Plan braucht ihn).
    public var eintraege: [Material]
    /// Kennungen, die der Plan nennt, zu denen es keinen Eintrag gibt.
    public var fehlend: [Kennung]
}

/// Material in ein Video einfügen: als Zugabe (`Dazu`) an einem Teil.
public enum MaterialEinfuegen {
    /// Sounds als `sound`; B-Roll, Clips und Bilder als `b_roll`.
    public static func art(_ bereich: MaterialBereich) -> DazuArt {
        bereich == .sounds ? .sound : .bRoll
    }

    /// Die neue Zugabe für einen Eintrag (Text = Name des Eintrags) mit fester Kennung (`Dazu.id`).
    public static func dazu(_ m: Material, id: Kennung = Kennung()) -> Dazu {
        Dazu(art: art(m.bereich), text: m.name, materialId: m.id, id: id)
    }

    /// Eintrag + Teil → der Teil mit der neuen Zugabe am Ende.
    public static func einfuegen(_ m: Material, in teil: Teil, id: Kennung = Kennung()) -> Teil {
        var neu = teil
        neu.dazu.append(dazu(m, id: id))
        return neu
    }

    /// Fügt den Eintrag an den Teil `teilId` des Plans; nil, wenn der Plan diesen Teil nicht hat.
    public static func einfuegen(_ m: Material, teilId: Kennung, in plan: Plan, id: Kennung = Kennung()) -> Plan? {
        var neu = plan
        for a in neu.abschnitte.indices {
            if let t = neu.abschnitte[a].teile.firstIndex(where: { $0.id == teilId }) {
                neu.abschnitte[a].teile[t] = einfuegen(m, in: neu.abschnitte[a].teile[t], id: id)
                return neu
            }
        }
        return nil
    }

    /// Alle Material-Kennungen, die der Plan nennt, in Reihenfolge, jede einmal.
    public static func materialIds(_ plan: Plan) -> [Kennung] {
        var gesehen = Set<Kennung>()
        return plan.alleTeile.flatMap(\.dazu).compactMap(\.materialId).filter { gesehen.insert($0).inserted }
    }

    /// Material eines Videos: alle Einträge, die sein Plan nennt (für die Übergabe).
    public static func materialDesVideos(plan: Plan, material: [Material]) -> MaterialDesVideos {
        let nachId = Dictionary(material.map { ($0.id, $0) }, uniquingKeysWith: { erster, _ in erster })
        var eintraege: [Material] = []
        var fehlend: [Kennung] = []
        for id in materialIds(plan) {
            if let m = nachId[id] { eintraege.append(m) } else { fehlend.append(id) }
        }
        return MaterialDesVideos(eintraege: eintraege, fehlend: fehlend)
    }
}
