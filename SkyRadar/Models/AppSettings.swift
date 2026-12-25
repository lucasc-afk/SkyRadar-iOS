import Foundation
import SwiftUI

enum AltitudeUnit: String, CaseIterable, Identifiable {
    case ft = "ft"
    case m = "m"
    var id: String { rawValue }
    var label: String { self == .ft ? "ft 英尺" : "m 公尺" }
}

enum SpeedUnit: String, CaseIterable, Identifiable {
    case kt = "kt"
    case kmh = "km/h"
    case mph = "mph"
    var id: String { rawValue }
    var label: String { rawValue }
}

enum VerticalSpeedUnit: String, CaseIterable, Identifiable {
    case fpm = "fpm"
    case ms = "m/s"
    var id: String { rawValue }
    var label: String { rawValue }
}

enum DistanceUnit: String, CaseIterable, Identifiable {
    case km = "km"
    case nm = "nm"
    case mi = "mi"
    var id: String { rawValue }
    var label: String { rawValue }
}

enum TemperatureUnit: String, CaseIterable, Identifiable {
    case celsius = "C"
    case fahrenheit = "F"
    var id: String { rawValue }
    var label: String { self == .celsius ? "°C" : "°F" }
}

enum TimeFormatOption: String, CaseIterable, Identifiable {
    case h24 = "24h"
    case h12 = "12h"
    case utc = "utc"
    var id: String { rawValue }
    var label: String { rawValue.uppercased() }
}

enum MapStyleOption: String, CaseIterable, Identifiable {
    case classicLight = "classic-light"
    case satellite = "satellite"
    case satelliteHybrid = "satellite-hybrid"
    case terrain = "terrain"
    case darkRadar = "dark-radar"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .classicLight: return "純淨淺色 (推薦)"
        case .satellite: return "衛星實景圖"
        case .satelliteHybrid: return "衛星混合圖"
        case .terrain: return "地形等高線圖"
        case .darkRadar: return "深色夜視雷達"
        }
    }

    var shortName: String {
        switch self {
        case .classicLight: return "淺色圖"
        case .satellite: return "衛星圖"
        case .satelliteHybrid: return "混合圖"
        case .terrain: return "地形圖"
        case .darkRadar: return "深色圖"
        }
    }

    func next() -> MapStyleOption {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .classicLight }
        return all[(idx + 1) % all.count]
    }
}

enum MapMarkerStyleOption: String, CaseIterable, Identifiable {
    case silhouette = "silhouette"
    case airlineLogo = "airline-logo"
    case fullLabel = "full-label"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .silhouette: return "純飛機剪影"
        case .airlineLogo: return "飛機 + 航空公司 Logo (FR24)"
        case .fullLabel: return "飛機 + Logo + 航班 + 高度"
        }
    }

    var shortName: String {
        switch self {
        case .silhouette: return "剪影"
        case .airlineLogo: return "機+Logo"
        case .fullLabel: return "完整標籤"
        }
    }

    var iconName: String {
        switch self {
        case .silhouette: return "airplane"
        case .airlineLogo: return "building.2.crop.circle.fill"
        case .fullLabel: return "tag.fill"
        }
    }

    func next() -> MapMarkerStyleOption {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .silhouette }
        return all[(idx + 1) % all.count]
    }
}

enum ColorModeOption: String, CaseIterable, Identifiable {
    case fr24Yellow = "fr24-yellow"
    case altitude = "altitude"
    var id: String { rawValue }
}

struct UnitSettingsSnapshot: Hashable {
    var altitude: AltitudeUnit
    var speed: SpeedUnit
    var verticalSpeed: VerticalSpeedUnit
    var distance: DistanceUnit
    var temperature: TemperatureUnit
    var timeFormat: TimeFormatOption

