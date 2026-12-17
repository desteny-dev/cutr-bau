// drehkern-messen <ordner> [--text <probetext.txt>] [--aus <tabelle.md>]
//
// Misst den Text-Abgleich und gibt eine Markdown-Tabelle aus:
// Anteil der Zeit mit richtiger Stelle (±1 Satz), erkannte und verpasste Neustarts, falsche Neustarts je 10 min.
//
// <ordner> enthält entweder Proben (*.probe, z. B. beispiele/stimme/) oder echte Durchgänge (T1):
// je Durchgang ein Ordner mit transkript.json (Clip-Zeit) und ereignisse.jsonl. Der Text kommt aus --text,
// sonst aus probetext_en.txt bzw. text.txt im Durchgang oder in <ordner>. Ohne erfundene Wahrheit misst
// das Programm gegen den Abgleich im Nachhinein (das steht dann unter der Tabelle).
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
let ausDatei = wert("--aus", &argumente)
guard argumente.count == 1 else {
    beenden("Aufruf: drehkern-messen <ordner> [--text <probetext.txt>] [--aus <tabelle.md>]", code: 2)
}

// Echte Pfade ohne Verknüpfungen: Der Durchlauf liefert unter macOS /private/var/…, der Aufruf /var/…; sonst passt der
// Vergleich in textLesen nicht und der Probetext wird nicht gefunden (Codemagic 10.12.).
let ordner = URL(fileURLWithPath: argumente[0], isDirectory: true).resolvingSymlinksInPath()

/// Alle Dateien unter `ordner`, sortiert.
func alleDateien(_ ordner: URL) -> [URL] {
    guard let liste = FileManager.default.enumerator(at: ordner, includingPropertiesForKeys: nil) else { return [] }
    return liste.compactMap { ($0 as? URL)?.resolvingSymlinksInPath() }.sorted { $0.path < $1.path }
}

func textLesen(fuer durchgang: URL, ordner: URL, textDatei: String?) throws -> String {
    let fm = FileManager.default
    if let t = textDatei { return try String(contentsOfFile: t, encoding: .utf8) }
    var stelle = durchgang
    while stelle.path.hasPrefix(ordner.path) {
        for name in ["probetext_en.txt", "text.txt"] {
            let datei = stelle.appendingPathComponent(name)
            if fm.fileExists(atPath: datei.path) { return try String(contentsOf: datei, encoding: .utf8) }
        }
        let hoeher = stelle.deletingLastPathComponent()
        if hoeher.path == stelle.path { break }
        stelle = hoeher
    }
    beenden("Kein Text für \(durchgang.lastPathComponent): --text <probetext.txt> angeben", code: 2)
}

do {
    let dateien = alleDateien(ordner)
    var proben: [Probe] = []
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
            let text = try textLesen(fuer: durchgang, ordner: ordner, textDatei: textDatei)
            proben.append(Messung.durchgang(name: durchgang.lastPathComponent, text: text,
                                            transkript: transkript, ereignisse: ereignisse))
        }
    }
    guard !proben.isEmpty else { beenden("Keine Proben (*.probe) und keine Durchgänge (transkript.json) in \(ordner.path)", code: 1) }
    let tabelle = Messung.tabelle(proben.map { Messung.messen($0) })
    print(tabelle)
    if let aus = ausDatei { try Data((tabelle + "\n").utf8).write(to: URL(fileURLWithPath: aus)) }
} catch {
    beenden("Fehler: \(error)", code: 1)
}
