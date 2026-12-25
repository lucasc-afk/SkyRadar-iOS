import SwiftUI

struct MapControlsView: View {
    let mapStyle: MapStyleOption
    let colorMode: ColorModeOption
    let showLabels: Bool
    let isSyncing: Bool

    let onOpenSettings: () -> Void
    let onCycleMapStyle: () -> Void
    let onToggleColorMode: () -> Void
    let onToggleLabels: () -> Void
    let onLocateMe: () -> Void
    let onRecenterSyd: () -> Void
    let onRefresh: () -> Void

    var body: some View {
        VStack(spacing: 7) {
            controlBtn(icon: "gearshape.fill", label: "設定", iconColor: FR24Theme.charcoal, action: onOpenSettings)
            controlBtn(icon: "square.3.layers.3d.top.filled", label: mapStyle.shortName, iconColor: FR24Theme.amberText, action: onCycleMapStyle)

            Button(action: onToggleColorMode) {
                VStack(spacing: 2) {
                    Image(systemName: "paintpalette.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text(colorMode == .altitude ? "高度色" : "FR24黃")
                        .font(.system(size: 8.5, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundColor(colorMode == .altitude ? .white : FR24Theme.yellow)
                .frame(width: 42, height: 42)
                .background(colorMode == .altitude ? FR24Theme.sky : FR24Theme.charcoal)
                .clipShape(RoundedRectangle(cornerRadius: 13))
                .shadow(color: Color.black.opacity(0.18), radius: 5, y: 2)
            }

            Button(action: onToggleLabels) {
                VStack(spacing: 2) {
                    Image(systemName: "tag.fill")
                        .font(.system(size: 13, weight: .bold))
                    Text("標籤")
                        .font(.system(size: 8.5, weight: .heavy))
                }
                .foregroundColor(FR24Theme.textPrimary)
                .frame(width: 42, height: 42)
                .background(showLabels ? FR24Theme.yellow : Color.white.opacity(0.96))
                .clipShape(RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(showLabels ? Color(hex: 0xEAB308) : FR24Theme.divider, lineWidth: 1))
                .shadow(color: Color.black.opacity(0.14), radius: 5, y: 2)
            }

            controlBtn(icon: "location.fill", label: "定位", iconColor: FR24Theme.blue, action: onLocateMe)
            controlBtn(icon: "safari.fill", label: "SYD", iconColor: FR24Theme.sky, action: onRecenterSyd)

            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(isSyncing ? FR24Theme.amberText : FR24Theme.charcoal)
                    .rotationEffect(.degrees(isSyncing ? 360 : 0))
                    .animation(isSyncing ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default, value: isSyncing)
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.96))
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(FR24Theme.divider, lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.14), radius: 5, y: 2)
            }
        }
    }

    private func controlBtn(icon: String, label: String, iconColor: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(iconColor)
                Text(label)
                    .font(.system(size: 8.5, weight: .heavy))
                    .foregroundColor(FR24Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 42, height: 42)
            .background(Color.white.opacity(0.96))
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(FR24Theme.divider, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.14), radius: 5, y: 2)
        }
    }
}
