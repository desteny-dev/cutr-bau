import Foundation

// Auftrag SN: Ein Teil des Plans kann im Schnitt aus mehreren Stücken bestehen. Die Stück-Korrekturen (`trennen`, `entfernen`,
// `rand`, `ton`, `uebergang`) werden in der Reihenfolge ihres Entstehens auf eine Liste von Stücken abgespielt. Nimmt jemand eine
// davon zurück, fehlt nur sie; die übrigen gelten weiter, soweit ihr Stück noch da ist.
// Kein Stück verschwindet von selbst: `trennen`, `entfernen` und `rand` gelten nur für den Take, an dem sie gemacht sind (ein
// anderer Take ist ganz da), und `entfernen` und `rand` nur, solange dasselbe Stück dahinter folgt. Fällt eine Trennung weg,
// nimmt ein altes „Entfernen“ darum nie das ganze, wieder zusammengefügte Stück mit.

/// Was ein Stück im Schnitt an Eigenem hat. Alles auf Vorgabe = ein ungetrenntes Stück ohne Änderung.
public struct StueckEigenes: Codable, Hashable, Sendable {
    /// Die `trennen`-Korrektur, mit der das Stück beginnt; nil = das ganze oder das vorderste Stück des Teils.
    public var stueckId: Kennung?
    /// Das nächste Stück desselben Teils, auch wenn es entfernt ist; nil = keins.
    public var bisStueckId: Kennung?
    /// Nur bei getrenntem Teil: so weit gehen Anfang und Ende dieses Stücks (Dreh-Zeit; die Nachbarn bleiben, wie sie sind).
    public var grenzen: DrehSpanne?
    /// 0…100.
    public var lautstaerke: Int
    public var stumm: Bool
    /// Der Übergang am Anfang des Stücks und seine Dauer (nil = Vorgabe).
    public var uebergang: String?
    public var uebergangMs: Int?

    public init(stueckId: Kennung? = nil, bisStueckId: Kennung? = nil, grenzen: DrehSpanne? = nil, lautstaerke: Int = 100,
                stumm: Bool = false, uebergang: String? = nil, uebergangMs: Int? = nil) {
        self.stueckId = stueckId
        self.bisStueckId = bisStueckId
        self.grenzen = grenzen
        self.lautstaerke = lautstaerke
        self.stumm = stumm
        self.uebergang = uebergang
        self.uebergangMs = uebergangMs
    }

    public static let vorgabe = StueckEigenes()

    /// Der Teil besteht aus mehreren Stücken.
    public var getrennt: Bool { stueckId != nil || bisStueckId != nil }
    /// Was man hört, 0…100.
    public var hoerbar: Int { stumm ? 0 : lautstaerke }

    enum CodingKeys: String, CodingKey {
        case stueckId = "stueck_id"
        case bisStueckId = "bis_stueck_id"
        case grenzen
        case lautstaerke
        case stumm
        case uebergang
        case uebergangMs = "uebergang_ms"
    }
}

/// Die Stücke eines Teils: das Abspielen der Stück-Korrekturen.
struct TeilStuecke {
    /// Ein Stück wird nie kürzer als das (Dreh-Zeit).
    static let kuerzestesMs = 200

    struct Stueck: Equatable {
        var id: Kennung?
        var vonMs: Int
        var bisMs: Int
        var weg = false
        var lautstaerke = 100
        var stumm = false
        var uebergang: Korrektur?
    }

    private(set) var alle: [Stueck]
    /// So weit darf ein Rand gehen: der Take mit Zugabe.
    let huelle: DrehSpanne

    /// `korrekturen`: die des Teils, zuerst angelegt zuerst; `take` = der, den der Teil gerade zeigt.
    init(vonMs: Int, bisMs: Int, huelle: DrehSpanne, drehId: Kennung, nummer: Int, korrekturen: [Korrektur]) {
        alle = [Stueck(id: nil, vonMs: vonMs, bisMs: bisMs)]
        self.huelle = huelle
        for k in korrekturen {
            if k.art == .trennen || k.art == .entfernen || k.art == .rand {
                guard k.drehId == drehId, k.takeNummer == nummer else { continue }
            }
            guard let i = alle.firstIndex(where: { $0.id == k.stueckId }) else { continue }
            anwenden(k, i)
        }
    }

    private mutating func anwenden(_ k: Korrektur, _ i: Int) {
        switch k.art {
        case .trennen:
            guard let t = k.vonMs, !alle[i].weg, t - alle[i].vonMs >= Self.kuerzestesMs, alle[i].bisMs - t >= Self.kuerzestesMs
            else { return }
            // Das hintere Stück klingt wie das ganze; sein Anfang ist ein harter Schnitt.
            var hinten = alle[i]
            hinten.id = k.id
            hinten.vonMs = t
            hinten.uebergang = nil
            alle[i].bisMs = t
            alle.insert(hinten, at: i + 1)
        case .entfernen:
            guard k.dazuId == naechste(i) else { return }
            alle[i].weg = true
        case .rand:
            guard let von = k.vonMs, let bis = k.bisMs, k.dazuId == naechste(i) else { return }
            let g = grenzen(i)
            let v = max(von, g.vonMs)
            let b = min(bis, g.bisMs)
            guard b - v >= Self.kuerzestesMs else { return }
            alle[i].vonMs = v
            alle[i].bisMs = b
        case .ton:
            alle[i].lautstaerke = min(max(k.lautstaerke ?? 100, 0), 100)
            alle[i].stumm = k.stumm ?? false
        case .uebergang:
            alle[i].uebergang = k
        default:
            return
        }
    }

    /// Die Kennung des nächsten Stücks, auch eines entfernten.
    func naechste(_ i: Int) -> Kennung? { i + 1 < alle.count ? alle[i + 1].id : nil }

    /// Zwischen den Nachbarn, die noch im Film sind, und in der Hülle.
    func grenzen(_ i: Int) -> DrehSpanne {
        let links = alle[..<i].last { !$0.weg }?.bisMs ?? huelle.vonMs
        let rechts = alle[(i + 1)...].first { !$0.weg }?.vonMs ?? huelle.bisMs
        return DrehSpanne(vonMs: min(max(links, huelle.vonMs), alle[i].vonMs), bisMs: max(min(rechts, huelle.bisMs), alle[i].bisMs))
    }

    /// Die Stücke im Film, in Reihenfolge, mit ihrem Eigenen.
    var imFilm: [(vonMs: Int, bisMs: Int, eigenes: StueckEigenes)] {
        var aus: [(vonMs: Int, bisMs: Int, eigenes: StueckEigenes)] = []
        for (i, s) in alle.enumerated() where !s.weg {
            aus.append((s.vonMs, s.bisMs, StueckEigenes(
                stueckId: s.id, bisStueckId: naechste(i), grenzen: alle.count > 1 ? grenzen(i) : nil,
                lautstaerke: s.lautstaerke, stumm: s.stumm, uebergang: s.uebergang?.name, uebergangMs: s.uebergang?.dauerMs)))
        }
        return aus
    }
}
