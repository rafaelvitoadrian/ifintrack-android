# Batas tampilan diagnostik

`flutter_app/lib/service/diagnostics.dart` adalah sumber aturan untuk tampilan diagnostik. `diagnosticsAllowed` memerlukan sesi aktif, profil izin backend yang sudah dimuat untuk sesi itu, dan fungsi **API Logging** minimal **View**. Mode debug dan tampilan JSON dimulai dalam keadaan mati. Keduanya hanya berlaku selama sesi berjalan dan tidak disimpan ke perangkat.

- `KvList` menyembunyikan label ID, lifecycle ident/revisi/master, subject, endpoint, dan referensi internal dari semua pengguna, termasuk ketika debug dan izin API Logging aktif.
- `JsonViewer` dan `RawJsonSection` menolak render tanpa izin. `force: true` hanya melewati preferensi debug, tidak melewati izin. Widget mendengarkan perubahan AccessStore agar data diagnostik hilang saat izin dimuat ulang/dicabut.
- Raw JSON biasa memerlukan izin log, mode debug aktif, dan toggle raw JSON aktif. Field ID disaring secara rekursif sebelum render. Alamat log dan salinan URL menyamarkan ID pada path serta menghapus parameter ID pada query.
- Semua pengguna dapat melihat akun dan masa berlaku sesi, memilih tema, keluar, atau mengatur ulang preferensi. Isi JWT dan respons mentah pemeriksaan sesi maupun kesehatan layanan disembunyikan, termasuk bagi pengguna berizin.
- Koneksi dan Diagnostik memerlukan izin API Logging. Alamat yang dimasukkan lewat Pengaturan harus berupa origin HTTPS tanpa kredensial, jalur tambahan, parameter, atau fragmen. Uji koneksi memakai alamat yang sedang diedit tanpa mengirim token atau mengubah server tersimpan. Pemeriksaan sesi dan layanan memakai server tersimpan.
- Pergantian server mengakhiri sesi setelah konfirmasi. Perubahan alamat Tebby memerlukan konfirmasi terpisah karena layanan itu menerima pesan dan token sesi. Pengguna dapat menonaktifkan Tebby dan memulihkan alamat bawaan.
- Detail pengguna/kantong/kategori/transaksi memakai nama bisnis. ID internal tidak ditampilkan dalam judul, notifikasi, daftar atau fallback. Profil izin dipilih berdasarkan nama yang diterima dari server, dengan pilihan awal kosong; ID hanya dipakai di payload.
- Stream HTTP tidak mengirim log saat izin log atau mode debug tidak aktif. DebugLog membersihkan entri ketika mode debug dimatikan, sesi berakhir, atau izin dicabut. Isi respons login, pemeriksaan sesi, dan kesehatan layanan tidak masuk log. Token, password, dan salt tetap direduksi oleh redaksi log HTTP.
- Pesan backend yang mengandung URL, endpoint API, exception, SQL, JSON atau ID diagnostik diganti pesan aman dalam blok error/snackbar. Pesan validasi bisnis tetap terbaca.

ID tetap digunakan dalam request internal dan payload CRUD; menyembunyikan ID pada UI bukan pengganti otorisasi backend. Nomor rekening, nominal, tanggal, email dan nama yang diperlukan untuk penggunaan finansial tetap merupakan data bisnis. String bebas yang sengaja diketik pengguna dapat berisi angka atau kata “ID”; aturan ini tidak mengubah isi data bisnis tersimpan.

Uji regresi `flutter_app/test/diagnostics_privacy_test.dart` memeriksa viewer langsung, forced JSON, ID detail dan perubahan izin dalam widget yang sudah terbuka. `flutter_app/test/hidden_identifiers_test.dart` memeriksa JSON bertingkat, pemilihan profil bernama, payload API, log, error dan clipboard. Filter Tebby berlaku juga ketika izin logging aktif.

## Delivery Gate Pengaturan

Audit antislop DURING menggunakan ENERGY 2, RHYTHM 2 dan MOTION 1. Tema, font lokal dan komponen Material yang ada tetap dipakai tanpa aset atau dependensi baru.

| Layar | Temuan no-ai-design-slop | Perbaikan |
| --- | --- | --- |
| Pengaturan | Kontrol teknis mendahului preferensi harian dan daftar log muncul dua kali. | Akun dan tema berada di atas. Tanda centang dan status aksesibilitas menandai tema yang dipilih. Koneksi dan Diagnostik dapat dilipat. Dialog reset menjelaskan dampaknya pada sesi, pengaturan lokal dan data keuangan. |
| Log API | Layar kosong ketika akses hilang. | Isi log menghilang ketika sesi atau izin berakhir. Pesan singkat dan navigasi kembali tetap tersedia. |

Bukti interaksi menggunakan renderer Flutter, penyimpanan tiruan dan HTTP tiruan.

- `flutter_app/test/antislop_ui_test.dart` menguji kedua tema pada 320×568, 390×844, 800×360, 600×900 dan 1024×768 dengan teks 1× dan 2×. Pengujian mencakup pilihan tema, validasi alamat, inset papan ketik pada orientasi mendatar dan pencabutan izin. Gunakan `--dart-define=CAPTURE_PREVIEW=true` untuk menghasilkan pratinjau data uji di `flutter_app/build/qa/`.
- `flutter_app/test/settings_test.dart` menguji penyimpanan tema, pembatalan dan konfirmasi reset, uji koneksi tanpa token, pergantian server, penonaktifan dan pemulihan Tebby, pencabutan izin saat dialog terbuka serta pembersihan log ketika sesi berakhir.
