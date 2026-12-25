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
        case .classicLight: return "經典淺色 (FR24)"
        case .satellite: return "衛星實景圖"
        case .satelliteHybrid: return "衛星混合圖"
        case .terrain: return "地形等高線圖"
        case .darkRadar: return "深色夜視雷達"
        }
    }

    var shortName: String {
        switch self {
        case .classicLight: return "經典淺"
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
    var militaryOnly: Bool = false
    var minAltitudeFt: Double = 0
    var maxAltitudeFt: Double = 50000
    var minSpeedKt: Double = 0
    var maxSpeedKt: Double = 700
    var showLabels: Bool = false

    var activeCount: Int {
        var c = 0
        if militaryOnly { c += 1 }
        if minAltitudeFt > 0 || maxAltitudeFt < 50000 { c += 1 }
        if minSpeedKt > 0 || maxSpeedKt < 700 { c += 1 }
        if showLabels { c += 1 }
        return c
    }
}

struct FavoriteFlight: Identifiable, Codable, Hashable {
    var id: String { hex }
    let hex: String
    let callsign: String
    let registration: String?
    let aircraftType: String?
    let airline: String?
    let addedAt: Date
}
