# iFintract Android 1.5.1 RC 1

Baca [audit per layar](../docs/UI_AUDIT_1.5.1.md) untuk bukti pengujian, perbedaan kedua varian dan prasyarat distribusi. Versi sumber `1.5.1+14` masih memerlukan pengecekan nomor build terhadap riwayat distribusi.

Redesain 2 Desember 2026 mengikuti `stitch_ifintrack_redesain.zip`: tipografi Plus Jakarta Sans lokal, tema krem/hijau dan navy/amber, beranda dengan aksi cepat, kartu kantong serta ringkasan transaksi/laporan baru. Keputusan desain dan bukti pengujian ada di [catatan redesain Stitch](../docs/STITCH_REDESIGN.md).

Pembaruan tampilan menyembunyikan seluruh ID teknis pada detail, dialog, Tebby dan log, termasuk ketika debug aktif. Profil izin dipilih berdasarkan nama. Bukti interaksi dan tes tersedia di [catatan tampilan tanpa ID](../docs/HIDDEN_IDENTIFIERS.md).

Chatbot mengikuti Tebby dari proyek web dan memakai agent-service Cloudflare langsung. Lihat [kontrak, fitur, migrasi dan verifikasi](../docs/CHATBOT_AGENT_SERVICE.md). APK release tidak mengizinkan cleartext HTTP.

Di Pengaturan, hanya akun berizin API Logging yang dapat mengubah alamat server dan layanan Tebby atau mengakses [diagnostik](../docs/DIAGNOSTICS_PRIVACY.md). Model dan key diatur pada deployment agent-service proyek web. Riwayat percakapan tersimpan di server dan memiliki menu ubah nama/hapus.

Source aktif aplikasi ada di folder Flutter ini. Khusus Windows, SDK lokal memakai `../.local-sdk/flutter`, Android SDK Windows sesuai `android/local.properties`. Jalankan `../scripts/configure-windows.ps1` dari folder ini atau `./scripts/configure-windows.ps1` dari root proyek.

Panduan utama: [source code](../docs/SOURCE_CODE.md), [environment dan SDK Windows](../docs/ENVIRONMENT_WINDOWS.md), [audit UI](../docs/UI_PERFORMANCE_AUDIT.md), [diagnostik berdasarkan izin](../docs/DIAGNOSTICS_PRIVACY.md), [privasi chatbot](../docs/CHAT_PRIVACY.md), [Google Play](../docs/GOOGLE_PLAY.md), [draft listing](../docs/STORE_LISTING_DRAFT.md).

Release menggunakan backend HTTPS dan `AGENT_HOST=https://akunkeuangan-finance-agent.bloksbgt.workers.dev`. Agent-service harus mengizinkan backend yang digunakan. Gateway lokal port3001 tidak diperlukan. Petunjuk gateway versi lama di bawah merupakan riwayat pengembangan.
# iFintract — Android / Flutter

Aplikasi memiliki dua flavor yang dapat dipasang bersamaan:

| Flavor | Package release | Nama launcher | Notifikasi bank |
| --- | --- | --- | --- |
| `basic` | `com.vito.ifintract.basic` | iFintract | Tidak ada menu, bridge native, listener atau izin POST_NOTIFICATIONS |
| `notifications` | `com.vito.ifintract` | iFintract Notifikasi | OCTO/BCA, popup pemeriksaan dan antrean draf |

Varian `notifications` mempertahankan package lama agar sesi/drafnya tetap dapat
dipakai saat pembaruan. Varian `basic` memiliki penyimpanan sendiri. Flutter
mengambil `appFlavor` dari argumen `--flavor`; tidak memerlukan dart-define fitur
tambahan. Source native listener dan manifest sensitif hanya berada dalam source
set `notifications`. Ini merupakan pengurangan kemampuan pada varian basic,
bukan penyembunyian atau penonaktifan fitur saat runtime.

Versi 1.3.1 memakai application ID/namespace `com.vito.ifintract` dan nama tampilan
`iFintract` pada launcher, layar aplikasi dan teks notifikasi. Perubahan package
menghasilkan instalasi baru; sesi/draf aplikasi dengan ID lama tidak bermigrasi
otomatis. Nama environment variable build/test dan method-channel internal tetap
kompatibel. Pergantian identitas ini tidak menjamin blokir Play Protect hilang;
fitur pembaca notifikasi tetap memerlukan peninjauan kebijakan distribusi.

Aplikasi mobile untuk akunkeuangan-service-v2, mengikuti referensi IFINTRACK dan Fintrack di `../referensi/`.

## Fitur mobile

Beranda, transaksi, kantong, analitik, kategori, manajemen user, pengaturan, dan Tanya AI sesuai permission akun. Integrasi, Daily Schedule, Audit, Upload File, dan Dokumentasi API telah dihapus dari mobile, termasuk aksi replay settlement dan dependensi file_picker.

