import SwiftUI
import Charts

struct SpeedAltitudeChartView: View {
    let historicalTrack: [HistoricalTrackPoint]
    let liveTrail: [TrailPoint]
    let currentAltFt: Double
    let currentGsKt: Double
    let units: UnitSettingsSnapshot

    @State private var selectedIndex: Int? = nil

    private struct ChartSample: Identifiable {
        let id: Int
        let timestamp: Date
        let altValue: Double
        let speedValue: Double
        let normalizedSpeedOnAltScale: Double
    }

    private var samples: (items: [ChartSample], maxAlt: Double, maxSpd: Double) {
        var raw: [(Date, Double, Double)] = historicalTrack.map {
            ($0.timestamp, max(0, $0.altFt), max(0, $0.gsKt))
        }

        let lastHistTs = raw.last?.0 ?? .distantPast
        for pt in liveTrail where pt.timestamp.timeIntervalSince(lastHistTs) > 1.5 {
            raw.append((pt.timestamp, max(0, pt.altFt), max(0, pt.gsKt ?? currentGsKt)))
        }

        let now = Date()
        if raw.isEmpty || now.timeIntervalSince(raw.last!.0) > 3.0 {
            raw.append((now, max(0, currentAltFt), max(0, currentGsKt)))
        }

        if raw.count > 75 {
            let step = max(1, raw.count / 75)
            var reduced: [(Date, Double, Double)] = []
            for i in stride(from: 0, to: raw.count, by: step) {
                reduced.append(raw[i])
            }
            if let last = raw.last { reduced.append(last) }
            raw = reduced
        }

        let alts = raw.map { Double(UnitFormatter.convertAltitude($0.1, unit: units.altitude)) }
        let spds = raw.map { Double(UnitFormatter.convertSpeed($0.2, unit: units.speed)) }
        let maxAlt = max(units.altitude == .m ? 3000.0 : 10000.0, (alts.max() ?? 0) * 1.1)
        let maxSpd = max(units.speed == .kt ? 250.0 : 400.0, (spds.max() ?? 0) * 1.12)

        let items = raw.enumerated().map { idx, tuple in
            let aVal = Double(UnitFormatter.convertAltitude(tuple.1, unit: units.altitude))
            let sVal = Double(UnitFormatter.convertSpeed(tuple.2, unit: units.speed))
            let normS = (sVal / maxSpd) * maxAlt
            return ChartSample(
                id: idx,
                timestamp: tuple.0,
                altValue: aVal,
                speedValue: sVal,
                normalizedSpeedOnAltScale: normS
            )
        }
        return (items, maxAlt, maxSpd)
    }

    var body: some View {
        let data = samples
        let active = selectedIndex.flatMap { idx in data.items.indices.contains(idx) ? data.items[idx] : nil } ?? data.items.last

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("速度與高度曲線 (Speed & Altitude)", systemImage: "chart.xyaxis.line")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundColor(FR24Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer()
                Text("\(data.items.count) pts")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(FR24Theme.textSecondary)
            }

            if let active {
                HStack(spacing: 8) {
                    Text(UnitFormatter.formatTime(active.timestamp, units: units))
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(FR24Theme.textSecondary)
                    Spacer()
                    Text("● \(Int(active.altValue).formatted()) \(units.altitude.rawValue)")
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundColor(FR24Theme.amberText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text("● \(Int(active.speedValue)) \(units.speed.rawValue)")
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundColor(FR24Theme.sky)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(FR24Theme.background)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(FR24Theme.divider, lineWidth: 1))
            }

            if data.items.count < 2 {
                Text("即時收集中（每 5 秒累積新點位；有歷史軌跡的商業航班將自動顯示完整飛行曲線）")
                    .font(.system(size: 11))
                    .foregroundColor(FR24Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 84)
            } else {
                Chart {
                    ForEach(data.items) { pt in
                        AreaMark(
                            x: .value("Point", pt.id),
                            y: .value("Altitude", pt.altValue)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [FR24Theme.yellow.opacity(0.42), FR24Theme.yellow.opacity(0.03)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value("Point", pt.id),
                            y: .value("Altitude", pt.altValue),
                            series: .value("Metric", "ALT")
                        )
                        .foregroundStyle(Color(hex: 0xD97706))
                        .lineStyle(StrokeStyle(lineWidth: 2.2))

                        LineMark(
                            x: .value("Point", pt.id),
                            y: .value("Speed", pt.normalizedSpeedOnAltScale),
                            series: .value("Metric", "SPD")
                        )
                        .foregroundStyle(FR24Theme.sky)
                        .lineStyle(StrokeStyle(lineWidth: 1.9))
                    }

                    if let sel = selectedIndex, data.items.indices.contains(sel) {
                        RuleMark(x: .value("Selected", sel))
                            .foregroundStyle(Color.gray.opacity(0.45))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }
                }
                .chartYScale(domain: 0...data.maxAlt)
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { val in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6, dash: [3, 3]))
                            .foregroundStyle(FR24Theme.divider)
                        AxisValueLabel {
                            if let d = val.as(Double.self) {
                                Text(d >= 1000 ? "\(Int((d / 1000).rounded()))k" : "\(Int(d))")
                                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(FR24Theme.amberText)
                            }
                        }
                    }
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { val in
                        AxisValueLabel {
                            if let d = val.as(Double.self) {
                                let spdTick = Int(((d / max(1, data.maxAlt)) * data.maxSpd).rounded())
                                Text("\(spdTick)")
                                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(FR24Theme.sky)
                            }
                        }
                    }
                }
                .frame(height: 122)
                .chartOverlay { proxy in
                    GeometryReader { geo in
                        Rectangle()
                            .fill(.clear)
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        guard let plotFrame = proxy.plotFrame else { return }
                                        let xPos = value.location.x - geo[plotFrame].origin.x
                                        if let idx: Int = proxy.value(atX: xPos) {
                                            selectedIndex = min(max(0, idx), data.items.count - 1)
                                        }
                                    }
                                    .onEnded { _ in
                                        selectedIndex = nil
                                    }
                            )
                    }
                }
            }
        }
        .padding(12)
        .background(FR24Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(FR24Theme.divider, lineWidth: 1))
    }
}
