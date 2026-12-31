# iFintrack untuk iOS

- Minimal iOS 18, untuk iPhone dan iPad.
- Workflow **iOS CI** membuat `iFintrack-iOS-unsigned.ipa`, menjalankan tes native, lalu membuka aplikasi di simulator iPhone. Jalankan manual lewat **Actions → iOS CI**. Pada tag `v*`, file itu juga masuk ke GitHub Release.
- Backend dan Tebby memakai alamat yang sama dengan rilis Android.

## Memasang

IPA ini belum ditandatangani, jadi iPhone tidak bisa memasangnya langsung. Pilihannya:

1. **Sideloadly atau AltStore** di komputer, dengan Apple ID gratis. Aplikasi harus dipasang ulang setiap 7 hari.
2. **Akun Apple Developer** (berbayar) untuk TestFlight dan App Store. Buka `flutter_app/ios/Runner.xcworkspace` di Xcode, pilih tim pada **Signing & Capabilities**, lalu buat arsip.

## Perbedaan dengan Android

- Tidak ada draf dari notifikasi bank, karena iOS tidak mengizinkan aplikasi membaca notifikasi aplikasi lain.
- Dikte ke Tebby memakai tombol mikrofon di keyboard iOS.
- Sesi login tersimpan di Keychain dan tidak ikut pindah ke iPhone lain.
