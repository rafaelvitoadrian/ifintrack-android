# iFintract Android 1.5.1 RC 1

**Keputusan per 13 Desember 2026** — Kode sumber dapat ditinjau dan diuji. Distribusi ke pengguna masih tertahan. Kedua build APK release berhenti saat Gradle memeriksa konfigurasi signing privat. APK debug hanya digunakan untuk verifikasi lokal.

Basis GitHub `main` pada `643d98f`. Pemeriksaan mencakup aplikasi aktif di `flutter_app/`. Wrapper Java dan gateway historis berada di luar alur UI. Semua data interaksi dan gambar pratinjau berasal dari fixture. Tidak ada akses ke rekening nyata.

## Tinjauan per layar

Tabel mencatat temuan dari pembacaan kode, render dan pemeriksaan akhir dengan no-ai-design-slop. Kolom terakhir membedakan apa yang diuji dari apa yang hanya ditinjau di kode. Cakupan per layar berbeda.

| Layar atau alur | Temuan dan keputusan | Bukti atau batas |
|---|---|---|
| Pembuka dan pemuatan izin | Logo lokal dan satu indikator sudah memadai. Pesan gagal memuat izin kini bisa digulir agar tombol masuk kembali tetap terjangkau. | Tinjauan kode BootGate dan AccessGate. |
| Masuk | Teks pendamping bersaing dengan formulir pada ruang sempit. Ringkas saat perlu, arahkan keyboard ke kolom berikutnya dan saring pesan gagal. | Validasi, fokus, tema, teks besar dan ukuran ponsel serta tablet. |
| Navigasi dan menu samping | Judul berulang, aksi kembali dan kondisi izin kosong mengganggu orientasi. Gunakan satu judul, kembalikan pengguna ke tab asal dari subhalaman, tampilkan navigasi samping pada layar lebar dan cukup tinggi. | Kunjungi lima tab, buka subhalaman, kembali dan uji keluar tanpa akses fitur. |
| Beranda | Tombol catat ganda menutupi isi. Pertahankan Catat kas di kartu saldo dan hitung ringkasan saat data dimuat. Simpan paling banyak empat transaksi terbaru untuk pratinjau. | Buka editor, ketuk nominal cepat, pindah ke Kantong dan Analisis. |
| Pemilih kantong | Saldo terlihat kembali ketika berpindah. Terapkan pilihan privasi sesi, pertahankan nomor rekening dan hemat ruang judul saat keyboard memenuhi layar. | Sembunyikan saldo, cari Tabungan, ubah inset keyboard, pilih kantong dan kembali. |
| Transaksi | Ringkasan kosong dan surplus pada selisih nol menyesatkan. Sembunyikan ringkasan kosong dan tampilkan Seimbang saat arus bersih nol. Gunakan warna nominal tema gelap di atas latar kartu. Pencarian bisa dihapus sekali ketuk. | Filter, pengurutan, rentang tanggal dan status seimbang dengan fixture. |
| Catat dan ubah transaksi | Kontrol arah berulang, referensi internal dan pembulatan saat edit. Gunakan pemilih arah bersama, pertahankan pecahan serta referensi dalam payload. | Editor sempit, teks besar, tombol nominal dan PUT tiruan bernilai 12000,5. |
| Detail transaksi dan pemilih kategori | Penanda rekonsiliasi bank dapat masuk ke deskripsi. Saring penanda saat tampil dan kembalikan saat simpan. Pertahankan pembatas arah kategori. | Tes penanda, nama panjang, pemilihan kategori dan kontrak request. |
| Daftar kantong | Total dan saldo baris sebelumnya terpisah dari tombol mata Beranda. Keduanya kini mengikuti pilihan yang sama, termasuk label pembaca layar. | Ganti kantong saat saldo disembunyikan, periksa total dan baris, tampilkan kembali. |
| Tambah, ubah dan detail kantong | Kode status kurang jelas. Pakai label Indonesia dan pertahankan nilai API. Ikuti privasi saldo pada detail dan konfirmasi. | Tinjauan formulir dan pengujian payload. Pembuatan di server tidak dijalankan. |
| Analitik | Pertahankan pilihan periode, tren dan ringkasan dengan sumber transaksi yang sama. Tanpa statistik tambahan. | Ubah periode dan periksa nominal besar di kedua tema. |
| Rincian laporan | Nama panjang dan catatan bank mengganggu pembacaan. Pertahankan tata letak kategori dan saring catatan teknis pada rincian transaksi. | Render kategori dan transaksi, navigasi rincian, teks besar. |
| Lainnya dan keluar | Ikon Tebby memakai aksen di luar palet. Gunakan warna tema, dialog keluar yang sama dan menu sesuai izin. | Navigasi ke Kategori, Pengguna, Pengaturan dan keluar. |
| Kategori | Judul ganda dan tanggal kosong terlihat sebagai “efektif Belum ada”. Gunakan satu judul, lewati tanggal kosong dan bedakan arah dengan teks, ikon serta warna semantik tema. | Render kedua tema dan navigasi dari Lainnya. |
| Formulir dan detail kategori | Pilihan arah mengulang pola transaksi. Pakai kontrol bersama dengan penanda centang dan status terpilih. | Tinjauan formulir dan tes pembatasan arah kategori. |
| Pengguna dan detail | Peringatan backend panjang mendahului pencarian. Letakkan peringatan akses saat mengubah pengguna, batasi jumlah baris awal dan ikuti izin tulis. | Buka detail dalam dua tema dengan debug aktif dan cek ID. |
| Tambah, ubah dan hapus pengguna | Formulir baru harus kosong dan pesan kesalahan harus spesifik. Validasi nama, email dan kata sandi dekat kolomnya. Tampilkan nama profil dan status, hilangkan perkiraan durasi. | Kirim kosong, pilih Kasir, periksa referensi profil serta nilai status dalam POST tiruan. Ubah dan hapus ditinjau di kode. |
| Pengaturan | Detail identitas teknis dan pesan gagal terlalu terbuka. Ringkas identitas, saring galat dan selaraskan kontrol JSON dengan izin diagnostik. | Ganti preferensi, validasi dan simpan dengan layanan tiruan. |
| Log API | URL dan isi log dapat memuat metadata privat. Saring parameter, kredensial, penanda bank dan field bertingkat. Terapkan filter yang sama untuk salinan URL. | Buka baris, cek nominal, salin URL dan periksa clipboard tiruan. |
| Tebby | Ikon kirim dan hentikan perlu kontras yang konsisten. Gunakan warna pasangan tema dan satu kontrol dengan nama sesuai aksi. | Kirim, baca streaming, hentikan dan salin jawaban. |
| Riwayat Tebby | Pencarian perlu cara cepat untuk kembali ke daftar. Pakai kolom pencarian bersama. | Cari hingga kosong, ubah nama, hapus dan mulai percakapan baru. |
| Persetujuan dan aktivitas Tebby | Detail teknis berpotensi muncul dalam teks maupun label. Batasi tampilan ke aktivitas yang teramati dan saring metadata sensitif. | Uji mode, usulan, detail proses, salinan dan potongan teks streaming. |
| Lampiran dan dikte | Kontrol batal dan lepas sudah tersedia. Pertahankan alur native tanpa menambah pemilih atau animasi baru. | Kanal tiruan untuk suara dan lampiran. Akses kamera, file dan mikrofon fisik belum diuji. |
| Kotak masuk bank | Status draf perlu dibedakan dari transaksi tersimpan. Arahkan pengguna untuk memeriksa nominal dan memilih rekening. | Render dua tema. Varian basic diuji tanpa menu dan tanpa panggilan kanal bank. |
| Tinjau draf bank | Pertahankan persetujuan eksplisit. Draf yang belum pasti perlu rekonsiliasi sebelum pengiriman berikutnya. | Interaksi layar, uji kirim ganda, timeout, pergantian sesi dan pemulihan dengan fixture. Listener Android nyata belum diuji. |

