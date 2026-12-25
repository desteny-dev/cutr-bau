@preconcurrency import AVFoundation
@preconcurrency import CoreMedia
import Foundation
import DrehKern

/// Auftrag KE: Übersetzt zwischen den Kamera-Geräten des iPhones und den Kern-Werten (`KameraFaehigkeiten`, `KameraEinstellung`).
/// Was angeboten wird und was sich anpasst, rechnet nur der Kern (`KameraRegel`); hier wird gelesen, gesetzt und zurückgelesen.
/// Alles hier läuft auf der Warteschlange der Sitzung (`EchteKamera`); jeder Wert wird vor dem Setzen in die Grenzen des Geräts
/// geklemmt, weil AVFoundation sonst eine Ausnahme wirft (und die App beendet).
enum KameraGeraete {

    /// Ein Gerät einer Seite: eine einzelne Linse oder (Auftrag KB) der Verbund, der sie zu einer zusammensetzt.
    struct Eintrag {
        let linse: KameraLinse
        let geraet: AVCaptureDevice
        /// Was die Anzeige bei Zoom 1 dieses Geräts sagt; nil = der Kern rechnet es aus dem Sichtfeld.
        var faktor: Double?
        var verbund: [KameraLinse]?
    }

    /// Die Linsen einer Seite, weit vor eng, danach der Verbund. Vorn die bisherige Wahl (zuerst der quadratische Sensor ab
    /// iPhone 17), hinten Ultraweitwinkel, Weitwinkel und Tele, soweit es sie gibt.
    static func linsen(_ seite: KameraSeite) -> [Eintrag] {
        switch seite {
        case .vorn:
            let geraet = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            return geraet.map { [Eintrag(linse: .vorn, geraet: $0)] } ?? []
        case .hinten:
            let arten: [(AVCaptureDevice.DeviceType, KameraLinse)] = [
                (.builtInUltraWideCamera, .ultraweit), (.builtInWideAngleCamera, .weit), (.builtInTelephotoCamera, .tele),
            ]
            let suche = AVCaptureDevice.DiscoverySession(
                deviceTypes: arten.map { $0.0 }, mediaType: .video, position: .back)
            var liste: [Eintrag] = []
            for (art, linse) in arten {
                if let geraet = suche.devices.first(where: { $0.deviceType == art }) {
                    liste.append(Eintrag(linse: linse, geraet: geraet))
                }
            }
            if liste.isEmpty, let weit = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) {
                liste.append(Eintrag(linse: .weit, geraet: weit))
            }
            guard let (verbund, faktoren) = verbundHinten(arten) else { return liste }
            // Dieselben Zahlen für die einzelnen Linsen: So zeigt „von Hand“ (dann läuft eine einzelne) genau denselben Zoom an.
            for i in liste.indices { liste[i].faktor = faktoren[liste[i].linse] }
            return liste + [verbund]
        }
    }

    /// Apples zusammengesetzte Kamera (wechselt die Linse unsichtbar, auch während der Aufnahme) und was die Anzeige bei jeder
    /// ihrer Linsen sagt; nil = dieses iPhone hat keine. Zuerst die mit den meisten Linsen.
    private static func verbundHinten(
        _ arten: [(AVCaptureDevice.DeviceType, KameraLinse)]) -> (Eintrag, [KameraLinse: Double])? {
        let suche = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera], mediaType: .video, position: .back)
        guard let geraet = suche.devices.max(by: { $0.constituentDevices.count < $1.constituentDevices.count }) else { return nil }
        let teile = geraet.constituentDevices.compactMap { teil in arten.first { $0.0 == teil.deviceType }?.1 }
        // Eine Schwelle je Linsenwechsel, in derselben Reihenfolge wie die Linsen.
        let schwellen = [1.0] + geraet.virtualDeviceSwitchOverVideoZoomFactors.map { $0.doubleValue }
        let mal = Double(geraet.displayVideoZoomFactorMultiplier)
        guard teile.count > 1, teile.count == geraet.constituentDevices.count, schwellen.count == teile.count, mal > 0 else {
            Protokoll.schreib("kamera", "\(geraet.localizedName): Linsen passen nicht zusammen, ohne Verbund (\(teile.count) Linsen, Schwellen \(schwellen), mal \(mal))")
            return nil
        }
        var faktoren: [KameraLinse: Double] = [:]
        for (linse, schwelle) in zip(teile, schwellen) { faktoren[linse] = mal * schwelle }
        return (Eintrag(linse: .weit, geraet: geraet, faktor: mal, verbund: teile), faktoren)
    }

    /// Welche Linse der Verbund nimmt, wechselt er nur beim Zoomen, Tippen und Umstellen, nie von selbst mitten im Bild (so
    /// hält es Apple auch bei Film-Aufnahmen). Gerät muss gesperrt sein.
    static func linsenRuhig(_ geraet: AVCaptureDevice) {
        guard geraet.isVirtualDevice, geraet.activePrimaryConstituentDeviceSwitchingBehavior != .unsupported else { return }
        geraet.setPrimaryConstituentDeviceSwitchingBehavior(
            .restricted, restrictedSwitchingBehaviorConditions: [.videoZoomChanged, .focusModeChanged, .exposureModeChanged])
    }

    /// Zoom innerhalb einer Linse höchstens so weit (darüber wird das Bild nur noch weich).
    static let zoomGrenze = 10.0

    /// Was eine Linse kann, aus ihren Formaten (Reihenfolge wie im Gerät, damit `formatIndex` passt).
    static func faehigkeit(_ e: Eintrag, engste: Double?) -> LinsenFaehigkeit {
        let geraet = e.geraet
        let formate = geraet.formats.map { formatFaehigkeit($0) }
        var grenze = zoomGrenze
        if e.verbund != nil, let faktor = e.faktor, let engste { grenze = KameraRegel.zoomHoechstens(engste: engste) / faktor }
        let zoom = min(Double(geraet.maxAvailableVideoZoomFactor), Double(geraet.activeFormat.videoMaxZoomFactor), grenze)
        return LinsenFaehigkeit(
            linse: e.linse, sichtfeldGrad: Double(geraet.activeFormat.videoFieldOfView), zoomBis: max(1, zoom), formate: formate,
            belichtungVonHand: geraet.isExposureModeSupported(.custom),
            weissVonHand: geraet.isLockingWhiteBalanceWithCustomDeviceGainsSupported,
            fokusVonHand: geraet.isLockingFocusWithCustomLensPositionSupported,
            faktor: e.faktor, verbund: e.verbund)
    }

    static func formatFaehigkeit(_ f: AVCaptureDevice.Format) -> FormatFaehigkeit {
        let groesse = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
        let raten = f.videoSupportedFrameRateRanges.map { BildrateBereich(von: $0.minFrameRate, bis: $0.maxFrameRate) }
        var farben: [KameraFarbe] = []
        for raum in f.supportedColorSpaces {
            if let art = farbe(raum), !farben.contains(art) { farben.append(art) }
        }
        var stabi: [KameraStabilisierung] = []
        for art in KameraStabilisierung.allCases where f.isVideoStabilizationModeSupported(modus(art)) {
            stabi.append(art)
        }
        if !stabi.contains(.aus) { stabi.insert(.aus, at: 0) }
        return FormatFaehigkeit(
            breite: Int(groesse.width), hoehe: Int(groesse.height), raten: raten, ausschnitt: kannAusschnitt(f),
            farben: farben.isEmpty ? [.sdr] : farben, stabilisierung: stabi,
            isoVon: Double(f.minISO), isoBis: Double(f.maxISO),
            verschlussVonS: sekunden(f.minExposureDuration), verschlussBisS: sekunden(f.maxExposureDuration))
    }

    static func kannAusschnitt(_ format: AVCaptureDevice.Format) -> Bool {
        let kann = format.supportedDynamicAspectRatios
        return kann.contains(.ratio16x9) && kann.contains(.ratio9x16)
    }

    /// Die Codecs, die die Film-Ausgabe gerade anbietet (ProRes nur mit passendem Format; danach neu lesen).
    static func codecs(_ ausgabe: AVCaptureMovieFileOutput) -> [KameraCodec] {
        var liste: [KameraCodec] = []
        let da = ausgabe.availableVideoCodecTypes
        if da.contains(.hevc) { liste.append(.hevc) }
        if da.contains(.h264) { liste.append(.h264) }
        if proRes(da) != nil { liste.append(.prores) }
        return liste.isEmpty ? [.h264] : liste
    }

    private static func proRes(_ da: [AVVideoCodecType]) -> AVVideoCodecType? {
        [AVVideoCodecType.proRes422, .proRes422HQ, .proRes422LT].first { da.contains($0) }
    }

    // MARK: Übersetzen

    static func farbe(_ raum: AVCaptureColorSpace) -> KameraFarbe? {
        switch raum {
        case .sRGB, .P3_D65: return .sdr
        case .HLG_BT2020: return .hdr
        case .appleLog: return .log
        @unknown default: return nil
        }
    }

    /// Der Farbraum für eine Wahl, soweit das Format ihn kann (SDR: sRGB, sonst P3).
    static func farbraum(_ farbe: KameraFarbe, _ format: AVCaptureDevice.Format) -> AVCaptureColorSpace? {
        let kann = format.supportedColorSpaces
        switch farbe {
        case .sdr: return kann.contains(.sRGB) ? .sRGB : (kann.contains(.P3_D65) ? .P3_D65 : nil)
        case .hdr: return kann.contains(.HLG_BT2020) ? .HLG_BT2020 : nil
        case .log: return kann.contains(.appleLog) ? .appleLog : nil
        }
    }

    static func modus(_ art: KameraStabilisierung) -> AVCaptureVideoStabilizationMode {
        switch art {
        case .aus: return .off
        case .standard: return .standard
        case .kino: return .cinematic
        case .stark: return .cinematicExtended
        }
    }

    static func stabilisierung(_ modus: AVCaptureVideoStabilizationMode) -> KameraStabilisierung {
        switch modus {
        case .standard: return .standard
        case .cinematic: return .kino
        case .cinematicExtended: return .stark
        default: return .aus
        }
    }

    static func sekunden(_ zeit: CMTime) -> Double {
        let s = CMTimeGetSeconds(zeit)
        return s.isFinite ? s : 0
    }

    private static func zeit(_ sekunden: Double) -> CMTime {
        CMTime(seconds: sekunden, preferredTimescale: 1_000_000)
    }

    private static func klemmen<T: Comparable>(_ x: T, _ von: T, _ bis: T) -> T {
        min(max(x, von), max(von, bis))
    }

    // MARK: Setzen

    /// Format, Bildrate und Farbraum des Geräts (nur ohne laufende Aufnahme). Gerät muss gesperrt sein (`lockForConfiguration`).
    static func formatSetzen(_ geraet: AVCaptureDevice, format: AVCaptureDevice.Format, bildrate: Int, farbe: KameraFarbe) throws {
        let rate = Double(bildrate)
        guard format.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= rate && rate <= $0.maxFrameRate }) else {
            throw KameraFehlerMeldung.sonstiges("Das Format kann keine \(bildrate) Bilder/s.")
        }
        geraet.activeFormat = format
        if let raum = farbraum(farbe, format) { geraet.activeColorSpace = raum }
        // Nach dem Format: `activeFormat` setzt die Bilddauer zurück.
        let dauer = CMTime(value: 1, timescale: CMTimeScale(bildrate))
        geraet.activeVideoMinFrameDuration = dauer
        geraet.activeVideoMaxFrameDuration = dauer
        if geraet.isLowLightBoostSupported {
            geraet.automaticallyEnablesLowLightBoostWhenAvailable = false
        }
    }

    /// Stabilisierung und Codec der Film-Ausgabe (nach jedem Format- oder Linsenwechsel; die Verbindung ist dann neu).
    static func ausgabeSetzen(_ ausgabe: AVCaptureMovieFileOutput, codec: KameraCodec, stabilisierung: KameraStabilisierung) {
        guard let verbindung = ausgabe.connection(with: .video) else { return }
        if verbindung.isVideoStabilizationSupported {
            verbindung.preferredVideoStabilizationMode = modus(stabilisierung)
        }
        let da = ausgabe.availableVideoCodecTypes
        var typ: AVVideoCodecType?
        switch codec {
        case .hevc: typ = da.contains(.hevc) ? .hevc : nil
        case .h264: typ = da.contains(.h264) ? .h264 : nil
        case .prores: typ = proRes(da)
        }
        // Kann die Ausgabe den Codec nicht: HEVC, sonst H.264 (das Zurücklesen zeigt dann, was wirklich gilt).
        if typ == nil { typ = da.contains(.hevc) ? .hevc : (da.contains(.h264) ? .h264 : nil) }
        if let typ { ausgabe.setOutputSettings([AVVideoCodecKey: typ], for: verbindung) }
    }

    /// Zoom, Belichtung, Weißabgleich und Fokus (auch während der Aufnahme). Gerät muss gesperrt sein.
    /// - Parameters:
    ///   - zoom: der Zoom des Geräts zu dieser Einstellung (`KameraRegel.geraeteZoom`; im Verbund ist er nicht `e.zoom`).
    ///   - getippt: Fest heißt hier „auf die getippte Stelle regeln, dann halten“ (langes Drücken ins Bild).
    static func liveSetzen(_ geraet: AVCaptureDevice, _ e: KameraEinstellung, zoom: Double, felder: [KameraFeld],
                           getippt: Bool = false) {
        if felder.contains(.zoom) { zoomSetzen(geraet, auf: zoom, rate: nil) }
        if felder.contains(.belichtung) { belichtungSetzen(geraet, e, getippt: getippt) }
        if felder.contains(.weiss) { weissSetzen(geraet, e) }
        if felder.contains(.fokus) { fokusSetzen(geraet, e, getippt: getippt) }
    }

    /// Zoom des Geräts: sofort oder als weiche Fahrt, die das Gerät selbst Bild für Bild macht. Gerät muss gesperrt sein.
    /// - Parameter rate: Verdopplungen je Sekunde; nil = sofort.
    static func zoomSetzen(_ geraet: AVCaptureDevice, auf zoom: Double, rate: Double?) {
        let bis = min(geraet.maxAvailableVideoZoomFactor, geraet.activeFormat.videoMaxZoomFactor)
        let ziel = klemmen(CGFloat(zoom), geraet.minAvailableVideoZoomFactor, bis)
        if geraet.isRampingVideoZoom { geraet.cancelVideoZoomRamp() }
        if let rate {
            geraet.ramp(toVideoZoomFactor: ziel, withRate: Float(rate))
        } else {
            geraet.videoZoomFactor = ziel
        }
    }

    private static func belichtungSetzen(_ geraet: AVCaptureDevice, _ e: KameraEinstellung, getippt: Bool) {
        switch e.belichtung {
        case .auto, .fest:
            let modus: AVCaptureDevice.ExposureMode =
                e.belichtung == .auto ? .continuousAutoExposure : (getippt ? .autoExpose : .locked)
            if geraet.isExposureModeSupported(modus) { geraet.exposureMode = modus }
            let korrektur = klemmen(Float(e.korrektur), geraet.minExposureTargetBias, geraet.maxExposureTargetBias)
            geraet.setExposureTargetBias(korrektur, completionHandler: nil)
        case .hand:
            guard geraet.isExposureModeSupported(.custom) else { return }
            let format = geraet.activeFormat
            // Höchstens ein Bild lang (sonst sinkt die Bildrate) und in den Grenzen des Formats.
            let laengste = CMTimeMinimum(format.maxExposureDuration, geraet.activeVideoMaxFrameDuration)
            let dauer = CMTimeMaximum(format.minExposureDuration, CMTimeMinimum(zeit(e.verschlussS), laengste))
            let iso = klemmen(Float(e.iso), format.minISO, format.maxISO)
            geraet.setExposureTargetBias(0, completionHandler: nil)
            geraet.setExposureModeCustom(duration: dauer, iso: iso, completionHandler: nil)
        }
    }

    private static func weissSetzen(_ geraet: AVCaptureDevice, _ e: KameraEinstellung) {
        switch e.weiss {
        case .auto:
            if geraet.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { geraet.whiteBalanceMode = .continuousAutoWhiteBalance }
        case .fest:
            if geraet.isWhiteBalanceModeSupported(.locked) { geraet.whiteBalanceMode = .locked }
        case .hand:
            guard geraet.isLockingWhiteBalanceWithCustomDeviceGainsSupported else { return }
            let werte = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: Float(e.kelvin), tint: 0)
            var gains = geraet.deviceWhiteBalanceGains(for: werte)
            let grenze = geraet.maxWhiteBalanceGain
            gains.redGain = klemmen(gains.redGain, 1, grenze)
            gains.greenGain = klemmen(gains.greenGain, 1, grenze)
            gains.blueGain = klemmen(gains.blueGain, 1, grenze)
            geraet.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
        }
    }

    private static func fokusSetzen(_ geraet: AVCaptureDevice, _ e: KameraEinstellung, getippt: Bool) {
        switch e.fokus {
        case .auto:
            if geraet.isFocusModeSupported(.continuousAutoFocus) { geraet.focusMode = .continuousAutoFocus }
        case .fest:
            let modus: AVCaptureDevice.FocusMode = getippt ? .autoFocus : .locked
            if geraet.isFocusModeSupported(modus) { geraet.focusMode = modus }
        case .hand:
            guard geraet.isLockingFocusWithCustomLensPositionSupported else { return }
            geraet.setFocusModeLocked(lensPosition: klemmen(Float(e.fokusLage), 0, 1), completionHandler: nil)
        }
    }

    /// Die Stelle für Fokus und Belichtung (0…1 in Sensor-Lage; Mitte = 0,5/0,5). Gerät muss gesperrt sein.
    static func punktSetzen(_ geraet: AVCaptureDevice, _ punkt: CGPoint, belichtung: Bool) {
        let p = CGPoint(x: klemmen(punkt.x, 0, 1), y: klemmen(punkt.y, 0, 1))
        if geraet.isFocusPointOfInterestSupported { geraet.focusPointOfInterest = p }
        if belichtung, geraet.isExposurePointOfInterestSupported { geraet.exposurePointOfInterest = p }
    }

    // MARK: Zurücklesen

    /// Was das Gerät jetzt wirklich tut: die Einstellung mit den Werten aus Gerät und Ausgabe, dazu das Format für die Clips.
    /// Der Zoom steht hier nicht (`EchteKamera.mitZoom`): Er gehört zur Anzeige, nicht zum Gerät.
    static func ruecklesen(_ geraet: AVCaptureDevice, _ ausgabe: AVCaptureMovieFileOutput,
                           wunsch: KameraEinstellung) -> (einstellung: KameraEinstellung, format: KameraFormat) {
        var e = wunsch
        let groesse = CMVideoFormatDescriptionGetDimensions(geraet.activeFormat.formatDescription)
        let breite = Int(groesse.width)
        let hoehe = Int(groesse.height)
        let dauer = geraet.activeVideoMinFrameDuration
        if dauer.value > 0 { e.bildrate = Int((Double(dauer.timescale) / Double(dauer.value)).rounded()) }
        e.aufloesung = max(breite, hoehe)
        if let art = farbe(geraet.activeColorSpace) { e.farbe = art }
        var codec = KameraCodec.h264
        if let verbindung = ausgabe.connection(with: .video) {
            e.stabilisierung = stabilisierung(verbindung.preferredVideoStabilizationMode)
            let roh = ausgabe.outputSettings(for: verbindung)[AVVideoCodecKey] as? String
            switch roh.map({ AVVideoCodecType(rawValue: $0) }) {
            case .some(.hevc): codec = .hevc
            case .some(.h264): codec = .h264
            case .some(.proRes422), .some(.proRes422HQ), .some(.proRes422LT): codec = .prores
            default: codec = wunsch.codec
            }
        }
        e.codec = codec
        let format = KameraFormat(
            breite: breite, hoehe: hoehe, bildrate: e.bildrate, codec: codec.rawValue,
            istZiel: FormatWahl.istZiel(breite: breite, hoehe: hoehe, bildrate: e.bildrate, codec: codec.rawValue))
        return (e, format)
    }
}