    static func readFromDefaults() -> UnitSettingsSnapshot {
        let ud = UserDefaults.standard
        return UnitSettingsSnapshot(
            altitude: AltitudeUnit(rawValue: ud.string(forKey: "skyradar_unit_altitude") ?? "") ?? .ft,
            speed: SpeedUnit(rawValue: ud.string(forKey: "skyradar_unit_speed") ?? "") ?? .kt,
            verticalSpeed: VerticalSpeedUnit(rawValue: ud.string(forKey: "skyradar_unit_vspeed") ?? "") ?? .fpm,
            distance: DistanceUnit(rawValue: ud.string(forKey: "skyradar_unit_distance") ?? "") ?? .km,
            temperature: TemperatureUnit(rawValue: ud.string(forKey: "skyradar_unit_temp") ?? "") ?? .celsius,
            timeFormat: TimeFormatOption(rawValue: ud.string(forKey: "skyradar_unit_time") ?? "") ?? .h24
        )
    }
}

final class AppSettingsStore: ObservableObject {
    @AppStorage("skyradar_unit_altitude") var altitudeRaw: String = AltitudeUnit.ft.rawValue {
        didSet { objectWillChange.send() }
    }
    @AppStorage("skyradar_unit_speed") var speedRaw: String = SpeedUnit.kt.rawValue {
        didSet { objectWillChange.send() }
    }
    @AppStorage("skyradar_unit_vspeed") var verticalSpeedRaw: String = VerticalSpeedUnit.fpm.rawValue {
        didSet { objectWillChange.send() }
    }
    @AppStorage("skyradar_unit_distance") var distanceRaw: String = DistanceUnit.km.rawValue {
        didSet { objectWillChange.send() }
    }
    @AppStorage("skyradar_unit_temp") var temperatureRaw: String = TemperatureUnit.celsius.rawValue {
        didSet { objectWillChange.send() }
    }
    @AppStorage("skyradar_unit_time") var timeFormatRaw: String = TimeFormatOption.h24.rawValue {
        didSet { objectWillChange.send() }
    }
    @AppStorage("skyradar_map_style") var mapStyleRaw: String = MapStyleOption.classicLight.rawValue {
        didSet { objectWillChange.send() }
    }
    @AppStorage("skyradar_color_mode") var colorModeRaw: String = ColorModeOption.fr24Yellow.rawValue {
        didSet { objectWillChange.send() }
    }
    @AppStorage("skyradar_marker_style") var markerStyleRaw: String = MapMarkerStyleOption.silhouette.rawValue {
        didSet { objectWillChange.send() }
    }
    /// Optional background location keep-alive for Live Activity telemetry updates (default OFF to save battery)
    @AppStorage("skyradar_bg_keepalive") var backgroundKeepAliveEnabled: Bool = false {
        didSet { objectWillChange.send() }
    }
    /// Optional free-tier AeroDataBox RapidAPI key to unlock 4–7 day future airport timetables worldwide
    @AppStorage("skyradar_aerodatabox_key") var aeroDataBoxApiKey: String = "" {
        didSet { objectWillChange.send() }
    }
    /// Comma-separated list of pinned airport IATA codes shown on Home Quick-Access bar (default: SYD)
    @AppStorage("skyradar_pinned_airports") var pinnedAirportsRaw: String = "SYD" {
        didSet { objectWillChange.send() }
    }

