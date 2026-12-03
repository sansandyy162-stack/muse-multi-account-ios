// Muse Multi-Account — iOS
// Satu WKWebView = satu akun. Tiap akun punya WKWebsiteDataStore
// PERSISTEN sendiri (WKWebsiteDataStore(forIdentifier:), iOS 17+)
// + WKProcessPool sendiri, jadi cookie, cache, dan localStorage
// masing-masing akun tidak saling sentuh — padanan proses +
// data directory WebView per akun di Android.
//
// WebView disimpan di cache SessionManager supaya sesi tetap hidup
// saat pindah akun / kembali ke dashboard (tanpa login ulang),
// dan supaya deteksi "Muse selesai menjawab" di akun lain tetap
// jalan selama aplikasi di foreground.

import UIKit
import WebKit

@MainActor
final class SessionManager: NSObject, ObservableObject {
    static let shared = SessionManager()

    private var webViews: [String: WKWebView] = [:]
    private var coordinators: [String: SessionCoordinator] = [:]

    /// Ambil (atau buat) WebView akun ini. Sekali dibuat, WebView
    /// yang sama dipakai terus — sesi tidak dibuat ulang.
    func webView(for account: Account) -> WKWebView {
        if let existing = webViews[account.slotId] { return existing }

        let coordinator = SessionCoordinator(slotId: account.slotId, manager: self)
        coordinators[account.slotId] = coordinator

        let config = WKWebViewConfiguration()
        // iOS 17+: data store persisten per akun. JANGAN
        // .nonPersistent() — login akan hilang saat aplikasi ditutup.
        if #available(iOS 17.0, *) {
            config.websiteDataStore = WKWebsiteDataStore(forIdentifier: account.dataStoreID)
        } else {
            config.websiteDataStore = WKWebsiteDataStore.default()
        }
        // Pool proses sendiri per akun — pemisah cookie tambahan.
        config.processPool = WKProcessPool()
        config.allowsInlineMediaPlayback = true

        let controller = config.userContentController
        for script in [MuseJavaScript.enterNewline, MuseJavaScript.notify, MuseJavaScript.downloadBridge] {
            controller.addUserScript(WKUserScript(
                source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        }
        controller.add(coordinator, name: "MuseNotifyBridge")
        controller.add(coordinator, name: "MuseDownloadBridge")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = coordinator
        webView.uiDelegate = coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: URL(string: "https://muse.ai")!))

        webViews[account.slotId] = webView
        return webView
    }

    func reload(slotId: String) {
        webViews[slotId]?.reload()
    }

    /// Hapus sesi akun: buang WebView + hapus data store-nya
    /// (cookie/cache/localStorage akun itu ikut terhapus).
    func discard(slotId: String, dataStoreID: UUID) {
        webViews.removeValue(forKey: slotId)
        coordinators.removeValue(forKey: slotId)
        if #available(iOS 17.0, *) {
            WKWebsiteDataStore.remove(forIdentifier: dataStoreID) { _ in }
        }
    }

    // MARK: - Balasan selesai (dari NOTIFY_JS)

    func handleReplyFinished(slotId: String, snippet: String) {
        let isForeground = AppState.shared.activeSlotId == slotId
        DashboardStore.recordReply(slotId, markUnread: !isForeground)
        AppState.shared.bumpStats()
        if isForeground { return }
        // Akun yang dibisukan tetap menghitung statistik tapi
        // tidak memunculkan notifikasi.
        if DashboardStore.getStats(slotId).muted { return }
        let name = AccountStore.load().first { $0.slotId == slotId }?.name ?? "Muse"
        NotificationHelper.notifyReplyDone(accountName: name, slotId: slotId, snippet: snippet)
    }

    // MARK: - Download (dari DOWNLOAD_BRIDGE_JS / WKDownload)

    /// Folder Downloads di dalam aplikasi (terlihat di app Files).
    static var downloadsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Nama file aman + tidak menimpa file yang sudah ada.
    static func uniqueFilename(_ filename: String, mimeType: String) -> String {
        var name = filename.replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_").trimmingCharacters(in: .whitespaces)
        if name.isEmpty { name = "download" }
        if !name.contains(".") {
            let ext: String
            switch mimeType {
            case "image/png": ext = ".png"
            case "image/jpeg": ext = ".jpg"
            case "application/pdf": ext = ".pdf"
            case "video/mp4": ext = ".mp4"
            case "audio/mpeg": ext = ".mp3"
            case "text/plain": ext = ".txt"
            case "application/zip": ext = ".zip"
            case "application/vnd.android.package-archive": ext = ".apk"
            default: ext = ""
            }
            name += ext
        }
        let dir = downloadsDirectory
        var candidate = name
        var n = 2
        while FileManager.default.fileExists(atPath: dir.appendingPathComponent(candidate).path) {
            let base = (name as NSString).deletingPathExtension
            let ext = (name as NSString).pathExtension
            candidate = ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)"
            n += 1
        }
        return candidate
    }

    /// Simpan byte ke Downloads. Kembalikan nama file, nil kalau gagal.
    @discardableResult
    func saveDownload(bytes: Data, filename: String, mimeType: String) -> String? {
        let name = Self.uniqueFilename(filename, mimeType: mimeType)
        let url = Self.downloadsDirectory.appendingPathComponent(name)
        do {
            try bytes.write(to: url, options: .atomic)
            return name
        } catch {
            return nil
        }
    }
}

