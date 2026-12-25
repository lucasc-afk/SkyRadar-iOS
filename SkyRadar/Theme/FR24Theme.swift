import SwiftUI
import UIKit

/// Clean, minimalist Pure White / Aviation Sky-Blue Light Mode palette.
enum FR24Theme {
    // Primary Brand & Clean Light Chrome
    static let brandBlue = Color(hex: 0x1D4ED8)
    static let brandSky = Color(hex: 0x0284C7)
    static let brandNavy = Color(hex: 0x0F172A)
    static let headerBg = Color.white
    static let charcoal = Color(hex: 0x1E293B) // Kept as crisp slate accent where needed
    static let yellow = Color(hex: 0xF59E0B)   // Refined warm aviation amber/gold
    static let radarYellow = Color(hex: 0xFFD100)
    static let amberText = Color(hex: 0xB45309)

    // Pure White & Ultra-Clean Light Surfaces
    static let background = Color(hex: 0xF5F7FA)
    static let surfaceSubtle = Color(hex: 0xF1F5F9)
    static let card = Color.white
    static let textPrimary = Color(hex: 0x0F172A)
    static let textSecondary = Color(hex: 0x64748B)
    static let divider = Color(hex: 0xE2E8F0)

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
    static let uiCharcoal = UIColor(red: 15/255, green: 23/255, blue: 42/255, alpha: 1)
    static let uiBrandBlue = UIColor(red: 29/255, green: 78/255, blue: 216/255, alpha: 1)
    static let uiYellow = UIColor(red: 255/255, green: 209/255, blue: 0/255, alpha: 1)
    static let uiRed = UIColor(red: 239/255, green: 68/255, blue: 68/255, alpha: 1)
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

/// Reusable modern SkyRadar Brand Logo matching the new blue/white App Icon.
struct SkyRadarBrandLogo: View {
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x0B2545), Color(hex: 0x1D4ED8), Color(hex: 0x0284C7)],
                        startPoint: .bottomLeading,
                        endPoint: .topTrailing
                    )
                )
            Circle()
                .stroke(Color.white.opacity(0.28), lineWidth: max(0.8, size * 0.035))
                .padding(size * 0.14)
            Circle()
                .stroke(Color.white.opacity(0.18), lineWidth: max(0.7, size * 0.03))
                .padding(size * 0.30)
            Image(systemName: "airplane")
                .font(.system(size: size * 0.46, weight: .bold))
                .foregroundColor(.white)
                .rotationEffect(.degrees(-42))
        }
        .frame(width: size, height: size)
        .shadow(color: Color(hex: 0x1D4ED8).opacity(0.28), radius: 3, y: 1)
    }
}
