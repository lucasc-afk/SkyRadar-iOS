import SwiftUI
import MapKit
import UIKit

// MARK: - Custom Annotations & Overlays

final class AircraftAnnotation: NSObject, MKAnnotation {
    let hex: String
    @objc dynamic var coordinate: CLLocationCoordinate2D
    var aircraft: Aircraft
    var heading: Double

    init(aircraft: Aircraft) {
        self.hex = aircraft.hex
        self.coordinate = aircraft.coordinate
        self.aircraft = aircraft
        self.heading = aircraft.effectiveHeading
    }
}

final class AirportPinAnnotation: NSObject, MKAnnotation {
    let airport: MajorAirportPin
    let coordinate: CLLocationCoordinate2D
    var title: String? { airport.iata }

    init(airport: MajorAirportPin) {
        self.airport = airport
        self.coordinate = airport.coordinate
    }
}

final class RouteEndpointAnnotation: NSObject, MKAnnotation {
    let iata: String
    let city: String
    let isOrigin: Bool
    let coordinate: CLLocationCoordinate2D

    init(iata: String, city: String, isOrigin: Bool, coordinate: CLLocationCoordinate2D) {
        self.iata = iata
        self.city = city
        self.isOrigin = isOrigin
        self.coordinate = coordinate
    }
}

final class StyledPolyline: MKPolyline {
    var strokeColor: UIColor = FR24Theme.uiBrandBlue
    var lineWidth: CGFloat = 2.8
    var isDashed: Bool = false
}

// MARK: - Custom Annotation Views

final class AircraftAnnotationView: MKAnnotationView {
    static let reuseId = "AircraftAnnotationView"

    private let iconImageView = UIImageView()
    private let logoCardView = UIView()
    private let logoImageView = UIImageView()

    // Unified Flightradar24-style label pill (optionally shows mini airline logo inside!)
    private let pillContainer = UIView()
    private let pillLogoView = UIImageView()
    private let pillLabel = UILabel()

    private var currentHex: String = ""

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        canShowCallout = false
        backgroundColor = .clear
        collisionMode = .none

        iconImageView.contentMode = .center
        addSubview(iconImageView)

        // Airline Logo Mode Card
        logoCardView.backgroundColor = .white
        logoCardView.layer.cornerRadius = 8
        logoCardView.layer.borderWidth = 1.4
        logoCardView.layer.shadowColor = UIColor.black.cgColor
        logoCardView.layer.shadowOpacity = 0.22
        logoCardView.layer.shadowOffset = CGSize(width: 0, height: 1.5)
        logoCardView.layer.shadowRadius = 3
        addSubview(logoCardView)

        logoImageView.contentMode = .scaleAspectFit
        logoImageView.layer.cornerRadius = 5
        logoImageView.clipsToBounds = true
        logoCardView.addSubview(logoImageView)

        // Label Pill (clean Pure White light style or accent for selected/emergency)
        pillContainer.layer.cornerRadius = 6
        pillContainer.layer.borderWidth = 0.9
        pillContainer.layer.shadowColor = UIColor.black.cgColor
        pillContainer.layer.shadowOpacity = 0.16
        pillContainer.layer.shadowOffset = CGSize(width: 0, height: 1)
        pillContainer.layer.shadowRadius = 2.2
        addSubview(pillContainer)

        pillLogoView.contentMode = .scaleAspectFit
        pillLogoView.layer.cornerRadius = 3
        pillLogoView.clipsToBounds = true
        pillContainer.addSubview(pillLogoView)

