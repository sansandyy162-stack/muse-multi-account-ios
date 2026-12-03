// Muse Multi-Account — iOS
// Port fitur Android v0.22 ke SwiftUI + WKWebView (iOS 17+).
// Model + store + notifikasi + badge + cek update.

import SwiftUI
import UserNotifications
import UIKit

// MARK: - Warna (sama dengan colors.xml Android)

extension Color {
    init(hex: String) {
        let h = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var v: UInt64 = 0
        Scanner(string: h).scanHexInt64(&v)
        let r = Double((v >> 16) & 0xFF) / 255
        let g = Double((v >> 8) & 0xFF) / 255
        let b = Double(v & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
    static let appBackground = Color(hex: "0F1014")
    static let surface = Color(hex: "1B1E24")
    static let surfaceBorder = Color(hex: "2A2E37")
    static let appAccent = Color(hex: "6C8CFF")
    static let textPrimary = Color.white
    static let textSecondary = Color(hex: "9AA0AE")
    static let badgeOnline = Color(hex: "34C759")
    static let badgeOffline = Color(hex: "FF453A")
    /// 5 warna avatar akun (Biru, Teal, Oranye, Merah muda, Ungu).
    static let avatarColors: [Color] = [
        Color(hex: "6C8CFF"), Color(hex: "2BB3A3"), Color(hex: "E8A33D"),
        Color(hex: "E05D7A"), Color(hex: "9B7BFF"),
    ]
    static let avatarColorNames = ["Biru", "Teal", "Oranye", "Merah muda", "Ungu"]
}

// MARK: - Akun

/// Satu akun = satu slot + satu WKWebsiteDataStore persisten.
/// `dataStoreID` dibuat sekali saat akun ditambah dan disimpan
/// bersama akun — inilah yang membuat login tersimpan setelah
/// aplikasi ditutup, dan sesi tiap akun tidak saling timpa.
/// (Bukan nonPersistent: itu hanya di memori, login hilang.)
struct Account: Codable, Identifiable, Equatable {
    var slotId: String
    var name: String
    var dataStoreID: UUID
    var id: String { slotId }
}

// MARK: - AccountRegistry (10 slot, sama seperti Android)

enum AccountRegistry {
    static let slots: [(id: String, defaultName: String)] = [
        ("acc_dhy", "Dhy"), ("acc_elio", "Elio"), ("acc_myon", "Myon"),
        ("acc_04", "Akun 4"), ("acc_05", "Akun 5"), ("acc_06", "Akun 6"),
        ("acc_07", "Akun 7"), ("acc_08", "Akun 8"), ("acc_09", "Akun 9"),
        ("acc_10", "Akun 10"),
    ]
    static func slotById(_ id: String) -> (id: String, defaultName: String)? {
        slots.first { $0.id == id }
    }
}

// MARK: - AccountStore (UserDefaults, JSON)

/// Daftar akun yang aktif. Install baru mulai KOSONG — tidak ada
/// akun bawaan (sama seperti Android v0.9+).
enum AccountStore {
    private static let key = "muse_accounts_ios"
    private static let defaults = UserDefaults.standard

    static func load() -> [Account] {
        guard let data = defaults.data(forKey: key),
              let list = try? JSONDecoder().decode([Account].self, from: data) else {
            return []
        }
        return list.filter { AccountRegistry.slotById($0.slotId) != nil }
    }

    static func save(_ accounts: [Account]) {
        if let data = try? JSONEncoder().encode(accounts) {
            defaults.set(data, forKey: key)
        }
    }

    /// Tambah akun di slot kosong pertama. Nil kalau 10 slot penuh.
    static func addAccount(name: String) -> Account? {
        var current = load()
        let used = Set(current.map { $0.slotId })
        guard let free = AccountRegistry.slots.first(where: { !used.contains($0.id) }) else {
            return nil
        }
        let clean = sanitize(name).isEmpty ? free.defaultName : sanitize(name)
        let account = Account(slotId: free.id, name: clean, dataStoreID: UUID())
        current.append(account)
        save(current)
        return account
    }

    static func renameAccount(slotId: String, newName: String) {
        let clean = sanitize(newName)
        guard !clean.isEmpty else { return }
        var current = load()
        if let i = current.firstIndex(where: { $0.slotId == slotId }) {
            current[i].name = clean
            save(current)
        }
    }

    static func removeAccount(slotId: String) {
        save(load().filter { $0.slotId != slotId })
    }

    static func sanitize(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ";", with: "")
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "\n", with: " ")
            .prefix(30))
    }
}

// MARK: - DashboardStore (statistik per akun, format sama seperti Android)

/// Satu key per slot: "unread|repliesToday|date|lastOpenedAt|muted|loggedIn|colorIndex"
enum DashboardStore {
    private static let prefix = "muse_dashboard_ios_stat_"
    private static let defaults = UserDefaults.standard

