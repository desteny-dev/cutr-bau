import Foundation

/// Was der Nutzer vom Stand sieht: drei Füllungen.
public enum SichtbarerStand: String, Hashable, Sendable, CaseIterable {
    /// Leer, gestrichelt (umfasst Idee und Geplant).
    case geplant
    /// Schräg gestreift (umfasst Gedreht und Im Schnitt).
    case imSchnitt = "im_schnitt"
    /// Voll, mit Vorschaubild.
    case online
}

/// Der genaue Stand eines Videos (intern fünf Schritte). Wird immer abgeleitet, nie gespeichert.
public enum Stand: String, Hashable, Sendable, CaseIterable, Comparable {
    /// Nur Titel oder nur Abschnitte (noch kein Teil).
    case idee
    /// Der Plan hat Teile.
    case geplant
    /// Irgendein Teil (auch B-Roll) hat einen brauchbaren Take, aber nicht jeder Teil außer B-Roll.
    /// Das Bild zeigt schon „Im Schnitt“; „Als Nächstes“ schlägt weiter „Drehen“ vor.
    case teilsGedreht = "teils_gedreht"
    /// Jeder Teil außer B-Roll hat einen brauchbaren Take.
    case gedreht
    /// „Zum Schnitt übergeben am“ ist gesetzt.
    case imSchnitt = "im_schnitt"
    /// Mindestens ein Post.
    case online

    /// Reihenfolge der Schritte (0 = Idee … 5 = Online).
    public var stufe: Int {
        switch self {
        case .idee: return 0
        case .geplant: return 1
        case .teilsGedreht: return 2
        case .gedreht: return 3
        case .imSchnitt: return 4
        case .online: return 5
        }
    }

    public static func < (links: Stand, rechts: Stand) -> Bool {
        links.stufe < rechts.stufe
    }

    /// Der sichtbare Stand: Geplant (Idee, Geplant) · Im Schnitt (Teils gedreht, Gedreht, Im Schnitt) · Online.
    /// Die eine Regel: Sobald irgendein Teil einen brauchbaren Take hat oder die Übergabe gemacht ist, ist das Video im Schnitt.
    public var sichtbar: SichtbarerStand {
        switch self {
        case .idee, .geplant: return .geplant
        case .teilsGedreht, .gedreht, .imSchnitt: return .imSchnitt
        case .online: return .online
        }
    }

    /// Leitet den Stand eines Videos ab. Diese Funktion ist die einzige Stelle der Regeln „wann ist ein Video im Schnitt“.
    /// - Parameters:
    ///   - video: das Video.
    ///   - plan: sein Plan (ein Plan eines anderen Videos zählt nicht).
    ///   - teileMitBrauchbaremTake: Kennungen der Teile, die einen brauchbaren Take haben.
    public static func von(video: Video, plan: Plan?, teileMitBrauchbaremTake: Set<Kennung> = []) -> Stand {
        if !video.posts.isEmpty { return .online }
        if video.zumSchnittUebergebenAm != nil { return .imSchnitt }
        guard let plan, plan.videoId == video.id else { return .idee }
        let teile = plan.alleTeile
        if teile.isEmpty { return .idee }
        let zuDrehen = teile.filter { $0.art != .bRoll }
        if !zuDrehen.isEmpty && zuDrehen.allSatisfy({ teileMitBrauchbaremTake.contains($0.id) }) {
            return .gedreht
        }
        // Ein Plan nur mit B-Roll ist nie ganz „gedreht“ (es gibt nichts, das fehlen könnte), aber mit einem
        // aufgenommenen B-Roll-Teil schon im Schnitt.
        if teile.contains(where: { teileMitBrauchbaremTake.contains($0.id) }) {
            return .teilsGedreht
        }
        return .geplant
    }
}
