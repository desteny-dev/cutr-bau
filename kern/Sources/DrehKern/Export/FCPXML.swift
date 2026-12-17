import Foundation

/// Schreibt die Schnitt-Datei für DaVinci Resolve (FCPXML).
///
/// Aufbau: eine `format`-Angabe, je Clip ein `asset`, ein `project` mit `sequence` und `spine`, darin je Stück ein
/// `asset-clip`. Stücke auf Spur 2 und höher stehen als verbundene `asset-clip` mit `lane` im Stück auf Spur 1 darunter;
/// stumme Stücke haben `adjust-volume` −96 dB. Marker stehen im `asset-clip`, in dem sie zu sehen sind, mit der Stelle im Clip (so verlangt es FCPXML).
/// Marker mit Stelle im Clip stehen zusätzlich an einem Clip im Ereignis (Media Pool), damit sie auch dann erhalten
/// bleiben, wenn ihre Stelle nicht im Schnitt ist (z. B. die Ton-Marke vor dem ersten Stück).
/// Alle Zeiten sind ganze Bilder, geschrieben als Bruch `n/<Bildrate>s`; nur 0 heißt `0s`.
public enum FCPXML {
    /// Gewählte FCPXML-Fassung (siehe BESCHLOSSEN.md).
    public static let fassung = "1.10"

