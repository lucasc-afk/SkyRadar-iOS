import UIKit

/// Thread-safe cache for real transparent horizontal airline logos (Aviasales 100x40 + FlightAware 90p ICAO fallback).
/// Preserves original aspect ratio and fans out downloads to ALL concurrent aircraft views sharing the same airline.
final class AirlineLogoCache {
    static let shared = AirlineLogoCache()

    private let imageCache = NSCache<NSString, UIImage>()
    private var failedKeys = Set<String>()
    private var pendingCallbacks: [String: [(UIImage?) -> Void]] = [:]
    private let lock = NSLock()

    private init() {
        imageCache.countLimit = 260
    }

    struct AirlineIdentifiers {
        let iata: String?
        let icao: String?
        var cacheKey: String? {
            if let i = iata, !i.isEmpty { return "IATA:\(i)" }
            if let c = icao, !c.isEmpty { return "ICAO:\(c)" }
            return nil
        }
    }

    func identifiers(for aircraft: Aircraft) -> AirlineIdentifiers {
        var iata: String? = nil
        if let fIata = aircraft.fr24Iata, fIata.count >= 2 {
            let p2 = String(fIata.prefix(2)).uppercased()
            if p2.allSatisfy({ $0.isLetter || $0.isNumber }) {
                iata = p2
            }
        }
        let cs = aircraft.cleanCallsign
        if iata == nil {
            iata = GeoUtils.callsignToAirlineIata(cs)
        }
        var icao: String? = nil
        if cs.count >= 4 {
            let p3 = String(cs.prefix(3))
            let rest = cs.dropFirst(3)
            if p3.allSatisfy({ $0.isLetter }) && rest.first?.isNumber == true {
                icao = p3
            }
        }
        return AirlineIdentifiers(iata: iata, icao: icao)
    }

    func cachedLogo(for aircraft: Aircraft) -> UIImage? {
        let ids = identifiers(for: aircraft)
        guard let key = ids.cacheKey else { return nil }
        return imageCache.object(forKey: key as NSString)
    }

    func fetchLogoIfNeeded(for aircraft: Aircraft, completion: @escaping (UIImage?) -> Void) {
        let ids = identifiers(for: aircraft)
        guard let key = ids.cacheKey else {
            completion(nil)
            return
        }

        if let cached = imageCache.object(forKey: key as NSString) {
            completion(cached)
            return
        }

        lock.lock()
        if failedKeys.contains(key) {
            lock.unlock()
            completion(nil)
            return
        }
        if pendingCallbacks[key] != nil {
            pendingCallbacks[key]?.append(completion)
            lock.unlock()
            return
        }
        pendingCallbacks[key] = [completion]
        lock.unlock()

        // Build candidate real transparent logo URLs:
        // 1. Aviasales 100x40 transparent horizontal wordmark/logo by IATA
        // 2. FlightAware 90p transparent horizontal logo by ICAO (covers regional & cargo carriers!)
        var candidates: [URL] = []
        if let iata = ids.iata, let u1 = URL(string: "https://pics.avs.io/100/40/\(iata).png") {
            candidates.append(u1)
        }
        if let icao = ids.icao, let u2 = URL(string: "https://www.flightaware.com/images/airline_logos/90p/\(icao).png") {
            candidates.append(u2)
        }

        fetchSequential(urls: candidates, index: 0, cacheKey: key)
    }

    private func fetchSequential(urls: [URL], index: Int, cacheKey: String) {
        guard index < urls.count else {
            finish(cacheKey: cacheKey, image: nil)
            return
        }
        var req = URLRequest(url: urls[index])
        req.timeoutInterval = 7
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X)", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: req) { [weak self] data, response, _ in
            guard let self else { return }
            let http = response as? HTTPURLResponse
            if http?.statusCode == 200,
               let data,
               data.count > 200,
               let img = UIImage(data: data),
               img.size.width >= 10,
               img.size.height >= 10 {
                self.finish(cacheKey: cacheKey, image: img)
            } else {
                self.fetchSequential(urls: urls, index: index + 1, cacheKey: cacheKey)
            }
        }.resume()
    }

    private func finish(cacheKey: String, image: UIImage?) {
        lock.lock()
        let callbacks = pendingCallbacks.removeValue(forKey: cacheKey) ?? []
        if let image {
            imageCache.setObject(image, forKey: cacheKey as NSString)
        } else {
            failedKeys.insert(cacheKey)
        }
        lock.unlock()

        DispatchQueue.main.async {
            for cb in callbacks {
                cb(image)
            }
        }
    }
}

/// Crisp CoreGraphics vector aircraft silhouettes modeled directly after Flightradar24's iconic top-down icons.
enum AircraftRenderer {
    private static var iconCache: [String: UIImage] = [:]