// MARK: - Coordinator (delegate + bridge WKWebView)

final class SessionCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate,
                                WKScriptMessageHandler, WKDownloadDelegate {
    let slotId: String
    weak var manager: SessionManager?

    init(slotId: String, manager: SessionManager) {
        self.slotId = slotId
        self.manager = manager
    }

    // MARK: WKScriptMessageHandler (padanan JavascriptInterface)

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }
        Task { @MainActor in
            switch (message.name, type) {
            case ("MuseNotifyBridge", "finished"):
                let snippet = body["snippet"] as? String ?? ""
                SessionManager.shared.handleReplyFinished(slotId: self.slotId, snippet: snippet)
            case ("MuseDownloadBridge", "file"):
                guard let base64 = body["base64"] as? String,
                      let data = Data(base64Encoded: base64) else {
                    AppState.shared.downloadNotice = "Download gagal"
                    return
                }
                let filename = body["filename"] as? String ?? "download"
                let mime = body["mimeType"] as? String ?? "application/octet-stream"
                if let saved = SessionManager.shared.saveDownload(bytes: data, filename: filename, mimeType: mime) {
                    AppState.shared.downloadNotice = "Download selesai: \(saved)"
                    NotificationHelper.notifyDownloadDone(filename: saved)
                } else {
                    AppState.shared.downloadNotice = "Download gagal"
                }
            case ("MuseDownloadBridge", "error"):
                let msg = body["message"] as? String ?? ""
                AppState.shared.downloadNotice = "Download gagal: \(msg)"
            default:
                break
            }
        }
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Status login terakhir diketahui (dashboard): halaman
        // login/auth berarti sesi mati; halaman lain berarti hidup.
        // Heuristik URL saja — tidak menebak DOM.
        if let url = webView.url?.absoluteString.lowercased() {
            let onLoginPage = url.contains("login") || url.contains("signin")
                || url.contains("sign-in") || url.contains("/auth")
            DashboardStore.setLoggedIn(slotId, !onLoginPage)
            AppState.shared.bumpStats()
        }
        // Injeksi ulang (navigasi SPA tidak selalu memicu ulang
        // WKUserScript). Script memakai guard window.__muse* jadi
        // aman dipanggil berulang.
        webView.evaluateJavaScript(MuseJavaScript.combined, completionHandler: nil)
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        // data: — isinya sudah ada di URL-nya (base64), simpan langsung.
        if url.scheme == "data" {
            decisionHandler(.cancel)
            Task { @MainActor in
                let str = url.absoluteString
                if let comma = str.firstIndex(of: ",") {
                    let meta = String(str[str.index(str.startIndex, offsetBy: 5)..<comma])
                    let mime = meta.components(separatedBy: ";").first ?? "application/octet-stream"
                    let payload = String(str[str.index(after: comma)...])
                    if let data = Data(base64Encoded: payload),
                       let saved = SessionManager.shared.saveDownload(
                        bytes: data, filename: "download", mimeType: mime) {
                        AppState.shared.downloadNotice = "Download selesai: \(saved)"
                        NotificationHelper.notifyDownloadDone(filename: saved)
                    } else {
                        AppState.shared.downloadNotice = "Download gagal"
                    }
                }
            }
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        // Respons yang tidak bisa ditampilkan WebView (mis. lampiran
        // dengan Content-Disposition) dialihkan ke download.
        decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse,
                 didBecome download: WKDownload) {
        download.delegate = self
    }

    // MARK: WKDownloadDelegate (download http/https biasa)

    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        let name = SessionManager.uniqueFilename(
            suggestedFilename, mimeType: response.mimeType ?? "application/octet-stream")
        completionHandler(SessionManager.downloadsDirectory.appendingPathComponent(name))
    }

    func downloadDidFinish(_ download: WKDownload) {
        Task { @MainActor in
            let name = download.originalRequest?.url?.lastPathComponent ?? "download"
            AppState.shared.downloadNotice = "Download selesai: \(name)"
            NotificationHelper.notifyDownloadDone(filename: name)
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error,
                  resumeData: Data?) {
        Task { @MainActor in
            AppState.shared.downloadNotice = "Download gagal: \(error.localizedDescription)"
        }
    }

    // MARK: WKUIDelegate

    /// Link target=_blank dibuka di WebView yang sama (tidak ada tab).
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: "Muse", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        topViewController()?.present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: "Muse", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        alert.addAction(UIAlertAction(title: "Batal", style: .cancel) { _ in completionHandler(false) })
        topViewController()?.present(alert, animated: true)
    }

    private func topViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              var vc = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
            return nil
        }
        while let presented = vc.presentedViewController { vc = presented }
        return vc
    }
}
