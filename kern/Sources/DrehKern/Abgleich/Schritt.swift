import Foundation

// Auftrag 11: Jede Änderung an Kanal, Format, Video, Plan oder Dreh ist ein benannter Schritt mit eigener Kennung.
// Ein Schritt wird sofort auf dem Gerät angewendet und später an den Server gesendet. Ändert inzwischen jemand anderes
// das Dokument (Claude, ein anderes Gerät), wird der Schritt auf den neuen Stand noch einmal angewendet.
// Geht das nicht mehr (z. B. der Teil existiert nicht mehr), wird er verworfen und gemeldet, nie still.

/// Ein Feld eines Kanals mit neuem Wert.
public enum KanalFeld: Codable, Hashable, Sendable {
    case name(String)
    case taktEinzeln(TaktZiel?)
    case spracheVideos(String)
    case tempoWoerterProMinute(Int)
}

/// Ein Feld eines Formats mit neuem Wert.
public enum FormatFeld: Codable, Hashable, Sendable {
    case name(String)
    case farbe(FormatFarbe)
    case kuerzel(String)
    case taktZiel(TaktZiel)
    case vorlage(Vorlage)
}

/// Ein Feld eines Videos mit neuem Wert.
public enum VideoFeld: Codable, Hashable, Sendable {
    case titel(String)
    case art(VideoArt)
    case formatId(Kennung?)
    case zielLaengeMs(Int?)
    case folgeNummer(Int?)
    case originalId(Kennung?)
    case termin(Kalendertag?)
    /// Die Sprech-Art bei diesem Video (E01); nil = es gilt die Vorgabe des Nutzers.
    case drehText(DrehTextModus?)
    /// Stille überspringen bei diesem Video (DA20, Schalter im Schnitt, SC1); nil = es gilt die Vorgabe.
    case stilleAuslassen(Bool?)
}

/// Ein Feld eines Abschnitts mit neuem Wert.
public enum AbschnittFeld: Codable, Hashable, Sendable {
    case titel(String)
    case farbe(Int)
    case zielDauerMs(Int)
}

/// Ein Feld eines Teils mit neuem Wert.
public enum TeilFeld: Codable, Hashable, Sendable {
    case titel(String)
    case art(TeilArt)
    case text([String])
    case stichworte([String])
    case kameraWunsch(KameraBuchstabe?)
    case dazu([Dazu])
    case marker([Marker])
    case imDrehZeigen(DrehAnzeige)
    case festeDauerMs(Int?)
    /// Auftrag PE: der Ort eines Stücks (nil = es gilt der Ort darüber).
    case ortId(Kennung?)
}

/// Was ein Schritt ändert. `nach: nil` heißt „ganz an den Anfang“.
public enum Aenderung: Codable, Hashable, Sendable {
    // Anlegen: die ganze erste Fassung.
    case kanalAnlegen(Kanal)
    case formatAnlegen(Format)
    case videoAnlegen(Video)
    case planAnlegen(Plan)
    /// Den Dreh speichern (anlegen oder beenden). Drehs schreibt nur dieses Gerät, darum gilt immer die ganze Fassung.
    case drehSpeichern(Dreh)

    // Kanal, Format, Video
    case kanalAendern(kanal: Kennung, feld: KanalFeld)
    case formatAendern(format: Kennung, feld: FormatFeld)
    case videoAendern(video: Kennung, feld: VideoFeld)
    case postEintragen(video: Kennung, post: Post)
    case postEntfernen(video: Kennung, post: Post)
    /// „Fertig – zum Schnitt“ setzen (mit Zeitpunkt) oder zurücknehmen (`nil`).
    case zumSchnittUebergeben(video: Kennung, am: Zeitpunkt?)
    /// In den Papierkorb (Kanal, Format, Video, Plan). Endgültig gelöscht wird nie.
    case inPapierkorb(DokumentAdresse, am: Zeitpunkt)
    case ausPapierkorb(DokumentAdresse)

