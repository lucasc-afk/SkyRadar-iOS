import Foundation
import CoreLocation

enum AircraftClass: String {
    case heavy
    case airliner
    case light
    case helicopter
}

struct Aircraft: Identifiable, Hashable {
    var id: String { hex }
    let hex: String
    var flight: String?
    var registration: String?
    var aircraftType: String?
    var desc: String?
    var ownOp: String?
    var year: String?

    var lat: Double
    var lon: Double
    var altBaroFt: Double?
    var isGroundFlag: Bool
    var altGeomFt: Double?

    var gsKt: Double?
    var iasKt: Double?
    var tasKt: Double?
    var mach: Double?
    var windDir: Double?
    var windSpeedKt: Double?
    var oatC: Double?
    var tatC: Double?

    var track: Double?
    var trueHeading: Double?
    var magHeading: Double?
    var baroRateFpm: Double?
    var geomRateFpm: Double?

    var squawk: String?
    var emergency: String?
    var category: String?
    var dbFlags: Int?
    var sourceType: String?
    var rssi: Double?

    // Instant FR24 zone enrichment
    var fr24Origin: String?
    var fr24Dest: String?
    var fr24Iata: String?
    var fr24Id: String?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    var cleanCallsign: String {
        (flight ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    var displayCallsign: String {
        if !cleanCallsign.isEmpty { return cleanCallsign }
        if let reg = registration, !reg.isEmpty { return reg.uppercased() }
        return hex.uppercased()
    }

    var displayPrimaryIdent: String {
        if let iata = fr24Iata, !iata.isEmpty { return iata }
        return displayCallsign
    }

    var numericAltitudeFt: Double {
        if isGroundFlag { return 0 }
        return altBaroFt ?? altGeomFt ?? 0
    }

    var isOnGround: Bool {
        if isGroundFlag { return true }
        if let alt = altBaroFt, alt <= 50, (gsKt ?? 0) < 45 { return true }
        return false
    }

    var isMilitary: Bool {
        ((dbFlags ?? 0) & 1) != 0
    }

    var isEmergency: Bool {
        let sq = (squawk ?? "").trimmingCharacters(in: .whitespaces)
        if sq == "7700" || sq == "7600" || sq == "7500" { return true }
        if let em = emergency?.lowercased(), !em.isEmpty, em != "none" { return true }
        return false
    }

    var emergencyBannerText: String? {
        let sq = (squawk ?? "").trimmingCharacters(in: .whitespaces)
        if sq == "7700" { return "SQUAWK 7700 · GENERAL EMERGENCY" }
        if sq == "7600" { return "SQUAWK 7600 · RADIO FAILURE" }
        if sq == "7500" { return "SQUAWK 7500 · HIJACK" }
        if let em = emergency, !em.isEmpty, em.lowercased() != "none" {
            return "EMERGENCY · \(em.uppercased())"
        }
        return nil
    }

    var effectiveHeading: Double {
        track ?? trueHeading ?? magHeading ?? 0
    }

    var verticalRateFpm: Double? {
        baroRateFpm ?? geomRateFpm
    }

    var aircraftClass: AircraftClass {
        let cat = (category ?? "").uppercased()
        let t = (aircraftType ?? "").uppercased()
        if cat == "A7" || GeoUtils.heliTypes.contains(t) { return .helicopter }
        if cat == "A5" || GeoUtils.heavyTypes.contains(t) { return .heavy }
        if cat == "A3" || cat == "A4" { return .airliner }
        if cat == "A1" || cat == "A2" || cat == "B1" || cat == "B2" || cat == "B4" { return .light }
        if t.hasPrefix("A31") || t.hasPrefix("A32") || t.hasPrefix("B73") || t.hasPrefix("B38") || t.hasPrefix("BCS") || t.hasPrefix("E19") || t.hasPrefix("DH8") || t.hasPrefix("AT7") {
            return .airliner
        }
        if (gsKt ?? 0) >= 240 || numericAltitudeFt >= 18000 { return .airliner }
        return .light
    }

    func classification(operatorName: String? = nil) -> String {
        if isMilitary { return "Military / Government" }
        if aircraftClass == .helicopter { return "Helicopter / Rotorcraft" }
        let combined = "\(operatorName ?? "") \(ownOp ?? "") \(flight ?? "")".uppercased()
        let t = (aircraftType ?? "").uppercased()
        if GeoUtils.cargoKeywords.contains(where: { combined.contains($0) }) ||
            t == "B74F" || t == "B77F" || t == "B76F" || t == "B75F" || t == "A33F" || t == "MD11" {
            return "Cargo / Freighter"
        }
        if aircraftClass == .heavy || aircraftClass == .airliner { return "Passenger Airliner" }
        return "General Aviation / Private"
    }

    var sourceDisplay: String {
        switch sourceType {
        case "adsb_icao": return "ADS-B"
        case "adsb_icao_nt": return "ADS-B NT"
        case "mlat": return "MLAT"
        case "tisb_icao", "tisb_other": return "TIS-B"
        case "adsr_icao": return "ADS-R"
        case "fr24": return "FR24"
        default: return (sourceType ?? "ADS-B").uppercased()
        }
    }
}

struct AirportEndpoint: Hashable {
    var name: String
    var city: String
    var iata: String
    var icao: String
    var latitude: Double?
    var longitude: Double?
    var timezone: String?
    var terminal: String?
    var gate: String?
    var baggage: String?

    var coordinate: CLLocationCoordinate2D? {
        guard let lat = latitude, let lon = longitude else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
}

struct FlightRouteInfo: Hashable {
    var callsignIcao: String
    var callsignIata: String?
    var airlineName: String?
    var origin: AirportEndpoint?
    var destination: AirportEndpoint?
}

struct FlightTimes: Hashable {
    var depScheduled: Date?
    var depEstimated: Date?
    var depActual: Date?
    var arrScheduled: Date?
    var arrEstimated: Date?
    var arrActual: Date?
}

struct AircraftPhoto: Identifiable, Hashable {
    let id: String
    let thumbnailURL: URL?
    let largeURL: URL?
    let photographer: String
    let linkURL: URL?
    let source: String
}

struct HistoricalTrackPoint: Identifiable, Hashable {
    var id: TimeInterval { timestamp.timeIntervalSince1970 }
    let timestamp: Date
    let lat: Double
    let lon: Double
    let altFt: Double
    let gsKt: Double
}

struct RecentFlightItem: Identifiable, Hashable {
    let id = UUID()
    let ident: String
    let originIata: String
    let originCity: String
    let destIata: String
    let destCity: String
    let aircraftType: String
    let depScheduled: Date?
    let depActual: Date?
    let arrScheduled: Date?
    let arrActual: Date?
    let status: String
}

struct AirframeProfile: Hashable {
    let hex: String
    let registration: String?
    let manufacturer: String?
    let fullModel: String?
    let operatorName: String?
    let countryOfReg: String?
    let countryFlag: String
    let msn: String?
    let buildYear: Int?
    let ageYears: Int?
}

struct UpperWeatherFallback: Hashable {
    let oatC: Double?
    let windSpeedKt: Double?
    let windDir: Double?
    let levelLabel: String
    let source: String
}

struct IncomingFlightInfo: Hashable {
    let ident: String
    let originIata: String
    let originCity: String
    let destIata: String
    let destCity: String
    let status: String
    let scheduledArrival: Date?
    let estimatedArrival: Date?
    let registration: String?
}

struct FlightDetails {
    let callsign: String
    let callsignIata: String?
    let airlineName: String?
    let airlineIata: String?
    let flightStatus: String?
    let aircraftType: String?
    let depRunway: String?
    let arrRunway: String?
    let route: FlightRouteInfo?
    let times: FlightTimes?
    let track: [HistoricalTrackPoint]
    let recentFlights: [RecentFlightItem]
    let incomingFlight: IncomingFlightInfo?
    let photos: [AircraftPhoto]
    let airframe: AirframeProfile
    let weatherFallback: UpperWeatherFallback?
}

struct TrailPoint: Hashable {
    let lat: Double
    let lon: Double
    let altFt: Double
    let gsKt: Double?
    let timestamp: Date
}
