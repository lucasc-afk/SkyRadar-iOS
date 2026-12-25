import SwiftUI

struct FilterSheetView: View {
    @Binding var filters: FilterState
    @ObservedObject var settings: AppSettingsStore
    let totalCount: Int
    let filteredCount: Int
    let militaryCount: Int
    let onClose: () -> Void

    var body: some View {
        let units = settings.snapshot
        VStack(spacing: 0) {
            // Pure White Minimalist Header
            HStack {
                HStack(spacing: 9) {
                    Image(systemName: "line.3.horizontal.decrease.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(FR24Theme.brandBlue)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("篩選與地圖顯示")
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundColor(FR24Theme.textPrimary)
                        Text("目前顯示 \(filteredCount) / \(totalCount) 架即時航班")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundColor(FR24Theme.textSecondary)
                    }
                }
                Spacer()
                Button("重設") {
                    filters = FilterState()
                }
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(FR24Theme.brandBlue)
                .padding(.horizontal, 10)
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
                    // Map Marker Style Switcher (Flightradar24-style)
                    VStack(alignment: .leading, spacing: 9) {
                        Text("地圖飛機圖示樣式")
                            .font(.system(size: 12.5, weight: .heavy))
                            .foregroundColor(FR24Theme.textPrimary)

                        HStack(spacing: 6) {
                            ForEach(MapMarkerStyleOption.allCases) { style in
                                let active = settings.markerStyle == style
                                Button {
                                    settings.markerStyle = style
                                } label: {
                                    VStack(spacing: 4) {
                                        Image(systemName: style.iconName)
                                            .font(.system(size: 15, weight: .bold))
                                        Text(style.shortName)
                                            .font(.system(size: 11, weight: .bold))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                    }
                                    .foregroundColor(active ? .white : FR24Theme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(active ? FR24Theme.brandBlue : FR24Theme.background)
                                    .clipShape(RoundedRectangle(cornerRadius: 11))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11)
                                            .stroke(active ? FR24Theme.brandBlue : FR24Theme.divider, lineWidth: 1)
                                    )
                                }
                            }
                        }
                        Text("可即時切換「飛機剪影」、「航空公司 Logo」或「Logo + 航班號 + 高度」。")
                            .font(.system(size: 10.5))
                            .foregroundColor(FR24Theme.textSecondary)
                    }
                    .padding(14)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))

                    // Quick Aircraft Type Filter Chips
                    VStack(alignment: .leading, spacing: 9) {
                        Text("快速機型篩選")
                            .font(.system(size: 12.5, weight: .heavy))
                            .foregroundColor(FR24Theme.textPrimary)

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                            ForEach(FilterState.aircraftTypePresets, id: \.id) { preset in
                                let active = filters.aircraftTypeFilter == preset.id
                                Button {
                                    filters.aircraftTypeFilter = preset.id
                                } label: {
                                    Text(preset.label)
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundColor(active ? .white : FR24Theme.textPrimary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(active ? FR24Theme.brandBlue : FR24Theme.background)
                                        .clipShape(RoundedRectangle(cornerRadius: 9))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 9)
                                                .stroke(active ? FR24Theme.brandBlue : FR24Theme.divider, lineWidth: 1)
                                        )
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))

                    // Military Only + Labels Toggles
                    VStack(spacing: 0) {
                        Toggle(isOn: $filters.militaryOnly) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("只看軍機／政府專機")
                                    .font(.system(size: 13, weight: .heavy))
                                    .foregroundColor(FR24Theme.textPrimary)
                                Text("範圍內偵測到 \(militaryCount) 架")
                                    .font(.system(size: 11))
                                    .foregroundColor(FR24Theme.textSecondary)
                            }
                        }
                        .tint(FR24Theme.brandBlue)
                        .padding(13)

                        Divider().padding(.leading, 13)

                        Toggle(isOn: $filters.showLabels) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("常駐顯示航班標籤")
                                    .font(.system(size: 13, weight: .heavy))
                                    .foregroundColor(FR24Theme.textPrimary)
                                Text("在地圖上顯示所有飛機的航班號與高度")
                                    .font(.system(size: 11))
                                    .foregroundColor(FR24Theme.textSecondary)
                            }
                        }
                        .tint(FR24Theme.brandBlue)
                        .padding(13)
                    }
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))

                    // Altitude Range
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("高度範圍 (\(units.altitude.rawValue))")
                                .font(.system(size: 12.5, weight: .heavy))
                                .foregroundColor(FR24Theme.textPrimary)
                            Spacer()
                            Text("\(UnitFormatter.convertAltitude(filters.minAltitudeFt, unit: units.altitude).formatted()) – \(UnitFormatter.convertAltitude(filters.maxAltitudeFt, unit: units.altitude).formatted()) \(units.altitude.rawValue)")
                                .font(.system(size: 12, weight: .heavy, design: .monospaced))
                                .foregroundColor(FR24Theme.brandBlue)
                        }
                        Slider(value: $filters.minAltitudeFt, in: 0...filters.maxAltitudeFt, step: 1000)
                            .tint(FR24Theme.brandBlue)
                        Slider(value: $filters.maxAltitudeFt, in: filters.minAltitudeFt...50000, step: 1000)
                            .tint(FR24Theme.brandBlue)
                    }
                    .padding(14)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))

                    // Speed Range
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("地速範圍 (\(units.speed.rawValue))")
                                .font(.system(size: 12.5, weight: .heavy))
                                .foregroundColor(FR24Theme.textPrimary)
                            Spacer()
                            Text("\(UnitFormatter.convertSpeed(filters.minSpeedKt, unit: units.speed)) – \(UnitFormatter.convertSpeed(filters.maxSpeedKt, unit: units.speed)) \(units.speed.rawValue)")
                                .font(.system(size: 12, weight: .heavy, design: .monospaced))
                                .foregroundColor(FR24Theme.brandSky)
                        }
                        Slider(value: $filters.minSpeedKt, in: 0...filters.maxSpeedKt, step: 20)
                            .tint(FR24Theme.brandSky)
                        Slider(value: $filters.maxSpeedKt, in: filters.minSpeedKt...700, step: 20)
                            .tint(FR24Theme.brandSky)
                    }
                    .padding(14)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))

                    // Map Styles & Color Mode
                    VStack(alignment: .leading, spacing: 10) {
                        Text("雷達底圖風格")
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

                        Text("剪影圖示配色")
                            .font(.system(size: 12.5, weight: .heavy))
                            .foregroundColor(FR24Theme.textPrimary)
                            .padding(.top, 4)

                        HStack(spacing: 8) {
                            Button {
                                settings.colorMode = .fr24Yellow
                            } label: {
                                Text("經典黃色")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(FR24Theme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(settings.colorMode == .fr24Yellow ? FR24Theme.radarYellow : FR24Theme.background)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(FR24Theme.divider, lineWidth: 1))
                            }
                            Button {
                                settings.colorMode = .altitude
                            } label: {
                                Text("依高度漸層")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(settings.colorMode == .altitude ? .white : FR24Theme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(settings.colorMode == .altitude ? FR24Theme.brandSky : FR24Theme.background)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(FR24Theme.divider, lineWidth: 1))
                            }
                        }

                        LinearGradient(
                            colors: [Color(hex: 0xE2E8F0), Color(hex: 0xFFD100), Color(hex: 0x22C55E), Color(hex: 0x06B6D4), Color(hex: 0x3B82F6), Color(hex: 0x8B5CF6), Color(hex: 0xEC4899)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(height: 8)
                        .clipShape(Capsule())
                    }
                    .padding(14)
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
}
