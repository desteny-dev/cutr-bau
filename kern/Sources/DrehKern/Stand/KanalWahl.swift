import Foundation

// Auftrag WG: Welcher Kanal gewählt ist. Vorher wählte die App beim Start immer den ersten Kanal der Liste (Rundgang Build 16,
// Bild 018: nach dem Neustart stand „Rundgang Kanal“ da statt des eben benutzten „Vorbereiteter Kanal“, das Video fehlte scheinbar).
// Jetzt merkt sich die App den Kanal, den man selbst gewählt hat, und öffnet mit ihm, solange es ihn gibt.

public enum KanalWahl {
    /// Unter diesem Schlüssel merkt sich das iPhone den zuletzt gewählten Kanal (Text der Kennung).
    public static let speicherSchluessel = "cutr.gewaehlter_kanal"

    /// Der Kanal, der gewählt sein soll, wenn Daten kommen: der jetzt gewählte, solange es ihn gibt; sonst der zuletzt selbst
    /// gewählte (über den Neustart gemerkt); sonst der erste. Kanäle im Papierkorb zählen nicht. nil = es gibt keinen Kanal.
    public static func waehle(kanaele: [Kanal], jetzt: Kennung?, gemerkt: Kennung?) -> Kennung? {
        let da = kanaele.filter { $0.geloeschtAm == nil }
        for kennung in [jetzt, gemerkt] {
            if let kennung, da.contains(where: { $0.id == kennung }) { return kennung }
        }
        return da.first?.id
    }

    /// Der gemerkte Kanal aus dem gespeicherten Text; nil, wenn nichts oder Unlesbares gespeichert ist.
    public static func lesen(_ text: String?) -> Kennung? {
        text.flatMap { Kennung(text: $0) }
    }
}
