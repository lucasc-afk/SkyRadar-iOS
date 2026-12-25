import Foundation
import CoreLocation
import UIKit

struct RouteProgress {
    let totalNm: Double
    let flownNm: Double
    let remainingNm: Double
    let percent: Double // 0.0 ... 1.0
    let etaMinutes: Int?
    let etaDate: Date?
}

enum GeoUtils {
    static let earthRadiusNm = 3440.065

    static let heavyTypes: Set<String> = [
        "A388", "A380", "A359", "A35K", "A350", "A346", "A345", "A343", "A342",
        "A339", "A338", "A333", "A332", "A306", "A310",
        "B748", "B744", "B74S", "B742", "B77W", "B77L", "B772", "B773", "B77X",
        "B78X", "B789", "B788", "B764", "B763", "B762", "MD11", "DC10", "C17", "C5M", "A400"
    ]

    static let heliTypes: Set<String> = [
        "R22", "R44", "R66", "B06", "B206", "B407", "B412", "B429", "EC30", "EC35", "EC45",
        "AS50", "AS55", "AW09", "A109", "A139", "A169", "S76", "S92", "H60", "UH60", "H125", "H135", "H145", "BK17"
    ]

    static let cargoKeywords: [String] = [
        "FEDEX", "FDX", "UPS", "DHL", "CARGO", "FREIGHT", "ATLAS", "KALITTA",
        "POLAR", "CARGOLUX", "TASMAN CARGO", "QANTAS FREIGHT"
    ]

    static let icaoToIataAirline: [String: String] = [
        "QFA": "QF", "QLK": "QF", "JST": "JQ", "VOZ": "VA", "REX": "ZL", "ANZ": "NZ",
        "SIA": "SQ", "TGW": "TR", "CPA": "CX", "HKE": "UO", "CAL": "CI", "EVA": "BR", "SJX": "JX", "TTW": "IT",
        "ANA": "NH", "JAL": "JL", "KAL": "KE", "AAR": "OZ", "JNA": "LJ",
        "CES": "MU", "CSN": "CZ", "CCA": "CA", "CXA": "MF", "CHH": "HU",
        "UAE": "EK", "QTR": "QR", "ETD": "EY", "THA": "TG", "MAS": "MH", "GIA": "GA", "PAL": "PR",
        "VJC": "VJ", "HVN": "VN", "FJI": "FJ", "MXD": "OD",
        "ACA": "AC", "UAL": "UA", "DAL": "DL", "AAL": "AA", "HAL": "HA",
        "BAW": "BA", "VIR": "VS", "AFR": "AF", "KLM": "KL", "DLH": "LH", "SWR": "LX", "FIN": "AY", "THY": "TK",
        "FDX": "FX", "UPS": "5X", "GTI": "5Y", "AIC": "AI"
    ]

    static func callsignToAirlineIata(_ callsign: String) -> String? {
        let clean = callsign.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if clean.count >= 3 {
            let p3 = String(clean.prefix(3))
            if let iata = icaoToIataAirline[p3] { return iata }
        }
        if clean.count >= 3 {
            let chars = Array(clean)
            if chars[0].isLetter && chars[1].isLetter && chars[2].isNumber {
                return String(chars[0...1])
            }
        }
        return nil
    }

    static func callsignToIataFlight(_ callsign: String) -> String? {
        let clean = callsign.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard clean.count >= 4 else { return nil }
        let p3 = String(clean.prefix(3))
        let rest = String(clean.dropFirst(3))
        if let iata = icaoToIataAirline[p3], rest.first?.isNumber == true {
            return "\(iata)\(rest)"
        }
        return nil
    }