    static func fillColor(for ac: Aircraft, colorMode: ColorModeOption, isSelected: Bool) -> UIColor {
        if ac.isEmergency { return UIColor(red: 1.0, green: 0.18, blue: 0.33, alpha: 1) }
        if isSelected { return FR24Theme.uiRed }
        if ac.isMilitary { return FR24Theme.uiMilitary }
        if colorMode == .altitude {
            return GeoUtils.altitudeUIColor(altFt: ac.numericAltitudeFt)
        }
        return FR24Theme.uiYellow
    }

    static func strokeColor(for ac: Aircraft, isSelected: Bool) -> UIColor {
        if ac.isEmergency || isSelected { return .white }
        if ac.isMilitary { return UIColor(red: 0.03, green: 0.18, blue: 0.29, alpha: 1) }
        return UIColor(red: 0.18, green: 0.13, blue: 0.0, alpha: 0.92)
    }

    static func quantizedZoomScale(for spanDelta: Double) -> CGFloat {
        if spanDelta > 3.2 { return 0.70 }
        if spanDelta > 1.2 { return 0.84 }
        if spanDelta > 0.35 { return 0.95 }
        return 1.05
    }

    static func iconSize(for ac: Aircraft, isSelected: Bool, zoomScale: CGFloat) -> CGFloat {
        var base: CGFloat
        switch ac.aircraftClass {
        case .heavy: base = 31
        case .airliner: base = 26
        case .helicopter: base = 23
        case .light: base = 21
        }
        if isSelected { base += 6 }
        if ac.isEmergency { base += 4 }
        return (base * zoomScale).rounded()
    }

    static func aircraftImage(
        for ac: Aircraft,
        colorMode: ColorModeOption,
        isSelected: Bool,
        zoomScale: CGFloat = 1.0
    ) -> UIImage {
        let fill = fillColor(for: ac, colorMode: colorMode, isSelected: isSelected)
        let stroke = strokeColor(for: ac, isSelected: isSelected)
        let size = iconSize(for: ac, isSelected: isSelected, zoomScale: zoomScale)
        let key = "\(ac.aircraftClass.rawValue)-\(fill.description)-\(stroke.description)-\(Int(size))"
        if let cached = iconCache[key] { return cached }

        let canvas = CGSize(width: size + 6, height: size + 6)
        let renderer = UIGraphicsImageRenderer(size: canvas)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.saveGState()
            cg.translateBy(x: 3, y: 3)
            let scale = size / 36.0
            cg.scaleBy(x: scale, y: scale)
            cg.setShadow(offset: CGSize(width: 0, height: 1.4), blur: 2.2, color: UIColor.black.withAlphaComponent(0.42).cgColor)

            let path = silhouettePath(for: ac.aircraftClass)
            fill.setFill()
            stroke.setStroke()
            path.lineWidth = 1.35
            path.lineJoinStyle = .round
            path.fill()
            path.stroke()

            if ac.aircraftClass == .helicopter {
                let rotor = UIBezierPath()
                rotor.move(to: CGPoint(x: 6.5, y: 14.5))
                rotor.addLine(to: CGPoint(x: 29.5, y: 14.5))
                rotor.move(to: CGPoint(x: 18, y: 4))
                rotor.addLine(to: CGPoint(x: 18, y: 25))
                stroke.setStroke()
                rotor.lineWidth = 2.8
                rotor.lineCapStyle = .round
                rotor.stroke()
                fill.setStroke()
                rotor.lineWidth = 1.4
                rotor.stroke()
            } else if ac.aircraftClass == .heavy {
                let podL = UIBezierPath(roundedRect: CGRect(x: 11.2, y: 13.8, width: 2.2, height: 4.4), cornerRadius: 1.0)
                let podR = UIBezierPath(roundedRect: CGRect(x: 22.6, y: 13.8, width: 2.2, height: 4.4), cornerRadius: 1.0)
                fill.setFill()
                stroke.setStroke()
                podL.lineWidth = 0.9
                podR.lineWidth = 0.9
                podL.fill(); podL.stroke()
                podR.fill(); podR.stroke()
            }
            cg.restoreGState()
        }

