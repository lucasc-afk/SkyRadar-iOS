import SwiftUI

struct FlightBottomSheetView: View {
    let aircraft: Aircraft
    let details: FlightDetails?
    let detailsLoading: Bool
    let liveTrail: [TrailPoint]
    let units: UnitSettingsSnapshot
    let isPinnedLive: Bool
    let isFavorite: Bool
    let isAlertEnabled: Bool
    let backgroundKeepAliveEnabled: Bool
    let followSelected: Bool

    let onTogglePinLive: () -> Void
    let onToggleFavorite: () -> Void
    let onToggleAlerts: () -> Void
    let onToggleFollow: () -> Void
    let onClose: () -> Void

    @State private var expanded: Bool = true
    @State private var photoIndex: Int = 0
    @State private var recentExpanded: Bool = false

    private var origin: AirportEndpoint? { details?.route?.origin }
    private var dest: AirportEndpoint? { details?.route?.destination }
    private var originIata: String { origin?.iata ?? aircraft.fr24Origin ?? "---" }
    private var destIata: String { dest?.iata ?? aircraft.fr24Dest ?? "---" }
    private var originCityName: String { AirportLookup.cityAndCountry(for: originIata, fallbackCity: origin?.city ?? origin?.name, compact: false) }
    private var destCityName: String { AirportLookup.cityAndCountry(for: destIata, fallbackCity: dest?.city ?? dest?.name, compact: false) }
    private var hasRoute: Bool { originIata != "---" || destIata != "---" }

    private var airlineName: String {
        details?.airlineName ??
        details?.airframe.operatorName ??
        aircraft.ownOp ??
        (aircraft.isMilitary ? "Military / Government" : "Live ADS-B Flight")
    }

