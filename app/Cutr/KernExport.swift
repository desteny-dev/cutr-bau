// Die einzige Stelle, an der die App den Kern (`DrehKern`) für andere Module sichtbar macht.
// Wer `@testable import Cutr` schreibt (App-Tests, Bilder-Tests, Vorführung), sieht damit alle öffentlichen Kern-Typen,
// ohne `import DrehKern` in jeder Datei. Ohne Mac fiel das Fehlen erst im Bau auf (Bau 10, `FormatFarbe` in `WerteTests`).
@_exported import DrehKern
