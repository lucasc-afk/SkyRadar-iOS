import Foundation

/// Comprehensive built-in IATA airport lookup dictionary with City, Country Name, and Country Code
/// so routes always display city + country (e.g., "Melbourne, Australia" or "Melbourne, AU").
public enum AirportLookup {
    public struct AirportMeta {
        public let city: String
        public let country: String
        public let countryCode: String

        public init(_ city: String, _ country: String, _ countryCode: String) {
            self.city = city
            self.country = country
            self.countryCode = countryCode
        }
    }

    public static let metaByIata: [String: AirportMeta] = [
        // Australia
        "SYD": .init("Sydney", "Australia", "AU"),
        "MEL": .init("Melbourne", "Australia", "AU"),
        "BNE": .init("Brisbane", "Australia", "AU"),
        "PER": .init("Perth", "Australia", "AU"),
        "ADL": .init("Adelaide", "Australia", "AU"),
        "CBR": .init("Canberra", "Australia", "AU"),
        "OOL": .init("Gold Coast", "Australia", "AU"),
        "CNS": .init("Cairns", "Australia", "AU"),
        "HBA": .init("Hobart", "Australia", "AU"),
        "DRW": .init("Darwin", "Australia", "AU"),
        "TSV": .init("Townsville", "Australia", "AU"),
        "MCY": .init("Sunshine Coast", "Australia", "AU"),
        "NTL": .init("Newcastle", "Australia", "AU"),
        "AVV": .init("Avalon", "Australia", "AU"),
        "LST": .init("Launceston", "Australia", "AU"),
        "AYQ": .init("Uluru", "Australia", "AU"),
        "ASP": .init("Alice Springs", "Australia", "AU"),
        "PPP": .init("Proserpine", "Australia", "AU"),
        "HTI": .init("Hamilton Island", "Australia", "AU"),
        "CFS": .init("Coffs Harbour", "Australia", "AU"),
        "BNK": .init("Ballina", "Australia", "AU"),
        "ABX": .init("Albury", "Australia", "AU"),
        "ROK": .init("Rockhampton", "Australia", "AU"),
        "MKY": .init("Mackay", "Australia", "AU"),
        "BME": .init("Broome", "Australia", "AU"),
        "KTA": .init("Karratha", "Australia", "AU"),
        "PHE": .init("Port Hedland", "Australia", "AU"),
        "OAG": .init("Orange", "Australia", "AU"),
        "WGA": .init("Wagga Wagga", "Australia", "AU"),
        "DBO": .init("Dubbo", "Australia", "AU"),
        "TMW": .init("Tamworth", "Australia", "AU"),
        "ARM": .init("Armidale", "Australia", "AU"),
        "PQQ": .init("Port Macquarie", "Australia", "AU"),
        "BHQ": .init("Broken Hill", "Australia", "AU"),
        "LDH": .init("Lord Howe Island", "Australia", "AU"),
        "NLK": .init("Norfolk Island", "Australia", "AU"),

        // New Zealand & Pacific
        "AKL": .init("Auckland", "New Zealand", "NZ"),
        "CHC": .init("Christchurch", "New Zealand", "NZ"),
        "WLG": .init("Wellington", "New Zealand", "NZ"),
        "ZQN": .init("Queenstown", "New Zealand", "NZ"),
        "DUD": .init("Dunedin", "New Zealand", "NZ"),
        "ROT": .init("Rotorua", "New Zealand", "NZ"),
        "NAN": .init("Nadi", "Fiji", "FJ"),
        "SUV": .init("Suva", "Fiji", "FJ"),
        "NOU": .init("Noumea", "New Caledonia", "NC"),
        "POM": .init("Port Moresby", "Papua New Guinea", "PG"),
        "APW": .init("Apia", "Samoa", "WS"),
        "RAR": .init("Rarotonga", "Cook Islands", "CK"),
        "VLI": .init("Port Vila", "Vanuatu", "VU"),

        // Taiwan, Hong Kong, Macau & China
        "TPE": .init("Taipei Taoyuan", "Taiwan", "TW"),
        "TSA": .init("Taipei Songshan", "Taiwan", "TW"),
        "KHH": .init("Kaohsiung", "Taiwan", "TW"),
        "RMQ": .init("Taichung", "Taiwan", "TW"),
        "TNN": .init("Tainan", "Taiwan", "TW"),
        "HUN": .init("Hualien", "Taiwan", "TW"),
        "TTT": .init("Taitung", "Taiwan", "TW"),
        "KNH": .init("Kinmen", "Taiwan", "TW"),
        "MZG": .init("Penghu", "Taiwan", "TW"),
        "HKG": .init("Hong Kong", "Hong Kong", "HK"),
        "MFM": .init("Macau", "Macau", "MO"),
        "PVG": .init("Shanghai Pudong", "China", "CN"),
        "SHA": .init("Shanghai Hongqiao", "China", "CN"),
        "PEK": .init("Beijing Capital", "China", "CN"),
        "PKX": .init("Beijing Daxing", "China", "CN"),
        "CAN": .init("Guangzhou", "China", "CN"),
        "SZX": .init("Shenzhen", "China", "CN"),
        "CTU": .init("Chengdu", "China", "CN"),
        "TFU": .init("Chengdu Tianfu", "China", "CN"),
        "CKG": .init("Chongqing", "China", "CN"),
        "XMN": .init("Xiamen", "China", "CN"),
        "FOC": .init("Fuzhou", "China", "CN"),
        "HGH": .init("Hangzhou", "China", "CN"),
        "NKG": .init("Nanjing", "China", "CN"),
        "WUH": .init("Wuhan", "China", "CN"),
        "XIY": .init("Xi'an", "China", "CN"),
        "KMG": .init("Kunming", "China", "CN"),
        "TAO": .init("Qingdao", "China", "CN"),
        "CSX": .init("Changsha", "China", "CN"),
        "CGO": .init("Zhengzhou", "China", "CN"),

        // Japan & South Korea
        "HND": .init("Tokyo Haneda", "Japan", "JP"),
        "NRT": .init("Tokyo Narita", "Japan", "JP"),
        "KIX": .init("Osaka Kansai", "Japan", "JP"),
        "ITM": .init("Osaka Itami", "Japan", "JP"),
        "NGO": .init("Nagoya", "Japan", "JP"),
        "CTS": .init("Sapporo", "Japan", "JP"),
        "FUK": .init("Fukuoka", "Japan", "JP"),
        "OKA": .init("Okinawa", "Japan", "JP"),
        "SDJ": .init("Sendai", "Japan", "JP"),
        "HIJ": .init("Hiroshima", "Japan", "JP"),
        "KOJ": .init("Kagoshima", "Japan", "JP"),
        "ICN": .init("Seoul Incheon", "South Korea", "KR"),
        "GMP": .init("Seoul Gimpo", "South Korea", "KR"),
        "PUS": .init("Busan", "South Korea", "KR"),
        "CJU": .init("Jeju", "South Korea", "KR"),

        // Southeast Asia & South Asia
        "SIN": .init("Singapore", "Singapore", "SG"),
        "KUL": .init("Kuala Lumpur", "Malaysia", "MY"),
        "PEN": .init("Penang", "Malaysia", "MY"),
        "BKI": .init("Kota Kinabalu", "Malaysia", "MY"),
        "BKK": .init("Bangkok", "Thailand", "TH"),
        "DMK": .init("Bangkok Don Mueang", "Thailand", "TH"),
        "HKT": .init("Phuket", "Thailand", "TH"),
        "CNX": .init("Chiang Mai", "Thailand", "TH"),
        "SGN": .init("Ho Chi Minh City", "Vietnam", "VN"),
        "HAN": .init("Hanoi", "Vietnam", "VN"),
        "DAD": .init("Da Nang", "Vietnam", "VN"),
        "PQC": .init("Phu Quoc", "Vietnam", "VN"),
        "MNL": .init("Manila", "Philippines", "PH"),
        "CEB": .init("Cebu", "Philippines", "PH"),
        "CRK": .init("Clark", "Philippines", "PH"),
        "CGK": .init("Jakarta", "Indonesia", "ID"),
        "DPS": .init("Bali Denpasar", "Indonesia", "ID"),
        "SUB": .init("Surabaya", "Indonesia", "ID"),
        "RGN": .init("Yangon", "Myanmar", "MM"),
        "PNH": .init("Phnom Penh", "Cambodia", "KH"),
        "REP": .init("Siem Reap", "Cambodia", "KH"),
        "BWN": .init("Bandar Seri Begawan", "Brunei", "BN"),
        "DEL": .init("New Delhi", "India", "IN"),
        "BOM": .init("Mumbai", "India", "IN"),
        "BLR": .init("Bengaluru", "India", "IN"),
        "MAA": .init("Chennai", "India", "IN"),
        "HYD": .init("Hyderabad", "India", "IN"),
        "CCU": .init("Kolkata", "India", "IN"),
        "COK": .init("Kochi", "India", "IN"),
        "CMB": .init("Colombo", "Sri Lanka", "LK"),
        "DAC": .init("Dhaka", "Bangladesh", "BD"),
        "KTM": .init("Kathmandu", "Nepal", "NP"),
        "MLE": .init("Male", "Maldives", "MV"),

        // Middle East
        "DXB": .init("Dubai", "UAE", "AE"),
        "DWC": .init("Dubai Al Maktoum", "UAE", "AE"),
        "AUH": .init("Abu Dhabi", "UAE", "AE"),
        "SHJ": .init("Sharjah", "UAE", "AE"),
        "DOH": .init("Doha", "Qatar", "QA"),
        "RUH": .init("Riyadh", "Saudi Arabia", "SA"),
        "JED": .init("Jeddah", "Saudi Arabia", "SA"),
        "BAH": .init("Bahrain", "Bahrain", "BH"),
        "MCT": .init("Muscat", "Oman", "OM"),
        "KWI": .init("Kuwait", "Kuwait", "KW"),
        "AMM": .init("Amman", "Jordan", "JO"),
        "TLV": .init("Tel Aviv", "Israel", "IL"),

        // Europe
        "LHR": .init("London Heathrow", "United Kingdom", "UK"),
        "LGW": .init("London Gatwick", "United Kingdom", "UK"),
        "STN": .init("London Stansted", "United Kingdom", "UK"),
        "MAN": .init("Manchester", "United Kingdom", "UK"),
        "EDI": .init("Edinburgh", "United Kingdom", "UK"),
        "DUB": .init("Dublin", "Ireland", "IE"),
        "CDG": .init("Paris CDG", "France", "FR"),
        "ORY": .init("Paris Orly", "France", "FR"),
        "AMS": .init("Amsterdam", "Netherlands", "NL"),
        "FRA": .init("Frankfurt", "Germany", "DE"),
        "MUC": .init("Munich", "Germany", "DE"),
        "BER": .init("Berlin", "Germany", "DE"),
        "DUS": .init("Dusseldorf", "Germany", "DE"),
        "ZRH": .init("Zurich", "Switzerland", "CH"),
        "GVA": .init("Geneva", "Switzerland", "CH"),
        "VIE": .init("Vienna", "Austria", "AT"),
        "BRU": .init("Brussels", "Belgium", "BE"),
        "MAD": .init("Madrid", "Spain", "ES"),
        "BCN": .init("Barcelona", "Spain", "ES"),
        "LIS": .init("Lisbon", "Portugal", "PT"),
        "FCO": .init("Rome", "Italy", "IT"),
        "MXP": .init("Milan", "Italy", "IT"),
        "VCE": .init("Venice", "Italy", "IT"),
        "ATH": .init("Athens", "Greece", "GR"),
        "IST": .init("Istanbul", "Turkey", "TR"),
        "SAW": .init("Istanbul Sabiha", "Turkey", "TR"),
        "CPH": .init("Copenhagen", "Denmark", "DK"),
        "ARN": .init("Stockholm", "Sweden", "SE"),
        "OSL": .init("Oslo", "Norway", "NO"),
        "HEL": .init("Helsinki", "Finland", "FI"),
        "WAW": .init("Warsaw", "Poland", "PL"),
        "PRG": .init("Prague", "Czechia", "CZ"),
        "BUD": .init("Budapest", "Hungary", "HU"),
        "KEF": .init("Reykjavik", "Iceland", "IS"),

        // North & South America
        "JFK": .init("New York JFK", "United States", "US"),
        "EWR": .init("Newark", "United States", "US"),
        "LGA": .init("New York LaGuardia", "United States", "US"),
        "LAX": .init("Los Angeles", "United States", "US"),
        "SFO": .init("San Francisco", "United States", "US"),
        "SEA": .init("Seattle", "United States", "US"),
        "SAN": .init("San Diego", "United States", "US"),
        "LAS": .init("Las Vegas", "United States", "US"),
        "PHX": .init("Phoenix", "United States", "US"),
        "DEN": .init("Denver", "United States", "US"),
        "DFW": .init("Dallas", "United States", "US"),
        "IAH": .init("Houston", "United States", "US"),
        "ORD": .init("Chicago", "United States", "US"),
        "ATL": .init("Atlanta", "United States", "US"),
        "MIA": .init("Miami", "United States", "US"),
        "MCO": .init("Orlando", "United States", "US"),
        "BOS": .init("Boston", "United States", "US"),
        "IAD": .init("Washington Dulles", "United States", "US"),
        "DCA": .init("Washington", "United States", "US"),
        "HNL": .init("Honolulu", "United States", "US"),
        "OGG": .init("Maui", "United States", "US"),
        "ANC": .init("Anchorage", "United States", "US"),
        "YVR": .init("Vancouver", "Canada", "CA"),
        "YYZ": .init("Toronto", "Canada", "CA"),
        "YUL": .init("Montreal", "Canada", "CA"),
        "YYC": .init("Calgary", "Canada", "CA"),
        "MEX": .init("Mexico City", "Mexico", "MX"),
        "CUN": .init("Cancun", "Mexico", "MX"),
        "BOG": .init("Bogota", "Colombia", "CO"),
        "LIM": .init("Lima", "Peru", "PE"),
        "SCL": .init("Santiago", "Chile", "CL"),
        "GRU": .init("Sao Paulo", "Brazil", "BR"),
        "EZE": .init("Buenos Aires", "Argentina", "AR"),

        // Africa
        "JNB": .init("Johannesburg", "South Africa", "ZA"),
        "CPT": .init("Cape Town", "South Africa", "ZA"),
        "CAI": .init("Cairo", "Egypt", "EG"),
        "ADD": .init("Addis Ababa", "Ethiopia", "ET"),
        "NBO": .init("Nairobi", "Kenya", "KE"),
        "CMN": .init("Casablanca", "Morocco", "MA"),
        "MRU": .init("Mauritius", "Mauritius", "MU")
    ]

