import Foundation

/// Etwas, das in den Papierkorb kann: `geloeschtAm` gesetzt = im Papierkorb.
/// Die eine Regel (Regel 34, Prüfung FP1 M10): sichtbar ist, was nicht im Papierkorb liegt.
/// Listen und Zählungen (Takt, Ordner, Verlauf, Kalender, Material) nehmen nur `ohnePapierkorb`.
/// Nachschlagen über die Kennung (Folge-Farbe, Kurztitel, Datei-Name) findet auch Gelöschtes.
public protocol KannImPapierkorb {
    var geloeschtAm: Zeitpunkt? { get }
}

extension KannImPapierkorb {
    /// Im Papierkorb = gelöscht, aber noch wiederherstellbar.
    public var imPapierkorb: Bool { geloeschtAm != nil }
}

extension Sequence where Element: KannImPapierkorb {
    /// Nur, was nicht im Papierkorb liegt (Reihenfolge bleibt).
    public var ohnePapierkorb: [Element] { filter { !$0.imPapierkorb } }
}

extension Kanal: KannImPapierkorb {}
extension Format: KannImPapierkorb {}
extension Video: KannImPapierkorb {}
extension Plan: KannImPapierkorb {}
extension Material: KannImPapierkorb {}
extension MaterialOrdner: KannImPapierkorb {}
extension PostBlatt: KannImPapierkorb {}
