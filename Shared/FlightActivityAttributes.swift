import Foundation
import ActivityKit

/// Shared between SkyRadar main app target and SkyRadarWidgets extension target.
public struct FlightActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var callsignIcao: String
        public var callsignIata: String?
        public var airlineName: String
        public var aircraftType: String
        public var registration: String
        public var statusText: String
        public var statusTone: String // "green", "amber", "red", "blue"

        public var originIata: String
        public var destinationIata: String
        public var originTerminalGate: String
        public var destinationGateBelt: String

        public var progress: Double // 0.0 ... 1.0
        public var etaText: String
        public var etaDate: Date?
        public var remainingDistanceText: String

        // Formatted according to user's @AppStorage unit settings
        public var altitudeText: String
        public var speedText: String
        public var verticalSpeedText: String
        public var headingText: String
        public var updatedAt: Date

        public init(
            callsignIcao: String,
            callsignIata: String?,
            airlineName: String,
            aircraftType: String,
            registration: String,
            statusText: String,
            statusTone: String,
            originIata: String,
            destinationIata: String,
            originTerminalGate: String,
            destinationGateBelt: String,
            progress: Double,
            etaText: String,
            etaDate: Date?,
            remainingDistanceText: String,
            altitudeText: String,
            speedText: String,
            verticalSpeedText: String,
            headingText: String,
            updatedAt: Date = Date()
        ) {
            self.callsignIcao = callsignIcao
            self.callsignIata = callsignIata
            self.airlineName = airlineName
            self.aircraftType = aircraftType
            self.registration = registration
            self.statusText = statusText
            self.statusTone = statusTone
            self.originIata = originIata
            self.destinationIata = destinationIata
            self.originTerminalGate = originTerminalGate
            self.destinationGateBelt = destinationGateBelt
            self.progress = progress
            self.etaText = etaText
            self.etaDate = etaDate
            self.remainingDistanceText = remainingDistanceText
            self.altitudeText = altitudeText
            self.speedText = speedText
            self.verticalSpeedText = verticalSpeedText
            self.headingText = headingText
            self.updatedAt = updatedAt
        }
    }

    public var hex: String

    public init(hex: String) {
        self.hex = hex
    }
}
