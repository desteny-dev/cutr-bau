import Foundation

// Auftrag SI: „Film sichern“ klappt immer, wenn es Bilder gibt. Hier stehen die Regeln dafür; die App (AVFoundation) legt nur ab.
// - Kein Stück verlangt mehr Bilder, als seine Datei hat (`DateiStelle.begrenzt`, `Film.spurPlan`).
// - Die Spuren decken den Film lückenlos ab: Wo nichts ist, steht eine leere Stelle, so lang wie vorgesehen.
// - Das Format wird vorher gefragt: erst HEVC, sonst H.264 (`SicherFormat.reihenfolge`).
// - Abspielen im Schnitt beginnt am Anfang, solange seit dem Öffnen nichts bewegt wurde (`Film.abspielStart`).

/// Eine Spur der Komposition: das Bild oder der Ton.
public enum SpurArt: String, Hashable, Sendable {
    case bild
    case ton
}

/// Ein Teil einer Spur, in Film-Reihenfolge.
public enum SpurTeil: Hashable, Sendable {
    /// Eine Stelle einer Datei, ab `anMs` im Film.
    case datei(DateiStelle, anMs: Int)
    /// Nichts (schwarz bzw. still), ab `anMs`, `dauerMs` lang.
    case leer(anMs: Int, dauerMs: Int)
    /// Auftrag SN: ein einzelnes Bild (`stelle` ist so lang wie ein Bild), gedehnt auf `dauerMs`; nur in der Spur unter einer Blende.
    case standbild(DateiStelle, anMs: Int, dauerMs: Int)

    public var anMs: Int {
        switch self {
        case .datei(_, let an): return an
        case .leer(let an, _): return an
        case .standbild(_, let an, _): return an
        }
    }

    public var dauerMs: Int {
        switch self {
        case .datei(let stelle, _): return stelle.dauerMs
        case .leer(_, let dauer): return dauer
        case .standbild(_, _, let dauer): return dauer
        }
    }

    public var istDatei: Bool {
        if case .datei = self { return true }
        return false
    }
}

extension DateiStelle {
    /// Die Stelle, gekürzt auf das, was die Datei hat (`dateiMs` lang): nie vor ihren Anfang, nie hinter ihr Ende.
    /// `nil` = von der Stelle bleibt nichts (sie beginnt erst am Ende der Datei oder dahinter).
    public func begrenzt(dateiMs: Int) -> DateiStelle? {
        let von = max(0, vonMs)
        let bis = min(bisMs, dateiMs)
        guard bis > von else { return nil }
        return DateiStelle(dateiname: dateiname, vonMs: von, bisMs: bis)
    }
}

extension Film {
    /// Der Plan einer Spur: lückenlos von 0 bis `dauerMs`. Jedes Stück nimmt höchstens so viel, wie seine Datei hat
    /// (`dateiMs`: Länge der Spur dieser Art je Dateiname); eine Datei, die dort fehlt (nicht da, nicht lesbar, ohne Ton), gibt
    /// nichts. Was fehlt, ist eine leere Stelle, so lang wie vorgesehen; darum ist der gesicherte Film so lang wie im Schnitt.
    /// Kein Teil ist 0 ms lang, keiner überlappt den vorigen und keiner geht hinter das Ende des Films.
    public func spurPlan(_ art: SpurArt, dateiMs: [String: Int]) -> [SpurTeil] {
        let ende = max(0, dauerMs)
        var teile: [SpurTeil] = []
        var stand = 0
        for s in stuecke.sorted(by: { $0.filmVonMs < $1.filmVonMs }) {
            guard let stelle = art == .bild ? s.bild : s.ton, let datei = dateiMs[stelle.dateiname] else { continue }
            // Das Stück im Film: nicht vor dem Ende des vorigen, nicht hinter das Ende des Films.
            let an = max(s.filmVonMs, stand)
            let bis = min(s.filmBisMs, ende)
            guard bis > an else { continue }
            let gewuenscht = DateiStelle(dateiname: stelle.dateiname, vonMs: stelle.vonMs + (an - s.filmVonMs),
                                         bisMs: min(stelle.bisMs, stelle.vonMs + (bis - s.filmVonMs)))
            guard let teil = gewuenscht.begrenzt(dateiMs: datei) else { continue }
            if an > stand { teile.append(.leer(anMs: stand, dauerMs: an - stand)) }
            teile.append(.datei(teil, anMs: an))
            stand = an + teil.dauerMs
        }
        if ende > stand { teile.append(.leer(anMs: stand, dauerMs: ende - stand)) }
        return teile
    }

    /// Für das Protokoll, wenn „Film sichern“ nicht geht: je Stück eine Zeile mit Datei, gewünschter Stelle und Länge der Datei.
    /// „1: Clip_001.mov ab 0 ms, 7000 ms gewünscht, Datei 6000 ms“ (ohne Datei: „Datei fehlt“; ohne Bild: „ohne Bild“).
    public func stueckZeilen(dateiMs: [String: Int]) -> [String] {
        stuecke.enumerated().map { nummer, s in
            let kopf = String(nummer + 1) + ": "
            guard let bild = s.bild else { return kopf + "ohne Bild, " + String(s.dauerMs) + " ms" }
            let datei = dateiMs[bild.dateiname].map { "Datei " + String($0) + " ms" } ?? "Datei fehlt"
            return kopf + bild.dateiname + " ab " + String(bild.vonMs) + " ms, " + String(bild.dauerMs) + " ms gewünscht, " + datei
        }
    }

    /// Ab wo „Abspielen“ den Film spielt: Wurde seit dem Öffnen nichts bewegt (`bewegt` = false), vom Anfang; danach ab dem
    /// Zeiger; steht der Zeiger am Ende des Films (oder dahinter), wieder vom Anfang.
    public func abspielStart(zeigerMs: Int, bewegt: Bool) -> Int {
        guard bewegt else { return 0 }
        let zeiger = geklemmt(zeigerMs)
        return zeiger >= dauerMs ? 0 : zeiger
    }
}

/// Das Format, in dem „Film sichern“ die Datei baut.
public enum SicherFormat: String, Hashable, Sendable, CaseIterable {
    /// HEVC (H.265): kleinere Datei, kann nicht jedes Gerät (der Simulator oft nicht).
    case hevc
    /// H.264: kann jedes Gerät.
    case h264

    /// Für das Protokoll.
    public var name: String {
        switch self {
        case .hevc: return "HEVC"
        case .h264: return "H.264"
        }
    }

    /// In dieser Reihenfolge versucht „Film sichern“ die Formate: HEVC zuerst, wenn das Gerät es für diesen Film kann
    /// (`hevcGeht`, vorher gefragt), sonst nur H.264. H.264 ist immer zuletzt dran; geht ein Format beim Bauen doch nicht, kommt
    /// das nächste.
    public static func reihenfolge(hevcGeht: Bool) -> [SicherFormat] {
        hevcGeht ? [.hevc, .h264] : [.h264]
    }
}

/// Ob der Film in Fotos so lang ist wie im Schnitt. Ein Format rundet auf ganze Bilder; darum darf er um ein paar Bilder abweichen.
public enum GesichertLaenge {
    /// So viel darf der Film in Fotos kürzer oder länger sein (ms): gut fünf Bilder bei 25 Bildern je Sekunde.
    public static let spielraumMs = 250

    public static func passt(gesichertMs: Int, filmMs: Int) -> Bool {
        abs(gesichertMs - filmMs) <= spielraumMs
    }
}