        pillLabel.font = .monospacedSystemFont(ofSize: 9.5, weight: .bold)
        pillLabel.textAlignment = .left
        pillContainer.addSubview(pillLabel)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentHex = ""
        iconImageView.transform = .identity
        logoImageView.image = nil
        pillLogoView.image = nil
    }

    func configure(
        aircraft: Aircraft,
        heading: Double,
        colorMode: ColorModeOption,
        markerStyle: MapMarkerStyleOption,
        isSelected: Bool,
        showLabels: Bool,
        units: UnitSettingsSnapshot
    ) {
        currentHex = aircraft.hex
        let airlineCode = AirlineLogoCache.shared.airlineCode(for: aircraft)

        let topViewSize: CGSize
        switch markerStyle {
        case .airlineLogo:
            iconImageView.isHidden = true
            logoCardView.isHidden = false
            let cardDim: CGFloat = isSelected ? 34 : 28
            topViewSize = CGSize(width: cardDim, height: cardDim)
            logoCardView.bounds = CGRect(origin: .zero, size: topViewSize)
            logoCardView.layer.borderColor = (
                aircraft.isEmergency ? UIColor.systemRed :
                isSelected ? FR24Theme.uiBrandBlue :
                aircraft.isMilitary ? FR24Theme.uiMilitary :
                UIColor(red: 203/255, green: 213/255, blue: 225/255, alpha: 1)
            ).cgColor
            logoImageView.frame = CGRect(x: 3, y: 3, width: cardDim - 6, height: cardDim - 6)
            applyLogo(code: airlineCode, to: logoImageView, aircraft: aircraft, badgeSize: cardDim - 6)

        case .silhouette, .fullLabel:
            logoCardView.isHidden = true
            iconImageView.isHidden = false
            let img = AircraftRenderer.aircraftImage(for: aircraft, colorMode: colorMode, isSelected: isSelected)
            iconImageView.image = img
            iconImageView.bounds = CGRect(origin: .zero, size: img.size)
            iconImageView.transform = CGAffineTransform(rotationAngle: CGFloat(heading * .pi / 180.0))
            topViewSize = img.size
        }

        let showPill = (markerStyle == .fullLabel) || showLabels || isSelected || aircraft.isEmergency || aircraft.isMilitary
        pillContainer.isHidden = !showPill

        if showPill {
            let cs = aircraft.displayPrimaryIdent
            let alt = UnitFormatter.formatAltitudeShort(
                altFt: aircraft.altBaroFt ?? aircraft.altGeomFt,
                isGround: aircraft.isOnGround,
                units: units
            )
            let includeMiniLogo = (markerStyle == .fullLabel) && !aircraft.isEmergency

            if aircraft.isEmergency {
                pillLabel.text = "⚠ \(aircraft.squawk ?? "EMRG") \(cs)"
                pillContainer.backgroundColor = UIColor.systemRed
                pillLabel.textColor = .white
                pillContainer.layer.borderColor = UIColor.white.cgColor
            } else if isSelected {
                var routePart = ""
                if let o = aircraft.fr24Origin, let d = aircraft.fr24Dest, !o.isEmpty, !d.isEmpty {
                    routePart = " \(o)→\(d)"
                }
                pillLabel.text = "\(cs)\(routePart) · \(alt)"
                pillContainer.backgroundColor = FR24Theme.uiBrandBlue
                pillLabel.textColor = .white
                pillContainer.layer.borderColor = UIColor.white.cgColor
            } else if aircraft.isMilitary {
                pillLabel.text = "★ \(cs) · \(alt)"
                pillContainer.backgroundColor = FR24Theme.uiMilitary
                pillLabel.textColor = .white
                pillContainer.layer.borderColor = UIColor.white.cgColor
            } else {
                pillLabel.text = "\(cs) · \(alt)"
                pillContainer.backgroundColor = UIColor.white.withAlphaComponent(0.96)
                pillLabel.textColor = FR24Theme.uiCharcoal
                pillContainer.layer.borderColor = UIColor(red: 203/255, green: 213/255, blue: 225/255, alpha: 1).cgColor
            }

            pillLabel.sizeToFit()
            let logoDim: CGFloat = includeMiniLogo ? 14 : 0
            let logoSpacing: CGFloat = includeMiniLogo ? 4 : 0
            let hPad: CGFloat = 6
            let vPad: CGFloat = 3
            let pillW = hPad + logoDim + logoSpacing + pillLabel.bounds.width + hPad
            let pillH = max(pillLabel.bounds.height + vPad * 2, includeMiniLogo ? 18 : 15)

            if includeMiniLogo {
                pillLogoView.isHidden = false
                pillLogoView.frame = CGRect(x: hPad, y: (pillH - logoDim) / 2, width: logoDim, height: logoDim)
                applyLogo(code: airlineCode, to: pillLogoView, aircraft: aircraft, badgeSize: logoDim)
            } else {
                pillLogoView.isHidden = true
            }

            pillLabel.frame = CGRect(
                x: hPad + logoDim + logoSpacing,
                y: (pillH - pillLabel.bounds.height) / 2,
                width: pillLabel.bounds.width,
                height: pillLabel.bounds.height
            )

            let totalW = max(topViewSize.width, pillW)
            let totalH = topViewSize.height + pillH + 4
            bounds = CGRect(origin: .zero, size: CGSize(width: totalW, height: totalH))

            if markerStyle == .airlineLogo {
                logoCardView.center = CGPoint(x: totalW / 2, y: topViewSize.height / 2)
            } else {
                iconImageView.center = CGPoint(x: totalW / 2, y: topViewSize.height / 2)
            }

            pillContainer.frame = CGRect(
                x: (totalW - pillW) / 2,
                y: topViewSize.height + 2,
                width: pillW,
                height: pillH
            )
            centerOffset = CGPoint(x: 0, y: (totalH - topViewSize.height) / 2)
        } else {
            bounds = CGRect(origin: .zero, size: topViewSize)
            if markerStyle == .airlineLogo {
                logoCardView.center = CGPoint(x: bounds.midX, y: bounds.midY)
            } else {
                iconImageView.center = CGPoint(x: bounds.midX, y: bounds.midY)
            }
            centerOffset = .zero
        }

        if aircraft.isEmergency {
            displayPriority = .required
            zPriority = .max
        } else if isSelected {
            displayPriority = .required
            zPriority = MKAnnotationViewZPriority(rawValue: 950)
        } else if aircraft.isMilitary {
            displayPriority = .defaultHigh
            zPriority = MKAnnotationViewZPriority(rawValue: 850)
        } else {
            displayPriority = .defaultHigh
            zPriority = MKAnnotationViewZPriority(rawValue: Float(min(700, max(100, Int(aircraft.numericAltitudeFt / 80)))))
        }
    }

    private func applyLogo(code: String, to imageView: UIImageView, aircraft: Aircraft, badgeSize: CGFloat) {
        if let cached = AirlineLogoCache.shared.cachedLogo(for: code) {
            imageView.image = cached
            return
        }
        imageView.image = AirlineLogoCache.shared.monogramImage(
            for: code,
            isMilitary: aircraft.isMilitary,
            isEmergency: aircraft.isEmergency,
            size: badgeSize
        )
        let expectedHex = aircraft.hex
        AirlineLogoCache.shared.fetchLogoIfNeeded(for: code) { [weak self, weak imageView] downloaded in
            guard let self, let imageView, let downloaded, self.currentHex == expectedHex else { return }
            imageView.image = downloaded
        }
    }

    func updateHeading(_ heading: Double) {
        guard !iconImageView.isHidden else { return }
        iconImageView.transform = CGAffineTransform(rotationAngle: CGFloat(heading * .pi / 180.0))
    }
}

