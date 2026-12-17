import Foundation

// Kürzel für Dateinamen (FK3C, Befund FP3 M2): genau ein Weg dorthin, `FolgeFarbe.dateiKuerzel`.
// Ein Langvideo heißt `D13`, ein Short `D13S1` (so tragen Original und Short nie denselben Dateinamen).
// Wer Clips benennt (`vorbereiten` an die Kameras), die Mappe baut (`Uebergabe`) oder den Ordner einer Kamera
// (`GeraeteOrdner`), nimmt sein Kürzel von hier und nicht mehr aus `FolgeFarbe.kuerzel` (das ist nur die Anzeige).
// Die Rechnung selbst steht in `FolgeFarbe`; hier sind nur die Eingänge, die ein Video entgegennehmen.

extension UebergabeEingabe {
    /// Eingabe der Übergabe zu einem Video. Das Kürzel für die Dateinamen kommt aus `FolgeFarbe.dateiKuerzel`.
    /// Nil, wenn das Video keines hat (ohne Folge-Nummer oder mit unbekanntem Format).
    public init?(
        video: Video, formate: [Format], videos: [Video], plan: Plan, drehs: [DrehDaten], clips: [Clip],
        transkripte: [Transkript] = [], breite: Int = 1920, hoehe: Int = 1080
    ) {
        guard let kuerzel = FolgeFarbe.dateiKuerzel(von: video, formate: formate, videos: videos) else { return nil }
        self.init(
            videoKuerzel: kuerzel, plan: plan, drehs: drehs, clips: clips, transkripte: transkripte,
            breite: breite, hoehe: hoehe)
    }
}

extension GeraeteOrdner {
    /// Ordner einer Kamera zu einem Video. Das Kürzel für die Dateinamen kommt aus `FolgeFarbe.dateiKuerzel`
    /// (dasselbe wie in der Mappe der Regie); hat das Video keines: Fehler `kuerzelUngueltig`.
    public static func fuer(
        video: Video, formate: [Format], videos: [Video], drehs: [Dreh], clips: [Clip], geraetId: Kennung,
        zeitzone: TimeZone = Takt.standardZeitzone
    ) throws -> GeraeteOrdner {
        guard let kuerzel = FolgeFarbe.dateiKuerzel(von: video, formate: formate, videos: videos) else {
            throw ExportFehler.kuerzelUngueltig("")
        }
        return try fuer(
            videoKuerzel: kuerzel, drehs: drehs, clips: clips, geraetId: geraetId, zeitzone: zeitzone)
    }
}

extension DrehVorbereiten {
    /// Der Befehl `vorbereiten` für einen Dreh eines Videos. Das Kürzel für die Clip-Namen kommt aus
    /// `FolgeFarbe.dateiKuerzel`; nil, wenn das Video keines hat oder (nach der Namensregel) keines haben darf.
    public static func fuer(
        video: Video, formate: [Format], videos: [Video], drehNummer: Int, drehId: Kennung
    ) -> DrehVorbereiten? {
        guard let kuerzel = FolgeFarbe.dateiKuerzel(von: video, formate: formate, videos: videos) else { return nil }
        return DrehVorbereiten(videoKuerzel: kuerzel, drehNummer: drehNummer, drehId: drehId, videoArt: video.art)
    }
}
