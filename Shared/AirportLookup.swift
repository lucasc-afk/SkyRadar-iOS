import Foundation

/// Comprehensive built-in IATA / ICAO airport lookup dictionary so routes always display
/// full city names alongside airport codes (e.g., "Sydney (SYD) → Melbourne (MEL)").
public enum AirportLookup {
    public static let cityByIata: [String: String] = [
        // Australia & New Zealand
        "SYD": "Sydney", "MEL": "Melbourne", "BNE": "Brisbane", "PER": "Perth",
        "ADL": "Adelaide", "CBR": "Canberra", "OOL": "Gold Coast", "CNS": "Cairns",
        "HBA": "Hobart", "DRW": "Darwin", "TSV": "Townsville", "MCY": "Sunshine Coast",
        "NTL": "Newcastle", "AVV": "Avalon", "LST": "Launceston", "AYQ": "Uluru",
        "ASP": "Alice Springs", "PPP": "Proserpine", "HTI": "Hamilton Island",
        "CFS": "Coffs Harbour", "BNK": "Ballina", "ABX": "Albury", "ROK": "Rockhampton",
        "MKY": "Mackay", "BME": "Broome", "KTA": "Karratha", "PHE": "Port Hedland",
        "AKL": "Auckland", "CHC": "Christchurch", "WLG": "Wellington", "ZQN": "Queenstown",
        "DUD": "Dunedin", "ROT": "Rotorua", "NAN": "Nadi", "SUV": "Suva",
        "NOU": "Noumea", "POM": "Port Moresby", "APW": "Apia", "RAR": "Rarotonga",

        // Taiwan, Hong Kong, Macau & China
        "TPE": "Taipei Taoyuan", "TSA": "Taipei Songshan", "KHH": "Kaohsiung",
        "RMQ": "Taichung", "TNN": "Tainan", "HUN": "Hualien", "TTT": "Taitung",
        "KNH": "Kinmen", "MZG": "Penghu",
        "HKG": "Hong Kong", "MFM": "Macau",
        "PVG": "Shanghai Pudong", "SHA": "Shanghai Hongqiao", "PEK": "Beijing Capital",
        "PKX": "Beijing Daxing", "CAN": "Guangzhou", "SZX": "Shenzhen", "CTU": "Chengdu",
        "TFU": "Chengdu Tianfu", "CKG": "Chongqing", "XMN": "Xiamen", "FOC": "Fuzhou",
        "HGH": "Hangzhou", "NKG": "Nanjing", "WUH": "Wuhan", "XIY": "Xi'an",
        "KMG": "Kunming", "TAO": "Qingdao", "CSX": "Changsha", "CGO": "Zhengzhou",

        // Japan & South Korea
        "HND": "Tokyo Haneda", "NRT": "Tokyo Narita", "KIX": "Osaka Kansai",
        "ITM": "Osaka Itami", "NGO": "Nagoya", "CTS": "Sapporo", "FUK": "Fukuoka",
        "OKA": "Okinawa", "SDJ": "Sendai", "HIJ": "Hiroshima", "KOJ": "Kagoshima",
        "ICN": "Seoul Incheon", "GMP": "Seoul Gimpo", "PUS": "Busan", "CJU": "Jeju",

        // Southeast Asia & South Asia
        "SIN": "Singapore", "KUL": "Kuala Lumpur", "PEN": "Penang", "BKI": "Kota Kinabalu",
        "BKK": "Bangkok", "DMK": "Bangkok Don Mueang", "HKT": "Phuket", "CNX": "Chiang Mai",
        "SGN": "Ho Chi Minh City", "HAN": "Hanoi", "DAD": "Da Nang", "PQC": "Phu Quoc",
        "MNL": "Manila", "CEB": "Cebu", "CRK": "Clark",
        "CGK": "Jakarta", "DPS": "Bali Denpasar", "SUB": "Surabaya",
        "RGN": "Yangon", "PNH": "Phnom Penh", "REP": "Siem Reap", "BWN": "Bandar Seri Begawan",
        "DEL": "New Delhi", "BOM": "Mumbai", "BLR": "Bengaluru", "MAA": "Chennai",
        "HYD": "Hyderabad", "CCU": "Kolkata", "COK": "Kochi", "CMB": "Colombo",
        "DAC": "Dhaka", "KTM": "Kathmandu", "MLE": "Male",

        // Middle East
        "DXB": "Dubai", "DWC": "Dubai Al Maktoum", "AUH": "Abu Dhabi", "SHJ": "Sharjah",
        "DOH": "Doha", "RUH": "Riyadh", "JED": "Jeddah", "BAH": "Bahrain",
        "MCT": "Muscat", "KWI": "Kuwait", "AMM": "Amman", "TLV": "Tel Aviv",

        // Europe
        "LHR": "London Heathrow", "LGW": "London Gatwick", "STN": "London Stansted",
        "MAN": "Manchester", "EDI": "Edinburgh", "DUB": "Dublin",
        "CDG": "Paris CDG", "ORY": "Paris Orly", "AMS": "Amsterdam",
        "FRA": "Frankfurt", "MUC": "Munich", "BER": "Berlin", "DUS": "Dusseldorf",
        "ZRH": "Zurich", "GVA": "Geneva", "VIE": "Vienna", "BRU": "Brussels",
        "MAD": "Madrid", "BCN": "Barcelona", "LIS": "Lisbon",
        "FCO": "Rome", "MXP": "Milan", "VCE": "Venice", "ATH": "Athens",
        "IST": "Istanbul", "SAW": "Istanbul Sabiha", "CPH": "Copenhagen",
        "ARN": "Stockholm", "OSL": "Oslo", "HEL": "Helsinki", "WAW": "Warsaw",
        "PRG": "Prague", "BUD": "Budapest", "KEF": "Reykjavik",

        // North & South America
        "JFK": "New York JFK", "EWR": "Newark", "LGA": "New York LaGuardia",
        "LAX": "Los Angeles", "SFO": "San Francisco", "SEA": "Seattle", "SAN": "San Diego",
        "LAS": "Las Vegas", "PHX": "Phoenix", "DEN": "Denver", "DFW": "Dallas",
        "IAH": "Houston", "ORD": "Chicago", "ATL": "Atlanta", "MIA": "Miami",
        "MCO": "Orlando", "BOS": "Boston", "IAD": "Washington Dulles", "DCA": "Washington",
        "HNL": "Honolulu", "OGG": "Maui", "ANC": "Anchorage",
        "YVR": "Vancouver", "YYZ": "Toronto", "YUL": "Montreal", "YYC": "Calgary",
        "MEX": "Mexico City", "CUN": "Cancun", "BOG": "Bogota", "LIM": "Lima",
        "SCL": "Santiago", "GRU": "Sao Paulo", "EZE": "Buenos Aires",

        // Africa
        "JNB": "Johannesburg", "CPT": "Cape Town", "CAI": "Cairo",
        "ADD": "Addis Ababa", "NBO": "Nairobi", "CMN": "Casablanca", "MRU": "Mauritius"
    ]

    public static func cityName(for code: String?, fallback: String? = nil) -> String {
        let cleaned = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if let known = cityByIata[cleaned] {
            return known
        }
        if let fb = fallback?.trimmingCharacters(in: .whitespacesAndNewlines), !fb.isEmpty {
            // Strip trailing country or "Intl" clutter if overly long
            if let comma = fb.firstIndex(of: ",") {
                return String(fb[..<comma]).trimmingCharacters(in: .whitespaces)
            }
            return fb.replacingOccurrences(of: " Intl", with: "")
                .replacingOccurrences(of: " Airport", with: "")
                .trimmingCharacters(in: .whitespaces)
        }
        return cleaned.isEmpty ? "Unknown" : cleaned
    }

    public static func cityAndCode(iata: String?, fallbackCity: String? = nil) -> String {
        let code = (iata ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !code.isEmpty, code != "---" else { return "—" }
        let city = cityName(for: code, fallback: fallbackCity)
        if city.uppercased() == code { return code }
        return "\(city) (\(code))"
    }
}