    struct Stats {
        var unread: Int = 0
        var repliesToday: Int = 0
        var date: String = ""
        var lastOpenedAt: TimeInterval = 0
        var muted: Bool = false
        /// Status login TERAKHIR DIKETAHUI, bukan cek live.
        var loggedIn: Bool = true
        /// Indeks warna akun (0..4), -1 = otomatis dari slot.
        var colorIndex: Int = -1
    }

    private static func todayString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US")
        return f.string(from: Date())
    }

    static func getStats(_ slotId: String) -> Stats {
        guard let raw = defaults.string(forKey: prefix + slotId) else { return Stats() }
        let p = raw.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard p.count == 7 else { return Stats() }
        let today = todayString()
        let date = p[2]
        var s = Stats(
            unread: Int(p[0]) ?? 0,
            repliesToday: date == today ? (Int(p[1]) ?? 0) : 0,
            date: date,
            lastOpenedAt: TimeInterval(p[3]) ?? 0,
            muted: p[4] == "1",
            loggedIn: p[5] != "0",
            colorIndex: Int(p[6]) ?? -1
        )
        if date != today {
            s.date = today
            saveStats(slotId, s)
        }
        return s
    }

    static func saveStats(_ slotId: String, _ s: Stats) {
        let raw = [
            String(s.unread), String(s.repliesToday),
            s.date.isEmpty ? todayString() : s.date,
            String(Int(s.lastOpenedAt)),
            s.muted ? "1" : "0", s.loggedIn ? "1" : "0",
            String(s.colorIndex),
        ].joined(separator: "|")
        defaults.set(raw, forKey: prefix + slotId)
    }

    /// Satu balasan Muse selesai. repliesToday selalu naik; unread
    /// cuma naik kalau user tidak sedang melihat sesi itu.
    static func recordReply(_ slotId: String, markUnread: Bool) {
        var s = getStats(slotId)
        s.unread = markUnread ? s.unread + 1 : s.unread
        s.repliesToday += 1
        s.date = todayString()
        saveStats(slotId, s)
    }

    /// Akun dibuka: tandai sudah dibaca + catat waktu dibuka.
    static func markOpened(_ slotId: String) {
        var s = getStats(slotId)
        s.unread = 0
        s.lastOpenedAt = Date().timeIntervalSince1970
        saveStats(slotId, s)
    }

    static func setLoggedIn(_ slotId: String, _ loggedIn: Bool) {
        var s = getStats(slotId)
        if s.loggedIn != loggedIn { s.loggedIn = loggedIn; saveStats(slotId, s) }
    }

    static func setMuted(_ slotId: String, _ muted: Bool) {
        var s = getStats(slotId)
        if s.muted != muted { s.muted = muted; saveStats(slotId, s) }
    }

    static func setColorIndex(_ slotId: String, _ index: Int) {
        var s = getStats(slotId)
        if s.colorIndex != index { s.colorIndex = index; saveStats(slotId, s) }
    }

    static func clearSlot(_ slotId: String) {
        defaults.removeObject(forKey: prefix + slotId)
    }
}

// MARK: - BadgeHelper (angka belum dibaca di ikon aplikasi)

enum BadgeHelper {
    /// Total belum dibaca dari akun yang TIDAK dibisukan.
    static func totalUnreadUnmuted() -> Int {
        AccountStore.load().reduce(0) { total, acc in
            let s = DashboardStore.getStats(acc.slotId)
            return total + (s.muted ? 0 : s.unread)
        }
    }

    /// Sinkronkan badge ikon. Total 0 = badge hilang.
    static func syncBadge() {
        let total = totalUnreadUnmuted()
        Task { @MainActor in
            UIApplication.shared.applicationIconBadgeNumber = total
        }
    }
}

// MARK: - NotificationHelper ("Muse selesai menjawab")

enum NotificationHelper {
    private static let requestedKey = "muse_notif_permission_requested_ios"
    private static let center = UNUserNotificationCenter.current()

    /// Minta izin notifikasi sekali saat pertama dibuka. Kalau
    /// ditolak, aplikasi tetap jalan, cuma tidak ada notif.
    static func requestIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: requestedKey) else { return }
        defaults.set(true, forKey: requestedKey)
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Notifikasi per akun (identifier = slot, jadi notif tiap akun
    /// tidak saling menimpa). Ketuk = buka sesi akun itu.
    static func notifyReplyDone(accountName: String, slotId: String, snippet: String) {
        let text = snippet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Muse selesai menjawab" : snippet
        let content = UNMutableNotificationContent()
        content.title = accountName
        content.body = text
        content.sound = .default
        content.userInfo = ["slotId": slotId]
        let request = UNNotificationRequest(
            identifier: "muse-reply-\(slotId)", content: content, trigger: nil)
        center.add(request, withCompletionHandler: nil)
    }

    /// Pemberitahuan download selesai (in-app banner juga tampil).
    static func notifyDownloadDone(filename: String) {
        let content = UNMutableNotificationContent()
        content.title = "Muse Multi"
        content.body = "Download selesai: \(filename)"
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "muse-download-\(UUID().uuidString)",
            content: content, trigger: nil)
        center.add(request, withCompletionHandler: nil)
    }
}

