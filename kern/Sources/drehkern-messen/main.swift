// drehkern-messen <ordner> [--text <probetext.txt>] [--texte <ordner mit probetext_<sprache>.txt>] [--aus <tabelle.md>]
//                 [--ohne-grenze] [--live]
//
// Misst den Text-Abgleich und gibt eine Markdown-Tabelle aus:
// Anteil der Zeit mit richtiger Stelle (±1 Satz), erkannte und verpasste Neustarts, falsche Neustarts je 10 min.
//
// <ordner> enthält entweder Proben (*.probe, z. B. beispiele/stimme/) oder echte Durchgänge (T1):
// je Durchgang ein Ordner mit transkript.json (Clip-Zeit) und ereignisse.jsonl. Der Text kommt aus --text,
// sonst aus probetext_<sprache>.txt (Sprache aus dem Transkript, z. B. probetext_de.txt), probetext_en.txt bzw. text.txt
// im Durchgang, in <ordner> oder in --texte. Ohne erfundene Wahrheit misst das Programm gegen den Abgleich im
// Nachhinein (das steht dann unter der Tabelle).
//
// E02: Steht im Durchgang eine messung.json mit "modus": "frei" oder "lang" (Sprechen ohne Text), gibt es keinen
// Text-Abgleich, nur die Sprech-Auswertung (Wörter je Minute, Pausen, unplausible Zeiten). Für "ablesen" (und
// Durchgänge ohne messung.json) kommen beide Tabellen.
//
// DA03: Proben mit Dreh-Art "dynamisch" messen die Erkennung danach (Takes und Prüf-Stücke, eigene Tabelle).
// --ohne-grenze: der Weg im Nachhinein ohne Speichergrenze (nur zum Vergleich von Speicher und Zeit).
// DA04: --live spielt jede Aufnahme Wort für Wort nach (Erkennung laufend): feste Takes gegen den End-Durchgang, Rechenzeit je Wort.
import DrehKern
import Foundation

func beenden(_ text: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(code)
}

func wert(_ schalter: String, _ argumente: inout [String]) -> String? {
    guard let i = argumente.firstIndex(of: schalter) else { return nil }
    guard i + 1 < argumente.count else { beenden("\(schalter) braucht einen Wert", code: 2) }
    let w = argumente[i + 1]
    argumente.removeSubrange(i...(i + 1))
    return w
}
var argumente = Array(CommandLine.arguments.dropFirst())
let textDatei = wert("--text", &argumente)
let texteOrdner = wert("--texte", &argumente)
let ausDatei = wert("--aus", &argumente)
var regeln = AbgleichRegeln.standard
if let i = argumente.firstIndex(of: "--ohne-grenze") {
    argumente.remove(at: i)
    regeln.wegGrenzeBytes = nil
}
var laufend = false
if let i = argumente.firstIndex(of: "--live") {
    argumente.remove(at: i)
    laufend = true
}
guard argumente.count == 1 else {
    beenden("Aufruf: drehkern-messen <ordner> [--text <probetext.txt>] [--texte <ordner>] [--aus <tabelle.md>] [--ohne-grenze] [--live]",
            code: 2)
}

// Echte Pfade ohne Verknüpfungen: Der Durchlauf liefert unter macOS /private/var/…, der Aufruf /var/…; sonst passt der
// Vergleich in textLesen nicht und der Probetext wird nicht gefunden (Codemagic 10.12.).
let ordner = URL(fileURLWithPath: argumente[0], isDirectory: true).resolvingSymlinksInPath()

/// Alle Dateien unter `ordner`, sortiert.
func alleDateien(_ ordner: URL) -> [URL] {
    guard let liste = FileManager.default.enumerator(at: ordner, includingPropertiesForKeys: nil) else { return [] }
    return liste.compactMap { ($0 as? URL)?.resolvingSymlinksInPath() }.sorted { $0.path < $1.path }
}

