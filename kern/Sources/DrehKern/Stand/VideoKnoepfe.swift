import Foundation

// Auftrag WG: die Knöpfe der Video-Seite. Groß steht immer der nächste sinnvolle Schritt (welcher, sagt `VideoVerlauf.handlung`):
// planen, drehen, schneiden, ansehen. Drehen, Schneiden (sobald es Takes gibt) und der Plan bleiben darunter als kleine Knöpfe
// immer erreichbar. Die Oberfläche zeigt die Knöpfe nur an.

/// Ein Knopf der Video-Seite.
public enum VideoKnopf: String, Hashable, Sendable, CaseIterable {
    /// Es gibt noch keinen Plan mit Teilen: „Plan erstellen“ öffnen.
    case planErstellen
    /// Die Plan-Seite öffnen.
    case plan
    /// Die Film-Seite im Dreh öffnen.
    case drehen
    /// Die Film-Seite direkt im Schnitt öffnen.
    case schneiden
    /// Den Film ansehen: der Link des ersten Posts, ohne Link der Schnitt der Film-Seite.
    case ansehen

    /// Beschriftung.
    public var titel: String {
        switch self {
        case .planErstellen: return "Planen"
        case .plan: return "Plan"
        case .drehen: return DrehEinstieg.knopf
        case .schneiden: return SchneidenEinstieg.titel
        case .ansehen: return "Ansehen"
        }
    }

    /// Das Zeichen (SF Symbol) des großen Knopfs.
    public var symbol: String {
        switch self {
        case .planErstellen, .plan: return "list.bullet.rectangle"
        case .drehen: return "video"
        case .schneiden: return "scissors"
        case .ansehen: return "play.fill"
        }
    }

    /// Das Stück der Bedienkennung (`Bedienkennung.videoSeite(...)`); dieselben Wörter wie vor Auftrag WG.
    public var kennungTeil: String {
        switch self {
        case .planErstellen: return "plan_erstellen"
        case .plan: return "plan"
        case .drehen: return "drehen"
        case .schneiden: return "schneiden"
        case .ansehen: return "ansehen"
        }
    }
}

/// Der große Knopf und die kleinen darunter. Jeder Knopf kommt höchstens einmal vor.
public struct VideoKnoepfe: Hashable, Sendable {
    /// Der nächste sinnvolle Schritt; nil, wenn es nichts zu tun gibt.
    public var haupt: VideoKnopf?
    /// Die übrigen Wege, in fester Reihenfolge: Drehen, Schneiden, Plan.
    public var neben: [VideoKnopf]
    /// Wohin „Ansehen“ führt: der Link des ersten Posts; nil = in den Schnitt der Film-Seite.
    public var adresse: String?

    public init(haupt: VideoKnopf?, neben: [VideoKnopf], adresse: String?) {
        self.haupt = haupt
        self.neben = neben
        self.adresse = adresse
    }

    /// Die Knöpfe zu einem Video.
    /// - Parameters:
    ///   - handlung: der nächste Schritt (`VideoVerlauf.handlung`).
    ///   - planHatTeile: Der Plan des Videos hat mindestens einen Teil (sonst führt „Plan“ zu „Plan erstellen“).
    ///   - planKarte: Die Seite zeigt den Plan schon als Karte, die die Plan-Seite öffnet; dann gibt es keinen kleinen Plan-Knopf.
    ///   - takes: Zahl der Takes des Videos (ohne Takes gibt es nichts zu schneiden).
    ///   - adresse: der Link des ersten Posts; nil ohne Post oder ohne Link.
    public static func von(
        handlung: VideoHandlung?, planHatTeile: Bool, planKarte: Bool, takes: Int, adresse: String?
    ) -> VideoKnoepfe {
        let planKnopf: VideoKnopf = planHatTeile ? .plan : .planErstellen
        let haupt: VideoKnopf?
        switch handlung {
        case .planen?: haupt = planKnopf
        case .drehen?: haupt = .drehen
        // Übergeben, aber nichts gedreht: Zu schneiden gibt es erst etwas nach dem Drehen.
        case .schneiden?: haupt = takes > 0 ? .schneiden : .drehen
        case .ansehen?: haupt = (adresse != nil || takes > 0) ? .ansehen : nil
        case nil: haupt = nil
        }
        var neben: [VideoKnopf] = [.drehen]
        if takes > 0 { neben.append(.schneiden) }
        if !planKarte { neben.append(planKnopf) }
        return VideoKnoepfe(haupt: haupt, neben: neben.filter { $0 != haupt }, adresse: adresse)
    }

    /// Der Link des ersten Posts (nach der Zeit), der einen hat; nil, wenn keiner einen hat.
    public static func adresse(video: Video) -> String? {
        video.posts
            .sorted { $0.zeit < $1.zeit }
            .lazy
            .compactMap { PostTexte.nichtLeer($0.link) }
            .first
    }
}
