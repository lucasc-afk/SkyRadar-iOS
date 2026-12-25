import UIKit

/// Thread-safe cache for real airline logos (pics.avs.io) with crisp color-coded monogram fallback.
final class AirlineLogoCache {
    static let shared = AirlineLogoCache()

    private let imageCache = NSCache<NSString, UIImage>()
    private let monogramCache = NSCache<NSString, UIImage>()
    private var failedCodes = Set<String>()
    private var inFlight = Set<String>()
    private let lock = NSLock()

    private init() {
        imageCache.countLimit = 220
        monogramCache.countLimit = 220
    }

    func airlineCode(for aircraft: Aircraft) -> String {
        if let iata = aircraft.fr24Iata, iata.count >= 2 {
            let prefix = String(iata.prefix(2)).uppercased()
            if prefix.allSatisfy({ $0.isLetter || $0.isNumber }) {
                return prefix
            }
        }
        if let mapped = GeoUtils.callsignToAirlineIata(aircraft.cleanCallsign) {
            return mapped
        }
        let cs = aircraft.cleanCallsign
        if cs.count >= 2 {
            return String(cs.prefix(2))
        }
        return "✈"
    }

    func cachedLogo(for code: String) -> UIImage? {
        let key = code.uppercased() as NSString
        return imageCache.object(forKey: key)
    }

    func fetchLogoIfNeeded(for code: String, completion: @escaping (UIImage?) -> Void) {
        let upper = code.uppercased()
        guard upper.count == 2, upper.allSatisfy({ $0.isLetter || $0.isNumber }) else {
            completion(nil)
            return
        }
        if let cached = imageCache.object(forKey: upper as NSString) {
            completion(cached)
            return
        }

        lock.lock()
        if failedCodes.contains(upper) || inFlight.contains(upper) {
            lock.unlock()
            return
        }
        inFlight.insert(upper)
        lock.unlock()

        guard let url = URL(string: "https://pics.avs.io/64/64/\(upper).png") else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7
        URLSession.shared.dataTask(with: req) { [weak self] data, response, _ in
            guard let self else { return }
            let http = response as? HTTPURLResponse
            let img: UIImage? = (http?.statusCode == 200 && data != nil) ? UIImage(data: data!) : nil

            self.lock.lock()
            self.inFlight.remove(upper)
            if let img {
                self.imageCache.setObject(img, forKey: upper as NSString)
            } else {
                self.failedCodes.insert(upper)
            }
            self.lock.unlock()

            if let img {
                DispatchQueue.main.async {
                    completion(img)
                }
            }
        }.resume()
    }

    func monogramImage(for code: String, isMilitary: Bool, isEmergency: Bool, size: CGFloat = 24) -> UIImage {
        let upper = code.uppercased()
        let cacheKey = "\(upper)-\(isMilitary)-\(isEmergency)-\(Int(size))" as NSString
        if let cached = monogramCache.object(forKey: cacheKey) {
            return cached
        }

        let bg: UIColor
        if isEmergency {
            bg = UIColor(red: 220/255, green: 38/255, blue: 38/255, alpha: 1)
        } else if isMilitary {
            bg = UIColor(red: 2/255, green: 132/255, blue: 199/255, alpha: 1)
        } else {
            bg = brandColor(for: upper)
        }

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let img = renderer.image { _ in
            let rect = CGRect(x: 0, y: 0, width: size, height: size)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: size * 0.28)
            bg.setFill()
            path.fill()

            let text = String(upper.prefix(2))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: size * 0.44, weight: .heavy),
                .foregroundColor: UIColor.white
            ]
            let textSize = (text as NSString).size(withAttributes: attrs)
            let drawRect = CGRect(
                x: (size - textSize.width) / 2,
                y: (size - textSize.height) / 2,
                width: textSize.width,
                height: textSize.height
            )
            (text as NSString).draw(in: drawRect, withAttributes: attrs)
        }
        monogramCache.setObject(img, forKey: cacheKey)
        return img
    }

    private func brandColor(for code: String) -> UIColor {
        switch code {
        case "QF": return UIColor(red: 228/255, green: 0/255, blue: 0/255, alpha: 1)
        case "JQ": return UIColor(red: 249/255, green: 115/255, blue: 22/255, alpha: 1)
        case "VA": return UIColor(red: 190/255, green: 18/255, blue: 60/255, alpha: 1)
        case "NZ": return UIColor(red: 15/255, green: 23/255, blue: 42/255, alpha: 1)
        case "SQ": return UIColor(red: 29/255, green: 52/255, blue: 115/255, alpha: 1)
        case "CX": return UIColor(red: 0/255, green: 101/255, blue: 100/255, alpha: 1)
        case "BR": return UIColor(red: 0/255, green: 122/255, blue: 61/255, alpha: 1)
        case "CI": return UIColor(red: 162/255, green: 28/255, blue: 116/255, alpha: 1)
        case "JX": return UIColor(red: 120/255, green: 90/255, blue: 60/255, alpha: 1)
        case "NH": return UIColor(red: 17/255, green: 34/255, blue: 130/255, alpha: 1)
        case "JL": return UIColor(red: 204/255, green: 0/255, blue: 0/255, alpha: 1)
        case "EK": return UIColor(red: 215/255, green: 25/255, blue: 32/255, alpha: 1)
        case "QR": return UIColor(red: 92/255, green: 6/255, blue: 50/255, alpha: 1)
        case "UA", "DL", "AA": return UIColor(red: 29/255, green: 78/255, blue: 216/255, alpha: 1)
        default:
            let palette: [UIColor] = [
                UIColor(red: 29/255, green: 78/255, blue: 216/255, alpha: 1),
                UIColor(red: 2/255, green: 132/255, blue: 199/255, alpha: 1),
                UIColor(red: 13/255, green: 148/255, blue: 136/255, alpha: 1),
                UIColor(red: 79/255, green: 70/255, blue: 229/255, alpha: 1),
                UIColor(red: 51/255, green: 65/255, blue: 85/255, alpha: 1)
            ]
            let hash = code.unicodeScalars.reduce(0) { $0 + Int($1.value) }
            return palette[hash % palette.count]
        }
    }
}

/// Crisp CoreGraphics vector aircraft silhouettes modeled after Flightradar24's top-down icons.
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
        return UIColor(red: 0.12, green: 0.09, blue: 0.0, alpha: 1)
    }

    static func iconSize(for ac: Aircraft, isSelected: Bool) -> CGFloat {
        var base: CGFloat
        switch ac.aircraftClass {
        case .heavy: base = 32
        case .airliner: base = 27
        case .helicopter: base = 24
        case .light: base = 22
        }
        if isSelected { base += 6 }
        if ac.isEmergency { base += 4 }
        return base
    }

    static func aircraftImage(for ac: Aircraft, colorMode: ColorModeOption, isSelected: Bool) -> UIImage {
        let fill = fillColor(for: ac, colorMode: colorMode, isSelected: isSelected)
        let stroke = strokeColor(for: ac, isSelected: isSelected)
        let size = iconSize(for: ac, isSelected: isSelected)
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
            cg.setShadow(offset: CGSize(width: 0, height: 1.5), blur: 2.5, color: UIColor.black.withAlphaComponent(0.45).cgColor)

            let path = silhouettePath(for: ac.aircraftClass)
            fill.setFill()
            stroke.setStroke()
            path.lineWidth = 1.4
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

        if iconCache.count > 240 { iconCache.removeAll() }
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
