import ActivityKit
import WidgetKit
import SwiftUI

struct FlightLiveActivityWidget: Widget {
    private let brandBlue = Color(red: 29/255, green: 78/255, blue: 216/255)
    private let brandSky = Color(red: 56/255, green: 189/255, blue: 248/255)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FlightActivityAttributes.self) { context in
            // Clean Pure White Light Mode Lock Screen Live Activity Banner with generous spacing
            LockScreenFlightBannerView(state: context.state, isStale: context.isStale)
                .activityBackgroundTint(Color.white.opacity(0.97))
                .activitySystemActionForegroundColor(brandBlue)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.callsignIata ?? context.state.callsignIcao)
                            .font(.system(size: 14, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text("\(context.state.aircraftType) · \(context.state.registration)")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.75))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.state.altitudeText)
                            .font(.system(size: 12, weight: .heavy, design: .monospaced))
                            .foregroundColor(brandSky)
                            .contentTransition(.numericText())
                            .lineLimit(1)
                        Text(context.state.speedText)
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.9))
                            .contentTransition(.numericText())
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(context.state.originCity)
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.75))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                Text(context.state.originIata)
                                    .font(.system(size: 14, weight: .black, design: .monospaced))
                                    .foregroundColor(.white)
                            }

                            liveProgressBar(state: context.state, tint: stateIsLanded(context.state) ? Color(red: 74/255, green: 222/255, blue: 128/255) : brandSky)

                            VStack(alignment: .trailing, spacing: 1) {
                                Text(context.state.destinationCity)
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.75))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                Text(context.state.destinationIata)
                                    .font(.system(size: 14, weight: .black, design: .monospaced))
                                    .foregroundColor(.white)
                            }
                        }

                        HStack {
                            Text(stateIsLanded(context.state) ? "已降落 \(context.state.etaText)" : "ETA \(context.state.etaText)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.88))
                            Spacer()
                            if let etaDate = context.state.etaDate, etaDate > Date() {
                                Text(timerInterval: Date()...etaDate, countsDown: true)
                                    .font(.system(size: 10.5, weight: .black, design: .monospaced))
                                    .foregroundColor(Color(red: 74/255, green: 222/255, blue: 128/255))
                                    .monospacedDigit()
                                    .frame(maxWidth: 64, alignment: .trailing)
                            }
                            if context.isStale && !stateIsLanded(context.state) {
                                Text("待更新")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(.orange)
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    Image(systemName: "airplane")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(brandSky)
                    Text(context.state.callsignIata ?? context.state.callsignIcao)
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
            } compactTrailing: {
                Text(context.state.altitudeText)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(brandSky)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } minimal: {
                Image(systemName: "airplane")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(brandSky)
            }
        }
    }

    private func stateIsLanded(_ state: FlightActivityAttributes.ContentState) -> Bool {
        state.statusText.lowercased().contains("land")
    }

    @ViewBuilder
    private func liveProgressBar(state: FlightActivityAttributes.ContentState, tint: Color) -> some View {
        if stateIsLanded(state) {
            ProgressView(value: 1.0)
                .progressViewStyle(.linear)
                .tint(tint)
        } else if let dep = state.departureDate, let eta = state.etaDate, eta > dep, eta > Date() {
            ProgressView(
                timerInterval: dep...eta,
                countsDown: false,
                label: { EmptyView() },
                currentValueLabel: { EmptyView() }
            )
            .progressViewStyle(.linear)
            .tint(tint)
        } else {
            ProgressView(value: min(1.0, max(0.0, state.progress)))
                .progressViewStyle(.linear)
                .tint(tint)
        }
    }
}

private struct LockScreenFlightBannerView: View {
    let state: FlightActivityAttributes.ContentState
    let isStale: Bool

    private let brandBlue = Color(red: 29/255, green: 78/255, blue: 216/255)
    private let brandSky = Color(red: 2/255, green: 132/255, blue: 199/255)
    private let green = Color(red: 22/255, green: 163/255, blue: 74/255)
    private let textPrimary = Color(red: 15/255, green: 23/255, blue: 42/255)
    private let textSecondary = Color(red: 100/255, green: 116/255, blue: 139/255)
    private let tileBg = Color(red: 241/255, green: 245/255, blue: 249/255)
    private let borderColor = Color(red: 226/255, green: 232/255, blue: 240/255)

    private var isLanded: Bool {
        state.statusText.lowercased().contains("land")
    }

    private var statusColor: Color {
        switch state.statusTone {
        case "red": return Color(red: 220/255, green: 38/255, blue: 38/255)
        case "amber": return Color(red: 217/255, green: 119/255, blue: 6/255)
        case "blue": return brandSky
        default: return green
        }
    }

