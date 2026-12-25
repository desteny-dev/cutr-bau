import DrehKern
import Foundation
import UIKit

/// Bilder statt Aufnahmen für den Katalog: Ausschnitte des freien Katalog-Fotos (`schneeflocke.jpg`). Sie gehen denselben Weg wie die
/// Bilder aus den Dateien (`FilmBilder`), nur sind sie sofort da.
enum KatalogBilder {
    private static let ausschnitte = [
        CGRect(x: 0.30, y: 0.22, width: 0.45, height: 0.45), CGRect(x: 0, y: 0, width: 0.6, height: 0.6),
        CGRect(x: 0.4, y: 0.4, width: 0.6, height: 0.6),
    ]

    /// So viele verschiedene Bilder gibt es.
    static var zahl: Int { ausschnitte.count }

    static let fotos: [FilmBildDaten] = {
        guard let adresse = Bundle.main.url(forResource: "schneeflocke", withExtension: "jpg"),
              let foto = UIImage(contentsOfFile: adresse.path)?.cgImage else { return [] }
        let breite = CGFloat(foto.width)
        let hoehe = CGFloat(foto.height)
        return ausschnitte.compactMap { teil in
            let flaeche = CGRect(x: teil.minX * breite, y: teil.minY * hoehe, width: teil.width * breite, height: teil.height * hoehe)
            return foto.cropping(to: flaeche.integral).map { FilmBildDaten(bild: $0) }
        }
    }()

    static func bilder(_ beispiel: @escaping @Sendable (SchnittBild) -> FilmBildDaten?) -> FilmBilder {
        FilmBilder(ordner: FileManager.default.temporaryDirectory, beispiel: beispiel)
    }

    /// Eine lange Aufnahme: alle paar Sekunden ein anderes Bild.
    static let aufnahme: FilmBilder = {
        let alle = fotos
        return bilder { bild in alle.isEmpty ? nil : alle[max(0, bild.ms) / 8_000 % alle.count] }
    }()
}