    static func haversineNm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat / 2) * sin(dLat / 2) +
            cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) *
            sin(dLon / 2) * sin(dLon / 2)
        return 2.0 * earthRadiusNm * asin(min(1.0, sqrt(a)))
    }

    static func greatCircleCoordinates(
        from: CLLocationCoordinate2D,
        to: CLLocationCoordinate2D,
        segments: Int = 44
    ) -> [CLLocationCoordinate2D] {
        let phi1 = from.latitude * .pi / 180.0
        let lam1 = from.longitude * .pi / 180.0
        let phi2 = to.latitude * .pi / 180.0
        let lam2 = to.longitude * .pi / 180.0

        let d = 2.0 * asin(min(1.0, sqrt(
            pow(sin((phi2 - phi1) / 2.0), 2) +
            cos(phi1) * cos(phi2) * pow(sin((lam2 - lam1) / 2.0), 2)
        )))

        if d < 1e-6 { return [from, to] }

        var pts: [CLLocationCoordinate2D] = []
        pts.reserveCapacity(segments + 1)
        for i in 0...segments {
            let f = Double(i) / Double(segments)
            let a = sin((1.0 - f) * d) / sin(d)
            let b = sin(f * d) / sin(d)
            let x = a * cos(phi1) * cos(lam1) + b * cos(phi2) * cos(lam2)
            let y = a * cos(phi1) * sin(lam1) + b * cos(phi2) * sin(lam2)
            let z = a * sin(phi1) + b * sin(phi2)
            let lat = atan2(z, sqrt(x * x + y * y)) * 180.0 / .pi
            let lon = atan2(y, x) * 180.0 / .pi
            pts.append(CLLocationCoordinate2D(latitude: lat, longitude: lon))
        }
        return pts
    }

    static func computeRouteProgress(
        origin: AirportEndpoint?,
        destination: AirportEndpoint?,
        curLat: Double,
        curLon: Double,
        groundSpeedKt: Double?
    ) -> RouteProgress? {
        guard let oLat = origin?.latitude, let oLon = origin?.longitude,
              let dLat = destination?.latitude, let dLon = destination?.longitude else {
            return nil
        }
        let totalNm = haversineNm(lat1: oLat, lon1: oLon, lat2: dLat, lon2: dLon)
        guard totalNm >= 1.0 else { return nil }

        let flownNm = haversineNm(lat1: oLat, lon1: oLon, lat2: curLat, lon2: curLon)
        let remainingNm = haversineNm(lat1: curLat, lon1: curLon, lat2: dLat, lon2: dLon)
        let effectiveTotal = max(totalNm, flownNm + remainingNm)
        let pct = min(0.995, max(0.01, flownNm / effectiveTotal))

        var etaMins: Int? = nil
        var etaDate: Date? = nil
        if let gs = groundSpeedKt, gs > 40 {
            let remainingSec = max(15.0, (remainingNm / gs) * 3600.0)
            etaMins = max(1, Int((remainingSec / 60.0).rounded()))
            etaDate = Date().addingTimeInterval(remainingSec)
        }

        return RouteProgress(
            totalNm: totalNm,
            flownNm: flownNm,
            remainingNm: remainingNm,
            percent: pct,
            etaMinutes: etaMins,
            etaDate: etaDate
        )
    }

    /// Single Source of Truth for live ETA across Main App & Live Activity:
    /// Always prefers real-time dynamic ETA (remainingDistance / groundSpeed) while airborne,
    /// falling back to API estimated/scheduled arrival only when on ground or live speed is unavailable.
    static func liveEstimatedArrivalDate(
        isOnGround: Bool,
        progress: RouteProgress?,
        apiEstimated: Date?,
        apiScheduled: Date?,
        fallbackEta: Date? = nil
    ) -> Date? {
        if !isOnGround, let dynamicEta = progress?.etaDate {
            return dynamicEta
        }
        return apiEstimated ?? apiScheduled ?? progress?.etaDate ?? fallbackEta
    }

    static func altitudeUIColor(altFt: Double) -> UIColor {
        if altFt <= 200 { return UIColor(red: 0.96, green: 0.98, blue: 0.99, alpha: 1) }
        if altFt < 3000 { return UIColor(red: 1.0, green: 0.82, blue: 0.0, alpha: 1) }
        if altFt < 8000 { return UIColor(red: 0.64, green: 0.90, blue: 0.21, alpha: 1) }
        if altFt < 15000 { return UIColor(red: 0.13, green: 0.77, blue: 0.37, alpha: 1) }
        if altFt < 23000 { return UIColor(red: 0.02, green: 0.71, blue: 0.83, alpha: 1) }
        if altFt < 31000 { return UIColor(red: 0.23, green: 0.51, blue: 0.96, alpha: 1) }
        if altFt < 38000 { return UIColor(red: 0.55, green: 0.36, blue: 0.96, alpha: 1) }
        return UIColor(red: 0.93, green: 0.28, blue: 0.60, alpha: 1)
    }

    private static let icaoRanges: [(UInt32, UInt32, String, String)] = [
        (0x7C0000, 0x7FFFFF, "Australia", "🇦🇺"),
        (0xC80000, 0xC87FFF, "New Zealand", "🇳🇿"),
        (0xA00000, 0xAFFFFF, "United States", "🇺🇸"),
        (0xC00000, 0xC3FFFF, "Canada", "🇨🇦"),
        (0x400000, 0x43FFFF, "United Kingdom", "🇬🇧"),
        (0x380000, 0x3BFFFF, "France", "🇫🇷"),
        (0x3C0000, 0x3FFFFF, "Germany", "🇩🇪"),
        (0x300000, 0x33FFFF, "Italy", "🇮🇹"),
        (0x340000, 0x37FFFF, "Spain", "🇪🇸"),
        (0x480000, 0x487FFF, "Netherlands", "🇳🇱"),
        (0x4B0000, 0x4B7FFF, "Switzerland", "🇨🇭"),
        (0x899000, 0x8993FF, "Taiwan", "🇹🇼"),
        (0x840000, 0x87FFFF, "Japan", "🇯🇵"),
        (0x718000, 0x71FFFF, "South Korea", "🇰🇷"),
        (0x780000, 0x780FFF, "Hong Kong", "🇭🇰"),
        (0x780000, 0x7BFFFF, "China", "🇨🇳"),
        (0x760000, 0x767FFF, "Singapore", "🇸🇬"),
        (0x750000, 0x757FFF, "Malaysia", "🇲🇾"),
        (0x880000, 0x887FFF, "Thailand", "🇹🇭"),
        (0x888000, 0x88FFFF, "Vietnam", "🇻🇳"),
        (0x8A0000, 0x8A7FFF, "Indonesia", "🇮🇩"),
        (0x800000, 0x83FFFF, "India", "🇮🇳"),
        (0x896000, 0x896FFF, "United Arab Emirates", "🇦🇪"),
        (0x06A000, 0x06A3FF, "Qatar", "🇶🇦"),
        (0xC88000, 0xC88FFF, "Fiji", "🇫🇯")
    ]

    static func countryFromHex(_ hex: String, registration: String?) -> (String?, String) {
        let reg = (registration ?? "").trimmingCharacters(in: .whitespaces).uppercased()
        if reg.hasPrefix("VH-") { return ("Australia", "🇦🇺") }
        if reg.hasPrefix("ZK-") { return ("New Zealand", "🇳🇿") }
        if reg.hasPrefix("9V-") { return ("Singapore", "🇸🇬") }
        if reg.hasPrefix("JA") { return ("Japan", "🇯🇵") }
        if reg.hasPrefix("HL") { return ("South Korea", "🇰🇷") }
        if reg.hasPrefix("C-") { return ("Canada", "🇨🇦") }
        if reg.hasPrefix("G-") { return ("United Kingdom", "🇬🇧") }
        if reg.hasPrefix("A6-") { return ("United Arab Emirates", "🇦🇪") }
        if reg.hasPrefix("A7-") { return ("Qatar", "🇶🇦") }
        if reg.hasPrefix("B-H") || reg.hasPrefix("B-K") || reg.hasPrefix("B-L") { return ("Hong Kong", "🇭🇰") }
        if reg.hasPrefix("B-16") || reg.hasPrefix("B-18") || reg.hasPrefix("B-50") || reg.hasPrefix("B-58") {
            return ("Taiwan", "🇹🇼")
        }
        let cleaned = hex.replacingOccurrences(of: "~", with: "")
        if let val = UInt32(cleaned, radix: 16) {
            for (minV, maxV, name, flag) in icaoRanges {
                if val >= minV && val <= maxV { return (name, flag) }
            }
        }
        return (nil, "")
    }
}