Tombol mata berlaku selama sesi untuk saldo Beranda dan Kantong beserta pilihan dan detail terkait. Nominal transaksi, arus kas, nomor rekening dan data bisnis pada diagnostik berizin tetap dapat dibaca. Pilihan ini tidak menyamarkan seluruh layar.

## Delivery Gate antislop

Mode DURING. Aplikasi keuangan harian dengan saldo aktif sebagai titik awal. ENERGY 2 / RHYTHM 2 / MOTION 1. Keputusan visual mengikuti [sistem desain proyek](../.21st/DESIGN.md) dan token di `lib/theme.dart`. Tidak ada perbandingan piksel dengan ZIP Stitch asli.

| Pemeriksaan | Hasil untuk cakupan kandidat |
|---|---|
| Identitas dan hierarki | Logo daun dan motif saldo tetap lokal. Warna linen, pine dan mint serta navy dan amber mengikuti tema. Plus Jakarta Sans digunakan oleh aplikasi dan renderer pengujian. |
| Isi dan fungsi | Setiap aksi mengarah ke fitur yang tersedia sesuai izin. Data produksi tidak ditambah angka contoh. Pratinjau rilis berlabel DATA UJI. |
| Konsistensi | Kolom cari, pemilih arah dan tombol mata dipakai bersama. Teks status tetap terbaca tanpa membedakan warna. Beranda mempertahankan satu aksi Catat kas. |
| Gerak dan aksesibilitas | Peralihan pilihan arah mengikuti durasi tema Material dan menjadi nol saat animasi dinonaktifkan. Sheet dan dialog memakai perilaku Flutter. Fokus, keyboard, label, kontras terpilih dan pembesaran teks diuji. TalkBack dan haptik perangkat belum diverifikasi. |
| Adaptasi | Matriks navigasi utama berjalan pada 320×568, 360×800, 412×915, 600×900, 800×360 dan 1024×768 dengan dua tema dan skala 1× serta 2×. Login, editor, bank, laporan dan chat memiliki skenario terpisah. |
| Aset dan beban kerja | Dua font Poppins lama tetap ada di Git dan keluar dari paket aset, mengurangi 317.628 byte mentah. Font utama dan OFL tersedia. Tidak ada gambar dekoratif baru, unduhan font atau dependensi baru. Waktu buka dan FPS perangkat belum diukur. |
| Batas kelulusan | Lulus untuk tes renderer dan pemeriksaan sumber yang disebutkan. Distribusi Android tertahan sampai syarat di bawah terpenuhi. |

