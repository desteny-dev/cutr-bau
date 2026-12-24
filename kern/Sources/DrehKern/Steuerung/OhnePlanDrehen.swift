import Foundation

// Auftrag G2 (A9): Ein Video ohne Plan lässt sich drehen. Man redet frei; geschnitten wird später.
// Die Dreh-Seite braucht einen Plan (Kapitel → Szene), an dem Zeiger, Timeline und Takes hängen. Fehlt er, baut diese Regel einen
// Ersatz: ein Kapitel „Frei“ mit einer Szene, die so heißt wie das Video, ohne Text. Der Ersatz wird nie gespeichert (ein
// gespeicherter Plan mit einer Szene würde Claude später am Planen hindern, `plan_schreiben` am Server), er entsteht bei jedem Öffnen
// der Dreh-Seite neu. Seine Kennungen folgen allein aus der Kennung des Videos: Nach einem Neustart zeigen die Ereignisse des Drehs
// (Bereich im `aufnahme_start`) auf dieselbe Szene. Jede Regel dazu steht nur hier.

public enum OhnePlanDrehen {
    /// Der Name des Kapitels im Ersatz-Plan.
    public static let kapitelName = "Frei"

    /// Das Wort auf der Dreh-Seite, wenn das Video keinen Plan hat.
    public static let freiWort = "frei"

    /// Der Plan, nach dem gedreht wird: der gespeicherte, wenn er mindestens ein Kapitel hat; sonst der Ersatz.
    public static func planFuerDreh(gespeichert: Plan?, video: Video) -> Plan {
        if let gespeichert, !gespeichert.abschnitte.isEmpty { return gespeichert }
        return ersatz(video: video)
    }

    /// Wird nach dem Ersatz-Plan gedreht (das Video hat keinen Plan oder keinen Abschnitt)?
    public static func istOhnePlan(gespeichert: Plan?) -> Bool {
        (gespeichert?.abschnitte.isEmpty ?? true)
    }

    /// Der Ersatz-Plan: ein Kapitel „Frei“ mit einer Szene (Art Sprechen, ohne Text, die Stichworte-Ansicht), benannt wie das Video.
    public static func ersatz(video: Video) -> Plan {
        let teil = Teil(
            id: abgeleitet(video.id, salz: 0x5E), titel: video.titel, art: .sprechen, text: [], stichworte: [],
            imDrehZeigen: .stichworte)
        let kapitel = Abschnitt(
            id: kapitelId(video: video.id), titel: kapitelName, farbe: 1, zielDauerMs: 0, teile: [teil])
        return Plan(id: abgeleitet(video.id, salz: 0x17), version: 1, videoId: video.id, abschnitte: [kapitel])
    }

    /// Die Kennung des Kapitels „Frei“ im Ersatz-Plan (auch im Plan, den Losfilmen wachsen lässt).
    static func kapitelId(video: Kennung) -> Kennung {
        abgeleitet(video, salz: 0xA7)
    }

    /// Die Zeile, die statt des Texts auf der Dreh-Seite steht: der Titel des Videos, sonst „frei“.
    public static func zeile(videoTitel: String) -> String {
        let titel = videoTitel.trimmingCharacters(in: .whitespacesAndNewlines)
        return titel.isEmpty ? freiWort : titel
    }

    /// Eine Kennung, die nur von der des Videos und einem Salz abhängt (jedes Byte wird mit dem Salz und seiner Stelle verrechnet).
    static func abgeleitet(_ basis: Kennung, salz: UInt8) -> Kennung {
        let b = basis.uuid.uuid
        let bytes: [UInt8] = [
            b.0, b.1, b.2, b.3, b.4, b.5, b.6, b.7, b.8, b.9, b.10, b.11, b.12, b.13, b.14, b.15,
        ]
        var neu = bytes
        for stelle in neu.indices {
            neu[stelle] = bytes[stelle] ^ (salz &+ UInt8(truncatingIfNeeded: stelle &* 7))
        }
        let uuid = UUID(uuid: (
            neu[0], neu[1], neu[2], neu[3], neu[4], neu[5], neu[6], neu[7],
            neu[8], neu[9], neu[10], neu[11], neu[12], neu[13], neu[14], neu[15]))
        return Kennung(uuid)
    }
}
