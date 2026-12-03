// Muse Multi-Account — iOS (v0.1)
// Port fitur Android v0.22: SwiftUI + WKWebView, iOS 17+.

import SwiftUI
import UserNotifications

@main
struct MuseMultiAccountApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var appState = AppState.shared

    init() {
        // Izin notifikasi diminta sekali saat pertama dibuka.
        NotificationHelper.requestIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            DashboardView()
                .environmentObject(appState)
                .preferredColorScheme(.dark)
        }
    }
}

/// Menangani notifikasi lokal: tampilkan banner saat aplikasi di
/// foreground, dan buka sesi akun yang bersangkutan saat notifikasi
/// diketuk (termasuk saat aplikasi baru dibuka dari notifikasi).
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if let slotId = response.notification.request.content.userInfo["slotId"] as? String {
            Task { @MainActor in
                AppState.shared.openSlotFromNotification(slotId: slotId)
            }
        }
        completionHandler()
    }
}