    var pinnedAirportIatas: [String] {
        get {
            pinnedAirportsRaw
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces).uppercased() }
                .filter { !$0.isEmpty }
        }
        set {
            pinnedAirportsRaw = newValue.joined(separator: ",")
        }
    }

    func isAirportPinned(_ iata: String) -> Bool {
        pinnedAirportIatas.contains(iata.uppercased())
    }

    func togglePinnedAirport(_ iata: String) {
        let code = iata.uppercased()
        var current = pinnedAirportIatas
        if let idx = current.firstIndex(of: code) {
            current.remove(at: idx)
        } else {
            current.insert(code, at: 0)
        }
        pinnedAirportIatas = current
    }

    static func readAeroDataBoxKeyFromDefaults() -> String {
        (UserDefaults.standard.string(forKey: "skyradar_aerodatabox_key") ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var altitude: AltitudeUnit {
        get { AltitudeUnit(rawValue: altitudeRaw) ?? .ft }
        set { altitudeRaw = newValue.rawValue }
    }
    var speed: SpeedUnit {
        get { SpeedUnit(rawValue: speedRaw) ?? .kt }
        set { speedRaw = newValue.rawValue }
    }
    var verticalSpeed: VerticalSpeedUnit {
        get { VerticalSpeedUnit(rawValue: verticalSpeedRaw) ?? .fpm }
        set { verticalSpeedRaw = newValue.rawValue }
    }
    var distance: DistanceUnit {
        get { DistanceUnit(rawValue: distanceRaw) ?? .km }
        set { distanceRaw = newValue.rawValue }
    }
    var temperature: TemperatureUnit {
        get { TemperatureUnit(rawValue: temperatureRaw) ?? .celsius }
        set { temperatureRaw = newValue.rawValue }
    }
    var timeFormat: TimeFormatOption {
        get { TimeFormatOption(rawValue: timeFormatRaw) ?? .h24 }
        set { timeFormatRaw = newValue.rawValue }
    }
    var mapStyle: MapStyleOption {
        get { MapStyleOption(rawValue: mapStyleRaw) ?? .classicLight }
        set { mapStyleRaw = newValue.rawValue }
    }
    var colorMode: ColorModeOption {
        get { ColorModeOption(rawValue: colorModeRaw) ?? .fr24Yellow }
        set { colorModeRaw = newValue.rawValue }
    }
    var markerStyle: MapMarkerStyleOption {
        get { MapMarkerStyleOption(rawValue: markerStyleRaw) ?? .silhouette }
        set { markerStyleRaw = newValue.rawValue }
    }

    var snapshot: UnitSettingsSnapshot {
        UnitSettingsSnapshot(
            altitude: altitude,
            speed: speed,
            verticalSpeed: verticalSpeed,
            distance: distance,
            temperature: temperature,
            timeFormat: timeFormat
        )
    }

    func resetUnitsToDefault() {
        altitude = .ft
        speed = .kt
        verticalSpeed = .fpm
        distance = .km
        temperature = .celsius
        timeFormat = .h24
    }
}

struct FilterState: Equatable {
    static let aircraftTypePresets: [(id: String, label: String)] = [
        ("ALL", "全部機型"),
        ("B787", "B787"),
        ("B737", "B737"),
        ("A320", "A320"),
        ("A220", "A220"),
        ("A350", "A350"),
        ("A380", "A380"),
        ("HELI", "直升機")
    ]

    var militaryOnly: Bool = false
    var minAltitudeFt: Double = 0
    var maxAltitudeFt: Double = 50000
    var minSpeedKt: Double = 0
    var maxSpeedKt: Double = 700
    var showLabels: Bool = false
    var aircraftTypeFilter: String = "ALL"

    var activeCount: Int {
        var c = 0
        if militaryOnly { c += 1 }
        if minAltitudeFt > 0 || maxAltitudeFt < 50000 { c += 1 }
        if minSpeedKt > 0 || maxSpeedKt < 700 { c += 1 }
        if showLabels { c += 1 }
        if aircraftTypeFilter != "ALL" { c += 1 }
        return c
    }

    func matchesAircraftType(_ ac: Aircraft) -> Bool {
        guard aircraftTypeFilter != "ALL" else { return true }
        let t = (ac.aircraftType ?? "").uppercased()
        switch aircraftTypeFilter {
        case "B787": return t.hasPrefix("B78")
        case "B737": return t.hasPrefix("B73") || t.hasPrefix("B38") || t.hasPrefix("B39")
        case "A320": return t.hasPrefix("A31") || t.hasPrefix("A32") || t.hasPrefix("A20N") || t.hasPrefix("A21N")
        case "A220": return t.hasPrefix("BCS") || t == "A220"
        case "A350": return t.hasPrefix("A35")
        case "A380": return t.hasPrefix("A38")
        case "HELI": return ac.aircraftClass == .helicopter
        default: return t.contains(aircraftTypeFilter)
        }
    }
}

struct FavoriteFlight: Identifiable, Codable, Hashable {
    var id: String { hex }
    let hex: String
    let callsign: String
    let registration: String?
    let aircraftType: String?
    let airline: String?
    var originIata: String? = nil
    var destIata: String? = nil
    let addedAt: Date
}
