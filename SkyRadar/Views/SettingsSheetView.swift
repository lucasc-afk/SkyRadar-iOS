import SwiftUI
import CoreLocation

struct SettingsSheetView: View {
    @ObservedObject var settings: AppSettingsStore
    let isKeepAliveActive: Bool
    let locationAuthStatus: CLAuthorizationStatus
    let onUnitsChanged: () -> Void
    let onClose: () -> Void

    private var locationStatusText: String {
        switch locationAuthStatus {
        case .authorizedAlways: return "定位權限：永遠（已就緒）"
        case .authorizedWhenInUse: return "定位權限：使用期間（請改為「永遠」）"
        case .denied, .restricted: return "定位權限：已拒絕（請至系統設定開啟）"
        default: return "定位權限：尚未授權"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Pure White Brand Header
            HStack {
                HStack(spacing: 10) {
                    SkyRadarBrandLogo(size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("SkyRadar 設定")
                            .font(.system(size: 15.5, weight: .heavy))
                            .foregroundColor(FR24Theme.textPrimary)
                        Text("單位、地圖圖示與 Live Activity 即時生效")
                            .font(.system(size: 10.5))
                            .foregroundColor(FR24Theme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
                Spacer()
                Button("重設單位") {
                    settings.resetUnitsToDefault()
                    onUnitsChanged()
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(FR24Theme.brandBlue)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(FR24Theme.skyBg)
                .clipShape(Capsule())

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

            ScrollView {
                VStack(spacing: 11) {
                    // 1. Map Marker Style
                    VStack(alignment: .leading, spacing: 9) {
                        Label("地圖圖示切換 (Map Marker Style)", systemImage: "airplane.circle.fill")
                            .font(.system(size: 12.5, weight: .heavy))
                            .foregroundColor(FR24Theme.textPrimary)

                        VStack(spacing: 6) {
                            ForEach(MapMarkerStyleOption.allCases) { style in
                                let active = settings.markerStyle == style
                                Button {
                                    settings.markerStyle = style
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: style.iconName)
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(active ? .white : FR24Theme.brandBlue)
                                            .frame(width: 28, height: 28)
                                            .background(active ? FR24Theme.brandBlue : FR24Theme.skyBg)
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                        Text(style.displayName)
                                            .font(.system(size: 12.5, weight: .bold))
                                            .foregroundColor(FR24Theme.textPrimary)
                                        Spacer()
                                        if active {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundColor(FR24Theme.brandBlue)
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(active ? FR24Theme.skyBg.opacity(0.55) : FR24Theme.background)
                                    .clipShape(RoundedRectangle(cornerRadius: 11))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11)
                                            .stroke(active ? FR24Theme.brandBlue.opacity(0.45) : FR24Theme.divider, lineWidth: 1)
                                    )
                                }
                            }
                        }
                    }
                    .padding(13)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))

                    // 2. Live Activity Background Refresh & Optional Keep-Alive (Default OFF)
                    VStack(alignment: .leading, spacing: 9) {
                        Label("Live Activity 即時更新設定", systemImage: "bolt.horizontal.circle.fill")
                            .font(.system(size: 12.5, weight: .heavy))
                            .foregroundColor(FR24Theme.textPrimary)

                        Toggle(isOn: Binding(
                            get: { settings.backgroundKeepAliveEnabled },
                            set: { newVal in
                                settings.backgroundKeepAliveEnabled = newVal
                                onUnitsChanged()
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text("背景持續更新（高耗電）")
                                        .font(.system(size: 13, weight: .heavy))
                                        .foregroundColor(FR24Theme.textPrimary)
                                    Text(settings.backgroundKeepAliveEnabled ? "已開啟" : "省電預設關閉")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundColor(settings.backgroundKeepAliveEnabled ? FR24Theme.amberText : FR24Theme.green)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(settings.backgroundKeepAliveEnabled ? FR24Theme.amberBg : FR24Theme.greenBg)
                                        .clipShape(Capsule())
                                }
                                Text("開啟並將 iPhone 定位權限設為「永遠」後，鎖定畫面會每 15～30 秒持續抓取最新真實高度與速度（即使手機放桌上不動也會更新），飛機落地後自動切換 Landed 並結束 Live Activity。")
                                    .font(.system(size: 10.5))
                                    .foregroundColor(FR24Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(FR24Theme.brandBlue)

                        Divider()

                        HStack(spacing: 8) {
                            Image(systemName: isKeepAliveActive ? "location.fill" : "location.slash")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(isKeepAliveActive ? FR24Theme.brandBlue : FR24Theme.textSecondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(isKeepAliveActive ? "背景定位保活運作中（狀態列應顯示藍色定位圖示）" : "背景定位未啟動（需開啟此開關並釘選航班）")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(isKeepAliveActive ? FR24Theme.brandBlue : FR24Theme.textPrimary)
                                Text(locationStatusText)
                                    .font(.system(size: 10))
                                    .foregroundColor(locationAuthStatus == .authorizedAlways ? FR24Theme.green : FR24Theme.amberText)
                            }
                        }
                    }
                    .padding(13)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))

                    // 3. Units Section
                    VStack(spacing: 8) {
                        segmentedRow(
                            icon: "arrow.up.and.down",
                            color: FR24Theme.brandBlue,
                            title: "高度單位",
                            options: AltitudeUnit.allCases,
                            selection: settings.altitude,
                            label: { $0.label },
                            onSelect: { settings.altitude = $0; onUnitsChanged() }
                        )

                        segmentedRow(
                            icon: "speedometer",
                            color: FR24Theme.brandSky,
                            title: "速度單位",
                            options: SpeedUnit.allCases,
                            selection: settings.speed,
                            label: { $0.label },
                            onSelect: { settings.speed = $0; onUnitsChanged() }
                        )

                        segmentedRow(
                            icon: "chart.line.uptrend.xyaxis",
                            color: FR24Theme.green,
                            title: "垂直速度",
                            options: VerticalSpeedUnit.allCases,
                            selection: settings.verticalSpeed,
                            label: { $0.label },
                            onSelect: { settings.verticalSpeed = $0; onUnitsChanged() }
                        )

                        segmentedRow(
                            icon: "ruler",
                            color: FR24Theme.brandBlue,
                            title: "距離單位",
                            options: DistanceUnit.allCases,
                            selection: settings.distance,
                            label: { $0.label },
                            onSelect: { settings.distance = $0; onUnitsChanged() }
                        )

                        segmentedRow(
                            icon: "thermometer.medium",
                            color: Color(hex: 0xD97706),
                            title: "溫度單位",
                            options: TemperatureUnit.allCases,
                            selection: settings.temperature,
                            label: { $0.label },
                            onSelect: { settings.temperature = $0; onUnitsChanged() }
                        )

                        segmentedRow(
                            icon: "clock.fill",
                            color: .purple,
                            title: "時間格式",
                            options: TimeFormatOption.allCases,
                            selection: settings.timeFormat,
                            label: { $0.label },
                            onSelect: { settings.timeFormat = $0; onUnitsChanged() }
                        )
                    }

                    // 4. Optional AeroDataBox API Key (Unlocks +4 to +7 day global schedules)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("進階未來班表 API（AeroDataBox）", systemImage: "calendar.badge.plus")
                                .font(.system(size: 12.5, weight: .heavy))
                                .foregroundColor(FR24Theme.textPrimary)
                            Spacer()
                            Text(settings.aeroDataBoxApiKey.trimmingCharacters(in: .whitespaces).isEmpty ? "選填" : "已設定")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(settings.aeroDataBoxApiKey.trimmingCharacters(in: .whitespaces).isEmpty ? FR24Theme.textSecondary : FR24Theme.green)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(settings.aeroDataBoxApiKey.trimmingCharacters(in: .whitespaces).isEmpty ? FR24Theme.surfaceSubtle : FR24Theme.greenBg)
                                .clipShape(Capsule())
                        }

                        Text("內建免費全球班表已涵蓋過去 2 天～未來 3 天（香港 HKG 免 Key 支援至 14 天）。若需查詢全球機場 4～7 天後班表，可填入免費 RapidAPI AeroDataBox 金鑰：")
                            .font(.system(size: 10.5))
                            .foregroundColor(FR24Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 6) {
                            SecureField("貼上 X-RapidAPI-Key（選填）", text: $settings.aeroDataBoxApiKey)
                                .font(.system(size: 11.5, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled(true)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(FR24Theme.background)
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(FR24Theme.divider, lineWidth: 1))

                            if !settings.aeroDataBoxApiKey.isEmpty {
                                Button {
                                    settings.aeroDataBoxApiKey = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(FR24Theme.textSecondary)
                                }
                            }
                        }
                    }
                    .padding(13)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))

                    // 5. Map Styles
                    VStack(alignment: .leading, spacing: 9) {
                        Label("雷達地圖樣式", systemImage: "map.fill")
                            .font(.system(size: 12.5, weight: .heavy))
                            .foregroundColor(FR24Theme.textPrimary)

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(MapStyleOption.allCases) { style in
                                let active = settings.mapStyle == style
                                Button {
                                    settings.mapStyle = style
                                } label: {
                                    Text(style.displayName)
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(active ? .white : FR24Theme.textPrimary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 9)
                                        .background(active ? FR24Theme.brandBlue : FR24Theme.background)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? FR24Theme.brandBlue : FR24Theme.divider, lineWidth: 1))
                                }
                            }
                        }
                    }
                    .padding(13)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))
                }
                .padding(12)
            }
            .background(FR24Theme.background)
        }
        .background(FR24Theme.background)
    }

    private func segmentedRow<T: Identifiable & Equatable>(
        icon: String,
        color: Color,
        title: String,
        options: [T],
        selection: T,
        label: @escaping (T) -> String,
        onSelect: @escaping (T) -> Void
    ) -> some View {
        HStack {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(color)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 12.5, weight: .heavy))
                    .foregroundColor(FR24Theme.textPrimary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            HStack(spacing: 3) {
                ForEach(options) { opt in
                    let active = opt == selection
                    Button {
                        onSelect(opt)
                    } label: {
                        Text(label(opt))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(active ? .white : FR24Theme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(active ? FR24Theme.brandBlue : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
            }
            .padding(3)
            .background(FR24Theme.background)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(FR24Theme.divider, lineWidth: 1))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))
    }
}
