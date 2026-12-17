import Foundation
@testable import DrehKern

/// Feste Kennungen und Bausteine für die Tests der Kopplung (keine Zufallswerte, keine Uhr, kein Netz).
enum Kopplung {
    /// Kennung Nr. n: 00000000-0000-4000-8000-00000000000n.
    static func k(_ n: Int) -> Kennung {
        let s = String(n)
        return Kennung(text: "00000000-0000-4000-8000-" + String(repeating: "0", count: 12 - s.count) + s)!
    }

    static let sony = k(1)
    static let regie = k(4)
    static let b = k(2)
    static let c = k(3)
    static let fremdesIphone = k(9)
    static let dreh = Kennung(text: "858cd09e-9d89-4eb2-add4-5d54949f569b")!

    /// Das Rechenbeispiel: Regie D, „iPhone 18 Pro Max“ → B, „iPhone 13 Pro Max“ → C, Sony A.
    static func liste() throws -> [Geraet] {
        var l: [Geraet] = []
        l = try GeraeteListe.hinzufuegen(l, id: regie, name: "iPhone 16 Pro", rolle: .regie)
        l = try GeraeteListe.hinzufuegen(l, id: b, name: "iPhone 18 Pro Max", rolle: .kamera)
        l = try GeraeteListe.hinzufuegen(l, id: c, name: "iPhone 13 Pro Max", rolle: .kamera)
        l = try GeraeteListe.hinzufuegen(l, id: sony, name: "Sony A7 IV", rolle: .fremd)
        return l
    }

    static func geraet(_ liste: [Geraet], _ id: Kennung) -> Geraet? { liste.first { $0.id == id } }

    /// Ein Zustand, bei dem nichts zu sagen ist (Langvideo, 30 min geplant).
    static func gut(akku: Int = 80, laedt: Bool = false, reicht: Int = 130, hitze: Hitze = .normal,
                    lage: Lage = .quer, bereit: Bool = true) -> GeraetZustand {
        GeraetZustand(akkuProzent: akku, laedt: laedt, speicherFreiBytes: 96_000_000_000, reichtMinuten: reicht,
                      hitze: hitze, lage: lage, kameraBereit: bereit, nimmtAuf: false)
    }

    /// Bytes 0, 1, …, 250, 0, 1, … (fest, kein Zufall).
    static func bytes(_ anzahl: Int) -> Data {
        Data((0..<anzahl).map { UInt8($0 % 251) })
    }

    /// Ein Beispiel je Nachrichten-Art.
    static func beispiel(_ art: NachrichtArt) -> Nachricht {
        let clipId = k(20)
        let inhalt: NachrichtInhalt
        var anhang = Data()
        switch art {
        case .hallo: inhalt = .hallo(Hallo(name: "iPhone 18 Pro Max", geraetArt: .iphone, appVersion: "0.2 (31)"))
        case .willkommen: inhalt = .willkommen(Willkommen(buchstabe: .b, platz: "nah", regieId: regie))
        case .tschuess: inhalt = .tschuess
        case .zustand:
            var z = gut(akku: 64, reicht: 52)
            z.fehler = "speicher_langsam"
            inhalt = .zustand(z)
        case .uhrFrage: inhalt = .uhrFrage
        case .uhrAntwort: inhalt = .uhrAntwort(UhrAntwort(zuNr: 4, frageZeitMs: 100_500, empfangenMs: 103_761))
        case .befehl:
            inhalt = .befehl(.vorbereiten(DrehVorbereiten(videoKuerzel: "D13", drehNummer: 1, drehId: dreh,
                                                          videoArt: .langvideo)!))
        case .quittung: inhalt = .quittung(Quittung(zuNr: 8, fehler: "speicher_voll"))
        case .ereignis:
            inhalt = .ereignis(Ereignis(id: k(30), drehId: dreh, geraetId: b, zeitMs: 106_250, art: .aufnahmeStart))
        case .clip:
            inhalt = .clip(Clip(id: clipId, drehId: dreh, geraetId: b, dateiname: "D13_L01_B_001.mov",
                                start: Zeitpunkt(text: "2026-12-09T15:00:00.000Z")!, dauerMs: 60_000))
        case .standbild:
            inhalt = .standbild(Standbild(breite: 320, hoehe: 180))
            anhang = bytes(14_522)
        case .vorschauStueck:
            inhalt = .vorschauStueck(VorschauStueck(clipId: clipId, stueck: 3))
            anhang = bytes(65_536)
        }
        return Nachricht(von: b, nr: 7, zeitMs: 103_340, inhalt: inhalt, anhang: anhang)
    }

    /// Ein Rahmen aus einem frei geschriebenen Kopf (für kaputte und unbekannte Nachrichten).
    static func rahmen(kopf: String, anhang: Data = Data()) -> Data {
        let k = Data(kopf.utf8)
        let n = UInt32(k.count)
        var d = Data([UInt8(n >> 24 & 0xFF), UInt8(n >> 16 & 0xFF), UInt8(n >> 8 & 0xFF), UInt8(n & 0xFF)])
        d.append(k)
        d.append(anhang)
        return d
    }

    static let ordner: URL = Beispiele.ordner.deletingLastPathComponent().appendingPathComponent("kopplung")
}