final class AirportPinAnnotationView: MKAnnotationView {
    static let reuseId = "AirportPinAnnotationView"
    private let badgeCircle = UILabel()
    private let codePill = UILabel()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        canShowCallout = false
        backgroundColor = .clear
        displayPriority = .defaultHigh
        zPriority = MKAnnotationViewZPriority(rawValue: 250)

        badgeCircle.text = "✈"
        badgeCircle.font = .systemFont(ofSize: 10, weight: .black)
        badgeCircle.textAlignment = .center
        badgeCircle.textColor = .white
        badgeCircle.backgroundColor = FR24Theme.uiBrandBlue
        badgeCircle.layer.cornerRadius = 10
        badgeCircle.layer.masksToBounds = true
        badgeCircle.layer.borderWidth = 1.8
        badgeCircle.layer.borderColor = UIColor.white.cgColor
        badgeCircle.frame = CGRect(x: 11, y: 0, width: 20, height: 20)
        addSubview(badgeCircle)

        codePill.font = .monospacedSystemFont(ofSize: 9.5, weight: .heavy)
        codePill.textAlignment = .center
        codePill.textColor = FR24Theme.uiCharcoal
        codePill.backgroundColor = UIColor.white.withAlphaComponent(0.96)
        codePill.layer.cornerRadius = 5
        codePill.layer.masksToBounds = true
        codePill.layer.borderWidth = 1.0
        codePill.layer.borderColor = FR24Theme.uiBrandBlue.withAlphaComponent(0.65).cgColor
        codePill.frame = CGRect(x: 3, y: 22, width: 36, height: 15)
        addSubview(codePill)