    // Plan (Adresse = Kennung des Videos)
    case abschnittEinfuegen(video: Kennung, abschnitt: Abschnitt, nach: Kennung?)
    case abschnittAendern(video: Kennung, abschnitt: Kennung, feld: AbschnittFeld)
    case abschnittLoeschen(video: Kennung, abschnitt: Kennung)
    case teilEinfuegen(video: Kennung, abschnitt: Kennung, teil: Teil, nach: Kennung?)
    case teilAendern(video: Kennung, teil: Kennung, feld: TeilFeld)
    case teilLoeschen(video: Kennung, teil: Kennung)
    case teilVerschieben(video: Kennung, teil: Kennung, abschnitt: Kennung, nach: Kennung?)
    /// Den Plan-Vorschlag eines Claude-Auftrags übernehmen: die Abschnitte des Vorschlags ersetzen die des Plans.
    case vorschlagUebernehmen(video: Kennung, auftrag: Kennung, abschnitte: [Abschnitt])

    // Schnitt-Dokument (Auftrag S24; Adresse = Kennung des Videos)
    case schnittAnlegen(SchnittDokument)
    /// Eine Korrektur dazu. Gibt es ihre Kennung schon, ändert sich nichts.
    case korrekturHinzufuegen(video: Kennung, korrektur: Korrektur)
    /// Eine Korrektur zurücknehmen („Rückgängig“): ihre Kennung kommt nach `entfernt`.
    case korrekturZuruecknehmen(video: Kennung, korrektur: Kennung)

    // Post-Blatt (VK4; Adresse = Kennung des Videos). Alle Schritte sind idempotent.
    /// Die erste Fassung des Blatts. Gibt es schon eins, bleibt es.
    case blattAnlegen(PostBlatt)
    /// Eine Änderung am Blatt (`PostFreigabe.angewendet`). War das Blatt freigegeben, wird es dabei ein Entwurf;
    /// `entwurfAus` sind die Plattformen, die dann ausgeschaltet werden (`PostFreigabe.entwurfAus`, vom Gerät beim Anlegen gerechnet).
    case blattAendern(video: Kennung, aenderung: BlattAenderung, entwurfAus: [Plattform])
    /// Freigegeben setzen (`freigegebenAm`), wenn es noch nicht gesetzt ist.
    case blattFreigeben(video: Kennung, am: Zeitpunkt)
    /// Die Freigabe zurücknehmen: das Blatt ist wieder ein Entwurf.
    case blattZuruecknehmen(video: Kennung, aus: [Plattform])
    /// Den Vorschlag von Claude übernehmen (Titel und Beschreibung ins Blatt) oder verwerfen. Danach ist der Vorschlag weg.
    case blattVorschlag(video: Kennung, uebernehmen: Bool, entwurfAus: [Plattform])

    /// Das Dokument, das der Schritt ändert.
    public var adresse: DokumentAdresse {
        switch self {
        case .kanalAnlegen(let d): return .kanal(d.id)
        case .formatAnlegen(let d): return .format(d.id)
        case .videoAnlegen(let d): return .video(d.id)
        case .planAnlegen(let d): return .plan(video: d.videoId)
        case .drehSpeichern(let d): return .dreh(d.id)
        case .kanalAendern(let id, _): return .kanal(id)
        case .formatAendern(let id, _): return .format(id)
        case .videoAendern(let id, _), .postEintragen(let id, _), .postEntfernen(let id, _), .zumSchnittUebergeben(let id, _):
            return .video(id)
        case .inPapierkorb(let adresse, _), .ausPapierkorb(let adresse):
            return adresse
        case .abschnittEinfuegen(let id, _, _), .abschnittAendern(let id, _, _), .abschnittLoeschen(let id, _),
             .teilEinfuegen(let id, _, _, _), .teilAendern(let id, _, _), .teilLoeschen(let id, _),
             .teilVerschieben(let id, _, _, _), .vorschlagUebernehmen(let id, _, _):
            return .plan(video: id)
        case .schnittAnlegen(let d): return .schnitt(video: d.videoId)
        case .korrekturHinzufuegen(let id, _), .korrekturZuruecknehmen(let id, _):
            return .schnitt(video: id)
        case .blattAnlegen(let d): return .postblatt(video: d.videoId)
        case .blattAendern(let id, _, _), .blattFreigeben(let id, _), .blattZuruecknehmen(let id, _),
             .blattVorschlag(let id, _, _):
            return .postblatt(video: id)
        }
    }
}

