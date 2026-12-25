import SwiftUI

struct BottomTabBarView: View {
    let activeFiltersCount: Int
    let favoritesAndAlertsCount: Int
    let mapStyle: MapStyleOption

    let onRecenterRadar: () -> Void
    let onOpenFilters: () -> Void
    let onCycleMapStyle: () -> Void
    let onOpenFavoritesAlerts: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            navItem(icon: "dot.radiowaves.left.and.right", title: "雷達", isActive: true, badge: 0, action: onRecenterRadar)
            navItem(icon: "line.3.horizontal.decrease.circle", title: "篩選", isActive: false, badge: activeFiltersCount, action: onOpenFilters)
            navItem(icon: "map", title: mapStyle.shortName, isActive: false, badge: 0, action: onCycleMapStyle)
            navItem(icon: "star.fill", title: "收藏/警戒", isActive: false, badge: favoritesAndAlertsCount, iconTint: FR24Theme.yellow, action: onOpenFavoritesAlerts)
            navItem(icon: "gearshape.fill", title: "設定", isActive: false, badge: 0, action: onOpenSettings)
        }
        .padding(.top, 8)
        .padding(.bottom, 5)
        .background(Color.white.opacity(0.98).ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(FR24Theme.divider).frame(height: 0.8)
        }
        .shadow(color: Color.black.opacity(0.06), radius: 8, y: -2)
    }

    private func navItem(
        icon: String,
        title: String,
        isActive: Bool,
        badge: Int,
        iconTint: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(iconTint ?? (isActive ? FR24Theme.brandBlue : FR24Theme.textSecondary))
                        .frame(height: 20)

                    if badge > 0 {
                        Text("\(badge)")
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(FR24Theme.brandBlue)
                            .clipShape(Capsule())
                            .offset(x: 11, y: -5)
                    }
                }
                Text(title)
                    .font(.system(size: 9.5, weight: isActive ? .heavy : .semibold))
                    .foregroundColor(isActive ? FR24Theme.brandBlue : FR24Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
        }
    }
}
