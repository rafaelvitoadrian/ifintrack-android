# Batas tampilan diagnostik

`flutter_app/lib/service/diagnostics.dart` adalah sumber aturan untuk tampilan diagnostik. `diagnosticsAllowed` memerlukan sesi aktif, profil izin backend yang sudah dimuat untuk sesi itu, dan fungsi **API Logging** minimal **View**. Preferensi debug yang tersimpan tidak memberi izin.

- `KvList` menyembunyikan label ID, lifecycle ident/revisi/master, subject, endpoint, dan referensi internal dari semua pengguna, termasuk ketika debug dan izin API Logging aktif.
- `JsonViewer` dan `RawJsonSection` menolak render tanpa izin. `force: true` hanya melewati preferensi debug, tidak melewati izin. Widget mendengarkan perubahan AccessStore agar data diagnostik hilang saat izin dimuat ulang/dicabut.
- Raw JSON biasa memerlukan izin log, mode debug aktif, dan toggle raw JSON aktif. Field ID disaring secara rekursif sebelum render. Alamat log dan salinan URL menyamarkan ID pada path serta menghapus parameter ID pada query.
- Pengaturan koneksi, gateway, isi JWT, endpoint login, verifikasi token, dan ringkasan log hanya dirender untuk pengguna dengan izin API Logging. Pengguna biasa tetap memiliki tema, ringkasan akun, logout, dan pembersihan data lokal.
- Detail pengguna/kantong/kategori/transaksi memakai nama bisnis. ID internal tidak ditampilkan dalam judul, notifikasi, daftar atau fallback. Profil izin dipilih berdasarkan nama yang diterima dari server, dengan pilihan awal kosong; ID hanya dipakai di payload.
- Stream HTTP tidak mengirim log saat izin log atau mode debug tidak aktif. DebugLog tidak mengembalikan entri tanpa izin dan membersihkan entri ketika sesi/izin tidak lagi berhak. Token, password, dan salt tetap direduksi oleh redaksi log HTTP.
- Pesan backend yang mengandung URL, endpoint API, exception, SQL, JSON atau ID diagnostik diganti pesan aman dalam blok error/snackbar. Pesan validasi bisnis tetap terbaca.

ID tetap digunakan dalam request internal dan payload CRUD; menyembunyikan ID pada UI bukan pengganti otorisasi backend. Nomor rekening, nominal, tanggal, email dan nama yang diperlukan untuk penggunaan finansial tetap merupakan data bisnis. String bebas yang sengaja diketik pengguna dapat berisi angka atau kata “ID”; aturan ini tidak mengubah isi data bisnis tersimpan.

Uji regresi `flutter_app/test/diagnostics_privacy_test.dart` memeriksa viewer langsung, forced JSON, ID detail dan perubahan izin dalam widget yang sudah terbuka. `flutter_app/test/hidden_identifiers_test.dart` memeriksa JSON bertingkat, pemilihan profil bernama, payload API, log, error dan clipboard. Filter Tebby berlaku juga ketika izin logging aktif.
