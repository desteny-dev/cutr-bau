import Foundation

// Die eine Liste der Plattformen (Auftrag D3, Punkt 3).
// Neben den vier Plattformen, auf die Cutr posten kann (`Plattform`), sieht die Oberfläche auch Facebook, Threads, X,
// LinkedIn und Snapchat vor. Reihenfolge, Name und Kürzel stehen nur hier. Ob es eine Plattform in den Daten gibt,
// entscheidet allein der Kanal (Verbindungen und Posts): `PlattformArt.angeboten`.

/// Eine Plattform, die die Oberfläche kennt.
public enum PlattformArt: String, Hashable, Sendable, CaseIterable {
    case youtube
    case instagram
    case tiktok
    case pinterest
    case facebook
    case threads
    case x
    case linkedin
    case snapchat

    /// Name, wie er in Sätzen steht.
    public var name: String {
        switch self {
        case .youtube: return "YouTube"
        case .instagram: return "Instagram"
        case .tiktok: return "TikTok"
        case .pinterest: return "Pinterest"
        case .facebook: return "Facebook"
        case .threads: return "Threads"
        case .x: return "X"
        case .linkedin: return "LinkedIn"
        case .snapchat: return "Snapchat"
        }
    }

    /// Zwei Buchstaben für enge Stellen.
    public var kuerzel: String {
        switch self {
        case .youtube: return "YT"
        case .instagram: return "IG"
        case .tiktok: return "TT"
        case .pinterest: return "PI"
        case .facebook: return "FB"
        case .threads: return "TH"
        case .x: return "X"
        case .linkedin: return "LI"
        case .snapchat: return "SC"
        }
    }

    /// Die Plattform, auf die Cutr posten und von der es Zahlen gibt; nil bei den übrigen (noch nicht angebunden).
    public var plattform: Plattform? {
        switch self {
        case .youtube: return .youtube
        case .instagram: return .instagram
        case .tiktok: return .tiktok
        case .pinterest: return .pinterest
        case .facebook, .threads, .x, .linkedin, .snapchat: return nil
        }
    }

    public init(_ plattform: Plattform) {
        switch plattform {
        case .youtube: self = .youtube
        case .instagram: self = .instagram
        case .tiktok: self = .tiktok
        case .pinterest: self = .pinterest
        }
    }

    /// Die Plattformen, die ein Kanal hat, in der festen Reihenfolge der Liste: jede Verbindung, die nicht getrennt ist,
    /// und jede Plattform, auf der ein Video des Kanals einen Post hat. Doppelte zählen einmal.
    public static func angeboten(kanal: Kanal, videos: [Video]) -> [PlattformArt] {
        var dabei: Set<Plattform> = []
        for verbindung in kanal.verbindungen where verbindung.status != .getrennt {
            dabei.insert(verbindung.plattform)
        }
        for video in videos where video.kanalId == kanal.id && video.geloeschtAm == nil {
            for post in video.posts { dabei.insert(post.plattform) }
        }
        return allCases.filter { art in
            guard let plattform = art.plattform else { return false }
            return dabei.contains(plattform)
        }
    }
}

extension Plattform {
    /// Dieselbe Plattform als Eintrag der Liste.
    public var art: PlattformArt { PlattformArt(self) }
}