## Verifikasi VM Linux

Flutter 3.29.3, Dart 3.7.2, JDK 21, compile dan target SDK 36, NDK 27.0.12077973. Lockfile tetap. Jalankan dari `flutter_app/` dengan SDK lokal yang sesuai.

```sh
flutter pub get
flutter analyze
flutter test --dart-define=CAPTURE_PREVIEW=true
flutter test --flavor basic test/basic_variant_test.dart
android/gradlew -p android :app:testNotificationsDebugUnitTest
flutter build apk --debug --flavor basic
flutter build apk --debug --flavor notifications
```

- Analisis bersih. Rangkaian umum lulus 76 tes dan melewati tes khusus basic. Tes basic lulus terpisah, sehingga totalnya 77 tes Flutter. Sembilan tes Kotlin notifikasi lulus.
- Dari root, pemeriksaan repositori dan empat tes Python CI lulus. Lima belas tes Node gateway historis lulus secara terpisah.
- Dua APK debug berhasil dibangun. Pemeriksaan manifest dengan `aapt2` menunjukkan target 36 dan kode 14. Hanya varian notifications yang memuat listener bank dan izin POST_NOTIFICATIONS. Kompilasi Dart AOT dengan `flutter assemble` mode release menghasilkan pustaka ARM32, ARM64 dan x86_64 per varian. String kanal bank ditemukan hanya pada pustaka notifications. Hasil AOT belum mencakup signing dan pemrosesan akhir APK.
- Kedua perintah `flutter build apk --release --flavor <varian> --split-per-abi` berhenti karena signing privat tidak tersedia. Tidak ada penggantian dengan debug key. AGP 8.7.3 memberi peringatan bahwa pengujiannya mencakup sampai compile SDK 35. Versi SDK dan plugin dipertahankan.

## Sebelum distribusi

1. Konfirmasi origin produksi untuk API dan agent-service. Default API masih memakai host dev. Verifikasi izin, login ulang setelah edit pengguna serta pemulihan akun dengan akun uji yang disetujui.
2. Cocokkan nomor build dengan Play Console dan riwayat APK split kedua package. Nomor dasar lokal naik dari 13 menjadi 14. CI GitLab lama dapat menggantinya dengan 5000 ditambah nomor pipeline.
3. Gunakan signing privat di lingkungan rilis. Periksa sertifikat, manifest, kompatibilitas 16 KB, versi dan pembaruan dari instalasi sebelumnya. Untuk Play, bangun AAB di lingkungan tersebut.
4. Uji perangkat fisik untuk aksesibilitas, keyboard, kehilangan koneksi, lampiran, dikte, izin dan persetujuan draf bank. Ukur waktu mulai dan penggunaan memori pada perangkat sasaran.
5. Tinjau kebijakan privasi, penghapusan data, Data safety, deklarasi fitur keuangan dan izin notifikasi sesuai [daftar Play](GOOGLE_PLAY.md). Integrasi Tebby aktif terdokumentasi di [agent-service](CHATBOT_AGENT_SERVICE.md).