    var body: some View {
        VStack(spacing: 11) {
            // 1. Top Header with generous breathing room
            HStack(alignment: .center, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 11/255, green: 37/255, blue: 69/255), brandBlue],
                                startPoint: .bottomLeading,
                                endPoint: .topTrailing
                            )
                        )
                    Image(systemName: "airplane")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .rotationEffect(.degrees(-42))
                }
                .frame(width: 24, height: 24)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(state.callsignIcao)
                            .font(.system(size: 13, weight: .black, design: .monospaced))
                            .foregroundColor(textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        if let iata = state.callsignIata, !iata.isEmpty, iata != state.callsignIcao {
                            Text("/ \(iata)")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundColor(brandBlue)
                                .lineLimit(1)
                        }

                        if state.aircraftType != "—" {
                            Text(state.aircraftType)
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(textSecondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(tileBg)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }

                        if state.registration != "—" {
                            Text(state.registration)
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .foregroundColor(brandBlue)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color(red: 224/255, green: 242/255, blue: 254/255))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                .lineLimit(1)
                        }
                    }

                    Text(state.airlineName)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 6)

                HStack(spacing: 4) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 6, height: 6)
                    Text(state.statusText)
                        .font(.system(size: 9.5, weight: .heavy))
                        .foregroundColor(statusColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(statusColor.opacity(0.12))
                .clipShape(Capsule())
            }

            // 2. City + Country + IATA Route & Native Continuous Progress Bar
            VStack(spacing: 5) {
                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(state.originCity)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(brandBlue)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        Text(state.originIata)
                            .font(.system(size: 18, weight: .black, design: .monospaced))
                            .foregroundColor(textPrimary)
                            .lineLimit(1)
                    }

                    VStack(spacing: 3) {
                        if isLanded {
                            ProgressView(value: 1.0)
                                .progressViewStyle(.linear)
                                .tint(green)
                        } else if let dep = state.departureDate, let eta = state.etaDate, eta > dep, eta > Date() {
                            ProgressView(
                                timerInterval: dep...eta,
                                countsDown: false,
                                label: { EmptyView() },
                                currentValueLabel: { EmptyView() }
                            )
                            .progressViewStyle(.linear)
                            .tint(brandBlue)
                        } else {
                            ProgressView(value: min(1.0, max(0.0, state.progress)))
                                .progressViewStyle(.linear)
                                .tint(brandBlue)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 7)

                    VStack(alignment: .trailing, spacing: 1.5) {
                        Text(state.destinationCity)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(brandBlue)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        Text(state.destinationIata)
                            .font(.system(size: 18, weight: .black, design: .monospaced))
                            .foregroundColor(textPrimary)
                            .lineLimit(1)
                    }
                }

                if !state.originTerminalGate.isEmpty || !state.destinationGateBelt.isEmpty {
                    HStack {
                        if !state.originTerminalGate.isEmpty {
                            Text(state.originTerminalGate)
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundColor(textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        Spacer()
                        if !state.destinationGateBelt.isEmpty {
                            Text(state.destinationGateBelt)
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundColor(brandSky)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                    }
                }
            }

            // 3. ETA + Native Continuous Countdown + Remaining Distance / Freshness
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: isLanded ? "checkmark.circle.fill" : "clock.fill")
                        .font(.system(size: 10))
                        .foregroundColor(isLanded ? green : brandBlue)
                    Text(isLanded ? "已於 \(state.etaText) 降落抵達" : "ETA \(state.etaText)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(textPrimary)
                        .lineLimit(1)
                }

                if !isLanded, let etaDate = state.etaDate, etaDate > Date() {
                    HStack(spacing: 3) {
                        Text("剩餘")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(textSecondary)
                        Text(timerInterval: Date()...etaDate, countsDown: true)
                            .font(.system(size: 10.5, weight: .black, design: .monospaced))
                            .foregroundColor(green)
                            .monospacedDigit()
                            .frame(maxWidth: 56, alignment: .leading)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                if isLanded {
                    Text("即將自動結束")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(green)
                } else if isStale {
                    Text("待更新")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Color(red: 180/255, green: 83/255, blue: 9/255))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(red: 254/255, green: 243/255, blue: 199/255))
                        .clipShape(Capsule())
                } else {
                    HStack(spacing: 3) {
                        Text(state.remainingDistanceText)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundColor(textSecondary)
                            .lineLimit(1)
                        Text("·")
                            .foregroundColor(textSecondary)
                        Text(state.updatedAt, style: .relative)
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundColor(textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .background(tileBg)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(borderColor, lineWidth: 0.7))

            // 4. Bottom 4-Column Real-Time Telemetry (ALT | SPD | V/S | HDG) with comfortable padding
            HStack(spacing: 6) {
                telemetryCell(label: "ALT", value: state.altitudeText, color: brandBlue)
                telemetryCell(label: "SPD", value: state.speedText, color: brandSky)
                telemetryCell(label: "V/S", value: state.verticalSpeedText, color: green)
                telemetryCell(label: "HDG", value: state.headingText, color: textPrimary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
    }

    private func telemetryCell(label: String, value: String, color: Color) -> some View {
        VStack(spacing: 2.5) {
            Text(label)
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundColor(textSecondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundColor(color)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .padding(.horizontal, 4)
        .background(tileBg)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(borderColor, lineWidth: 0.7))
    }
}