/// Eine Änderung mit eigener Kennung. Dieselbe Kennung wird nie zweimal angewendet.
public struct Schritt: Codable, Hashable, Sendable, Identifiable {
    public var id: Kennung
    public var aenderung: Aenderung

    public init(id: Kennung = Kennung(), _ aenderung: Aenderung) {
        self.id = id
        self.aenderung = aenderung
    }

    public var adresse: DokumentAdresse { aenderung.adresse }
}

/// Warum ein Schritt nicht mehr geht.
public enum GehtNichtMehr: Codable, Hashable, Sendable {
    /// Das Dokument gibt es nicht (mehr).
    case dokumentFehlt
    /// Es gibt schon ein anderes Dokument an dieser Stelle (z. B. Claude hat inzwischen einen Plan mit anderer Kennung angelegt).
    case anderesDokumentDa
    case abschnittFehlt(Kennung)
    case teilFehlt(Kennung)
    case postFehlt
}

/// Ergebnis von `Schritt.anwenden`: das neue Dokument oder „geht nicht mehr“.
public enum Anwendung: Hashable, Sendable {
    case neu(Dokument)
    case gehtNichtMehr(GehtNichtMehr)

    public var dokument: Dokument? {
        if case .neu(let d) = self { return d }
        return nil
    }
}

extension Schritt {
    /// Wendet den Schritt auf ein Dokument an (`nil` = das Dokument gibt es noch nicht).
    /// Schritte sind so gebaut, dass ein zweites Anwenden nichts mehr ändert (Einfügen mit derselben Kennung,
    /// Feld auf denselben Wert, derselbe Post): So schadet es nicht, wenn eine Antwort des Servers verloren ging.
    public func anwenden(auf dokument: Dokument?) -> Anwendung {
        Schritt.anwenden(aenderung, auf: dokument)
    }