        bounds = CGRect(x: 0, y: 0, width: 42, height: 39)
        centerOffset = CGPoint(x: 0, y: 8)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(iata: String) {
        codePill.text = iata
    }
}

// MARK: - RadarMapView (MKMapView + 60fps CADisplayLink Dead Reckoning)

struct RadarMapView: UIViewRepresentable {
    let aircraft: [Aircraft]
    let selectedHex: String?
    let selectedRoute: FlightRouteInfo?
    let selectedLiveTrail: [TrailPoint]
    let historicalTrack: [HistoricalTrackPoint]
    let mapStyle: MapStyleOption
    let colorMode: ColorModeOption
    let markerStyle: MapMarkerStyleOption
    let showLabels: Bool
    let units: UnitSettingsSnapshot
    let cameraRequest: MapCameraRequest?
    let followSelected: Bool
    let onSelectAircraft: (Aircraft?) -> Void
    let onSelectAirport: (MajorAirportPin) -> Void
    let onViewportChange: (Double, Double, Double) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView(frame: .zero)
        mapView.delegate = context.coordinator
        mapView.showsCompass = false
        mapView.showsScale = false
        mapView.showsUserLocation = true
        mapView.isPitchEnabled = false
        mapView.isRotateEnabled = false

        mapView.register(AircraftAnnotationView.self, forAnnotationViewWithReuseIdentifier: AircraftAnnotationView.reuseId)
        mapView.register(AirportPinAnnotationView.self, forAnnotationViewWithReuseIdentifier: AirportPinAnnotationView.reuseId)

