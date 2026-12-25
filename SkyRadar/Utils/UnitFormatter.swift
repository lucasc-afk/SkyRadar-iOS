import Foundation

enum UnitFormatter {
    static func convertAltitude(_ altFt: Double, unit: AltitudeUnit) -> Int {
        unit == .m ? Int((altFt * 0.3048).rounded()) : Int(altFt.rounded())
    }

    static func formatAltitude(altFt: Double?, isGround: Bool, units: UnitSettingsSnapshot) -> String {
        if isGround { return "GND" }
        guard let altFt else { return "—" }
        let val = convertAltitude(altFt, unit: units.altitude)
        return "\(val.formatted()) \(units.altitude.rawValue)"
    }

    static func formatAltitudeShort(altFt: Double?, isGround: Bool, units: UnitSettingsSnapshot) -> String {
        if isGround { return "GND" }
        guard let altFt, altFt > 0 else { return "GND" }
        if units.altitude == .m {
            let m = Int((altFt * 0.3048).rounded())
            return m >= 1000 ? String(format: "%.1fkm", Double(m) / 1000.0) : "\(m)m"
        }
        if altFt >= 10000 {
            return "FL\(Int((altFt / 100.0).rounded()))"
        }
        return String(format: "%.1fk", altFt / 1000.0)
    }

    static func convertSpeed(_ kt: Double, unit: SpeedUnit) -> Int {
        switch unit {
        case .kt: return Int(kt.rounded())
        case .kmh: return Int((kt * 1.852).rounded())
        case .mph: return Int((kt * 1.15078).rounded())
        }
    }

    static func formatSpeed(_ kt: Double?, units: UnitSettingsSnapshot) -> String {
        guard let kt, kt.isFinite else { return "—" }
        return "\(convertSpeed(kt, unit: units.speed)) \(units.speed.rawValue)"
    }

    static func formatVerticalSpeed(_ fpm: Double?, units: UnitSettingsSnapshot) -> String {
        guard let fpm, fpm.isFinite else { return "—" }
        if units.verticalSpeed == .ms {
            let ms = fpm * 0.00508
            let sign = ms > 0.05 ? "+" : ""
            return String(format: "%@%.1f m/s", sign, ms)
        }
        let rounded = Int(fpm.rounded())
        let sign = rounded > 0 ? "+" : ""
        return "\(sign)\(rounded.formatted()) fpm"
    }

    static func formatDistance(nm: Double?, units: UnitSettingsSnapshot) -> String {
        guard let nm, nm.isFinite else { return "—" }
        switch units.distance {
        case .nm: return "\(Int(nm.rounded()).formatted()) nm"
        case .mi: return "\(Int((nm * 1.15078).rounded()).formatted()) mi"
        case .km: return "\(Int((nm * 1.852).rounded()).formatted()) km"
        }
    }

    static func formatTemperature(_ celsius: Double?, units: UnitSettingsSnapshot) -> String {
        guard let celsius, celsius.isFinite else { return "—" }
        if units.temperature == .fahrenheit {
            return "\(Int(((celsius * 9.0 / 5.0) + 32.0).rounded()))°F"
        }
        return "\(Int(celsius.rounded()))°C"
    }

    static func formatHeading(_ track: Double?) -> String {
        guard let track, track.isFinite else { return "—" }
        let normalized = (Int(track.rounded()) % 360 + 360) % 360
        return String(format: "%03d°", normalized)
    }

    static func formatTime(_ date: Date?, units: UnitSettingsSnapshot, timezoneId: String? = nil) -> String {
        guard let date else { return "—" }
        let df = DateFormatter()
        // Use en_US_POSIX so iOS device 12h/24h regional settings never override explicit HH:mm
        df.locale = Locale(identifier: "en_US_POSIX")
        if units.timeFormat == .utc {
            df.timeZone = TimeZone(secondsFromGMT: 0)
            df.dateFormat = "HH:mm'Z'"
        } else {
            if let tzId = timezoneId, let tz = TimeZone(identifier: tzId) {
                df.timeZone = tz
            } else {
                df.timeZone = .current
            }
            df.dateFormat = units.timeFormat == .h12 ? "h:mm a" : "HH:mm"
        }
        return df.string(from: date)
    }

    static func formatDateShort(_ date: Date?, timezoneId: String? = nil) -> String {
        guard let date else { return "—" }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_GB")
        if let tzId = timezoneId, let tz = TimeZone(identifier: tzId) {
            df.timeZone = tz
        }
        df.dateFormat = "dd MMM"
        return df.string(from: date)
    }

    static func formatEtaMinutes(_ minutes: Int?) -> String {
        guard let minutes, minutes >= 0 else { return "—" }
        if minutes < 1 { return "< 1m" }
        let hrs = minutes / 60
        let mins = minutes % 60
        if hrs == 0 { return "\(mins)m" }
        return "\(hrs)h \(mins)m"
    }

    struct PunctualityInfo: Hashable {
        let label: String   // "On Time", "Delayed +18m", "Early 7m"
        let tone: String    // "green", "red", "blue"
        let diffMinutes: Int
    }

    /// Computes On Time / Delayed +XXm / Early XXm from scheduled vs. actual/estimated Date.
    static func punctuality(scheduled: Date?, actualOrEstimated: Date?) -> PunctualityInfo? {
        guard let sched = scheduled, let actual = actualOrEstimated else { return nil }
        let diffMin = Int((actual.timeIntervalSince(sched) / 60.0).rounded())
        if diffMin >= 10 {
            return PunctualityInfo(label: "Delayed +\(diffMin)m", tone: "red", diffMinutes: diffMin)
        } else if diffMin <= -5 {
            return PunctualityInfo(label: "Early \(-diffMin)m", tone: "blue", diffMinutes: diffMin)
        } else {
            return PunctualityInfo(label: "On Time", tone: "green", diffMinutes: diffMin)
        }
    }
}
