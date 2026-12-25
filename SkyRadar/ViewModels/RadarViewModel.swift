import Foundation
import CoreLocation
import SwiftUI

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

    private var viewportLat: Double = -33.9461
    private var viewportLon: Double = 151.1772
    private var viewportRadiusNm: Double = 110
    private var trailsByHex: [String: [TrailPoint]] = [:]
    private var pollTask: Task<Void, Never>? = nil
    private var searchTask: Task<Void, Never>? = nil
    private var detailsTask: Task<Void, Never>? = nil

    private let locationManager = CLLocationManager()
    private let favoritesKey = "skyradar_favorites_v2"

    init(settings: AppSettingsStore, liveActivity: LiveActivityManager) {
        self.settings = settings
        self.liveActivity = liveActivity
        super.init()
        self.favorites = loadFavorites()
        locationManager.delegate = self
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
            if filters.militaryOnly { return ac.isMilitary }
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
            let hex = ac.hex.uppercased()
            let route = "\(ac.fr24Origin ?? "")-\(ac.fr24Dest ?? "")"
            if cs.contains(q) || iata.contains(q) || reg.contains(q) || type.contains(q) || desc.contains(q) || hex.contains(q) || route.contains(q) {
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

    // MARK: - Polling Lifecycle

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
        Task {
            await refreshRadar()
        }
        startPolling()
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
        } catch {
            apiError = error.localizedDescription
        }
    }

    private func syncPinnedLiveActivity() async {
        guard let pinnedHex = liveActivity.pinnedHex else { return }
        if let inFeed = aircraftList.first(where: { $0.hex == pinnedHex }) {
            liveActivity.syncIfPinned(
                aircraft: inFeed,
                details: detailsCache[pinnedHex],
                units: settings.snapshot
            )
        } else if let fetched = await AviationAPIService.shared.fetchAircraftByHex(pinnedHex) {
            appendTrails([fetched])
            liveActivity.syncIfPinned(
                aircraft: fetched,
                details: detailsCache[pinnedHex],
                units: settings.snapshot
            )
        }
    }

    func syncLiveActivityAfterSettingsChange() {
        guard let pinnedHex = liveActivity.pinnedHex else { return }
        if let ac = aircraftList.first(where: { $0.hex == pinnedHex }) ?? selectedFallbackAircraft {
            liveActivity.syncIfPinned(aircraft: ac, details: detailsCache[pinnedHex], units: settings.snapshot)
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
        locationManager.requestWhenInUseAuthorization()
        locationManager.requestLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            self.followSelected = false
            self.cameraRequest = MapCameraRequest(lat: loc.coordinate.latitude, lon: loc.coordinate.longitude, spanDelta: 1.4)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Fallback silently to Sydney if user denies or simulator lacks GPS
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
        liveActivity.togglePin(aircraft: ac, details: selectedDetails, units: settings.snapshot)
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
