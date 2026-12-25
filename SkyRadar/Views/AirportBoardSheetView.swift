import SwiftUI

struct AirportBoardSheetView: View {
    let airport: MajorAirportPin
    let units: UnitSettingsSnapshot
    let onSelectBoardFlight: (AirportBoardFlight) -> Void
    let onSelectGroundAircraft: (AirportOnGroundAircraft) -> Void
    let onClose: () -> Void

    enum AirportTab: String, CaseIterable {
        case general = "General"
        case departures = "Departures"
        case arrivals = "Arrivals"
        case onGround = "On ground"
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

    private var elevDisplay: String {
        guard let m = board?.elevationM else { return "Elev. —" }
        if units.altitude == .ft {
            return "Elev. \(Int((Double(m) / 0.3048).rounded())) ft"
        }
        return "Elev. \(m) m"
    }

    var body: some View {
        VStack(spacing: 0) {
            // Fixed Deep Charcoal Header (#2A2C2E)
            VStack(spacing: 6) {
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: 38, height: 4)
                    .padding(.top, 8)

                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text(airport.countryFlag).font(.system(size: 15))
                            Text(airport.name)
                                .font(.system(size: 15, weight: .heavy))
                                .foregroundColor(FR24Theme.yellow)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }

                        HStack(spacing: 5) {
                            Text("\(airport.iata) / \(airport.icao)")
                                .fontWeight(.heavy)
                                .foregroundColor(.white)
                            Text("|").foregroundColor(.gray)
                            Text("\(UnitFormatter.formatTime(Date(), units: units, timezoneId: airport.timezone)) LT")
                            Text("|").foregroundColor(.gray)
                            Text(UnitFormatter.formatDateShort(Date(), timezoneId: airport.timezone))
                            Text("|").foregroundColor(.gray)
                            Text(elevDisplay)
                        }
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(Color.white.opacity(0.85))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 6) {
                        Button {
                            Task { await loadBoard() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(loading ? FR24Theme.yellow : .white)
                                .frame(width: 30, height: 30)
                                .background(Color.white.opacity(0.12))
                                .clipShape(Circle())
                        }
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 30, height: 30)
                                .background(Color.white.opacity(0.12))
                                .clipShape(Circle())
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
            .background(FR24Theme.charcoal)

            // Main Light Mode Content (#F4F5F7 / #FFFFFF)
            ScrollView(.vertical, showsIndicators: false) {
                switch tab {
                case .general:
                    generalTabContent
                case .departures:
                    scheduleListView(board?.departures ?? [], mode: .departures)
                case .arrivals:
                    scheduleListView(board?.arrivals ?? [], mode: .arrivals)
                case .onGround:
                    onGroundListView
                }
            }
            .background(FR24Theme.background)

            // Fixed 4-Tab Charcoal Bottom Bar (#2A2C2E)
            HStack(spacing: 0) {
                airportTabButton(.general, icon: "safari.fill", count: nil)
                airportTabButton(.departures, icon: "airplane.departure", count: board?.departures.count)
                airportTabButton(.arrivals, icon: "airplane.arrival", count: board?.arrivals.count)
                airportTabButton(.onGround, icon: "airplane", count: board?.onGround.count)
            }
            .padding(.top, 6)
            .padding(.bottom, 6)
            .background(FR24Theme.charcoal.ignoresSafeArea(edges: .bottom))
        }
        .background(FR24Theme.background)
        .task(id: airport.icao) {
            await loadBoard()
        }
    }

    private func loadBoard() async {
        loading = true
        let data = await AviationAPIService.shared.fetchAirportBoard(airport: airport)
        board = data
        loading = false
    }

    // MARK: - Tab 1: General

