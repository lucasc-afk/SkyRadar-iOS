import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var settings: AppSettingsStore
    @StateObject private var liveActivity: LiveActivityManager
    @StateObject private var notifications: FlightNotificationManager
    @StateObject private var vm: RadarViewModel

    @State private var showFilters: Bool = false
    @State private var showSettings: Bool = false
    @State private var showFavoritesAlerts: Bool = false

    init() {
        let s = AppSettingsStore()
        let la = LiveActivityManager()
        let notif = FlightNotificationManager()
        _settings = StateObject(wrappedValue: s)
        _liveActivity = StateObject(wrappedValue: la)
        _notifications = StateObject(wrappedValue: notif)
        _vm = StateObject(wrappedValue: RadarViewModel(settings: s, liveActivity: la, notifications: notif))
    }

    var body: some View {
        let units = settings.snapshot

        ZStack {
            // Full-bleed 60fps MapKit Radar Map
            RadarMapView(
                aircraft: vm.filteredAircraft,
                selectedHex: vm.selectedHex,
                selectedRoute: vm.selectedDetails?.route,
                selectedLiveTrail: vm.selectedLiveTrail,
                historicalTrack: vm.selectedDetails?.track ?? [],
                mapStyle: settings.mapStyle,
                colorMode: settings.colorMode,
                markerStyle: settings.markerStyle,
                showLabels: vm.filters.showLabels,
                units: units,
                cameraRequest: vm.cameraRequest,
                followSelected: vm.followSelected,
                onSelectAircraft: { ac in
                    vm.selectAircraft(ac, flyTo: false)
                },
                onSelectAirport: { ap in
                    vm.selectedAirport = ap
                },
                onViewportChange: { lat, lon, radiusNm in
                    vm.updateViewport(lat: lat, lon: lon, radiusNm: radiusNm)
                }
            )
            .ignoresSafeArea()

            // Overlay Chrome respecting iPhone 13 mini Notch Safe Area
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    TopSearchBarView(vm: vm, units: units)

                    // Crisp Pure White Status Strip
                    if let err = vm.apiError {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.circle.fill")
                            Text(err).lineLimit(1)
                        }
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(FR24Theme.red)
                        .clipShape(Capsule())
                    } else {
                        HStack(spacing: 6) {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(FR24Theme.green)
                                    .frame(width: 6, height: 6)
                                Text("LIVE · \(vm.feedProvider) · \(UnitFormatter.formatTime(vm.lastUpdatedAt, units: units))")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(FR24Theme.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.96))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(FR24Theme.divider, lineWidth: 1))
                            .shadow(color: Color.black.opacity(0.08), radius: 5, y: 2)

                            if let pinnedHex = liveActivity.pinnedHex {
                                Button {
                                    if let ac = vm.aircraftList.first(where: { $0.hex == pinnedHex }) {
                                        vm.selectAircraft(ac, flyTo: true)
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "pin.fill")
                                            .font(.system(size: 9.5, weight: .bold))
                                        Text("Live 追蹤中")
                                            .font(.system(size: 10, weight: .heavy))
                                    }
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(FR24Theme.brandBlue)
                                    .clipShape(Capsule())
                                    .shadow(color: FR24Theme.brandBlue.opacity(0.28), radius: 4, y: 2)
                                }
                            }
                        }
                    }

                    // Pinned Airports & Watchlist Flights Quick-Access Bar (1-Tap Direct Access)
                    let pinnedAirports = settings.pinnedAirportIatas.compactMap { code in
                        MajorAirportPin.catalog.first(where: { $0.iata == code })
                    }
                    if !pinnedAirports.isEmpty || !vm.favorites.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(pinnedAirports) { ap in
                                    Button {
                                        vm.flyToHub(ap)
                                        vm.selectedAirport = ap
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: "pin.fill")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundColor(FR24Theme.brandBlue)
                                            Text("\(AirportLookup.cityName(for: ap.iata, fallback: ap.city)) (\(ap.iata))")
                                                .font(.system(size: 10.5, weight: .bold))
                                                .foregroundColor(FR24Theme.textPrimary)
                                                .lineLimit(1)
                                        }
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(Color.white.opacity(0.96))
                                        .clipShape(Capsule())
                                        .overlay(Capsule().stroke(FR24Theme.divider, lineWidth: 1))
                                        .shadow(color: Color.black.opacity(0.08), radius: 4, y: 1.5)
                                    }
                                }

                                ForEach(vm.favorites.prefix(4)) { fav in
                                    Button {
                                        if let live = vm.aircraftList.first(where: { $0.hex == fav.hex }) {
                                            vm.selectAircraft(live, flyTo: true)
                                        } else {
                                            Task {
                                                if let fetched = await AviationAPIService.shared.fetchAircraftByHex(fav.hex) {
                                                    vm.selectAircraft(fetched, flyTo: true)
                                                }
                                            }
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: "airplane")
                                                .font(.system(size: 9.5, weight: .bold))
                                                .foregroundColor(FR24Theme.amberText)
                                            Text(fav.callsign)
                                                .font(.system(size: 10.5, weight: .heavy, design: .monospaced))
                                                .foregroundColor(FR24Theme.textPrimary)
                                            if let o = fav.originIata, let d = fav.destIata, !o.isEmpty, !d.isEmpty {
                                                Text("\(o)→\(d)")
                                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                    .foregroundColor(FR24Theme.brandBlue)
                                            }
                                        }
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(Color.white.opacity(0.96))
                                        .clipShape(Capsule())
                                        .overlay(Capsule().stroke(FR24Theme.yellow.opacity(0.6), lineWidth: 1))
                                        .shadow(color: Color.black.opacity(0.08), radius: 4, y: 1.5)
                                    }
                                }
                            }
                        }
                    }

                    if let notifMsg = notifications.lastStatusMessage {
                        HStack(spacing: 5) {
                            Image(systemName: "bell.badge.fill")
                                .font(.system(size: 10))
                            Text(notifMsg)
                                .font(.system(size: 10.5, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color(hex: 0x0D9488))
                        .clipShape(Capsule())
                        .transition(.opacity)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 4)

                Spacer(minLength: 4)

                // Right-side floating controls (hidden when expanded flight sheet occupies lower view)
                if vm.selectedAircraft == nil {
                    HStack {
                        Spacer()
                        MapControlsView(
                            mapStyle: settings.mapStyle,
                            markerStyle: settings.markerStyle,
                            colorMode: settings.colorMode,
                            showLabels: vm.filters.showLabels,
                            isSyncing: vm.isSyncing,
                            onCycleMarkerStyle: { settings.markerStyle = settings.markerStyle.next() },
                            onCycleMapStyle: { settings.mapStyle = settings.mapStyle.next() },
                            onToggleColorMode: {
                                settings.colorMode = settings.colorMode == .fr24Yellow ? .altitude : .fr24Yellow
                            },
                            onToggleLabels: { vm.filters.showLabels.toggle() },
                            onLocateMe: { vm.requestUserLocation() },
                            onRecenterSyd: { vm.recenterSydney() },
                            onRefresh: { Task { await vm.refreshRadar() } }
                        )
                        .padding(.trailing, 10)
                    }
                    Spacer(minLength: 8)
                }

                // Clean Pure White Flight Bottom Sheet
                if let ac = vm.selectedAircraft {
                    FlightBottomSheetView(
                        aircraft: ac,
                        details: vm.selectedDetails,
                        detailsLoading: vm.detailsLoading,
                        liveTrail: vm.selectedLiveTrail,
                        units: units,
                        isPinnedLive: liveActivity.isPinned(ac.hex),
                        isFavorite: vm.isSelectedFavorite,
                        isAlertEnabled: notifications.hasAlert(for: ac.hex),
                        backgroundKeepAliveEnabled: settings.backgroundKeepAliveEnabled,
                        followSelected: vm.followSelected,
                        onTogglePinLive: { vm.toggleLiveActivityForSelected() },
                        onToggleFavorite: { vm.toggleFavoriteForSelected() },
                        onToggleAlerts: { vm.toggleAlertsForSelected() },
                        onToggleFollow: { vm.followSelected.toggle() },
                        onClose: { vm.selectAircraft(nil) }
                    )
                    .padding(.horizontal, 6)
                    .padding(.bottom, 6)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // Clean Pure White Bottom Navigation Bar
                BottomTabBarView(
                    activeFiltersCount: vm.filters.activeCount,
                    favoritesAndAlertsCount: vm.favorites.count + vm.specialTrafficCount,
                    mapStyle: settings.mapStyle,
                    onRecenterRadar: { vm.recenterSydney() },
                    onOpenFilters: { showFilters = true },
                    onCycleMapStyle: { settings.mapStyle = settings.mapStyle.next() },
                    onOpenFavoritesAlerts: { showFavoritesAlerts = true },
                    onOpenSettings: { showSettings = true }
                )
            }
        }
        .preferredColorScheme(.light)
        .onAppear {
            vm.startPolling()
            vm.updateBackgroundKeepAliveState()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                vm.handleSceneBecameActive()
            } else if newPhase == .background {
                vm.stopPolling()
                vm.handleSceneEnteredBackground()
            }
        }
        .sheet(item: $vm.selectedAirport) { ap in
            AirportBoardSheetView(
                airport: ap,
                units: settings.snapshot,
                isAirportPinned: settings.isAirportPinned(ap.iata),
                onTogglePinAirport: { settings.togglePinnedAirport(ap.iata) },
                onSelectBoardFlight: { row in vm.selectFromAirportBoard(row) },
                onSelectGroundAircraft: { gnd in vm.selectGroundAircraft(gnd) },
                onClose: { vm.selectedAirport = nil }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showFilters) {
            FilterSheetView(
                filters: $vm.filters,
                settings: settings,
                totalCount: vm.aircraftList.count,
                filteredCount: vm.filteredAircraft.count,
                militaryCount: vm.militaryCount,
                onClose: { showFilters = false }
            )
            .presentationDetents([.fraction(0.86), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheetView(
                settings: settings,
                isKeepAliveActive: vm.isBackgroundKeepAliveActive,
                locationAuthStatus: vm.locationAuthStatus,
                onUnitsChanged: { vm.syncLiveActivityAfterSettingsChange() },
                onClose: { showSettings = false }
            )
            .presentationDetents([.fraction(0.86), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showFavoritesAlerts) {
            FavoritesAlertsSheetView(
                vm: vm,
                units: settings.snapshot,
                onClose: { showFavoritesAlerts = false }
            )
            .presentationDetents([.fraction(0.82), .large])
            .presentationDragIndicator(.hidden)
        }
    }
}
