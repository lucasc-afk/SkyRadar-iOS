import Foundation
import CoreLocation

/// 100% standalone native iOS aviation data service (no localhost server required).
/// Aggregates real live feeds directly via URLSession async/await with TTL caching and multi-source fallbacks.
actor AviationAPIService {
    static let shared = AviationAPIService()

    private let session: URLSession
    private var lastFeedCall: Date = .distantPast

    private struct CacheEntry {
        let value: Any
        let expiresAt: Date
    }

    private var cache: [String: CacheEntry] = [:]
    private var lastGoodRadar: (provider: String, aircraft: [Aircraft], lat: Double, lon: Double, savedAt: Date)?

    private let appUserAgent = "SkyRadar-iOS/2.0 (+https://github.com/lucasc-afk/SkyRadar-iOS)"
    private let browserUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"

    private let typeAliasMap: [String: [String]] = [
        "B787": ["B789", "B788", "B78X"],
        "B777": ["B77W", "B772", "B77L"],
        "B737": ["B738", "B38M", "B737"],
        "A220": ["BCS3", "BCS1"],
        "A350": ["A359", "A35K"],
        "A380": ["A388"],
        "A330": ["A333", "A332", "A339"]
    ]

    private let wikiAirportMap: [String: String] = [
        "YSSY": "Sydney_Airport",
        "YMML": "Melbourne_Airport",
        "YBBN": "Brisbane_Airport",
        "YSCB": "Canberra_Airport",
        "YBCG": "Gold_Coast_Airport",
        "YPAD": "Adelaide_Airport",
        "YPPH": "Perth_Airport",
        "NZAA": "Auckland_Airport",
        "RCTP": "Taoyuan_International_Airport",
        "RCSS": "Taipei_Songshan_Airport",
        "RCKH": "Kaohsiung_International_Airport",
        "VHHH": "Hong_Kong_International_Airport",
        "WSSS": "Singapore_Changi_Airport",
        "RJTT": "Haneda_Airport",
        "RJAA": "Narita_International_Airport",
        "RKSI": "Incheon_International_Airport",
        "EGLL": "Heathrow_Airport",
        "OMDB": "Dubai_International_Airport",
        "KJFK": "John_F._Kennedy_International_Airport",
        "KLAX": "Los_Angeles_International_Airport",
        "CYVR": "Vancouver_International_Airport"
    ]

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 15
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: cfg)
    }

    // MARK: - Cache Helpers

    private func getCached<T>(_ key: String) -> T? {
        guard let entry = cache[key] else { return nil }
        if Date() > entry.expiresAt {
            cache.removeValue(forKey: key)
            return nil
        }
        return entry.value as? T
    }

    private func setCached(_ key: String, value: Any, ttl: TimeInterval) {
        cache[key] = CacheEntry(value: value, expiresAt: Date().addingTimeInterval(ttl))
        if cache.count > 1200 {
            let now = Date()
            cache = cache.filter { $0.value.expiresAt > now }
        }
    }

    private func paceAdsbFeed() async {
        let elapsed = Date().timeIntervalSince(lastFeedCall)
        if elapsed < 1.15 {
            let waitNs = UInt64((1.15 - elapsed) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: waitNs)
        }
        lastFeedCall = Date()
    }

    // MARK: - Low-Level Fetch

    private func fetchData(urlString: String, browserHeaders: Bool = false, timeout: TimeInterval = 9) async throws -> (Data, Int) {
        guard let url = URL(string: urlString) else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.setValue(browserHeaders ? browserUserAgent : appUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(browserHeaders ? "text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8" : "application/json", forHTTPHeaderField: "Accept")
        req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")

        let (data, response) = try await session.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return (data, status)
    }

    private func fetchJSONObject(urlString: String, browserHeaders: Bool = false, timeout: TimeInterval = 9) async throws -> Any {
        let (data, status) = try await fetchData(urlString: urlString, browserHeaders: browserHeaders, timeout: timeout)
        guard (200...299).contains(status) else {
            throw NSError(domain: "SkyRadarAPI", code: status, userInfo: [NSLocalizedDescriptionKey: "HTTP \(status)"])
        }
        return try JSONSerialization.jsonObject(with: data, options: [])
    }

    // MARK: - 1. Multi-Source Live Radar

    private struct FR24ZoneEntry {
        let fr24Id: String
        let hex: String
        let lat: Double
        let lon: Double
        let track: Double
        let altBaro: Double
        let gs: Double
        let squawk: String?
        let type: String?
        let reg: String?
        let originIata: String
        let destIata: String
        let iataFlight: String
        let onGround: Bool
        let baroRate: Double
        let callsign: String
        let airlineIcao: String
    }

    private func fetchFR24Zone(lat: Double, lon: Double, radiusNm: Double) async -> (byHex: [String: FR24ZoneEntry], byCallsign: [String: FR24ZoneEntry], list: [FR24ZoneEntry]) {
        let degLat = min(8.0, max(1.2, radiusNm / 55.0))
        let cosLat = max(0.25, cos(lat * .pi / 180.0))
        let degLon = min(12.0, degLat / cosLat)

        let north = String(format: "%.2f", min(85.0, lat + degLat))
        let south = String(format: "%.2f", max(-85.0, lat - degLat))
        let west = String(format: "%.2f", max(-180.0, lon - degLon))
        let east = String(format: "%.2f", min(180.0, lon + degLon))

        let key = "fr24zone:\(north):\(south):\(west):\(east)"
        if let cached: ([String: FR24ZoneEntry], [String: FR24ZoneEntry], [FR24ZoneEntry]) = getCached(key) {
            return cached
        }

        let url = "https://data-cloud.flightradar24.com/zones/fcgi/feed.js?bounds=\(north),\(south),\(west),\(east)&faa=1&satellite=1&mlat=1&flarm=1&adsb=1&gnd=1&air=1&vehicles=0&estimated=1&maxage=14400&gliders=1&stats=0"
        guard let dict = try? await fetchJSONObject(urlString: url, browserHeaders: true, timeout: 5.0) as? [String: Any] else {
            return ([:], [:], [])
        }

        var byHex: [String: FR24ZoneEntry] = [:]
        var byCallsign: [String: FR24ZoneEntry] = [:]
        var list: [FR24ZoneEntry] = []

        for (id, rawVal) in dict {
            guard let arr = rawVal as? [Any], arr.count >= 17 else { continue }
            guard let hexRaw = arr[0] as? String else { continue }
            let hex = hexRaw.trimmingCharacters(in: .whitespaces).lowercased()
            if hex.isEmpty { continue }

            let latV = Self.asDouble(arr[1]) ?? 0
            let lonV = Self.asDouble(arr[2]) ?? 0
            let trkV = Self.asDouble(arr[3]) ?? 0
            let altV = Self.asDouble(arr[4]) ?? 0
            let gsV = Self.asDouble(arr[5]) ?? 0
            let sqV = (arr[6] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let typeV = (arr[8] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let regV = (arr[9] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let orig = ((arr[11] as? String) ?? "").uppercased()
            let dest = ((arr[12] as? String) ?? "").uppercased()
            let iataFl = ((arr[13] as? String) ?? "").trimmingCharacters(in: .whitespaces).uppercased()
            let onGnd = (Self.asInt(arr[14]) ?? 0) == 1
            let vRate = Self.asDouble(arr[15]) ?? 0
            let cs = ((arr[16] as? String) ?? "").trimmingCharacters(in: .whitespaces).uppercased()
            let alIcao = arr.count > 18 ? (((arr[18] as? String) ?? "").uppercased()) : ""

            let entry = FR24ZoneEntry(
                fr24Id: id,
                hex: hex,
                lat: latV,
                lon: lonV,
                track: trkV,
                altBaro: altV,
                gs: gsV,
                squawk: sqV,
                type: typeV,
                reg: regV,
                originIata: orig,
                destIata: dest,
                iataFlight: iataFl,
                onGround: onGnd,
                baroRate: vRate,
                callsign: cs,
                airlineIcao: alIcao
            )
            byHex[hex] = entry
            if !cs.isEmpty { byCallsign[cs] = entry }
            if !iataFl.isEmpty { byCallsign[iataFl] = entry }
            list.append(entry)
        }

        let result = (byHex, byCallsign, list)
        setCached(key, value: result, ttl: 4.5)
        return result
    }

    func fetchRadarFlights(lat: Double, lon: Double, radiusNm: Double) async throws -> (provider: String, aircraft: [Aircraft]) {
        let clampedR = min(250, max(5, Int(radiusNm.rounded())))
        let cacheKey = String(format: "radar:%.2f:%.2f:%d", lat, lon, clampedR)
        if let cached: (String, [Aircraft]) = getCached(cacheKey) {
            return cached
        }

        async let fr24Task = fetchFR24Zone(lat: lat, lon: lon, radiusNm: Double(clampedR))

        let latStr = String(format: "%.4f", lat)
        let lonStr = String(format: "%.4f", lon)
        var primaryProvider: String? = nil
        var primaryAircraft: [Aircraft] = []

        // 1. Primary: adsb.fi v3 (full Mode-S EHS telemetry)
        let adsbFiUrl = "https://opendata.adsb.fi/api/v3/lat/\(latStr)/lon/\(lonStr)/dist/\(clampedR)"
        for attempt in 0..<2 {
            await paceAdsbFeed()
            do {
                let obj = try await fetchJSONObject(urlString: adsbFiUrl, timeout: 8.5)
                primaryAircraft = Self.parseReadsbAircraft(from: obj)
                primaryProvider = "adsb.fi"
                break
            } catch let err as NSError where err.code == 429 && attempt == 0 {
                try? await Task.sleep(nanoseconds: 1_100_000_000)
                continue
            } catch {
                break
            }
        }

        // 2. Fallback: adsb.lol v2
        if primaryProvider == nil {
            let adsbLolUrl = "https://api.adsb.lol/v2/point/\(latStr)/\(lonStr)/\(clampedR)"
            if let obj = try? await fetchJSONObject(urlString: adsbLolUrl, timeout: 4.5) {
                primaryAircraft = Self.parseReadsbAircraft(from: obj)
                primaryProvider = "adsb.lol"
            }
        }

        // 3. Fallback: airplanes.live v2
        if primaryProvider == nil {
            let aplUrl = "https://api.airplanes.live/v2/point/\(latStr)/\(lonStr)/\(clampedR)"
            if let obj = try? await fetchJSONObject(urlString: aplUrl, timeout: 4.5) {
                primaryAircraft = Self.parseReadsbAircraft(from: obj)
                primaryProvider = "airplanes.live"
            }
        }

        let fr24 = await fr24Task

        // 4. Fallback to FR24 live zone feed if all readsb endpoints failed
        if primaryProvider == nil {
            if !fr24.list.isEmpty {
                let mapped: [Aircraft] = fr24.list.map { f in
                    Aircraft(
                        hex: f.hex,
                        flight: f.callsign.isEmpty ? f.iataFlight : f.callsign,
                        registration: f.reg,
                        aircraftType: f.type,
                        desc: nil,
                        ownOp: nil,
                        year: nil,
                        lat: f.lat,
                        lon: f.lon,
                        altBaroFt: f.onGround ? 0 : f.altBaro,
                        isGroundFlag: f.onGround,
                        altGeomFt: nil,
                        gsKt: f.gs,
                        iasKt: nil,
                        tasKt: nil,
                        mach: nil,
                        windDir: nil,
                        windSpeedKt: nil,
                        oatC: nil,
                        tatC: nil,
                        track: f.track,
                        trueHeading: nil,
                        magHeading: nil,
                        baroRateFpm: f.baroRate,
                        geomRateFpm: nil,
                        squawk: f.squawk,
                        emergency: nil,
                        category: nil,
                        dbFlags: nil,
                        sourceType: "fr24",
                        rssi: nil,
                        fr24Origin: f.originIata.isEmpty ? nil : f.originIata,
                        fr24Dest: f.destIata.isEmpty ? nil : f.destIata,
                        fr24Iata: f.iataFlight.isEmpty ? nil : f.iataFlight,
                        fr24Id: f.fr24Id
                    )
                }
                let result = ("FR24 Feed", mapped)
                lastGoodRadar = ("FR24 Feed", mapped, lat, lon, Date())
                setCached(cacheKey, value: result, ttl: 3.5)
                return result
            }

            if let last = lastGoodRadar,
               Date().timeIntervalSince(last.savedAt) < 25,
               abs(last.lat - lat) < 2.0, abs(last.lon - lon) < 2.0 {
                return (last.provider, last.aircraft)
            }
            throw NSError(domain: "SkyRadarAPI", code: 503, userInfo: [NSLocalizedDescriptionKey: "暫時無法連線即時雷達訊號源"])
        }

        // Merge FR24 instant Origin/Dest IATA & IATA flight number onto rich ADS-B aircraft
        let merged: [Aircraft] = primaryAircraft.map { ac in
            guard let enrich = fr24.byHex[ac.hex.lowercased()] else { return ac }
            var copy = ac
            copy.fr24Origin = enrich.originIata.isEmpty ? nil : enrich.originIata
            copy.fr24Dest = enrich.destIata.isEmpty ? nil : enrich.destIata
            copy.fr24Iata = enrich.iataFlight.isEmpty ? nil : enrich.iataFlight
            copy.fr24Id = enrich.fr24Id
            if copy.registration == nil { copy.registration = enrich.reg }
            if copy.aircraftType == nil { copy.aircraftType = enrich.type }
            if copy.cleanCallsign.isEmpty {
                copy.flight = enrich.callsign.isEmpty ? enrich.iataFlight : enrich.callsign
            }
            return copy
        }

        let providerLabel = fr24.byHex.isEmpty ? (primaryProvider ?? "adsb.fi") : "\(primaryProvider ?? "adsb.fi") + FR24"
        let result = (providerLabel, merged)
        lastGoodRadar = (providerLabel, merged, lat, lon, Date())
        setCached(cacheKey, value: result, ttl: 3.5)
        return result
    }

    func fetchAircraftByHex(_ hex: String, forceFresh: Bool = false) async -> Aircraft? {
        let clean = hex.trimmingCharacters(in: .whitespaces).lowercased()
        guard !clean.isEmpty else { return nil }
        let key = "hex:\(clean)"
        if !forceFresh, let cached: Aircraft = getCached(key) { return cached }

        await paceAdsbFeed()
        let urls = [
            "https://opendata.adsb.fi/api/v3/icao/\(clean)",
            "https://api.adsb.lol/v2/hex/\(clean)",
            "https://api.airplanes.live/v2/hex/\(clean)"
        ]
        for url in urls {
            if let obj = try? await fetchJSONObject(urlString: url, timeout: 6.5),
               let first = Self.parseReadsbAircraft(from: obj).first {
                setCached(key, value: first, ttl: 2.5)
                return first
            }
        }
        return nil
    }

    func searchFlightsGlobal(_ query: String) async -> [Aircraft] {
        let raw = query.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard raw.count >= 2 else { return [] }
        let key = "search:\(raw)"
        if let cached: [Aircraft] = getCached(key) { return cached }

        var results: [Aircraft] = []

        func tryFetch(_ url: String) async -> [Aircraft] {
            await paceAdsbFeed()
            guard let obj = try? await fetchJSONObject(urlString: url, timeout: 5.5) else { return [] }
            return Self.parseReadsbAircraft(from: obj)
        }

        if let aliases = typeAliasMap[raw] {
            for code in aliases {
                let found = await tryFetch("https://api.adsb.lol/v2/type/\(code)")
                results.append(contentsOf: found)
                if results.count >= 25 { break }
            }
        } else if raw.contains("-") {
            results = await tryFetch("https://opendata.adsb.fi/api/v3/registration/\(raw)")
            if results.isEmpty {
                results = await tryFetch("https://api.adsb.lol/v2/reg/\(raw)")
            }
        } else {
            results = await tryFetch("https://opendata.adsb.fi/api/v3/callsign/\(raw)")
            if results.isEmpty {
                results = await tryFetch("https://opendata.adsb.fi/api/v3/registration/\(raw)")
            }
        }

        var seen = Set<String>()
        var unique: [Aircraft] = []
        for ac in results {
            if seen.insert(ac.hex).inserted {
                unique.append(ac)
            }
            if unique.count >= 25 { break }
        }
        setCached(key, value: unique, ttl: 15)
        return unique
    }

    // MARK: - 2. Unified Deep Flight Details

    func fetchFlightDetails(
        callsign: String,
        hex: String,
        registration: String?,
        fr24Origin: String? = nil,
        fr24Dest: String? = nil,
        lat: Double? = nil,
        lon: Double? = nil,
        altFt: Double = 0,
        needWeatherFallback: Bool = false,
        yearString: String? = nil
    ) async -> FlightDetails {
        let cleanCs = callsign.trimmingCharacters(in: .whitespaces).uppercased()
        var cleanHex = hex.trimmingCharacters(in: .whitespaces).uppercased()
        let cleanReg = (registration ?? "").trimmingCharacters(in: .whitespaces).uppercased()

        var fa = cleanCs.count >= 3 ? await fetchFlightAwareFlight(ident: cleanCs) : nil
        if fa == nil && cleanReg.count >= 3 {
            fa = await fetchFlightAwareFlight(ident: cleanReg)
        }

        if cleanHex.isEmpty, let faHex = fa?.hex, !faHex.isEmpty {
            cleanHex = faHex.uppercased()
        }
        let resolvedHex = cleanHex

        async let hexdbAcTask: HexdbAircraftData? = resolvedHex.isEmpty ? nil : fetchHexdbAircraft(hex: resolvedHex)
        async let photosTask: [AircraftPhoto] = resolvedHex.isEmpty ? [] : fetchMultiAircraftPhotos(hex: resolvedHex)
        async let weatherTask: UpperWeatherFallback? = (needWeatherFallback && lat != nil && lon != nil)
            ? fetchUpperAirWeather(lat: lat!, lon: lon!, altFt: altFt)
            : nil
        async let adsbdbMsnTask: AdsbdbAircraftData? = resolvedHex.isEmpty ? nil : fetchAdsbdbAircraftQuick(hex: resolvedHex)

        let hexdbAc = await hexdbAcTask
        let photos = await photosTask
        let weatherFallback = await weatherTask
        let adsbdbAc = await adsbdbMsnTask

        var origin = fa?.origin
        var destination = fa?.destination

        if origin == nil, let origCode = fr24Origin, !origCode.isEmpty {
            origin = await fetchHexdbAirport(code: origCode, byIata: true)
        }
        if destination == nil, let destCode = fr24Dest, !destCode.isEmpty {
            destination = await fetchHexdbAirport(code: destCode, byIata: true)
        }

        if (origin == nil || destination == nil), cleanCs.count >= 3 {
            if let routeParts = await fetchHexdbRoute(callsign: cleanCs), routeParts.count >= 2 {
                if origin == nil {
                    origin = await fetchHexdbAirport(code: routeParts[0], byIata: false)
                }
                if destination == nil {
                    destination = await fetchHexdbAirport(code: routeParts[routeParts.count - 1], byIata: false)
                }
            }
        }

        let effectiveReg = !cleanReg.isEmpty ? cleanReg : (fa?.registration ?? hexdbAc?.registration ?? adsbdbAc?.registration)
        let (country, flag) = GeoUtils.countryFromHex(cleanHex, registration: effectiveReg)
        let buildYear = Int(yearString ?? "") ?? adsbdbAc?.yearBuilt
        let currentYear = Calendar.current.component(.year, from: Date())
        let ageYears: Int? = (buildYear != nil && buildYear! >= 1950 && buildYear! <= currentYear)
            ? max(0, currentYear - buildYear!)
            : nil

        let fullModel: String? = {
            if let m = hexdbAc?.manufacturer, let t = hexdbAc?.type, !m.isEmpty, !t.isEmpty {
                return "\(m) \(t)"
            }
            return fa?.aircraftFriendlyType ?? adsbdbAc?.type
        }()

        let airlineName = fa?.airlineName ?? hexdbAc?.registeredOwners ?? adsbdbAc?.owner
        let iataCallsign = fa?.callsignIata ?? GeoUtils.callsignToIataFlight(cleanCs)

        // Incoming Plane (Previous Leg of This Airframe)
        var incomingFlight: IncomingFlightInfo? = nil
        let curOriginIata = (origin?.iata ?? fr24Origin ?? "").uppercased()
        let curDepRef = fa?.times?.depActual ?? fa?.times?.depEstimated ?? fa?.times?.depScheduled ?? Date()

        func findIncoming(in legs: [RecentFlightItem], reg: String?) -> IncomingFlightInfo? {
            guard !curOriginIata.isEmpty else { return nil }
            let curIdents = Set([cleanCs, iataCallsign ?? ""].filter { !$0.isEmpty })
            // Look for the most recent leg arriving into this flight's departure airport
            let match = legs.first { leg in
                let legDest = leg.destIata.uppercased()
                guard legDest == curOriginIata else { return false }
                if curIdents.contains(leg.ident.uppercased()) { return false }
                if let legArr = leg.arrActual ?? leg.arrScheduled {
                    // Must arrive before (or within 2h of) this flight's departure, and within 18h window
                    let diff = curDepRef.timeIntervalSince(legArr)
                    return diff >= -7200 && diff <= 18 * 3600
                }
                return true
            }
            guard let leg = match else { return nil }
            return IncomingFlightInfo(
                ident: leg.ident,
                originIata: leg.originIata,
                originCity: AirportLookup.cityName(for: leg.originIata, fallback: leg.originCity),
                destIata: leg.destIata,
                destCity: AirportLookup.cityName(for: leg.destIata, fallback: leg.destCity),
                status: leg.status,
                scheduledArrival: leg.arrScheduled,
                estimatedArrival: leg.arrActual,
                registration: reg
            )
        }

        incomingFlight = findIncoming(in: fa?.recentFlights ?? [], reg: effectiveReg)
        if incomingFlight == nil,
           let reg = effectiveReg?.trimmingCharacters(in: .whitespaces).uppercased(),
           reg.count >= 4,
           reg != cleanCs,
           !curOriginIata.isEmpty {
            if let tailFa = await fetchFlightAwareFlight(ident: reg) {
                if let tailDest = tailFa.destination?.iata.uppercased(),
                   tailDest == curOriginIata,
                   (tailFa.callsignIata ?? "").uppercased() != (iataCallsign ?? "").uppercased() {
                    let origIata = tailFa.origin?.iata.uppercased() ?? "---"
                    incomingFlight = IncomingFlightInfo(
                        ident: tailFa.callsignIata ?? reg,
                        originIata: origIata,
                        originCity: AirportLookup.cityName(for: origIata, fallback: tailFa.origin?.city),
                        destIata: tailDest,
                        destCity: AirportLookup.cityName(for: tailDest, fallback: tailFa.destination?.city),
                        status: tailFa.flightStatus ?? "En Route",
                        scheduledArrival: tailFa.times?.arrScheduled,
                        estimatedArrival: tailFa.times?.arrActual ?? tailFa.times?.arrEstimated,
                        registration: reg
                    )
                } else {
                    incomingFlight = findIncoming(in: tailFa.recentFlights, reg: reg)
                }
            }
        }

        let route: FlightRouteInfo? = (origin != nil || destination != nil)
            ? FlightRouteInfo(
                callsignIcao: cleanCs,
                callsignIata: iataCallsign,
                airlineName: airlineName,
                origin: origin,
                destination: destination
            )
            : nil

        return FlightDetails(
            callsign: cleanCs,
            callsignIata: iataCallsign,
            airlineName: airlineName,
            airlineIata: fa?.airlineIata ?? GeoUtils.callsignToAirlineIata(cleanCs),
            flightStatus: fa?.flightStatus,
            aircraftType: fa?.aircraftType ?? hexdbAc?.icaoTypeCode,
            depRunway: fa?.depRunway,
            arrRunway: fa?.arrRunway,
            route: route,
            times: fa?.times,
            track: fa?.track ?? [],
            recentFlights: fa?.recentFlights ?? [],
            incomingFlight: incomingFlight,
            photos: photos,
            airframe: AirframeProfile(
                hex: cleanHex,
                registration: effectiveReg,
                manufacturer: hexdbAc?.manufacturer ?? adsbdbAc?.manufacturer,
                fullModel: fullModel,
                operatorName: hexdbAc?.registeredOwners ?? airlineName,
                countryOfReg: adsbdbAc?.country ?? country,
                countryFlag: flag,
                msn: adsbdbAc?.msn,
                buildYear: buildYear,
                ageYears: ageYears
            ),
            weatherFallback: weatherFallback
        )
    }

    // MARK: - 3. Full 4-Tab Airport Board

    func fetchAirportBoard(airport: MajorAirportPin) async -> AirportBoardData {
        let icao = airport.icao.uppercased()
        let iata = airport.iata.uppercased()
        let key = "airport_board_v3:\(icao)"
        if let cached: AirportBoardData = getCached(key) {
            return cached
        }

        async let metarTask = fetchNoaaMetar(icao: icao)
        async let noaaApTask = fetchNoaaAirportInfo(icao: icao)
        async let omWeatherTask = fetchUpperAirWeather(lat: airport.lat, lon: airport.lon, altFt: 0)
        async let photosTask = fetchAirportWikimediaPhotos(icao: icao)
        async let faSchedTask = fetchFlightAwareAirportSchedules(icao: icao, timezoneId: airport.timezone)
        async let fr24ZoneTask = fetchFR24Zone(lat: airport.lat, lon: airport.lon, radiusNm: 220)
        async let adsbNearTask = fetchNearAirportAdsb(lat: airport.lat, lon: airport.lon)

        let noaaMetar = await metarTask
        let noaaAp = await noaaApTask
        let omWeather = await omWeatherTask
        let photos = await photosTask
        let faSched = await faSchedTask
        let fr24Zone = await fr24ZoneTask
        let adsbNear = await adsbNearTask

        let metar: AirportMetar? = noaaMetar ?? omWeather.map { w in
            AirportMetar(
                icao: icao,
                reportTime: nil,
                tempC: w.oatC,
                dewpointC: nil,
                windDir: w.windDir.map { Int($0.rounded()) },
                isVariableWind: false,
                windSpeedKt: w.windSpeedKt,
                windGustKt: nil,
                visibilitySm: nil,
                altimeterHpa: nil,
                wxString: nil,
                flightCategory: nil,
                rawMetar: nil,
                source: "Open-Meteo"
            )
        }

        var adsbByCs: [String: Aircraft] = [:]
        for ac in adsbNear {
            if !ac.cleanCallsign.isEmpty { adsbByCs[ac.cleanCallsign] = ac }
        }

        func enrichRow(_ row: ParsedAirportRow) -> AirportBoardFlight {
            let liveAdsb = adsbByCs[row.callsign]
            let liveFr24 = fr24Zone.byCallsign[row.callsign] ?? fr24Zone.byCallsign[row.iataFlight]

            let isAirborne = (liveAdsb != nil && !liveAdsb!.isOnGround && liveAdsb!.numericAltitudeFt > 100) ||
                (liveFr24 != nil && !liveFr24!.onGround && liveFr24!.altBaro > 100)

            let altFt: Double? = liveAdsb?.numericAltitudeFt ?? liveFr24.map { $0.onGround ? 0 : $0.altBaro }
            let gsKt: Double? = liveAdsb?.gsKt ?? liveFr24?.gs

            return AirportBoardFlight(
                hex: (liveAdsb?.hex ?? liveFr24?.hex ?? "").lowercased(),
                callsign: row.callsign,
                iataFlight: row.iataFlight,
                airlineName: row.airlineName,
                airlineIata: row.airlineIata,
                aircraftType: row.aircraftType,
                aircraftDesc: row.aircraftDesc,
                otherIata: row.otherIata,
                otherCity: row.otherCity,
                eventDate: row.eventDate,
                displayTime: row.displayTime,
                status: row.status,
                statusColor: row.statusColor,
                registration: liveAdsb?.registration ?? liveFr24?.reg,
                isLive: isAirborne,
                isScheduledOnly: !isAirborne && row.status == "Scheduled",
                altFt: altFt,
                gsKt: gsKt,
                lat: liveAdsb?.lat ?? liveFr24?.lat,
                lon: liveAdsb?.lon ?? liveFr24?.lon
            )
        }

        var seenDep = Set<String>()
        var departures: [AirportBoardFlight] = []
        for row in faSched?.departures ?? [] {
            if seenDep.insert(row.callsign).inserted {
                departures.append(enrichRow(row))
            }
        }

        var seenArr = Set<String>()
        var arrivals: [AirportBoardFlight] = []
        for row in faSched?.arrivals ?? [] {
            if seenArr.insert(row.callsign).inserted {
                arrivals.append(enrichRow(row))
            }
        }

        // Supplement with live FR24 airborne departures/arrivals
        let nowDate = Date()
        let localTimeFmt = DateFormatter()
        localTimeFmt.locale = Locale(identifier: "en_US_POSIX")
        localTimeFmt.dateFormat = "HH:mm"
        localTimeFmt.timeZone = TimeZone(identifier: airport.timezone) ?? .current
        let nowLocalStr = localTimeFmt.string(from: nowDate)

        for f in fr24Zone.list {
            let cs = f.callsign.isEmpty ? (f.iataFlight.isEmpty ? f.hex.uppercased() : f.iataFlight) : f.callsign
            if f.originIata == iata && seenDep.insert(cs).inserted {
                departures.append(AirportBoardFlight(
                    hex: f.hex,
                    callsign: cs,
                    iataFlight: f.iataFlight.isEmpty ? (GeoUtils.callsignToIataFlight(cs) ?? cs) : f.iataFlight,
                    airlineName: f.airlineIcao.isEmpty ? String(cs.prefix(3)) : f.airlineIcao,
                    airlineIata: GeoUtils.callsignToAirlineIata(cs),
                    aircraftType: f.type ?? "—",
                    aircraftDesc: "",
                    otherIata: f.destIata.isEmpty ? "---" : f.destIata,
                    otherCity: f.destIata.isEmpty ? "Destination" : f.destIata,
                    eventDate: nowDate,
                    displayTime: nowLocalStr,
                    status: f.onGround ? "Taxiing" : "Departed",
                    statusColor: "green",
                    registration: f.reg,
                    isLive: !f.onGround && f.altBaro > 100,
                    isScheduledOnly: false,
                    altFt: f.onGround ? 0 : f.altBaro,
                    gsKt: f.gs,
                    lat: f.lat,
                    lon: f.lon
                ))
            }
            if f.destIata == iata && seenArr.insert(cs).inserted {
                arrivals.append(AirportBoardFlight(
                    hex: f.hex,
                    callsign: cs,
                    iataFlight: f.iataFlight.isEmpty ? (GeoUtils.callsignToIataFlight(cs) ?? cs) : f.iataFlight,
                    airlineName: f.airlineIcao.isEmpty ? String(cs.prefix(3)) : f.airlineIcao,
                    airlineIata: GeoUtils.callsignToAirlineIata(cs),
                    aircraftType: f.type ?? "—",
                    aircraftDesc: "",
                    otherIata: f.originIata.isEmpty ? "---" : f.originIata,
                    otherCity: f.originIata.isEmpty ? "Origin" : f.originIata,
                    eventDate: nowDate,
                    displayTime: nowLocalStr,
                    status: f.onGround ? "Landed" : "Estimated",
                    statusColor: "green",
                    registration: f.reg,
                    isLive: !f.onGround && f.altBaro > 100,
                    isScheduledOnly: false,
                    altFt: f.onGround ? 0 : f.altBaro,
                    gsKt: f.gs,
                    lat: f.lat,
                    lon: f.lon
                ))
            }
        }

        // Sort strictly by real Date / Unix timestamp (never by formatted time string)
        departures.sort {
            ($0.eventDate ?? .distantFuture).timeIntervalSince1970 < ($1.eventDate ?? .distantFuture).timeIntervalSince1970
        }
        arrivals.sort {
            ($0.eventDate ?? .distantFuture).timeIntervalSince1970 < ($1.eventDate ?? .distantFuture).timeIntervalSince1970
        }

        // Real On-Ground ADS-B Aircraft within 4.5 nm of airport
        var groundMap: [String: AirportOnGroundAircraft] = [:]
        for a in adsbNear {
            let dist = GeoUtils.haversineNm(lat1: airport.lat, lon1: airport.lon, lat2: a.lat, lon2: a.lon)
            let isGnd = a.isGroundFlag || (a.numericAltitudeFt <= 250 && (a.gsKt ?? 0) < 45)
            if dist <= 4.5 && isGnd {
                let cs = a.displayCallsign
                groundMap[a.hex.lowercased()] = AirportOnGroundAircraft(
                    hex: a.hex.lowercased(),
                    callsign: cs,
                    iataFlight: GeoUtils.callsignToIataFlight(cs),
                    airlineName: a.ownOp ?? String(cs.prefix(3)),
                    airlineIata: GeoUtils.callsignToAirlineIata(cs),
                    registration: a.registration,
                    aircraftType: a.aircraftType ?? "—",
                    aircraftDesc: a.desc ?? "",
                    gsKt: a.gsKt ?? 0,
                    track: a.effectiveHeading,
                    lat: a.lat,
                    lon: a.lon,
                    status: (a.gsKt ?? 0) >= 3 ? "Taxiing" : "Parked / Gate"
                )
            }
        }
        for f in fr24Zone.list where f.onGround {
            let dist = GeoUtils.haversineNm(lat1: airport.lat, lon1: airport.lon, lat2: f.lat, lon2: f.lon)
            if dist <= 4.5 && groundMap[f.hex] == nil {
                let cs = !f.callsign.isEmpty ? f.callsign : (!f.iataFlight.isEmpty ? f.iataFlight : (f.reg ?? f.hex.uppercased()))
                groundMap[f.hex] = AirportOnGroundAircraft(
                    hex: f.hex,
                    callsign: cs,
                    iataFlight: f.iataFlight.isEmpty ? GeoUtils.callsignToIataFlight(cs) : f.iataFlight,
                    airlineName: f.airlineIcao.isEmpty ? String(cs.prefix(3)) : f.airlineIcao,
                    airlineIata: GeoUtils.callsignToAirlineIata(cs),
                    registration: f.reg,
                    aircraftType: f.type ?? "—",
                    aircraftDesc: "",
                    gsKt: f.gs,
                    track: f.track,
                    lat: f.lat,
                    lon: f.lon,
                    status: f.gs >= 3 ? "Taxiing" : "Parked / Gate"
                )
            }
        }
        let onGround = groundMap.values.sorted { $0.gsKt > $1.gsKt }

        // Disruptions, Stats & Latest Events derived directly from live observed data
        let allSched = departures + arrivals
        let delayedCount = allSched.filter { $0.status.lowercased().contains("delay") }.count
        let cancelledCount = allSched.filter { $0.status.lowercased().contains("cancel") }.count
        let totalObserved = allSched.count
        let onTimePct: Int? = totalObserved > 0
            ? Int((Double(totalObserved - delayedCount - cancelledCount) / Double(totalObserved) * 100.0).rounded())
            : nil

        let disruptionMessages = faSched?.disruptions ?? []
        var delayIndex: Double = 0.4
        if let firstMsg = disruptionMessages.first,
           let minMatch = Self.firstRegexGroup(in: firstMsg, pattern: "(\\d+)\\s*min"),
           let mins = Double(minMatch) {
            delayIndex = min(5.0, max(1.2, (mins / 12.0 * 10).rounded() / 10))
        } else if totalObserved > 0 {
            delayIndex = min(5.0, ((Double(delayedCount) / Double(totalObserved)) * 50.0).rounded() / 10.0)
        }

        let disruptionStatus: String = {
            if delayIndex >= 3.5 { return "Severe Delays" }
            if delayIndex >= 2.0 { return "Moderate Delays" }
            if delayIndex >= 1.0 { return "Minor Delays" }
            return "Normal Operations"
        }()

        var events: [AirportEventItem] = []
        if let m = metar, m.rawMetar != nil {
            let windPart = m.windSpeedKt != nil ? "\(m.windDir.map { "\($0)°" } ?? "VRB") \(Int(m.windSpeedKt!)) kt" : "—"
            events.append(AirportEventItem(
                type: (m.flightCategory != nil && m.flightCategory != "VFR") ? "weather-alert" : "weather",
                text: "METAR \(m.icao): \(m.flightCategory ?? "OBS")\(m.wxString.map { " (\($0))" } ?? "") · Wind \(windPart)"
            ))
        }
        for msg in disruptionMessages {
            events.append(AirportEventItem(type: "delay", text: "ATC Flow Notice: \(msg)"))
        }
        for d in departures.filter({ $0.isLive }).prefix(2) {
            events.append(AirportEventItem(type: "movement", text: "\(d.iataFlight) (\(d.aircraftType)) departed for \(d.otherCity) [\(d.otherIata)]"))
        }
        for a in arrivals.filter({ $0.status == "Landed" }).prefix(2) {
            events.append(AirportEventItem(type: "movement", text: "\(a.iataFlight) (\(a.aircraftType)) landed from \(a.otherCity) [\(a.otherIata)]"))
        }

        let board = AirportBoardData(
            icao: icao,
            iata: iata,
            timezone: airport.timezone,
            elevationM: noaaAp?.elevationM,
            freqs: noaaAp?.freqs,
            photos: photos,
            metar: metar,
            runways: noaaAp?.runways ?? [],
            disruptions: AirportDisruptions(delayIndex: delayIndex, status: disruptionStatus, messages: disruptionMessages),
            stats: AirportStats(
                totalObserved: totalObserved,
                delayedCount: delayedCount,
                cancelledCount: cancelledCount,
                onTimePct: onTimePct,
                liveAirborneCount: allSched.filter { $0.isLive }.count,
                onGroundCount: onGround.count
            ),
            latestEvents: events,
            departures: departures,
            arrivals: arrivals,
            onGround: Array(onGround.prefix(60)),
            updatedAt: Date()
        )
        setCached(key, value: board, ttl: 60)
        return board
    }

    // MARK: - 3b. Paginated Multi-Day Airport Schedule Fetcher (Load Earlier / Load Later / Date Switcher)

    /// Aligns any Date to the start of its 6-hour local block (00:00, 06:00, 12:00, 18:00) in the airport's IANA timezone.
    nonisolated static func alignToSixHourWindow(_ date: Date, timezoneId: String) -> Date {
        let tz = TimeZone(identifier: timezoneId) ?? .current
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        var comps = cal.dateComponents([.year, .month, .day, .hour], from: date)
        let h = comps.hour ?? 0
        comps.hour = (h / 6) * 6
        comps.minute = 0
        comps.second = 0
        comps.timeZone = tz
        return cal.date(from: comps) ?? date
    }

    /// Fetches a 6-hour paginated schedule window for ANY airport worldwide, supporting Load Earlier / Load Later & multi-day date switching.
    /// Priority:
    /// 1. Official Airport Open REST API (e.g., HKG up to ±14 days, zero key)
    /// 2. FlightStats global 6-hour paginated JSON (worldwide -2d to +2/+3d, zero key)
    /// 3. Optional AeroDataBox RapidAPI (worldwide up to +7d when user sets a free API key in Settings)
    /// Plus live ADS-B / FR24 radar cross-enrichment for flights overlapping current time.
    func fetchAirportScheduleWindow(
        airport: MajorAirportPin,
        mode: AirportScheduleMode,
        windowStart: Date
    ) async -> AirportScheduleWindowResult {
        let alignedStart = Self.alignToSixHourWindow(windowStart, timezoneId: airport.timezone)
        let windowEnd = alignedStart.addingTimeInterval(6 * 3600)
        let cacheKey = "airport_sched_win_v1:\(airport.iata):\(mode.rawValue):\(Int(alignedStart.timeIntervalSince1970))"

        let now = Date()
        let isNearNow = (alignedStart <= now.addingTimeInterval(4 * 3600)) && (windowEnd >= now.addingTimeInterval(-4 * 3600))

        if !isNearNow, let cached: AirportScheduleWindowResult = getCached(cacheKey) {
            return cached
        }

        var flights: [AirportBoardFlight] = []
        var sourceName = "FlightStats"
        var needsKeyHint = false

        // 1. Official HKG Open Airport REST API (supports past 14d & future 14d, zero key)
        if airport.iata.uppercased() == "HKG" {
            let hkg = await fetchHKGOfficialSchedule(
                mode: mode,
                windowStart: alignedStart,
                windowEnd: windowEnd,
                timezoneId: airport.timezone
            )
            if !hkg.isEmpty {
                flights = hkg
                sourceName = "HKG 官方班表"
            }
        }

        // 2. FlightStats Global Paginated 6-Hour JSON (worldwide -2d to +2/+3d, zero key)
        if flights.isEmpty {
            let fs = await fetchFlightStatsSchedule(
                iata: airport.iata,
                mode: mode,
                windowStart: alignedStart,
                timezoneId: airport.timezone
            )
            if !fs.isEmpty {
                flights = fs
                sourceName = "FlightStats 全球班表"
            }
        }

        // 3. Optional AeroDataBox RapidAPI (for +3d to +7d worldwide when user configured a free key)
        if flights.isEmpty {
            let adbKey = AppSettingsStore.readAeroDataBoxKeyFromDefaults()
            if !adbKey.isEmpty {
                let adb = await fetchAeroDataBoxSchedule(
                    iata: airport.iata,
                    mode: mode,
                    windowStart: alignedStart,
                    windowEnd: windowEnd,
                    timezoneId: airport.timezone,
                    apiKey: adbKey
                )
                if !adb.isEmpty {
                    flights = adb
                    sourceName = "AeroDataBox 未來班表"
                }
            } else if alignedStart > now.addingTimeInterval(36 * 3600) {
                needsKeyHint = true
            }
        }

        // Cross-enrich with live ADS-B & FR24 radar if this window overlaps current time
        if isNearNow && !flights.isEmpty {
            async let fr24Task = fetchFR24Zone(lat: airport.lat, lon: airport.lon, radiusNm: 240)
            async let adsbTask = fetchNearAirportAdsb(lat: airport.lat, lon: airport.lon)
            let fr24Zone = await fr24Task
            let adsbNear = await adsbTask

            var adsbByIataOrCs: [String: Aircraft] = [:]
            for ac in adsbNear {
                if !ac.cleanCallsign.isEmpty { adsbByIataOrCs[ac.cleanCallsign] = ac }
                if let iataF = GeoUtils.callsignToIataFlight(ac.cleanCallsign) {
                    adsbByIataOrCs[iataF] = ac
                }
            }

            flights = flights.map { row in
                let cleanIata = row.iataFlight.replacingOccurrences(of: " ", with: "").uppercased()
                let liveAdsb = adsbByIataOrCs[cleanIata] ?? adsbByIataOrCs[row.callsign]
                let liveFr24 = fr24Zone.byCallsign[cleanIata] ?? fr24Zone.byCallsign[row.callsign]

                let isAirborne = (liveAdsb != nil && !liveAdsb!.isOnGround && liveAdsb!.numericAltitudeFt > 100) ||
                    (liveFr24 != nil && !liveFr24!.onGround && liveFr24!.altBaro > 100)

                guard liveAdsb != nil || liveFr24 != nil else { return row }

                let altFt: Double? = liveAdsb?.numericAltitudeFt ?? liveFr24.map { $0.onGround ? 0 : $0.altBaro }
                let gsKt: Double? = liveAdsb?.gsKt ?? liveFr24?.gs
                let acType = liveAdsb?.aircraftType ?? liveFr24?.type ?? row.aircraftType
                let reg = liveAdsb?.registration ?? liveFr24?.reg ?? row.registration

                return AirportBoardFlight(
                    hex: (liveAdsb?.hex ?? liveFr24?.hex ?? row.hex).lowercased(),
                    callsign: liveAdsb?.cleanCallsign.isEmpty == false ? liveAdsb!.cleanCallsign : (liveFr24?.callsign.isEmpty == false ? liveFr24!.callsign : row.callsign),
                    iataFlight: row.iataFlight,
                    airlineName: row.airlineName,
                    airlineIata: row.airlineIata,
                    aircraftType: acType,
                    aircraftDesc: liveAdsb?.desc ?? row.aircraftDesc,
                    otherIata: row.otherIata,
                    otherCity: row.otherCity,
                    eventDate: row.eventDate,
                    displayTime: row.displayTime,
                    status: isAirborne ? (mode == .departures ? "Departed" : "En Route") : row.status,
                    statusColor: isAirborne ? "green" : row.statusColor,
                    registration: reg,
                    isLive: isAirborne,
                    isScheduledOnly: !isAirborne && row.isScheduledOnly,
                    altFt: altFt,
                    gsKt: gsKt,
                    lat: liveAdsb?.lat ?? liveFr24?.lat ?? row.lat,
                    lon: liveAdsb?.lon ?? liveFr24?.lon ?? row.lon
                )
            }
        }

        // Deduplicate & sort strictly by real UTC Date / Unix timestamp (never by formatted string)
        var seen = Set<String>()
        var deduped: [AirportBoardFlight] = []
        for f in flights {
            if seen.insert(f.dedupeKey).inserted {
                deduped.append(f)
            }
        }
        deduped.sort {
            ($0.eventDate ?? .distantFuture).timeIntervalSince1970 < ($1.eventDate ?? .distantFuture).timeIntervalSince1970
        }

        let result = AirportScheduleWindowResult(
            flights: deduped,
            windowStart: alignedStart,
            windowEnd: windowEnd,
            sourceName: sourceName,
            needsExtendedApiKeyHint: needsKeyHint
        )
        if !deduped.isEmpty {
            setCached(cacheKey, value: result, ttl: isNearNow ? 90 : 900)
        }
        return result
    }

    // MARK: - FlightStats Global Paginated 6-Hour JSON Parser

    private func fetchFlightStatsSchedule(
        iata: String,
        mode: AirportScheduleMode,
        windowStart: Date,
        timezoneId: String
    ) async -> [AirportBoardFlight] {
        let tz = TimeZone(identifier: timezoneId) ?? .current
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let comps = cal.dateComponents([.year, .month, .day, .hour], from: windowStart)
        guard let y = comps.year, let m = comps.month, let d = comps.day, let h = comps.hour else { return [] }

        let modeSeg = mode == .departures ? "departures" : "arrivals"
        let url = "https://www.flightstats.com/v2/flight-tracker/\(modeSeg)/\(iata.uppercased())/?year=\(y)&month=\(m)&date=\(d)&hour=\(h)"
        guard let (data, status) = try? await fetchData(urlString: url, browserHeaders: true, timeout: 10),
              status == 200,
              let html = String(data: data, encoding: .utf8) else {
            return []
        }

        guard let jsonStr = Self.firstRegexGroup(in: html, pattern: "id=\"__NEXT_DATA__\"[^>]*>([\\s\\S]*?)</script>")
            ?? Self.firstRegexGroup(in: html, pattern: "__NEXT_DATA__\\s*=\\s*(\\{[\\s\\S]*?\\})\\s*;?\\s*</script>"),
              let jsonData = jsonStr.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            return []
        }

        let props = root["props"] as? [String: Any]
        let initialState = props?["initialState"] as? [String: Any]
        let ft = initialState?["flightTracker"] as? [String: Any]
        let route = ft?["route"] as? [String: Any]
        guard let rawFlights = route?["flights"] as? [[String: Any]] else { return [] }

        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()
        isoPlain.formatOptions = [.withInternetDateTime]

        let localFmt = DateFormatter()
        localFmt.locale = Locale(identifier: "en_US_POSIX")
        localFmt.timeZone = tz
        localFmt.dateFormat = "HH:mm"

        let now = Date()
        var out: [AirportBoardFlight] = []
        out.reserveCapacity(rawFlights.count)

        for item in rawFlights {
            // Skip duplicate codeshare marketing entries; keep operating carrier flights
            if let isCs = item["isCodeshare"] as? Bool, isCs { continue }
            if let opBy = item["operatedBy"] as? String,
               !opBy.isEmpty,
               !opBy.lowercased().contains("on behalf of") {
                continue
            }

            let carrier = item["carrier"] as? [String: Any]
            let fsCode = (carrier?["fs"] as? String ?? "").trimmingCharacters(in: .whitespaces).uppercased()
            let flightNum = (carrier?["flightNumber"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let airlineName = (carrier?["name"] as? String ?? fsCode).trimmingCharacters(in: .whitespaces)
            guard !fsCode.isEmpty, !flightNum.isEmpty else { continue }

            let iataFlight = "\(fsCode)\(flightNum)"
            let otherAp = item["airport"] as? [String: Any]
            let otherIata = (otherAp?["fs"] as? String ?? "---").uppercased()
            let otherCityRaw = (otherAp?["city"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let otherCity = AirportLookup.cityName(for: otherIata, fallback: otherCityRaw.isEmpty ? nil : otherCityRaw)

            let sortTimeStr = item["sortTime"] as? String ?? ""
            let eventDate = isoFrac.date(from: sortTimeStr) ?? isoPlain.date(from: sortTimeStr)

            let timeObj = (mode == .departures ? item["departureTime"] : item["arrivalTime"]) as? [String: Any]
            let time24 = timeObj?["time24"] as? String
            let displayTime = eventDate.map { localFmt.string(from: $0) } ?? time24 ?? "—"

            let isFuture = (eventDate ?? now) > now.addingTimeInterval(60)
            let status: String
            let statusColor: String
            if isFuture {
                status = "Scheduled"
                statusColor = "amber"
            } else {
                status = (mode == .departures) ? "Departed" : "Landed"
                statusColor = "green"
            }

            out.append(AirportBoardFlight(
                hex: "",
                callsign: iataFlight,
                iataFlight: iataFlight,
                airlineName: airlineName,
                airlineIata: fsCode.count == 2 ? fsCode : nil,
                aircraftType: "—",
                aircraftDesc: "",
                otherIata: otherIata,
                otherCity: otherCity,
                eventDate: eventDate,
                displayTime: displayTime,
                status: status,
                statusColor: statusColor,
                registration: nil,
                isLive: false,
                isScheduledOnly: isFuture,
                altFt: nil,
                gsKt: nil,
                lat: nil,
                lon: nil
            ))
        }
        return out
    }

    // MARK: - HKG Official Open Airport REST API (Past 14d & Future 14d, Zero Key)

    private func fetchHKGOfficialSchedule(
        mode: AirportScheduleMode,
        windowStart: Date,
        windowEnd: Date,
        timezoneId: String
    ) async -> [AirportBoardFlight] {
        let tz = TimeZone(identifier: timezoneId) ?? TimeZone(identifier: "Asia/Hong_Kong")!
        let dayFmt = DateFormatter()
        dayFmt.locale = Locale(identifier: "en_US_POSIX")
        dayFmt.timeZone = tz
        dayFmt.dateFormat = "yyyy-MM-dd"
        let dateStr = dayFmt.string(from: windowStart)

        let arrFlag = mode == .arrivals ? "true" : "false"
        let url = "https://www.hongkongairport.com/flightinfo-rest/rest/flights/past?date=\(dateStr)&lang=en&cargo=false&arrival=\(arrFlag)"
        guard let json = try? await fetchJSONObject(urlString: url, browserHeaders: true, timeout: 9),
              let days = json as? [[String: Any]] else {
            return []
        }

        let dtFmt = DateFormatter()
        dtFmt.locale = Locale(identifier: "en_US_POSIX")
        dtFmt.timeZone = tz
        dtFmt.dateFormat = "yyyy-MM-dd HH:mm"

        let hhmmFmt = DateFormatter()
        hhmmFmt.locale = Locale(identifier: "en_US_POSIX")
        hhmmFmt.timeZone = tz
        hhmmFmt.dateFormat = "HH:mm"

        let now = Date()
        var out: [AirportBoardFlight] = []

        for dayObj in days {
            let dStr = (dayObj["date"] as? String) ?? dateStr
            guard let list = dayObj["list"] as? [[String: Any]] else { continue }
            for row in list {
                guard let timeStr = row["time"] as? String,
                      let eventDate = dtFmt.date(from: "\(dStr) \(timeStr)"),
                      eventDate >= windowStart && eventDate < windowEnd else { continue }

                guard let flightsArr = row["flight"] as? [[String: Any]],
                      let primary = flightsArr.first,
                      let rawNo = primary["no"] as? String else { continue }

                let iataFlight = rawNo.replacingOccurrences(of: " ", with: "").uppercased()
                let airlineIcao = (primary["airline"] as? String ?? "").uppercased()
                let airlineIata = GeoUtils.icaoToIataAirline[airlineIcao] ?? (iataFlight.count >= 2 ? String(iataFlight.prefix(2)) : nil)

                let apArr = (mode == .departures ? row["destination"] : row["origin"]) as? [String]
                let otherIata = (apArr?.first ?? "---").uppercased()
                let otherCity = AirportLookup.cityName(for: otherIata)

                let rawStatus = (row["status"] as? String ?? "").trimmingCharacters(in: .whitespaces)
                let isFuture = eventDate > now.addingTimeInterval(60)
                let status: String
                let statusColor: String
                if rawStatus.lowercased().contains("cancel") {
                    status = "Cancelled"
                    statusColor = "red"
                } else if rawStatus.lowercased().contains("delay") {
                    status = "Delayed"
                    statusColor = "red"
                } else if rawStatus.lowercased().contains("dep") {
                    status = "Departed"
                    statusColor = "green"
                } else if rawStatus.lowercased().contains("land") || rawStatus.lowercased().contains("gate") {
                    status = "Landed"
                    statusColor = "green"
                } else if !rawStatus.isEmpty {
                    status = rawStatus
                    statusColor = "green"
                } else {
                    status = isFuture ? "Scheduled" : (mode == .departures ? "Departed" : "Landed")
                    statusColor = isFuture ? "amber" : "green"
                }

                out.append(AirportBoardFlight(
                    hex: "",
                    callsign: iataFlight,
                    iataFlight: iataFlight,
                    airlineName: airlineIcao.isEmpty ? iataFlight : airlineIcao,
                    airlineIata: airlineIata,
                    aircraftType: "—",
                    aircraftDesc: "",
                    otherIata: otherIata,
                    otherCity: otherCity,
                    eventDate: eventDate,
                    displayTime: hhmmFmt.string(from: eventDate),
                    status: status,
                    statusColor: statusColor,
                    registration: nil,
                    isLive: false,
                    isScheduledOnly: isFuture && rawStatus.isEmpty,
                    altFt: nil,
                    gsKt: nil,
                    lat: nil,
                    lon: nil
                ))
            }
        }
        return out
    }

    // MARK: - Optional AeroDataBox RapidAPI (Up to 7 Days Future Worldwide)

    private func fetchAeroDataBoxSchedule(
        iata: String,
        mode: AirportScheduleMode,
        windowStart: Date,
        windowEnd: Date,
        timezoneId: String,
        apiKey: String
    ) async -> [AirportBoardFlight] {
        let tz = TimeZone(identifier: timezoneId) ?? .current
        let localIsoFmt = DateFormatter()
        localIsoFmt.locale = Locale(identifier: "en_US_POSIX")
        localIsoFmt.timeZone = tz
        localIsoFmt.dateFormat = "yyyy-MM-dd'T'HH:mm"

        let fromStr = localIsoFmt.string(from: windowStart)
        let toStr = localIsoFmt.string(from: windowEnd)
        let dir = mode == .departures ? "Departure" : "Arrival"
        let urlStr = "https://aerodatabox.p.rapidapi.com/flights/airports/iata/\(iata.uppercased())/\(fromStr)/\(toStr)?direction=\(dir)&withCancelled=true&withCodeshared=false&withCargo=false"

        guard let url = URL(string: urlStr) else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue(apiKey, forHTTPHeaderField: "X-RapidAPI-Key")
        req.setValue("aerodatabox.p.rapidapi.com", forHTTPHeaderField: "X-RapidAPI-Host")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        guard let (data, response) = try? await URLSession.shared.data(for: req),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }

        let listKey = mode == .departures ? "departures" : "arrivals"
        guard let list = root[listKey] as? [[String: Any]] else { return [] }

        let utcFmt = DateFormatter()
        utcFmt.locale = Locale(identifier: "en_US_POSIX")
        utcFmt.timeZone = TimeZone(secondsFromGMT: 0)
        utcFmt.dateFormat = "yyyy-MM-dd HH:mm'Z'"

        let hhmmFmt = DateFormatter()
        hhmmFmt.locale = Locale(identifier: "en_US_POSIX")
        hhmmFmt.timeZone = tz
        hhmmFmt.dateFormat = "HH:mm"

        let now = Date()
        var out: [AirportBoardFlight] = []

        for item in list {
            let num = (item["number"] as? String ?? "").replacingOccurrences(of: " ", with: "").uppercased()
            guard !num.isEmpty else { continue }
            let airline = item["airline"] as? [String: Any]
            let airlineName = (airline?["name"] as? String) ?? num
            let airlineIata = (airline?["iata"] as? String)?.uppercased()
            let aircraft = item["aircraft"] as? [String: Any]
            let acModel = (aircraft?["model"] as? String) ?? "—"
            let reg = aircraft?["reg"] as? String

            let ownMov = (mode == .departures ? item["departure"] : item["arrival"]) as? [String: Any]
            let otherMov = (mode == .departures ? item["arrival"] : item["departure"]) as? [String: Any]
            let otherAp = otherMov?["airport"] as? [String: Any]
            let otherIata = (otherAp?["iata"] as? String ?? "---").uppercased()
            let otherCity = AirportLookup.cityName(for: otherIata, fallback: otherAp?["name"] as? String)

            let schedTime = ownMov?["scheduledTime"] as? [String: Any]
            let revTime = (ownMov?["revisedTime"] as? [String: Any]) ?? (ownMov?["runwayTime"] as? [String: Any])
            let schedUtcStr = schedTime?["utc"] as? String ?? ""
            let revUtcStr = revTime?["utc"] as? String ?? ""
            let schedDate = utcFmt.date(from: schedUtcStr)
            let estDate = utcFmt.date(from: revUtcStr)
            let eventDate = estDate ?? schedDate
            let displayTime = eventDate.map { hhmmFmt.string(from: $0) } ?? "—"

            let rawStatus = (item["status"] as? String ?? "Scheduled")
            let isFuture = (eventDate ?? now) > now.addingTimeInterval(60)
            let statusColor = rawStatus.lowercased().contains("delay") || rawStatus.lowercased().contains("cancel")
                ? "red"
                : (isFuture ? "amber" : "green")

            out.append(AirportBoardFlight(
                hex: "",
                callsign: num,
                iataFlight: num,
                airlineName: airlineName,
                airlineIata: airlineIata,
                aircraftType: acModel,
                aircraftDesc: acModel,
                otherIata: otherIata,
                otherCity: otherCity,
                eventDate: eventDate,
                scheduledDate: schedDate,
                estimatedOrActualDate: estDate,
                displayTime: displayTime,
                status: rawStatus,
                statusColor: statusColor,
                registration: reg,
                isLive: false,
                isScheduledOnly: isFuture,
                altFt: nil,
                gsKt: nil,
                lat: nil,
                lon: nil
            ))
        }
        return out
    }

    // MARK: - Sub-Fetchers (FlightAware, HexDB, NOAA, Open-Meteo, Planespotters, Wikimedia)

    private struct ParsedFAFlight {
        let hex: String?
        let registration: String?
        let callsignIata: String?
        let airlineName: String?
        let airlineIata: String?
        let flightStatus: String?
        let aircraftType: String?
        let aircraftFriendlyType: String?
        let depRunway: String?
        let arrRunway: String?
        let origin: AirportEndpoint?
        let destination: AirportEndpoint?
        let times: FlightTimes?
        let track: [HistoricalTrackPoint]
        let recentFlights: [RecentFlightItem]
    }

    private func fetchFlightAwareFlight(ident: String) async -> ParsedFAFlight? {
        let clean = ident.filter { $0.isLetter || $0.isNumber }.uppercased()
        guard clean.count >= 3 else { return nil }
        let key = "fa_fl:\(clean)"
        if let cached: ParsedFAFlight = getCached(key) { return cached }

        let url = "https://www.flightaware.com/live/flight/\(clean)"
        guard let (data, status) = try? await fetchData(urlString: url, browserHeaders: true, timeout: 8.5),
              status == 200,
              let html = String(data: data, encoding: .utf8) else {
            return nil
        }

        guard let jsonStr = Self.firstRegexGroup(in: html, pattern: "var trackpollBootstrap = (\\{[\\s\\S]*?\\});\\s*</script>"),
              let jsonData = jsonStr.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              let flights = root["flights"] as? [String: Any],
              let firstKey = flights.keys.first,
              let f = flights[firstKey] as? [String: Any],
              (f["resultUnknown"] as? Bool) != true else {
            return nil
        }

        func mapAp(_ dict: [String: Any]?) -> AirportEndpoint? {
            guard let dict else { return nil }
            let iata = ((dict["iata"] as? String) ?? (dict["altIdent"] as? String) ?? (dict["icao"] as? String) ?? "").uppercased()
            let icao = ((dict["icao"] as? String) ?? "").uppercased()
            guard !iata.isEmpty || !icao.isEmpty else { return nil }
            let coord = dict["coord"] as? [Any]
            let lon = coord.flatMap { $0.count > 0 ? Self.asDouble($0[0]) : nil }
            let lat = coord.flatMap { $0.count > 1 ? Self.asDouble($0[1]) : nil }
            let tzRaw = dict["TZ"] as? String
            let tz = tzRaw?.hasPrefix(":") == true ? String(tzRaw!.dropFirst()) : tzRaw
            return AirportEndpoint(
                name: (dict["friendlyName"] as? String) ?? iata,
                city: (dict["friendlyLocation"] as? String) ?? (dict["friendlyName"] as? String) ?? "",
                iata: iata.isEmpty ? icao : iata,
                icao: icao,
                latitude: lat,
                longitude: lon,
                timezone: tz,
                terminal: (dict["terminal"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                gate: (dict["gate"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                baggage: ((dict["baggageClaim"] as? String) ?? (dict["baggage"] as? String)).flatMap { $0.isEmpty ? nil : $0 }
            )
        }

        func epochDate(_ dict: [String: Any]?, _ k: String) -> Date? {
            guard let sec = Self.asDouble(dict?[k]), sec > 1_000_000 else { return nil }
            return Date(timeIntervalSince1970: sec)
        }

        let gateDep = f["gateDepartureTimes"] as? [String: Any]
        let takeoff = f["takeoffTimes"] as? [String: Any]
        let gateArr = f["gateArrivalTimes"] as? [String: Any]
        let landing = f["landingTimes"] as? [String: Any]

        let times = FlightTimes(
            depScheduled: epochDate(gateDep, "scheduled") ?? epochDate(takeoff, "scheduled"),
            depEstimated: epochDate(gateDep, "estimated") ?? epochDate(takeoff, "estimated"),
            depActual: epochDate(gateDep, "actual") ?? epochDate(takeoff, "actual"),
            arrScheduled: epochDate(gateArr, "scheduled") ?? epochDate(landing, "scheduled"),
            arrEstimated: epochDate(gateArr, "estimated") ?? epochDate(landing, "estimated"),
            arrActual: epochDate(gateArr, "actual") ?? epochDate(landing, "actual")
        )

        var track: [HistoricalTrackPoint] = []
        if let rawTrack = f["track"] as? [[String: Any]] {
            for pt in rawTrack {
                guard let ts = Self.asDouble(pt["timestamp"]),
                      let coord = pt["coord"] as? [Any], coord.count >= 2,
                      let lon = Self.asDouble(coord[0]),
                      let lat = Self.asDouble(coord[1]) else { continue }
                let altFt = (Self.asDouble(pt["alt"]) ?? 0) * 100.0
                let gsKt = Self.asDouble(pt["gs"]) ?? 0
                track.append(HistoricalTrackPoint(
                    timestamp: Date(timeIntervalSince1970: ts),
                    lat: lat,
                    lon: lon,
                    altFt: altFt,
                    gsKt: gsKt
                ))
            }
        }

        var recentFlights: [RecentFlightItem] = []
        let nowSec = Date().timeIntervalSince1970
        if let actLog = f["activityLog"] as? [String: Any],
           let rawActs = actLog["flights"] as? [[String: Any]] {
            let sorted = rawActs.sorted { a, b in
                let aDep = (a["gateDepartureTimes"] as? [String: Any]) ?? (a["takeoffTimes"] as? [String: Any])
                let bDep = (b["gateDepartureTimes"] as? [String: Any]) ?? (b["takeoffTimes"] as? [String: Any])
                let ta = Self.asDouble(aDep?["actual"]) ?? Self.asDouble(aDep?["scheduled"]) ?? 0
                let tb = Self.asDouble(bDep?["actual"]) ?? Self.asDouble(bDep?["scheduled"]) ?? 0
                return ta > tb
            }
            for act in sorted.prefix(10) {
                guard let o = act["origin"] as? [String: Any],
                      let d = act["destination"] as? [String: Any] else { continue }
                let gd = act["gateDepartureTimes"] as? [String: Any]
                let to = act["takeoffTimes"] as? [String: Any]
                let ga = act["gateArrivalTimes"] as? [String: Any]
                let la = act["landingTimes"] as? [String: Any]
                let depS = epochDate(gd, "scheduled") ?? epochDate(to, "scheduled")
                let depA = epochDate(gd, "actual") ?? epochDate(to, "actual")
                let arrS = epochDate(ga, "scheduled") ?? epochDate(la, "scheduled")
                let arrA = epochDate(ga, "actual") ?? epochDate(la, "actual")

                let isPast = arrA != nil || (arrS != nil && arrS!.timeIntervalSince1970 < nowSec - 1800)
                let isUpcoming = depA == nil && depS != nil && depS!.timeIntervalSince1970 > nowSec + 300
                let status: String = {
                    if (act["cancelled"] as? Bool) == true { return "Cancelled" }
                    if (act["diverted"] as? Bool) == true { return "Diverted" }
                    if isPast { return "Landed" }
                    if isUpcoming { return "Scheduled" }
                    return (act["flightStatus"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Active"
                }()

                recentFlights.append(RecentFlightItem(
                    ident: (act["displayIdent"] as? String) ?? clean,
                    originIata: ((o["iata"] as? String) ?? (o["icao"] as? String) ?? "---").uppercased(),
                    originCity: (o["friendlyLocation"] as? String) ?? (o["friendlyName"] as? String) ?? "",
                    destIata: ((d["iata"] as? String) ?? (d["icao"] as? String) ?? "---").uppercased(),
                    destCity: (d["friendlyLocation"] as? String) ?? (d["friendlyName"] as? String) ?? "",
                    aircraftType: (act["aircraftType"] as? String) ?? "",
                    depScheduled: depS,
                    depActual: depA,
                    arrScheduled: arrS,
                    arrActual: arrA,
                    status: status
                ))
            }
        }

        let airline = f["airline"] as? [String: Any]
        let acObj = f["aircraft"] as? [String: Any]
        let rwObj = f["runways"] as? [String: Any]

        let parsed = ParsedFAFlight(
            hex: f["hexid"] as? String,
            registration: acObj?["tail"] as? String,
            callsignIata: (f["iataIdent"] as? String) ?? (f["friendlyIdent"] as? String),
            airlineName: (airline?["fullName"] as? String) ?? (airline?["shortName"] as? String),
            airlineIata: airline?["iata"] as? String,
            flightStatus: f["flightStatus"] as? String,
            aircraftType: acObj?["type"] as? String,
            aircraftFriendlyType: acObj?["friendlyType"] as? String,
            depRunway: rwObj?["departure"] as? String,
            arrRunway: rwObj?["arrival"] as? String,
            origin: mapAp(f["origin"] as? [String: Any]),
            destination: mapAp(f["destination"] as? [String: Any]),
            times: times,
            track: track,
            recentFlights: recentFlights
        )
        setCached(key, value: parsed, ttl: 180)
        return parsed
    }

    private struct HexdbAircraftData {
        let registration: String?
        let manufacturer: String?
        let icaoTypeCode: String?
        let type: String?
        let registeredOwners: String?
    }

    private func fetchHexdbAircraft(hex: String) async -> HexdbAircraftData? {
        let key = "hexdb_ac:\(hex)"
        if let cached: HexdbAircraftData = getCached(key) { return cached }
        guard let dict = try? await fetchJSONObject(urlString: "https://hexdb.io/api/v1/aircraft/\(hex)", timeout: 5.5) as? [String: Any] else {
            return nil
        }
        let item = HexdbAircraftData(
            registration: dict["Registration"] as? String,
            manufacturer: dict["Manufacturer"] as? String,
            icaoTypeCode: dict["ICAOTypeCode"] as? String,
            type: dict["Type"] as? String,
            registeredOwners: dict["RegisteredOwners"] as? String
        )
        setCached(key, value: item, ttl: 86400)
        return item
    }

    private struct AdsbdbAircraftData {
        let registration: String?
        let manufacturer: String?
        let type: String?
        let owner: String?
        let country: String?
        let msn: String?
        let yearBuilt: Int?
    }

    private func fetchAdsbdbAircraftQuick(hex: String) async -> AdsbdbAircraftData? {
        guard let root = try? await fetchJSONObject(urlString: "https://api.adsbdb.com/v0/aircraft/\(hex)", timeout: 2.0) as? [String: Any],
              let resp = root["response"] as? [String: Any],
              let ac = resp["aircraft"] as? [String: Any] else {
            return nil
        }
        return AdsbdbAircraftData(
            registration: ac["registration"] as? String,
            manufacturer: ac["manufacturer"] as? String,
            type: ac["type"] as? String,
            owner: ac["registered_owner"] as? String,
            country: ac["registered_owner_country_name"] as? String,
            msn: (ac["serial_number"] as? String) ?? (ac["msn"] as? String),
            yearBuilt: Self.asInt(ac["year_built"])
        )
    }

    private func fetchHexdbRoute(callsign: String) async -> [String]? {
        guard let dict = try? await fetchJSONObject(urlString: "https://hexdb.io/api/v1/route/icao/\(callsign)", timeout: 4.5) as? [String: Any],
              let routeStr = dict["route"] as? String else {
            return nil
        }
        let parts = routeStr.split(separator: "-").map { $0.trimmingCharacters(in: .whitespaces).uppercased() }.filter { !$0.isEmpty }
        return parts.count >= 2 ? parts : nil
    }

    private func fetchHexdbAirport(code: String, byIata: Bool) async -> AirportEndpoint? {
        let clean = code.uppercased()
        let key = "hexdb_ap:\(byIata ? "iata" : "icao"):\(clean)"
        if let cached: AirportEndpoint = getCached(key) { return cached }
        let path = byIata ? "iata" : "icao"
        guard let dict = try? await fetchJSONObject(urlString: "https://hexdb.io/api/v1/airport/\(path)/\(clean)", timeout: 5.5) as? [String: Any] else {
            return nil
        }
        let iata = ((dict["iata"] as? String) ?? clean).uppercased()
        let icao = ((dict["icao"] as? String) ?? clean).uppercased()
        let ep = AirportEndpoint(
            name: (dict["airport"] as? String) ?? clean,
            city: (dict["region_name"] as? String) ?? (dict["airport"] as? String) ?? "",
            iata: iata,
            icao: icao,
            latitude: Self.asDouble(dict["latitude"]),
            longitude: Self.asDouble(dict["longitude"]),
            timezone: nil,
            terminal: nil,
            gate: nil,
            baggage: nil
        )
        setCached(key, value: ep, ttl: 86400)
        return ep
    }

    private func fetchMultiAircraftPhotos(hex: String) async -> [AircraftPhoto] {
        let key = "photos:\(hex)"
        if let cached: [AircraftPhoto] = getCached(key) { return cached }

        async let psObj: Any? = try? fetchJSONObject(urlString: "https://api.planespotters.net/pub/photos/hex/\(hex)", timeout: 6.5)
        async let adObj: Any? = try? fetchJSONObject(urlString: "https://airport-data.com/api/ac_thumb.json?m=\(hex)&n=6", timeout: 6.5)

        var photos: [AircraftPhoto] = []
        var seen = Set<String>()

        if let dict = (await psObj) as? [String: Any], let arr = dict["photos"] as? [[String: Any]] {
            for p in arr {
                let thumbSrc = (p["thumbnail"] as? [String: Any])?["src"] as? String
                let largeSrc = ((p["thumbnail_large"] as? [String: Any])?["src"] as? String) ?? thumbSrc
                if let urlStr = largeSrc, seen.insert(urlStr).inserted {
                    photos.append(AircraftPhoto(
                        id: "ps-\(p["id"] ?? UUID().uuidString)",
                        thumbnailURL: thumbSrc.flatMap { URL(string: $0) },
                        largeURL: URL(string: urlStr),
                        photographer: (p["photographer"] as? String) ?? "Planespotters",
                        linkURL: (p["link"] as? String).flatMap { URL(string: $0) },
                        source: "Planespotters.net"
                    ))
                }
            }
        }

        if let dict = (await adObj) as? [String: Any], let arr = dict["data"] as? [[String: Any]] {
            for (idx, p) in arr.enumerated() {
                if let urlStr = p["image"] as? String, seen.insert(urlStr).inserted {
                    photos.append(AircraftPhoto(
                        id: "ad-\(idx)-\(hex)",
                        thumbnailURL: URL(string: urlStr),
                        largeURL: URL(string: urlStr),
                        photographer: (p["photographer"] as? String) ?? "Airport-Data",
                        linkURL: (p["link"] as? String).flatMap { URL(string: $0) },
                        source: "Airport-Data.com"
                    ))
                }
            }
        }

        setCached(key, value: photos, ttl: 1800)
        return photos
    }

    private func fetchUpperAirWeather(lat: Double, lon: Double, altFt: Double) async -> UpperWeatherFallback? {
        let level: String
        let label: String
        if altFt >= 37000 { level = "200hPa"; label = "200 hPa" }
        else if altFt >= 31000 { level = "250hPa"; label = "250 hPa" }
        else if altFt >= 24000 { level = "300hPa"; label = "300 hPa" }
        else if altFt >= 14000 { level = "500hPa"; label = "500 hPa" }
        else if altFt >= 7500 { level = "700hPa"; label = "700 hPa" }
        else if altFt >= 2500 { level = "850hPa"; label = "850 hPa" }
        else { level = "surface"; label = "Surface" }

        let key = String(format: "om:%.1f:%.1f:%@", lat, lon, level)
        if let cached: UpperWeatherFallback = getCached(key) { return cached }

        let hourly = level == "surface" ? "" : "&hourly=temperature_\(level),wind_speed_\(level),wind_direction_\(level)"
        let url = String(
            format: "https://api.open-meteo.com/v1/forecast?latitude=%.3f&longitude=%.3f&current=temperature_2m,wind_speed_10m,wind_direction_10m%@&wind_speed_unit=kn&forecast_days=1",
            lat, lon, hourly
        )
        guard let dict = try? await fetchJSONObject(urlString: url, timeout: 5.5) as? [String: Any] else { return nil }

        var oat: Double? = nil
        var ws: Double? = nil
        var wd: Double? = nil

        if level == "surface", let cur = dict["current"] as? [String: Any] {
            oat = Self.asDouble(cur["temperature_2m"])
            ws = Self.asDouble(cur["wind_speed_10m"])
            wd = Self.asDouble(cur["wind_direction_10m"])
        } else if let h = dict["hourly"] as? [String: Any], let times = h["time"] as? [Any], !times.isEmpty {
            let utcHour = Calendar(identifier: .gregorian).component(.hour, from: Date())
            let idx = min(utcHour, times.count - 1)
            if let arr = h["temperature_\(level)"] as? [Any], idx < arr.count { oat = Self.asDouble(arr[idx]) }
            if let arr = h["wind_speed_\(level)"] as? [Any], idx < arr.count { ws = Self.asDouble(arr[idx]) }
            if let arr = h["wind_direction_\(level)"] as? [Any], idx < arr.count { wd = Self.asDouble(arr[idx]) }
        }

        let wx = UpperWeatherFallback(oatC: oat, windSpeedKt: ws, windDir: wd, levelLabel: label, source: "Open-Meteo")
        setCached(key, value: wx, ttl: 900)
        return wx
    }

    private func fetchNoaaMetar(icao: String) async -> AirportMetar? {
        guard let arr = try? await fetchJSONObject(urlString: "https://aviationweather.gov/api/data/metar?ids=\(icao)&format=json", timeout: 6.5) as? [[String: Any]],
              let m = arr.first else {
            return nil
        }
        let wdirInt = Self.asInt(m["wdir"])
        let isVrb = (m["wdir"] as? String)?.uppercased() == "VRB"
        let visibStr: String? = {
            if let s = m["visib"] as? String { return s }
            if let d = Self.asDouble(m["visib"]) { return String(format: "%.2f", d) }
            return nil
        }()
        return AirportMetar(
            icao: (m["icaoId"] as? String) ?? icao,
            reportTime: m["reportTime"] as? String,
            tempC: Self.asDouble(m["temp"]),
            dewpointC: Self.asDouble(m["dewp"]),
            windDir: wdirInt,
            isVariableWind: isVrb,
            windSpeedKt: Self.asDouble(m["wspd"]),
            windGustKt: Self.asDouble(m["wgst"]),
            visibilitySm: visibStr,
            altimeterHpa: Self.asDouble(m["altim"]).map { Int($0.rounded()) },
            wxString: m["wxString"] as? String,
            flightCategory: m["fltCat"] as? String,
            rawMetar: m["rawOb"] as? String,
            source: "NOAA METAR"
        )
    }

    private struct NoaaAirportMeta {
        let elevationM: Int?
        let freqs: String?
        let runways: [AirportRunway]
    }

    private func fetchNoaaAirportInfo(icao: String) async -> NoaaAirportMeta? {
        let key = "noaa_ap:\(icao)"
        if let cached: NoaaAirportMeta = getCached(key) { return cached }
        guard let arr = try? await fetchJSONObject(urlString: "https://aviationweather.gov/api/data/airport?ids=\(icao)&format=json", timeout: 6.5) as? [[String: Any]],
              let ap = arr.first else {
            return nil
        }

        let elevM = Self.asDouble(ap["elev"]).map { Int($0.rounded()) }
        let freqs = ap["freqs"] as? String
        var runways: [AirportRunway] = []
        let surfMap = ["H": "Asphalt / Concrete (Hard)", "A": "Asphalt", "C": "Concrete", "G": "Grass"]
        if let rws = ap["runways"] as? [[String: Any]] {
            for rw in rws {
                guard let id = rw["id"] as? String else { continue }
                let dim = (rw["dimension"] as? String) ?? ""
                let parts = dim.split(separator: "x")
                let lenFt = parts.count > 0 ? (Int(parts[0]) ?? 0) : 0
                let widFt = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
                let surfCode = (rw["surface"] as? String) ?? "H"
                runways.append(AirportRunway(
                    designation: id,
                    lengthFt: lenFt,
                    lengthM: Int((Double(lenFt) * 0.3048).rounded()),
                    widthFt: widFt,
                    widthM: Int((Double(widFt) * 0.3048).rounded()),
                    surface: surfMap[surfCode] ?? surfCode
                ))
            }
        }
        let meta = NoaaAirportMeta(elevationM: elevM, freqs: freqs, runways: runways)
        setCached(key, value: meta, ttl: 86400)
        return meta
    }

    private func fetchAirportWikimediaPhotos(icao: String) async -> [AirportPhoto] {
        guard let title = wikiAirportMap[icao] else { return [] }
        let key = "wiki_ap:\(icao)"
        if let cached: [AirportPhoto] = getCached(key) { return cached }

        guard let dict = try? await fetchJSONObject(urlString: "https://en.wikipedia.org/api/rest_v1/page/media-list/\(title)", timeout: 6.5) as? [String: Any],
              let items = dict["items"] as? [[String: Any]] else {
            return []
        }

        var photos: [AirportPhoto] = []
        for item in items {
            guard (item["type"] as? String) == "image",
                  let t = item["title"] as? String else { continue }
            let lower = t.lowercased()
            guard lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") else { continue }
            if lower.contains("map") || lower.contains("diagram") || lower.contains("logo") || lower.contains("plan") { continue }
            guard let srcset = item["srcset"] as? [[String: Any]],
                  let rawSrc = (srcset.last?["src"] as? String) ?? (srcset.first?["src"] as? String) else { continue }
            let full = rawSrc.hasPrefix("//") ? "https:\(rawSrc)" : rawSrc
            guard let url = URL(string: full) else { continue }
            let capObj = item["caption"] as? [String: Any]
            let caption = (capObj?["text"] as? String) ?? t.replacingOccurrences(of: "File:", with: "").replacingOccurrences(of: "_", with: " ")
            photos.append(AirportPhoto(url: url, caption: String(caption.prefix(100)), credit: "Wikimedia Commons"))
            if photos.count >= 5 { break }
        }
        setCached(key, value: photos, ttl: 21600)
        return photos
    }

    private func fetchNearAirportAdsb(lat: Double, lon: Double) async -> [Aircraft] {
        await paceAdsbFeed()
        let url = String(format: "https://opendata.adsb.fi/api/v3/lat/%.4f/lon/%.4f/dist/15", lat, lon)
        guard let obj = try? await fetchJSONObject(urlString: url, timeout: 6.5) else { return [] }
        return Self.parseReadsbAircraft(from: obj)
    }

    private struct ParsedAirportRow {
        let callsign: String
        let iataFlight: String
        let airlineName: String
        let airlineIata: String?
        let aircraftType: String
        let aircraftDesc: String
        let otherIata: String
        let otherCity: String
        let eventDate: Date?
        let displayTime: String
        let status: String
        let statusColor: String
    }

    private struct ParsedFASchedules {
        let disruptions: [String]
        let departures: [ParsedAirportRow]
        let arrivals: [ParsedAirportRow]
    }

    private func fetchFlightAwareAirportSchedules(icao: String, timezoneId: String) async -> ParsedFASchedules? {
        let url = "https://www.flightaware.com/live/airport/\(icao)"
        guard let (data, status) = try? await fetchData(urlString: url, browserHeaders: true, timeout: 8.5),
              status == 200,
              let html = String(data: data, encoding: .utf8) else {
            return nil
        }

        // Disruptions
        var disruptions: [String] = []
        for match in Self.allRegexGroups(in: html, pattern: "((?:departure|arrival)\\s+delays[^<]{5,180})", caseInsensitive: true) {
            let cleaned = Self.stripHTML(match).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
            if !cleaned.isEmpty && !disruptions.contains(cleaned) {
                disruptions.append(cleaned)
            }
        }

        func parseSection(_ sectionName: String) -> [ParsedAirportRow] {
            let marker = "data-type=\"\(sectionName)\""
            guard let startRange = html.range(of: marker) else { return [] }
            let tail = html[startRange.lowerBound...]
            let endIdx = tail.range(of: "</table>")?.lowerBound ?? tail.index(tail.startIndex, offsetBy: min(35000, tail.count))
            let chunk = String(tail[..<endIdx])

            let rowHtmls = Self.allRegexGroups(in: chunk, pattern: "<tr[^>]*class=\"[^\"]*smallrow[^\"]*\"[^>]*>([\\s\\S]*?)</tr>")
            var rows: [ParsedAirportRow] = []

            for inner in rowHtmls {
                guard let cs = Self.firstRegexGroup(in: inner, pattern: "/live/flight/([A-Z0-9]+)")?.uppercased() else { continue }

                var airline = Self.firstRegexGroup(in: inner, pattern: "class=\"\\s*flight-ident\"[^>]*>\\s*<span title=\"([^\"]+)\"") ?? ""
                airline = Self.stripHTML(airline)
                if let qRange = airline.range(of: "\"") {
                    airline = String(airline[..<qRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                }
                if let pRange = airline.range(of: "(") {
                    airline = String(airline[..<pRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                }
                if airline.isEmpty { airline = String(cs.prefix(3)) }

                let acType = Self.firstRegexGroup(in: inner, pattern: "/live/aircrafttype/([A-Z0-9]+)")?.uppercased() ?? "—"
                let acDesc = Self.stripHTML(Self.firstRegexGroup(in: inner, pattern: "<span title=\"([^\"]+)\"><a href=\"/live/aircrafttype") ?? "")

                let apFull = Self.stripHTML(Self.firstRegexGroup(in: inner, pattern: "class=\"hint\"\\s+title=\"([^\"]+)\"") ?? "")
                let otherIata = Self.firstRegexGroup(in: inner, pattern: "/live/airport/[A-Z0-9]{3,4}\"[^>]*>([A-Z0-9]{3,4})<")?.uppercased() ?? "---"

                var city = apFull
                if let dashIdx = city.range(of: " - ", options: .backwards) {
                    city = String(city[..<dashIdx.lowerBound]).trimmingCharacters(in: .whitespaces)
                }
                if let pCity = Self.firstRegexGroup(in: city, pattern: "\\(([^,)]+)") {
                    city = pCity.trimmingCharacters(in: .whitespaces)
                } else {
                    city = city.replacingOccurrences(of: " Intl", with: "").trimmingCharacters(in: .whitespaces)
                }
                if city.isEmpty { city = otherIata }

                let tds = Self.allRegexGroups(in: inner, pattern: "<td[^>]*>([\\s\\S]*?)</td>")
                let col3 = tds.count > 3 ? tds[3] : ""
                let col5 = tds.count > 5 ? tds[5] : (tds.count > 4 ? tds[4] : "")
                let depText = Self.stripHTML(col3)
                let arrText = Self.stripHTML(col5)

                let isDelayed = depText.lowercased().contains("delayed") || arrText.lowercased().contains("delayed")
                let isCancelled = depText.lowercased().contains("cancelled") || arrText.lowercased().contains("cancelled")
                let isEstDep = col3.lowercased().contains("<i>")
                let isEstArr = col5.lowercased().contains("<i>")

                let localFmt = DateFormatter()
                localFmt.locale = Locale(identifier: "en_US_POSIX")
                localFmt.timeZone = TimeZone(identifier: timezoneId) ?? .current
                localFmt.dateFormat = "HH:mm"

                let eventDate: Date?
                let displayTime: String
                let status: String
                let statusColor: String

                switch sectionName {
                case "departures":
                    eventDate = Self.parseFlightAwareLocalTime(depText, timezoneId: timezoneId, isFutureHint: false)
                    displayTime = eventDate.map { localFmt.string(from: $0) } ?? (depText.isEmpty ? "—" : depText)
                    status = isDelayed ? "Delayed" : (isEstDep ? "Estimated" : "Departed")
                    statusColor = isDelayed ? "red" : "green"
                case "scheduled":
                    eventDate = Self.parseFlightAwareLocalTime(depText, timezoneId: timezoneId, isFutureHint: true)
                    displayTime = eventDate.map { localFmt.string(from: $0) } ?? (depText.isEmpty ? "—" : depText)
                    status = isCancelled ? "Cancelled" : (isDelayed ? "Delayed" : "Scheduled")
                    statusColor = (isCancelled || isDelayed) ? "red" : "amber"
                case "enroute":
                    eventDate = Self.parseFlightAwareLocalTime(arrText, timezoneId: timezoneId, isFutureHint: true)
                        ?? Self.parseFlightAwareLocalTime(depText, timezoneId: timezoneId, isFutureHint: false)
                    displayTime = eventDate.map { localFmt.string(from: $0) } ?? "—"
                    status = isDelayed ? "Delayed" : (isEstArr ? "Estimated" : "En Route")
                    statusColor = isDelayed ? "red" : "green"
                default:
                    eventDate = Self.parseFlightAwareLocalTime(arrText, timezoneId: timezoneId, isFutureHint: false)
                    displayTime = eventDate.map { localFmt.string(from: $0) } ?? (arrText.isEmpty ? "—" : arrText)
                    status = "Landed"
                    statusColor = "green"
                }

                rows.append(ParsedAirportRow(
                    callsign: cs,
                    iataFlight: GeoUtils.callsignToIataFlight(cs) ?? cs,
                    airlineName: airline,
                    airlineIata: GeoUtils.callsignToAirlineIata(cs),
                    aircraftType: acType,
                    aircraftDesc: acDesc,
                    otherIata: otherIata,
                    otherCity: city,
                    eventDate: eventDate,
                    displayTime: displayTime,
                    status: status,
                    statusColor: statusColor
                ))
            }
            return rows
        }

        let departures = parseSection("departures") + parseSection("scheduled")
        let arrivals = parseSection("enroute") + parseSection("arrivals")
        return ParsedFASchedules(disruptions: disruptions, departures: departures, arrivals: arrivals)
    }

    /// Parses FlightAware 12-hour/24-hour local strings (e.g., "04:08p AEDT", "12:15a AEDT", "Sat 06:30a AEDT", "16:20")
    /// into an exact Date in the airport's IANA TimeZone (supporting DST like Australia/Sydney AEDT automatically).
    private static func parseFlightAwareLocalTime(
        _ text: String,
        timezoneId: String,
        referenceDate: Date = Date(),
        isFutureHint: Bool
    ) -> Date? {
        let pattern = "(?:(Mon|Tue|Wed|Thu|Fri|Sat|Sun)\\s+)?(\\d{1,2}):(\\d{2})\\s*(am|pm|a|p)?(?![a-zA-Z])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let nsText = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: nsText.length)) else {
            return nil
        }

        let weekdayStr: String? = (match.range(at: 1).location != NSNotFound)
            ? nsText.substring(with: match.range(at: 1)).lowercased()
            : nil
        guard let rawHour = Int(nsText.substring(with: match.range(at: 2))),
              let minute = Int(nsText.substring(with: match.range(at: 3))),
              minute >= 0, minute < 60 else {
            return nil
        }
        let meridiem: String? = (match.range(at: 4).location != NSNotFound)
            ? nsText.substring(with: match.range(at: 4)).lowercased()
            : nil

        var hour24 = rawHour
        if let m = meridiem {
            if m.hasPrefix("p") {
                hour24 = (rawHour == 12) ? 12 : (rawHour % 12) + 12
            } else if m.hasPrefix("a") {
                hour24 = (rawHour == 12) ? 0 : (rawHour % 12)
            }
        }
        guard hour24 >= 0, hour24 <= 23 else { return nil }

        let tz = TimeZone(identifier: timezoneId) ?? .current
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz

        let weekdayMap: [String: Int] = [
            "sun": 1, "mon": 2, "tue": 3, "wed": 4, "thu": 5, "fri": 6, "sat": 7
        ]

        var candidates: [Date] = []
        for dayOffset in [-1, 0, 1] {
            if let shifted = cal.date(byAdding: .day, value: dayOffset, to: referenceDate) {
                var comps = cal.dateComponents([.year, .month, .day], from: shifted)
                comps.hour = hour24
                comps.minute = minute
                comps.second = 0
                comps.timeZone = tz
                if let candidate = cal.date(from: comps) {
                    candidates.append(candidate)
                }
            }
        }
        guard !candidates.isEmpty else { return nil }

        if let wdKey = weekdayStr, let targetWd = weekdayMap[wdKey] {
            if let exact = candidates.first(where: { cal.component(.weekday, from: $0) == targetWd }) {
                return exact
            }
        }

        // Disambiguate midnight wraparound relative to current airport time
        let grace: TimeInterval = 45 * 60
        if isFutureHint {
            let upcoming = candidates.filter { $0.timeIntervalSince(referenceDate) >= -grace }
            if let best = upcoming.min(by: { abs($0.timeIntervalSince(referenceDate)) < abs($1.timeIntervalSince(referenceDate)) }) {
                return best
            }
        } else {
            let recent = candidates.filter { $0.timeIntervalSince(referenceDate) <= grace }
            if let best = recent.min(by: { abs($0.timeIntervalSince(referenceDate)) < abs($1.timeIntervalSince(referenceDate)) }) {
                return best
            }
        }

        return candidates.min(by: { abs($0.timeIntervalSince(referenceDate)) < abs($1.timeIntervalSince(referenceDate)) })
    }

    // MARK: - Parsing Utilities

    private static func parseReadsbAircraft(from json: Any) -> [Aircraft] {
        guard let root = json as? [String: Any] else { return [] }
        let rawList = (root["ac"] as? [[String: Any]]) ?? (root["aircraft"] as? [[String: Any]]) ?? []
        var result: [Aircraft] = []
        result.reserveCapacity(rawList.count)

        for d in rawList {
            guard let hex = (d["hex"] as? String)?.trimmingCharacters(in: .whitespaces).lowercased(),
                  !hex.isEmpty,
                  let lat = asDouble(d["lat"]),
                  let lon = asDouble(d["lon"]) else { continue }

            let isGnd = (d["alt_baro"] as? String)?.lowercased() == "ground"
            let altBaro = isGnd ? 0.0 : asDouble(d["alt_baro"])

            result.append(Aircraft(
                hex: hex,
                flight: d["flight"] as? String,
                registration: d["r"] as? String,
                aircraftType: d["t"] as? String,
                desc: d["desc"] as? String,
                ownOp: d["ownOp"] as? String,
                year: (d["year"] as? String) ?? asInt(d["year"]).map { String($0) },
                lat: lat,
                lon: lon,
                altBaroFt: altBaro,
                isGroundFlag: isGnd,
                altGeomFt: asDouble(d["alt_geom"]),
                gsKt: asDouble(d["gs"]),
                iasKt: asDouble(d["ias"]),
                tasKt: asDouble(d["tas"]),
                mach: asDouble(d["mach"]),
                windDir: asDouble(d["wd"]),
                windSpeedKt: asDouble(d["ws"]),
                oatC: asDouble(d["oat"]),
                tatC: asDouble(d["tat"]),
                track: asDouble(d["track"]),
                trueHeading: asDouble(d["true_heading"]),
                magHeading: asDouble(d["mag_heading"]),
                baroRateFpm: asDouble(d["baro_rate"]),
                geomRateFpm: asDouble(d["geom_rate"]),
                squawk: (d["squawk"] as? String) ?? asInt(d["squawk"]).map { String($0) },
                emergency: d["emergency"] as? String,
                category: d["category"] as? String,
                dbFlags: asInt(d["dbFlags"]),
                sourceType: d["type"] as? String,
                rssi: asDouble(d["rssi"]),
                fr24Origin: nil,
                fr24Dest: nil,
                fr24Iata: nil,
                fr24Id: nil
            ))
        }
        return result
    }

    private static func asDouble(_ val: Any?) -> Double? {
        if let d = val as? Double { return d }
        if let i = val as? Int { return Double(i) }
        if let n = val as? NSNumber { return n.doubleValue }
        if let s = val as? String { return Double(s) }
        return nil
    }

    private static func asInt(_ val: Any?) -> Int? {
        if let i = val as? Int { return i }
        if let d = val as? Double { return Int(d) }
        if let n = val as? NSNumber { return n.intValue }
        if let s = val as? String { return Int(s) }
        return nil
    }

    private static func stripHTML(_ str: String) -> String {
        var s = str
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
        if let regex = try? NSRegularExpression(pattern: "<[^>]+>", options: []) {
            let range = NSRange(s.startIndex..<s.endIndex, in: s)
            s = regex.stringByReplacingMatches(in: s, options: [], range: range, withTemplate: " ")
        }
        return s.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func firstRegexGroup(in text: String, pattern: String, caseInsensitive: Bool = false) -> String? {
        let opts: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: opts) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges >= 2,
              let swiftRange = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[swiftRange])
    }

    private static func allRegexGroups(in text: String, pattern: String, caseInsensitive: Bool = false) -> [String] {
        let opts: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: opts) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap { match in
            guard match.numberOfRanges >= 2, let r = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[r])
        }
    }
}