    private var generalTabContent: some View {
        VStack(spacing: 10) {
            // Airport Photos Carousel
            let photos = board?.photos ?? []
            if loading && photos.isEmpty {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("載入機場實景照片...")
                        .font(.system(size: 12))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 150)
                .background(Color(hex: 0xE5E7EB))
            } else if !photos.isEmpty {
                ZStack(alignment: .bottom) {
                    TabView(selection: $photoIdx) {
                        ForEach(Array(photos.enumerated()), id: \.element.id) { idx, ph in
                            AsyncImage(url: ph.url) { phase in
                                if case .success(let img) = phase {
                                    img.resizable().aspectRatio(contentMode: .fill).frame(height: 162).clipped()
                                } else {
                                    Color(hex: 0xE5E7EB)
                                }
                            }
                            .tag(idx)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
                    .frame(height: 162)

                    if let cur = photos.indices.contains(photoIdx) ? photos[photoIdx] : photos.first {
                        HStack {
                            Image(systemName: "camera.fill").foregroundColor(FR24Theme.yellow).font(.system(size: 10))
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
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                    }
                }
            }

            // 3-Column Light Gray Weather Card + Expandable More weather & METAR
            VStack(spacing: 0) {
                let m = board?.metar
                HStack(spacing: 0) {
                    // Conditions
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

                    // Temperature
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

                    // Wind with rotating directional arrow
                    VStack(spacing: 5) {
                        Image(systemName: "location.north.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(FR24Theme.blue)
                            .rotationEffect(.degrees(Double(m?.windDir ?? 0)))
                            .frame(width: 24, height: 24)
                            .background(Color.white)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(FR24Theme.divider, lineWidth: 1))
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
                .background(FR24Theme.background.opacity(0.75))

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
                    .background(Color.white)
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
                                .foregroundColor(FR24Theme.yellow)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(9)
                                .background(FR24Theme.charcoal)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .background(Color.white)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(FR24Theme.divider, lineWidth: 1))
            .padding(.horizontal, 12)

            // 4 Professional Accordions
            VStack(spacing: 8) {
                // 1. DISRUPTIONS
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

                // 2. LATEST EVENTS
                accordionSection(
                    title: "LATEST EVENTS",
                    icon: "antenna.radiowaves.left.and.right",
                    iconColor: FR24Theme.blue,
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

                // 3. AIRPORT STATISTICS (LAST 7 DAYS)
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
                            statCard("即時追蹤", "\(st.liveAirborneCount + st.onGroundCount)", FR24Theme.blue)
                        }
                    }
                }

                // 4. AIRPORT & RUNWAY DETAILS
                accordionSection(
                    title: "AIRPORT & RUNWAY DETAILS",
                    icon: "info.circle.fill",
                    iconColor: FR24Theme.charcoal,
                    badge: nil,
                    isOpen: $openRunways
                ) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let rws = board?.runways, !rws.isEmpty {
                            ForEach(rws) { rw in
                                HStack {
                                    Text(rw.designation)
                                        .font(.system(size: 11, weight: .black, design: .monospaced))
                                        .foregroundColor(FR24Theme.yellow)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(FR24Theme.charcoal)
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

    // MARK: - Tabs 2 & 3: Departures / Arrivals with In-Place Accordion

    private func scheduleListView(_ rows: [AirportBoardFlight], mode: AirportTab) -> some View {
        Group {
            if loading && rows.isEmpty {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("載入真實時刻表與即時雷達數據...")
                        .font(.system(size: 12))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 180)
            } else if rows.isEmpty {
                Text("目前時段無公開即時航班資料")
                    .font(.system(size: 12))
                    .foregroundColor(FR24Theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        let isOpen = expandedRowId == row.id
                        VStack(spacing: 0) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.22)) {
                                    expandedRowId = isOpen ? nil : row.id
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    // Left: Time + colored dot + status
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(row.displayTime)
                                            .font(.system(size: 13, weight: .black, design: .monospaced))
                                            .foregroundColor(FR24Theme.textPrimary)
                                            .lineLimit(1)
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
                                    .frame(width: 56, alignment: .leading)

                                    // Airline Logo
                                    AirlineLogoView(iata: row.airlineIata, fallback: row.airlineName)

                                    // City [IATA] + Flight [Type]
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 3) {
                                            Text(row.otherCity)
                                                .font(.system(size: 12.5, weight: .bold))
                                                .foregroundColor(FR24Theme.textPrimary)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.75)
                                            Text("[\(row.otherIata)]")
                                                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                                .foregroundColor(FR24Theme.textSecondary)
                                                .lineLimit(1)
                                        }
                                        HStack(spacing: 4) {
                                            Text(row.iataFlight)
                                                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                                .foregroundColor(FR24Theme.charcoal)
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

                                    // Right: LIVE Badge + Altitude/Speed subtitle
                                    VStack(alignment: .trailing, spacing: 2) {
                                        if row.isLive {
                                            Text("✈ LIVE")
                                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                                .foregroundColor(FR24Theme.textPrimary)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 2)
                                                .background(FR24Theme.yellow)
                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                            if let alt = row.altFt {
                                                Text("\(UnitFormatter.formatAltitudeShort(altFt: alt, isGround: false, units: units)) · \(UnitFormatter.formatSpeed(row.gsKt, units: units))")
                                                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                                    .foregroundColor(FR24Theme.textSecondary)
                                                    .lineLimit(1)
                                                    .minimumScaleFactor(0.7)
                                            }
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

                            Divider()
                        }
                    }
                }
                .background(Color.white)
            }
        }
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
                                                .foregroundColor(FR24Theme.textPrimary)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(FR24Theme.yellow)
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
                    .fill(active ? FR24Theme.yellow : .clear)
                    .frame(height: 2.5)
                    .padding(.horizontal, 10)
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                Text(count != nil ? "\(target.rawValue) (\(count!))" : target.rawValue)
                    .font(.system(size: 9.5, weight: active ? .heavy : .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundColor(active ? FR24Theme.yellow : Color.white.opacity(0.8))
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
        if s.contains("RA") || s.contains("SH") || s.contains("TS") { return FR24Theme.blue }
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
            .foregroundColor(FR24Theme.charcoal)
            .frame(width: 28, height: 28)
            .background(FR24Theme.background)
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
                                        Color(hex: 0xE5E7EB)
                                    }
                                }
                                .tag(idx)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
                        .frame(height: 140)

                        if let cur = photos.indices.contains(photoIdx) ? photos[photoIdx] : photos.first {
                            HStack {
                                Image(systemName: "camera.fill").foregroundColor(FR24Theme.yellow).font(.system(size: 9.5))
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
                            .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(FR24Theme.divider, lineWidth: 1))
                }

                // 3-Column Time Grid
                HStack(spacing: 6) {
                    timeCol("SCHEDULED DEP", UnitFormatter.formatTime(details?.times?.depScheduled, units: units, timezoneId: details?.route?.origin?.timezone), FR24Theme.textPrimary)
                    timeCol("ACTUAL DEP", UnitFormatter.formatTime(details?.times?.depActual ?? details?.times?.depEstimated, units: units, timezoneId: details?.route?.origin?.timezone), FR24Theme.green)
                    timeCol("SCHEDULED ARR", UnitFormatter.formatTime(details?.times?.arrScheduled, units: units, timezoneId: details?.route?.destination?.timezone), FR24Theme.textPrimary)
                }

                // STATUS bar
                HStack {
                    Text("STATUS")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(FR24Theme.textSecondary)
                    Spacer()
                    Text("\(details?.flightStatus ?? row.status)\(details?.times?.arrEstimated != nil ? " · Est. \(UnitFormatter.formatTime(details?.times?.arrEstimated, units: units, timezoneId: details?.route?.destination?.timezone))" : "")")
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

                // FR24 Metadata Grid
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
                                        .foregroundColor(FR24Theme.textPrimary)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(FR24Theme.yellow)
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

                    Divider()

                    HStack {
                        Text("航廈 / 登機門 / 轉盤")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(FR24Theme.textSecondary)
                        Spacer()
                        Text(isDeparture
                             ? "T \(orig?.terminal ?? "—") · Gate \(orig?.gate ?? "—")"
                             : "T \(dest?.terminal ?? "—") · Gate \(dest?.gate ?? "—") · Belt \(dest?.baggage ?? "—")")
                            .font(.system(size: 11, weight: .heavy, design: .monospaced))
                            .foregroundColor(FR24Theme.textPrimary)
                    }
                }
                .padding(10)
                .background(FR24Theme.background)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(FR24Theme.divider, lineWidth: 1))

                // View on Map CTA
                Button(action: onViewOnMap) {
                    Label(row.isLive ? "在地圖上即時追蹤此航班" : "在地圖上查看此航班", systemImage: "mappin.and.ellipse")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundColor(FR24Theme.yellow)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(FR24Theme.charcoal)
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