// MARK: - UpdateChecker (cek GitHub Releases, max 1x/hari)

enum UpdateChecker {
    static let currentVersion = "0.1"
    private static let apiURL = URL(string:
        "https://api.github.com/repos/sansandyy162-stack/muse-multi-account-ios/releases/latest")!
    private static let lastCheckKey = "muse_update_last_check_ios"
    private static let latestTagKey = "muse_update_latest_tag_ios"
    private static let latestURLKey = "muse_update_latest_url_ios"
    private static let interval: TimeInterval = 24 * 60 * 60

    struct UpdateInfo { let tag: String; let downloadURL: String }

    enum CheckResult {
        case updateAvailable(UpdateInfo)
        case upToDate
        case failed
        case notDue
    }

    static func cachedUpdate() -> UpdateInfo? {
        let d = UserDefaults.standard
        guard let tag = d.string(forKey: latestTagKey),
              let url = d.string(forKey: latestURLKey) else { return nil }
        return UpdateInfo(tag: tag, downloadURL: url)
    }

    static func isNewer(_ latestTag: String, _ current: String) -> Bool {
        compareVersions(normalize(latestTag), normalize(current)) > 0
    }

    private static func normalize(_ v: String) -> String {
        v.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "v", with: "", options: .anchored)
            .components(separatedBy: "-").first ?? v
    }

    private static func compareVersions(_ a: String, _ b: String) -> Int {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }

    /// force=true (cek manual) selalu ke jaringan; force=false
    /// (otomatis) cuma jalan kalau cek terakhir sudah >24 jam lalu.
    /// Offline / error API = .failed (pemanggil harus diam saja).
    static func checkNow(force: Bool) async -> CheckResult {
        let d = UserDefaults.standard
        let now = Date().timeIntervalSince1970
        if !force {
            let last = d.double(forKey: lastCheckKey)
            if last > 0 && now - last < interval { return .notDue }
        }
        var request = URLRequest(url: apiURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("MuseMultiAccount-iOS", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 8
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String, !tag.isEmpty else {
            return .failed
        }
        var url = json["html_url"] as? String ?? ""
        if let assets = json["assets"] as? [[String: Any]] {
            for asset in assets {
                if let name = asset["name"] as? String, name.hasSuffix(".ipa"),
                   let dl = asset["browser_download_url"] as? String {
                    url = dl
                    break
                }
            }
        }
        d.set(now, forKey: lastCheckKey)
        d.set(tag, forKey: latestTagKey)
        d.set(url, forKey: latestURLKey)
        let info = UpdateInfo(tag: tag, downloadURL: url)
        return isNewer(tag, currentVersion) ? .updateAvailable(info) : .upToDate
    }
}

// MARK: - AppState (status aplikasi, dibagikan ke semua View)

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    /// Daftar akun (sumber kebenaran untuk dashboard).
    @Published var accounts: [Account] = AccountStore.load()
    /// Jalur navigasi: array slotId sesi yang sedang dibuka.
    @Published var navPath: [String] = []
    /// Slot yang sedang dibuka (nil kalau di dashboard).
    @Published var activeSlotId: String?
    /// Minta sesi ini reload saat dibuka (dari tombol "Muat ulang").
    @Published var pendingReloadSlotId: String?
    /// Minta sheet "Tambah akun" dibuka (dari menu pill di sesi).
    @Published var showAddAccount = false
    /// Pesan singkat (toast) di dashboard, mis. hasil cek update.
    @Published var toast: String?
    /// Pemberitahuan download selesai (banner di sesi).
    @Published var downloadNotice: String?
    /// Perubahan statistik — dipakai untuk me-refresh dashboard.
    @Published var statsTick = 0

    func refreshAccounts() {
        accounts = AccountStore.load()
    }

    func account(slotId: String) -> Account? {
        accounts.first { $0.slotId == slotId }
    }

    /// Buka sesi akun (dari dashboard, notifikasi, atau menu pill).
    func openAccount(slotId: String, reload: Bool = false) {
        guard account(slotId: slotId) != nil else { return }
        if reload { pendingReloadSlotId = slotId }
        // Kalau sesi lain sedang dibuka, ganti — jangan menumpuk.
        navPath = [slotId]
    }

    func openDashboard() {
        navPath = []
        activeSlotId = nil
    }

    /// Dipanggil saat notifikasi diketuk (slotId dari userInfo).
    func openSlotFromNotification(slotId: String) {
        guard account(slotId: slotId) != nil else { return }
        // Kalau aplikasi baru dibuka, navPath diproses setelah
        // dashboard muncul (lihat DashboardView.onAppear).
        if navPath.isEmpty {
            navPath = [slotId]
        } else {
            navPath = [slotId]
        }
    }

    func bumpStats() {
        statsTick += 1
        BadgeHelper.syncBadge()
    }
}
