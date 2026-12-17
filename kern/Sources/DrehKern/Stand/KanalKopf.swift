import Foundation

// Der Kopf des Tabs Kanal im Stil der Plattform (Auftrag D6 Punkt 5): Der Tab soll aussehen, als wäre man auf diesem Kanal.
// YouTube: Kopfbild, Profilbild, Name, Abonnenten, Bio, Videos als breite Reihe. Instagram, TikTok, Pinterest: Profilkopf mit
// Zahlen, Bio, Hochformat-Raster. Die Oberfläche rechnet nichts: Art, Zahlen, Beschriftungen und Texte kommen von hier.

/// Wie der Kopf aufgebaut ist.
public enum KanalKopfArt: String, Hashable, Sendable {
    /// Kopfbild oben, darunter Profilbild und Name (YouTube); die Videos stehen breit (16:9).
    case breit
    /// Großer Profilkreis, daneben die Zahlen (Instagram, TikTok, Pinterest); die Videos stehen hoch (9:16).
    case profil
}

/// Eine Zahl im Kopf: der Wert groß, die Beschriftung klein darunter.
public struct KanalKopfZahl: Hashable, Sendable {
    public var wert: String
    public var beschriftung: String

    public init(wert: String, beschriftung: String) {
        self.wert = wert
        self.beschriftung = beschriftung
    }

    /// „1,2k Abonnenten“ – für VoiceOver und die einzeilige Fassung.
    public var satz: String { wert + " " + beschriftung }
}

public struct KanalKopf: Hashable, Sendable {
    public var art: KanalKopfArt
    public var name: String
    /// „@DESTENY“ (der Konto-Name der Verbindung); nil ohne Verbindung oder Namen.
    public var handle: String?
    public var zahlen: [KanalKopfZahl]
    /// Die Beschreibung des Kontos; nil, solange keine bekannt ist (die Verbindung liefert keine; nur Beispiel-Daten haben eine).
    public var bio: String?
    /// Die Adresse des Kontos ohne „https://“ und „www.“ („youtube.com/@destenycut“); nil ohne gültige https-Adresse.
    public var linkText: String?
    /// Stehen die Videos quer (16:9) oder hoch (9:16)?
    public var videosQuer: Bool

    public init(
        art: KanalKopfArt, name: String, handle: String?, zahlen: [KanalKopfZahl], bio: String?, linkText: String?,
        videosQuer: Bool
    ) {
        self.art = art
        self.name = name
        self.handle = handle
        self.zahlen = zahlen
        self.bio = bio
        self.linkText = linkText
        self.videosQuer = videosQuer
    }
}

/// Wie die Videos im Tab Kanal stehen.
public enum KanalVideoAnsicht: String, Hashable, Sendable {
    /// Eine Zeile je Video: kleines Bild (16 : 9) links, rechts Titel, Aufrufe und Alter (YouTube).
    case liste
    /// Raster mit 3 Spalten, die Bilder hoch (Instagram, TikTok, Pinterest).
    case rasterHoch
    /// Raster mit 2 Spalten, die Bilder quer („Gesamt“).
    case rasterQuer

    /// Anzahl der Spalten.
    public var spalten: Int {
        switch self {
        case .liste: return 1
        case .rasterHoch: return 3
        case .rasterQuer: return 2
        }
    }
}

public enum KanalKopfBau {
    /// Der Aufbau einer Plattform: YouTube breit, alle anderen als Profil.
    public static func art(_ plattform: PlattformArt) -> KanalKopfArt {
        plattform == .youtube ? .breit : .profil
    }

    /// Die Videos stehen bei YouTube und bei „Gesamt“ quer, sonst hoch.
    public static func videosQuer(_ plattform: PlattformArt?) -> Bool {
        plattform == nil || plattform == .youtube
    }

