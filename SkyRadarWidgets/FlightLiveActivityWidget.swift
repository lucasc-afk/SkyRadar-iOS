import ActivityKit
import WidgetKit
import SwiftUI

struct FlightLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FlightActivityAttributes.self) { context in
            // Flagship Lock Screen Live Activity Banner (crafted for iPhone 13 mini 375pt width)
            LockScreenFlightBannerView(state: context.state)
                .activityBackgroundTint(Color(red: 30/255, green: 32/255, blue: 35/255))
                .activitySystemActionForegroundColor(Color(red: 250/255, green: 204/255, blue: 21/255))
        } dynamicIsland: { context in
            // Compliant Dynamic Island layout for newer iPhones
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.callsignIata ?? context.state.callsignIcao)
                            .font(.system(size: 14, weight: .black, design: .monospaced))
                            .foregroundColor(Color(red: 250/255, green: 204/255, blue: 21/255))
                            .lineLimit(1)
                        Text(context.state.aircraftType)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.75))
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.state.altitudeText)
                            .font(.system(size: 12, weight: .heavy, design: .monospaced))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(context.state.speedText)
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundColor(.cyan)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 8) {
                        Text(context.state.originIata)
                            .font(.system(size: 15, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                        ProgressView(value: min(1.0, max(0.0, context.state.progress)))
                            .tint(Color(red: 250/255, green: 204/255, blue: 21/255))
                        Text(context.state.destinationIata)
                            .font(.system(size: 15, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    Image(systemName: "airplane")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(red: 250/255, green: 204/255, blue: 21/255))
                    Text(context.state.callsignIata ?? context.state.callsignIcao)
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
            } compactTrailing: {
                Text(context.state.altitudeText)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(red: 250/255, green: 204/255, blue: 21/255))
                    .lineLimit(1)
            } minimal: {
                Image(systemName: "airplane")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(red: 250/255, green: 204/255, blue: 21/255))
            }
        }
    }
}

private struct LockScreenFlightBannerView: View {
    let state: FlightActivityAttributes.ContentState

    private let fr24Yellow = Color(red: 250/255, green: 204/255, blue: 21/255)
    private let cardSurface = Color.white.opacity(0.08)

    private var statusColor: Color {
        switch state.statusTone {
        case "red": return Color(red: 239/255, green: 68/255, blue: 68/255)
        case "amber": return Color(red: 245/255, green: 158/255, blue: 11/255)
        case "blue": return Color(red: 56/255, green: 189/255, blue: 248/255)
        default: return Color(red: 34/255, green: 197/255, blue: 94/255)
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            // 1. Top Row: Airline + Callsign + Type + Reg | Status Badge
            HStack(alignment: .center, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(state.callsignIcao)
                            .font(.system(size: 14, weight: .black, design: .monospaced))
                            .foregroundColor(fr24Yellow)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        if let iata = state.callsignIata, !iata.isEmpty, iata != state.callsignIcao {
                            Text("/ \(iata)")
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundColor(.white.opacity(0.85))
                                .lineLimit(1)
                        }

                        if state.aircraftType != "—" {
                            Text(state.aircraftType)
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1.5)
                                .background(Color.white.opacity(0.16))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }

                        if state.registration != "—" {
                            Text(state.registration)
                                .font(.system(size: 9.5, weight: .black, design: .monospaced))
                                .foregroundColor(Color(red: 30/255, green: 32/255, blue: 34/255))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1.5)
                                .background(fr24Yellow)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                .lineLimit(1)
                        }
                    }

                    Text(state.airlineName)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.72))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 6, height: 6)
                    Text(state.statusText)
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(statusColor.opacity(0.24))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(statusColor.opacity(0.55), lineWidth: 0.8))
            }

            // 2. Route, Progress Bar & Terminal/Gate/Belt Row
            VStack(spacing: 4) {
                HStack(spacing: 8) {
                    Text(state.originIata)
                        .font(.system(size: 20, weight: .black, design: .monospaced))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    GeometryReader { geo in
                        let pct = min(0.98, max(0.02, state.progress))
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.18))
                                .frame(height: 4)
                            Capsule()
                                .fill(LinearGradient(colors: [Color.orange, fr24Yellow], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(8, geo.size.width * pct), height: 4)
                            Image(systemName: "airplane")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(fr24Yellow)
                                .padding(3)
                                .background(Color.black)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(fr24Yellow, lineWidth: 1))
                                .offset(x: max(0, min(geo.size.width - 17, geo.size.width * pct - 8.5)))
                        }
                    }
                    .frame(height: 17)

                    Text(state.destinationIata)
                        .font(.system(size: 20, weight: .black, design: .monospaced))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }

                HStack {
                    Text(state.originTerminalGate)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor(fr24Yellow.opacity(0.95))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Spacer()
                    Text(state.destinationGateBelt)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Color.cyan.opacity(0.95))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }

            // 3. ETA + Native iOS Automatic Countdown Timer + Remaining Distance
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 9.5))
                        .foregroundColor(fr24Yellow)
                    Text("ETA \(state.etaText)")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }

                Spacer()

                if let etaDate = state.etaDate, etaDate > Date() {
                    HStack(spacing: 3) {
                        Text("剩餘")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.72))
                        Text(timerInterval: Date()...etaDate, countsDown: true)
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundColor(Color(red: 74/255, green: 222/255, blue: 128/255))
                            .monospacedDigit()
                            .frame(minWidth: 46, alignment: .trailing)
                            .lineLimit(1)
                    }
                }

                Text("· \(state.remainingDistanceText)")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 9))

            // 4. Bottom 4-Column Real-Time Telemetry (ALT | SPD | V/S | HDG)
            HStack(spacing: 5) {
                telemetryCell(label: "ALT", value: state.altitudeText, color: fr24Yellow)
                telemetryCell(label: "SPD", value: state.speedText, color: .cyan)
                telemetryCell(label: "V/S", value: state.verticalSpeedText, color: Color(red: 74/255, green: 222/255, blue: 128/255))
                telemetryCell(label: "HDG", value: state.headingText, color: .white)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func telemetryCell(label: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.6))
                .lineLimit(1)
            Text(value)
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .padding(.horizontal, 3)
        .background(cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
