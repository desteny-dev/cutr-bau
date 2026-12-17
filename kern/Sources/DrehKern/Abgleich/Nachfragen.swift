import Foundation

// Auftrag 11: wann die App beim Server nachfragt (`GET /stand?seit=`). Reine Regeln, keine Uhr im Kern.

/// Anlässe zum Nachfragen.
public enum NachfrageAnlass: Hashable, Sendable {
    /// Die App startet.
    case start
    /// Die App kommt in den Vordergrund.
    case vordergrund
    /// Der Takt ist abgelaufen (solange ein Claude-Auftrag offen ist oder ein Post-Lauf läuft).
    case takt
}

public enum Nachfragen {
    /// Solange ein Claude-Auftrag offen ist: alle 30 s nachfragen.
    public static let taktOffenMs = 30_000
    /// Nach so langer Zeit gilt ein offener Claude-Auftrag als überfällig (30 min).
    public static let ueberfaelligNachMs = 30 * 60 * 1000

    /// Solange ein Post-Lauf läuft (`PostZustand.istAktiv`): alle 5 s nachfragen (VK4).
    public static let postTaktMs = 5_000

    /// Takt in Millisekunden, oder `nil` = kein Takt (nur bei Start und Vordergrund).
    /// Läuft ein Post-Lauf, gilt 5 s; sonst 30 s, solange ein Claude-Auftrag offen ist.
    public static func taktMs(auftraege: [ClaudeAuftrag], laeufe: [PostLauf] = []) -> Int? {
        if laeufe.contains(where: { $0.zustand.istAktiv }) { return postTaktMs }
        return auftraege.contains { $0.status == .offen } ? taktOffenMs : nil
    }

    /// Soll jetzt nachgefragt werden? Start und Vordergrund immer; der Takt nur, wenn es einen gibt (siehe `taktMs`)
    /// und seit dem letzten Nachfragen mindestens so lange vergangen ist.
    public static func jetzt(_ anlass: NachfrageAnlass, auftraege: [ClaudeAuftrag], laeufe: [PostLauf] = [],
                             zuletzt: Zeitpunkt?, jetzt: Zeitpunkt) -> Bool {
        switch anlass {
        case .start, .vordergrund:
            return true
        case .takt:
            guard let takt = taktMs(auftraege: auftraege, laeufe: laeufe) else { return false }
            guard let zuletzt else { return true }
            return jetzt.millisekunden - zuletzt.millisekunden >= takt
        }
    }
}

extension ClaudeAuftrag {
    /// Offen und seit mindestens 30 Minuten angelegt: die App bietet „von Hand planen“ an.
    public func istUeberfaellig(jetzt: Zeitpunkt) -> Bool {
        status == .offen && jetzt.millisekunden - angelegtAm.millisekunden >= Nachfragen.ueberfaelligNachMs
    }
}
