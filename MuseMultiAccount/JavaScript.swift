// Muse Multi-Account — iOS
// Tiga script JS yang sama dengan Android v0.22 (MuseActivity.kt),
// diadaptasi ke WKWebView: JavascriptInterface Android diganti
// window.webkit.messageHandlers.* (WKScriptMessageHandler).
// Logika deteksi TIDAK diubah — hanya jalur bridge-nya.

import Foundation

enum MuseJavaScript {

    // MARK: Enter = baris baru (bukan kirim pesan)
    // Disuntik sekali per dokumen; listener menempel di document
    // jadi tetap jalan walau muse.ai pindah halaman ala SPA.
    static let enterNewline = #"""
        (function() {
          if (window.__museEnterNewline) return;
          window.__museEnterNewline = true;
          function isComposer(el) {
            if (!el) return false;
            var tag = (el.tagName || '').toLowerCase();
            if (tag === 'textarea') return true;
            if (el.isContentEditable) return true;
            return false;
          }
          function insertNewline(el) {
            try {
              if (document.execCommand('insertText', false, '\n')) return;
            } catch (e) {}
            if (typeof el.selectionStart === 'number') {
              var s = el.selectionStart, e2 = el.selectionEnd;
              el.setRangeText('\n', s, e2, 'end');
              el.dispatchEvent(new Event('input', {bubbles:true}));
            }
          }
          document.addEventListener('keydown', function(e) {
            if (e.key !== 'Enter' || e.shiftKey || e.ctrlKey || e.metaKey || e.altKey) return;
            if (!isComposer(e.target)) return;
            e.preventDefault();
            e.stopPropagation();
            insertNewline(e.target);
          }, true);
        })();
        """#

    // MARK: Deteksi "Muse selesai menjawab" (v0.17 Android)
    // Sinyal utama: pertumbuhan teks halaman (<main>/body).
    // Saat Muse menjawab, teks tumbuh terus; saat berhenti tumbuh
    // ~3 detik (2x cek 1,5 detik), jawaban dianggap selesai.
    // Tombol Stop tetap dipakai sebagai sinyal tambahan: kalau
    // tombol Stop pernah terlihat lalu hilang, notif langsung
    // dikirim tanpa menunggu stabilisasi. Best-effort: kalau
    // muse.ai mengubah tampilannya, deteksi bisa gagal.
    static let notify = #"""
        (function() {
          if (window.__museNotifyBridge) return;
          window.__museNotifyBridge = true;
          var generating = false;
          var stopSeen = false;
          var lastLen = 0;
          var stableChecks = 0;
          var growthChecks = 0;
          var initialized = false;
          var lastRun = 0;
          var startedNotified = false;
          function notifyStarted() {
            if (startedNotified) return;
            startedNotified = true;
            try { window.webkit.messageHandlers.MuseNotifyBridge.postMessage({type: "started"}); } catch (e) {}
          }
          function rootEl() {
            try { return document.querySelector('main') || document.body; }
            catch (e) { return document.body; }
          }
          function rootTextLen() {
            try {
              var r = rootEl();
              var t = r ? (r.innerText || '') : '';
              return t.length;
            } catch (e) { return 0; }
          }
          function stopPresent() {
            var sels = [
              '[aria-label*="Stop" i]',
              '[aria-label*="Berhenti" i]',
              '[aria-label*="Hentikan" i]',
              '[title*="Stop" i]',
              '[title*="Berhenti" i]',
              '[title*="Hentikan" i]'
            ];
            for (var i = 0; i < sels.length; i++) {
              try { if (document.querySelector(sels[i])) return true; } catch (e) {}
            }
            var els = document.querySelectorAll('button, [role="button"]');
            for (var j = 0; j < els.length; j++) {
              var t = (els[j].innerText || '').trim().toLowerCase();
              if (t === 'stop' || t === 'berhenti' || t === 'hentikan' ||
                  t === 'stop generating' || t === 'batalkan') return true;
            }
            return false;
          }
          function lastReplyText() {
            var sels = [
              '[data-message-author-role="assistant"]',
              '[data-role="assistant"]',
              '[class*="assistant"]'
            ];
            for (var i = 0; i < sels.length; i++) {
              var els = document.querySelectorAll(sels[i]);
              for (var j = els.length - 1; j >= 0; j--) {
                var t = (els[j].innerText || '').replace(/\s+/g, ' ').trim();
                if (t.length > 10) return t;
              }
            }
            return '';
          }
          function finish() {
            generating = false;
            stopSeen = false;
            stableChecks = 0;
            growthChecks = 0;
            lastLen = 0;
            startedNotified = false;
            try { window.webkit.messageHandlers.MuseNotifyBridge.postMessage({type: "finished", snippet: lastReplyText().slice(0, 140)}); } catch (e) {}
          }
          function check() {
            var stop = stopPresent();
            var len = rootTextLen();
            if (!initialized) {
              initialized = true;
              lastLen = len;
              if (stop) { stopSeen = true; generating = true; }
              return;
            }
            if (stop) {
              stopSeen = true;
              generating = true;
              stableChecks = 0;
              growthChecks = 0;
              lastLen = len;
              notifyStarted();
              return;
            }
            if (generating && stopSeen) { finish(); return; }
            var growth = len - lastLen;
            if (growth > 0) {
              lastLen = len;
              stableChecks = 0;
              if (growth > 20) {
                growthChecks++;
                if (growthChecks >= 2) {
                  generating = true;
                  notifyStarted();
                }
              }
              return;
            }
            if (growth < 0) { lastLen = len; stableChecks = 0; return; }
            if (generating) {
              stableChecks++;
              if (stableChecks >= 2) finish();
            } else {
              growthChecks = 0;
            }
          }
          function checkThrottled() {
            var now = Date.now();
            if (now - lastRun < 500) return;
            lastRun = now;
            check();
          }
          new MutationObserver(checkThrottled).observe(document.body, {
            childList: true, subtree: true, characterData: true
          });
          setInterval(check, 1500);
        })();
        """#

    // MARK: Download file apa pun, termasuk blob:/data:
    // Link blob: ditangkap saat diklik, isinya diambil lewat fetch
    // lalu dikirim ke aplikasi sebagai base64. Link http/https biasa
    // TIDAK disentuh script ini — tetap lewat WKDownloadDelegate
    // (lebih hemat memori untuk file besar). Batasan: isi file lewat
    // bridge (base64) — file yang sangat besar (ratusan MB) bisa
    // lambat; link blob: yang sudah dicabut halamannya sebelum
    // fetch jalan juga gagal.
    static let downloadBridge = #"""
        (function() {
          if (window.__museDownloadBridge) return;
          window.__museDownloadBridge = true;
          document.addEventListener('click', function(e) {
            var a = e.target && e.target.closest ? e.target.closest('a') : null;
            if (a) {
              window.__lastAnchor = {
                href: a.getAttribute('href') || '',
                download: a.getAttribute('download') || ''
              };
            }
          }, true);
          document.addEventListener('click', function(e) {
            var a = e.target && e.target.closest ? e.target.closest('a') : null;
            if (!a) return;
            var href = a.getAttribute('href') || '';
            if (href.indexOf('blob:') !== 0) return;
            e.preventDefault();
            e.stopPropagation();
            var filename = a.getAttribute('download') || 'download';
            window.__museFetchAndSend(href, filename);
          }, true);
          window.__museFetchAndSend = function(url, filename) {
            fetch(url, { credentials: 'include' }).then(function(r) {
              if (!r.ok) throw new Error('HTTP ' + r.status);
              return r.blob();
            }).then(function(blob) {
              var reader = new FileReader();
              reader.onloadend = function() {
                var base64 = String(reader.result || '').split(',')[1] || '';
                window.webkit.messageHandlers.MuseDownloadBridge.postMessage({type: "file", base64: base64, filename: filename, mimeType: blob.type || 'application/octet-stream'});
              };
              reader.onerror = function() {
                window.webkit.messageHandlers.MuseDownloadBridge.postMessage({type: "error", message: 'gagal membaca file'});
              };
              reader.readAsDataURL(blob);
            }).catch(function(err) {
              window.webkit.messageHandlers.MuseDownloadBridge.postMessage({type: "error", message: String(err && err.message || err)});
            });
          };
        })();
        """#

    /// Semua script di atas digabung — dipakai untuk injeksi ulang
    /// saat halaman selesai dimuat (navigasi SPA tidak selalu
    /// memicu ulang WKUserScript).
    static let combined: String = enterNewline + "\n" + notify + "\n" + downloadBridge
}
