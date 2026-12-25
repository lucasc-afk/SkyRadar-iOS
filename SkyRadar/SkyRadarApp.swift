import SwiftUI
import BackgroundTasks

@main
struct SkyRadarApp: App {
    static let bgRefreshIdentifier = "com.skyradar.app.refresh"

    init() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.bgRefreshIdentifier,
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Self.handleBackgroundRefresh(task: refreshTask)
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.light)
        }
    }

    static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: bgRefreshIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handleBackgroundRefresh(task: BGAppRefreshTask) {
        scheduleBackgroundRefresh()

        let work = Task {
            let ok = await LiveActivityManager.performBackgroundRefresh()
            task.setTaskCompleted(success: ok)
        }

        task.expirationHandler = {
            work.cancel()
        }
    }
}