        let startRegion = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: -33.9461, longitude: 151.1772),
            span: MKCoordinateSpan(latitudeDelta: 1.6, longitudeDelta: 1.6)
        )
        mapView.setRegion(startRegion, animated: false)

        let airportPins = MajorAirportPin.catalog.map { AirportPinAnnotation(airport: $0) }
        mapView.addAnnotations(airportPins)

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleBackgroundTap(_:)))
        tap.cancelsTouchesInView = false
        mapView.addGestureRecognizer(tap)

        context.coordinator.attach(mapView: mapView)
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let coord = context.coordinator
        coord.parent = self
        coord.applyMapStyleIfNeeded(mapStyle, to: mapView)
        coord.applyCameraRequestIfNeeded(cameraRequest, to: mapView)
        coord.syncAircraft(
            aircraft,
            selectedHex: selectedHex,
            colorMode: colorMode,
            markerStyle: markerStyle,
            showLabels: showLabels,
            units: units,
            on: mapView
        )
        coord.syncRouteAndTrails(
            aircraft: aircraft,
            selectedHex: selectedHex,
            route: selectedRoute,
            liveTrail: selectedLiveTrail,
            historicalTrack: historicalTrack,
            on: mapView
        )
    }

    static func dismantleUIView(_ uiView: MKMapView, coordinator: Coordinator) {
        coordinator.stopDisplayLink()
    }

    // MARK: - Coordinator (60fps Dead Reckoning Engine)

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: RadarMapView
        private weak var mapView: MKMapView?
        private var displayLink: CADisplayLink?

        private var appliedStyle: MapStyleOption?
        private var terrainOverlay: MKTileOverlay?
        private var lastCameraId: UUID?

        private var annotationsByHex: [String: AircraftAnnotation] = [:]
        private var routeOverlays: [MKOverlay] = []
        private var endpointAnnotations: [RouteEndpointAnnotation] = []
        private var regionDebounceWork: DispatchWorkItem?
        private var lastFollowPan: CFTimeInterval = 0

        private struct MotionState {
            var anchorLat: Double
            var anchorLon: Double
            var displayLat: Double
            var displayLon: Double
            var gsKt: Double
            var targetTrack: Double
            var displayTrack: Double
            var onGround: Bool
            var updatedAt: CFTimeInterval
            var errLat: Double
            var errLon: Double
        }

        private var motionByHex: [String: MotionState] = [:]

        init(parent: RadarMapView) {
            self.parent = parent
        }

        func attach(mapView: MKMapView) {
            self.mapView = mapView
            let link = CADisplayLink(target: self, selector: #selector(stepDeadReckoning))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }

        func stopDisplayLink() {
            displayLink?.invalidate()
            displayLink = nil
        }

        func applyMapStyleIfNeeded(_ style: MapStyleOption, to mapView: MKMapView) {
            guard appliedStyle != style else { return }
            appliedStyle = style

            if let existing = terrainOverlay {
                mapView.removeOverlay(existing)
                terrainOverlay = nil
            }

            switch style {
            case .classicLight:
                mapView.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat)
                mapView.overrideUserInterfaceStyle = .light
            case .satellite:
                mapView.preferredConfiguration = MKImageryMapConfiguration()
                mapView.overrideUserInterfaceStyle = .dark
            case .satelliteHybrid:
                mapView.preferredConfiguration = MKHybridMapConfiguration()
                mapView.overrideUserInterfaceStyle = .dark
            case .darkRadar:
                mapView.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat)
                mapView.overrideUserInterfaceStyle = .dark
            case .terrain:
                mapView.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .realistic)
                mapView.overrideUserInterfaceStyle = .light
                let overlay = MKTileOverlay(urlTemplate: "https://tile.opentopomap.org/{z}/{x}/{y}.png")
                overlay.canReplaceMapContent = true
                overlay.maximumZ = 17
                mapView.addOverlay(overlay, level: .aboveLabels)
                terrainOverlay = overlay
            }
        }

        func applyCameraRequestIfNeeded(_ req: MapCameraRequest?, to mapView: MKMapView) {
            guard let req, req.id != lastCameraId else { return }
            lastCameraId = req.id
            let region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: req.lat, longitude: req.lon),
                span: MKCoordinateSpan(latitudeDelta: req.spanDelta, longitudeDelta: req.spanDelta)
            )
            mapView.setRegion(region, animated: true)
        }

        func syncAircraft(
            _ aircraft: [Aircraft],
            selectedHex: String?,
            colorMode: ColorModeOption,
            markerStyle: MapMarkerStyleOption,
            showLabels: Bool,
            units: UnitSettingsSnapshot,
            on mapView: MKMapView
        ) {
            let now = CACurrentMediaTime()
            var activeHexes = Set<String>()

            for ac in aircraft {
                activeHexes.insert(ac.hex)
                let targetHdg = ac.effectiveHeading
                let gs = ac.gsKt ?? 0

                if let prev = motionByHex[ac.hex] {
                    let errLat = prev.displayLat - ac.lat
                    let errLon = prev.displayLon - ac.lon
                    let bigJump = abs(errLat) > 0.35 || abs(errLon) > 0.35
                    motionByHex[ac.hex] = MotionState(
                        anchorLat: ac.lat,
                        anchorLon: ac.lon,
                        displayLat: bigJump ? ac.lat : prev.displayLat,
                        displayLon: bigJump ? ac.lon : prev.displayLon,
                        gsKt: gs,
                        targetTrack: targetHdg,
                        displayTrack: prev.displayTrack,
                        onGround: ac.isOnGround,
                        updatedAt: now,
                        errLat: bigJump ? 0 : errLat,
                        errLon: bigJump ? 0 : errLon
                    )
                } else {
                    motionByHex[ac.hex] = MotionState(
                        anchorLat: ac.lat,
                        anchorLon: ac.lon,
                        displayLat: ac.lat,
                        displayLon: ac.lon,
                        gsKt: gs,
                        targetTrack: targetHdg,
                        displayTrack: targetHdg,
                        onGround: ac.isOnGround,
                        updatedAt: now,
                        errLat: 0,
                        errLon: 0
                    )
                }

                let m = motionByHex[ac.hex]!
                if let ann = annotationsByHex[ac.hex] {
                    ann.aircraft = ac
                    ann.heading = m.displayTrack
                    if let view = mapView.view(for: ann) as? AircraftAnnotationView {
                        view.configure(
                            aircraft: ac,
                            heading: m.displayTrack,
                            colorMode: colorMode,
                            markerStyle: markerStyle,
                            isSelected: ac.hex == selectedHex,
                            showLabels: showLabels,
                            units: units
                        )
                    }
                } else {
                    let ann = AircraftAnnotation(aircraft: ac)
                    annotationsByHex[ac.hex] = ann
                    mapView.addAnnotation(ann)
                }
            }

            for (hex, ann) in annotationsByHex where !activeHexes.contains(hex) {
                mapView.removeAnnotation(ann)
                annotationsByHex.removeValue(forKey: hex)
                motionByHex.removeValue(forKey: hex)
            }
        }

        func syncRouteAndTrails(
            aircraft: [Aircraft],
            selectedHex: String?,
            route: FlightRouteInfo?,
            liveTrail: [TrailPoint],
            historicalTrack: [HistoricalTrackPoint],
            on mapView: MKMapView
        ) {
            if !routeOverlays.isEmpty {
                mapView.removeOverlays(routeOverlays)
                routeOverlays.removeAll()
            }
            if !endpointAnnotations.isEmpty {
                mapView.removeAnnotations(endpointAnnotations)
                endpointAnnotations.removeAll()
            }

            guard let hex = selectedHex,
                  let selectedAc = aircraft.first(where: { $0.hex == hex }) else { return }

            var newOverlays: [MKOverlay] = []

            if let orig = route?.origin, let origCoord = orig.coordinate {
                if historicalTrack.count < 3 {
                    let pts = GeoUtils.greatCircleCoordinates(from: origCoord, to: selectedAc.coordinate, segments: 36)
                    let line = StyledPolyline(coordinates: pts, count: pts.count)
                    line.strokeColor = FR24Theme.uiBrandBlue
                    line.lineWidth = 2.8
                    newOverlays.append(line)
                }
                let city = AirportLookup.cityName(for: orig.iata, fallback: orig.city)
                let pin = RouteEndpointAnnotation(iata: orig.iata, city: city, isOrigin: true, coordinate: origCoord)
                endpointAnnotations.append(pin)
                mapView.addAnnotation(pin)
            }

            if let dest = route?.destination, let destCoord = dest.coordinate {
                let pts = GeoUtils.greatCircleCoordinates(from: selectedAc.coordinate, to: destCoord, segments: 36)
                let line = StyledPolyline(coordinates: pts, count: pts.count)
                line.strokeColor = UIColor.systemSlateGrayCompat
                line.lineWidth = 2.2
                line.isDashed = true
                newOverlays.append(line)

                let city = AirportLookup.cityName(for: dest.iata, fallback: dest.city)
                let pin = RouteEndpointAnnotation(iata: dest.iata, city: city, isOrigin: false, coordinate: destCoord)
                endpointAnnotations.append(pin)
                mapView.addAnnotation(pin)
            }

            // Historical altitude-colored Flight Trail
            if historicalTrack.count >= 2 {
                let step = max(1, historicalTrack.count / 55)
                var idx = step
                while idx < historicalTrack.count {
                    let prev = historicalTrack[idx - step]
                    let curr = historicalTrack[idx]
                    var coords = [
                        CLLocationCoordinate2D(latitude: prev.lat, longitude: prev.lon),
                        CLLocationCoordinate2D(latitude: curr.lat, longitude: curr.lon)
                    ]
                    let seg = StyledPolyline(coordinates: &coords, count: 2)
                    seg.strokeColor = GeoUtils.altitudeUIColor(altFt: curr.altFt)
                    seg.lineWidth = 3.4
                    newOverlays.append(seg)
                    idx += step
                }
            }

            // Live observed trail on top
            if liveTrail.count >= 2 {
                for i in 1..<liveTrail.count {
                    let prev = liveTrail[i - 1]
                    let curr = liveTrail[i]
                    var coords = [
                        CLLocationCoordinate2D(latitude: prev.lat, longitude: prev.lon),
                        CLLocationCoordinate2D(latitude: curr.lat, longitude: curr.lon)
                    ]
                    let seg = StyledPolyline(coordinates: &coords, count: 2)
                    seg.strokeColor = GeoUtils.altitudeUIColor(altFt: curr.altFt)
                    seg.lineWidth = 3.8
                    newOverlays.append(seg)
                }
            }

            routeOverlays = newOverlays
            mapView.addOverlays(newOverlays, level: .aboveRoads)
        }

        @objc private func stepDeadReckoning() {
            guard let mapView else { return }
            let now = CACurrentMediaTime()

            for (hex, var state) in motionByHex {
                guard let ann = annotationsByHex[hex] else { continue }
                let dtSec = min(12.0, max(0.0, now - state.updatedAt))
                let decay = exp(-dtSec * 2.6)

                var projLat = state.anchorLat
                var projLon = state.anchorLon

                if !state.onGround && state.gsKt > 12 {
                    let distNm = (state.gsKt / 3600.0) * dtSec
                    let dDeg = distNm / 60.0
                    let hdgRad = state.targetTrack * .pi / 180.0
                    let cosLat = max(0.15, cos(state.anchorLat * .pi / 180.0))
                    projLat += dDeg * cos(hdgRad)
                    projLon += (dDeg * sin(hdgRad)) / cosLat
                }

                state.displayLat = projLat + state.errLat * decay
                state.displayLon = projLon + state.errLon * decay

                var angleDiff = (state.targetTrack - state.displayTrack + 540).truncatingRemainder(dividingBy: 360) - 180
                if angleDiff < -180 { angleDiff += 360 }
                if abs(angleDiff) > 0.15 {
                    state.displayTrack = (state.displayTrack + angleDiff * 0.12 + 360).truncatingRemainder(dividingBy: 360)
                    ann.heading = state.displayTrack
                    if let view = mapView.view(for: ann) as? AircraftAnnotationView {
                        view.updateHeading(state.displayTrack)
                    }
                }

                ann.coordinate = CLLocationCoordinate2D(latitude: state.displayLat, longitude: state.displayLon)
                motionByHex[hex] = state

                if parent.followSelected, hex == parent.selectedHex, now - lastFollowPan > 0.25 {
                    lastFollowPan = now
                    mapView.setCenter(ann.coordinate, animated: true)
                }
            }
        }

        @objc func handleBackgroundTap(_ gesture: UITapGestureRecognizer) {
            guard let mapView else { return }
            let pt = gesture.location(in: mapView)
            for ann in mapView.annotations {
                if let view = mapView.view(for: ann), view.frame.insetBy(dx: -8, dy: -8).contains(pt) {
                    return
                }
            }
            if parent.selectedHex != nil {
                parent.onSelectAircraft(nil)
            }
        }

        // MARK: - MKMapViewDelegate

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation { return nil }

            if let acAnn = annotation as? AircraftAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: AircraftAnnotationView.reuseId, for: acAnn) as! AircraftAnnotationView
                view.configure(
                    aircraft: acAnn.aircraft,
                    heading: acAnn.heading,
                    colorMode: parent.colorMode,
                    markerStyle: parent.markerStyle,
                    isSelected: acAnn.hex == parent.selectedHex,
                    showLabels: parent.showLabels,
                    units: parent.units
                )
                return view
            }

            if let apAnn = annotation as? AirportPinAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: AirportPinAnnotationView.reuseId, for: apAnn) as! AirportPinAnnotationView
                view.configure(iata: apAnn.airport.iata)
                return view
            }

            if let epAnn = annotation as? RouteEndpointAnnotation {
                let id = "RouteEndpointPin"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: id) ?? MKAnnotationView(annotation: epAnn, reuseIdentifier: id)
                view.annotation = epAnn
                view.canShowCallout = false
                let lbl = UILabel()
                lbl.text = " \(epAnn.city) (\(epAnn.iata)) "
                lbl.font = .systemFont(ofSize: 10, weight: .bold)
                lbl.textColor = epAnn.isOrigin ? FR24Theme.uiBrandBlue : UIColor(red: 15/255, green: 118/255, blue: 110/255, alpha: 1)
                lbl.backgroundColor = UIColor.white.withAlphaComponent(0.96)
                lbl.layer.cornerRadius = 6
                lbl.layer.masksToBounds = true
                lbl.layer.borderWidth = 1.2
                lbl.layer.borderColor = (epAnn.isOrigin ? FR24Theme.uiBrandBlue : UIColor(red: 15/255, green: 118/255, blue: 110/255, alpha: 1)).cgColor
                lbl.sizeToFit()
                view.subviews.forEach { $0.removeFromSuperview() }
                lbl.frame = CGRect(x: 0, y: 0, width: lbl.bounds.width + 6, height: lbl.bounds.height + 5)
                view.bounds = lbl.bounds
                view.addSubview(lbl)
                return view
            }

            return nil
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            if let acAnn = view.annotation as? AircraftAnnotation {
                mapView.deselectAnnotation(acAnn, animated: false)
                parent.onSelectAircraft(acAnn.aircraft)
            } else if let apAnn = view.annotation as? AirportPinAnnotation {
                mapView.deselectAnnotation(apAnn, animated: false)
                parent.onSelectAirport(apAnn.airport)
            }
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tile = overlay as? MKTileOverlay {
                return MKTileOverlayRenderer(tileOverlay: tile)
            }
            if let poly = overlay as? StyledPolyline {
                let r = MKPolylineRenderer(polyline: poly)
                r.strokeColor = poly.strokeColor
                r.lineWidth = poly.lineWidth
                r.lineCap = .round
                if poly.isDashed {
                    r.lineDashPattern = [6, 6]
                }
                return r
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            regionDebounceWork?.cancel()
            let work = DispatchWorkItem { [weak self, weak mapView] in
                guard let self, let mapView else { return }
                let region = mapView.region
                let cornerLat = region.center.latitude + region.span.latitudeDelta / 2.0
                let cornerLon = region.center.longitude + region.span.longitudeDelta / 2.0
                let radiusNm = GeoUtils.haversineNm(
                    lat1: region.center.latitude,
                    lon1: region.center.longitude,
                    lat2: cornerLat,
                    lon2: cornerLon
                ) * 1.15
                self.parent.onViewportChange(region.center.latitude, region.center.longitude, radiusNm)
            }
            regionDebounceWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.48, execute: work)
        }
    }
}

private extension UIColor {
    static let systemSlateGrayCompat = UIColor(red: 100/255, green: 116/255, blue: 139/255, alpha: 0.85)
}