Daftar transaksi, kategori, kantong, dan user diambil 25 baris per halaman; pencarian, filter, urutan, dan totalnya dihitung server. Laporan memakai `/api/v1/transaksikeuangan/report`. Bila server belum mendukung parameter tersebut (respons tanpa `pagination`, atau endpoint laporan tidak ada), aplikasi memuat daftar penuh dan menghitungnya di perangkat. Kontraknya ada di `lib/util/list_page.dart` dan `lib/service/report_source.dart`.

Beranda membandingkan bulan berjalan dengan rata-rata tiga bulan sebelumnya dan menampilkan pengeluaran teratas, memakai `/api/v1/transaksikeuangan/overview`; tanpa endpoint itu hitungannya dilakukan di perangkat (`lib/util/overview_model.dart`).

- **Transfer antar kantong** (`/api/v1/transfer`): satu `requestId` per formulir, sehingga mencoba lagi tidak mencatat dua kali. Transfer mengubah saldo, tetapi tidak dihitung sebagai pemasukan atau pengeluaran, dan tidak bisa diedit. Menghapus satu sisi menghapus keduanya.
- **Anggaran** (`/api/v1/budget`): batas mingguan atau bulanan untuk satu kategori atau semua pengeluaran. Izinnya mengikuti transaksi.
- **Catat dengan AI** (`/__akun/agent/quick-entry`): hasil bacaan selalu diperiksa dulu, lalu disimpan satu per satu ke backend. Perlu izin AI Chatbot dan Transaction tingkat Initiate.

Login memakai `/api/v1/user/loginv2`, kemudian memuat `/api/v2/user/fetchAuthorizedPermissionProfiles`. Pemetaan fungsi dan level View / Initiate / Approve sama dengan `akunkeuangan-web-react/src/utils/permissions.js`. Menu mengikuti izin baca; request tulis diperiksa lagi di HTTP client. Izin yang gagal dimuat tidak membuka akses. Backend tetap menjadi otoritas izin.

Respons akun, kategori, transaksi, dan user dinormalisasi dari DTO flat/nested. Lifecycle mengirim `activationType: {identActivationType}`. Update user mempertahankan permission profile terbaru dan tidak mengirim password. Form pembuatan user memakai pilihan nama profil izin yang tersedia; referensi internalnya tetap dikirim melalui API.

## Build dan verifikasi

Flutter 3.29.3, Android SDK, NDK 27.0.12077973, dan JDK 17+.

```sh
flutter pub get
flutter analyze
flutter test
flutter test --flavor basic test/basic_variant_test.dart
flutter build apk --release --flavor basic --split-per-abi
flutter build apk --release --flavor notifications --split-per-abi
```

APK berada di `build/app/outputs/flutter-apk/`. Pilih `arm64-v8a` untuk kebanyakan hape modern, `armeabi-v7a` untuk Android 32-bit, dan `x86_64` untuk BlueStacks x64. Build release memerlukan konfigurasi privat `android/keystore.properties`.

Host bawaan: `https://dev-ifintrack.rafaelvito.online`. Host dapat diganti pada login/pengaturan yang diizinkan, atau saat build. Token dihapus ketika origin backend berubah. Instalasi yang masih memakai default HTTPS lama bermigrasi ke default baru dan perlu login ulang; host kustom dipertahankan.

```sh
flutter build apk --release --flavor basic --split-per-abi --dart-define=API_HOST=https://dev-ifintrack.rafaelvito.online
```

Probe API baca saja (kredensial melalui environment, tidak dicetak):

```sh
IFINTRACK_TEST_HOST=http://alamat-server:9090 IFINTRACK_TEST_USER=nama IFINTRACK_TEST_PASSWORD=rahasia python tool/probe_backend.py
```

## Performa dan layout

- Tab dibuat saat pertama dibuka dan mempertahankan state/posisi scroll saat dikunjungi kembali.
- Request baca bersamaan digabung; cache transaksi/kategori dibatasi enam kantong dan TTL 60 detik. Invalidasi menolak hasil lama yang tiba terlambat.
- Refresh mempertahankan pilihan kantong; cache dan snapshot dibatasi per host/identitas/sesi.
- Penyimpanan dibaca sekali dan penulisan diserialkan agar snapshot tidak saling menimpa.
- Aplikasi dan tes menggunakan Plus Jakarta Sans lokal. Poppins lama tetap ada di repositori dan tidak dikemas. Logo dan latar kartu saldo adalah vektor tanpa gambar dekoratif jaringan. Release menghapus resource/ikon yang tidak dipakai.
- Layout mempertimbangkan safe area, lebar kecil, landscape, nama panjang, nominal besar, dan teks aksesibilitas. Background saldo mengikuti seluruh ukuran kartu.
- Log membatasi payload, menyamarkan credential, dan hanya menyimpan body saat debug aktif. Sesi kedaluwarsa/401 kembali ke login.

## Pengujian