    static func anwenden(_ aenderung: Aenderung, auf dokument: Dokument?) -> Anwendung {
        switch aenderung {
        case .kanalAnlegen(let neu):
            return anlegen(.kanal(neu), auf: dokument)
        case .formatAnlegen(let neu):
            return anlegen(.format(neu), auf: dokument)
        case .videoAnlegen(let neu):
            return anlegen(.video(neu), auf: dokument)
        case .planAnlegen(let neu):
            return anlegen(.plan(neu), auf: dokument)
        case .drehSpeichern(let neu):
            return .neu(.dreh(neu))

        case .kanalAendern(_, let feld):
            guard var k = dokument?.kanal else { return .gehtNichtMehr(.dokumentFehlt) }
            switch feld {
            case .name(let w): k.name = w
            case .taktEinzeln(let w): k.taktEinzeln = w
            case .spracheVideos(let w): k.spracheVideos = w
            case .tempoWoerterProMinute(let w): k.tempoWoerterProMinute = w
            }
            return .neu(.kanal(k))

        case .formatAendern(_, let feld):
            guard var f = dokument?.format else { return .gehtNichtMehr(.dokumentFehlt) }
            switch feld {
            case .name(let w): f.name = w
            case .farbe(let w): f.farbe = w
            case .kuerzel(let w): f.kuerzel = w
            case .taktZiel(let w): f.taktZiel = w
            case .vorlage(let w): f.vorlage = w
            }
            return .neu(.format(f))

        case .videoAendern(_, let feld):
            guard var v = dokument?.video else { return .gehtNichtMehr(.dokumentFehlt) }
            switch feld {
            case .titel(let w): v.titel = w
            case .art(let w): v.art = w
            case .formatId(let w): v.formatId = w
            case .zielLaengeMs(let w): v.zielLaengeMs = w
            case .folgeNummer(let w): v.folgeNummer = w
            case .originalId(let w): v.originalId = w
            case .termin(let w): v.termin = w
            case .drehText(let w): v.drehText = w
            case .stilleAuslassen(let w): v.stilleAuslassen = w
            }
            return .neu(.video(v))

        case .postEintragen(_, let post):
            guard var v = dokument?.video else { return .gehtNichtMehr(.dokumentFehlt) }
            if !v.posts.contains(post) { v.posts.append(post) }
            return .neu(.video(v))

        case .postEntfernen(_, let post):
            guard var v = dokument?.video else { return .gehtNichtMehr(.dokumentFehlt) }
            guard let stelle = v.posts.firstIndex(of: post) else { return .gehtNichtMehr(.postFehlt) }
            v.posts.remove(at: stelle)
            return .neu(.video(v))

        case .zumSchnittUebergeben(_, let am):
            guard var v = dokument?.video else { return .gehtNichtMehr(.dokumentFehlt) }
            v.zumSchnittUebergebenAm = am
            return .neu(.video(v))

        case .inPapierkorb(_, let am):
            return papierkorb(dokument, am: am)

        case .ausPapierkorb:
            return papierkorb(dokument, am: nil)

        case .abschnittEinfuegen(_, let abschnitt, let nach):
            guard var p = dokument?.plan else { return .gehtNichtMehr(.dokumentFehlt) }
            if p.abschnitte.contains(where: { $0.id == abschnitt.id }) { return .neu(.plan(p)) }
            p.abschnitte.insert(abschnitt, at: stelle(nach: nach, in: p.abschnitte.map(\.id)))
            return .neu(.plan(p))

        case .abschnittAendern(_, let id, let feld):
            guard var p = dokument?.plan else { return .gehtNichtMehr(.dokumentFehlt) }
            guard let i = p.abschnitte.firstIndex(where: { $0.id == id }) else { return .gehtNichtMehr(.abschnittFehlt(id)) }
            switch feld {
            case .titel(let w): p.abschnitte[i].titel = w
            case .farbe(let w): p.abschnitte[i].farbe = w
            case .zielDauerMs(let w): p.abschnitte[i].zielDauerMs = w
            }
            return .neu(.plan(p))

        case .abschnittLoeschen(_, let id):
            guard var p = dokument?.plan else { return .gehtNichtMehr(.dokumentFehlt) }
            guard let i = p.abschnitte.firstIndex(where: { $0.id == id }) else { return .gehtNichtMehr(.abschnittFehlt(id)) }
            p.abschnitte.remove(at: i)
            return .neu(.plan(p))

        case .teilEinfuegen(_, let abschnittId, let teil, let nach):
            guard var p = dokument?.plan else { return .gehtNichtMehr(.dokumentFehlt) }
            if p.alleTeile.contains(where: { $0.id == teil.id }) { return .neu(.plan(p)) }
            guard let a = p.abschnitte.firstIndex(where: { $0.id == abschnittId }) else {
                return .gehtNichtMehr(.abschnittFehlt(abschnittId))
            }
            p.abschnitte[a].teile.insert(teil, at: stelle(nach: nach, in: p.abschnitte[a].teile.map(\.id)))
            return .neu(.plan(p))

        case .teilAendern(_, let id, let feld):
            guard var p = dokument?.plan else { return .gehtNichtMehr(.dokumentFehlt) }
            guard let ort = finde(teil: id, in: p) else { return .gehtNichtMehr(.teilFehlt(id)) }
            let (a, t) = ort
            var teil = p.abschnitte[a].teile[t]
            switch feld {
            case .titel(let w): teil.titel = w
            case .art(let w): teil.art = w
            case .text(let w): teil.text = w
            case .stichworte(let w): teil.stichworte = w
            case .kameraWunsch(let w): teil.kameraWunsch = w
            case .dazu(let w): teil.dazu = w
            case .marker(let w): teil.marker = w
            case .imDrehZeigen(let w): teil.imDrehZeigen = w
            case .festeDauerMs(let w): teil.festeDauerMs = w
            case .ortId(let w): teil.ortId = w
            }
            p.abschnitte[a].teile[t] = teil
            return .neu(.plan(p))

        case .teilLoeschen(_, let id):
            guard var p = dokument?.plan else { return .gehtNichtMehr(.dokumentFehlt) }
            guard let ort = finde(teil: id, in: p) else { return .gehtNichtMehr(.teilFehlt(id)) }
            let (a, t) = ort
            p.abschnitte[a].teile.remove(at: t)
            return .neu(.plan(p))

        case .teilVerschieben(_, let id, let abschnittId, let nach):
            guard var p = dokument?.plan else { return .gehtNichtMehr(.dokumentFehlt) }
            guard let ort = finde(teil: id, in: p) else { return .gehtNichtMehr(.teilFehlt(id)) }
            let (a, t) = ort
            guard p.abschnitte.contains(where: { $0.id == abschnittId }) else { return .gehtNichtMehr(.abschnittFehlt(abschnittId)) }
            let teil = p.abschnitte[a].teile.remove(at: t)
            let ziel = p.abschnitte.firstIndex(where: { $0.id == abschnittId })!
            p.abschnitte[ziel].teile.insert(teil, at: stelle(nach: nach, in: p.abschnitte[ziel].teile.map(\.id)))
            return .neu(.plan(p))

        case .vorschlagUebernehmen(_, _, let abschnitte):
            guard var p = dokument?.plan else { return .gehtNichtMehr(.dokumentFehlt) }
            p.abschnitte = abschnitte
            return .neu(.plan(p))

        case .schnittAnlegen(let neu):
            return anlegen(.schnitt(neu), auf: dokument)

        case .korrekturHinzufuegen(_, let korrektur):
            guard let s = dokument?.schnitt else { return .gehtNichtMehr(.dokumentFehlt) }
            return .neu(.schnitt(s.mitKorrektur(korrektur)))

        case .korrekturZuruecknehmen(_, let id):
            guard let s = dokument?.schnitt else { return .gehtNichtMehr(.dokumentFehlt) }
            return .neu(.schnitt(s.ohneKorrektur(id)))

        case .blattAnlegen(let neu):
            return anlegen(.postblatt(neu), auf: dokument)

        case .blattAendern(_, let aenderung, let entwurfAus):
            guard let b = dokument?.postblatt else { return .gehtNichtMehr(.dokumentFehlt) }
            let geaendert = PostFreigabe.angewendet(b, aenderung)
            return .neu(.postblatt(PostFreigabe.zumEntwurf(geaendert, aus: entwurfAus)))

        case .blattFreigeben(_, let am):
            guard var b = dokument?.postblatt else { return .gehtNichtMehr(.dokumentFehlt) }
            if b.freigegebenAm == nil { b.freigegebenAm = am }
            return .neu(.postblatt(b))

        case .blattZuruecknehmen(_, let aus):
            guard let b = dokument?.postblatt else { return .gehtNichtMehr(.dokumentFehlt) }
            return .neu(.postblatt(PostFreigabe.zumEntwurf(b, aus: aus)))

        case .blattVorschlag(_, let uebernehmen, let entwurfAus):
            guard var b = dokument?.postblatt else { return .gehtNichtMehr(.dokumentFehlt) }
            guard let vorschlag = b.vorschlag else { return .neu(.postblatt(b)) }
            if uebernehmen {
                if let titel = vorschlag.titel { b.titel = titel }
                if let beschreibung = vorschlag.beschreibung { b.beschreibung = beschreibung }
                b = PostFreigabe.zumEntwurf(b, aus: entwurfAus)
            }
            b.vorschlag = nil
            return .neu(.postblatt(b))
        }
    }

