import SwiftUI

struct TopSearchBarView: View {
    @ObservedObject var vm: RadarViewModel
    let units: UnitSettingsSnapshot
    @FocusState private var isFocused: Bool
    @State private var showDropdown: Bool = false

    var body: some View {
        VStack(spacing: 8) {
            // Pure White Minimalist Search Bar with Modern SkyRadar Brand Logo
            HStack(spacing: 8) {
                SkyRadarBrandLogo(size: 26)

                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(FR24Theme.textSecondary)

                TextField(
                    "搜尋航班、機場、航司、機型或註冊號",
                    text: Binding(
                        get: { vm.searchQuery },
                        set: {
                            vm.onSearchQueryChanged($0)
                            showDropdown = true
                        }
                    )
                )
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(FR24Theme.textPrimary)
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.characters)
                .focused($isFocused)
                .onChange(of: isFocused) { _, focused in
                    if focused { showDropdown = true }
                }

                if !vm.searchQuery.isEmpty {
                    Button {
                        vm.onSearchQueryChanged("")
                        isFocused = false
                        showDropdown = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(FR24Theme.textSecondary)
                    }
                } else {
                    HStack(spacing: 4) {
                        if vm.isSyncing {
                            Circle().fill(FR24Theme.green).frame(width: 6, height: 6)
                        }
                        Text("\(vm.filteredAircraft.count)")
                            .font(.system(size: 11, weight: .heavy, design: .monospaced))
                            .foregroundColor(FR24Theme.brandBlue)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(FR24Theme.skyBg)
                    .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            .background(Color.white.opacity(0.98))
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(FR24Theme.divider, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.10), radius: 10, y: 3)

            // Dropdown Results / Airport Hub Quick Jumps
            if showDropdown {
                VStack(spacing: 0) {
                    if vm.searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("快速前往熱門機場")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(FR24Theme.textSecondary)
                                Spacer()
                                Button("收起") {
                                    isFocused = false
                                    showDropdown = false
                                }
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(FR24Theme.brandBlue)
                            }

                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                                ForEach(MajorAirportPin.quickHubs) { hub in
                                    Button {
                                        vm.flyToHub(hub)
                                        isFocused = false
                                        showDropdown = false
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "mappin.circle.fill")
                                                .font(.system(size: 13))
                                                .foregroundColor(FR24Theme.brandBlue)
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(hub.iata)
                                                    .font(.system(size: 11.5, weight: .black, design: .monospaced))
                                                    .foregroundColor(FR24Theme.textPrimary)
                                                Text(hub.city)
                                                    .font(.system(size: 9.5, weight: .medium))
                                                    .foregroundColor(FR24Theme.textSecondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer(minLength: 0)
                                        }
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 6)
                                        .background(FR24Theme.background)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(FR24Theme.divider, lineWidth: 1))
                                    }
                                }
                            }
                        }
                        .padding(11)
                    } else {
                        let results = vm.combinedSearchResults
                        HStack {
                            Text("搜尋結果 (\(results.count))")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(FR24Theme.textSecondary)
                            Spacer()
                            if vm.isSearchingGlobal {
                                HStack(spacing: 4) {
                                    ProgressView().scaleEffect(0.7)
                                    Text("全球搜尋中...")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(FR24Theme.brandBlue)
                                }
                            }
                            Button("關閉") {
                                isFocused = false
                                showDropdown = false
                            }
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(FR24Theme.brandBlue)
                            .padding(.leading, 6)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(FR24Theme.background)

                        Divider()

                        if results.isEmpty && !vm.isSearchingGlobal {
                            Text("找不到符合「\(vm.searchQuery.uppercased())」的即時航班")
                                .font(.system(size: 12))
                                .foregroundColor(FR24Theme.textSecondary)
                                .padding(18)
                        } else {
                            ScrollView {
                                LazyVStack(spacing: 0) {
                                    ForEach(results, id: \.aircraft.hex) { entry in
                                        let ac = entry.aircraft
                                        Button {
                                            vm.selectAircraft(ac, flyTo: true)
                                            vm.onSearchQueryChanged("")
                                            isFocused = false
                                            showDropdown = false
                                        } label: {
                                            HStack(spacing: 9) {
                                                Image(systemName: ac.isEmergency ? "exclamationmark.triangle.fill" : "airplane")
                                                    .font(.system(size: 13, weight: .bold))
                                                    .foregroundColor(ac.isEmergency ? FR24Theme.red : (ac.isMilitary ? FR24Theme.sky : FR24Theme.brandBlue))
                                                    .frame(width: 30, height: 30)
                                                    .background(ac.isEmergency ? FR24Theme.redBg : FR24Theme.skyBg)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8))

                                                VStack(alignment: .leading, spacing: 2) {
                                                    HStack(spacing: 5) {
                                                        Text(ac.displayPrimaryIdent)
                                                            .font(.system(size: 13, weight: .heavy, design: .monospaced))
                                                            .foregroundColor(FR24Theme.textPrimary)
                                                        if let t = ac.aircraftType {
                                                            Text(t)
                                                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                                .padding(.horizontal, 5)
                                                                .padding(.vertical, 1)
                                                                .background(FR24Theme.background)
                                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                                                .foregroundColor(FR24Theme.textPrimary)
                                                        }
                                                        if entry.isGlobal {
                                                            Text("全球")
                                                                .font(.system(size: 8.5, weight: .bold))
                                                                .foregroundColor(FR24Theme.green)
                                                                .padding(.horizontal, 4)
                                                                .padding(.vertical, 1)
                                                                .background(FR24Theme.greenBg)
                                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                                        }
                                                    }

                                                    if let o = ac.fr24Origin, let d = ac.fr24Dest, !o.isEmpty, !d.isEmpty {
                                                        Text("\(AirportLookup.cityAndCode(iata: o)) → \(AirportLookup.cityAndCode(iata: d))")
                                                            .font(.system(size: 10.5, weight: .semibold))
                                                            .foregroundColor(FR24Theme.brandBlue)
                                                            .lineLimit(1)
                                                            .minimumScaleFactor(0.8)
                                                    }

                                                    Text("\(ac.ownOp ?? ac.desc ?? "Live ADS-B") · \(ac.registration ?? ac.hex.uppercased())")
                                                        .font(.system(size: 10))
                                                        .foregroundColor(FR24Theme.textSecondary)
                                                        .lineLimit(1)
                                                }
                                                Spacer()
                                                VStack(alignment: .trailing, spacing: 1) {
                                                    Text(UnitFormatter.formatAltitudeShort(altFt: ac.altBaroFt ?? ac.altGeomFt, isGround: ac.isOnGround, units: units))
                                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                                        .foregroundColor(FR24Theme.textPrimary)
                                                    Text(UnitFormatter.formatSpeed(ac.gsKt, units: units))
                                                        .font(.system(size: 9.5, design: .monospaced))
                                                        .foregroundColor(FR24Theme.textSecondary)
                                                }
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 9)
                                        }
                                        Divider().padding(.leading, 50)
                                    }
                                }
                            }
                            .frame(maxHeight: 270)
                        }
                    }
                }
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(FR24Theme.divider, lineWidth: 1))
                .shadow(color: Color.black.opacity(0.14), radius: 14, y: 4)
            }
        }
    }
}
