# Muse Multi-Account — iOS

Satu aplikasi iOS untuk membuka banyak akun Muse (muse.ai)
sekaligus — tiap akun login sendiri-sendiri, dan loginnya tidak
saling menimpa. Port fitur Android v0.22 ke SwiftUI + WKWebView
(iOS 17+).

Dibuat 3 Desember 2026, karena satu aplikasi Muse biasa cuma bisa
satu akun: begitu login akun kedua, akun pertama ketendang. Aplikasi
ini menyelesaikan masalah itu.

## ⚠️ Cara memasang — baca dulu, iOS tidak seperti APK Android

IPA di bawah ini **TIDAK DITANDATANGANI (unsigned)**. Berbeda
dengan APK Android, file `.ipa` tidak bisa dipasang di iPhone
begitu saja dari link download — iPhone menolak aplikasi yang
tidak ditandatangani Apple. Ada 3 jalur, pilih satu:

### 1. TestFlight / App Store (paling rapi, butuh bayar)
- Butuh **Apple Developer Program: $99/tahun** + akun developer.
- Aplikasi di-build dengan signing akun developer itu, lalu
  dibagikan lewat TestFlight atau App Store.
- Repo ini belum berisi signing apa pun — signing dilakukan
  pemilik akun developer, bukan dari chat. Jangan kirim
  kredensial Apple / sertifikat lewat chat.

### 2. Sideload via AltStore / Sideloadly (gratis, paling cepat dicoba)
- Pasang AltStore (altstore.io) atau Sideloadly di PC/Mac,
  hubungkan iPhone, lalu install file `.ipa` dari Release —
  AltStore/Sideloadly menandatangani ulang IPA dengan Apple ID
  pribadi (gratis).
- Sertifikat personal gratis **berlaku 7 hari** — setelah itu
  aplikasi harus di-sign ulang (AltStore bisa refresh otomatis
  lewat Wi-Fi kalau PC/Mac dan iPhone satu jaringan).
- Maksimal 3 aplikasi sideload aktif per Apple ID gratis.

### 3. Build langsung dari Xcode via kabel USB (gratis)
- Clone repo ini, buka `MuseMultiAccount.xcodeproj` di Xcode,
  colok iPhone via kabel, pilih iPhone sebagai target, tekan Run.
- Butuh Apple ID gratis (diisi di Xcode → Settings → Accounts),
  sertifikat berlaku 7 hari seperti jalur 2.

## Download

Ambil IPA terbaru di halaman Releases:

**[Halaman Releases](https://github.com/sansandyy162-stack/muse-multi-account-ios/releases)**

Versi terbaru saat ini **v0.1** (IPA unsigned, untuk sideload —
lihat cara memasang di atas).

Syarat: iOS 17 ke atas (iPhone XS / XR 2018 dan yang lebih baru).
Ukuran IPA sekitar belasan MB.

## Fitur (sama dengan Android v0.22)

- **Banyak akun, login terpisah.** Tiap akun punya
  `WKWebsiteDataStore` persisten sendiri (API profil iOS 17+,
  `WKWebsiteDataStore(forIdentifier:)`) + `WKProcessPool`
  sendiri, jadi cookie, cache, dan localStorage akun satu tidak
  menimpa akun lain. Login tersimpan setelah aplikasi ditutup —
  bukan `nonPersistent` (yang hanya di memori).
- **Menu utama mulai kosong.** Tidak ada akun bawaan — semua akun
  ditambah sendiri.
- **Tambah akun sampai 10.** Ketuk "＋ Tambah akun Muse", ketik
  nama, lalu login seperti biasa di halaman Muse.
- **Nama akun bebas.** Nama ditulis sendiri saat tambah akun, dan
  bisa diubah kapan saja dengan tahan lama (long-press) kartu akun
  di menu utama.
- **Pindah akun tanpa balik ke menu.** Ada tombol pill nama akun
  di dalam sesi (misal "Dhy ▾") — ketuk untuk pindah ke akun lain.
- **Tombol pindah akun bisa digeser.** Tahan tombolnya lalu seret
  ke mana saja di layar. Posisi terakhir tersimpan, walau HP
  diputar.
- **Hapus akun dari menu utama.** Ketuk tombol × di kartu akun.
  Sesi login akun itu ikut terhapus (data store-nya dihapus),
  dan tidak bisa dibatalkan. Slot yang kosong bisa dipakai akun
  baru.
- **Enter = baris baru.** Di keyboard, Enter pindah ke baris baru,
  bukan mengirim pesan. Pesan dikirim lewat tombol kirim di layar.
- **Notifikasi saat Muse selesai menjawab.** Kalau Muse di salah
  satu akun selesai menjawab perintahmu, muncul notifikasi dengan
  nama akun itu (misal judulnya "Dhy", isinya cuplikan jawaban
  max ~140 karakter). Ketuk notifikasi untuk langsung membuka
  sesi akun itu. Di iOS, izin notifikasi diminta sekali saat
  pertama dibuka.
- **Dashboard akun.** Menu utama menampilkan ringkasan (jumlah
  akun, yang online, balasan hari ini, belum dibaca) dan satu
  kartu per akun: titik warna + nama + badge status (Online /
  Perlu login / AKTIF), statistik (balasan hari ini, belum dibaca,
  terakhir dibuka), dan aksi cepat (Buka, Muat ulang, Bisukan).
  Kartu diurutkan: akun aktif dulu, lalu yang ada belum dibaca,
  lalu sisanya. Status login bersifat terakhir diketahui — tidak
  ada pengecekan background. Tahan lama kartu untuk ubah nama,
  ubah warna (5 warna), atau hapus akun. TANPA cuplikan balasan
  terakhir.
- **Badge angka belum dibaca di ikon aplikasi.** Total dari akun
  yang tidak dibisukan; berkurang saat akun dibuka, hilang saat 0.
- **Cek update otomatis.** Cek GitHub Releases max 1x sehari;
  kalau ada versi baru tampil banner di dashboard + tombol
  Download, plus tombol manual "Periksa update". Kalau offline,
  diam saja.
- **Tombol + bisa kirim file.** Lampiran dari chat bisa di-upload
  dari iPhone (pemilih file native WKWebView).
- **Download file apa saja.** File dari Muse — termasuk lampiran
  chat (link blob: dan data:) — tersimpan ke folder Downloads di
  dalam aplikasi (terlihat di app Files). Ada pemberitahuan kalau
  sudah selesai.
- **Update tanpa login ulang.** Sesi login tersimpan di data store
  persisten per akun, bukan dihapus saat aplikasi di-update.

## Cara pakai

### Tambah akun
1. Di menu utama, ketuk **"＋ Tambah akun Muse"**.
2. Ketik nama akunnya (bebas, misal Dhy) lalu ketuk
   **"Tambah & buka"**.
3. Login ke Muse seperti biasa di halaman yang terbuka.
4. Ulangi untuk akun lain, sampai 10 akun.

### Pindah akun
Ketuk tombol nama akun (misal "Dhy ▾") di layar, lalu pilih akun
lain. Tidak perlu kembali ke menu utama.

### Ubah nama / warna akun
Di menu utama, tahan lama kartu akunnya, lalu pilih "Ubah nama"
atau "Ubah warna".

### Hapus akun
Di menu utama, ketuk tombol **×** di kartu akun, lalu konfirmasi.
Akun dan sesi loginnya ikut terhapus. Tidak ada tombol undo.

### Notifikasi "Muse selesai menjawab"
Tidak perlu diatur apa-apa. Begitu Muse selesai menjawab di akun
mana pun, muncul notifikasi: judulnya nama akun (misal "Dhy"),
isinya cuplikan awal jawabannya. Kalau cuplikan tidak ketemu,
isinya "Muse selesai menjawab".

- Notifikasi cuma muncul kalau sesi akun itu **tidak sedang dibuka**
  — kalau kamu sedang melihat jawabannya langsung, tidak ada notif.
- Ketuk notifikasi untuk membuka sesi akun itu.
- Akun yang dibisukan tetap menghitung statistik, tapi tidak
  memunculkan notifikasi.

Jujur saja: deteksi "selesai"-nya menebak dari pertumbuhan teks
halaman + tombol Stop di halaman muse.ai (tombol itu cuma ada
selama Muse masih menjawab). Kalau Muse mengubah tampilan
halamannya, deteksi bisa gagal dan notif tidak muncul. Aplikasi
tetap jalan normal.

## Kenapa login-nya tidak ketuker

Di iOS, satu aplikasi biasa cuma punya satu tempat simpan cookie.
Kalau dua akun dibuka dalam satu tempat, login akun kedua menimpa
yang pertama.

Aplikasi ini memisah tempat simpanannya: tiap akun punya
`WKWebsiteDataStore` persisten sendiri (dengan identifier UUID
yang disimpan bersama akun) + `WKProcessPool` sendiri, jadi cookie,
cache, dan localStorage masing-masing akun tidak saling sentuh.
Itulah kenapa satu akun bisa tetap login walau akun lain dibuka.

## Batasan (jujur)

- **Maksimal 10 akun.** Slot ditentukan dari awal; kalau butuh
  lebih, slotnya harus ditambah di code.
- **Minimal iOS 17.** API data store persisten per akun
  (`WKWebsiteDataStore(forIdentifier:)`) baru ada di iOS 17.
- **Makan RAM.** Tiap akun yang terbuka menyimpan WebView-nya
  sendiri supaya sesi tetap hidup saat pindah akun.
- **Ini pembungkus web muse.ai, bukan aplikasi resmi Muse.**
  Kalau Muse mengubah sistem loginnya, sesi bisa ke-logout dan
  harus login ulang.
- **Notifikasi saat aplikasi ditutup total / di-background lama
  terbatas.** Berbeda dengan Android yang memakai proses
  terpisah per akun, iOS menghentikan JavaScript WebView saat
  aplikasi lama di-background atau dimatikan sistem — deteksi
  "selesai menjawab" jalan penuh selama aplikasi dibuka (di
  dashboard atau di sesi akun lain). Kalau aplikasi ditutup total,
  tidak ada yang mengawasi jawaban.
- **Download file yang sangat besar bisa lambat.** File yang
  di-download lewat lampiran chat dikirim lewat memori dulu
  (base64), jadi file ratusan MB bisa terasa lambat.
- **Enter kirim pesan itu best-effort.** Kalau muse.ai mengubah
  tombol kirimnya, fitur ini perlu disesuaikan lagi.
- **Notifikasi juga best-effort.** Deteksinya mengawasi
  pertumbuhan teks + tombol Stop di halaman muse.ai; kalau
  tampilan halaman berubah, notif bisa tidak muncul.
- **Belum teruji di iPhone nyata.** Build v0.1 baru terverifikasi
  lolos kompilasi dan IPA terbentuk di GitHub Actions. Perilaku
  di perangkat nyata (login, notifikasi, badge, download,
  sideload) masih harus diuji langsung di iPhone.

## Buat yang mau ngoprek

Build otomatis jalan di GitHub Actions setiap push ke `main`
(workflow `Build Muse Multi-Account IPA (iOS)`). Hasilnya IPA
unsigned yang dipublikasikan ke Release v0.1.

Mau build sendiri:

1. Clone repo ini.
2. Buka `MuseMultiAccount.xcodeproj` di Xcode (butuh macOS +
   Xcode 15+).
3. Pilih iPhone / simulator sebagai target, tekan Run.
4. Build release unsigned dari terminal (seperti CI):
   `xcodebuild -project MuseMultiAccount.xcodeproj -scheme MuseMultiAccount -sdk iphoneos -configuration Release CODE_SIGNING_ALLOWED=NO build`,
   lalu kemas `.app` hasil build ke dalam folder `Payload/` dan
   zip menjadi `.ipa`.

Struktur proyek:

| File | Isinya |
| --- | --- |
| `MuseMultiAccount/MuseMultiAccountApp.swift` | Entry point SwiftUI + delegate notifikasi |
| `MuseMultiAccount/Models.swift` | Akun, dashboard, badge, notifikasi, cek update, AppState |
| `MuseMultiAccount/SessionManager.swift` | WKWebView per akun, data store per akun, download |
| `MuseMultiAccount/SessionView.swift` | Tampilan sesi + tombol pill yang bisa di-drag |
| `MuseMultiAccount/DashboardView.swift` | Menu utama / dashboard |
| `MuseMultiAccount/JavaScript.swift` | 3 script JS dari Android (Enter, deteksi selesai, download blob) |
| `.github/workflows/build-ipa.yml` | Build IPA unsigned di GitHub Actions |

## Yang berubah di tiap versi

- **v0.1** — Rilis pertama iOS: port fitur Android v0.22
  (dashboard, 10 akun terpisah, pill pindah akun bisa di-drag,
  Enter = baris baru, notifikasi selesai menjawab, badge,
  cek update, download file apa pun). IPA unsigned (sideload).