    /// Anlegen: Gibt es das Dokument schon, gilt der Schritt als erledigt (es bleibt, wie es ist; so überschreibt
    /// ein spätes Anlegen nie, was ein anderer inzwischen geändert hat).
    /// Gibt es schon einen Plan mit anderer Kennung (z. B. Claude hat inzwischen geplant), bleibt dieser Plan und
    /// bekommt Jonathans Abschnitte und Teile dazu (FKA, M4): Text aus beiden Plänen bleibt erhalten.
    private static func anlegen(_ neu: Dokument, auf dokument: Dokument?) -> Anwendung {
        guard let da = dokument else { return .neu(neu) }
        if case .plan(let alt) = da, case .plan(let p) = neu, alt.id != p.id { return .neu(.plan(zusammenfuehren(alt, dazu: p))) }
        // S24: Schnitt-Dokument mit anderer Kennung (zweites Gerät): beide Korrekturen-Listen zusammen, Kennung bleibt.
        if case .schnitt(let alt) = da, case .schnitt(let s) = neu, alt.id != s.id { return .neu(.schnitt(alt.zusammengefuehrt(mit: s))) }
        return .neu(da)
    }

    /// Hängt an `plan` an, was nur in `dazu` steht: ganze Abschnitte (mit neuer Kennung) hinten, Teile eines
    /// Abschnitts, den es in beiden gibt, hinten in diesem Abschnitt. Kennung, Version und alles Vorhandene bleiben.
    /// Ein zweites Zusammenführen ändert nichts mehr.
    static func zusammenfuehren(_ plan: Plan, dazu: Plan) -> Plan {
        var p = plan
        var teilDa = Set(p.alleTeile.map(\.id))
        for abschnitt in dazu.abschnitte {
            let neueTeile = abschnitt.teile.filter { !teilDa.contains($0.id) }
            teilDa.formUnion(neueTeile.map(\.id))
            if let a = p.abschnitte.firstIndex(where: { $0.id == abschnitt.id }) {
                p.abschnitte[a].teile.append(contentsOf: neueTeile)
            } else {
                var neuerAbschnitt = abschnitt
                neuerAbschnitt.teile = neueTeile
                p.abschnitte.append(neuerAbschnitt)
            }
        }
        return p
    }

