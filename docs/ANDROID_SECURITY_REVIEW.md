# Audit Android iFintrack

Acuan untuk APK adalah [OWASP Mobile Top 10](https://owasp.org/www-project-mobile-top-10/) edisi 2024. Pemeriksaan memakai source Flutter, manifest Android, dependensi, respons backend tiruan dan pratinjau UI. Otorisasi pada server produksi, perangkat fisik dan signing produksi berada di luar hasil pengujian ini.

| Risiko Mobile Top 10 | Temuan dan cakupan |
| --- | --- |
| M1 Kredensial | Token masuk disimpan melalui secure storage, dikeluarkan dari cadangan preferensi dan dibatasi ke origin sesi. Perubahan alamat Tebby memerlukan konfirmasi karena layanan menerima token. |
| M2 Rantai pasok | SDK lama terdampak [GHSA-frr6-h895-5pxp](https://github.com/dart-lang/sdk/security/advisories/GHSA-frr6-h895-5pxp) pada verifikasi TLS di Android dan [CVE-2026-27704](https://github.com/dart-lang/sdk/security/advisories/GHSA-q739-79rh-vmvp) pada ekstraksi paket oleh Dart Pub. Flutter 3.47.8 menyertakan Dart 3.13.7. |
| M3 Autentikasi dan otorisasi | AccessStore mengikat izin ke server dan sesi. Tes menggunakan profil backend tiruan untuk view, initiate, pencabutan dan pergantian akun. Verifikasi hak atas setiap objek tetap memerlukan audit backend. |
| M4 Validasi masukan | Picker lampiran menerima URI content dari Android. Ukuran file, nama, jenis, jumlah halaman PDF dan ukuran dekode gambar dibatasi. Listener bank menyaring paket sumber. |
| M5 Komunikasi | Login dan klien API memerlukan origin HTTPS. Redirect otomatis dimatikan. Uji koneksi memakai alamat draf tanpa bearer. |
| M6 Privasi | ID teknis dan field sensitif disaring dari detail, clipboard dan diagnostik. Mode debug berizin masih dapat menampilkan data bisnis seperti nominal dan rekening. |
| M7 Proteksi biner | Build release mengaktifkan minifikasi dan pengecilan sumber daya. APK QA dapat di-debug. Ketahanan terhadap modifikasi biner belum diuji pada perangkat. |
| M8 Konfigurasi | Backup dan cleartext dinonaktifkan pada manifest aplikasi. Varian basic tidak menyertakan listener bank. Varian notifications mendeklarasikan izin bind sistem. |
| M9 Penyimpanan | Jurnal bank baru memakai Keystore. Saat jurnal lama ditulis ulang, aplikasi memeriksa ciphertext baru dan menghapus kunci file lama sesudah commit. Data lama dapat tetap memakai kunci lama sampai penulisan berhasil. |
| M10 Kriptografi | Jurnal memakai AES-GCM dengan IV dari provider dan tag 128 bit. Keystore yang tidak tersedia membuat penulisan gagal. Migrasi pada perangkat vendor perlu verifikasi lanjutan. |

## Audit layar

Latar kartu pernah menutupi umpan balik sentuhan ListTile pada SDK baru. Kartu bersama kini memakai Material dan Ink untuk login, daftar menu, Pengaturan dan antrean bank.

Tema, font lokal, ikon dan komponen yang ada dipertahankan. Pratinjau renderer menggunakan data uji. Pemeriksaan mencakup tema terang dan gelap, lebar ponsel dan tablet, landscape, skala teks besar dan papan ketik sesuai matriks tes.

| Layar atau alur | Hasil peninjauan |
| --- | --- |
| Login | Nama iFintrack konsisten. Petunjuk alamat menunjukkan HTTPS dan pesan gagal menawarkan perbaikan yang dapat dilakukan pengguna. |
| Beranda | Saldo dan tiga aksi cepat menjadi fokus. Saldo panjang dapat membungkus pada lebar kecil. |
| Transaksi, tambah dan ubah | Nominal dan pilihan pemasukan atau pengeluaran dapat dibedakan. Form bisa digulir ketika papan ketik muncul. |
| Kantong | Subjudul yang mengulang fungsi halaman dihapus. Nama bisnis dan nomor rekening tetap terlihat. |
| Analitik dan rincian laporan | Pratinjau mencakup periode, nilai panjang, distribusi kategori dan transaksi. Legenda melengkapi warna grafik. |
| Kategori | Tab jenis, pencarian dan aksi edit berada dekat daftar. |
| Pengguna dan formulir | Subjudul generik dihapus. Pilihan profil menggunakan nama dari backend. |
| Lainnya | Daftar menu mengikuti hak akses. Aksi keluar memakai konfirmasi bersama. |
| Pengaturan | Nama aplikasi konsisten, tema langsung tersedia, bagian teknis dapat dilipat. |
| Log API | Pencarian dan status tersedia bagi pengguna berizin. ID pada URL disaring. |
| Tebby, riwayat dan percakapan | Pratinjau mencakup streaming, hasil dan kolom pesan. Uji interaksi mencakup riwayat dan persetujuan dengan data tiruan. |
| Antrean notifikasi dan tinjau draf | Status akses dan tindakan konfirmasi draf tersedia sebelum pengiriman. Nama aplikasi diselaraskan dengan label Android. |

Pemeriksaan ini tidak mengukur pengalaman TalkBack pada perangkat fisik atau menyatakan semua kondisi layar bebas masalah.

GitHub Actions memindai versi Pub dan artefak Maven yang benar-benar di-resolve pada tiap varian QA melalui OSV, lalu memeriksa label dan tanda tangan APK. Versi Flutter ini menetapkan Android 7.0 (API 24) sebagai minimum. Sebelum perubahan SDK, aplikasi mengikuti minimum API 21.

Pada varian notifications QA, OSV mengembalikan nol advisory untuk 104 pasangan paket dan versi Pub/Maven setelah pembaruan SDK. Hasil mencerminkan basis data pada waktu kueri. Pemindaian terpisah atas dependensi produksi gateway lama dengan npm audit juga mengembalikan nol temuan. Gateway tersebut tidak dikemas dalam APK.
