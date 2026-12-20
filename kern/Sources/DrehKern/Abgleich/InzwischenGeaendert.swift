import Foundation

// Auftrag E09: „inzwischen geändert“. Ändert jemand anderes (zum Beispiel Claude) dasselbe Feld, das ich gerade ändere,
// gilt der Stand des Servers; meine Änderung wird verworfen und mit einem Satz gemeldet. Ändert er ein anderes Feld, geht meine Änderung durch.
// Die Regel steht hier genau einmal; `Abgleichstand` ruft sie beim 409 und beim Holen auf.

extension Aenderung {
    /// Das Feld, das diese Änderung setzt, mit seinem Wert im Dokument und dem Wort dafür („Der Takt“).
    /// nil, wenn die Änderung kein einzelnes Feld von Kanal, Format oder Video setzt oder das Dokument die falsche Art hat.
    func feldImDokument(_ dokument: Dokument?) -> (wort: String, wert: AnyHashable)? {
        switch self {
        case .kanalAendern(_, let feld):
            guard let k = dokument?.kanal else { return nil }
            switch feld {
            case .name: return ("Der Name", AnyHashable(k.name))
            case .taktEinzeln: return ("Der Takt für Einzelvideos", AnyHashable(k.taktEinzeln))
            case .spracheVideos: return ("Die Sprache", AnyHashable(k.spracheVideos))
            case .tempoWoerterProMinute: return ("Das Sprech-Tempo", AnyHashable(k.tempoWoerterProMinute))
            }
        case .formatAendern(_, let feld):
            guard let f = dokument?.format else { return nil }
            switch feld {
            case .name: return ("Der Name", AnyHashable(f.name))
            case .farbe: return ("Die Farbe", AnyHashable(f.farbe))
            case .kuerzel: return ("Das Kürzel", AnyHashable(f.kuerzel))
            case .taktZiel: return ("Der Takt", AnyHashable(f.taktZiel))
            case .vorlage: return ("Die Länge und das Bildformat", AnyHashable(f.vorlage))
            }
        case .videoAendern(_, let feld):
            guard let v = dokument?.video else { return nil }
            switch feld {
            case .titel: return ("Der Name", AnyHashable(v.titel))
            case .art: return ("Die Art", AnyHashable(v.art))
            case .formatId: return ("Das Format", AnyHashable(v.formatId))
            case .zielLaengeMs: return ("Die Länge", AnyHashable(v.zielLaengeMs))
            case .folgeNummer: return ("Die Folge-Nummer", AnyHashable(v.folgeNummer))
            case .originalId: return ("Das Original", AnyHashable(v.originalId))
            case .termin: return ("Der Termin", AnyHashable(v.termin))
            case .drehText: return ("Die Sprech-Art", AnyHashable(v.drehText))
            case .stilleAuslassen: return ("Stille überspringen", AnyHashable(v.stilleAuslassen))
            }
        default:
            return nil
        }
    }
}

extension Dokument {
    /// Der Name, unter dem man das Dokument kennt (Kanal, Format, Video); sonst nil.
    var anzeigeName: String? {
        switch self {
        case .kanal(let k): return k.name
        case .format(let f): return f.name
        case .video(let v): return v.titel
        default: return nil
        }
    }
}

extension Schritt {
    /// Hat jemand anderes das Feld dieses Schritts zwischen `alt` und `neu` anders geändert, als dieser Schritt es setzen will?
    /// Dann kommt der Grund „inzwischen geändert“ zurück, sonst nil. Setzt der andere dasselbe, was ich wollte, gibt es keinen Konflikt.
    func inzwischenGeaendert(alt: Dokument?, neu: Dokument?) -> NichtUebernommen.Grund? {
        guard let alt, let neu,
              let vorher = aenderung.feldImDokument(alt),
              let jetzt = aenderung.feldImDokument(neu),
              vorher.wert != jetzt.wert,
              case .neu(let gewollt) = anwenden(auf: alt),
              let ziel = aenderung.feldImDokument(gewollt),
              ziel.wert != jetzt.wert
        else { return nil }
        return .inzwischenGeaendert(was: jetzt.wort, name: neu.anzeigeName ?? "")
    }
}

extension NichtUebernommen {
    /// Der Satz für einen Schritt, den man dem Nutzer zeigen darf (E09): bei „inzwischen geändert“ der Alltagssatz, sonst nil.
    /// Die Sätze zu abgelehnten Schritten kommen vom Server (`AnlegeSaetze`).
    public var inzwischenSatz: String? {
        guard case .inzwischenGeaendert(let was, let name) = grund else { return nil }
        let von = name.isEmpty ? "" : " von „\(name)“"
        return "\(was)\(von) wurde inzwischen anders geändert, zum Beispiel von Claude. Der neue Stand ist geladen, deine Änderung wurde nicht übernommen."
    }
}
