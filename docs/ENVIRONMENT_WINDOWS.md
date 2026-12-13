# Environment dan SDK Windows

Proyek Flutter aktif ada di `flutter_app/`. Folder `app/` di root adalah aplikasi Java lama, bukan sumber APK Flutter saat ini. Semua perintah PowerShell berikut dijalankan dari root proyek.

## SDK

SDK Flutter Windows dipin ke 3.29.3, Dart 3.7, untuk menjaga kesesuaian dengan build sebelumnya. Instalasi lokal proyek berada di `.local-sdk/flutter`; lokasi dan SHA-256 arsip berasal dari manifest resmi `https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json`. SDK, cache dan private key tidak boleh dimasukkan ke version control atau Graphify.

Jalankan `./scripts/configure-windows.ps1`. Bila SDK di lokasi lain, gunakan `-FlutterSdk 'D:/sdks/flutter' -AndroidSdk "$env:LOCALAPPDATA/Android/Sdk"`. Script memvalidasi `flutter.bat` dan `adb.exe`, lalu menulis `flutter_app/android/local.properties` dengan path Windows. Buka `flutter_app/` sebagai proyek Flutter di Android Studio; pilih SDK Flutter Windows yang sama. Android Studio memerlukan plugin Flutter/Dart. Jangan menunjuk `/sdks/flutter` atau `/opt/android-sdk-linux` dari Windows.

Android SDK memerlukan platform API 36, Build Tools 35.0.0 atau lebih baru, Platform Tools, NDK 27.0.12077973 dan Command-line Tools. Gunakan JDK 17 atau 21 melalui Gradle JDK Android Studio. Script memakai JDK21 di `C:/Program Files/Java/jdk-21`; ganti dengan `-Jdk 'LOKASI_JDK_21'` bila berbeda. Wrapper proyek saat ini Gradle8.9 dengan AGP8.7.3 dan Kotlin2.1.0. JBR25 bawaan Android Studio tidak dipilih untuk build ini. Bundle dan kompatibilitas perangkat perlu diperiksa sebelum distribusi Play.

`local.properties` adalah file khusus mesin, bukan source bersama. Build Docker tetap memakai SDK Linux di `/work`; jangan menyalin `local.properties` Windows ke `/work`. Sesudah sinkronisasi source, biarkan SDK container dipertahankan sendiri.

## Nilai yang harus diubah pemilik

| Nilai | Lokasi | Kegunaan |
|---|---|---|
| `API_HOST` | Dart define saat build | Origin HTTPS backend, default deployment `https://dev-ifintrack.rafaelvito.online` |
| `AGENT_HOST` | Dart define atau pengaturan aplikasi | Default `https://akunkeuangan-finance-agent.bloksbgt.workers.dev`, menyediakan `/__akun/agent/*`. Origin HTTPS tanpa path atau key. |
| `IFINTRACK_ALLOW_CLEARTEXT` | Environment Gradle | Default `0` melarang HTTP release. `1` hanya untuk APK lokal/LAN; jangan untuk Play. Debug mengizinkan HTTP. |
| `IFINTRACK_QA` | Environment Gradle | `1` membuat package QA; default `0` untuk paket normal |
| Model dan key AI | Deployment `akunkeuangan-web-react/agent-service` | Konfigurasi server web yang sama; tidak ada pengaturan provider per perangkat atau key dalam APK |
| `AGENT_ALLOWED_BACKENDS` | Deployment agent-service | Daftar origin backend yang boleh dibaca server; harus mencakup `API_HOST` aplikasi |
| Signing upload | `flutter_app/android/keystore.properties` | `storeFile`, `storePassword`, `keyAlias`, `keyPassword`; file/keystore privat dan backup terpisah |

Jangan memakai API key router sebagai token login backend. Sesudah persetujuan konteks, aplikasi mengirim token login ke agent-service melalui header Bearer untuk memverifikasi sesi. Password dan token login tidak menjadi prompt. Config publik diperiksa tanpa token.

## Menjalankan lokal

Setelah konfigurasi SDK, jalankan `cd flutter_app`, lalu `../.local-sdk/flutter/bin/flutter.bat run --flavor basic`. Backend dan agent-service memakai default HTTPS publik. Tidak perlu menjalankan gateway lokal atau port3001.

Untuk mengganti server, gunakan `--dart-define=API_HOST=https://BACKEND_ANDA --dart-define=AGENT_HOST=https://AGENT_ANDA`. Agent-service harus mengizinkan backend itu. Alamat LAN backend tidak dapat dijangkau Worker publik tanpa jalur jaringan yang sesuai. Release normal tetap menggunakan `IFINTRACK_ALLOW_CLEARTEXT=0`.

## Bundle Google Play

Jalankan `./scripts/build-play.ps1 -Flavor basic -ApiHost 'https://dev-ifintrack.rafaelvito.online'`. `-AgentHost` opsional jika agent-service berbeda dari default. Script menolak HTTP, package QA dan signing yang belum disiapkan. Bundle ada di `flutter_app/build/app/outputs/bundle/basicRelease/`. `notifications` menghasilkan bundle terpisah untuk `com.vito.ifintract` dan harus melalui penilaian izin sensitif tambahan.

Plugin Flutter versi ini juga menggunakan platform Android34/35 dan BuildTools34. Keduanya dipasang sebagai kompatibilitas build; aplikasi tetap compile/target36. SDKManager dapat memasangnya bersama platform36, BuildTools35 dan NDK27.

Build debug/native Flutter memerlukan CMake3.22.1 selain NDK. Komponen ini dipasang lewat SDK Manager; bila clone di mesin lain, pilih CMake3.22.1 pada SDKTools sebelum build.

Script build-play.ps1 menyediakan -BuildNumber(default5000) untuk bundle final; pilih nomor yang lebih tinggi daripada APK/Playyang sudah didistribusikan. Build debug Windows telah diuji berhasil pada mesin ini; contoh perintah lokal di atas dapat dipakai AndroidStudio/terminal.
