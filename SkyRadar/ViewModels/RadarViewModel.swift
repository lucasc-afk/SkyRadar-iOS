import Foundation
import Combine
import CoreLocation
import SwiftUI
import UIKit

struct MapCameraRequest: Equatable {
    let lat: Double
    let lon: Double
    let spanDelta: Double
    let id = UUID()
}

@MainActor
final class RadarViewModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var aircraftList: [Aircraft] = []
    @Published var feedProvider: String = "adsb.fi"
    @Published var isSyncing: Bool = false
    @Published var apiError: String? = nil
    @Published var lastUpdatedAt: Date = Date()

    @Published var filters: FilterState = FilterState()
    @Published var selectedHex: String? = nil
    @Published var selectedFallbackAircraft: Aircraft? = nil
    @Published var followSelected: Bool = false

    @Published var detailsCache: [String: FlightDetails] = [:]
    @Published var detailsLoading: Bool = false

    @Published var selectedAirport: MajorAirportPin? = nil
    @Published var favorites: [FavoriteFlight] = []

    @Published var cameraRequest: MapCameraRequest? = nil
    @Published var trailRevision: Int = 0

    // Search state
    @Published var searchQuery: String = ""
    @Published var globalSearchResults: [Aircraft] = []
    @Published var isSearchingGlobal: Bool = false

    let settings: AppSettingsStore
    let liveActivity: LiveActivityManager
    let notifications: FlightNotificationManager

    private var viewportLat: Double = -33.9461
    private var viewportLon: Double = 151.1772
    private var viewportRadiusNm: Double = 110
    private var trailsByHex: [String: [TrailPoint]] = [:]
    private var pollTask: Task<Void, Never>? = nil
    private var searchTask: Task<Void, Never>? = nil
    private var detailsTask: Task<Void, Never>? = nil

    private let locationManager = CLLocationManager()
    private var didRequestOneShotRecenter: Bool = false
    @Published private(set) var isBackgroundKeepAliveActive: Bool = false
    @Published private(set) var locationAuthStatus: CLAuthorizationStatus = .notDetermined
    private var isBgSyncInFlight: Bool = false
    private var lastBgLocationSyncAt: Date = .distantPast
    private let favoritesKey = "skyradar_favorites_v2"
    private var cancellables = Set<AnyCancellable>()

    init(settings: AppSettingsStore, liveActivity: LiveActivityManager, notifications: FlightNotificationManager) {
        self.settings = settings
        self.liveActivity = liveActivity
        self.notifications = notifications
        super.init()
        self.favorites = loadFavorites()
        locationManager.delegate = self
        locationAuthStatus = locationManager.authorizationStatus

        liveActivity.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        notifications.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        // Immediately restore background keep-alive if launched/woken with a pinned flight
        updateBackgroundKeepAliveState()
    }

    // MARK: - Computed Properties

    var selectedAircraft: Aircraft? {
        guard let hex = selectedHex else { return nil }
        return aircraftList.first(where: { $0.hex == hex }) ?? selectedFallbackAircraft
    }

    var selectedDetails: FlightDetails? {
        guard let hex = selectedHex else { return nil }
        return detailsCache[hex]
    }

    var selectedLiveTrail: [TrailPoint] {
        guard let hex = selectedHex else { return [] }
        return trailsByHex[hex] ?? []
    }

    var filteredAircraft: [Aircraft] {
        var list = aircraftList.filter { ac in
            if ac.hex == selectedHex || ac.isEmergency { return true }
            if filters.militaryOnly && !ac.isMilitary { return false }
            if !filters.matchesAircraftType(ac) { return false }
            let alt = ac.numericAltitudeFt
            let spd = ac.gsKt ?? 0
            if alt < filters.minAltitudeFt || alt > filters.maxAltitudeFt { return false }
            if spd < filters.minSpeedKt || spd > filters.maxSpeedKt { return false }
            return true
        }
        if let sel = selectedAircraft, !list.contains(where: { $0.hex == sel.hex }) {
            list.append(sel)
        }
        return list
    }

    var militaryCount: Int {
        aircraftList.filter { $0.isMilitary }.count
    }

    var specialTrafficCount: Int {
        aircraftList.filter { $0.isMilitary || $0.isEmergency }.count
    }

    var isSelectedFavorite: Bool {
        guard let hex = selectedHex else { return false }
        return favorites.contains(where: { $0.hex == hex })
    }

    var localSearchMatches: [Aircraft] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !q.isEmpty else { return [] }
        let aliases: [String: [String]] = [
            "B787": ["B788", "B789", "B78X"],
            "A220": ["BCS1", "BCS3"],
            "B777": ["B772", "B773", "B77W", "B77L"],
            "B737": ["B737", "B738", "B739", "B38M", "B39M"],
            "A320": ["A318", "A319", "A320", "A321", "A20N", "A21N"],
            "A350": ["A359", "A35K"],
            "A380": ["A388"]
        ]
        let expanded = aliases[q] ?? []
        return aircraftList.filter { ac in
            let cs = ac.cleanCallsign
            let iata = (ac.fr24Iata ?? "").uppercased()
            let reg = (ac.registration ?? "").uppercased()
            let type = (ac.aircraftType ?? "").uppercased()
            let desc = (ac.desc ?? "").uppercased()
            let op = (ac.ownOp ?? "").uppercased()
            let hex = ac.hex.uppercased()
            let origCode = (ac.fr24Origin ?? "").uppercased()
            let destCode = (ac.fr24Dest ?? "").uppercased()
            let origCity = origCode.isEmpty ? "" : AirportLookup.cityName(for: origCode).uppercased()
            let destCity = destCode.isEmpty ? "" : AirportLookup.cityName(for: destCode).uppercased()
            let route = "\(origCode)-\(destCode) \(origCity) \(destCity)"
            if cs.contains(q) || iata.contains(q) || reg.contains(q) || type.contains(q) || desc.contains(q) || op.contains(q) || hex.contains(q) || route.contains(q) {
                return true
            }
            return expanded.contains(type)
        }.prefix(10).map { $0 }
    }

    var combinedSearchResults: [(aircraft: Aircraft, isGlobal: Bool)] {
        var seen = Set<String>()
        var out: [(Aircraft, Bool)] = []
        for ac in localSearchMatches {
            if seen.insert(ac.hex).inserted { out.append((ac, false)) }
        }
        for ac in globalSearchResults {
            if seen.insert(ac.hex).inserted { out.append((ac, true)) }
        }
        return Array(out.prefix(14))
    }

    // MARK: - Polling & Lifecycle

    func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                await self.refreshRadar()
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    func handleSceneBecameActive() {
        liveActivity.restoreExistingActivities()
        locationAuthStatus = locationManager.authorizationStatus
        updateBackgroundKeepAliveState()
        Task {
            await syncPinnedLiveActivity(forceDirectFetch: true)
            await refreshRadar()
        }
        startPolling()
    }

    func handleSceneEnteredBackground() {
        if liveActivity.pinnedHex != nil {
            SkyRadarApp.scheduleBackgroundRefresh()
        }
        updateBackgroundKeepAliveState()
    }

    /// Background Location Keep-Alive driven directly by CLLocationManager `didUpdateLocations`
    /// (NO background Timer — iOS reliably fires didUpdateLocations even when the phone is stationary).
    /// Shows the blue status bar indicator (`showsBackgroundLocationIndicator = true`) while active.
    func updateBackgroundKeepAliveState() {
        locationAuthStatus = locationManager.authorizationStatus
        let shouldRun = settings.backgroundKeepAliveEnabled && (liveActivity.pinnedHex != nil)

        if shouldRun {
            if locationAuthStatus == .notDetermined || locationAuthStatus == .authorizedWhenInUse {
                locationManager.requestAlwaysAuthorization()
            }
            locationManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
            locationManager.distanceFilter = kCLDistanceFilterNone
            locationManager.activityType = .otherNavigation
            locationManager.pausesLocationUpdatesAutomatically = false
            locationManager.allowsBackgroundLocationUpdates = true
            locationManager.showsBackgroundLocationIndicator = true
            if !isBackgroundKeepAliveActive {
                locationManager.startUpdatingLocation()
                isBackgroundKeepAliveActive = true
            }
        } else if isBackgroundKeepAliveActive {
            locationManager.stopUpdatingLocation()
            locationManager.allowsBackgroundLocationUpdates = false
            locationManager.showsBackgroundLocationIndicator = false
            isBackgroundKeepAliveActive = false
        }
    }

    /// Triggered directly from `locationManager(_:didUpdateLocations:)` with a 15-second throttle.
    /// Wraps the direct ADS-B fetch & `activity.update()` inside a background task so iOS never suspends mid-request.
    private func handleBackgroundLocationTick() async {
        guard settings.backgroundKeepAliveEnabled,
              liveActivity.pinnedHex != nil,
              !isBgSyncInFlight,
              Date().timeIntervalSince(lastBgLocationSyncAt) >= 15.0 else {
            if liveActivity.pinnedHex == nil && isBackgroundKeepAliveActive {
                updateBackgroundKeepAliveState()
            }
            return
        }

        isBgSyncInFlight = true
        lastBgLocationSyncAt = Date()
        let bgId = UIApplication.shared.beginBackgroundTask(withName: "SkyRadarLiveActivitySync")
        defer {
            isBgSyncInFlight = false
            if bgId != .invalid {
                UIApplication.shared.endBackgroundTask(bgId)
            }
        }
        await syncPinnedLiveActivity(forceDirectFetch: true)
    }

    func updateViewport(lat: Double, lon: Double, radiusNm: Double) {
        viewportLat = lat
        viewportLon = lon
        viewportRadiusNm = min(250, max(20, radiusNm))
        Task {
            await refreshRadar()
        }
    }

    func refreshRadar() async {
        isSyncing = true
        defer { isSyncing = false }

        do {
            let res = try await AviationAPIService.shared.fetchRadarFlights(
                lat: viewportLat,
                lon: viewportLon,
                radiusNm: viewportRadiusNm
            )
            aircraftList = res.aircraft
            feedProvider = res.provider
            lastUpdatedAt = Date()
            apiError = nil
            appendTrails(res.aircraft)

            if let hex = selectedHex, let live = res.aircraft.first(where: { $0.hex == hex }) {
                selectedFallbackAircraft = live
            }

            await syncPinnedLiveActivity()
            observeAlertedFlights(res.aircraft)
        } catch {
            apiError = error.localizedDescription
        }
    }

    private func observeAlertedFlights(_ list: [Aircraft]) {
        guard !notifications.alertedHexes.isEmpty else { return }
        for ac in list where notifications.hasAlert(for: ac.hex) {
            notifications.observeLiveUpdate(aircraft: ac, details: detailsCache[ac.hex], units: settings.snapshot)
        }
    }

    func syncPinnedLiveActivity(forceDirectFetch: Bool = false) async {
        guard let pinnedHex = liveActivity.pinnedHex else {
            updateBackgroundKeepAliveState()
            return
        }

        var landedInfo: (ident: String, destination: String)? = nil

        // In background (or when explicitly forced), NEVER read stale aircraftList —
        // always fetch fresh ADS-B directly by ICAO hex!
        if !forceDirectFetch, let inFeed = aircraftList.first(where: { $0.hex == pinnedHex }) {
            landedInfo = liveActivity.syncIfPinned(
                aircraft: inFeed,
                details: detailsCache[pinnedHex],
                units: settings.snapshot
            )
        } else if let fetched = await AviationAPIService.shared.fetchAircraftByHex(pinnedHex, forceFresh: forceDirectFetch) {
            appendTrails([fetched])
            if let idx = aircraftList.firstIndex(where: { $0.hex == fetched.hex }) {
                aircraftList[idx] = fetched
            }
            if selectedHex == fetched.hex {
                selectedFallbackAircraft = fetched
            }
            landedInfo = liveActivity.syncIfPinned(
                aircraft: fetched,
                details: detailsCache[pinnedHex],
                units: settings.snapshot
            )
        } else {
            // Aircraft disappeared from live ADS-B (likely landed & transponder off) — check auto-land/end
            landedInfo = liveActivity.handlePinnedAircraftMissing(units: settings.snapshot)
        }

        if let landed = landedInfo {
            notifications.sendLandedNotification(ident: landed.ident, destinationLabel: landed.destination)
            updateBackgroundKeepAliveState() // Immediately calls stopUpdatingLocation()
        } else if liveActivity.pinnedHex == nil {
            updateBackgroundKeepAliveState()
        }
    }

    func syncLiveActivityAfterSettingsChange() {
        updateBackgroundKeepAliveState()
        guard let pinnedHex = liveActivity.pinnedHex else { return }
        if let ac = aircraftList.first(where: { $0.hex == pinnedHex }) ?? selectedFallbackAircraft {
            liveActivity.syncIfPinned(aircraft: ac, details: detailsCache[pinnedHex], units: settings.snapshot)
        } else {
            Task { await syncPinnedLiveActivity() }
        }
    }

    private func appendTrails(_ list: [Aircraft]) {
        let now = Date()
        var changed = false
        for ac in list {
            let alt = ac.numericAltitudeFt
            if var arr = trailsByHex[ac.hex], let last = arr.last {
                let moved = abs(last.lat - ac.lat) > 0.00012 || abs(last.lon - ac.lon) > 0.00012
                if moved || now.timeIntervalSince(last.timestamp) > 12 {
                    arr.append(TrailPoint(lat: ac.lat, lon: ac.lon, altFt: alt, gsKt: ac.gsKt, timestamp: now))
                    if arr.count > 200 { arr.removeFirst() }
                    trailsByHex[ac.hex] = arr
                    changed = true
                }
            } else {
                trailsByHex[ac.hex] = [TrailPoint(lat: ac.lat, lon: ac.lon, altFt: alt, gsKt: ac.gsKt, timestamp: now)]
                changed = true
            }
        }
        if changed { trailRevision += 1 }
    }

    // MARK: - Selection & Details

    func selectAircraft(_ ac: Aircraft?, flyTo: Bool = false) {
        detailsTask?.cancel()
        guard let ac else {
            selectedHex = nil
            selectedFallbackAircraft = nil
            followSelected = false
            return
        }
        selectedHex = ac.hex
        selectedFallbackAircraft = ac
        if flyTo {
            cameraRequest = MapCameraRequest(lat: ac.lat, lon: ac.lon, spanDelta: 0.9)
        }

        if detailsCache[ac.hex] != nil {
            detailsLoading = false
            return
        }

        detailsLoading = true
        let hasEhsWeather = ac.windDir != nil && ac.windSpeedKt != nil && ac.oatC != nil
        detailsTask = Task {
            let details = await AviationAPIService.shared.fetchFlightDetails(
                callsign: ac.cleanCallsign,
                hex: ac.hex,
                registration: ac.registration,
                fr24Origin: ac.fr24Origin,
                fr24Dest: ac.fr24Dest,
                lat: ac.lat,
                lon: ac.lon,
                altFt: ac.numericAltitudeFt,
                needWeatherFallback: !hasEhsWeather,
                yearString: ac.year
            )
            if !Task.isCancelled {
                detailsCache[ac.hex] = details
                detailsLoading = false
                if liveActivity.isPinned(ac.hex) {
                    liveActivity.syncIfPinned(aircraft: ac, details: details, units: settings.snapshot)
                }
                if notifications.hasAlert(for: ac.hex) {
                    notifications.observeLiveUpdate(aircraft: ac, details: details, units: settings.snapshot)
                }
            }
        }
    }

    func selectFromAirportBoard(_ row: AirportBoardFlight) {
        if let existing = aircraftList.first(where: {
            (!row.hex.isEmpty && $0.hex.lowercased() == row.hex.lowercased()) ||
            $0.cleanCallsign == row.callsign.uppercased()
        }) {
            selectAircraft(existing, flyTo: true)
            return
        }

        if let lat = row.lat, let lon = row.lon, !row.hex.isEmpty {
            let live = Aircraft(
                hex: row.hex.lowercased(),
                flight: row.callsign,
                registration: row.registration,
                aircraftType: row.aircraftType == "—" ? nil : row.aircraftType,
                desc: row.aircraftDesc.isEmpty ? nil : row.aircraftDesc,
                ownOp: row.airlineName,
                year: nil,
                lat: lat,
                lon: lon,
                altBaroFt: row.altFt ?? 0,
                isGroundFlag: (row.altFt ?? 0) <= 50,
                altGeomFt: nil,
                gsKt: row.gsKt ?? 0,
                iasKt: nil,
                tasKt: nil,
                mach: nil,
                windDir: nil,
                windSpeedKt: nil,
                oatC: nil,
                tatC: nil,
                track: 0,
                trueHeading: nil,
                magHeading: nil,
                baroRateFpm: nil,
                geomRateFpm: nil,
                squawk: nil,
                emergency: nil,
                category: nil,
                dbFlags: nil,
                sourceType: "fr24",
                rssi: nil,
                fr24Origin: nil,
                fr24Dest: nil,
                fr24Iata: row.iataFlight,
                fr24Id: nil
            )
            selectAircraft(live, flyTo: true)
        } else if let ap = selectedAirport {
            cameraRequest = MapCameraRequest(lat: ap.lat, lon: ap.lon, spanDelta: 0.35)
        }
    }

    func selectGroundAircraft(_ ac: AirportOnGroundAircraft) {
        if let existing = aircraftList.first(where: { $0.hex.lowercased() == ac.hex.lowercased() }) {
            selectAircraft(existing, flyTo: false)
        } else {
            let obj = Aircraft(
                hex: ac.hex.lowercased(),
                flight: ac.callsign,
                registration: ac.registration,
                aircraftType: ac.aircraftType == "—" ? nil : ac.aircraftType,
                desc: ac.aircraftDesc.isEmpty ? nil : ac.aircraftDesc,
                ownOp: ac.airlineName,
                year: nil,
                lat: ac.lat,
                lon: ac.lon,
                altBaroFt: 0,
                isGroundFlag: true,
                altGeomFt: nil,
                gsKt: ac.gsKt,
                iasKt: nil,
                tasKt: nil,
                mach: nil,
                windDir: nil,
                windSpeedKt: nil,
                oatC: nil,
                tatC: nil,
                track: ac.track,
                trueHeading: nil,
                magHeading: nil,
                baroRateFpm: 0,
                geomRateFpm: nil,
                squawk: nil,
                emergency: nil,
                category: nil,
                dbFlags: nil,
                sourceType: "adsb_icao",
                rssi: nil,
                fr24Origin: nil,
                fr24Dest: nil,
                fr24Iata: ac.iataFlight,
                fr24Id: nil
            )
            selectAircraft(obj, flyTo: false)
        }
        cameraRequest = MapCameraRequest(lat: ac.lat, lon: ac.lon, spanDelta: 0.08)
    }

    // MARK: - Search

    func onSearchQueryChanged(_ newValue: String) {
        searchQuery = newValue
        searchTask?.cancel()
        let cleaned = newValue.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard cleaned.count >= 3 else {
            globalSearchResults = []
            isSearchingGlobal = false
            return
        }

        searchTask = Task {
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            isSearchingGlobal = true
            let found = await AviationAPIService.shared.searchFlightsGlobal(cleaned)
            if !Task.isCancelled {
                globalSearchResults = found
                isSearchingGlobal = false
            }
        }
    }

    // MARK: - Navigation & Location

    func flyToHub(_ hub: MajorAirportPin) {
        followSelected = false
        cameraRequest = MapCameraRequest(lat: hub.lat, lon: hub.lon, spanDelta: 1.6)
    }

    func recenterSydney() {
        followSelected = false
        cameraRequest = MapCameraRequest(lat: -33.9461, lon: 151.1772, spanDelta: 1.6)
    }

    func requestUserLocation() {
        if isBackgroundKeepAliveActive, let loc = locationManager.location {
            followSelected = false
            cameraRequest = MapCameraRequest(lat: loc.coordinate.latitude, lon: loc.coordinate.longitude, spanDelta: 1.4)
            return
        }
        didRequestOneShotRecenter = true
        locationManager.requestWhenInUseAuthorization()
        locationManager.requestLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            if self.didRequestOneShotRecenter {
                self.didRequestOneShotRecenter = false
                self.followSelected = false
                self.cameraRequest = MapCameraRequest(
                    lat: loc.coordinate.latitude,
                    lon: loc.coordinate.longitude,
                    spanDelta: 1.4
                )
            }
            // Drive background ADS-B fetch & Live Activity update directly from didUpdateLocations (>= 15s throttle)
            if self.settings.backgroundKeepAliveEnabled,
               self.liveActivity.pinnedHex != nil {
                await self.handleBackgroundLocationTick()
            }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.locationAuthStatus = manager.authorizationStatus
            self.updateBackgroundKeepAliveState()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.didRequestOneShotRecenter = false
        }
    }

    // MARK: - Favorites & Live Activity

    func toggleFavoriteForSelected() {
        guard let ac = selectedAircraft else { return }
        if let idx = favorites.firstIndex(where: { $0.hex == ac.hex }) {
            favorites.remove(at: idx)
        } else {
            let item = FavoriteFlight(
                hex: ac.hex,
                callsign: ac.displayPrimaryIdent,
                registration: ac.registration,
                aircraftType: ac.aircraftType,
                airline: selectedDetails?.airlineName ?? ac.ownOp,
                originIata: selectedDetails?.route?.origin?.iata ?? ac.fr24Origin,
                destIata: selectedDetails?.route?.destination?.iata ?? ac.fr24Dest,
                addedAt: Date()
            )
            favorites.insert(item, at: 0)
        }
        saveFavorites()
    }

    func removeFavorite(hex: String) {
        favorites.removeAll(where: { $0.hex == hex })
        saveFavorites()
    }

    func toggleLiveActivityForSelected() {
        guard let ac = selectedAircraft else { return }
        toggleLiveActivity(for: ac)
    }

    func toggleAlertsForSelected() {
        guard let ac = selectedAircraft else { return }
        notifications.toggleAlert(aircraft: ac, details: selectedDetails, units: settings.snapshot)
    }

    func toggleAlerts(for ac: Aircraft) {
        notifications.toggleAlert(aircraft: ac, details: detailsCache[ac.hex], units: settings.snapshot)
    }

    func toggleAlertsForFavorite(_ fav: FavoriteFlight) {
        if notifications.hasAlert(for: fav.hex) {
            notifications.cancelAlerts(for: fav.hex)
            return
        }
        if let live = aircraftList.first(where: { $0.hex == fav.hex }) {
            toggleAlerts(for: live)
            return
        }
        Task {
            if let fetched = await AviationAPIService.shared.fetchAircraftByHex(fav.hex) {
                toggleAlerts(for: fetched)
            }
        }
    }

    func toggleLiveActivity(for ac: Aircraft) {
        liveActivity.togglePin(aircraft: ac, details: detailsCache[ac.hex], units: settings.snapshot)
        updateBackgroundKeepAliveState()
        if liveActivity.isPinned(ac.hex) {
            notifications.requestPermissionIfNeeded()
            SkyRadarApp.scheduleBackgroundRefresh()
            // Fetch full route details in background if missing so Live Activity shows full City + Gate + ETA
            if detailsCache[ac.hex] == nil {
                Task {
                    let details = await AviationAPIService.shared.fetchFlightDetails(
                        callsign: ac.cleanCallsign,
                        hex: ac.hex,
                        registration: ac.registration,
                        fr24Origin: ac.fr24Origin,
                        fr24Dest: ac.fr24Dest,
                        lat: ac.lat,
                        lon: ac.lon,
                        altFt: ac.numericAltitudeFt,
                        needWeatherFallback: false,
                        yearString: ac.year
                    )
                    detailsCache[ac.hex] = details
                    if liveActivity.isPinned(ac.hex) {
                        liveActivity.syncIfPinned(aircraft: ac, details: details, units: settings.snapshot)
                    }
                }
            }
        }
    }

    func toggleLiveActivityForFavorite(_ fav: FavoriteFlight) {
        if liveActivity.isPinned(fav.hex) {
            liveActivity.stopActivity()
            updateBackgroundKeepAliveState()
            return
        }
        if let live = aircraftList.first(where: { $0.hex == fav.hex }) {
            toggleLiveActivity(for: live)
            return
        }
        Task {
            if let fetched = await AviationAPIService.shared.fetchAircraftByHex(fav.hex) {
                toggleLiveActivity(for: fetched)
            }
        }
    }

    private func loadFavorites() -> [FavoriteFlight] {
        guard let data = UserDefaults.standard.data(forKey: favoritesKey),
              let decoded = try? JSONDecoder().decode([FavoriteFlight].self, from: data) else {
            return []
        }
        return decoded
    }

    private func saveFavorites() {
        if let data = try? JSONEncoder().encode(favorites) {
            UserDefaults.standard.set(data, forKey: favoritesKey)
        }
    }
}