Versi 1.3.0 menambahkan report berdasarkan `referensi/report` dan kotak masuk notifikasi bank.
Laporan mencakup harian, mingguan (Senin–Minggu), bulanan, kuartalan, tahunan,
semua waktu dan rentang tanggal inklusif, beserta rincian kategori, tren dan
rata-rata tiga bulan kalender sebelumnya. Saldo awal/akhir periode dan
tren saldo hanya ditampilkan bila server mengirimnya; arus kas dihitung dari transaksi. Jenis kategori yang valid mengikuti
kontrak laporan web, dan perbedaan jenis transaksi ditandai.

Untuk memakai notifikasi bank, buka **Lainnya → Notifikasi bank**, aktifkan fitur,
dan berikan akses notifikasi melalui pengaturan Android. Android 6+ diperlukan.
Izinkan pengingat IFINTRACK agar draf dapat dibuka
dari notifikasi saat aplikasi berada di belakang. Teks transaksi OCTO, myBCA dan
BCA mobile diproses di perangkat, dengan allowlist package resmi. OTP, login,
promo, transaksi gagal/pending dan notifikasi ringkasan grup diabaikan. Format
bank yang belum dikenali tidak dibuat menjadi transaksi otomatis.

Draf disimpan atomik dengan AES-GCM dan kunci Android Keystore di `noBackupFilesDir`,
terpisah menurut host dan identitas pengguna. Pergantian token tidak menghapus
draf. Logout menonaktifkan penangkapan sampai pengguna yang telah memilih fitur
masuk lagi. Antrean menyimpan maksimal 500 draf tertunda; jika penuh, penangkapan
dijeda dan pengguna diberi peringatan. Riwayat selesai dibatasi 100/30 hari,
dengan identitas deduplikasi sampai 180 hari (maksimal 2.000).

Jika Keystore perangkat rusak, jurnal yang baru dapat memakai kunci acak 256-bit
di direktori privat aplikasi yang tidak ikut backup. Menu menampilkan status
`kunci lokal di penyimpanan privat`. Ini memberi perlindungan lebih rendah daripada
Keystore karena kunci berada bersama aplikasi. Jurnal lama yang tidak dapat
didekripsi tidak ditimpa atau diberi kunci pengganti.

Referensi bank dan identitas notifikasi menekan pengiriman ulang yang pasti;
notifikasi mirip diberi peringatan agar transaksi sah yang berulang tetap bisa
dicatat. Penyimpanan ke server memerlukan persetujuan, rekening/kategori yang
masih dapat diakses, arah kategori yang sesuai, dan izin Initiate transaksi.
Penanda unik disimpan di externalreference dan deskripsi. Request tulis tidak
dicoba ulang otomatis. Jika koneksi gagal sebelum pengiriman, draf bisa dicoba
lagi. Jika respons POST hilang, tombol memeriksa penanda di server dan tidak
mengirim POST kedua saat hasilnya belum pasti. Backend tanpa kontrak idempotensi
tidak bisa menjamin exactly-once pada semua kegagalan jaringan.

Uji antrean Android menggunakan instrumentation `BankQueueInstrumentation` dengan
direktori cache fixture terpisah; tidak menyentuh jurnal bank pengguna. Tes ini
memverifikasi enkripsi, pembukaan ulang, scope pemilik, deduplikasi, dan status
pengiriman yang persisten. Notifikasi bank sebenarnya tetap perlu diuji pada
ponsel yang terpasang aplikasi bank tersebut.

`test/mobile_contract_test.dart` mencakup permission, DTO, lifecycle, penyimpanan, request cache, UTF-8, redaksi log, serta tab/halaman mobile pada lebar 320/360/412/600/800/1024, tema terang/gelap, dan skala teks 1/2. `test/antislop_ui_test.dart` memeriksa kontras, login, pengaturan, validasi gateway dan kontrol kartu melalui keyboard. Data keuangan dalam tes layout adalah fixture buatan. Audit terbaru memakai renderer Flutter Windows; riwayat pemeriksaan BlueStacks ada dalam laporan QA sebelumnya.

Koneksi native langsung ke backend. Gateway AI lokal ada di `../ai_gateway/`, menggunakan provider `https://router-v2.rafaelvito.online/v1` dan alias `iFintrack`. API key hanya disimpan dalam `ai_gateway/.secrets/ai.env`; lihat `../ai_gateway/ai.env.example`. Aplikasi tetap memerlukan backend dan gateway yang terjangkau.


Varian QA menggunakan package terpisah sehingga dapat diuji saat kunci APK lama tidak tersedia:

```sh
IFINTRACK_QA=1 flutter build apk --release --flavor notifications --split-per-abi
```

Preview fixture dapat diregenerasi dengan `flutter test --dart-define=CAPTURE_PREVIEW=true`; hasilnya ada di `build/qa/`. Beri label DATA UJI saat membagikan pratinjau.