    private static func papierkorb(_ dokument: Dokument?, am: Zeitpunkt?) -> Anwendung {
        guard let dokument else { return .gehtNichtMehr(.dokumentFehlt) }
        // Schon im Papierkorb: der erste Zeitpunkt bleibt.
        func neu(_ alt: Zeitpunkt?) -> Zeitpunkt? { am == nil ? nil : (alt ?? am) }
        switch dokument {
        case .kanal(var d): d.geloeschtAm = neu(d.geloeschtAm); return .neu(.kanal(d))
        case .format(var d): d.geloeschtAm = neu(d.geloeschtAm); return .neu(.format(d))
        case .video(var d): d.geloeschtAm = neu(d.geloeschtAm); return .neu(.video(d))
        case .plan(var d): d.geloeschtAm = neu(d.geloeschtAm); return .neu(.plan(d))
        case .schnitt(var d): d.geloeschtAm = neu(d.geloeschtAm); return .neu(.schnitt(d))
        case .postblatt(var d): d.geloeschtAm = neu(d.geloeschtAm); return .neu(.postblatt(d))
        case .ort(var d): d.geloeschtAm = neu(d.geloeschtAm); return .neu(.ort(d))
        case .dreh: return .gehtNichtMehr(.dokumentFehlt)
        }
    }

    /// Stelle zum Einfügen: `nach` = nil → Anfang; `nach` gibt es nicht mehr → Ende.
    private static func stelle(nach: Kennung?, in kennungen: [Kennung]) -> Int {
        guard let nach else { return 0 }
        guard let i = kennungen.firstIndex(of: nach) else { return kennungen.count }
        return i + 1
    }

    private static func finde(teil id: Kennung, in plan: Plan) -> (Int, Int)? {
        for (a, abschnitt) in plan.abschnitte.enumerated() {
            if let t = abschnitt.teile.firstIndex(where: { $0.id == id }) { return (a, t) }
        }
        return nil
    }
}
