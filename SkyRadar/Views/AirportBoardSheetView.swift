import SwiftUI

struct AirportBoardSheetView: View {
    let airport: MajorAirportPin
    let units: UnitSettingsSnapshot
    let isAirportPinned: Bool
    let onTogglePinAirport: () -> Void
    let onSelectBoardFlight: (AirportBoardFlight) -> Void
    let onSelectGroundAircraft: (AirportOnGroundAircraft) -> Void
    let onClose: () -> Void

    enum AirportTab: String, CaseIterable {
        case general = "General"
        case departures = "Departures"
        case arrivals = "Arrivals"
        case onGround = "On ground"
    }

    private struct ScheduleFeedState {
        var flights: [AirportBoardFlight] = []
        var selectedDayOffset: Int = 0 // -1=昨天, 0=今天, 1=明天, 2=後天 ... 7=未來7天
        var earliestWindowStart: Date? = nil
        var latestWindowEnd: Date? = nil
        var loadingInitial: Bool = false
        var loadingEarlier: Bool = false
        var loadingLater: Bool = false
        var sourceName: String = ""
        var needsApiKeyHint: Bool = false
        var didLoadInitial: Bool = false
    }

    @State private var tab: AirportTab = .general
    @State private var board: AirportBoardData? = nil
    @State private var loading: Bool = true
    @State private var photoIdx: Int = 0
    @State private var metarExpanded: Bool = false
    @State private var openDisruptions: Bool = true
    @State private var openEvents: Bool = false
    @State private var openStats: Bool = false
    @State private var openRunways: Bool = true
    @State private var expandedRowId: UUID? = nil

    @State private var depFeed = ScheduleFeedState()
    @State private var arrFeed = ScheduleFeedState()

    private let dayOffsets: [Int] = [-1, 0, 1, 2, 3, 4, 5, 6, 7]

    private var airportTimeZone: TimeZone {
        TimeZone(identifier: airport.timezone) ?? .current
    }

    private var elevDisplay: String {
        guard let m = board?.elevationM else { return "Elev. —" }
        if units.altitude == .ft {
            return "Elev. \(Int((Double(m) / 0.3048).rounded())) ft"
        }
        return "Elev. \(m) m"
    }

