import SwiftUI

struct FlightBottomSheetView: View {
    let aircraft: Aircraft
    let details: FlightDetails?
    let detailsLoading: Bool
    let liveTrail: [TrailPoint]
    let units: UnitSettingsSnapshot
    let isPinnedLive: Bool
    let isFavorite: Bool
    let followSelected: Bool

    let onTogglePinLive: () -> Void
    let onToggleFavorite: () -> Void
    let onToggleFollow: () -> Void
    let onClose: () -> Void

    @State private var expanded: Bool = true
    @State private var photoIndex: Int = 0
    @State private var recentExpanded: Bool = false

    private var origin: AirportEndpoint? { details?.route?.origin }
    private var dest: AirportEndpoint? { details?.route?.destination }
    private var originIata: String { origin?.iata ?? aircraft.fr24Origin ?? "---" }
    private var destIata: String { dest?.iata ?? aircraft.fr24Dest ?? "---" }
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
            // FR24 Signature Deep Charcoal Header (#2A2C2E)
            VStack(spacing: 6) {
                Capsule()
                    .fill(Color.white.opacity(0.3))
                    .frame(width: 38, height: 4)
                    .padding(.top, 7)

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

                HStack(alignment: .center, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(aircraft.displayCallsign)
                                .font(.system(size: 19, weight: .black, design: .monospaced))
                                .foregroundColor(FR24Theme.yellow)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)

                            if let iata = details?.callsignIata ?? aircraft.fr24Iata,
                               !iata.isEmpty, iata != aircraft.displayCallsign {
                                Text(iata)
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(FR24Theme.yellow)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(FR24Theme.yellow.opacity(0.2))
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                                    .lineLimit(1)
                            }

                            if let t = aircraft.aircraftType, !t.isEmpty {
                                Text(t)
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.white.opacity(0.16))
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                                    .lineLimit(1)
                            }
                        }

                        Text("\(airlineName)\(aircraft.registration.map { " · \($0)" } ?? "")")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(Color.white.opacity(0.78))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 5) {
                        headerIconButton(
                            systemName: isFavorite ? "star.fill" : "star",
                            fg: isFavorite ? FR24Theme.yellow : .white,
                            bg: isFavorite ? FR24Theme.yellow.opacity(0.22) : Color.white.opacity(0.12),
                            action: onToggleFavorite
                        )
                        headerIconButton(
                            systemName: "scope",
                            fg: followSelected ? FR24Theme.textPrimary : .white,
                            bg: followSelected ? FR24Theme.yellow : Color.white.opacity(0.12),
                            action: onToggleFollow
                        )
                        headerIconButton(
                            systemName: expanded ? "chevron.down" : "chevron.up",
                            fg: .white,
                            bg: Color.white.opacity(0.12),
                            action: { withAnimation(.spring(response: 0.28)) { expanded.toggle() } }
                        )
                        headerIconButton(
                            systemName: "xmark",
                            fg: .white,
                            bg: Color.white.opacity(0.12),
                            action: onClose
                        )
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
            .background(FR24Theme.charcoal)
            .onTapGesture {
                withAnimation(.spring(response: 0.28)) { expanded.toggle() }
            }

            // FR24 Classic Light Body (#F4F5F7 + #FFFFFF cards)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    if expanded {
                        photoCarouselSection
                    }

                    routeAndScheduleCard

                    // Prominent Pin to Live Activity CTA
                    Button(action: onTogglePinLive) {
                        HStack(spacing: 6) {
                            Image(systemName: isPinnedLive ? "pin.slash.fill" : "pin.fill")
                                .font(.system(size: 13, weight: .bold))
                            Text(isPinnedLive ? "已釘選到鎖定畫面 Live Activity（點此取消）" : "釘選到鎖定畫面 Live Activity")
                                .font(.system(size: 13, weight: .heavy))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundColor(isPinnedLive ? .white : FR24Theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(isPinnedLive ? FR24Theme.green : FR24Theme.yellow)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(isPinnedLive ? FR24Theme.green : Color(hex: 0xEAB308), lineWidth: 1)
                        )
                    }

                    if expanded {
                        SpeedAltitudeChartView(
                            historicalTrack: details?.track ?? [],
                            liveTrail: liveTrail,
                            currentAltFt: aircraft.numericAltitudeFt,
                            currentGsKt: aircraft.gsKt ?? 0,
                            units: units
                        )

                        telemetryCard
                        airframeProfileCard
                        recentFlightsAccordion
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(FR24Theme.background)
        }
        .frame(maxHeight: expanded ? UIScreen.main.bounds.height * 0.68 : 210)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.gray.opacity(0.28), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.22), radius: 16, y: -4)
        .onChange(of: aircraft.hex) { _, _ in
            photoIndex = 0
            recentExpanded = false
        }
    }

    // MARK: - Sections

    private var photoCarouselSection: some View {
        let photos = details?.photos ?? []
        return Group {
            if detailsLoading && photos.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().tint(FR24Theme.amberText)
                    Text("載入多張真實機身實拍照片...")
                        .font(.system(size: 11.5))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 130)
                .background(FR24Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(FR24Theme.divider, lineWidth: 1))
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
                                        .frame(height: 164)
                                        .clipped()
                                case .failure:
                                    Color(hex: 0xE5E7EB)
                                default:
                                    ZStack {
                                        Color(hex: 0xF1F5F9)
                                        ProgressView()
                                    }
                                }
                            }
                            .tag(idx)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
                    .frame(height: 164)

                    if let current = photos.indices.contains(photoIndex) ? photos[photoIndex] : photos.first {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(details?.airframe.fullModel ?? aircraft.desc ?? aircraft.classification(operatorName: airlineName))
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text("© \(current.photographer) · \(current.source)")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.white.opacity(0.85))
                                    .lineLimit(1)
                            }
                            Spacer()
                            if photos.count > 1 {
                                Text("\(photoIndex + 1) / \(photos.count)")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color.black.opacity(0.65))
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .top, endPoint: .bottom)
                        )
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(FR24Theme.divider, lineWidth: 1))
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "camera.fill")
                        .foregroundColor(FR24Theme.textSecondary)
                    Text("尚無此 ICAO (\(aircraft.hex.uppercased())) 公開實拍圖")
                        .font(.system(size: 11.5))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, minHeight: 74)
                .background(FR24Theme.card)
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
                    Text("載入航線、時刻與登機門資訊...")
                        .font(.system(size: 11.5))
                        .foregroundColor(FR24Theme.textSecondary)
                }
                .padding(.vertical, 6)
            } else if hasRoute {
                // Big Origin -> Status/ETA -> Dest
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(originIata)
                            .font(.system(size: 24, weight: .black, design: .monospaced))
                            .foregroundColor(FR24Theme.textPrimary)
                            .lineLimit(1)
                        Text(origin?.city.isEmpty == false ? origin!.city : (origin?.icao ?? "Origin"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(FR24Theme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        if let tz = origin?.timezone {
                            Text(tz.split(separator: "/").last.map { String($0).replacingOccurrences(of: "_", with: " ") } ?? "")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(.gray)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(spacing: 3) {
                        Text((details?.flightStatus ?? (aircraft.isOnGround ? "ON GROUND" : "IN FLIGHT")).uppercased())
                            .font(.system(size: 9.5, weight: .heavy))
                            .foregroundColor(FR24Theme.green)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(FR24Theme.greenBg)
                            .clipShape(Capsule())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        if let eta = progress?.etaMinutes, !aircraft.isOnGround {
                            Text("ETA \(UnitFormatter.formatEtaMinutes(eta))")
                                .font(.system(size: 10.5, weight: .heavy, design: .monospaced))
                                .foregroundColor(FR24Theme.amberText)
                                .lineLimit(1)
                        }
                    }
                    .padding(.top, 2)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(destIata)
                            .font(.system(size: 24, weight: .black, design: .monospaced))
                            .foregroundColor(FR24Theme.textPrimary)
                            .lineLimit(1)
                        Text(dest?.city.isEmpty == false ? dest!.city : (dest?.icao ?? "Destination"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(FR24Theme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        if let tz = dest?.timezone {
                            Text(tz.split(separator: "/").last.map { String($0).replacingOccurrences(of: "_", with: " ") } ?? "")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(.gray)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }

                // Progress bar with yellow plane
                VStack(spacing: 4) {
                    GeometryReader { geo in
                        let pct = progress?.percent ?? 0.5
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.gray.opacity(0.22)).frame(height: 5)
                            Capsule()
                                .fill(LinearGradient(colors: [Color(hex: 0xF59E0B), FR24Theme.yellow], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(12, geo.size.width * pct), height: 5)
                            Image(systemName: "airplane")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(FR24Theme.yellow)
                                .padding(4)
                                .background(FR24Theme.charcoal)
                                .clipShape(Circle())
                                .offset(x: max(0, min(geo.size.width - 18, geo.size.width * pct - 9)))
                        }
                    }
                    .frame(height: 18)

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

                // Terminal / Gate / Baggage Chips
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("出發航廈 / 登機門")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(FR24Theme.textSecondary)
                        HStack(spacing: 4) {
                            badgePill("T \(origin?.terminal ?? "—")", bg: FR24Theme.charcoal, fg: FR24Theme.yellow)
                            badgePill("Gate \(origin?.gate ?? "—")", bg: .white, fg: FR24Theme.textPrimary, border: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(FR24Theme.background)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    VStack(alignment: .leading, spacing: 4) {
                        Text("抵達航廈 / 門 / 轉盤")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(FR24Theme.textSecondary)
                        HStack(spacing: 4) {
                            badgePill("T \(dest?.terminal ?? "—")", bg: FR24Theme.charcoal, fg: .white)
                            badgePill("G \(dest?.gate ?? "—")", bg: .white, fg: FR24Theme.textPrimary, border: true)
                            badgePill("B \(dest?.baggage ?? "—")", bg: FR24Theme.greenBg, fg: FR24Theme.green)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(FR24Theme.background)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                // Scheduled / Actual / Estimated Times
                HStack(spacing: 8) {
                    VStack(spacing: 4) {
                        timeRow("表定起飛", UnitFormatter.formatTime(details?.times?.depScheduled, units: units, timezoneId: origin?.timezone), color: FR24Theme.textPrimary)
                        timeRow("實際起飛", UnitFormatter.formatTime(details?.times?.depActual ?? details?.times?.depEstimated, units: units, timezoneId: origin?.timezone), color: FR24Theme.amberText)
                    }
                    .padding(8)
                    .background(FR24Theme.background)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    VStack(spacing: 4) {
                        timeRow("表定抵達", UnitFormatter.formatTime(details?.times?.arrScheduled, units: units, timezoneId: dest?.timezone), color: FR24Theme.textPrimary)
                        timeRow("預計抵達", UnitFormatter.formatTime(details?.times?.arrActual ?? details?.times?.arrEstimated, units: units, timezoneId: dest?.timezone), color: FR24Theme.green)
                    }
                    .padding(8)
                    .background(FR24Theme.background)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            } else {
                HStack {
                    Image(systemName: "airplane").foregroundColor(FR24Theme.amberText)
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
        .background(FR24Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(FR24Theme.divider, lineWidth: 1))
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
                Label("完整遙測數據（Gold 全解鎖）", systemImage: "waveform.path.ecg")
                    .font(.system(size: 11, weight: .heavy))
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
                metricBox("垂直速度 V/S", UnitFormatter.formatVerticalSpeed(aircraft.verticalRateFpm, units: units), valueColor: (aircraft.verticalRateFpm ?? 0) > 64 ? FR24Theme.green : ((aircraft.verticalRateFpm ?? 0) < -64 ? FR24Theme.amberText : FR24Theme.textPrimary))
                metricBox("航向 TRACK", UnitFormatter.formatHeading(aircraft.effectiveHeading), valueColor: FR24Theme.textPrimary)
            }

            // 4-column Airspeeds (compact for 375pt iPhone 13 mini)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                compactBox("地速 GS", UnitFormatter.formatSpeed(aircraft.gsKt, units: units), color: FR24Theme.sky)
                compactBox("真空速 TAS", UnitFormatter.formatSpeed(aircraft.tasKt, units: units), color: FR24Theme.textPrimary)
                compactBox("指示 IAS", UnitFormatter.formatSpeed(aircraft.iasKt, units: units), color: FR24Theme.textPrimary)
                compactBox("馬赫 MACH", aircraft.mach.map { String(format: "M %.2f", $0) } ?? "—", color: FR24Theme.amberText)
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
        .background(FR24Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(FR24Theme.divider, lineWidth: 1))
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
            Label("機身檔案與機齡 (Aircraft Profile)", systemImage: "info.circle.fill")
                .font(.system(size: 11, weight: .heavy))
                .foregroundColor(FR24Theme.textPrimary)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], alignment: .leading, spacing: 8) {
                profileCell("機型全稱", af?.fullModel ?? aircraft.desc ?? aircraft.aircraftType ?? "—")
                VStack(alignment: .leading, spacing: 2) {
                    Text("註冊編號").font(.system(size: 9.5, weight: .semibold)).foregroundColor(FR24Theme.textSecondary)
                    Text(af?.registration ?? aircraft.registration ?? "—")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundColor(FR24Theme.textPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(FR24Theme.yellow)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .lineLimit(1)
                }
                profileCell("註冊國籍", af?.countryOfReg != nil ? "\(af!.countryFlag) \(af!.countryOfReg!)" : "—")
                profileCell("機齡 (AGE)", ageStr)
                profileCell("出廠序號 (MSN)", af?.msn ?? "—")
                profileCell("飛機分類", aircraft.classification(operatorName: airlineName), valueColor: FR24Theme.blue)
            }
        }
        .padding(12)
        .background(FR24Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(FR24Theme.divider, lineWidth: 1))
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
                                    HStack(spacing: 4) {
                                        Text(rf.originIata).font(.system(size: 12, weight: .black, design: .monospaced))
                                        Text("→").foregroundColor(FR24Theme.amberText).fontWeight(.bold)
                                        Text(rf.destIata).font(.system(size: 12, weight: .black, design: .monospaced))
                                        if !rf.aircraftType.isEmpty {
                                            Text(rf.aircraftType)
                                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(FR24Theme.background)
                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                        }
                                    }
                                    .foregroundColor(FR24Theme.textPrimary)

                                    Text("\(UnitFormatter.formatDateShort(rf.depActual ?? rf.depScheduled)) · \(UnitFormatter.formatTime(rf.depActual ?? rf.depScheduled, units: units)) → \(UnitFormatter.formatTime(rf.arrActual ?? rf.arrScheduled, units: units))")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(FR24Theme.textSecondary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                }
                                Spacer()
                                Text(rf.status)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(rf.status == "Landed" ? FR24Theme.green : (rf.status == "Cancelled" ? FR24Theme.red : FR24Theme.blue))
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
        .background(FR24Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(FR24Theme.divider, lineWidth: 1))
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
                        .foregroundColor(FR24Theme.blue)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(FR24Theme.skyBg)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
            Text(value)
                .font(.system(size: 14, weight: .heavy, design: .monospaced))
                .foregroundColor(valueColor)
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
