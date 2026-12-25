import Foundation
import CoreLocation

struct MajorAirportPin: Identifiable, Hashable {
    var id: String { icao }
    let iata: String
    let icao: String
    let name: String
    let city: String
    let countryFlag: String
    let timezone: String
    let lat: Double
    let lon: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    static let catalog: [MajorAirportPin] = [
        MajorAirportPin(iata: "SYD", icao: "YSSY", name: "Sydney Kingsford Smith Airport", city: "雪梨", countryFlag: "🇦🇺", timezone: "Australia/Sydney", lat: -33.9461, lon: 151.1772),
        MajorAirportPin(iata: "MEL", icao: "YMML", name: "Melbourne Airport", city: "墨爾本", countryFlag: "🇦🇺", timezone: "Australia/Melbourne", lat: -37.669, lon: 144.841),
        MajorAirportPin(iata: "BNE", icao: "YBBN", name: "Brisbane Airport", city: "布里斯本", countryFlag: "🇦🇺", timezone: "Australia/Brisbane", lat: -27.3842, lon: 153.1175),
        MajorAirportPin(iata: "CBR", icao: "YSCB", name: "Canberra Airport", city: "坎培拉", countryFlag: "🇦🇺", timezone: "Australia/Sydney", lat: -35.3069, lon: 149.195),
        MajorAirportPin(iata: "OOL", icao: "YBCG", name: "Gold Coast Airport", city: "黃金海岸", countryFlag: "🇦🇺", timezone: "Australia/Brisbane", lat: -28.1644, lon: 153.5047),
        MajorAirportPin(iata: "ADL", icao: "YPAD", name: "Adelaide Airport", city: "阿德萊德", countryFlag: "🇦🇺", timezone: "Australia/Adelaide", lat: -34.945, lon: 138.5306),
        MajorAirportPin(iata: "PER", icao: "YPPH", name: "Perth Airport", city: "伯斯", countryFlag: "🇦🇺", timezone: "Australia/Perth", lat: -31.9403, lon: 115.9669),
        MajorAirportPin(iata: "AKL", icao: "NZAA", name: "Auckland Airport", city: "奧克蘭", countryFlag: "🇳🇿", timezone: "Pacific/Auckland", lat: -37.0082, lon: 174.785),
        MajorAirportPin(iata: "TPE", icao: "RCTP", name: "Taiwan Taoyuan Intl Airport", city: "台北桃園", countryFlag: "🇹🇼", timezone: "Asia/Taipei", lat: 25.0777, lon: 121.2328),
        MajorAirportPin(iata: "TSA", icao: "RCSS", name: "Taipei Songshan Airport", city: "台北松山", countryFlag: "🇹🇼", timezone: "Asia/Taipei", lat: 25.0694, lon: 121.5525),
        MajorAirportPin(iata: "KHH", icao: "RCKH", name: "Kaohsiung Intl Airport", city: "高雄小港", countryFlag: "🇹🇼", timezone: "Asia/Taipei", lat: 22.5771, lon: 120.35),
        MajorAirportPin(iata: "HKG", icao: "VHHH", name: "Hong Kong Intl Airport", city: "香港", countryFlag: "🇭🇰", timezone: "Asia/Hong_Kong", lat: 22.308, lon: 113.9185),
        MajorAirportPin(iata: "SIN", icao: "WSSS", name: "Singapore Changi Airport", city: "新加坡", countryFlag: "🇸🇬", timezone: "Asia/Singapore", lat: 1.3644, lon: 103.9915),
        MajorAirportPin(iata: "HND", icao: "RJTT", name: "Tokyo Haneda Airport", city: "東京羽田", countryFlag: "🇯🇵", timezone: "Asia/Tokyo", lat: 35.5494, lon: 139.7798),
        MajorAirportPin(iata: "NRT", icao: "RJAA", name: "Tokyo Narita Intl Airport", city: "東京成田", countryFlag: "🇯🇵", timezone: "Asia/Tokyo", lat: 35.772, lon: 140.3929),
        MajorAirportPin(iata: "ICN", icao: "RKSI", name: "Seoul Incheon Intl Airport", city: "首爾仁川", countryFlag: "🇰🇷", timezone: "Asia/Seoul", lat: 37.4602, lon: 126.4407),
        MajorAirportPin(iata: "LHR", icao: "EGLL", name: "London Heathrow Airport", city: "倫敦希斯洛", countryFlag: "🇬🇧", timezone: "Europe/London", lat: 51.47, lon: -0.4543),
        MajorAirportPin(iata: "DXB", icao: "OMDB", name: "Dubai Intl Airport", city: "杜拜", countryFlag: "🇦🇪", timezone: "Asia/Dubai", lat: 25.2532, lon: 55.3657),
        MajorAirportPin(iata: "JFK", icao: "KJFK", name: "New York JFK Intl Airport", city: "紐約甘迺迪", countryFlag: "🇺🇸", timezone: "America/New_York", lat: 40.6413, lon: -73.7781),
        MajorAirportPin(iata: "LAX", icao: "KLAX", name: "Los Angeles Intl Airport", city: "洛杉磯", countryFlag: "🇺🇸", timezone: "America/Los_Angeles", lat: 33.9416, lon: -118.4085),
        MajorAirportPin(iata: "YVR", icao: "CYVR", name: "Vancouver Intl Airport", city: "溫哥華", countryFlag: "🇨🇦", timezone: "America/Vancouver", lat: 49.1947, lon: -123.1825)
    ]

