# Persiapan Google Play

Diperiksa 29 Oktober 2026. Ini persiapan teknis dan daftar pekerjaan pemilik, bukan pernyataan bahwa aplikasi telah disetujui Google. Tidak ada upload/publikasi dilakukan.

## Konfigurasi source

- Target dan compile SDK 36 mengikuti [syarat target API Google Play](https://developer.android.com/google/play/requirements/target-sdk). SDK API35 dari build sebelumnya tidak cukup untuk pengajuan baru saat ini.
- Release memerlukan upload key privat. Build berhenti bila konfigurasi signing tidak ada; tidak lagi jatuh diam-diam ke debug key.
- Release default melarang cleartext HTTP. Gunakan gateway HTTPS publik dengan TLS valid dan backend HTTPS. Script `scripts/build-play.ps1` memvalidasi kedua origin.
- Backup dan transfer data aplikasi dinonaktifkan melalui manifest/rules, untuk menghindari pemindahan session private dan antrean bank.
- Basic: `com.vito.ifintract.basic`, label `iFintract`, tanpa listener notifikasi. Notifications: `com.vito.ifintract`, label `iFintract Notifikasi`. Package berbeda berarti listing dan data lokal terpisah; tetapkan package listing final sebelum rilis pertama karena package tidak dapat diubah sesudah publikasi.
- Gunakan Android App Bundle dan Play App Signing; jangan unggah APK split ABI sebagai rilis Play baru. Lihat [Android App Bundle](https://developer.android.com/guide/app-bundle).

## Blokir yang masih perlu diselesaikan

1. Gateway HTTPS produksi belum ditentukan/diterapkan. Default gateway sengaja kosong; jangan menjadikan IP LAN atau router `/v1` sebagai gateway aplikasi. Tetapkan domain nyata, reverse proxy TLS, perlindungan akses/rate limit, monitoring dan kebijakan retensi server.
2. Publikasikan kebijakan privasi final di URL HTTPS publik, dengan nama pengelola dan kontak yang nyata. Draft ada di `PRIVACY_POLICY_DRAFT.md` dan harus disesuaikan praktik operasi.
3. Aplikasi memiliki pengelolaan user. Bila pengguna dapat membuat akun, [aturan User Data](https://support.google.com/googleplay/android-developer/answer/10144311) mensyaratkan penghapusan akun/data dari aplikasi dan tautan web. API delete user yang lama tidak menjamin penghapusan seluruh data terkait. Implementasikan alur backend/retensi yang benar dan URL penghapusan sebelum mengklaim terpenuhi.
4. Lengkapi Data safety sesuai data yang benar-benar diterima backend/gateway/provider: email/identitas login, data rekening/transaksi, prompt chat dan konteks AI; tambahkan data notifikasi bank hanya untuk varian notifications. Review definisi pengumpulan/berbagi, retensi dan penghapusan di [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469).
5. Lengkapi Financial features declaration secara jujur untuk pencatatan/pengelolaan keuangan. Aplikasi tidak boleh diklaim bank/lending/investment service bila tidak menyediakan layanan tersebut. Lihat [kebijakan financial services](https://support.google.com/googleplay/android-developer/answer/9876821).
6. Siapkan reviewer account yang dapat mengakses fitur sesuai izin, instruksi login, screenshot nyata, ikon 512px, feature graphic, deskripsi Indonesia, kategori, rating konten, target audiens, informasi iklan (sesuai implementasi), kontak dukungan dan website.
7. Jalankan internal testing/pre-launch report pada device nyata dan Android16/API36, teks besar, offline, sesi kedaluwarsa, account deletion dan no-log role. Validasi kompatibilitas 16KB page size untuk seluruh library native dari AAB akhir. Pemeriksaan versi APK lama tidak membuktikan bundle baru sudah lolos. Lihat [16KB page sizes](https://developer.android.com/guide/practices/page-sizes).
8. Untuk notifications, jelaskan akses notifikasi bank sebelum pengguna menuju pengaturan sistem, batasi paket bank, jangan ambil OTP/SMS/promosi, dan lengkapi disclosure/consent serta alasan data. [Play Protect](https://developers.google.com/android/play-protect/warning-dev-guidance) dapat memblokir aplikasi sideload yang meminta akses sensitif. Mengganti nama paket tidak menjamin lolos. Basic menjadi varian dengan kebutuhan izin lebih sedikit, tetapi tetap memerlukan review lengkap.

Pemilik harus memverifikasi identitas developer, Play App Signing/upload key, serta persyaratan testing akun developer sesuai yang ditampilkan Play Console untuk akunnya. Jangan mencantumkan tanggal rilis sampai review selesai.

## Version code dan pemasangan dari APK lokal

APK split ABI lama memakai versionCode1000/2000/4000 + nomorbuild, sedangkan AAB kandidat memakai nomorbuild9. Karena itu AAB kandidat ini belum dapat dipakai memperbarui sideload dengan kode lebih tinggi. Sebelum rilis Play final, pilih nomorbuild yang lebih besar daripada seluruh kode yang sudah didistribusikan (misalnya5000 untuk melewatiAPK4009), gunakan --build-number pada buildAAB, dan pertahankan kenaikannya pada rilis berikutnya. Verifikasi versionCode listing di PlayConsole; jangan menghapus data pengguna sekadar untuk mengatasi downgrade. Label candidate pada bundle mengingatkan bahwa endpointproduksi, versioncodefinal, dan kelengkapan kebijakan masih perlu difinalkan.
