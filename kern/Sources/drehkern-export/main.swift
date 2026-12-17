// drehkern-export <schnittliste.json> <ordner> [--medien <clip-ordner>]
// Liest eine Schnittliste und schreibt in <ordner>: schnitt.fcpxml und erwartet.json.
// --medien: Ordner der Clips am Schnitt-Rechner (absolute Adresse in der FCPXML); ohne: nur der Dateiname.
//
// drehkern-export --uebergabe <eingabe.json> <ziel> [--clips <clip-ordner>]
// Liest eine Übergabe-Eingabe (Plan, Drehs mit Ereignissen, Clips, Transkripte; siehe `UebergabeEingabe`) und schreibt
// die Mappe <ziel>/Dreh_<Kürzel>_<Tag>/: <Kürzel>.fcpxml, erwartet.json, LIESMICH.txt, wort/<Clip>.json.
// --clips: Ordner, aus dem die Clips in die Mappe kopiert werden (am PC; die App verschiebt sie).
// --geraet <B|C|…>: statt der Mappe der Regie den Ordner dieser Kamera (gleicher Name, eigene Clips, geraet.json).
import DrehKern
import Foundation

func beenden(_ text: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(code)
}

func wert(nach schalter: String, in argumente: inout [String]) -> String? {
    guard let stelle = argumente.firstIndex(of: schalter) else { return nil }
    guard stelle + 1 < argumente.count else { beenden("\(schalter) braucht einen Ordner", code: 2) }
    let wert = argumente[stelle + 1]
    argumente.removeSubrange(stelle...(stelle + 1))
    return wert
}