    static let quickHubs: [MajorAirportPin] = catalog.filter {
        ["SYD", "MEL", "TPE", "HND", "LHR", "JFK"].contains($0.iata)
    }
}

struct AirportMetar: Hashable {
    let icao: String
    let reportTime: String?
    let tempC: Double?
    let dewpointC: Double?
    let windDir: Int?
    let isVariableWind: Bool
    let windSpeedKt: Double?
    let windGustKt: Double?
    let visibilitySm: String?
    let altimeterHpa: Int?
    let wxString: String?
    let flightCategory: String?
    let rawMetar: String?
    let source: String
}

struct AirportRunway: Identifiable, Hashable {
    var id: String { designation }
    let designation: String
    let lengthFt: Int
    let lengthM: Int
    let widthFt: Int
    let widthM: Int
    let surface: String
}

struct AirportPhoto: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let caption: String
    let credit: String
}

struct AirportDisruptions: Hashable {
    let delayIndex: Double
    let status: String
    let messages: [String]
}

struct AirportStats: Hashable {
    let totalObserved: Int
    let delayedCount: Int
    let cancelledCount: Int
    let onTimePct: Int?
    let liveAirborneCount: Int
    let onGroundCount: Int
}

struct AirportEventItem: Identifiable, Hashable {
    let id = UUID()
    let type: String
    let text: String
}

enum AirportScheduleMode: String {
    case departures
    case arrivals
}

struct AirportScheduleWindowResult {
    let flights: [AirportBoardFlight]
    let windowStart: Date
    let windowEnd: Date
    let sourceName: String
    let needsExtendedApiKeyHint: Bool
}

struct AirportBoardFlight: Identifiable, Hashable {
    let id = UUID()
    let hex: String
    let callsign: String
    let iataFlight: String
    let airlineName: String
    let airlineIata: String?
    let aircraftType: String
    let aircraftDesc: String
    let otherIata: String
    let otherCity: String
    let eventDate: Date?
    var scheduledDate: Date? = nil
    var estimatedOrActualDate: Date? = nil
    let displayTime: String
    let status: String
    let statusColor: String // "green", "amber", "red", "gray"
    let registration: String?
    let isLive: Bool
    let isScheduledOnly: Bool
    let altFt: Double?
    let gsKt: Double?
    let lat: Double?
    let lon: Double?

    /// Stable deduplication key combining operating flight number and 30-minute time bucket
    var dedupeKey: String {
        let ident = (iataFlight.isEmpty ? callsign : iataFlight)
            .replacingOccurrences(of: " ", with: "")
            .uppercased()
        if let d = eventDate {
            let bucket = Int(d.timeIntervalSince1970 / 1800.0)
            return "\(ident)#\(bucket)"
        }
        return "\(ident)#\(displayTime)"
    }
}

struct AirportOnGroundAircraft: Identifiable, Hashable {
    var id: String { hex }
    let hex: String
    let callsign: String
    let iataFlight: String?
    let airlineName: String
    let airlineIata: String?
    let registration: String?
    let aircraftType: String
    let aircraftDesc: String
    let gsKt: Double
    let track: Double
    let lat: Double
    let lon: Double
    let status: String
}

struct AirportBoardData {
    let icao: String
    let iata: String
    let timezone: String?
    let elevationM: Int?
    let freqs: String?
    let photos: [AirportPhoto]
    let metar: AirportMetar?
    let runways: [AirportRunway]
    let disruptions: AirportDisruptions
    let stats: AirportStats
    let latestEvents: [AirportEventItem]
    let departures: [AirportBoardFlight]
    let arrivals: [AirportBoardFlight]
    let onGround: [AirportOnGroundAircraft]
    let updatedAt: Date
}
