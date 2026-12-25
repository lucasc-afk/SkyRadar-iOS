import SwiftUI
import UIKit

enum FR24Theme {
    // Classic FR24 Signature Header & Bottom Nav Charcoal + Yellow
    static let charcoal = Color(hex: 0x2A2C2E)
    static let yellow = Color(hex: 0xFACC15)
    static let radarYellow = Color(hex: 0xFFD100)
    static let amberText = Color(hex: 0xB45309)

    // Classic Light Mode Surfaces & Typography
    static let background = Color(hex: 0xF4F5F7)
    static let card = Color.white
    static let textPrimary = Color(hex: 0x1E2022)
    static let textSecondary = Color(hex: 0x64748B)
    static let divider = Color(hex: 0xE5E7EB)

    // Semantic Status
    static let green = Color(hex: 0x16A34A)
    static let greenBg = Color(hex: 0xDCFCE7)
    static let amberBg = Color(hex: 0xFEF3C7)
    static let red = Color(hex: 0xDC2626)
    static let redBg = Color(hex: 0xFEE2E2)
    static let blue = Color(hex: 0x2563EB)
    static let sky = Color(hex: 0x0284C7)
    static let skyBg = Color(hex: 0xE0F2FE)

    // UIKit versions for MapKit rendering
    static let uiCharcoal = UIColor(red: 42/255, green: 44/255, blue: 46/255, alpha: 1)
    static let uiYellow = UIColor(red: 255/255, green: 209/255, blue: 0/255, alpha: 1)
    static let uiRed = UIColor(red: 255/255, green: 59/255, blue: 48/255, alpha: 1)
    static let uiMilitary = UIColor(red: 2/255, green: 132/255, blue: 199/255, alpha: 1)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
