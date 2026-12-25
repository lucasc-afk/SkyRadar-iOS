import SwiftUI

struct TopSearchBarView: View {
    @ObservedObject var vm: RadarViewModel
    let units: UnitSettingsSnapshot
    @FocusState private var isFocused: Bool
    @State private var showDropdown: Bool = false

    var body: some View {
        VStack(spacing: 8) {
            // FR24 Classic White Search Bar (375pt iPhone 13 mini tuned)
            HStack(spacing: 8) {
                Circle()
                    .fill(FR24Theme.yellow)
                    .frame(width: 9, height: 9)
                    .overlay(Circle().stroke(Color(hex: 0xD97706), lineWidth: 1))

                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(FR24Theme.textSecondary)

                TextField(
                    "搜尋航班號、機型 (B787/A220) 或註冊號",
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
                            .foregroundColor(FR24Theme.yellow)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(FR24Theme.charcoal)
                    .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(Color.white.opacity(0.97))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.14), radius: 8, y: 3)

            // Dropdown Results / Airport Hub Quick Jumps
            if showDropdown {
                VStack(spacing: 0) {
                    if vm.searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("快速跳轉機場雷達")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(FR24Theme.textSecondary)
                                Spacer()
                                Button("收起") {
                                    isFocused = false
                                    showDropdown = false
                                }
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(FR24Theme.blue)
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
                                                .foregroundColor(FR24Theme.blue)
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(hub.iata)
                                                    .font(.system(size: 11.5, weight: .black, design: .monospaced))
                                                    .foregroundColor(FR24Theme.textPrimary)
                                                Text(hub.city)
                                                    .font(.system(size: 9.5))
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
                        .padding(10)
                    } else {
                        let results = vm.combinedSearchResults
                        HStack {
                            Text("搜尋結果 (\(results.count))")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(FR24Theme.textSecondary)
                            Spacer()
                            if vm.isSearchingGlobal {
                                HStack(spacing: 4) {
                                    ProgressView().scaleEffect(0.7)
                                    Text("全球搜尋中...")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(FR24Theme.amberText)
                                }
                            }
                            Button("關閉") {
                                isFocused = false
                                showDropdown = false
                            }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(FR24Theme.blue)
                            .padding(.leading, 6)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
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
                                            HStack(spacing: 8) {
                                                Image(systemName: ac.isEmergency ? "exclamationmark.triangle.fill" : "airplane")
                                                    .font(.system(size: 13, weight: .bold))
                                                    .foregroundColor(ac.isEmergency ? FR24Theme.red : (ac.isMilitary ? FR24Theme.sky : FR24Theme.yellow))
                                                    .frame(width: 30, height: 30)
                                                    .background(ac.isEmergency ? FR24Theme.redBg : (ac.isMilitary ? FR24Theme.skyBg : FR24Theme.charcoal))
                                                    .clipShape(RoundedRectangle(cornerRadius: 8))

                                                VStack(alignment: .leading, spacing: 2) {
                                                    HStack(spacing: 5) {
                                                        Text(ac.displayPrimaryIdent)
                                                            .font(.system(size: 13, weight: .heavy, design: .monospaced))
                                                            .foregroundColor(FR24Theme.textPrimary)
                                                        if let t = ac.aircraftType {
                                                            Text(t)
                                                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                                .padding(.horizontal, 4)
                                                                .padding(.vertical, 1)
                                                                .background(FR24Theme.background)
                                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                                                .foregroundColor(FR24Theme.textPrimary)
                                                        }
                                                        if let o = ac.fr24Origin, let d = ac.fr24Dest {
                                                            Text("\(o)→\(d)")
                                                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                                .foregroundColor(FR24Theme.blue)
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
                                                    Text("\(ac.registration.map { "Reg \($0)" } ?? "Hex \(ac.hex.uppercased())")\(ac.desc.map { " · \($0)" } ?? "")")
                                                        .font(.system(size: 10.5))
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
                                            .padding(.vertical, 8)
                                        }
                                        Divider()
                                    }
                                }
                            }
                            .frame(maxHeight: 260)
                        }
                    }
                }
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(FR24Theme.divider, lineWidth: 1))
                .shadow(color: Color.black.opacity(0.18), radius: 12, y: 4)
            }
        }
    }
}
