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
            // Charcoal Header (#2A2C2E)
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal.decrease.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(FR24Theme.yellow)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("進階篩選與圖層（全解鎖）")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundColor(FR24Theme.yellow)
                        Text("顯示 \(filteredCount) / \(totalCount) 架即時航班")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundColor(Color.white.opacity(0.8))
                    }
                }
                Spacer()
                Button("重設") {
                    filters = FilterState()
                }
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.14))
                .clipShape(Capsule())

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

            ScrollView {
                VStack(spacing: 10) {
                    // Military Only
                    Toggle(isOn: $filters.militaryOnly) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("只看軍機／政府專機")
                                .font(.system(size: 13.5, weight: .heavy))
                                .foregroundColor(FR24Theme.textPrimary)
                            Text("篩選 dbFlags & 1 · 範圍內偵測到 \(militaryCount) 架")
                                .font(.system(size: 11))
                                .foregroundColor(FR24Theme.textSecondary)
                        }
                    }
                    .tint(FR24Theme.sky)
                    .padding(13)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))

                    // Aircraft Labels
                    Toggle(isOn: $filters.showLabels) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("飛機標籤顯示")
                                .font(.system(size: 13.5, weight: .heavy))
                                .foregroundColor(FR24Theme.textPrimary)
                            Text("在地圖上常駐顯示所有飛機的航班號與高度")
                                .font(.system(size: 11))
                                .foregroundColor(FR24Theme.textSecondary)
                        }
                    }
                    .tint(FR24Theme.charcoal)
                    .padding(13)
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
                                .foregroundColor(FR24Theme.amberText)
                        }
                        Slider(value: $filters.minAltitudeFt, in: 0...filters.maxAltitudeFt, step: 1000)
                            .tint(FR24Theme.charcoal)
                        Slider(value: $filters.maxAltitudeFt, in: filters.minAltitudeFt...50000, step: 1000)
                            .tint(FR24Theme.charcoal)
                    }
                    .padding(13)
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
                                .foregroundColor(FR24Theme.sky)
                        }
                        Slider(value: $filters.minSpeedKt, in: 0...filters.maxSpeedKt, step: 20)
                            .tint(FR24Theme.sky)
                        Slider(value: $filters.maxSpeedKt, in: filters.minSpeedKt...700, step: 20)
                            .tint(FR24Theme.sky)
                    }
                    .padding(13)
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
                                Button {
                                    settings.mapStyle = style
                                } label: {
                                    Text(style.displayName)
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(settings.mapStyle == style ? FR24Theme.yellow : FR24Theme.textPrimary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 9)
                                        .background(settings.mapStyle == style ? FR24Theme.charcoal : FR24Theme.background)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(FR24Theme.divider, lineWidth: 1))
                                }
                            }
                        }

                        Text("機身圖示配色")
                            .font(.system(size: 12.5, weight: .heavy))
                            .foregroundColor(FR24Theme.textPrimary)
                            .padding(.top, 4)

                        HStack(spacing: 8) {
                            Button {
                                settings.colorMode = .fr24Yellow
                            } label: {
                                Text("FR24 經典黃色")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(FR24Theme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(settings.colorMode == .fr24Yellow ? FR24Theme.yellow : FR24Theme.background)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(FR24Theme.divider, lineWidth: 1))
                            }
                            Button {
                                settings.colorMode = .altitude
                            } label: {
                                Text("依高度漸層色階")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(settings.colorMode == .altitude ? .white : FR24Theme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(settings.colorMode == .altitude ? FR24Theme.sky : FR24Theme.background)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(FR24Theme.divider, lineWidth: 1))
                            }
                        }

                        LinearGradient(
                            colors: [Color(hex: 0xF8FAFC), Color(hex: 0xFFD100), Color(hex: 0x22C55E), Color(hex: 0x06B6D4), Color(hex: 0x3B82F6), Color(hex: 0x8B5CF6), Color(hex: 0xEC4899)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(height: 8)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(FR24Theme.divider, lineWidth: 0.7))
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
}
