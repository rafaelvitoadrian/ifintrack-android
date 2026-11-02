# Environment dan SDK Windows

Proyek Flutter aktif ada di `flutter_app/`. Folder `app/` di root adalah aplikasi Java lama, bukan sumber APK Flutter saat ini. Semua perintah PowerShell berikut dijalankan dari root proyek.

## SDK

SDK Flutter Windows dipin ke 3.29.3, Dart 3.7, untuk menjaga kesesuaian dengan build sebelumnya. Instalasi lokal proyek berada di `.local-sdk/flutter`; lokasi dan SHA-256 arsip berasal dari manifest resmi `https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json`. SDK, cache dan private key tidak boleh dimasukkan ke version control atau Graphify.

Jalankan `./scripts/configure-windows.ps1`. Bila SDK di lokasi lain, gunakan `-FlutterSdk 'D:/sdks/flutter' -AndroidSdk "$env:LOCALAPPDATA/Android/Sdk"`. Script memvalidasi `flutter.bat` dan `adb.exe`, lalu menulis `flutter_app/android/local.properties` dengan path Windows. Buka `flutter_app/` sebagai proyek Flutter di Android Studio; pilih SDK Flutter Windows yang sama. Android Studio memerlukan plugin Flutter/Dart. Jangan menunjuk `/sdks/flutter` atau `/opt/android-sdk-linux` dari Windows.

Android SDK memerlukan platform API 36, Build Tools 35.0.0 atau lebih baru, Platform Tools, NDK 27.0.12077973 dan Command-line Tools. Gunakan JDK 17 atau 21 melalui Gradle JDK Android Studio. Script memakai JDK21 di `C:/Program Files/Java/jdk-21`; ganti dengan `-Jdk 'LOKASI_JDK_21'` bila berbeda. JBR25 bawaan Android Studio terbaru tidak dipilih untuk Gradle8.12. AGP proyek 8.7.3 memberi warning bahwa API36 lebih baru dari target SDK yang diuji AGP; bundle/tes harus divalidasi dan toolchain diperbarui sebelum produksi jika warning mengungkap incompatibility.

`local.properties` adalah file khusus mesin, bukan source bersama. Build Docker tetap memakai SDK Linux di `/work`; jangan menyalin `local.properties` Windows ke `/work`. Sesudah sinkronisasi source, biarkan SDK container dipertahankan sendiri.

## Nilai yang harus diubah pemilik

| Nilai | Lokasi | Kegunaan |
|---|---|---|
| `API_HOST` | Dart define saat build | Origin HTTPS backend, default deployment `https://api-fintrack.rafaelvito.online` |
| `AI_GATEWAY_HOST` | Dart define atau pengaturan aplikasi | Origin gateway aplikasi yang menyediakan `/__akun/ai/*`, wajib HTTPS untuk Play. Bukan URL router provider `/v1`. Default kosong karena belum ada deployment HTTPS gateway yang terverifikasi. |
| `IFINTRACK_ALLOW_CLEARTEXT` | Environment Gradle | Default `0` melarang HTTP release. `1` hanya untuk APK lokal/LAN; jangan untuk Play. Debug mengizinkan HTTP. |
| `IFINTRACK_QA` | Environment Gradle | `1` membuat package QA; default `0` untuk paket normal |
| `ai.ninerouter.base-url` | `ai_gateway/.secrets/ai.env` | Endpoint router AI provider |
| `ai.ninerouter.api-key` | File privat yang sama | Rahasia provider; tidak boleh masuk Dart define, APK, Markdown, asset atau screenshot |
| `ai.ninerouter.model` | File privat yang sama | Alias model provider yang memang tersedia, saat ini `iFintrack` |
| `AKUN_BACKEND_ALLOWLIST` | Environment proses Node gateway | Daftar origin backend yang secara eksplisit diizinkan, dipisah koma; menggantikan default |
| `AKUN_AI_BIND`, `AKUN_AI_PORT` | Environment proses Node gateway | Host dan port layanan gateway; reverse proxy TLS diperlukan untuk publik |
| Signing upload | `flutter_app/android/keystore.properties` | `storeFile`, `storePassword`, `keyAlias`, `keyPassword`; file/keystore privat dan backup terpisah |

Jangan memakai API key router sebagai token login backend. Aplikasi mengirim token login ke gateway aplikasi untuk membaca data yang diizinkan backend. Gateway mengirim proyeksi konteks ke router AI; password dan token login tidak menjadi prompt.

## Menjalankan lokal

Setelah konfigurasi SDK, jalankan `cd flutter_app`, lalu `../.local-sdk/flutter/bin/flutter.bat run --flavor basic --dart-define=API_HOST=http://192.168.100.210:9090 --dart-define=AI_GATEWAY_HOST=http://192.168.100.210:3001`. Perbaiki path Flutter sesuai folder kerja Anda. Untuk emulator Android bawaan, host PC dapat dijangkau sebagai `10.0.2.2`; gateway perlu mengizinkan origin backend yang dipakai, dan gateway host berbeda dari backend host.

Build release lokal yang memerlukan HTTP harus menyetel `$env:IFINTRACK_ALLOW_CLEARTEXT='1'` dan define kedua host di atas. Hapus environment itu atau set `0` sebelum bundle Play. Server Node dimulai dengan `cd ai_gateway; npm ci; npm start`. Konfigurasi 9router hanya dibaca ketika proses gateway dimulai.

## Bundle Google Play

Jalankan `./scripts/build-play.ps1 -Flavor basic -ApiHost 'https://BACKEND_ANDA' -AiGatewayHost 'https://GATEWAY_ANDA'`. Ganti keduanya dengan endpoint nyata yang Anda kelola. Script menolak HTTP, package QA dan signing yang belum disiapkan. Bundle ada di `flutter_app/build/app/outputs/bundle/basicRelease/`. `notifications` menghasilkan bundle terpisah untuk `com.vito.ifintract` dan harus melalui penilaian izin sensitif tambahan.

Plugin Flutter versi ini juga menggunakan platform Android34/35 dan BuildTools34. Keduanya dipasang sebagai kompatibilitas build; aplikasi tetap compile/target36. SDKManager dapat memasangnya bersama platform36, BuildTools35 dan NDK27.

Build debug/native Flutter memerlukan CMake3.22.1 selain NDK. Komponen ini dipasang lewat SDK Manager; bila clone di mesin lain, pilih CMake3.22.1 pada SDKTools sebelum build.

Script build-play.ps1 menyediakan -BuildNumber(default5000) untuk bundle final; pilih nomor yang lebih tinggi daripada APK/Playyang sudah didistribusikan. Build debug Windows telah diuji berhasil pada mesin ini; contoh perintah lokal di atas dapat dipakai AndroidStudio/terminal.
