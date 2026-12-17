import Foundation

/// Eine Zeile der Kürzen-Vorschau: ein Abschnitt des jetzigen Plans.
public struct KuerzenZeile: Hashable, Sendable {
    /// Nummer des Abschnitts im jetzigen Plan (ab 1).
    public var nummer: Int
    public var titel: String
    public var vorherMs: Int
    /// Dauer im Vorschlag; 0, wenn der Vorschlag den Abschnitt nicht mehr enthält.
    public var nachherMs: Int
    /// Wörter (Art Sprechen), die wegfallen; 0, wenn der Vorschlag nicht kürzer ist.
    public var woerterWeg: Int
}

/// Was ein Vorschlag am Plan ändern würde. Das Übernehmen selbst gehört zu Auftrag 11.
public struct KuerzenVorschau: Hashable, Sendable {
    public var zeilen: [KuerzenZeile]
    public var vorherMs: Int
    public var nachherMs: Int
    public var woerterWeg: Int
}

extension PlanRechnung {
    /// Vergleicht den jetzigen Plan mit einem Vorschlag. Abschnitte werden über die Kennung zugeordnet;
    /// trägt ein Abschnitt des Vorschlags eine unbekannte Kennung, gilt er an derselben Stelle als der gleiche.
    public static func kuerzenVorschau(jetzt: Plan, vorschlag: Plan, tempo: Int?) -> KuerzenVorschau {
        let jetztKennungen = Set(jetzt.abschnitte.map(\.id))
        var vorschlagNachKennung: [Kennung: Abschnitt] = [:]
        for abschnitt in vorschlag.abschnitte where vorschlagNachKennung[abschnitt.id] == nil {
            vorschlagNachKennung[abschnitt.id] = abschnitt
        }
        var zeilen: [KuerzenZeile] = []
        for (index, abschnitt) in jetzt.abschnitte.enumerated() {
            var gegenstueck = vorschlagNachKennung[abschnitt.id]
            if gegenstueck == nil, index < vorschlag.abschnitte.count,
               !jetztKennungen.contains(vorschlag.abschnitte[index].id) {
                gegenstueck = vorschlag.abschnitte[index]
            }
            let vorher = dauerMs(abschnitt: abschnitt, tempo: tempo)
            let nachher = gegenstueck.map { dauerMs(abschnitt: $0, tempo: tempo) } ?? 0
            let woerterVorher = woerter(abschnitt: abschnitt)
            let woerterNachher = gegenstueck.map { woerter(abschnitt: $0) } ?? 0
            zeilen.append(KuerzenZeile(
                nummer: index + 1, titel: abschnitt.titel, vorherMs: vorher, nachherMs: nachher,
                woerterWeg: max(0, woerterVorher - woerterNachher)))
        }
        return KuerzenVorschau(
            zeilen: zeilen,
            vorherMs: dauerMs(plan: jetzt, tempo: tempo),
            nachherMs: dauerMs(plan: vorschlag, tempo: tempo),
            woerterWeg: zeilen.reduce(0) { $0 + $1.woerterWeg })
    }
}