    /// - Parameters:
    ///   - plan: die Schnittliste in Bildern.
    ///   - medienOrdner: Ordner der Clips am Schnitt-Rechner (z. B. `C:/Dreh/D13`). Ohne Angabe steht nur der
    ///     Dateiname da (Clips liegen neben der Schnitt-Datei). Resolve 21 verknüpft aber nur Clips mit absolutem
    ///     Pfad und nur bei „Quellclips automatisch importieren“ (Auftrag RX1); die Mappe entsteht am iPhone und kennt
    ///     den Ordner am PC nicht, darum setzt `pc/resolve_importieren.py` den Pfad ein. Resolve liest `marker`
    ///     nicht aus FCPXML; derselbe Helfer setzt sie aus dieser Datei.
    public static func text(_ plan: Schnittplan, medienOrdner: String? = nil) -> String {
        let rate = plan.bildrate
        func zeit(_ bilder: Int) -> String { FCPXML.zeit(bilder, bildrate: rate) }

        var asset: [String: String] = [:]
        for (index, clip) in plan.clips.enumerated() {
            asset[clip.dateiname] = "r\(index + 2)"
        }

        var z: [String] = []
        z.append(#"<?xml version="1.0" encoding="UTF-8"?>"#)
        z.append("<!DOCTYPE fcpxml>")
        z.append(#"<fcpxml version="\#(fassung)">"#)
        z.append("    <resources>")
        var format = #"        <format id="r1""#
        if let name = formatName(breite: plan.breite, hoehe: plan.hoehe, bildrate: rate) {
            format += #" name="\#(name)""#
        }
        format += #" frameDuration="1/\#(rate)s" width="\#(plan.breite)" height="\#(plan.hoehe)"/>"#
        z.append(format)
        for clip in plan.clips {
            z.append(#"        <asset id="\#(asset[clip.dateiname]!)" name="\#(maskiert(clip.name))" start="0s" duration="\#(zeit(clip.dauerBilder))" hasVideo="1" format="r1" hasAudio="1" videoSources="1" audioSources="1" audioChannels="2" audioRate="48000">"#)
            z.append(#"            <media-rep kind="original-media" src="\#(maskiert(quelle(clip.dateiname, medienOrdner: medienOrdner)))"/>"#)
            z.append("        </asset>")
        }
        z.append("    </resources>")
        z.append("    <library>")
        z.append(#"        <event name="\#(maskiert(plan.name))">"#)

        // Clips im Ereignis: nur die mit Markern, deren Stelle im Clip liegt.
        for clip in plan.clips {
            let eigene = plan.marker
                .filter { $0.ort == .clip && $0.clip == clip.dateiname }
                .sorted { ($0.bildImClip, $0.name) < ($1.bildImClip, $1.name) }
            guard !eigene.isEmpty else { continue }
            z.append(#"            <asset-clip ref="\#(asset[clip.dateiname]!)" name="\#(maskiert(clip.name))" start="0s" duration="\#(zeit(clip.dauerBilder))" format="r1" tcFormat="NDF">"#)
            for marker in eigene {
                z.append("                " + markerZeile(marker, bildrate: rate))
            }
            z.append("            </asset-clip>")
        }

        z.append(#"            <project name="\#(maskiert(plan.name))">"#)
        z.append(#"                <sequence format="r1" duration="\#(zeit(plan.dauerBilder))" tcStart="0s" tcFormat="NDF" audioLayout="stereo" audioRate="48k">"#)
        z.append("                    <spine>")
        for stueck in plan.stuecke where stueck.spur == 1 {
            let kopf = #"<asset-clip ref="\#(asset[stueck.clip]!)" offset="\#(zeit(stueck.platz))" name="\#(maskiert(stueck.name))" start="\#(zeit(stueck.quelleVon))" duration="\#(zeit(stueck.laenge))" format="r1" tcFormat="NDF""#
            let marker = plan.sichtbareMarker(stueck: stueck.nummer)
            let darueber = plan.darueber(stueck.nummer)
            if marker.isEmpty && darueber.isEmpty && !stueck.stumm {
                z.append("                        " + kopf + "/>")
            } else {
                z.append("                        " + kopf + ">")
                if stueck.stumm {
                    z.append("                            " + stummZeile)
                }
                // Höhere Spuren: verbundene Clips. Ihr `offset` zählt in der Zeit des Clips darunter (nicht der
                // Timeline): gleicher Platz auf der Timeline heißt offset = start des Stücks auf Spur 1.
                for oben in darueber {
                    let obenKopf = #"<asset-clip ref="\#(asset[oben.clip]!)" lane="\#(oben.spur - 1)" offset="\#(zeit(stueck.quelleVon))" name="\#(maskiert(oben.name))" start="\#(zeit(oben.quelleVon))" duration="\#(zeit(oben.laenge))" format="r1" tcFormat="NDF""#
                    let obenMarker = plan.sichtbareMarker(stueck: oben.nummer)
                    if obenMarker.isEmpty && !oben.stumm {
                        z.append("                            " + obenKopf + "/>")
                        continue
                    }
                    z.append("                            " + obenKopf + ">")
                    if oben.stumm {
                        z.append("                                " + stummZeile)
                    }
                    for eintrag in obenMarker {
                        z.append("                                " + markerZeile(eintrag, bildrate: rate))
                    }
                    z.append("                            </asset-clip>")
                }
                for eintrag in marker {
                    z.append("                            " + markerZeile(eintrag, bildrate: rate))
                }
                z.append("                        </asset-clip>")
            }
        }
        z.append("                    </spine>")
        z.append("                </sequence>")
        z.append("            </project>")
        z.append("        </event>")
        z.append("    </library>")
        z.append("</fcpxml>")
        return z.joined(separator: "\n") + "\n"
    }

    /// Ton eines Stücks aus: Lautstärke −96 dB (in Final Cut und Resolve die unterste Stufe).
    static let stummZeile = #"<adjust-volume amount="-96dB"/>"#

    /// Eine Zeit in ganzen Bildern als FCPXML-Bruch: `75/25s`; 0 als `0s`.
    public static func zeit(_ bilder: Int, bildrate: Int) -> String {
        bilder == 0 ? "0s" : "\(bilder)/\(bildrate)s"
    }

    /// Marker im Clip: Stelle im Clip, Dauer ein Bild, Name als `value`, die Art als Notiz.
    /// „Fehlt“ ist ein offener Aufgaben-Marker (`completed="0"`).
    static func markerZeile(_ marker: GeplanterMarker, bildrate: Int) -> String {
        var zeile = #"<marker start="\#(zeit(marker.bildImClip, bildrate: bildrate))" duration="1/\#(bildrate)s" value="\#(maskiert(marker.name))""#
        if marker.art == .fehlt {
            zeile += #" completed="0""#
        }
        zeile += #" note="\#(maskiert(marker.art.anzeige))"/>"#
        return zeile
    }

    /// Name der Format-Angabe, wie Final Cut sie schreibt; nil für Größen ohne festen Namen.
    static func formatName(breite: Int, hoehe: Int, bildrate: Int) -> String? {
        switch (breite, hoehe) {
        case (1920, 1080): return "FFVideoFormat1080p\(bildrate)"
        case (1280, 720): return "FFVideoFormat720p\(bildrate)"
        case (3840, 2160): return "FFVideoFormat3840x2160p\(bildrate)"
        default: return nil
        }
    }

    /// Adresse der Clip-Datei: `file:///C:/Ordner/Name.mov` oder ohne Ordner nur der Name (relativ zur Schnitt-Datei).
    static func quelle(_ dateiname: String, medienOrdner: String?) -> String {
        let name = kodiert(dateiname)
        guard var ordner = medienOrdner, !ordner.isEmpty else { return name }
        ordner = ordner.replacingOccurrences(of: "\\", with: "/")
        if !ordner.hasSuffix("/") { ordner += "/" }
        let pfad = kodiert(ordner)
        // Windows-Laufwerk (C:/…) braucht drei Schrägstriche, ein Pfad ab „/“ bekommt „file://“ davor.
        return pfad.hasPrefix("/") ? "file://" + pfad + name : "file:///" + pfad + name
    }

    static func kodiert(_ pfad: String) -> String {
        var erlaubt = CharacterSet.urlPathAllowed
        erlaubt.remove(charactersIn: "?#[]@!$&'()*+,;=")
        return pfad.addingPercentEncoding(withAllowedCharacters: erlaubt) ?? pfad
    }

    /// Text für ein XML-Attribut: & < > " ' werden ersetzt.
    static func maskiert(_ text: String) -> String {
        var ergebnis = ""
        for zeichen in text {
            switch zeichen {
            case "&": ergebnis += "&amp;"
            case "<": ergebnis += "&lt;"
            case ">": ergebnis += "&gt;"
            case "\"": ergebnis += "&quot;"
            case "'": ergebnis += "&apos;"
            default: ergebnis.append(zeichen)
            }
        }
        return ergebnis
    }
}
