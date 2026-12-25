import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var settings: AppSettingsStore
    @StateObject private var liveActivity: LiveActivityManager
    @StateObject private var vm: RadarViewModel

    @State private var showFilters: Bool = false
    @State private var showSettings: Bool = false
    @State private var showFavoritesAlerts: Bool = false

    init() {
        let s = AppSettingsStore()
        let la = LiveActivityManager()
        _settings = StateObject(wrappedValue: s)
        _liveActivity = StateObject(wrappedValue: la)
        _vm = StateObject(wrappedValue: RadarViewModel(settings: s, liveActivity: la))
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

                    // Crisp Light Mode Live Status Pill / Error Banner
                    if let err = vm.apiError {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.circle.fill")
                            Text(err).lineLimit(1)
                        }
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(FR24Theme.red)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    } else {
                        HStack(spacing: 5) {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(FR24Theme.green)
                            Text("60fps LIVE · \(vm.feedProvider) · \(UnitFormatter.formatTime(vm.lastUpdatedAt, units: units))")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(FR24Theme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.95))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(FR24Theme.divider, lineWidth: 1))
                        .shadow(color: Color.black.opacity(0.12), radius: 4, y: 2)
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
                            colorMode: settings.colorMode,
                            showLabels: vm.filters.showLabels,
                            isSyncing: vm.isSyncing,
                            onOpenSettings: { showSettings = true },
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

                // FR24 Classic Light Flight Bottom Sheet
                if let ac = vm.selectedAircraft {
                    FlightBottomSheetView(
                        aircraft: ac,
                        details: vm.selectedDetails,
                        detailsLoading: vm.detailsLoading,
                        liveTrail: vm.selectedLiveTrail,
                        units: units,
                        isPinnedLive: liveActivity.isPinned(ac.hex),
                        isFavorite: vm.isSelectedFavorite,
                        followSelected: vm.followSelected,
                        onTogglePinLive: { vm.toggleLiveActivityForSelected() },
                        onToggleFavorite: { vm.toggleFavoriteForSelected() },
                        onToggleFollow: { vm.followSelected.toggle() },
                        onClose: { vm.selectAircraft(nil) }
                    )
                    .padding(.horizontal, 4)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // Fixed FR24 Deep Charcoal Bottom Tab Bar (#2A2C2E)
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
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                vm.handleSceneBecameActive()
            } else if newPhase == .background {
                vm.stopPolling()
            }
        }
        .sheet(item: $vm.selectedAirport) { ap in
            AirportBoardSheetView(
                airport: ap,
                units: settings.snapshot,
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
            .presentationDetents([.fraction(0.84), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheetView(
                settings: settings,
                onUnitsChanged: { vm.syncLiveActivityAfterSettingsChange() },
                onClose: { showSettings = false }
            )
            .presentationDetents([.fraction(0.82), .large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showFavoritesAlerts) {
            FavoritesAlertsSheetView(
                vm: vm,
                units: settings.snapshot,
                onClose: { showFavoritesAlerts = false }
            )
            .presentationDetents([.fraction(0.78), .large])
            .presentationDragIndicator(.hidden)
        }
    }
}
