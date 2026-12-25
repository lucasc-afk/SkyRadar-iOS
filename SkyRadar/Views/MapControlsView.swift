import SwiftUI

struct MapControlsView: View {
    let mapStyle: MapStyleOption
    let markerStyle: MapMarkerStyleOption
    let colorMode: ColorModeOption
    let showLabels: Bool
    let isSyncing: Bool

    let onCycleMarkerStyle: () -> Void
    let onCycleMapStyle: () -> Void
    let onToggleColorMode: () -> Void
    let onToggleLabels: () -> Void
    let onLocateMe: () -> Void
    let onRecenterSyd: () -> Void
    let onRefresh: () -> Void

    var body: some View {
        VStack(spacing: 7) {
            // Quick Map Marker Style Switcher (飛機剪影 / 航司 Logo / 完整標籤)
            Button(action: onCycleMarkerStyle) {
                VStack(spacing: 2) {
                    Image(systemName: markerStyle.iconName)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(markerStyle == .silhouette ? FR24Theme.brandBlue : .white)
                    Text(markerStyle.shortName)
                        .font(.system(size: 8.5, weight: .heavy))
                        .foregroundColor(markerStyle == .silhouette ? FR24Theme.textPrimary : .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(width: 44, height: 44)
                .background(markerStyle == .silhouette ? Color.white.opacity(0.97) : FR24Theme.brandBlue)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(markerStyle == .silhouette ? FR24Theme.divider : FR24Theme.brandBlue, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.11), radius: 6, y: 2)
            }

            controlBtn(icon: "map.fill", label: mapStyle.shortName, iconColor: FR24Theme.brandSky, action: onCycleMapStyle)

            Button(action: onToggleColorMode) {
                VStack(spacing: 2) {
                    Image(systemName: "paintpalette.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text(colorMode == .altitude ? "高度色" : "經典黃")
                        .font(.system(size: 8.5, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundColor(colorMode == .altitude ? .white : FR24Theme.amberText)
                .frame(width: 44, height: 44)
                .background(colorMode == .altitude ? FR24Theme.brandSky : Color.white.opacity(0.97))
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(colorMode == .altitude ? FR24Theme.brandSky : FR24Theme.divider, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.11), radius: 6, y: 2)
            }

            Button(action: onToggleLabels) {
                VStack(spacing: 2) {
                    Image(systemName: "tag.fill")
                        .font(.system(size: 13, weight: .bold))
                    Text("標籤")
                        .font(.system(size: 8.5, weight: .heavy))
                }
                .foregroundColor(showLabels ? .white : FR24Theme.textPrimary)
                .frame(width: 44, height: 44)
                .background(showLabels ? FR24Theme.brandBlue : Color.white.opacity(0.97))
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(showLabels ? FR24Theme.brandBlue : FR24Theme.divider, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.11), radius: 6, y: 2)
            }

            controlBtn(icon: "location.fill", label: "定位", iconColor: FR24Theme.brandBlue, action: onLocateMe)
            controlBtn(icon: "safari.fill", label: "SYD", iconColor: FR24Theme.brandSky, action: onRecenterSyd)

            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(isSyncing ? FR24Theme.brandBlue : FR24Theme.textPrimary)
                    .rotationEffect(.degrees(isSyncing ? 360 : 0))
                    .animation(isSyncing ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default, value: isSyncing)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.97))
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(FR24Theme.divider, lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.11), radius: 6, y: 2)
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
            .frame(width: 44, height: 44)
            .background(Color.white.opacity(0.97))
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(FR24Theme.divider, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.11), radius: 6, y: 2)
        }
    }
}
