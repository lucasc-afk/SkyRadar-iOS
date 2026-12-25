import UIKit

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
            cg.setShadow(offset: CGSize(width: 0, height: 1.5), blur: 2.5, color: UIColor.black.withAlphaComponent(0.55).cgColor)

            let path = silhouettePath(for: ac.aircraftClass)
            fill.setFill()
            stroke.setStroke()
            path.lineWidth = 1.4
            path.lineJoinStyle = .round
            path.fill()
            path.stroke()

            if ac.aircraftClass == .helicopter {
                // Crossed main rotor blades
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
                // Wing engine pods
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