/// Die Art des Durchgangs aus messung.json („ablesen“, „frei“, „lang“); nil, wenn die Datei fehlt oder nichts sagt.
func modusLesen(_ durchgang: URL) -> String? {
    let datei = durchgang.appendingPathComponent("messung.json")
    guard let daten = try? Data(contentsOf: datei),
          let objekt = try? JSONSerialization.jsonObject(with: daten) as? [String: Any] else { return nil }
    return objekt["modus"] as? String
}

func textLesen(fuer durchgang: URL, ordner: URL, textDatei: String?, sprache: String) throws -> String {
    let fm = FileManager.default
    if let t = textDatei { return try String(contentsOfFile: t, encoding: .utf8) }
    let namen = ["probetext_\(ProbeSprache.aus(code: sprache)?.code ?? sprache).txt", "probetext_en.txt", "text.txt"]
    var stellen: [URL] = []
    var stelle = durchgang
    while stelle.path.hasPrefix(ordner.path) {
        stellen.append(stelle)
        let hoeher = stelle.deletingLastPathComponent()
        if hoeher.path == stelle.path { break }
        stelle = hoeher
    }
    if let t = texteOrdner { stellen.append(URL(fileURLWithPath: t, isDirectory: true)) }
    // Erst der Name der Sprache an allen Stellen, dann die allgemeinen Namen.
    for name in namen {
        for ort in stellen {
            let datei = ort.appendingPathComponent(name)
            if fm.fileExists(atPath: datei.path) { return try String(contentsOf: datei, encoding: .utf8) }
        }
    }
    beenden("Kein Text für \(durchgang.lastPathComponent): --text <probetext.txt> angeben", code: 2)
}

do {
    let dateien = alleDateien(ordner)
    var proben: [Probe] = []
    var sprechen: [Sprechauswertung.Zeile] = []
    for d in dateien where d.pathExtension == "probe" {
        proben.append(try Probe.lesen(Data(contentsOf: d)))
    }
    if proben.isEmpty {
        for d in dateien where d.lastPathComponent == "transkript.json" {
            let durchgang = d.deletingLastPathComponent()
            let transkript = try Kodierung.lesen(Transkript.self, aus: Data(contentsOf: d))
            let ereignisDatei = durchgang.appendingPathComponent("ereignisse.jsonl")
            var ereignisse: [Ereignis] = []
            if FileManager.default.fileExists(atPath: ereignisDatei.path) {
                ereignisse = try EreignisDatei.lesen(Data(contentsOf: ereignisDatei)).ereignisse
            }
            let name = durchgang.lastPathComponent
            sprechen.append(Sprechauswertung.Zeile(name: name, werte: Sprechauswertung.auswerten(transkript.woerter)))
            let modus = modusLesen(durchgang).flatMap { ProbeArt(rawValue: $0) }
            if let modus, !modus.mitText { continue }
            let text = try textLesen(fuer: durchgang, ordner: ordner, textDatei: textDatei, sprache: transkript.sprache)
            proben.append(Messung.durchgang(name: name, text: text, transkript: transkript, ereignisse: ereignisse))
        }
    }
    guard !proben.isEmpty || !sprechen.isEmpty else {
        beenden("Keine Proben (*.probe) und keine Durchgänge (transkript.json) in \(ordner.path)", code: 1)
    }
    var teile: [String] = []
    if laufend {
        teile.append(Messung.tabelleLaufend(proben.map { Messung.messenLaufend($0, regeln: regeln) }))
    } else if !proben.isEmpty {
        teile.append(Messung.tabelle(proben.map { Messung.messen($0, regeln: regeln) }))
    }
    if !sprechen.isEmpty { teile.append(Sprechauswertung.tabelle(sprechen)) }
    let tabelle = teile.joined(separator: "\n\n")
    print(tabelle)
    if let aus = ausDatei { try Data((tabelle + "\n").utf8).write(to: URL(fileURLWithPath: aus)) }
} catch {
    beenden("Fehler: \(error)", code: 1)
}
