import Foundation
import ActivityKit

/// Persisted route/flight context so background refresh (BGAppRefreshTask / background wake)
/// can recompute Live Activity telemetry & distance even without in-memory FlightDetails.
private struct PinnedActivityContext: Codable {
    let hex: String
    var callsignIcao: String
    var callsignIata: String?
    var airlineName: String
    var aircraftType: String
    var registration: String
    var originIata: String
    var originCity: String
    var destinationIata: String
    var destinationCity: String
    var originTerminalGate: String
    var destinationGateBelt: String
    var originLat: Double?
    var originLon: Double?
    var destLat: Double?
    var destLon: Double?
    var destTimezone: String?
    var departureDate: Date?
    var etaDate: Date?
    var flightStatus: String?
}

private let pinnedActivityContextStorageKey = "skyradar_pinned_activity_ctx_v3"
private let liveActivityStaleWindowSeconds: TimeInterval = 90

@MainActor
final class LiveActivityManager: ObservableObject {
    @Published private(set) var pinnedHex: String? = nil
    @Published private(set) var lastPushDate: Date? = nil
    private var currentActivity: Activity<FlightActivityAttributes>? = nil

    init() {
        restoreExistingActivities()
    }

    /// Re-attach to any running Live Activity created prior to app relaunch.
    func restoreExistingActivities() {
        let running = Activity<FlightActivityAttributes>.activities.filter { $0.activityState == .active }
        if let active = running.first {
            currentActivity = active
            pinnedHex = active.attributes.hex.lowercased()
        } else if let saved = Self.loadSavedContext() {
            // Activity was dismissed by user from Lock Screen — clean up stale context
            Self.clearSavedContext()
            if pinnedHex == saved.hex.lowercased() {
                pinnedHex = nil
            }
        }
    }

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
        let hexLower = aircraft.hex.lowercased()
        let savedCtx = Self.loadSavedContext()
        let matchingSaved = (savedCtx?.hex.lowercased() == hexLower) ? savedCtx : nil

        let (state, ctx) = Self.buildStateAndContext(
            aircraft: aircraft,
            details: details,
            fallbackContext: matchingSaved,
            units: units
        )
        Self.saveContext(ctx)

        let staleDate = Date().addingTimeInterval(liveActivityStaleWindowSeconds)

        // Check all system-tracked activities for this hex (survives relaunch!)
        let matchingActivities = Activity<FlightActivityAttributes>.activities.filter {
            $0.activityState == .active && $0.attributes.hex.lowercased() == hexLower
        }
        if !matchingActivities.isEmpty {
            currentActivity = matchingActivities.first
            pinnedHex = hexLower
            lastPushDate = Date()
            Task {
                let content = ActivityContent(state: state, staleDate: staleDate)
                for act in matchingActivities {
                    await act.update(content)
                }
            }
            return
        }