    private var progress: RouteProgress? {
        GeoUtils.computeRouteProgress(
            origin: origin,
            destination: dest,
            curLat: aircraft.lat,
            curLon: aircraft.lon,
            groundSpeedKt: aircraft.gsKt
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            // Pure White Minimalist Header
            VStack(spacing: 7) {
                Capsule()
                    .fill(Color(hex: 0xCBD5E1))
                    .frame(width: 38, height: 4)
                    .padding(.top, 8)

                if let emText = aircraft.emergencyBannerText {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                        Text(emText)
                            .font(.system(size: 11, weight: .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 10)
                    .background(FR24Theme.red)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(aircraft.displayCallsign)
                                .font(.system(size: 19, weight: .black, design: .monospaced))
                                .foregroundColor(FR24Theme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)

                            if let iata = details?.callsignIata ?? aircraft.fr24Iata,
                               !iata.isEmpty, iata != aircraft.displayCallsign {
                                Text(iata)
                                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                    .foregroundColor(FR24Theme.brandBlue)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(FR24Theme.skyBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                                    .lineLimit(1)
                            }

                            if let t = aircraft.aircraftType, !t.isEmpty {
                                Text(t)
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(FR24Theme.textSecondary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(FR24Theme.surfaceSubtle)
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                                    .lineLimit(1)
                            }
                        }

                        Text("\(airlineName)\(aircraft.registration.map { " · \($0)" } ?? "")")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(FR24Theme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 5) {
                        headerIconButton(
                            systemName: isFavorite ? "star.fill" : "star",
                            fg: isFavorite ? FR24Theme.amberText : FR24Theme.textSecondary,
                            bg: isFavorite ? FR24Theme.amberBg : FR24Theme.surfaceSubtle,
                            action: onToggleFavorite
                        )
                        headerIconButton(
                            systemName: "scope",
                            fg: followSelected ? .white : FR24Theme.textSecondary,
                            bg: followSelected ? FR24Theme.brandBlue : FR24Theme.surfaceSubtle,
                            action: onToggleFollow
                        )
                        headerIconButton(
                            systemName: expanded ? "chevron.down" : "chevron.up",
                            fg: FR24Theme.textSecondary,
                            bg: FR24Theme.surfaceSubtle,
                            action: { withAnimation(.spring(response: 0.28)) { expanded.toggle() } }
                        )
                        headerIconButton(
                            systemName: "xmark",
                            fg: FR24Theme.textSecondary,
                            bg: FR24Theme.surfaceSubtle,
                            action: onClose
                        )
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
            .background(Color.white)
            .overlay(alignment: .bottom) {
                Rectangle().fill(FR24Theme.divider).frame(height: 1)
            }
            .onTapGesture {
                withAnimation(.spring(response: 0.28)) { expanded.toggle() }
            }

            // Clean Pure White / Soft Light Gray Body
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    // 1. Route (Sydney (SYD) -> Melbourne (MEL)) + Schedule
                    routeAndScheduleCard

                    // 2. Primary Live Telemetry Strip (Altitude / Speed / V/S / Heading)
                    quickTelemetryStrip

                    // 3. Prominent Live Activity + Local Notification Alert Row
                    HStack(spacing: 8) {
                        Button(action: onTogglePinLive) {
                            HStack(spacing: 5) {
                                Image(systemName: isPinnedLive ? "pin.slash.fill" : "pin.fill")
                                    .font(.system(size: 12.5, weight: .bold))
                                Text(isPinnedLive ? "Live 追蹤中" : "釘選 Live Activity")
                                    .font(.system(size: 12, weight: .heavy))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10.5)
                            .background(isPinnedLive ? FR24Theme.green : FR24Theme.brandBlue)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .shadow(color: (isPinnedLive ? FR24Theme.green : FR24Theme.brandBlue).opacity(0.22), radius: 4, y: 2)
                        }

                        Button(action: onToggleAlerts) {
                            HStack(spacing: 5) {
                                Image(systemName: isAlertEnabled ? "bell.badge.fill" : "bell")
                                    .font(.system(size: 12.5, weight: .bold))
                                Text(isAlertEnabled ? "已設提醒" : "本機提醒")
                                    .font(.system(size: 12, weight: .heavy))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .foregroundColor(isAlertEnabled ? .white : FR24Theme.brandBlue)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 10.5)
                            .background(isAlertEnabled ? Color(hex: 0x0D9488) : FR24Theme.skyBg)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }

                    if isPinnedLive && !backgroundKeepAliveEnabled {
                        HStack(spacing: 6) {
                            Image(systemName: "bolt.circle.fill")
                                .font(.system(size: 12))
                                .foregroundColor(FR24Theme.amberText)
                            Text("提示：若希望鎖定畫面每 15～30 秒自動更新高度與速度，請至「設定」開啟「背景持續更新」。")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(FR24Theme.amberText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(FR24Theme.amberBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    if expanded {
                        // 3b. Incoming Plane Card (especially valuable for not-yet-departed / turnaround flights)
                        if let incoming = details?.incomingFlight {
                            incomingPlaneCard(incoming)
                        }

                        // 4. Aircraft Type & Registration Profile
                        airframeProfileCard

                        // 5. Real Aircraft Photos Carousel
                        photoCarouselSection

                        // 6. Interactive Speed & Altitude Chart
                        SpeedAltitudeChartView(
                            historicalTrack: details?.track ?? [],
                            liveTrail: liveTrail,
                            currentAltFt: aircraft.numericAltitudeFt,
                            currentGsKt: aircraft.gsKt ?? 0,
                            units: units
                        )

                        // 7. Full Telemetry (TAS, IAS, Mach, Wind, OAT, Squawk, Hex)
                        telemetryCard

                        // 8. Recent Flights Accordion
                        recentFlightsAccordion
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(FR24Theme.background)
        }
        .frame(maxHeight: expanded ? UIScreen.main.bounds.height * 0.70 : 250)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(FR24Theme.divider, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.14), radius: 16, y: -3)
        .onChange(of: aircraft.hex) { _, _ in
            photoIndex = 0
            recentExpanded = false
        }
    }

    // MARK: - Quick 4-Column Telemetry Grid

    private var quickTelemetryStrip: some View {
        HStack(spacing: 6) {
            quickMetricCell(
                label: "高度 ALT",
                value: UnitFormatter.formatAltitude(altFt: aircraft.altBaroFt ?? aircraft.altGeomFt, isGround: aircraft.isOnGround, units: units),
                accent: FR24Theme.brandBlue
            )
            quickMetricCell(
                label: "速度 SPD",
                value: UnitFormatter.formatSpeed(aircraft.gsKt, units: units),
                accent: FR24Theme.brandSky
            )
            quickMetricCell(
                label: "爬升 V/S",
                value: UnitFormatter.formatVerticalSpeed(aircraft.verticalRateFpm, units: units),
                accent: (aircraft.verticalRateFpm ?? 0) > 64 ? FR24Theme.green : ((aircraft.verticalRateFpm ?? 0) < -64 ? FR24Theme.amberText : FR24Theme.textPrimary)
            )
            quickMetricCell(
                label: "航向 HDG",
                value: UnitFormatter.formatHeading(aircraft.effectiveHeading),
                accent: FR24Theme.textPrimary
            )
        }
    }

    private func quickMetricCell(label: String, value: String, accent: Color) -> some View {
        VStack(spacing: 3) {
            Text(label)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundColor(FR24Theme.textSecondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 11.5, weight: .heavy, design: .monospaced))
                .foregroundColor(accent)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(FR24Theme.divider, lineWidth: 1))
    }

    // MARK: - Sections

    private var photoCarouselSection: some View {
        let photos = details?.photos ?? []
        return Group {
            if detailsLoading && photos.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().tint(FR24Theme.brandBlue)
                    Text("載入真實機身實拍照片...")
                        .font(.system(size: 11.5))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 110)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(FR24Theme.divider, lineWidth: 1))
            } else if !photos.isEmpty {
                ZStack(alignment: .bottom) {
                    TabView(selection: $photoIndex) {
                        ForEach(Array(photos.enumerated()), id: \.element.id) { idx, photo in
                            AsyncImage(url: photo.largeURL) { phase in
                                switch phase {
                                case .success(let image):
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(height: 162)
                                        .clipped()
                                case .failure:
                                    Color(hex: 0xE2E8F0)
                                default:
                                    ZStack {
                                        FR24Theme.surfaceSubtle
                                        ProgressView()
                                    }
                                }
                            }
                            .tag(idx)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
                    .frame(height: 162)

                    if let current = photos.indices.contains(photoIndex) ? photos[photoIndex] : photos.first {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(details?.airframe.fullModel ?? aircraft.desc ?? aircraft.classification(operatorName: airlineName))
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text("© \(current.photographer) · \(current.source)")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.white.opacity(0.88))
                                    .lineLimit(1)
                            }
                            Spacer()
                            if photos.count > 1 {
                                Text("\(photoIndex + 1) / \(photos.count)")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color.black.opacity(0.55))
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .top, endPoint: .bottom)
                        )
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(FR24Theme.divider, lineWidth: 1))
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "camera.fill")
                        .foregroundColor(FR24Theme.textSecondary)
                    Text("尚無此機身 (\(aircraft.hex.uppercased())) 公開實拍圖")
                        .font(.system(size: 11.5))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 68)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))
            }
        }
    }

    private var routeAndScheduleCard: some View {
        VStack(spacing: 10) {
            if detailsLoading && !hasRoute {
                HStack(spacing: 6) {
                    ProgressView().scaleEffect(0.85)
                    Text("載入航線、城市名稱與時刻表...")
                        .font(.system(size: 11.5))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .padding(.vertical, 6)
            } else if hasRoute {
                // Full City Name + IATA Route Header (e.g. Sydney (SYD) -> Melbourne (MEL))
                HStack(alignment: .top, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(originCityName)
                            .font(.system(size: 11.5, weight: .heavy))
                            .foregroundColor(FR24Theme.brandBlue)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        Text(originIata)
                            .font(.system(size: 22, weight: .black, design: .monospaced))
                            .foregroundColor(FR24Theme.textPrimary)
                            .lineLimit(1)
                        if let tz = origin?.timezone {
                            Text(tz.split(separator: "/").last.map { String($0).replacingOccurrences(of: "_", with: " ") } ?? "")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(FR24Theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(spacing: 4) {
                        Text((details?.flightStatus ?? (aircraft.isOnGround ? "ON GROUND" : "IN FLIGHT")).uppercased())
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundColor(FR24Theme.green)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(FR24Theme.greenBg)
                            .clipShape(Capsule())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        if let etaMins = progress?.etaMinutes, !aircraft.isOnGround {
                            let liveEta = GeoUtils.liveEstimatedArrivalDate(
                                isOnGround: aircraft.isOnGround,
                                progress: progress,
                                apiEstimated: details?.times?.arrEstimated,
                                apiScheduled: details?.times?.arrScheduled
                            )
                            let etaTimePart = liveEta.map { " · \(UnitFormatter.formatTime($0, units: units, timezoneId: dest?.timezone))" } ?? ""
                            Text("剩餘 \(UnitFormatter.formatEtaMinutes(etaMins))\(etaTimePart)")
                                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                                .foregroundColor(FR24Theme.brandBlue)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                    }
                    .padding(.top, 4)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(destCityName)
                            .font(.system(size: 11.5, weight: .heavy))
                            .foregroundColor(FR24Theme.brandBlue)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        Text(destIata)
                            .font(.system(size: 22, weight: .black, design: .monospaced))
                            .foregroundColor(FR24Theme.textPrimary)
                            .lineLimit(1)
                        if let tz = dest?.timezone {
                            Text(tz.split(separator: "/").last.map { String($0).replacingOccurrences(of: "_", with: " ") } ?? "")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(FR24Theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }

                // Clean Aviation Blue Progress Bar
                VStack(spacing: 4) {
                    GeometryReader { geo in
                        let pct = progress?.percent ?? 0.5
                        ZStack(alignment: .leading) {
                            Capsule().fill(FR24Theme.divider).frame(height: 5)
                            Capsule()
                                .fill(LinearGradient(colors: [FR24Theme.brandBlue, FR24Theme.brandSky], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(12, geo.size.width * pct), height: 5)
                            Image(systemName: "airplane")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(.white)
                                .padding(4.5)
                                .background(FR24Theme.brandBlue)
                                .clipShape(Circle())
                                .shadow(color: FR24Theme.brandBlue.opacity(0.35), radius: 3, y: 1)
                                .offset(x: max(0, min(geo.size.width - 19, geo.size.width * pct - 9.5)))
                        }
                    }
                    .frame(height: 19)

                    if let p = progress {
                        HStack {
                            Text("已飛 \(UnitFormatter.formatDistance(nm: p.flownNm, units: units))")
                            Spacer()
                            Text("總距 \(UnitFormatter.formatDistance(nm: p.totalNm, units: units))")
                            Spacer()
                            Text("剩餘 \(UnitFormatter.formatDistance(nm: p.remainingNm, units: units))")
                        }
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(FR24Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    }
                }

                // Terminal / Gate / Baggage Chips (only shown when real data exists — hidden cleanly if empty)
                let hasOrigGate = !(origin?.terminal ?? "").isEmpty || !(origin?.gate ?? "").isEmpty
                let hasDestGate = !(dest?.terminal ?? "").isEmpty || !(dest?.gate ?? "").isEmpty || !(dest?.baggage ?? "").isEmpty
                if hasOrigGate || hasDestGate {
                    HStack(spacing: 8) {
                        if hasOrigGate {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("出發航廈 / 登機門")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(FR24Theme.textSecondary)
                                HStack(spacing: 4) {
                                    if let t = origin?.terminal, !t.isEmpty {
                                        badgePill("T\(t)", bg: FR24Theme.skyBg, fg: FR24Theme.brandBlue)
                                    }
                                    if let g = origin?.gate, !g.isEmpty {
                                        badgePill("Gate \(g)", bg: .white, fg: FR24Theme.textPrimary, border: true)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(FR24Theme.background)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }

                        if hasDestGate {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("抵達航廈 / 門 / 轉盤")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(FR24Theme.textSecondary)
                                HStack(spacing: 4) {
                                    if let t = dest?.terminal, !t.isEmpty {
                                        badgePill("T\(t)", bg: FR24Theme.skyBg, fg: FR24Theme.brandBlue)
                                    }
                                    if let g = dest?.gate, !g.isEmpty {
                                        badgePill("Gate \(g)", bg: .white, fg: FR24Theme.textPrimary, border: true)
                                    }
                                    if let b = dest?.baggage, !b.isEmpty {
                                        badgePill("Belt \(b)", bg: FR24Theme.greenBg, fg: FR24Theme.green)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(FR24Theme.background)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }

                // Scheduled vs. Actual / Estimated Times with Automatic On Time / Delayed +XXm / Early XXm Badge
                let depPunct = UnitFormatter.punctuality(
                    scheduled: details?.times?.depScheduled,
                    actualOrEstimated: details?.times?.depActual ?? details?.times?.depEstimated
                )
                let arrPunct = UnitFormatter.punctuality(
                    scheduled: details?.times?.arrScheduled,
                    actualOrEstimated: details?.times?.arrActual ?? details?.times?.arrEstimated
                )

                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let p = depPunct {
                            punctualityPill(p)
                        }
                        timeRow("表定起飛", UnitFormatter.formatTime(details?.times?.depScheduled, units: units, timezoneId: origin?.timezone), color: FR24Theme.textPrimary)
                        timeRow("實際/預計", UnitFormatter.formatTime(details?.times?.depActual ?? details?.times?.depEstimated, units: units, timezoneId: origin?.timezone), color: depPunct?.tone == "red" ? FR24Theme.red : FR24Theme.brandBlue)
                    }
                    .padding(8)
                    .background(FR24Theme.background)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    VStack(alignment: .leading, spacing: 4) {
                        if let p = arrPunct {
                            punctualityPill(p)
                        }
                        timeRow("表定抵達", UnitFormatter.formatTime(details?.times?.arrScheduled, units: units, timezoneId: dest?.timezone), color: FR24Theme.textPrimary)
                        timeRow("預計/實際", UnitFormatter.formatTime(details?.times?.arrActual ?? details?.times?.arrEstimated, units: units, timezoneId: dest?.timezone), color: arrPunct?.tone == "red" ? FR24Theme.red : FR24Theme.green)
                    }
                    .padding(8)
                    .background(FR24Theme.background)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            } else {
                HStack {
                    Image(systemName: "airplane").foregroundColor(FR24Theme.brandBlue)
                    Text("查無公開商業航線（私人／通航／軍機常見）")
                        .font(.system(size: 11.5))
                        .foregroundColor(FR24Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer()
                }
            }
        }
        .padding(12)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(FR24Theme.divider, lineWidth: 1))
    }

    private var telemetryCard: some View {
        let windDir = aircraft.windDir ?? details?.weatherFallback?.windDir
        let windSpd = aircraft.windSpeedKt ?? details?.weatherFallback?.windSpeedKt
        let windSrc = (aircraft.windDir != nil || aircraft.windSpeedKt != nil) ? "EHS" : details?.weatherFallback?.source
        let oatC = aircraft.oatC ?? details?.weatherFallback?.oatC
        let oatSrc = aircraft.oatC != nil ? "EHS" : details?.weatherFallback?.source

        let windText: String = {
            if let wd = windDir, let ws = windSpd {
                return "\(String(format: "%03d", Int(wd.rounded())))° / \(UnitFormatter.formatSpeed(ws, units: units))"
            }
            return "—"
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("進階遙測數據 (Telemetry)", systemImage: "waveform.path.ecg")
                    .font(.system(size: 11.5, weight: .heavy))
                    .foregroundColor(FR24Theme.textPrimary)
                    .lineLimit(1)
                Spacer()
                Text(aircraft.sourceDisplay)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundColor(FR24Theme.green)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(FR24Theme.greenBg)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                metricBox("氣壓高度 BARO", UnitFormatter.formatAltitude(altFt: aircraft.altBaroFt, isGround: aircraft.isGroundFlag, units: units), valueColor: FR24Theme.textPrimary)
                metricBox("GPS 幾何高度", UnitFormatter.formatAltitude(altFt: aircraft.altGeomFt, isGround: false, units: units), valueColor: FR24Theme.textPrimary)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                compactBox("地速 GS", UnitFormatter.formatSpeed(aircraft.gsKt, units: units), color: FR24Theme.brandSky)
                compactBox("真空速 TAS", UnitFormatter.formatSpeed(aircraft.tasKt, units: units), color: FR24Theme.textPrimary)
                compactBox("指示 IAS", UnitFormatter.formatSpeed(aircraft.iasKt, units: units), color: FR24Theme.textPrimary)
                compactBox("馬赫 MACH", aircraft.mach.map { String(format: "M %.2f", $0) } ?? "—", color: FR24Theme.brandBlue)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                metricBox("高空風 WIND", windText, badge: windSrc, valueColor: FR24Theme.textPrimary)
                metricBox("機外氣溫 OAT", UnitFormatter.formatTemperature(oatC, units: units), badge: oatSrc, valueColor: FR24Theme.textPrimary)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                compactBox("SQUAWK", aircraft.squawk ?? "—", color: aircraft.isEmergency ? FR24Theme.red : FR24Theme.textPrimary)
                compactBox("ICAO HEX", aircraft.hex.uppercased(), color: FR24Theme.textPrimary)
                compactBox("座標", String(format: "%.2f, %.2f", aircraft.lat, aircraft.lon), color: FR24Theme.textSecondary)
            }
        }
        .padding(12)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(FR24Theme.divider, lineWidth: 1))
    }

    private var airframeProfileCard: some View {
        let af = details?.airframe
        let ageStr: String = {
            if let age = af?.ageYears, let yr = af?.buildYear { return "\(age) 年 (\(yr))" }
            if let yrStr = aircraft.year, let yr = Int(yrStr) {
                let age = max(0, Calendar.current.component(.year, from: Date()) - yr)
                return "\(age) 年 (\(yr))"
            }
            return "—"
        }()

        return VStack(alignment: .leading, spacing: 8) {
            Label("飛機機型與註冊資訊", systemImage: "airplane.circle.fill")
                .font(.system(size: 11.5, weight: .heavy))
                .foregroundColor(FR24Theme.textPrimary)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], alignment: .leading, spacing: 8) {
                profileCell("機型全稱", af?.fullModel ?? aircraft.desc ?? aircraft.aircraftType ?? "—")
                VStack(alignment: .leading, spacing: 2) {
                    Text("註冊編號").font(.system(size: 9.5, weight: .semibold)).foregroundColor(FR24Theme.textSecondary)
                    Text(af?.registration ?? aircraft.registration ?? "—")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundColor(FR24Theme.brandBlue)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(FR24Theme.skyBg)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .lineLimit(1)
                }
                profileCell("註冊國籍", af?.countryOfReg != nil ? "\(af!.countryFlag) \(af!.countryOfReg!)" : "—")
                profileCell("機齡 (AGE)", ageStr)
                profileCell("出廠序號 (MSN)", af?.msn ?? "—")
                profileCell("飛機分類", aircraft.classification(operatorName: airlineName), valueColor: FR24Theme.brandBlue)
            }
        }
        .padding(12)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(FR24Theme.divider, lineWidth: 1))
    }

    private var recentFlightsAccordion: some View {
        let recents = details?.recentFlights ?? []
        return VStack(spacing: 0) {
            Button(action: { withAnimation { recentExpanded.toggle() } }) {
                HStack {
                    Label("近期執飛紀錄 (\(recents.count))", systemImage: "clock.arrow.circlepath")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundColor(FR24Theme.textPrimary)
                    Spacer()
                    Image(systemName: recentExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .padding(12)
            }

            if recentExpanded {
                Divider()
                if recents.isEmpty {
                    Text("尚無此航班／機身的近期公開執飛紀錄")
                        .font(.system(size: 11.5))
                        .foregroundColor(FR24Theme.textSecondary)
                        .padding(14)
                } else {
                    VStack(spacing: 0) {
                        ForEach(recents) { rf in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(AirportLookup.cityAndCode(iata: rf.originIata, fallbackCity: rf.originCity)) → \(AirportLookup.cityAndCode(iata: rf.destIata, fallbackCity: rf.destCity))")
                                        .font(.system(size: 11.5, weight: .heavy))
                                        .foregroundColor(FR24Theme.textPrimary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)

                                    HStack(spacing: 5) {
                                        if !rf.aircraftType.isEmpty {
                                            Text(rf.aircraftType)
                                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(FR24Theme.background)
                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                        }
                                        Text("\(UnitFormatter.formatDateShort(rf.depActual ?? rf.depScheduled)) · \(UnitFormatter.formatTime(rf.depActual ?? rf.depScheduled, units: units)) → \(UnitFormatter.formatTime(rf.arrActual ?? rf.arrScheduled, units: units))")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundColor(FR24Theme.textSecondary)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                    }
                                }
                                Spacer()
                                Text(rf.status)
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(rf.status == "Landed" ? FR24Theme.green : (rf.status == "Cancelled" ? FR24Theme.red : FR24Theme.brandBlue))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(rf.status == "Landed" ? FR24Theme.greenBg : (rf.status == "Cancelled" ? FR24Theme.redBg : FR24Theme.skyBg))
                                    .clipShape(Capsule())
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            Divider()
                        }
                    }
                }
            }
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(FR24Theme.divider, lineWidth: 1))
    }

    // MARK: - Incoming Plane Card (Previous Leg of This Airframe)

    private func incomingPlaneCard(_ inc: IncomingFlightInfo) -> some View {
        let punct = UnitFormatter.punctuality(scheduled: inc.scheduledArrival, actualOrEstimated: inc.estimatedArrival)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(FR24Theme.brandBlue)
                Text("前序航班追蹤 (Incoming Plane)")
                    .font(.system(size: 11.5, weight: .heavy))
                    .foregroundColor(FR24Theme.textPrimary)
                Spacer()
                if let reg = inc.registration, !reg.isEmpty {
                    Text(reg)
                        .font(.system(size: 9.5, weight: .black, design: .monospaced))
                        .foregroundColor(FR24Theme.brandBlue)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(FR24Theme.skyBg)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(inc.ident)
                            .font(.system(size: 12.5, weight: .black, design: .monospaced))
                            .foregroundColor(FR24Theme.textPrimary)
                        Text("\(inc.originCity) (\(inc.originIata)) → \(inc.destCity) (\(inc.destIata))")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(FR24Theme.brandBlue)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }

                    HStack(spacing: 6) {
                        Text("狀態：\(inc.status)")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(FR24Theme.textSecondary)
                        if let arr = inc.estimatedArrival ?? inc.scheduledArrival {
                            Text("· 預計抵達 \(UnitFormatter.formatTime(arr, units: units, timezoneId: origin?.timezone))")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundColor(FR24Theme.textPrimary)
                        }
                    }
                }
                Spacer(minLength: 4)
                if let p = punct {
                    punctualityPill(p)
                }
            }

            if let p = punct, p.diffMinutes >= 15 {
                Text("⚠ 前序來機延誤 +\(p.diffMinutes) 分鐘，可能連帶影響後續航班起飛時間。")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(FR24Theme.red)
            }
        }
        .padding(11)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.brandBlue.opacity(0.28), lineWidth: 1))
    }

    private func punctualityPill(_ p: UnitFormatter.PunctualityInfo) -> some View {
        let fg: Color = p.tone == "red" ? FR24Theme.red : (p.tone == "blue" ? FR24Theme.brandBlue : FR24Theme.green)
        let bg: Color = p.tone == "red" ? FR24Theme.redBg : (p.tone == "blue" ? FR24Theme.skyBg : FR24Theme.greenBg)
        return Text(p.label)
            .font(.system(size: 9, weight: .heavy, design: .monospaced))
            .foregroundColor(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(bg)
            .clipShape(Capsule())
            .lineLimit(1)
    }

    // MARK: - Helpers

    private func headerIconButton(systemName: String, fg: Color, bg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(fg)
                .frame(width: 30, height: 30)
                .background(bg)
                .clipShape(Circle())
        }
    }

    private func badgePill(_ text: String, bg: Color, fg: Color, border: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .heavy, design: .monospaced))
            .foregroundColor(fg)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(border ? FR24Theme.divider : .clear, lineWidth: 1))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    private func timeRow(_ title: String, _ value: String, color: Color) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(FR24Theme.textSecondary)
                .lineLimit(1)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private func metricBox(_ label: String, _ value: String, badge: String? = nil, valueColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(FR24Theme.textSecondary)
                    .lineLimit(1)
                Spacer()
                if let badge {
                    Text(badge)
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundColor(FR24Theme.brandBlue)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(FR24Theme.skyBg)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
            Text(value)
                .font(.system(size: 13.5, weight: .heavy, design: .monospaced))
                .foregroundColor(valueColor)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(9)
        .background(FR24Theme.background)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(FR24Theme.divider, lineWidth: 1))
    }

    private func compactBox(_ label: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundColor(FR24Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(value)
                .font(.system(size: 11.5, weight: .heavy, design: .monospaced))
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(7)
        .background(FR24Theme.background)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(FR24Theme.divider, lineWidth: 1))
    }

    private func profileCell(_ label: String, _ value: String, valueColor: Color = FR24Theme.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundColor(FR24Theme.textSecondary)
            Text(value)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }
}