    var body: some View {
        VStack(spacing: 0) {
            // Pure White Minimalist Header
            VStack(spacing: 6) {
                Capsule()
                    .fill(Color(hex: 0xCBD5E1))
                    .frame(width: 38, height: 4)
                    .padding(.top, 8)

                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(airport.countryFlag).font(.system(size: 16))
                            Text(airport.name)
                                .font(.system(size: 15.5, weight: .heavy))
                                .foregroundColor(FR24Theme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }

                        HStack(spacing: 5) {
                            Text("\(airport.iata) / \(airport.icao)")
                                .fontWeight(.heavy)
                                .foregroundColor(FR24Theme.brandBlue)
                            Text("|").foregroundColor(FR24Theme.divider)
                            Text("\(UnitFormatter.formatTime(Date(), units: units, timezoneId: airport.timezone)) LT")
                            Text("|").foregroundColor(FR24Theme.divider)
                            Text(UnitFormatter.formatDateShort(Date(), timezoneId: airport.timezone))
                            Text("|").foregroundColor(FR24Theme.divider)
                            Text(elevDisplay)
                        }
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(FR24Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 6) {
                        Button(action: onTogglePinAirport) {
                            Image(systemName: isAirportPinned ? "pin.fill" : "pin")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(isAirportPinned ? .white : FR24Theme.brandBlue)
                                .frame(width: 30, height: 30)
                                .background(isAirportPinned ? FR24Theme.brandBlue : FR24Theme.skyBg)
                                .clipShape(Circle())
                        }
                        Button {
                            Task { await refreshActiveTab() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor((loading || depFeed.loadingInitial || arrFeed.loadingInitial) ? FR24Theme.brandBlue : FR24Theme.textSecondary)
                                .frame(width: 30, height: 30)
                                .background(FR24Theme.surfaceSubtle)
                                .clipShape(Circle())
                        }
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(FR24Theme.textSecondary)
                                .frame(width: 30, height: 30)
                                .background(FR24Theme.surfaceSubtle)
                                .clipShape(Circle())
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
            .background(Color.white)
            .overlay(alignment: .bottom) {
                Rectangle().fill(FR24Theme.divider).frame(height: 1)
            }

            // Main Clean Light Mode Content
            ScrollView(.vertical, showsIndicators: false) {
                switch tab {
                case .general:
                    generalTabContent
                case .departures:
                    paginatedScheduleView(mode: .departures, feed: depFeed)
                case .arrivals:
                    paginatedScheduleView(mode: .arrivals, feed: arrFeed)
                case .onGround:
                    onGroundListView
                }
            }
            .background(FR24Theme.background)

            // Pure White 4-Tab Bottom Bar
            HStack(spacing: 0) {
                airportTabButton(.general, icon: "safari.fill", count: nil)
                airportTabButton(.departures, icon: "airplane.departure", count: depFeed.flights.isEmpty ? board?.departures.count : depFeed.flights.count)
                airportTabButton(.arrivals, icon: "airplane.arrival", count: arrFeed.flights.isEmpty ? board?.arrivals.count : arrFeed.flights.count)
                airportTabButton(.onGround, icon: "airplane", count: board?.onGround.count)
            }
            .padding(.top, 6)
            .padding(.bottom, 6)
            .background(Color.white.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) {
                Rectangle().fill(FR24Theme.divider).frame(height: 0.8)
            }
        }
        .background(FR24Theme.background)
        .task(id: airport.icao) {
            await loadBoard()
        }
        .onChange(of: tab) { _, newTab in
            if newTab == .departures && !depFeed.didLoadInitial {
                Task { await loadDay(offset: depFeed.selectedDayOffset, mode: .departures) }
            } else if newTab == .arrivals && !arrFeed.didLoadInitial {
                Task { await loadDay(offset: arrFeed.selectedDayOffset, mode: .arrivals) }
            }
        }
    }

    // MARK: - Loading & Pagination Logic

    private func loadBoard() async {
        loading = true
        depFeed = ScheduleFeedState()
        arrFeed = ScheduleFeedState()
        let data = await AviationAPIService.shared.fetchAirportBoard(airport: airport)
        board = data
        loading = false

        // Seed today's tabs with live FlightAware/FR24 data right away
        let nowAligned = AviationAPIService.alignToSixHourWindow(Date(), timezoneId: airport.timezone)
        if !data.departures.isEmpty {
            depFeed.flights = data.departures
            depFeed.earliestWindowStart = nowAligned
            depFeed.latestWindowEnd = nowAligned.addingTimeInterval(6 * 3600)
            depFeed.sourceName = "即時雷達 + FlightAware"
        }
        if !data.arrivals.isEmpty {
            arrFeed.flights = data.arrivals
            arrFeed.earliestWindowStart = nowAligned
            arrFeed.latestWindowEnd = nowAligned.addingTimeInterval(6 * 3600)
            arrFeed.sourceName = "即時雷達 + FlightAware"
        }

        if tab == .departures {
            await loadDay(offset: 0, mode: .departures)
        } else if tab == .arrivals {
            await loadDay(offset: 0, mode: .arrivals)
        }
    }

    private func refreshActiveTab() async {
        switch tab {
        case .general, .onGround:
            await loadBoard()
        case .departures:
            await loadDay(offset: depFeed.selectedDayOffset, mode: .departures)
        case .arrivals:
            await loadDay(offset: arrFeed.selectedDayOffset, mode: .arrivals)
        }
    }

    private func targetWindowStart(forDayOffset offset: Int) -> Date {
        let now = Date()
        if offset == 0 {
            return AviationAPIService.alignToSixHourWindow(now, timezoneId: airport.timezone)
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = airportTimeZone
        guard let targetDay = cal.date(byAdding: .day, value: offset, to: now) else {
            return AviationAPIService.alignToSixHourWindow(now, timezoneId: airport.timezone)
        }
        var comps = cal.dateComponents([.year, .month, .day], from: targetDay)
        comps.hour = 6 // Start morning 06:00–12:00 block (user can tap Load Earlier for 00:00–06:00 or Load Later for 12:00–24:00)
        comps.minute = 0
        comps.second = 0
        comps.timeZone = airportTimeZone
        return cal.date(from: comps) ?? targetDay
    }

    private func loadDay(offset: Int, mode: AirportScheduleMode) async {
        let start = targetWindowStart(forDayOffset: offset)
        updateFeed(mode) {
            $0.selectedDayOffset = offset
            $0.loadingInitial = true
            $0.needsApiKeyHint = false
            $0.didLoadInitial = true
            if offset != 0 {
                $0.flights = []
            }
        }

        let res = await AviationAPIService.shared.fetchAirportScheduleWindow(
            airport: airport,
            mode: mode,
            windowStart: start
        )

        let baseLive: [AirportBoardFlight]
        if offset == 0 {
            baseLive = (mode == .departures) ? (board?.departures ?? []) : (board?.arrivals ?? [])
        } else {
            baseLive = []
        }

        let merged = mergeAndSortFlights(existing: baseLive, incoming: res.flights)

        updateFeed(mode) {
            $0.flights = merged
            $0.earliestWindowStart = res.windowStart
            $0.latestWindowEnd = res.windowEnd
            $0.sourceName = (offset == 0 && !baseLive.isEmpty) ? "即時雷達 + \(res.sourceName)" : res.sourceName
            $0.needsApiKeyHint = res.needsExtendedApiKeyHint
            $0.loadingInitial = false
        }
    }

    private func loadEarlier(mode: AirportScheduleMode) async {
        let currentStart = (mode == .departures ? depFeed.earliestWindowStart : arrFeed.earliestWindowStart)
            ?? AviationAPIService.alignToSixHourWindow(Date(), timezoneId: airport.timezone)
        let prevStart = AviationAPIService.alignToSixHourWindow(
            currentStart.addingTimeInterval(-6 * 3600),
            timezoneId: airport.timezone
        )

        updateFeed(mode) { $0.loadingEarlier = true }

        let res = await AviationAPIService.shared.fetchAirportScheduleWindow(
            airport: airport,
            mode: mode,
            windowStart: prevStart
        )

        updateFeed(mode) {
            $0.flights = mergeAndSortFlights(existing: $0.flights, incoming: res.flights)
            $0.earliestWindowStart = res.windowStart
            if !res.sourceName.isEmpty && $0.sourceName.isEmpty {
                $0.sourceName = res.sourceName
            }
            $0.loadingEarlier = false
        }
    }

    private func loadLater(mode: AirportScheduleMode) async {
        let currentEnd = (mode == .departures ? depFeed.latestWindowEnd : arrFeed.latestWindowEnd)
            ?? AviationAPIService.alignToSixHourWindow(Date(), timezoneId: airport.timezone).addingTimeInterval(6 * 3600)
        let nextStart = AviationAPIService.alignToSixHourWindow(currentEnd, timezoneId: airport.timezone)

        updateFeed(mode) { $0.loadingLater = true }

        let res = await AviationAPIService.shared.fetchAirportScheduleWindow(
            airport: airport,
            mode: mode,
            windowStart: nextStart
        )

        updateFeed(mode) {
            $0.flights = mergeAndSortFlights(existing: $0.flights, incoming: res.flights)
            $0.latestWindowEnd = res.windowEnd
            if res.needsExtendedApiKeyHint {
                $0.needsApiKeyHint = true
            }
            if !res.sourceName.isEmpty && $0.sourceName.isEmpty {
                $0.sourceName = res.sourceName
            }
            $0.loadingLater = false
        }
    }

    private func updateFeed(_ mode: AirportScheduleMode, _ mutate: (inout ScheduleFeedState) -> Void) {
        if mode == .departures {
            mutate(&depFeed)
        } else {
            mutate(&arrFeed)
        }
    }

    /// Merges flight arrays preferring live-tracked / aircraft-type-enriched entries,
    /// then sorts strictly by real UTC Date / Unix timestamp (never by formatted time string).
    private func mergeAndSortFlights(existing: [AirportBoardFlight], incoming: [AirportBoardFlight]) -> [AirportBoardFlight] {
        var map: [String: AirportBoardFlight] = [:]
        for f in existing {
            map[f.dedupeKey] = f
        }
        for f in incoming {
            let key = f.dedupeKey
            if let old = map[key] {
                // Keep richer entry (prefer LIVE > has aircraft type > has eventDate)
                let oldScore = (old.isLive ? 4 : 0) + (old.aircraftType != "—" ? 2 : 0) + (old.eventDate != nil ? 1 : 0)
                let newScore = (f.isLive ? 4 : 0) + (f.aircraftType != "—" ? 2 : 0) + (f.eventDate != nil ? 1 : 0)
                if newScore > oldScore {
                    map[key] = f
                }
            } else {
                map[key] = f
            }
        }
        return map.values.sorted {
            ($0.eventDate ?? .distantFuture).timeIntervalSince1970 < ($1.eventDate ?? .distantFuture).timeIntervalSince1970
        }
    }

    // MARK: - Tab 1: General

    private var generalTabContent: some View {
        VStack(spacing: 10) {
            let photos = board?.photos ?? []
            if loading && photos.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("載入機場實景照片...")
                        .font(.system(size: 12))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 150)
                .background(FR24Theme.surfaceSubtle)
            } else if !photos.isEmpty {
                ZStack(alignment: .bottom) {
                    TabView(selection: $photoIdx) {
                        ForEach(Array(photos.enumerated()), id: \.element.id) { idx, ph in
                            AsyncImage(url: ph.url) { phase in
                                if case .success(let img) = phase {
                                    img.resizable().aspectRatio(contentMode: .fill).frame(height: 162).clipped()
                                } else {
                                    FR24Theme.surfaceSubtle
                                }
                            }
                            .tag(idx)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
                    .frame(height: 162)

                    if let cur = photos.indices.contains(photoIdx) ? photos[photoIdx] : photos.first {
                        HStack {
                            Image(systemName: "camera.fill").foregroundColor(.white).font(.system(size: 10))
                            Text("\(cur.caption) · © \(cur.credit)")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Spacer()
                            if photos.count > 1 {
                                Text("\(photoIdx + 1)/\(photos.count)")
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(.white)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .top, endPoint: .bottom))
                    }
                }
            }

            VStack(spacing: 0) {
                let m = board?.metar
                HStack(spacing: 0) {
                    VStack(spacing: 5) {
                        Image(systemName: weatherSymbol(wx: m?.wxString, cat: m?.flightCategory))
                            .font(.system(size: 22))
                            .foregroundColor(weatherColor(wx: m?.wxString, cat: m?.flightCategory))
                        Text(weatherDesc(wx: m?.wxString, cat: m?.flightCategory))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(FR24Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text("CONDITIONS")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(FR24Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)

                    Divider()

                    VStack(spacing: 5) {
                        Image(systemName: "thermometer.medium")
                            .font(.system(size: 18))
                            .foregroundColor(Color(hex: 0xD97706))
                        Text(UnitFormatter.formatTemperature(m?.tempC, units: units))
                            .font(.system(size: 17, weight: .heavy, design: .monospaced))
                            .foregroundColor(FR24Theme.textPrimary)
                            .lineLimit(1)
                        Text("TEMPERATURE")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(FR24Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)

                    Divider()

                    VStack(spacing: 5) {
                        Image(systemName: "location.north.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(FR24Theme.brandBlue)
                            .rotationEffect(.degrees(Double(m?.windDir ?? 0)))
                            .frame(width: 24, height: 24)
                            .background(FR24Theme.skyBg)
                            .clipShape(Circle())
                        Text(UnitFormatter.formatSpeed(m?.windSpeedKt, units: units))
                            .font(.system(size: 12, weight: .heavy, design: .monospaced))
                            .foregroundColor(FR24Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(m?.windDir != nil ? "\(m!.windDir!)° WIND" : "WIND")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundColor(FR24Theme.textSecondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .background(Color.white)

                Divider()

                Button {
                    withAnimation { metarExpanded.toggle() }
                } label: {
                    HStack {
                        Label("More weather & METAR", systemImage: "wind")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(FR24Theme.textPrimary)
                        Spacer()
                        Image(systemName: metarExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(FR24Theme.textSecondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(FR24Theme.background.opacity(0.6))
                }

                if metarExpanded, let m = board?.metar {
                    VStack(spacing: 8) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                            miniWeatherBox("DEWPOINT", UnitFormatter.formatTemperature(m.dewpointC, units: units))
                            miniWeatherBox("VISIBILITY", m.visibilitySm.map { "\($0) sm" } ?? "—")
                            miniWeatherBox("QNH", m.altimeterHpa.map { "\($0)" } ?? "—")
                            miniWeatherBox("CATEGORY", m.flightCategory ?? "—")
                        }
                        if let raw = m.rawMetar {
                            Text(raw)
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundColor(FR24Theme.brandBlue)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(9)
                                .background(FR24Theme.skyBg.opacity(0.5))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(FR24Theme.brandBlue.opacity(0.2), lineWidth: 1))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .background(Color.white)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).stroke(FR24Theme.divider, lineWidth: 1))
            .padding(.horizontal, 12)

            VStack(spacing: 8) {
                accordionSection(
                    title: "DISRUPTIONS",
                    icon: "exclamationmark.triangle.fill",
                    iconColor: (board?.disruptions.delayIndex ?? 0) >= 2.0 ? Color(hex: 0xD97706) : FR24Theme.green,
                    badge: board.map { String(format: "Index %.1f / 5.0", $0.disruptions.delayIndex) },
                    isOpen: $openDisruptions
                ) {
                    if let d = board?.disruptions {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(d.status)
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundColor(FR24Theme.textPrimary)
                            if d.messages.isEmpty {
                                Text("目前無重大流量管制或延誤警報，起降運作正常。")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(FR24Theme.textSecondary)
                            } else {
                                ForEach(d.messages, id: \.self) { msg in
                                    Text("⚠ \(msg)")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundColor(Color(hex: 0x92400E))
                                        .padding(8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(FR24Theme.amberBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }
                    }
                }

                accordionSection(
                    title: "LATEST EVENTS",
                    icon: "antenna.radiowaves.left.and.right",
                    iconColor: FR24Theme.brandBlue,
                    badge: nil,
                    isOpen: $openEvents
                ) {
                    if let events = board?.latestEvents, !events.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(events) { ev in
                                HStack(alignment: .top, spacing: 7) {
                                    Circle()
                                        .fill(ev.type == "delay" || ev.type == "weather-alert" ? Color(hex: 0xF59E0B) : FR24Theme.green)
                                        .frame(width: 7, height: 7)
                                        .padding(.top, 4)
                                    Text(ev.text)
                                        .font(.system(size: 11.5))
                                        .foregroundColor(FR24Theme.textPrimary)
                                }
                            }
                        }
                    } else {
                        Text("暫無最新機場事件")
                            .font(.system(size: 11.5))
                            .foregroundColor(FR24Theme.textSecondary)
                    }
                }

                accordionSection(
                    title: "AIRPORT STATISTICS (LAST 7 DAYS)",
                    icon: "chart.bar.fill",
                    iconColor: FR24Theme.green,
                    badge: nil,
                    isOpen: $openStats
                ) {
                    if let st = board?.stats {
                        HStack(spacing: 8) {
                            statCard("準點率", st.onTimePct.map { "\($0)%" } ?? "—", FR24Theme.green)
                            statCard("延誤班次", "\(st.delayedCount)", Color(hex: 0xD97706))
                            statCard("即時追蹤", "\(st.liveAirborneCount + st.onGroundCount)", FR24Theme.brandBlue)
                        }
                    }
                }

                accordionSection(
                    title: "AIRPORT & RUNWAY DETAILS",
                    icon: "info.circle.fill",
                    iconColor: FR24Theme.brandBlue,
                    badge: nil,
                    isOpen: $openRunways
                ) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let rws = board?.runways, !rws.isEmpty {
                            ForEach(rws) { rw in
                                HStack {
                                    Text(rw.designation)
                                        .font(.system(size: 11, weight: .black, design: .monospaced))
                                        .foregroundColor(FR24Theme.brandBlue)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(FR24Theme.skyBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 5))

                                    Text(rw.surface)
                                        .font(.system(size: 10.5))
                                        .foregroundColor(FR24Theme.textSecondary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)

                                    Spacer()

                                    Text(units.altitude == .ft
                                         ? "\(rw.lengthFt.formatted()) × \(rw.widthFt) ft"
                                         : "\(rw.lengthM.formatted()) × \(rw.widthM) m")
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundColor(FR24Theme.textPrimary)
                                        .lineLimit(1)
                                }
                                .padding(8)
                                .background(FR24Theme.background)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        } else {
                            Text("NOAA 跑道資料載入中或暫無紀錄")
                                .font(.system(size: 11.5))
                                .foregroundColor(FR24Theme.textSecondary)
                        }

                        if let freqs = board?.freqs {
                            Text("ATC Frequencies: \(freqs)")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(FR24Theme.textSecondary)
                                .padding(.top, 2)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
        }
    }

    // MARK: - Tabs 2 & 3: Paginated Multi-Day Departures / Arrivals

    private func paginatedScheduleView(mode: AirportScheduleMode, feed: ScheduleFeedState) -> some View {
        VStack(spacing: 0) {
            // 1. Horizontal Multi-Day Date Switcher (昨天 / 今天 / 明天 / 後天 / 未來 7 天)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(dayOffsets, id: \.self) { offset in
                        let selected = feed.selectedDayOffset == offset
                        let info = dayChipInfo(offset: offset)
                        Button {
                            expandedRowId = nil
                            Task { await loadDay(offset: offset, mode: mode) }
                        } label: {
                            VStack(spacing: 1.5) {
                                Text(info.title)
                                    .font(.system(size: 10.5, weight: selected ? .heavy : .bold))
                                Text(info.dateLabel)
                                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                    .opacity(selected ? 0.92 : 0.72)
                            }
                            .foregroundColor(selected ? .white : FR24Theme.textPrimary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(selected ? FR24Theme.brandBlue : Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(selected ? FR24Theme.brandBlue : FR24Theme.divider, lineWidth: 1)
                            )
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
            }
            .background(FR24Theme.background)

            // Active Window Status Bar
            if let start = feed.earliestWindowStart, let end = feed.latestWindowEnd {
                HStack(spacing: 6) {
                    Text("範圍 \(windowSummaryText(start: start, end: end))")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(FR24Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Spacer()
                    if !feed.sourceName.isEmpty {
                        Text(feed.sourceName)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(FR24Theme.brandBlue)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(FR24Theme.skyBg)
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 7)
            }

            // 2. Load Earlier Button (載入更早航班)
            Button {
                Task { await loadEarlier(mode: mode) }
            } label: {
                HStack(spacing: 6) {
                    if feed.loadingEarlier {
                        ProgressView().scaleEffect(0.75)
                    } else {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 13))
                    }
                    Text(loadEarlierLabel(start: feed.earliestWindowStart))
                        .font(.system(size: 11.5, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundColor(FR24Theme.brandBlue)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(FR24Theme.brandBlue.opacity(0.35), lineWidth: 1))
            }
            .disabled(feed.loadingEarlier || feed.loadingInitial)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            // 3. Flight Rows (with Cross-Day Date Headers)
            if (loading || feed.loadingInitial) && feed.flights.isEmpty {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("載入真實時刻表與即時雷達數據...")
                        .font(.system(size: 12))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 160)
            } else if feed.flights.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: feed.needsApiKeyHint ? "key.fill" : "calendar.badge.clock")
                        .font(.system(size: 24))
                        .foregroundColor(feed.needsApiKeyHint ? FR24Theme.amberText : FR24Theme.textSecondary)
                    Text(feed.needsApiKeyHint
                         ? "免費公開班表目前已開放至未來 2–3 天"
                         : "此時段無公開航班排程（可點上方「載入更早」或下方「載入未來更多」）")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(FR24Theme.textPrimary)
                        .multilineTextAlignment(.center)
                    if feed.needsApiKeyHint {
                        Text("若需查詢全球機場 4–7 天後的未來班表，可前往「設定 → 進階未來班表 API（AeroDataBox）」填入免費 RapidAPI Key 立即解鎖（香港 HKG 機場免 Key 支援至 14 天）。")
                            .font(.system(size: 11))
                            .foregroundColor(FR24Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))
                .padding(.horizontal, 12)
            } else {
                let rows = feed.flights
                LazyVStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                        let dayKey = rowDayKey(row.eventDate)
                        let prevDayKey = idx > 0 ? rowDayKey(rows[idx - 1].eventDate) : nil
                        if let dk = dayKey, (idx == 0 || dk != prevDayKey) {
                            HStack(spacing: 6) {
                                Image(systemName: "calendar")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(FR24Theme.brandBlue)
                                Text(dayBannerTitle(for: row.eventDate))
                                    .font(.system(size: 10.5, weight: .heavy))
                                    .foregroundColor(FR24Theme.textPrimary)
                                Spacer()
                                Text("\(airport.iata) 當地時間")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundColor(FR24Theme.textSecondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(FR24Theme.surfaceSubtle)
                        }

                        flightScheduleRow(row: row, mode: mode)
                        Divider()
                    }
                }
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))
                .padding(.horizontal, 12)
            }

            // Optional hint banner when scrolling past +3d into unconfigured future window
            if feed.needsApiKeyHint && !feed.flights.isEmpty {
                HStack(spacing: 7) {
                    Image(systemName: "info.circle.fill").foregroundColor(FR24Theme.brandBlue)
                    Text("更遠的 +4～+7 天全球班表可在「設定」填入免費 AeroDataBox Key 解鎖。")
                        .font(.system(size: 10.5))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FR24Theme.skyBg.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }

            // 4. Load Later Button (載入未來更多航班)
            Button {
                Task { await loadLater(mode: mode) }
            } label: {
                HStack(spacing: 6) {
                    if feed.loadingLater {
                        ProgressView().tint(.white).scaleEffect(0.75)
                    } else {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 13))
                    }
                    Text(loadLaterLabel(end: feed.latestWindowEnd))
                        .font(.system(size: 11.5, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(FR24Theme.brandBlue)
                .clipShape(RoundedRectangle(cornerRadius: 11))
            }
            .disabled(feed.loadingLater || feed.loadingInitial)
            .padding(.horizontal, 12)
            .padding(.top, 9)
            .padding(.bottom, 16)
        }
    }

    @ViewBuilder
    private func flightScheduleRow(row: AirportBoardFlight, mode: AirportScheduleMode) -> some View {
        let isOpen = expandedRowId == row.id
        let cityDisplay = AirportLookup.cityName(for: row.otherIata, fallback: row.otherCity)

        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.22)) {
                    expandedRowId = isOpen ? nil : row.id
                }
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        let sched = row.scheduledDate
                        let est = row.estimatedOrActualDate
                        let punct = UnitFormatter.punctuality(scheduled: sched, actualOrEstimated: est)

                        if let s = sched, let e = est, abs(e.timeIntervalSince(s)) >= 300 {
                            HStack(spacing: 3) {
                                Text(UnitFormatter.formatTime(s, units: units, timezoneId: airport.timezone))
                                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                    .strikethrough()
                                    .foregroundColor(FR24Theme.textSecondary)
                                Text(UnitFormatter.formatTime(e, units: units, timezoneId: airport.timezone))
                                    .font(.system(size: 12.5, weight: .black, design: .monospaced))
                                    .foregroundColor(punct?.tone == "red" ? FR24Theme.red : FR24Theme.green)
                            }
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        } else {
                            Text(row.eventDate.map { UnitFormatter.formatTime($0, units: units, timezoneId: airport.timezone) } ?? row.displayTime)
                                .font(.system(size: 13, weight: .black, design: .monospaced))
                                .foregroundColor(FR24Theme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }

                        if let p = punct {
                            Text(p.label)
                                .font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                                .foregroundColor(p.tone == "red" ? FR24Theme.red : (p.tone == "blue" ? FR24Theme.brandBlue : FR24Theme.green))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        } else {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(row.statusColor == "red" ? FR24Theme.red : (row.statusColor == "green" ? FR24Theme.green : Color(hex: 0xF59E0B)))
                                    .frame(width: 6.5, height: 6.5)
                                Text(row.status)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundColor(FR24Theme.textSecondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                        }
                    }
                    .frame(width: 62, alignment: .leading)

                    AirlineLogoView(iata: row.airlineIata, fallback: row.airlineName)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(cityDisplay) (\(row.otherIata))")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(FR24Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        HStack(spacing: 4) {
                            Text(row.iataFlight)
                                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                .foregroundColor(FR24Theme.brandBlue)
                                .lineLimit(1)
                            if row.aircraftType != "—" {
                                Text(row.aircraftType)
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(FR24Theme.textPrimary)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(FR24Theme.background)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(FR24Theme.divider, lineWidth: 0.8))
                            }
                            Text(row.airlineName)
                                .font(.system(size: 9.5))
                                .foregroundColor(FR24Theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // Right Badge: Clearly distinguish ✈ LIVE vs 預計班表 (Scheduled)
                    VStack(alignment: .trailing, spacing: 2) {
                        if row.isLive {
                            Text("✈ LIVE")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(FR24Theme.brandBlue)
                                .clipShape(Capsule())
                            if let alt = row.altFt {
                                Text("\(UnitFormatter.formatAltitudeShort(altFt: alt, isGround: false, units: units)) · \(UnitFormatter.formatSpeed(row.gsKt, units: units))")
                                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                    .foregroundColor(FR24Theme.textSecondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        } else if row.isScheduledOnly || row.status == "Scheduled" {
                            Text("預計班表")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(FR24Theme.amberText)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(FR24Theme.amberBg)
                                .clipShape(Capsule())
                        } else {
                            Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(FR24Theme.textSecondary)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(isOpen ? FR24Theme.background : Color.white)
            }

            if isOpen {
                FlightRowAccordionDetailView(
                    row: row,
                    isDeparture: mode == .departures,
                    units: units,
                    onViewOnMap: {
                        onSelectBoardFlight(row)
                        onClose()
                    }
                )
            }
        }
    }

    // MARK: - Date & Window Formatting Helpers (Strictly in Airport IANA Timezone)

    private func dayChipInfo(offset: Int) -> (title: String, dateLabel: String) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = airportTimeZone
        let target = cal.date(byAdding: .day, value: offset, to: Date()) ?? Date()

        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = airportTimeZone
        df.dateFormat = "MM/dd"
        let dLabel = df.string(from: target)

        let title: String
        switch offset {
        case -1: title = "昨天"
        case 0: title = "今天"
        case 1: title = "明天"
        case 2: title = "後天"
        default:
            let wd = cal.component(.weekday, from: target)
            let names = ["", "週日", "週一", "週二", "週三", "週四", "週五", "週六"]
            title = (wd >= 1 && wd <= 7) ? names[wd] : "+\(offset)天"
        }
        return (title, dLabel)
    }

    private func rowDayKey(_ date: Date?) -> String? {
        guard let date else { return nil }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = airportTimeZone
        df.dateFormat = "yyyy-MM-dd"
        return df.string(from: date)
    }

    private func dayBannerTitle(for date: Date?) -> String {
        guard let date else { return "航班時刻" }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = airportTimeZone
        df.dateFormat = "MM/dd (EEE)"
        return df.string(from: date)
    }

    private func windowSummaryText(start: Date, end: Date) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = airportTimeZone
        df.dateFormat = "MM/dd HH:mm"
        return "\(df.string(from: start)) → \(df.string(from: end))"
    }

    private func loadEarlierLabel(start: Date?) -> String {
        guard let start else { return "載入更早航班 (Load Earlier)" }
        let prev = start.addingTimeInterval(-6 * 3600)
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = airportTimeZone
        df.dateFormat = "MM/dd HH:mm"
        let endDf = DateFormatter()
        endDf.locale = Locale(identifier: "en_US_POSIX")
        endDf.timeZone = airportTimeZone
        endDf.dateFormat = "HH:mm"
        return "載入更早航班（\(df.string(from: prev)) – \(endDf.string(from: start))）"
    }

    private func loadLaterLabel(end: Date?) -> String {
        guard let end else { return "載入未來更多航班 (Load Later)" }
        let nextEnd = end.addingTimeInterval(6 * 3600)
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = airportTimeZone
        df.dateFormat = "MM/dd HH:mm"
        let endDf = DateFormatter()
        endDf.locale = Locale(identifier: "en_US_POSIX")
        endDf.timeZone = airportTimeZone
        endDf.dateFormat = "HH:mm"
        return "載入未來更多航班（\(df.string(from: end)) – \(endDf.string(from: nextEnd))）"
    }

    // MARK: - Tab 4: On Ground

    private var onGroundListView: some View {
        let list = board?.onGround ?? []
        return Group {
            if loading && board == nil {
                ProgressView().frame(maxWidth: .infinity, minHeight: 160)
            } else if list.isEmpty {
                Text("目前機場地面暫無開啟 ADS-B 的滑行／停機坪飛機。")
                    .font(.system(size: 12))
                    .foregroundColor(FR24Theme.textSecondary)
                    .padding(28)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(list) { ac in
                        Button {
                            onSelectGroundAircraft(ac)
                            onClose()
                        } label: {
                            HStack(spacing: 9) {
                                AirlineLogoView(iata: ac.airlineIata, fallback: ac.airlineName)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 5) {
                                        Text(ac.iataFlight ?? ac.callsign)
                                            .font(.system(size: 13, weight: .heavy, design: .monospaced))
                                            .foregroundColor(FR24Theme.textPrimary)
                                        if ac.aircraftType != "—" {
                                            Text(ac.aircraftType)
                                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                .foregroundColor(FR24Theme.textPrimary)
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(FR24Theme.background)
                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                        }
                                        if let reg = ac.registration {
                                            Text(reg)
                                                .font(.system(size: 9.5, weight: .black, design: .monospaced))
                                                .foregroundColor(FR24Theme.brandBlue)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(FR24Theme.skyBg)
                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                        }
                                    }
                                    Text("\(ac.aircraftDesc.isEmpty ? ac.airlineName : ac.aircraftDesc) · \(ac.hex.uppercased())")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(FR24Theme.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(ac.status)
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundColor(ac.status == "Taxiing" ? Color(hex: 0x92400E) : FR24Theme.textSecondary)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(ac.status == "Taxiing" ? FR24Theme.amberBg : FR24Theme.background)
                                        .clipShape(Capsule())
                                    Text(UnitFormatter.formatSpeed(ac.gsKt, units: units))
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundColor(FR24Theme.textSecondary)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color.white)
                        }
                        Divider()
                    }
                }
                .background(Color.white)
            }
        }
    }

    // MARK: - UI Helpers

    private func airportTabButton(_ target: AirportTab, icon: String, count: Int?) -> some View {
        let active = tab == target
        return Button {
            tab = target
            expandedRowId = nil
        } label: {
            VStack(spacing: 3) {
                Rectangle()
                    .fill(active ? FR24Theme.brandBlue : .clear)
                    .frame(height: 2.5)
                    .padding(.horizontal, 10)
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                Text(count != nil ? "\(target.rawValue) (\(count!))" : target.rawValue)
                    .font(.system(size: 9.5, weight: active ? .heavy : .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundColor(active ? FR24Theme.brandBlue : FR24Theme.textSecondary)
            .frame(maxWidth: .infinity)
        }
    }

    private func accordionSection<Content: View>(
        title: String,
        icon: String,
        iconColor: Color,
        badge: String?,
        isOpen: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 0) {
            Button {
                withAnimation { isOpen.wrappedValue.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: icon).font(.system(size: 13)).foregroundColor(iconColor)
                    Text(title)
                        .font(.system(size: 10.5, weight: .heavy))
                        .foregroundColor(FR24Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Spacer()
                    if let badge {
                        Text(badge)
                            .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                            .foregroundColor(Color(hex: 0x92400E))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(FR24Theme.amberBg)
                            .clipShape(Capsule())
                    }
                    Image(systemName: isOpen.wrappedValue ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            if isOpen.wrappedValue {
                Divider()
                content()
                    .padding(12)
            }
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))
    }

    private func miniWeatherBox(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 8.5, weight: .bold)).foregroundColor(FR24Theme.textSecondary)
            Text(value).font(.system(size: 11, weight: .heavy, design: .monospaced)).foregroundColor(FR24Theme.textPrimary).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(FR24Theme.background)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func statCard(_ label: String, _ val: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.system(size: 9.5, weight: .bold)).foregroundColor(FR24Theme.textSecondary)
            Text(val).font(.system(size: 15, weight: .black, design: .monospaced)).foregroundColor(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(FR24Theme.background)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(FR24Theme.divider, lineWidth: 1))
    }

    private func weatherSymbol(wx: String?, cat: String?) -> String {
        let s = "\(wx ?? "") \(cat ?? "")".uppercased()
        if s.contains("RA") || s.contains("SH") || s.contains("TS") { return "cloud.rain.fill" }
        if s.contains("BR") || s.contains("FG") || s.contains("MVFR") || s.contains("IFR") { return "cloud.fill" }
        return "sun.max.fill"
    }

    private func weatherColor(wx: String?, cat: String?) -> Color {
        let s = "\(wx ?? "") \(cat ?? "")".uppercased()
        if s.contains("RA") || s.contains("SH") || s.contains("TS") { return FR24Theme.brandBlue }
        if s.contains("BR") || s.contains("FG") || s.contains("MVFR") || s.contains("IFR") { return FR24Theme.textSecondary }
        return Color(hex: 0xF59E0B)
    }

    private func weatherDesc(wx: String?, cat: String?) -> String {
        let s = (wx ?? "").uppercased()
        if s.contains("TS") { return "Thunderstorm" }
        if s.contains("SHRA") { return "Rain Showers" }
        if s.contains("RA") { return "Rain" }
        if s.contains("FG") { return "Fog" }
        if cat == "VFR" { return "Clear / VFR" }
        if cat == "MVFR" { return "Cloudy / MVFR" }
        if cat == "IFR" || cat == "LIFR" { return "Low Ceiling" }
        return "Fair"
    }
}

// MARK: - Airline Logo & In-Place Accordion Detail Card

private struct AirlineLogoView: View {
    let iata: String?
    let fallback: String

    var body: some View {
        if let iata, !iata.isEmpty, let url = URL(string: "https://pics.avs.io/64/64/\(iata).png") {
            AsyncImage(url: url) { phase in
                if case .success(let img) = phase {
                    img.resizable()
                        .aspectRatio(contentMode: .fit)
                        .padding(2)
                        .frame(width: 28, height: 28)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(FR24Theme.divider, lineWidth: 1))
                } else {
                    monogramBox
                }
            }
        } else {
            monogramBox
        }
    }

    private var monogramBox: some View {
        Text(String((iata ?? fallback).prefix(2)).uppercased())
            .font(.system(size: 10, weight: .black, design: .monospaced))
            .foregroundColor(FR24Theme.brandBlue)
            .frame(width: 28, height: 28)
            .background(FR24Theme.skyBg)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(FR24Theme.divider, lineWidth: 1))
    }
}

private struct FlightRowAccordionDetailView: View {
    let row: AirportBoardFlight
    let isDeparture: Bool
    let units: UnitSettingsSnapshot
    let onViewOnMap: () -> Void

    @State private var details: FlightDetails? = nil
    @State private var loading: Bool = true
    @State private var photoIdx: Int = 0

    var body: some View {
        VStack(spacing: 10) {
            if loading && details == nil {
                HStack(spacing: 6) {
                    ProgressView().scaleEffect(0.85)
                    Text("載入航班詳情與實拍照片...")
                        .font(.system(size: 11.5))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .padding(.vertical, 14)
            } else {
                let photos = details?.photos ?? []
                if !photos.isEmpty {
                    ZStack(alignment: .bottom) {
                        TabView(selection: $photoIdx) {
                            ForEach(Array(photos.enumerated()), id: \.element.id) { idx, ph in
                                AsyncImage(url: ph.largeURL) { phase in
                                    if case .success(let img) = phase {
                                        img.resizable().aspectRatio(contentMode: .fill).frame(height: 140).clipped()
                                    } else {
                                        FR24Theme.surfaceSubtle
                                    }
                                }
                                .tag(idx)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
                        .frame(height: 140)

                        if let cur = photos.indices.contains(photoIdx) ? photos[photoIdx] : photos.first {
                            HStack {
                                Image(systemName: "camera.fill").foregroundColor(.white).font(.system(size: 9.5))
                                Text("© \(cur.photographer) · \(cur.source)")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Spacer()
                                if photos.count > 1 {
                                    Text("\(photoIdx + 1)/\(photos.count)")
                                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                        .foregroundColor(.white)
                                }
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .top, endPoint: .bottom))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(FR24Theme.divider, lineWidth: 1))
                }

                let depPunct = UnitFormatter.punctuality(
                    scheduled: details?.times?.depScheduled,
                    actualOrEstimated: details?.times?.depActual ?? details?.times?.depEstimated
                )
                let arrPunct = UnitFormatter.punctuality(
                    scheduled: details?.times?.arrScheduled,
                    actualOrEstimated: details?.times?.arrActual ?? details?.times?.arrEstimated
                )
                let activePunct = isDeparture ? depPunct : arrPunct

                HStack(spacing: 6) {
                    timeCol("SCHEDULED DEP", UnitFormatter.formatTime(details?.times?.depScheduled, units: units, timezoneId: details?.route?.origin?.timezone), FR24Theme.textPrimary)
                    timeCol("ACTUAL / EST DEP", UnitFormatter.formatTime(details?.times?.depActual ?? details?.times?.depEstimated, units: units, timezoneId: details?.route?.origin?.timezone), depPunct?.tone == "red" ? FR24Theme.red : FR24Theme.green)
                    timeCol("EST / SCHED ARR", UnitFormatter.formatTime(details?.times?.arrEstimated ?? details?.times?.arrScheduled, units: units, timezoneId: details?.route?.destination?.timezone), arrPunct?.tone == "red" ? FR24Theme.red : FR24Theme.textPrimary)
                }

                HStack(spacing: 6) {
                    Text("STATUS")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(FR24Theme.textSecondary)
                    Spacer()
                    if let p = activePunct {
                        Text(p.label)
                            .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                            .foregroundColor(p.tone == "red" ? FR24Theme.red : (p.tone == "blue" ? FR24Theme.brandBlue : FR24Theme.green))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(p.tone == "red" ? FR24Theme.redBg : (p.tone == "blue" ? FR24Theme.skyBg : FR24Theme.greenBg))
                            .clipShape(Capsule())
                    }
                    Text(details?.flightStatus ?? row.status)
                        .font(.system(size: 11.5, weight: .heavy))
                        .foregroundColor(FR24Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(FR24Theme.background)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(FR24Theme.divider, lineWidth: 1))

                // Incoming Plane (Previous Leg of This Airframe)
                if let inc = details?.incomingFlight {
                    let incPunct = UnitFormatter.punctuality(scheduled: inc.scheduledArrival, actualOrEstimated: inc.estimatedArrival)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                                .font(.system(size: 11))
                                .foregroundColor(FR24Theme.brandBlue)
                            Text("前序航班 (Incoming Plane)")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundColor(FR24Theme.textPrimary)
                            Spacer()
                            if let p = incPunct {
                                Text(p.label)
                                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                    .foregroundColor(p.tone == "red" ? FR24Theme.red : FR24Theme.green)
                            }
                        }
                        Text("\(inc.ident) · \(inc.originCity) (\(inc.originIata)) → \(inc.destCity) (\(inc.destIata)) · \(inc.status)")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(FR24Theme.brandBlue)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(FR24Theme.skyBg.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(FR24Theme.brandBlue.opacity(0.25), lineWidth: 1))
                }

                let reg = details?.airframe.registration ?? row.registration ?? "—"
                let acType = details?.aircraftType ?? row.aircraftType
                let fullModel = details?.airframe.fullModel ?? (row.aircraftDesc.isEmpty ? acType : row.aircraftDesc)
                let orig = details?.route?.origin
                let dest = details?.route?.destination

                VStack(spacing: 8) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("EQUIPMENT").font(.system(size: 8.5, weight: .bold)).foregroundColor(FR24Theme.textSecondary)
                            HStack(spacing: 4) {
                                Text(acType).font(.system(size: 11, weight: .heavy, design: .monospaced)).foregroundColor(FR24Theme.textPrimary)
                                if reg != "—" {
                                    Text(reg)
                                        .font(.system(size: 10, weight: .black, design: .monospaced))
                                        .foregroundColor(FR24Theme.brandBlue)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(FR24Theme.skyBg)
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                }
                            }
                        }
                        metaCell("CALLSIGN / FLIGHT", "\(row.callsign) / \(details?.callsignIata ?? row.iataFlight)", mono: true)
                        metaCell("AIRLINE", details?.airlineName ?? row.airlineName)
                        metaCell("AIRCRAFT", fullModel)
                        metaCell("CATEGORY", GeoUtils.heavyTypes.contains(acType) ? "Heavy Passenger" : "Commercial Passenger")
                        metaCell(isDeparture ? "DEP RUNWAY" : "ARR RUNWAY", (isDeparture ? details?.depRunway : details?.arrRunway) ?? "—", mono: true)
                    }

                    let gateItems: [String] = {
                        var arr: [String] = []
                        if isDeparture {
                            if let t = orig?.terminal, !t.isEmpty { arr.append("T\(t)") }
                            if let g = orig?.gate, !g.isEmpty { arr.append("Gate \(g)") }
                        } else {
                            if let t = dest?.terminal, !t.isEmpty { arr.append("T\(t)") }
                            if let g = dest?.gate, !g.isEmpty { arr.append("Gate \(g)") }
                            if let b = dest?.baggage, !b.isEmpty { arr.append("Belt \(b)") }
                        }
                        return arr
                    }()

                    if !gateItems.isEmpty {
                        Divider()
                        HStack {
                            Text(isDeparture ? "出發航廈 / 登機門" : "抵達航廈 / 門 / 轉盤")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(FR24Theme.textSecondary)
                            Spacer()
                            Text(gateItems.joined(separator: " · "))
                                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                .foregroundColor(FR24Theme.brandBlue)
                        }
                    }
                }
                .padding(10)
                .background(FR24Theme.background)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(FR24Theme.divider, lineWidth: 1))

                Button(action: onViewOnMap) {
                    Label(row.isLive ? "在地圖上即時追蹤此航班" : "在地圖上查看此航班", systemImage: "mappin.and.ellipse")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(FR24Theme.brandBlue)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white)
        .task(id: row.callsign) {
            loading = true
            details = await AviationAPIService.shared.fetchFlightDetails(
                callsign: row.callsign,
                hex: row.hex,
                registration: row.registration
            )
            loading = false
        }
    }

    private func timeCol(_ label: String, _ val: String, _ color: Color) -> some View {
        VStack(spacing: 3) {
            Text(label)
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(FR24Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(val)
                .font(.system(size: 12, weight: .heavy, design: .monospaced))
                .foregroundColor(color)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(FR24Theme.background)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(FR24Theme.divider, lineWidth: 1))
    }

    private func metaCell(_ title: String, _ value: String, mono: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 8.5, weight: .bold)).foregroundColor(FR24Theme.textSecondary)
            Text(value)
                .font(mono ? .system(size: 11, weight: .heavy, design: .monospaced) : .system(size: 11, weight: .bold))
                .foregroundColor(FR24Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }
}
