// Muse Multi-Account — iOS
// Tampilan sesi: WKWebView akun + tombol pill nama akun yang bisa
// di-drag, tap = menu pindah akun / menu utama / tambah akun.
// (Padanan MuseActivity.kt Android.)

import SwiftUI
import WebKit

/// Pembungkus WKWebView per akun. WebView-nya sendiri disimpan di
/// SessionManager — View ini hanya menampilkannya, jadi sesi tidak
/// dibuat ulang saat View di-refresh.
struct MuseWebView: UIViewRepresentable {
    let account: Account

    func makeUIView(context: Context) -> WKWebView {
        SessionManager.shared.webView(for: account)
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct SessionView: View {
    let account: Account
    @EnvironmentObject var appState: AppState

    // Posisi pill disimpan sebagai fraksi ukuran layar (tetap
    // proporsional walau layar diputar) — sama seperti Android.
    @State private var pillFraction = CGPoint(x: 0.86, y: 0.07)
    @State private var dragOffset: CGSize = .zero
    @State private var showSwitchMenu = false
    @State private var showDownloadBanner = false

    private let pillXKey = "switch_pill_x_frac_ios"
    private let pillYKey = "switch_pill_y_frac_ios"

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                MuseWebView(account: account)
                    .ignoresSafeArea()

                // Banner download selesai (hilang sendiri).
                if let notice = appState.downloadNotice, showDownloadBanner {
                    HStack {
                        Text(notice)
                            .font(.subheadline)
                            .foregroundColor(.textPrimary)
                            .lineLimit(2)
                        Spacer()
                        Button("Tutup") {
                            appState.downloadNotice = nil
                            showDownloadBanner = false
                        }
                        .font(.subheadline.bold())
                        .foregroundColor(.appAccent)
                    }
                    .padding(12)
                    .background(Color.surface)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                    .padding(.top, 56)
                }

                // Tombol pill nama akun — bisa di-DRAG ke mana saja.
                Text("\(account.name) ▾")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.85))
                    .cornerRadius(20)
                    .shadow(radius: 6)
                    .position(
                        x: clamp(pillFraction.x * geo.size.width + dragOffset.width,
                                 min: 50, max: geo.size.width - 50),
                        y: clamp(pillFraction.y * geo.size.height + dragOffset.height,
                                 min: 40, max: geo.size.height - 40)
                    )
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                dragOffset = value.translation
                            }
                            .onEnded { value in
                                if abs(value.translation.width) < 10
                                    && abs(value.translation.height) < 10 {
                                    // Tap (bukan geser) = buka menu.
                                    dragOffset = .zero
                                    showSwitchMenu = true
                                } else {
                                    // Geser = pindah posisi, simpan.
                                    let nx = (pillFraction.x * geo.size.width + value.translation.width)
                                        / geo.size.width
                                    let ny = (pillFraction.y * geo.size.height + value.translation.height)
                                        / geo.size.height
                                    pillFraction = CGPoint(x: clamp(nx, min: 0.05, max: 0.95),
                                                           y: clamp(ny, min: 0.05, max: 0.95))
                                    UserDefaults.standard.set(pillFraction.x, forKey: pillXKey)
                                    UserDefaults.standard.set(pillFraction.y, forKey: pillYKey)
                                    dragOffset = .zero
                                }
                            }
                    )
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            loadPillPosition()
            DashboardStore.markOpened(account.slotId)
            appState.activeSlotId = account.slotId
            BadgeHelper.syncBadge()
            appState.bumpStats()
            if appState.pendingReloadSlotId == account.slotId {
                appState.pendingReloadSlotId = nil
                SessionManager.shared.reload(slotId: account.slotId)
            }
        }
        .onDisappear {
            if appState.activeSlotId == account.slotId {
                appState.activeSlotId = nil
            }
        }
        .onChange(of: appState.downloadNotice) { _, newValue in
            if newValue != nil {
                showDownloadBanner = true
                Task {
                    try? await Task.sleep(nanoseconds: 4_000_000_000)
                    await MainActor.run {
                        showDownloadBanner = false
                        appState.downloadNotice = nil
                    }
                }
            }
        }
        .confirmationDialog("Pindah akun", isPresented: $showSwitchMenu, titleVisibility: .visible) {
            ForEach(appState.accounts) { other in
                Button(other.slotId == account.slotId ? "✓ \(other.name)" : other.name) {
                    if other.slotId != account.slotId {
                        appState.openAccount(slotId: other.slotId)
                    }
                }
            }
            Button("Menu utama") { appState.openDashboard() }
            Button("＋ Tambah akun") {
                appState.openDashboard()
                appState.showAddAccount = true
            }
            Button("Batal", role: .cancel) {}
        }
    }

    private func loadPillPosition() {
        let d = UserDefaults.standard
        if d.object(forKey: pillXKey) != nil {
            pillFraction = CGPoint(
                x: CGFloat(d.float(forKey: pillXKey)),
                y: CGFloat(d.float(forKey: pillYKey)))
        }
    }

    private func clamp(_ v: CGFloat, min: CGFloat, max: CGFloat) -> CGFloat {
        Swift.min(Swift.max(v, min), max)
    }
}
