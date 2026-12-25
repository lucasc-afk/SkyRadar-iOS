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
            // Clean Pure White Header
            HStack {
                HStack(spacing: 9) {
                    Image(systemName: "star.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(FR24Theme.yellow)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("追蹤收藏與雷達警戒")
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundColor(FR24Theme.textPrimary)
                        Text("收藏 \(vm.favorites.count) · 緊急 \(emergencies.count) · 軍機 \(military.count)")
                            .font(.system(size: 10.5))
                            .foregroundColor(FR24Theme.textSecondary)
                    }
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(FR24Theme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(FR24Theme.surfaceSubtle)
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(Color.white)
            .overlay(alignment: .bottom) {
                Rectangle().fill(FR24Theme.divider).frame(height: 1)
            }

            // 3-Tab Switcher
            HStack(spacing: 4) {
                tabPill(.favorites, title: "收藏 (\(vm.favorites.count))", activeBg: FR24Theme.brandBlue)
                tabPill(.alerts, title: "警戒 (\(emergencies.count + military.count))", activeBg: FR24Theme.red)
                tabPill(.spotlight, title: "熱門 (\(spotlight.count))", activeBg: FR24Theme.brandSky)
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
                            VStack(spacing: 7) {
                                Image(systemName: "star.slash")
                                    .font(.system(size: 26))
                                    .foregroundColor(FR24Theme.textSecondary.opacity(0.6))
                                Text("尚未收藏任何航班")
                                    .font(.system(size: 13.5, weight: .heavy))
                                    .foregroundColor(FR24Theme.textPrimary)
                                Text("點選地圖上的飛機後按下星號加入 Watchlist，即可在此一鍵定位或直接啟動 Live Activity。")
                                    .font(.system(size: 11.5))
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
                                favoriteRow(fav)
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

                        sectionHeader("軍機／政府專機 (dbFlags & 1 · 無遮蔽)", color: FR24Theme.brandSky)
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

    private func favoriteRow(_ fav: FavoriteFlight) -> some View {
        let live = vm.aircraftList.first(where: { $0.hex == fav.hex })
        let isPinned = vm.liveActivity.isPinned(fav.hex)
        let originCode = live?.fr24Origin ?? fav.originIata
        let destCode = live?.fr24Dest ?? fav.destIata

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Button {
                    if let live {
                        vm.selectAircraft(live, flyTo: true)
                        onClose()
                    } else {
                        Task {
                            if let fetched = await AviationAPIService.shared.fetchAircraftByHex(fav.hex) {
                                vm.selectAircraft(fetched, flyTo: true)
                                onClose()
                            }
                        }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text(live?.displayPrimaryIdent ?? fav.callsign)
                                .font(.system(size: 14, weight: .black, design: .monospaced))
                                .foregroundColor(FR24Theme.textPrimary)
                            if let t = live?.aircraftType ?? fav.aircraftType {
                                Text(t)
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(FR24Theme.background)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                    .foregroundColor(FR24Theme.textPrimary)
                            }
                            Text(live != nil ? "雷達範圍內" : "全球追蹤")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(live != nil ? FR24Theme.green : FR24Theme.brandSky)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(live != nil ? FR24Theme.greenBg : FR24Theme.skyBg)
                                .clipShape(Capsule())
                        }

                        if let o = originCode, let d = destCode, !o.isEmpty, !d.isEmpty {
                            Text("\(AirportLookup.cityAndCode(iata: o)) → \(AirportLookup.cityAndCode(iata: d))")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(FR24Theme.brandBlue)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }

                        Text("\(fav.airline ?? "Watchlist Aircraft") · \(fav.registration ?? fav.hex.uppercased())")
                            .font(.system(size: 10.5))
                            .foregroundColor(FR24Theme.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if let live {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(UnitFormatter.formatAltitudeShort(altFt: live.altBaroFt ?? live.altGeomFt, isGround: live.isOnGround, units: units))
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundColor(FR24Theme.textPrimary)
                        Text(UnitFormatter.formatSpeed(live.gsKt, units: units))
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundColor(FR24Theme.textSecondary)
                    }
                }
            }

            // 1-Tap Watchlist Actions: Live Activity, Local Notification Alert & Remove
            let hasAlert = vm.notifications.hasAlert(for: fav.hex)
            HStack(spacing: 6) {
                Button {
                    vm.toggleLiveActivityForFavorite(fav)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isPinned ? "pin.slash.fill" : "pin.fill")
                            .font(.system(size: 10.5, weight: .bold))
                        Text(isPinned ? "停止 Live" : "啟動 Live Activity")
                            .font(.system(size: 11, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundColor(isPinned ? .white : FR24Theme.brandBlue)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(isPinned ? FR24Theme.green : FR24Theme.skyBg)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }

                Button {
                    vm.toggleAlertsForFavorite(fav)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: hasAlert ? "bell.badge.fill" : "bell")
                            .font(.system(size: 11, weight: .bold))
                        Text(hasAlert ? "已提醒" : "提醒")
                            .font(.system(size: 10.5, weight: .bold))
                    }
                    .foregroundColor(hasAlert ? .white : Color(hex: 0x0D9488))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(hasAlert ? Color(hex: 0x0D9488) : Color(hex: 0xCCFBF1))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }

                Button {
                    vm.removeFavorite(hex: fav.hex)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(FR24Theme.red)
                        .frame(width: 34, height: 30)
                        .background(FR24Theme.redBg)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }
            }
        }
        .padding(12)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(isPinned ? FR24Theme.green.opacity(0.5) : FR24Theme.divider, lineWidth: 1))
    }

    private func tabPill(_ target: Tab, title: String, activeBg: Color) -> some View {
        let active = tab == target
        return Button { tab = target } label: {
            Text(title)
                .font(.system(size: 11, weight: .heavy))
                .foregroundColor(active ? .white : FR24Theme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7.5)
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
        let isPinned = vm.liveActivity.isPinned(ac.hex)
        return HStack(spacing: 8) {
            Button {
                vm.selectAircraft(ac, flyTo: true)
                onClose()
            } label: {
                VStack(alignment: .leading, spacing: 2.5) {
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
                    }

                    if let o = ac.fr24Origin, let d = ac.fr24Dest, !o.isEmpty, !d.isEmpty {
                        Text("\(AirportLookup.cityAndCode(iata: o)) → \(AirportLookup.cityAndCode(iata: d))")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(FR24Theme.brandBlue)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }

                    Text(highlightRed ? (ac.emergencyBannerText ?? "EMERGENCY") : (ac.ownOp ?? ac.desc ?? ac.registration ?? ac.hex.uppercased()))
                        .font(.system(size: 10.5))
                        .foregroundColor(highlightRed ? FR24Theme.red : FR24Theme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(UnitFormatter.formatAltitudeShort(altFt: ac.altBaroFt ?? ac.altGeomFt, isGround: ac.isOnGround, units: units))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(FR24Theme.textPrimary)
                Text(UnitFormatter.formatSpeed(ac.gsKt, units: units))
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundColor(FR24Theme.textSecondary)
            }

            Button {
                vm.toggleLiveActivity(for: ac)
            } label: {
                Image(systemName: isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(isPinned ? .white : FR24Theme.brandBlue)
                    .frame(width: 32, height: 32)
                    .background(isPinned ? FR24Theme.green : FR24Theme.skyBg)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
            }
        }
        .padding(11)
        .background(highlightRed ? FR24Theme.redBg : Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(highlightRed ? FR24Theme.red.opacity(0.4) : FR24Theme.divider, lineWidth: 1))
    }
}
