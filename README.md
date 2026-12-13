# iFintract Android

**1.5.1 RC 1** memperbarui privasi saldo, navigasi, formulir dan pemuatan aset. Baca [audit per layar dan status verifikasi Android](docs/UI_AUDIT_1.5.1.md). Kandidat ini berisi kode sumber. APK distribusi masih memerlukan signing privat dan pengujian perangkat.
Panduan GitHub Actions dan distribusi Android tersedia di [CI/CD GitHub](docs/GITHUB_CI.md).

v1.5.0 menghubungkan chatbot Tebby langsung ke [agent-service Cloudflare proyek web](docs/CHATBOT_AGENT_SERVICE.md) di `https://akunkeuangan-finance-agent.bloksbgt.workers.dev`. Layout percakapan, riwayat server, persetujuan perubahan, PDF/foto dan dikte mengikuti chatbot React dengan warna Android yang sudah ada. Gateway lama dan pengaturan router per perangkat tidak dipakai lagi.

Aplikasi mobile aktif ada di **`flutter_app/`**. Mulai dari [panduan Flutter](flutter_app/README.md). Folder hasil lokal `dist/` diabaikan Git.

Backend default `https://dev-ifintrack.rafaelvito.online`. Build chatbot memakai `AGENT_HOST` dengan prefix `/__akun/agent`, bukan `AI_GATEWAY_HOST` atau URL provider `/v1`. Model dan key dikelola oleh agent-service milik proyek web; APK tidak menyimpan key provider. `ai_gateway/` dan panduan versi lama disimpan sebagai riwayat, tanpa dipanggil aplikasi atau pipeline Android aktif.

Hasil audit UI, komentar, migrasi API, pengujian dan batas verifikasi ada di [laporan 3 November 2026](docs/ANTISLOP_AUDIT_2026-11-03.md).

Folder `app/` di root menyimpan wrapper WebView terdahulu. Petunjuk di bawah merupakan dokumentasi wrapper tersebut.

---

# Akun Keuangan untuk Android

Aplikasi Android native (Java) yang membungkus UI resmi `akunkeuangan-web-gui`
dengan Android WebView. Dengan memakai UI yang sama, endpoint, payload, login,
header khusus Daily Schedule, dan fitur bisnis tidak diduplikasi atau berubah
perilakunya. Browser Android berbicara ke server UI; `serve.js` meneruskan API
ke backend seperti pada web.

## Kebutuhan

- Android Studio (disarankan Ladybug atau lebih baru), JDK 17+, Android SDK 35.
- Komputer/server dan ponsel pada jaringan yang saling dapat dijangkau.
- Web UI aktif di komputer/server dengan `node serve.js --host 0.0.0.0 --port 3000`.
- Izinkan koneksi masuk port 3000 di firewall server. Alamat `localhost` di
  aplikasi berarti ponsel itu sendiri, bukan komputer yang menjalankan UI.

## Build APK

1. Buka direktori ini di Android Studio dan tunggu Gradle Sync.
2. Jalankan `app` pada emulator/perangkat atau pilih **Build > Build APK(s)**.
3. APK debug berada di `app/build/outputs/apk/debug/app-debug.apk`.

Alternatif dengan Android SDK dan Gradle terpasang:

```bash
gradle --no-daemon assembleDebug
```

## Penggunaan

1. Jalankan `serve.js` pada server yang dapat diakses ponsel.
2. Buka aplikasi dan masukkan alamat server UI, misalnya
   `http://192.168.100.10:3000` (ganti dengan IP LAN komputer yang sebenarnya).
3. Masuk seperti pada web. Host API akun dan Daily Schedule diatur dari UI web.

Alamat UI disimpan di preferensi privat aplikasi. Token dan data login disimpan
oleh UI yang sama di WebView storage, bukan hard-coded ke APK. Tombol toolbar
menyediakan kembali, muat ulang, dan ganti server. Pemilih file Android dipakai
untuk upload; unduhan diserahkan ke Download Manager.

## Fitur web yang tersedia di dalam aplikasi

Dashboard, report, akun keuangan, kategori, transaksi, integrasi, Daily
Schedule (termasuk Trigger/Force run/Repeat dengan konfirmasi UI), audit trail,
upload file, manajemen user, dokumentasi API, pengaturan sesi/host/tema,
log request, dan AI sesuai konfigurasi gateway AI server.

Daily Schedule tetap memakai server, header user/roles/filter dan satu
`_business_service` yang sama dengan web. Aksi tulis Daily Schedule memerlukan
konfirmasi di UI; jangan menguji aksi terhadap server produksi tanpa otorisasi.

## Jaringan dan keamanan

- Aplikasi perlu internet/jaringan LAN dan `serve.js` harus bind ke `0.0.0.0`.
- HTTP diizinkan untuk mendukung deployment LAN saat ini. Untuk pemakaian lintas
  jaringan, gunakan HTTPS dengan sertifikat tepercaya dan VPN; hindari port
  server dibuka langsung ke internet.
- Sertifikat HTTPS yang tidak valid selalu ditolak.
- JavaScript aktif hanya di WebView UI resmi; tidak ada JavaScript bridge,
  kredensial API yang dibundel, atau bypass validasi sertifikat.
- File picker mengirim file yang dipilih pengguna. WebView menolak navigasi
  halaman ke origin berbeda; link eksternal dibuka di aplikasi browser.

## Batasan

Aplikasi ini sengaja memerlukan server UI aktif agar gateway proxy dan gateway
AI tidak perlu dibangun ulang atau diberi secret di APK. Ini bukan aplikasi
offline/standalone. Tidak ada aksi POST backend otomatis saat aplikasi dibuka.

## Dokumentasi v1.4.0

Mulai dari docs/SOURCE_CODE.md untuk peta source, docs/ENVIRONMENT_WINDOWS.md untuk SDK Windows dan environment, docs/DIAGNOSTICS_PRIVACY.md untuk izin tampilan teknis, docs/CHAT_PRIVACY.md untuk kontrak chatbot, docs/UI_PERFORMANCE_AUDIT.md untuk audit UI, dan docs/GOOGLE_PLAY.md untuk persiapan rilis. Kebijakan privasi masih berupa draft di docs/PRIVACY_POLICY_DRAFT.md sampai URL dan identitas pengelola diisi.

Kandidat Play v1.4.0 memakai package com.vito.ifintract.basic; sesuaikan pilihan listing sebelum rilis pertama. SDK Windows telah dikonfigurasi di android/local.properties. Kandidat AAB default gateway AI kosong sampai domain produksi HTTPS diisi. APK lokal memiliki konfigurasi LAN untuk percobaan dan bukan artefak produksi Play.

## GitLab CI/CD Android

Pipeline tersedia di .gitlab-ci.yml. Panduan runner, upload source, variabel signing dan artifact release ada di [docs/GITLAB_CI.md](docs/GITLAB_CI.md). CI menjalankan pemeriksaan otomatis; build release diaktifkan manual pada ref protected. Tidak ada auto-publish Google Play.
