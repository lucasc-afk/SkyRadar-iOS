import SwiftUI

struct SettingsSheetView: View {
    @ObservedObject var settings: AppSettingsStore
    let onUnitsChanged: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Deep Charcoal Header
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 17))
                        .foregroundColor(FR24Theme.yellow)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("單位與顯示設定 (Settings)")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundColor(FR24Theme.yellow)
                        Text("即時套用至全 App、圖表、機場看板與 Live Activity")
                            .font(.system(size: 10.5))
                            .foregroundColor(Color.white.opacity(0.8))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
                Spacer()
                Button("預設") {
                    settings.resetUnitsToDefault()
                    onUnitsChanged()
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
                VStack(spacing: 9) {
                    segmentedRow(
                        icon: "arrow.up.and.down",
                        color: FR24Theme.amberText,
                        title: "高度單位",
                        options: AltitudeUnit.allCases,
                        selection: settings.altitude,
                        label: { $0.label },
                        onSelect: { settings.altitude = $0; onUnitsChanged() }
                    )

                    segmentedRow(
                        icon: "speedometer",
                        color: FR24Theme.sky,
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
                        color: FR24Theme.blue,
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

                    VStack(alignment: .leading, spacing: 9) {
                        Label("雷達地圖樣式", systemImage: "square.3.layers.3d.top.filled")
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
                    }
                    .padding(12)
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
                            .foregroundColor(active ? FR24Theme.yellow : FR24Theme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(active ? FR24Theme.charcoal : Color.clear)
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