    /// Wie die Plattform ihre Follower nennt.
    public static func followerWort(_ plattform: PlattformArt?) -> String {
        plattform == .youtube ? "Abonnenten" : "Follower"
    }

    /// Wie die Videos im Tab Kanal stehen (Auftrag D8, Punkt 3): YouTube wie in der YouTube-App als Liste (kleines Bild links, Titel,
    /// Aufrufe und Alter rechts), „Gesamt“ als Raster quer, Instagram, TikTok und Pinterest als Raster hoch mit 3 Spalten.
    public static func videoAnsicht(_ plattform: PlattformArt?) -> KanalVideoAnsicht {
        guard let plattform else { return .rasterQuer }
        return art(plattform) == .breit ? .liste : .rasterHoch
    }

    /// Wie die Plattform ein Video nennt, das dort liegt (Wörterliste: ein Video auf einer Plattform heißt Post).
    public static func videoWort(_ plattform: PlattformArt?, anzahl: Int) -> String {
        switch plattform {
        case .youtube, .tiktok, .none: return anzahl == 1 ? "Video" : "Videos"
        default: return anzahl == 1 ? "Post" : "Posts"
        }
    }

    /// „@Name“ aus dem Konto-Namen; Leerzeichen entfallen. nil bei leerem Namen.
    public static func handle(kontoName: String?) -> String? {
        guard let kontoName else { return nil }
        let ohne = kontoName.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: " ", with: "")
        if ohne.isEmpty { return nil }
        return ohne.hasPrefix("@") ? ohne : "@" + ohne
    }

    /// Die Adresse für die Anzeige: ohne „https://“, ohne „www.“, ohne Schrägstrich am Ende. nil ohne https-Adresse.
    public static func linkText(adresse: String?) -> String? {
        guard let adresse, let url = URL(string: adresse), url.scheme == "https", var host = url.host, !host.isEmpty else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        var pfad = url.path
        while pfad.hasSuffix("/") { pfad.removeLast() }
        return host + pfad
    }

    /// Der Kopf für eine Plattform.
    /// - Parameters:
    ///   - followerText: Kurz-Format („12k“) oder „–“.
    ///   - videoAnzahl: die Zahl der Videos des Kanals, die online sind (auf dieser Plattform).
    public static func kopf(
        plattform: PlattformArt, kanalName: String, kontoName: String?, adresse: String?, followerText: String,
        videoAnzahl: Int, bio: String?
    ) -> KanalKopf {
        // Profil: erst die Videos, dann die Follower (wie Instagram); YouTube nennt zuerst die Abonnenten.
        let zahlen: [KanalKopfZahl] = [
            KanalKopfZahl(wert: String(videoAnzahl), beschriftung: videoWort(plattform, anzahl: videoAnzahl)),
            KanalKopfZahl(wert: followerText, beschriftung: followerWort(plattform)),
        ]
        return KanalKopf(
            art: art(plattform), name: kanalName, handle: handle(kontoName: kontoName),
            zahlen: plattform == .youtube ? Array(zahlen.reversed()) : zahlen,
            bio: bereinigt(bio), linkText: linkText(adresse: adresse), videosQuer: videosQuer(plattform))
    }

    /// Der Kopf für „Gesamt“ (alle Plattformen zusammen): Profil mit Videos und Follower, ohne Handle und Link.
    public static func gesamtKopf(kanalName: String, followerText: String, videoAnzahl: Int, bio: String?) -> KanalKopf {
        KanalKopf(
            art: .profil, name: kanalName, handle: nil,
            zahlen: [
                KanalKopfZahl(wert: String(videoAnzahl), beschriftung: videoWort(nil, anzahl: videoAnzahl)),
                KanalKopfZahl(wert: followerText, beschriftung: followerWort(nil)),
            ],
            bio: bereinigt(bio), linkText: nil, videosQuer: true)
    }

    private static func bereinigt(_ bio: String?) -> String? {
        guard let bio else { return nil }
        let text = bio.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}