func dateiGroesse(_ datei: URL) throws -> Int64 {
    Int64(try datei.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
}

/// Clips, die weder im Clip-Ordner noch schon im Ordner der Mappe liegen (FP3 M5): die Übergabe lässt sie aus und nennt sie.
func fehlendeClips(_ namen: [String], clipOrdner: String?, ordner: URL) -> Set<String> {
    guard let clipOrdner else { return [] }
    let dateien = FileManager.default
    let quellen = URL(fileURLWithPath: clipOrdner)
    return Set(namen.filter { name in
        !dateien.fileExists(atPath: quellen.appendingPathComponent(name).path)
            && !dateien.fileExists(atPath: ordner.appendingPathComponent(name).path)
    })
}

/// Kopiert einen Clip in die Mappe. Liegt unter dem Namen schon eine andere Datei, bricht die Übergabe mit ihrem
/// Namen ab, statt sie zu ersetzen (eine gleich große oder kleinere, also dieselbe oder nicht fertig kopierte Datei aus
/// einem früheren Lauf, wird ersetzt, FP3 G5).
func clipKopieren(_ name: String, von clipOrdner: String, nach ordner: URL) throws {
    let dateien = FileManager.default
    let quelle = URL(fileURLWithPath: clipOrdner).appendingPathComponent(name)
    let ziel = ordner.appendingPathComponent(name)
    // Liegt der Clip schon in der Mappe und nicht mehr im Clip-Ordner (früherer Lauf), bleibt er dort.
    if !dateien.fileExists(atPath: quelle.path), dateien.fileExists(atPath: ziel.path) { return }
    if dateien.fileExists(atPath: ziel.path) {
        let bytesQuelle = try dateiGroesse(quelle)
        let bytesZiel = try dateiGroesse(ziel)
        try Uebergabe.pruefeErsetzen(name: name, bytesQuelle: bytesQuelle, bytesZiel: bytesZiel)
        try dateien.removeItem(at: ziel)
    }
    try dateien.copyItem(at: quelle, to: ziel)
}

func geraeteOrdner(_ eingabe: UebergabeEingabe, _ zielPfad: String, buchstabe: String, clips clipOrdner: String?) throws {
    guard let gesucht = KameraBuchstabe(rawValue: buchstabe),
          let clip = eingabe.clips.first(where: { Clipname(text: $0.dateiname)?.geraet == gesucht })
    else { beenden("Kein Clip von Gerät \(buchstabe)", code: 1) }
    var geraet = try GeraeteOrdner.fuer(eingabe, geraetId: clip.geraetId)
    let ordner = URL(fileURLWithPath: zielPfad, isDirectory: true).appendingPathComponent(geraet.ordner, isDirectory: true)
    let fehlend = fehlendeClips(geraet.clips, clipOrdner: clipOrdner, ordner: ordner)
    if !fehlend.isEmpty { geraet = try GeraeteOrdner.fuer(eingabe, geraetId: clip.geraetId, fehlendeDateien: fehlend) }
    let dateien = FileManager.default
    try dateien.createDirectory(at: ordner, withIntermediateDirectories: true)
    for datei in geraet.dateien {
        try datei.inhalt.write(to: ordner.appendingPathComponent(datei.pfad))
    }
    if let clipOrdner {
        for name in geraet.clips {
            try clipKopieren(name, von: clipOrdner, nach: ordner)
        }
    }
    print("Ordner von \(geraet.buchstabe.rawValue) → \(ordner.path)")
    print("\(geraet.clips.count) Clips: \(geraet.clips.joined(separator: ", "))")
    if !geraet.ausgelassen.isEmpty { print(AusgelasseneDatei.bericht(geraet.ausgelassen)) }
}

func uebergabe(_ eingabePfad: String, _ zielPfad: String, clips clipOrdner: String?, geraet: String?) throws {
    let eingabe = try Kodierung.lesen(UebergabeEingabe.self, aus: Data(contentsOf: URL(fileURLWithPath: eingabePfad)))
    if let geraet {
        try geraeteOrdner(eingabe, zielPfad, buchstabe: geraet, clips: clipOrdner)
        return
    }
    var mappe = try Uebergabe.mappe(eingabe)
    let ordner = URL(fileURLWithPath: zielPfad, isDirectory: true).appendingPathComponent(mappe.ordner, isDirectory: true)
    let fehlend = fehlendeClips(mappe.clips, clipOrdner: clipOrdner, ordner: ordner)
    if !fehlend.isEmpty { mappe = try Uebergabe.mappe(eingabe, fehlendeDateien: fehlend) }
    let dateien = FileManager.default
    for datei in mappe.dateien {
        let ziel = ordner.appendingPathComponent(datei.pfad)
        try dateien.createDirectory(at: ziel.deletingLastPathComponent(), withIntermediateDirectories: true)
        try datei.inhalt.write(to: ziel)
    }
    if let clipOrdner {
        for name in mappe.clips {
            try clipKopieren(name, von: clipOrdner, nach: ordner)
        }
    }
    print("Mappe → \(ordner.path)")
    print("\(mappe.teile) Teile · \(mappe.fehlendeTeile) fehlen · \(mappe.clips.count) Clips: \(mappe.clips.joined(separator: ", "))")
    if !mappe.ausgelassen.isEmpty { print(AusgelasseneDatei.bericht(mappe.ausgelassen)) }
}

var argumente = Array(CommandLine.arguments.dropFirst())

do {
    if argumente.contains("--uebergabe") {
        argumente.removeAll { $0 == "--uebergabe" }
        let clipOrdner = wert(nach: "--clips", in: &argumente)
        let geraet = wert(nach: "--geraet", in: &argumente)
        guard argumente.count == 2 else {
            beenden("Aufruf: drehkern-export --uebergabe <eingabe.json> <ziel> [--clips <clip-ordner>] [--geraet <B|C>]", code: 2)
        }
        try uebergabe(argumente[0], argumente[1], clips: clipOrdner, geraet: geraet)
        exit(0)
    }

    let medienOrdner = wert(nach: "--medien", in: &argumente)
    guard argumente.count == 2 else {
        beenden("Aufruf: drehkern-export <schnittliste.json> <ordner> [--medien <clip-ordner>]", code: 2)
    }
    let eingabe = URL(fileURLWithPath: argumente[0])
    let ordner = URL(fileURLWithPath: argumente[1], isDirectory: true)
    let liste = try Kodierung.lesen(Schnittliste.self, aus: Data(contentsOf: eingabe))
    let ergebnis = try Export.dateien(liste, medienOrdner: medienOrdner)
    try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
    try Data(ergebnis.fcpxml.utf8).write(to: ordner.appendingPathComponent(Export.schnittDatei))
    try ergebnis.erwartet.write(to: ordner.appendingPathComponent(Export.erwartetDatei))
    let plan = try Schnittplan(liste)
    print("\(Export.schnittDatei) + \(Export.erwartetDatei) → \(ordner.path)")
    print("FCPXML \(FCPXML.fassung) · \(plan.bildrate) Bilder/s · \(plan.stuecke.count) Stücke · \(plan.marker.count) Marker · \(plan.dauerBilder) Bilder")
} catch let fehler as ExportFehler {
    beenden("Fehler: \(fehler)", code: 1)
} catch {
    beenden("Fehler: \(error)", code: 1)
}
