// Muse Multi-Account — iOS
// Menu utama / dashboard (padanan MainActivity.kt Android):
// ringkasan, kartu akun, tambah akun, cek update, banner update.
// Menu utama mulai KOSONG — tidak ada akun bawaan.

import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var appState: AppState

    @State private var newAccountName = ""
    @State private var addFailed = false
    @State private var selectedAccount: Account?
    @State private var showAccountMenu = false
    @State private var showRename = false
    @State private var renameText = ""
    @State private var showColorPicker = false
    @State private var showDeleteConfirm = false
    @State private var updateInfo: UpdateChecker.UpdateInfo?
    @State private var checkingUpdate = false

    /// Urutan kartu: akun aktif dulu, lalu yang ada belum dibaca
    /// (paling banyak dulu), lalu sisanya berdasar terakhir dibuka.
    /// TANPA cuplikan balasan terakhir.
    private var sortedAccounts: [Account] {
        // Referensi statsTick supaya dashboard me-refresh saat
        // statistik berubah (balasan masuk, akun dibuka, dll).
        _ = appState.statsTick
        let stats = Dictionary(uniqueKeysWithValues:
            appState.accounts.map { ($0.slotId, DashboardStore.getStats($0.slotId)) })
        let activeSlotId: String? = {
            guard let top = appState.accounts.max(by: {
                (stats[$0.slotId]?.lastOpenedAt ?? 0) < (stats[$1.slotId]?.lastOpenedAt ?? 0)
            }) else { return nil }
            return (stats[top.slotId]?.lastOpenedAt ?? 0) > 0 ? top.slotId : nil
        }()
        return appState.accounts.sorted { a, b in
            let sa = stats[a.slotId] ?? DashboardStore.Stats()
            let sb = stats[b.slotId] ?? DashboardStore.Stats()
            if (a.slotId == activeSlotId) != (b.slotId == activeSlotId) {
                return a.slotId == activeSlotId
            }
            if (sa.unread > 0) != (sb.unread > 0) { return sa.unread > 0 }
            if sa.unread != sb.unread { return sa.unread > sb.unread }
            return sa.lastOpenedAt > sb.lastOpenedAt
        }
    }

    private var summaryText: String {
        _ = appState.statsTick
        let stats = appState.accounts.map { DashboardStore.getStats($0.slotId) }
        let online = stats.filter { $0.loggedIn }.count
        let replies = stats.reduce(0) { $0 + $1.repliesToday }
        let unread = stats.reduce(0) { $0 + $1.unread }
        return "\(appState.accounts.count) akun • \(online) online • \(replies) balasan hari ini • \(unread) belum dibaca"
    }

    var body: some View {
        NavigationStack(path: $appState.navPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    description
                    summaryCard
                    updateBanner
                    sectionLabel
                    emptyState
                    ForEach(sortedAccounts) { account in
                        accountCard(account)
                    }
                    addButton
                    checkUpdateButton
                    footer
                    if let toast = appState.toast {
                        Text(toast)
                            .font(.subheadline)
                            .foregroundColor(.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 12)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 48)
                .padding(.bottom, 24)
            }
            .background(Color.appBackground)
            .navigationDestination(for: String.self) { slotId in
                if let account = appState.account(slotId: slotId) {
                    SessionView(account: account)
                } else {
                    Text("Akun tidak ditemukan").foregroundColor(.textPrimary)
                }
            }
            .onAppear {
                BadgeHelper.syncBadge()
                refreshUpdateBannerFromCache()
                Task {
                    let result = await UpdateChecker.checkNow(force: false)
                    if case .updateAvailable(let info) = result {
                        await MainActor.run { updateInfo = info }
                    }
                }
                if appState.showAddAccount {
                    // Dibuka dari menu pill di sesi — sheet ditangani
                    // oleh .sheet di bawah (binding appState).
                }
            }
            .sheet(isPresented: $appState.showAddAccount) { addAccountSheet }
            .confirmationDialog(
                selectedAccount?.name ?? "Akun",
                isPresented: $showAccountMenu, titleVisibility: .visible
            ) {
                Button("Ubah nama") {
                    if let acc = selectedAccount {
                        renameText = acc.name
                        showRename = true
                    }
                }
                Button("Ubah warna") { showColorPicker = true }
                Button("Hapus akun", role: .destructive) { showDeleteConfirm = true }
                Button("Batal", role: .cancel) {}
            }
            .confirmationDialog(
                "Warna akun \(selectedAccount?.name ?? "")",
                isPresented: $showColorPicker, titleVisibility: .visible
            ) {
                ForEach(0..<Color.avatarColorNames.count, id: \.self) { i in
                    Button(Color.avatarColorNames[i]) {
                        if let acc = selectedAccount {
                            DashboardStore.setColorIndex(acc.slotId, i)
                            appState.bumpStats()
                        }
                    }
                }
                Button("Batal", role: .cancel) {}
            }
            .alert("Ubah nama akun", isPresented: $showRename) {
                TextField("Nama akun", text: $renameText)
                Button("Simpan") {
                    if let acc = selectedAccount {
                        AccountStore.renameAccount(slotId: acc.slotId, newName: renameText)
                        appState.refreshAccounts()
                    }
                }
                Button("Batal", role: .cancel) {}
            } message: {
                Text("Nama ini yang tampil di menu utama.")
            }
            .alert("Hapus akun \(selectedAccount?.name ?? "")?",
                   isPresented: $showDeleteConfirm) {
                Button("Hapus", role: .destructive) {
                    if let acc = selectedAccount { deleteAccount(acc) }
                }
                Button("Batal", role: .cancel) {}
            } message: {
                Text("Akun dihapus dari daftar dan sesi loginnya ikut kehapus. Kalau nanti ditambah lagi, harus login ulang.")
            }
            .alert("Slot penuh", isPresented: $addFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Maksimal 10 akun.")
            }
        }
    }

    // MARK: - Bagian dashboard

    private var header: some View {
        HStack(spacing: 16) {
            Text("M")
                .font(.system(size: 30, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 64, height: 64)
                .background(Color.appAccent)
                .cornerRadius(16)
            VStack(alignment: .leading, spacing: 2) {
                Text("Muse").font(.system(size: 26, weight: .bold)).foregroundColor(.textPrimary)
                Text("Multi-Account").font(.system(size: 15)).foregroundColor(.textSecondary)
            }
            Spacer()
        }
    }

    private var description: some View {
        Text("Satu aplikasi, banyak akun. Tiap akun login terpisah di tempat simpan sendiri — cookie tidak saling timpa.")
            .font(.system(size: 14))
            .foregroundColor(.textSecondary)
            .padding(.vertical, 20)
    }

    private var summaryCard: some View {
        Text(summaryText)
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.surface)
            .cornerRadius(12)
            .padding(.bottom, 20)
    }

    @ViewBuilder
    private var updateBanner: some View {
        if let info = updateInfo, UpdateChecker.isNewer(info.tag, UpdateChecker.currentVersion) {
            HStack {
                Text("Update tersedia \(info.tag)")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.textPrimary)
                Spacer()
                Link("Download", destination: URL(string: info.downloadURL)!)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.appAccent)
                    .cornerRadius(8)
            }
            .padding(16)
            .background(Color.surface)
            .cornerRadius(12)
            .padding(.bottom, 20)
        }
    }

    private var sectionLabel: some View {
        Text("AKUN SAYA")
            .font(.system(size: 12, weight: .bold))
            .tracking(1)
            .foregroundColor(.textSecondary)
            .padding(.bottom, 12)
    }

    @ViewBuilder
    private var emptyState: some View {
        if appState.accounts.isEmpty {
            Text("Belum ada akun. Tambah akun Muse dulu di bawah.")
                .font(.system(size: 14))
                .foregroundColor(.textSecondary)
                .padding(.bottom, 12)
        }
    }

    private func accountCard(_ account: Account) -> some View {
        _ = appState.statsTick
        let stats = DashboardStore.getStats(account.slotId)
        let slotIndex = AccountRegistry.slots.firstIndex { $0.id == account.slotId } ?? 0
        let colorIndex = stats.colorIndex >= 0 ? stats.colorIndex : slotIndex % Color.avatarColors.count
        let isActive = appState.activeSlotId == account.slotId
            || sortedAccounts.first?.slotId == account.slotId && stats.lastOpenedAt > 0
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(String(account.name.prefix(1)).uppercased())
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 48, height: 48)
                    .background(Color.avatarColors[colorIndex])
                    .clipShape(Circle())
                Text(account.name)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.textPrimary)
                    .lineLimit(1)
                    .padding(.leading, 16)
                Spacer()
                statusPill(stats.loggedIn ? "Online" : "Perlu login",
                           color: stats.loggedIn ? .badgeOnline : .badgeOffline)
                if isActive {
                    statusPill("AKTIF", color: .appAccent)
                }
                Button("×") {
                    selectedAccount = account
                    showDeleteConfirm = true
                }
                .font(.system(size: 22))
                .foregroundColor(.textSecondary)
                .padding(.leading, 12)
            }
            Text("Balasan hari ini: \(stats.repliesToday) • Belum dibaca: \(stats.unread) • Terakhir dibuka: \(formatLastOpened(stats.lastOpenedAt))")
                .font(.system(size: 13))
                .foregroundColor(.textSecondary)
                .padding(.vertical, 10)
            HStack(spacing: 6) {
                Button("Buka") { appState.openAccount(slotId: account.slotId) }
                    .buttonStyle(AccountActionButtonStyle(filled: true))
                Button("Muat ulang") { appState.openAccount(slotId: account.slotId, reload: true) }
                    .buttonStyle(AccountActionButtonStyle(filled: false))
                Button(stats.muted ? "🔕 Dibisukan" : "🔔 Bisukan") {
                    DashboardStore.setMuted(account.slotId, !stats.muted)
                    appState.bumpStats()
                }
                .buttonStyle(AccountActionButtonStyle(filled: false))
            }
        }
        .padding(16)
        .background(Color.surface)
        .cornerRadius(12)
        .padding(.bottom, 12)
        .onTapGesture { appState.openAccount(slotId: account.slotId) }
        .onLongPressGesture {
            selectedAccount = account
            showAccountMenu = true
        }
    }

    private func statusPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color)
            .cornerRadius(10)
            .padding(.leading, 6)
    }

    private var addButton: some View {
        Button("＋ Tambah akun Muse") {
            newAccountName = ""
            appState.showAddAccount = true
        }
        .font(.system(size: 16, weight: .bold))
        .foregroundColor(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(Color.appAccent)
        .cornerRadius(12)
        .padding(.top, 8)
    }

    private var checkUpdateButton: some View {
        Button(checkingUpdate ? "Memeriksa update…" : "Periksa update") {
            guard !checkingUpdate else { return }
            checkingUpdate = true
            Task {
                let result = await UpdateChecker.checkNow(force: true)
                await MainActor.run {
                    checkingUpdate = false
                    switch result {
                    case .updateAvailable(let info):
                        updateInfo = info
                        showToast("Update tersedia \(info.tag)")
                    case .upToDate:
                        showToast("Sudah versi terbaru")
                    case .failed, .notDue:
                        break // Gagal (offline): diam, sesuai spek.
                    }
                }
            }
        }
        .font(.system(size: 14))
        .foregroundColor(.textPrimary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.surface)
        .cornerRadius(12)
        .padding(.top, 8)
        .disabled(checkingUpdate)
    }

    private var footer: some View {
        Text("Maksimal \(AccountRegistry.slots.count) akun · tiap akun punya data store & cookie sendiri")
            .font(.system(size: 12))
            .foregroundColor(.textSecondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 20)
    }

    // MARK: - Sheet tambah akun

    private var addAccountSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Nama profil bebas, sesuai keinginan sendiri. Akun baru dapat tempat simpan sendiri, loginnya tidak akan menimpa akun lain.")
                    .font(.subheadline)
                    .foregroundColor(.textSecondary)
                TextField("Nama profil, mis. Dhy", text: $newAccountName)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                Spacer()
            }
            .padding(24)
            .navigationTitle("Tambah akun Muse")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Batal") {
                        appState.showAddAccount = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tambah & buka") {
                        let name = newAccountName.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !name.isEmpty else { return }
                        guard let account = AccountStore.addAccount(name: name) else {
                            appState.showAddAccount = false
                            addFailed = true
                            return
                        }
                        appState.refreshAccounts()
                        appState.showAddAccount = false
                        appState.openAccount(slotId: account.slotId)
                    }
                    .bold()
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Aksi

    private func deleteAccount(_ account: Account) {
        AccountStore.removeAccount(slotId: account.slotId)
        SessionManager.shared.discard(slotId: account.slotId, dataStoreID: account.dataStoreID)
        DashboardStore.clearSlot(account.slotId)
        appState.refreshAccounts()
        appState.bumpStats()
        showToast("Akun \(account.name) dihapus")
    }

    private func refreshUpdateBannerFromCache() {
        if let cached = UpdateChecker.cachedUpdate(),
           UpdateChecker.isNewer(cached.tag, UpdateChecker.currentVersion) {
            updateInfo = cached
        }
    }

    private func showToast(_ text: String) {
        appState.toast = text
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await MainActor.run { if appState.toast == text { appState.toast = nil } }
        }
    }

    /// "Terakhir dibuka": jam kalau hari ini, "Kemarin jam" kalau
    /// kemarin, tanggal kalau lebih lama.
    private func formatLastOpened(_ epoch: TimeInterval) -> String {
        guard epoch > 0 else { return "belum pernah" }
        let date = Date(timeIntervalSince1970: epoch)
        let locale = Locale(identifier: "id_ID")
        let timeFmt = DateFormatter()
        timeFmt.dateFormat = "HH:mm"
        timeFmt.locale = locale
        let dateFmt = DateFormatter()
        dateFmt.dateFormat = "d MMM"
        dateFmt.locale = locale
        let cal = Calendar.current
        if cal.isDateInToday(date) { return timeFmt.string(from: date) }
        if cal.isDateInYesterday(date) { return "Kemarin \(timeFmt.string(from: date))" }
        return dateFmt.string(from: date)
    }
}

struct AccountActionButtonStyle: ButtonStyle {
    var filled: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(filled ? .white : .textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(filled ? Color.appAccent : Color.surface)
            .cornerRadius(8)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
