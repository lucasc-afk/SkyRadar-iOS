import Foundation
import UserNotifications

@MainActor
final class FlightNotificationManager: ObservableObject {
    @Published private(set) var alertedHexes: Set<String> = []
    @Published private(set) var lastStatusMessage: String? = nil

    private let storageKey = "skyradar_alerted_hexes_v1"
    private var previousGroundState: [String: Bool] = [:]
    private var toastClearTask: Task<Void, Never>? = nil

    private func showToast(_ msg: String) {
        toastClearTask?.cancel()
        lastStatusMessage = msg
        toastClearTask = Task {
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            if !Task.isCancelled {
                lastStatusMessage = nil
            }
        }
    }

    init() {
        if let saved = UserDefaults.standard.stringArray(forKey: storageKey) {
            alertedHexes = Set(saved.map { $0.lowercased() })
        }
    }

    func hasAlert(for hex: String) -> Bool {
        alertedHexes.contains(hex.lowercased())
    }

    func toggleAlert(aircraft: Aircraft, details: FlightDetails?, units: UnitSettingsSnapshot) {
        let key = aircraft.hex.lowercased()
        if alertedHexes.contains(key) {
            cancelAlerts(for: key)
            showToast("已取消 \(aircraft.displayPrimaryIdent) 本機提醒")
            return
        }

        Task {
            let center = UNUserNotificationCenter.current()
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            guard granted else {
                showToast("請在 iPhone 設定中允許 SkyRadar 通知權限")
                return
            }

            scheduleNotifications(aircraft: aircraft, details: details, units: units)
            alertedHexes.insert(key)
            previousGroundState[key] = aircraft.isOnGround
            persist()
            showToast("已開啟 \(aircraft.displayPrimaryIdent) 起飛與降落前 30 分鐘提醒")
        }
    }

    func cancelAlerts(for hex: String) {
        let key = hex.lowercased()
        alertedHexes.remove(key)
        previousGroundState.removeValue(forKey: key)
        persist()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
            "skyradar_dep_\(key)",
            "skyradar_arr30_\(key)"
        ])
    }

    /// Detects real-time takeoff transitions for alerted flights while radar is polling,
    /// and updates pending 30-min-before-landing notification when fresh ETA arrives.
    func observeLiveUpdate(aircraft: Aircraft, details: FlightDetails?, units: UnitSettingsSnapshot) {
        let key = aircraft.hex.lowercased()
        guard alertedHexes.contains(key) else { return }

        let wasOnGround = previousGroundState[key]
        previousGroundState[key] = aircraft.isOnGround

        if wasOnGround == true && !aircraft.isOnGround {
            let ident = aircraft.displayPrimaryIdent
            let destIata = details?.route?.destination?.iata ?? aircraft.fr24Dest ?? ""
            let destText = destIata.isEmpty ? "" : "，飛往 \(AirportLookup.cityAndCode(iata: destIata, fallbackCity: details?.route?.destination?.city))"

            let content = UNMutableNotificationContent()
            content.title = "✈️ \(ident) 已起飛"
            content.body = "偵測到 \(ident) 剛剛離地升空\(destText)。"
            content.sound = .default

            let req = UNNotificationRequest(
                identifier: "skyradar_takeoff_live_\(key)",
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            )
            UNUserNotificationCenter.current().add(req)
        }

        // Refresh scheduled 30m landing trigger whenever fresh ETA is known
        scheduleNotifications(aircraft: aircraft, details: details, units: units)
    }

    func requestPermissionIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Fires an immediate local notification when a Live Activity flight touches down.
    func sendLandedNotification(ident: String, destinationLabel: String) {
        let content = UNMutableNotificationContent()
        content.title = "🛬 \(ident) 已降落"
        content.body = "航班已抵達 \(destinationLabel)，已自動停止背景定位保活。"
        content.sound = .default

        let req = UNNotificationRequest(
            identifier: "skyradar_landed_\(ident)_\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        )
        UNUserNotificationCenter.current().add(req)
    }

    private func scheduleNotifications(aircraft: Aircraft, details: FlightDetails?, units: UnitSettingsSnapshot) {
        let key = aircraft.hex.lowercased()
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [
            "skyradar_dep_\(key)",
            "skyradar_arr30_\(key)"
        ])

        let ident = aircraft.displayPrimaryIdent
        let origIata = details?.route?.origin?.iata ?? aircraft.fr24Origin
        let destIata = details?.route?.destination?.iata ?? aircraft.fr24Dest
        let origLabel = origIata.map { AirportLookup.cityAndCode(iata: $0, fallbackCity: details?.route?.origin?.city) } ?? "出發地"
        let destLabel = destIata.map { AirportLookup.cityAndCode(iata: $0, fallbackCity: details?.route?.destination?.city) } ?? "目的地"
        let now = Date()

        // 1. Departure Alert (if departure time is still in the future)
        if let depTime = details?.times?.depEstimated ?? details?.times?.depScheduled,
           depTime.timeIntervalSince(now) > 30 {
            let content = UNMutableNotificationContent()
            content.title = "✈️ \(ident) 即將起飛"
            content.body = "\(origLabel) → \(destLabel)（預計 \(UnitFormatter.formatTime(depTime, units: units, timezoneId: details?.route?.origin?.timezone))）"
            content.sound = .default

            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: depTime.timeIntervalSince(now),
                repeats: false
            )
            center.add(UNNotificationRequest(identifier: "skyradar_dep_\(key)", content: content, trigger: trigger))
        }

        // 2. 30 Minutes Before Landing Alert
        let progress = GeoUtils.computeRouteProgress(
            origin: details?.route?.origin,
            destination: details?.route?.destination,
            curLat: aircraft.lat,
            curLon: aircraft.lon,
            groundSpeedKt: aircraft.gsKt
        )
        if let eta = details?.times?.arrEstimated ?? details?.times?.arrScheduled ?? progress?.etaDate {
            let fireInterval = eta.addingTimeInterval(-30 * 60).timeIntervalSince(now)
            if fireInterval > 30 {
                let content = UNMutableNotificationContent()
                content.title = "🛬 \(ident) 預計 30 分鐘後降落"
                content.body = "即將抵達 \(destLabel)（預計 \(UnitFormatter.formatTime(eta, units: units, timezoneId: details?.route?.destination?.timezone))）"
                content.sound = .default

                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: fireInterval, repeats: false)
                center.add(UNNotificationRequest(identifier: "skyradar_arr30_\(key)", content: content, trigger: trigger))
            }
        }
    }

    private func persist() {
        UserDefaults.standard.set(Array(alertedHexes), forKey: storageKey)
    }
}