        // End any other previous Live Activities before starting a new one
        endAllSystemActivities()

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            pinnedHex = hexLower
            return
        }

        let attributes = FlightActivityAttributes(hex: hexLower)
        do {
            let content = ActivityContent(state: state, staleDate: staleDate)
            let activity = try Activity<FlightActivityAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            currentActivity = activity
            pinnedHex = hexLower
            lastPushDate = Date()
        } catch {
            pinnedHex = hexLower
        }
    }

    func syncIfPinned(aircraft: Aircraft, details: FlightDetails?, units: UnitSettingsSnapshot) {
        let hexLower = aircraft.hex.lowercased()
        guard isPinned(hexLower) else { return }

        let savedCtx = Self.loadSavedContext()
        let matchingSaved = (savedCtx?.hex.lowercased() == hexLower) ? savedCtx : nil
        let (state, ctx) = Self.buildStateAndContext(
            aircraft: aircraft,
            details: details,
            fallbackContext: matchingSaved,
            units: units
        )
        Self.saveContext(ctx)

        let activeList = Activity<FlightActivityAttributes>.activities.filter {
            $0.activityState == .active && $0.attributes.hex.lowercased() == hexLower
        }

        guard !activeList.isEmpty else {
            // User dismissed the Live Activity directly from the Lock Screen
            currentActivity = nil
            return
        }

        currentActivity = activeList.first
        lastPushDate = Date()
        let staleDate = Date().addingTimeInterval(liveActivityStaleWindowSeconds)

        Task {
            let content = ActivityContent(state: state, staleDate: staleDate)
            for act in activeList {
                await act.update(content)
            }
        }
    }

    func stopActivity() {
        pinnedHex = nil
        currentActivity = nil
        Self.clearSavedContext()
        endAllSystemActivities()
    }

    private func endAllSystemActivities() {
        let all = Activity<FlightActivityAttributes>.activities
        guard !all.isEmpty else { return }
        Task {
            for act in all {
                await act.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    // MARK: - Background Refresh Entrypoint (BGAppRefreshTask)

    /// Called by BGAppRefreshTask when iOS wakes the app in background (no paid APNs needed).
    nonisolated static func performBackgroundRefresh() async -> Bool {
        let activeList = Activity<FlightActivityAttributes>.activities.filter { $0.activityState == .active }
        guard let target = activeList.first else { return true }

        let hexLower = target.attributes.hex.lowercased()
        guard let liveAc = await AviationAPIService.shared.fetchAircraftByHex(hexLower) else {
            return false
        }

        let units = UnitSettingsSnapshot.readFromDefaults()
        let savedCtx = loadSavedContext()
        let matchingSaved = (savedCtx?.hex.lowercased() == hexLower) ? savedCtx : nil

        let (state, ctx) = buildStateAndContext(
            aircraft: liveAc,
            details: nil,
            fallbackContext: matchingSaved,
            units: units
        )
        saveContext(ctx)

        let content = ActivityContent(
            state: state,
            staleDate: Date().addingTimeInterval(liveActivityStaleWindowSeconds)
        )
        for act in activeList where act.attributes.hex.lowercased() == hexLower {
            await act.update(content)
        }
        return true
    }

    // MARK: - State & Context Builder

    nonisolated private static func buildStateAndContext(
        aircraft: Aircraft,
        details: FlightDetails?,
        fallbackContext: PinnedActivityContext?,
        units: UnitSettingsSnapshot
    ) -> (FlightActivityAttributes.ContentState, PinnedActivityContext) {
        let origin = details?.route?.origin
        let dest = details?.route?.destination

        let originIata = firstNonEmpty(
            origin?.iata,
            aircraft.fr24Origin,
            fallbackContext?.originIata
        ) ?? "LIVE"

        let destIata = firstNonEmpty(
            dest?.iata,
            aircraft.fr24Dest,
            fallbackContext?.destinationIata
        ) ?? (aircraft.aircraftType ?? "RADAR")

        let originCity: String = {
            if originIata == "LIVE" { return "Live Radar" }
            let fb = firstNonEmpty(origin?.city, origin?.name, fallbackContext?.originCity)
            return AirportLookup.cityName(for: originIata, fallback: fb)
        }()

        let destCity: String = {
            if destIata == "RADAR" || destIata == aircraft.aircraftType { return "En Route" }
            let fb = firstNonEmpty(dest?.city, dest?.name, fallbackContext?.destinationCity)
            return AirportLookup.cityName(for: destIata, fallback: fb)
        }()

        let originTermGate: String = {
            var parts: [String] = []
            if let t = origin?.terminal, !t.isEmpty { parts.append("T\(t)") }
            if let g = origin?.gate, !g.isEmpty { parts.append("Gate \(g)") }
            if !parts.isEmpty { return parts.joined(separator: " · ") }
            if let saved = fallbackContext?.originTerminalGate, !saved.isEmpty { return saved }
            return ""
        }()

        let destGateBelt: String = {
            var parts: [String] = []
            if let t = dest?.terminal, !t.isEmpty { parts.append("T\(t)") }
            if let g = dest?.gate, !g.isEmpty { parts.append("Gate \(g)") }
            if let b = dest?.baggage, !b.isEmpty { parts.append("Belt \(b)") }
            if !parts.isEmpty { return parts.joined(separator: " · ") }
            if let saved = fallbackContext?.destinationGateBelt, !saved.isEmpty { return saved }
            return ""
        }()

        let effectiveOrigin = origin ?? fallbackEndpoint(
            iata: originIata,
            city: originCity,
            lat: fallbackContext?.originLat,
            lon: fallbackContext?.originLon,
            tz: nil
        )
        let effectiveDest = dest ?? fallbackEndpoint(
            iata: destIata,
            city: destCity,
            lat: fallbackContext?.destLat,
            lon: fallbackContext?.destLon,
            tz: fallbackContext?.destTimezone
        )

        let progress = GeoUtils.computeRouteProgress(
            origin: effectiveOrigin,
            destination: effectiveDest,
            curLat: aircraft.lat,
            curLon: aircraft.lon,
            groundSpeedKt: aircraft.gsKt
        )

        let now = Date()
        let etaDate = details?.times?.arrEstimated
            ?? details?.times?.arrScheduled
            ?? progress?.etaDate
            ?? fallbackContext?.etaDate

        let pct = min(0.98, max(0.02, progress?.percent ?? 0.5))

        // Build a valid departureDate...etaDate interval for SwiftUI's native live ProgressView(timerInterval:)
        let departureDate: Date? = {
            if let actualDep = details?.times?.depActual ?? details?.times?.depScheduled ?? fallbackContext?.departureDate {
                if let eta = etaDate, eta > actualDep {
                    return actualDep
                }
            }
            if let eta = etaDate, eta > now {
                let remainingSec = eta.timeIntervalSince(now)
                let clampedPct = min(0.95, max(0.05, pct))
                let totalSec = remainingSec / (1.0 - clampedPct)
                return eta.addingTimeInterval(-totalSec)
            }
            return nil
        }()

        let destTz = dest?.timezone ?? fallbackContext?.destTimezone
        let etaText: String = {
            if let d = etaDate {
                return UnitFormatter.formatTime(d, units: units, timezoneId: destTz)
            }
            return "—"
        }()

        let vRate = aircraft.verticalRateFpm ?? 0
        let statusText: String
        let statusTone: String
        let rawStatus = details?.flightStatus ?? fallbackContext?.flightStatus
        if aircraft.isEmergency {
            statusText = "SQUAWK \(aircraft.squawk ?? "EMRG")"
            statusTone = "red"
        } else if aircraft.isOnGround {
            statusText = "On Ground"
            statusTone = "amber"
        } else if let s = rawStatus, !s.isEmpty {
            statusText = s.capitalized
            statusTone = s.lowercased().contains("delay") ? "red" : "green"
        } else if vRate > 300 {
            statusText = "Climbing"
            statusTone = "green"
        } else if vRate < -300 {
            statusText = "Descending"
            statusTone = "blue"
        } else {
            statusText = "In Flight"
            statusTone = "green"
        }

        let airlineName = firstNonEmpty(details?.airlineName, aircraft.ownOp, fallbackContext?.airlineName) ?? "Live ADS-B"
        let callsignIata = firstNonEmpty(details?.callsignIata, aircraft.fr24Iata, fallbackContext?.callsignIata)
        let aircraftType = firstNonEmpty(aircraft.aircraftType, details?.aircraftType, fallbackContext?.aircraftType) ?? "—"
        let registration = firstNonEmpty(details?.airframe.registration, aircraft.registration, fallbackContext?.registration) ?? "—"

        let state = FlightActivityAttributes.ContentState(
            callsignIcao: aircraft.displayCallsign,
            callsignIata: callsignIata,
            airlineName: airlineName,
            aircraftType: aircraftType,
            registration: registration,
            statusText: statusText,
            statusTone: statusTone,
            originIata: originIata,
            originCity: originCity,
            destinationIata: destIata,
            destinationCity: destCity,
            originTerminalGate: originTermGate,
            destinationGateBelt: destGateBelt,
            progress: pct,
            departureDate: departureDate,
            etaText: etaText,
            etaDate: etaDate,
            remainingDistanceText: UnitFormatter.formatDistance(nm: progress?.remainingNm, units: units),
            altitudeText: UnitFormatter.formatAltitude(altFt: aircraft.altBaroFt ?? aircraft.altGeomFt, isGround: aircraft.isOnGround, units: units),
            speedText: UnitFormatter.formatSpeed(aircraft.gsKt, units: units),
            verticalSpeedText: UnitFormatter.formatVerticalSpeed(aircraft.verticalRateFpm, units: units),
            headingText: UnitFormatter.formatHeading(aircraft.effectiveHeading),
            updatedAt: now
        )

        let ctx = PinnedActivityContext(
            hex: aircraft.hex.lowercased(),
            callsignIcao: aircraft.displayCallsign,
            callsignIata: callsignIata,
            airlineName: airlineName,
            aircraftType: aircraftType,
            registration: registration,
            originIata: originIata,
            originCity: originCity,
            destinationIata: destIata,
            destinationCity: destCity,
            originTerminalGate: originTermGate,
            destinationGateBelt: destGateBelt,
            originLat: effectiveOrigin?.latitude,
            originLon: effectiveOrigin?.longitude,
            destLat: effectiveDest?.latitude,
            destLon: effectiveDest?.longitude,
            destTimezone: destTz,
            departureDate: departureDate,
            etaDate: etaDate,
            flightStatus: rawStatus
        )

        return (state, ctx)
    }

    nonisolated private static func fallbackEndpoint(
        iata: String,
        city: String,
        lat: Double?,
        lon: Double?,
        tz: String?
    ) -> AirportEndpoint? {
        guard let lat, let lon else { return nil }
        return AirportEndpoint(
            name: city,
            city: city,
            iata: iata,
            icao: iata,
            latitude: lat,
            longitude: lon,
            timezone: tz,
            terminal: nil,
            gate: nil,
            baggage: nil
        )
    }

    nonisolated private static func firstNonEmpty(_ values: String?...) -> String? {
        for v in values {
            if let s = v?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty, s != "—", s != "---" {
                return s
            }
        }
        return nil
    }

    nonisolated private static func saveContext(_ ctx: PinnedActivityContext) {
        if let data = try? JSONEncoder().encode(ctx) {
            UserDefaults.standard.set(data, forKey: pinnedActivityContextStorageKey)
        }
    }

    nonisolated private static func loadSavedContext() -> PinnedActivityContext? {
        guard let data = UserDefaults.standard.data(forKey: pinnedActivityContextStorageKey) else { return nil }
        return try? JSONDecoder().decode(PinnedActivityContext.self, from: data)
    }

    nonisolated private static func clearSavedContext() {
        UserDefaults.standard.removeObject(forKey: pinnedActivityContextStorageKey)
    }
}