        if iconCache.count > 300 { iconCache.removeAll() }
        iconCache[key] = img
        return img
    }

    private static func silhouettePath(for cls: AircraftClass) -> UIBezierPath {
        let p = UIBezierPath()
        switch cls {
        case .heavy:
            p.move(to: CGPoint(x: 18, y: 2.2))
            p.addLine(to: CGPoint(x: 20.1, y: 6.8))
            p.addLine(to: CGPoint(x: 20.1, y: 13.4))
            p.addLine(to: CGPoint(x: 33.4, y: 20.8))
            p.addLine(to: CGPoint(x: 32.8, y: 23.2))
            p.addLine(to: CGPoint(x: 20.1, y: 19.3))
            p.addLine(to: CGPoint(x: 20.1, y: 26.6))
            p.addLine(to: CGPoint(x: 25.7, y: 30.8))
            p.addLine(to: CGPoint(x: 24.8, y: 32.4))
            p.addLine(to: CGPoint(x: 18, y: 30.2))
            p.addLine(to: CGPoint(x: 11.2, y: 32.4))
            p.addLine(to: CGPoint(x: 10.3, y: 30.8))
            p.addLine(to: CGPoint(x: 15.9, y: 26.6))
            p.addLine(to: CGPoint(x: 15.9, y: 19.3))
            p.addLine(to: CGPoint(x: 3.2, y: 23.2))
            p.addLine(to: CGPoint(x: 2.6, y: 20.8))
            p.addLine(to: CGPoint(x: 15.9, y: 13.4))
            p.addLine(to: CGPoint(x: 15.9, y: 6.8))
            p.close()

        case .airliner:
            p.move(to: CGPoint(x: 18, y: 3.2))
            p.addLine(to: CGPoint(x: 19.7, y: 7.4))
            p.addLine(to: CGPoint(x: 19.7, y: 14.0))
            p.addLine(to: CGPoint(x: 31.3, y: 21.0))
            p.addLine(to: CGPoint(x: 30.6, y: 22.8))
            p.addLine(to: CGPoint(x: 19.7, y: 19.1))
            p.addLine(to: CGPoint(x: 19.7, y: 26.4))
            p.addLine(to: CGPoint(x: 24.4, y: 30.2))
            p.addLine(to: CGPoint(x: 23.6, y: 31.6))
            p.addLine(to: CGPoint(x: 18, y: 29.7))
            p.addLine(to: CGPoint(x: 12.4, y: 31.6))
            p.addLine(to: CGPoint(x: 11.6, y: 30.2))
            p.addLine(to: CGPoint(x: 16.3, y: 26.4))
            p.addLine(to: CGPoint(x: 16.3, y: 19.1))
            p.addLine(to: CGPoint(x: 5.4, y: 22.8))
            p.addLine(to: CGPoint(x: 4.7, y: 21.0))
            p.addLine(to: CGPoint(x: 16.3, y: 14.0))
            p.addLine(to: CGPoint(x: 16.3, y: 7.4))
            p.close()

        case .helicopter:
            p.move(to: CGPoint(x: 18, y: 6.5))
            p.addCurve(to: CGPoint(x: 19.3, y: 19.7), controlPoint1: CGPoint(x: 21.8, y: 7.5), controlPoint2: CGPoint(x: 21.5, y: 17.5))
            p.addLine(to: CGPoint(x: 19.2, y: 28.5))
            p.addLine(to: CGPoint(x: 22.6, y: 29.8))
            p.addLine(to: CGPoint(x: 22.6, y: 31.3))
            p.addLine(to: CGPoint(x: 18, y: 30.3))
            p.addLine(to: CGPoint(x: 13.4, y: 31.3))
            p.addLine(to: CGPoint(x: 13.4, y: 29.8))
            p.addLine(to: CGPoint(x: 16.8, y: 28.5))
            p.addLine(to: CGPoint(x: 16.7, y: 19.7))
            p.addCurve(to: CGPoint(x: 18, y: 6.5), controlPoint1: CGPoint(x: 14.5, y: 17.5), controlPoint2: CGPoint(x: 14.2, y: 7.5))
            p.close()

        case .light:
            p.move(to: CGPoint(x: 18, y: 5.0))
            p.addLine(to: CGPoint(x: 19.4, y: 8.5))
            p.addLine(to: CGPoint(x: 19.4, y: 13.8))
            p.addLine(to: CGPoint(x: 31.0, y: 14.2))
            p.addLine(to: CGPoint(x: 31.0, y: 17.5))
            p.addLine(to: CGPoint(x: 19.4, y: 17.7))
            p.addLine(to: CGPoint(x: 19.4, y: 26.2))
            p.addLine(to: CGPoint(x: 23.7, y: 28.4))
            p.addLine(to: CGPoint(x: 23.7, y: 30.1))
            p.addLine(to: CGPoint(x: 18, y: 28.9))
            p.addLine(to: CGPoint(x: 12.3, y: 30.1))
            p.addLine(to: CGPoint(x: 12.3, y: 28.4))
            p.addLine(to: CGPoint(x: 16.6, y: 26.2))
            p.addLine(to: CGPoint(x: 16.6, y: 17.7))
            p.addLine(to: CGPoint(x: 5.0, y: 17.5))
            p.addLine(to: CGPoint(x: 5.0, y: 14.2))
            p.addLine(to: CGPoint(x: 16.6, y: 13.8))
            p.addLine(to: CGPoint(x: 16.6, y: 8.5))
            p.close()
        }
        return p
    }
}
