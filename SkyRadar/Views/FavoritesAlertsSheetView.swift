import SwiftUI

struct FavoritesAlertsSheetView: View {
    @ObservedObject var vm: RadarViewModel
    let units: UnitSettingsSnapshot
    let onClose: () -> Void

    enum Tab: String { case favorites, alerts, spotlight }
    @State private var tab: Tab = .favorites

    private var emergencies: [Aircraft] { vm.aircraftList.filter { $0.isEmergency } }
    private var military: [Aircraft] { vm.aircraftList.filter { $0.isMilitary && !$0.isEmergency } }
    private var spotlight: [Aircraft] {
        vm.aircraftList
            .filter { $0.aircraftClass == .heavy || ($0.fr24Origin != nil && $0.fr24Dest != nil) }
            .sorted { a, b in
                let sa = (a.aircraftClass == .heavy ? 1000.0 : 0.0) + (a.gsKt ?? 0)
                let sb = (b.aircraftClass == .heavy ? 1000.0 : 0.0) + (b.gsKt ?? 0)
                return sa > sb
            }
            .prefix(15)
            .map { $0 }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Charcoal Header
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 16))
                        .foregroundColor(FR24Theme.yellow)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("我的收藏、警戒與焦點航班")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundColor(FR24Theme.yellow)
                        Text("收藏 \(vm.favorites.count) · 緊急 \(emergencies.count) · 軍機 \(military.count)")
                            .font(.system(size: 10.5))
                            .foregroundColor(Color.white.opacity(0.8))
                    }
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.14))
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(FR24Theme.charcoal)

            // 3-Tab Switcher
            HStack(spacing: 4) {
                tabPill(.favorites, title: "收藏 (\(vm.favorites.count))", activeBg: FR24Theme.charcoal, activeFg: FR24Theme.yellow)
                tabPill(.alerts, title: "警戒 (\(emergencies.count + military.count))", activeBg: FR24Theme.sky, activeFg: .white)
                tabPill(.spotlight, title: "熱門 (\(spotlight.count))", activeBg: Color(hex: 0xF59E0B), activeFg: .white)
            }
            .padding(4)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(FR24Theme.divider, lineWidth: 1))
            .padding(.horizontal, 12)
            .padding(.top, 10)

            ScrollView {
                VStack(spacing: 8) {
                    switch tab {
                    case .favorites:
                        if vm.favorites.isEmpty {
                            VStack(spacing: 6) {
                                Image(systemName: "star").font(.system(size: 24)).foregroundColor(.gray)
                                Text("尚未收藏任何航班或機身")
                                    .font(.system(size: 13, weight: .heavy))
                                    .foregroundColor(FR24Theme.textPrimary)
                                Text("點選地圖上任意飛機後，按下詳情卡右上角星號即可加入追蹤。")
                                    .font(.system(size: 11))
                                    .foregroundColor(FR24Theme.textSecondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(24)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))
                        } else {
                            ForEach(vm.favorites) { fav in
                                let live = vm.aircraftList.first(where: { $0.hex == fav.hex })
                                HStack {
                                    Button {
                                        if let live {
                                            vm.selectAircraft(live, flyTo: true)
                                            onClose()
                                        }
                                    } label: {
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 5) {
                                                Text(live?.displayPrimaryIdent ?? fav.callsign)
                                                    .font(.system(size: 13.5, weight: .black, design: .monospaced))
                                                    .foregroundColor(FR24Theme.textPrimary)
                                                if let t = fav.aircraftType {
                                                    Text(t)
                                                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                        .padding(.horizontal, 5)
                                                        .padding(.vertical, 1)
                                                        .background(FR24Theme.background)
                                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                                        .foregroundColor(FR24Theme.textPrimary)
                                                }
                                                Text(live != nil ? "雷達範圍內" : "範圍外")
                                                    .font(.system(size: 9, weight: .bold))
                                                    .foregroundColor(live != nil ? FR24Theme.green : FR24Theme.textSecondary)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(live != nil ? FR24Theme.greenBg : FR24Theme.background)
                                                    .clipShape(Capsule())
                                            }
                                            Text("\(fav.airline ?? "Saved Aircraft") · \(fav.registration ?? fav.hex.uppercased())")
                                                .font(.system(size: 10.5))
                                                .foregroundColor(FR24Theme.textSecondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                    if let live {
                                        VStack(alignment: .trailing, spacing: 1) {
                                            Text(UnitFormatter.formatAltitudeShort(altFt: live.altBaroFt ?? live.altGeomFt, isGround: live.isOnGround, units: units))
                                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                                .foregroundColor(FR24Theme.textPrimary)
                                            Text(UnitFormatter.formatSpeed(live.gsKt, units: units))
                                                .font(.system(size: 9.5, design: .monospaced))
                                                .foregroundColor(FR24Theme.textSecondary)
                                        }
                                    }
                                    Button {
                                        vm.removeFavorite(hex: fav.hex)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 13))
                                            .foregroundColor(FR24Theme.red)
                                            .padding(7)
                                            .background(FR24Theme.redBg)
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                }
                                .padding(11)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))
                            }
                        }

                    case .alerts:
                        sectionHeader("緊急應答機代碼 (SQUAWK 7700 / 7600 / 7500)", color: FR24Theme.red)
                        if emergencies.isEmpty {
                            emptyRow("目前雷達範圍內無緊急代碼航班（一切正常）。")
                        } else {
                            ForEach(emergencies) { ac in
                                aircraftRow(ac, highlightRed: true)
                            }
                        }

                        sectionHeader("軍機／政府專機 (dbFlags & 1 · 無遮蔽)", color: FR24Theme.sky)
                        if military.isEmpty {
                            emptyRow("目前範圍內未偵測到軍機／政府專機，可縮小地圖擴大搜尋半徑。")
                        } else {
                            ForEach(military) { ac in
                                aircraftRow(ac, highlightRed: false)
                            }
                        }

                    case .spotlight:
                        if spotlight.isEmpty {
                            emptyRow("目前範圍內無大型廣體或商業重點航班。")
                        } else {
                            ForEach(spotlight) { ac in
                                aircraftRow(ac, highlightRed: false)
                            }
                        }
                    }
                }
                .padding(12)
            }
            .background(FR24Theme.background)
        }
        .background(FR24Theme.background)
    }

    private func tabPill(_ target: Tab, title: String, activeBg: Color, activeFg: Color) -> some View {
        let active = tab == target
        return Button { tab = target } label: {
            Text(title)
                .font(.system(size: 11, weight: .heavy))
                .foregroundColor(active ? activeFg : FR24Theme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(active ? activeBg : .clear)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private func sectionHeader(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .heavy))
            .foregroundColor(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
    }

    private func emptyRow(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundColor(FR24Theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(FR24Theme.divider, lineWidth: 1))
    }

    private func aircraftRow(_ ac: Aircraft, highlightRed: Bool) -> some View {
        Button {
            vm.selectAircraft(ac, flyTo: true)
            onClose()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(ac.displayPrimaryIdent)
                            .font(.system(size: 13.5, weight: .black, design: .monospaced))
                            .foregroundColor(highlightRed ? FR24Theme.red : FR24Theme.textPrimary)
                        if let t = ac.aircraftType {
                            Text(t)
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(FR24Theme.background)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                .foregroundColor(FR24Theme.textPrimary)
                        }
                        if let o = ac.fr24Origin, let d = ac.fr24Dest {
                            Text("\(o) → \(d)")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundColor(FR24Theme.blue)
                        }
                    }
                    Text(highlightRed ? (ac.emergencyBannerText ?? "EMERGENCY") : (ac.ownOp ?? ac.desc ?? ac.registration ?? ac.hex.uppercased()))
                        .font(.system(size: 10.5))
                        .foregroundColor(highlightRed ? FR24Theme.red : FR24Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(UnitFormatter.formatAltitudeShort(altFt: ac.altBaroFt ?? ac.altGeomFt, isGround: ac.isOnGround, units: units))
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundColor(FR24Theme.textPrimary)
                    Text(UnitFormatter.formatSpeed(ac.gsKt, units: units))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundColor(FR24Theme.textSecondary)
                }
            }
            .padding(11)
            .background(highlightRed ? FR24Theme.redBg : Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(highlightRed ? FR24Theme.red.opacity(0.4) : FR24Theme.divider, lineWidth: 1))
        }
    }
}
