// swift-tools-version: 6.0
// DrehKern: alle Regeln und Rechnungen der App Slate. Nur Foundation, läuft auf iOS, macOS und Linux.
// drehkern-export: kleines Programm, das aus einer Schnittliste FCPXML und erwartet.json schreibt (für den PC-Ablauf).
// drehkern-messen: misst den Text-Abgleich an Proben (beispiele/stimme/) oder echten Aufnahmen (T1).
import PackageDescription

let package = Package(
    name: "DrehKern",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "DrehKern", targets: ["DrehKern"]),
        .executable(name: "drehkern-export", targets: ["drehkern-export"]),
        .executable(name: "drehkern-messen", targets: ["drehkern-messen"]),
    ],
    targets: [
        .target(name: "DrehKern"),
        .executableTarget(name: "drehkern-export", dependencies: ["DrehKern"]),
        .executableTarget(name: "drehkern-messen", dependencies: ["DrehKern"]),
        .testTarget(name: "DrehKernTests", dependencies: ["DrehKern"]),
    ]
)
