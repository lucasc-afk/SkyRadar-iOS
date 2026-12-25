import Foundation
import ActivityKit

@MainActor
final class LiveActivityManager: ObservableObject {
    @Published private(set) var pinnedHex: String? = nil
    private var currentActivity: Activity<FlightActivityAttributes>? = nil

    func isPinned(_ hex: String) -> Bool {
        pinnedHex?.lowercased() == hex.lowercased()
    }

    func togglePin(aircraft: Aircraft, details: FlightDetails?, units: UnitSettingsSnapshot) {
        if isPinned(aircraft.hex) {
            stopActivity()
        } else {
            startOrUpdate(aircraft: aircraft, details: details, units: units)
        }
    }

    func startOrUpdate(aircraft: Aircraft, details: FlightDetails?, units: UnitSettingsSnapshot) {
        let state = buildState(aircraft: aircraft, details: details, units: units)

        if let active = currentActivity, active.attributes.hex.lowercased() == aircraft.hex.lowercased() {
            Task {
                await active.update(ActivityContent(state: state, staleDate: Date().addingTimeInterval(180)))
            }
            return
        }

        stopActivity()

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            // Still record pinnedHex so in-app state reflects user's selection
            pinnedHex = aircraft.hex.lowercased()
            return
        }

        let attributes = FlightActivityAttributes(hex: aircraft.hex.lowercased())
        do {
            let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(180))
            let activity = try Activity<FlightActivityAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            currentActivity = activity
            pinnedHex = aircraft.hex.lowercased()
        } catch {
            pinnedHex = aircraft.hex.lowercased()
        }
    }

    func syncIfPinned(aircraft: Aircraft, details: FlightDetails?, units: UnitSettingsSnapshot) {
        guard isPinned(aircraft.hex), let active = currentActivity else { return }
        let state = buildState(aircraft: aircraft, details: details, units: units)
        Task {
            await active.update(ActivityContent(state: state, staleDate: Date().addingTimeInterval(180)))
        }
    }

    func stopActivity() {
        pinnedHex = nil
        guard let active = currentActivity else { return }
        currentActivity = nil
        Task {
            await active.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func buildState(
        aircraft: Aircraft,
        details: FlightDetails?,
        units: UnitSettingsSnapshot
    ) -> FlightActivityAttributes.ContentState {
        let origin = details?.route?.origin
        let dest = details?.route?.destination
        let originIata = origin?.iata ?? aircraft.fr24Origin ?? "LIVE"
        let destIata = dest?.iata ?? aircraft.fr24Dest ?? (aircraft.aircraftType ?? "RADAR")

        let originTermGate: String = {
            var parts: [String] = []
            if let t = origin?.terminal { parts.append("T\(t)") }
            if let g = origin?.gate { parts.append("Gate \(g)") }
            return parts.isEmpty ? "T— · Gate —" : parts.joined(separator: " · ")
        }()

        let destGateBelt: String = {
            var parts: [String] = []
            if let t = dest?.terminal { parts.append("T\(t)") }
            if let g = dest?.gate { parts.append("G\(g)") }
            if let b = dest?.baggage { parts.append("Belt \(b)") }
            return parts.isEmpty ? "Belt —" : parts.joined(separator: " · ")
        }()

        let progress = GeoUtils.computeRouteProgress(
            origin: origin,
            destination: dest,
            curLat: aircraft.lat,
            curLon: aircraft.lon,
            groundSpeedKt: aircraft.gsKt
        )

        let etaDate = details?.times?.arrEstimated ?? progress?.etaDate
        let etaText: String = {
            if let d = etaDate {
                return UnitFormatter.formatTime(d, units: units, timezoneId: dest?.timezone)
            }
            return "—"
        }()

        let vRate = aircraft.verticalRateFpm ?? 0
        let statusText: String
        let statusTone: String
        if aircraft.isEmergency {
            statusText = "SQUAWK \(aircraft.squawk ?? "EMRG")"
            statusTone = "red"
        } else if aircraft.isOnGround {
            statusText = "On Ground"
            statusTone = "amber"
        } else if let s = details?.flightStatus, !s.isEmpty {
            statusText = s.capitalized
            statusTone = s.lowercased().contains("delay") ? "red" : "green"
        } else if vRate > 300 {
            statusText = "Climbing"
            statusTone = "green"
        } else if vRate < -300 {
            statusText = "Descending"
            statusTone = "blue"
        } else {
            statusText = "On Time"
            statusTone = "green"
        }

        return FlightActivityAttributes.ContentState(
            callsignIcao: aircraft.displayCallsign,
            callsignIata: details?.callsignIata ?? aircraft.fr24Iata,
            airlineName: details?.airlineName ?? aircraft.ownOp ?? "Live ADS-B",
            aircraftType: aircraft.aircraftType ?? details?.aircraftType ?? "—",
            registration: details?.airframe.registration ?? aircraft.registration ?? "—",
            statusText: statusText,
            statusTone: statusTone,
            originIata: originIata,
            destinationIata: destIata,
            originTerminalGate: originTermGate,
            destinationGateBelt: destGateBelt,
            progress: progress?.percent ?? 0.5,
            etaText: etaText,
            etaDate: etaDate,
            remainingDistanceText: UnitFormatter.formatDistance(nm: progress?.remainingNm, units: units),
            altitudeText: UnitFormatter.formatAltitude(altFt: aircraft.altBaroFt ?? aircraft.altGeomFt, isGround: aircraft.isOnGround, units: units),
            speedText: UnitFormatter.formatSpeed(aircraft.gsKt, units: units),
            verticalSpeedText: UnitFormatter.formatVerticalSpeed(aircraft.verticalRateFpm, units: units),
            headingText: UnitFormatter.formatHeading(aircraft.effectiveHeading),
            updatedAt: Date()
        )
    }
}
