import Foundation
import ActivityKit

/// Persisted route/flight context so background refresh (Timer + Location Keep-Alive / BGAppRefreshTask)
/// can recompute Live Activity telemetry, enforce monotonic Landed state machine, and prevent countdown jitter.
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
    var wasAirborne: Bool
    var lastKnownAltFt: Double
    var hasLandedLocked: Bool
    var landedAt: Date?
}

private let pinnedActivityContextStorageKey = "skyradar_pinned_activity_ctx_v5"
private let liveActivityStaleWindowSeconds: TimeInterval = 45
private let postLandingAutoDismissSeconds: TimeInterval = 180 // Auto-dismiss 3 min after landing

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

        let (state, ctx, shouldScheduleEnd) = Self.buildStateAndContext(
            aircraft: aircraft,
            details: details,
            fallbackContext: matchingSaved,
            units: units
        )
        Self.saveContext(ctx)

        let staleDate: Date? = shouldScheduleEnd ? nil : Date().addingTimeInterval(liveActivityStaleWindowSeconds)

        let matchingActivities = Activity<FlightActivityAttributes>.activities.filter {
            $0.activityState == .active && $0.attributes.hex.lowercased() == hexLower
        }
        if !matchingActivities.isEmpty {
            currentActivity = matchingActivities.first
            pinnedHex = shouldScheduleEnd ? nil : hexLower
            lastPushDate = Date()
            Task {
                let content = ActivityContent(state: state, staleDate: staleDate)
                for act in matchingActivities {
                    if shouldScheduleEnd {
                        await act.end(content, dismissalPolicy: .after(Date().addingTimeInterval(postLandingAutoDismissSeconds)))
                    } else {
                        await act.update(content)
                    }
                }
            }
            if shouldScheduleEnd { Self.clearSavedContext() }
            return
        }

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

    /// Updates active Live Activity. Returns `(ident, destinationLabel)` if this update just transitioned the flight to Landed.
    @discardableResult
    func syncIfPinned(aircraft: Aircraft, details: FlightDetails?, units: UnitSettingsSnapshot) -> (ident: String, destination: String)? {
        let hexLower = aircraft.hex.lowercased()
        guard isPinned(hexLower) else { return nil }

        let savedCtx = Self.loadSavedContext()
        let matchingSaved = (savedCtx?.hex.lowercased() == hexLower) ? savedCtx : nil
        let (state, ctx, shouldScheduleEnd) = Self.buildStateAndContext(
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
            currentActivity = nil
            pinnedHex = nil
            Self.clearSavedContext()
            return nil
        }

        currentActivity = activeList.first
        lastPushDate = Date()
        let staleDate: Date? = shouldScheduleEnd ? nil : Date().addingTimeInterval(liveActivityStaleWindowSeconds)

        if shouldScheduleEnd {
            pinnedHex = nil
            Self.clearSavedContext()
        }

        Task {
            let content = ActivityContent(state: state, staleDate: staleDate)
            for act in activeList {
                if shouldScheduleEnd {
                    await act.end(content, dismissalPolicy: .after(Date().addingTimeInterval(postLandingAutoDismissSeconds)))
                } else {
                    await act.update(content)
                }
            }
        }

        if shouldScheduleEnd {
            let ident = state.callsignIata ?? state.callsignIcao
            let dest = "\(state.destinationCity) (\(state.destinationIata))"
            return (ident, dest)
        }
        return nil
    }

    /// Called when ADS-B signal disappears (transponder turned off at gate after landing)
    /// or ETA buffer has elapsed — locks Landed state and schedules automatic dismissal.
    @discardableResult
    func handlePinnedAircraftMissing(units: UnitSettingsSnapshot) -> (ident: String, destination: String)? {
        guard let hexLower = pinnedHex?.lowercased(),
              let saved = Self.loadSavedContext(),
              saved.hex.lowercased() == hexLower else { return nil }

        let now = Date()
        let pastEtaBuffer: Bool = {
            if let eta = saved.etaDate {
                return now >= eta.addingTimeInterval(120) // 2 min past ETA
            }
            return false
        }()
        let wasLowOnApproach = saved.wasAirborne && saved.lastKnownAltFt < 4000

        guard saved.hasLandedLocked || pastEtaBuffer || wasLowOnApproach else { return nil }

        let activeList = Activity<FlightActivityAttributes>.activities.filter {
            $0.activityState == .active && $0.attributes.hex.lowercased() == hexLower
        }
        guard !activeList.isEmpty else {
            pinnedHex = nil
            currentActivity = nil
            Self.clearSavedContext()
            return nil
        }

        let landedState = Self.buildLandedState(from: saved, units: units)
        pinnedHex = nil
        currentActivity = nil
        Self.clearSavedContext()

        Task {
            let content = ActivityContent(state: landedState, staleDate: nil)
            for act in activeList {
                await act.end(content, dismissalPolicy: .after(Date().addingTimeInterval(postLandingAutoDismissSeconds)))
            }
        }

        let ident = landedState.callsignIata ?? landedState.callsignIcao
        let dest = "\(landedState.destinationCity) (\(landedState.destinationIata))"
        return (ident, dest)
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

    nonisolated static func performBackgroundRefresh() async -> Bool {
        let activeList = Activity<FlightActivityAttributes>.activities.filter { $0.activityState == .active }
        guard let target = activeList.first else { return true }

        let hexLower = target.attributes.hex.lowercased()
        let units = UnitSettingsSnapshot.readFromDefaults()
        let savedCtx = loadSavedContext()
        let matchingSaved = (savedCtx?.hex.lowercased() == hexLower) ? savedCtx : nil

        if let liveAc = await AviationAPIService.shared.fetchAircraftByHex(hexLower, forceFresh: true) {
            let (state, ctx, shouldScheduleEnd) = buildStateAndContext(
                aircraft: liveAc,
                details: nil,
                fallbackContext: matchingSaved,
                units: units
            )
            if shouldScheduleEnd {
                clearSavedContext()
            } else {
                saveContext(ctx)
            }

            let staleDate: Date? = shouldScheduleEnd ? nil : Date().addingTimeInterval(liveActivityStaleWindowSeconds)
            let content = ActivityContent(state: state, staleDate: staleDate)
            for act in activeList where act.attributes.hex.lowercased() == hexLower {
                if shouldScheduleEnd {
                    await act.end(content, dismissalPolicy: .after(Date().addingTimeInterval(postLandingAutoDismissSeconds)))
                } else {
                    await act.update(content)
                }
            }
            return true
        }

        if let saved = matchingSaved {
            let now = Date()
            let pastEta = saved.etaDate.map { now >= $0.addingTimeInterval(120) } ?? false
            let lowApproach = saved.wasAirborne && saved.lastKnownAltFt < 4000
            if saved.hasLandedLocked || pastEta || lowApproach {
                let landedState = buildLandedState(from: saved, units: units)
                clearSavedContext()
                let content = ActivityContent(state: landedState, staleDate: nil)
                for act in activeList where act.attributes.hex.lowercased() == hexLower {
                    await act.end(content, dismissalPolicy: .after(Date().addingTimeInterval(postLandingAutoDismissSeconds)))
                }
                return true
            }
        }
        return false
    }

    // MARK: - State & Context Builders (Monotonic Landing State Machine + 30s Anti-Jitter)

    nonisolated private static func buildLandedState(
        from ctx: PinnedActivityContext,
        units: UnitSettingsSnapshot
    ) -> FlightActivityAttributes.ContentState {
        let now = Date()
        let zeroAlt = (units.altitude == .m) ? "0 m" : "0 ft"
        return FlightActivityAttributes.ContentState(
            callsignIcao: ctx.callsignIcao,
            callsignIata: ctx.callsignIata,
            airlineName: ctx.airlineName,
            aircraftType: ctx.aircraftType,
            registration: ctx.registration,
            statusText: "Landed",
            statusTone: "green",
            originIata: ctx.originIata,
            originCity: ctx.originCity,
            destinationIata: ctx.destinationIata,
            destinationCity: ctx.destinationCity,
            originTerminalGate: ctx.originTerminalGate,
            destinationGateBelt: ctx.destinationGateBelt,
            progress: 1.0,
            departureDate: ctx.departureDate,
            etaText: UnitFormatter.formatTime(ctx.landedAt ?? now, units: units, timezoneId: ctx.destTimezone),
            etaDate: nil,
            remainingDistanceText: "已降落 · 滑行中",
            altitudeText: zeroAlt,
            speedText: UnitFormatter.formatSpeed(0, units: units),
            verticalSpeedText: "0 \(units.verticalSpeed.rawValue)",
            headingText: "—",
            updatedAt: now
        )
    }

    nonisolated private static func buildStateAndContext(
        aircraft: Aircraft,
        details: FlightDetails?,
        fallbackContext: PinnedActivityContext?,
        units: UnitSettingsSnapshot
    ) -> (FlightActivityAttributes.ContentState, PinnedActivityContext, Bool) {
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
            return AirportLookup.cityAndCountry(for: originIata, fallbackCity: fb, compact: true)
        }()

        let destCity: String = {
            if destIata == "RADAR" || destIata == aircraft.aircraftType { return "En Route" }
            let fb = firstNonEmpty(dest?.city, dest?.name, fallbackContext?.destinationCity)
            return AirportLookup.cityAndCountry(for: destIata, fallbackCity: fb, compact: true)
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
        let altFt = aircraft.numericAltitudeFt
        let gsKt = aircraft.gsKt ?? 0
        let remainingKm = progress.map { $0.remainingNm * 1.852 }

        let rawStatus = details?.flightStatus ?? fallbackContext?.flightStatus
        let statusSaysLanded = (rawStatus?.lowercased().contains("land") == true)
            || (rawStatus?.lowercased().contains("arrived") == true)
            || (rawStatus?.lowercased().contains("gate") == true)

        // Track whether this flight has ever been airborne (prevents pre-departure origin taxi from falsely triggering Landed)
        let wasAirborne = (fallbackContext?.wasAirborne ?? false) || (!aircraft.isOnGround && altFt > 350 && gsKt > 75)
        let nearDestination = (remainingKm != nil && remainingKm! < 15.0)
        let approachingOrPastDest = wasAirborne || nearDestination || statusSaysLanded

        // Strict Monotonic Landing State Machine — once Landed, NEVER flips back to Airborne!
        // Conditions:
        // 1. Already locked as Landed
        // 2. API/ADS-B reports GND / on_ground == true (when airborne/near destination)
        // 3. Altitude < 100 ft (< 30 m) AND speed < 55 kt (< 100 km/h) (when airborne/near destination)
        // 4. Distance to destination < 1.5 km AND altitude < 262 ft (< 80 m)
        let lowAndSlowTouchdown = (altFt < 100.0 && gsKt < 55.0)
        let atRunwayThreshold = (remainingKm != nil && remainingKm! < 1.5 && altFt < 262.0)
        let hasLanded = (fallbackContext?.hasLandedLocked == true)
            || statusSaysLanded
            || (approachingOrPastDest && (aircraft.isOnGround || lowAndSlowTouchdown))
            || atRunwayThreshold

        // Single Source of Truth for live ETA with 30-second Anti-Jitter deadband while airborne
        let candidateEta = GeoUtils.liveEstimatedArrivalDate(
            isOnGround: aircraft.isOnGround || hasLanded,
            progress: progress,
            apiEstimated: details?.times?.arrEstimated,
            apiScheduled: details?.times?.arrScheduled,
            fallbackEta: fallbackContext?.etaDate
        )

        let stabilizedEta: Date? = {
            if hasLanded { return nil }
            guard let cand = candidateEta else { return fallbackContext?.etaDate }
            if let prev = fallbackContext?.etaDate, prev > now {
                // Anti-Jitter: if new ETA differs from previous ETA by < 30s, keep previous ETA
                // so iOS native countdown ticks smoothly without ever resetting backwards (e.g. 10s -> 35s).
                if abs(cand.timeIntervalSince(prev)) < 30.0 {
                    return prev
                }
            }
            return cand
        }()

        // True distance-based progress (traveledDistance / totalDistance), locked at 100% upon landing
        let pct = hasLanded ? 1.0 : min(0.995, max(0.01, progress?.percent ?? 0.5))

        let departureDate = details?.times?.depActual ?? details?.times?.depScheduled ?? fallbackContext?.departureDate
        let destTz = dest?.timezone ?? fallbackContext?.destTimezone
        let landedTime = fallbackContext?.landedAt ?? details?.times?.arrActual ?? now

        let etaText: String = {
            if hasLanded {
                return UnitFormatter.formatTime(landedTime, units: units, timezoneId: destTz)
            }
            if let d = stabilizedEta {
                return UnitFormatter.formatTime(d, units: units, timezoneId: destTz)
            }
            return "—"
        }()

        let vRate = aircraft.verticalRateFpm ?? 0
        let statusText: String
        let statusTone: String
        if aircraft.isEmergency {
            statusText = "SQUAWK \(aircraft.squawk ?? "EMRG")"
            statusTone = "red"
        } else if hasLanded {
            statusText = "Landed"
            statusTone = "green"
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
            statusText = "Airborne"
            statusTone = "green"
        }

        let airlineName = firstNonEmpty(details?.airlineName, aircraft.ownOp, fallbackContext?.airlineName) ?? "Live ADS-B"
        let callsignIata = firstNonEmpty(details?.callsignIata, aircraft.fr24Iata, fallbackContext?.callsignIata)
        let aircraftType = firstNonEmpty(aircraft.aircraftType, details?.aircraftType, fallbackContext?.aircraftType) ?? "—"
        let registration = firstNonEmpty(details?.airframe.registration, aircraft.registration, fallbackContext?.registration) ?? "—"

        let altitudeDisplay: String = {
            if hasLanded {
                return (units.altitude == .m) ? "0 m" : "0 ft"
            }
            return UnitFormatter.formatAltitude(altFt: aircraft.altBaroFt ?? aircraft.altGeomFt, isGround: aircraft.isOnGround, units: units)
        }()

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
            etaDate: stabilizedEta,
            remainingDistanceText: hasLanded ? "已降落 · 滑行中" : UnitFormatter.formatDistance(nm: progress?.remainingNm, units: units),
            altitudeText: altitudeDisplay,
            speedText: UnitFormatter.formatSpeed(aircraft.gsKt, units: units),
            verticalSpeedText: hasLanded ? "0 \(units.verticalSpeed.rawValue)" : UnitFormatter.formatVerticalSpeed(aircraft.verticalRateFpm, units: units),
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
            etaDate: stabilizedEta ?? candidateEta,
            flightStatus: rawStatus,
            wasAirborne: wasAirborne,
            lastKnownAltFt: altFt,
            hasLandedLocked: hasLanded,
            landedAt: hasLanded ? landedTime : nil
        )

        return (state, ctx, hasLanded)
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