    public static func cityName(for code: String?, fallback: String? = nil) -> String {
        let cleaned = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if let meta = metaByIata[cleaned] {
            return meta.city
        }
        if let fb = fallback?.trimmingCharacters(in: .whitespacesAndNewlines), !fb.isEmpty {
            if let comma = fb.firstIndex(of: ",") {
                return String(fb[..<comma]).trimmingCharacters(in: .whitespaces)
            }
            return fb.replacingOccurrences(of: " Intl", with: "")
                .replacingOccurrences(of: " Airport", with: "")
                .trimmingCharacters(in: .whitespaces)
        }
        return cleaned.isEmpty ? "Unknown" : cleaned
    }

    public static func countryName(for code: String?) -> String? {
        let cleaned = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return metaByIata[cleaned]?.country
    }

    public static func countryCode(for code: String?) -> String? {
        let cleaned = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return metaByIata[cleaned]?.countryCode
    }

    /// Returns "Melbourne, Australia" (compact: false) or "Melbourne, AU" (compact: true).
    public static func cityAndCountry(for code: String?, fallbackCity: String? = nil, compact: Bool = false) -> String {
        let cleaned = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if let meta = metaByIata[cleaned] {
            if meta.city == meta.country {
                return compact ? "\(meta.city), \(meta.countryCode)" : meta.city
            }
            return compact ? "\(meta.city), \(meta.countryCode)" : "\(meta.city), \(meta.country)"
        }
        return cityName(for: code, fallback: fallbackCity)
    }

    public static func cityAndCode(iata: String?, fallbackCity: String? = nil) -> String {
        let code = (iata ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !code.isEmpty, code != "---" else { return "—" }
        let city = cityName(for: code, fallback: fallbackCity)
        if city.uppercased() == code { return code }
        return "\(city) (\(code))"
    }
}
