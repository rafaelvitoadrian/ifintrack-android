# Audit iFintract v1.4.1, 3 November 2026

Audit ini mencakup source Flutter aktif, gateway AI, konfigurasi, kebersihan repository, dan pengujian UI dengan data sintetis. Tidak ada error pada analisis dan pengujian yang dicatat di bawah. Hasil ini tidak menjamin setiap perangkat, respons backend, dan kondisi jaringan bebas bug.

## Konfigurasi aktif

| Komponen | Nilai |
|---|---|
| Backend default aplikasi dan CI | `https://dev-ifintrack.rafaelvito.online` |
| Provider gateway AI | `https://router-v2.rafaelvito.online/v1` |
| Alias model yang dikirim | `iFintrack` |
| Gateway aplikasi lokal | `http://192.168.100.210:3001` |
| Key provider | File privat `ai_gateway/.secrets/ai.env`, diabaikan Git |
| Versi aplikasi | `1.4.1+10` |

URL provider `/v1` bukan `AI_GATEWAY_HOST`. Flutter menghubungi gateway aplikasi `/__akun/ai/*`; gateway menyimpan key dan memeriksa izin backend. Source membiarkan default `AI_GATEWAY_HOST` kosong sampai deployment dipilih. APK lokal audit dibangun dengan alamat LAN di atas, sehingga chatbot memerlukan PC/gateway aktif dan jaringan yang dapat menjangkaunya. Untuk distribusi luar LAN, isi origin HTTPS gateway saat build; lihat [environment Windows](ENVIRONMENT_WINDOWS.md).

Instalasi yang masih menyimpan default `https://api-fintrack.rafaelvito.online` bermigrasi ke default baru dan memerlukan login ulang. Token lama dihapus agar tidak terkirim ke origin baru. Alamat kustom yang sengaja disimpan, termasuk LAN, tetap dipertahankan. Perubahan host secara manual juga menghapus token sesi.

## Perbaikan

- Nominal tidak lagi dipaksa mengecil dengan FittedBox pada saldo, metrik, dan daftar transaksi. Baris transaksi menumpuk pada lebar sempit/teks besar; saldo panjang berpindah baris per kelompok ribuan. Nilai untuk data dan label pembaca layar tetap utuh.
- Kontras teks sekunder, pemasukan/pengeluaran, metrik berwarna, badge, dan pesan error diperbaiki. Warna foreground menyesuaikan permukaan yang benar-benar dipakai, termasuk mode gelap.
- Kartu isi memakai border tanpa shadow berulang. Ripple dan fokus kartu interaktif memakai lapisan Material/Ink yang terlihat.
- Tombol utama dan aksi seksi mendapat area sentuh 48 px. Ikon chatbot memakai percakapan/jam tunggu; status rekening dibedakan dari kantong yang sedang “Dipilih”.
- Pilihan versi login yang tidak berfungsi dihapus. Login memvalidasi isian sebelum penyimpanan, mencegah pengiriman ganda, membersihkan petunjuk error lama, dan memeriksa mounted setelah operasi async.
- Pengaturan gateway aplikasi dapat disimpan oleh pengguna dengan izin API Logging. URL berisi path provider `/v1`, query, fragment, atau kredensial ditolak. Pengguna tanpa izin diagnostik tidak mendapat kontrol teknis tersebut.
- Reasoning internal provider tidak lagi menjadi fallback jawaban. Content parts hanya mengambil teks final. Status publik gateway tidak menyertakan path filesystem, lokasi secret, atau konfigurasi provider lengkap; domain penerima tetap tersedia untuk persetujuan konteks.
- Komentar Flutter diringkas: separator dekoratif, pengulangan deklarasi, narasi langkah, dan riwayat yang tidak membantu dihapus. Kontrak payload, revisi, keamanan token, cache, concurrency, serta batasan Android tetap dijelaskan. Tahap perapian komentar diperiksa dengan token analyzer: token executable di 48 file Dart tidak berubah pada tahap tersebut. Perubahan fungsional dilakukan dan diuji terpisah.
- Sebanyak 129 file cache CMake yang terlanjur tercatat di Git dikeluarkan dari index. File lokal tetap ada. `.cxx` dan `.externalNativeBuild` kini diabaikan dan ditolak pemeriksaan repository CI.

## Bukti pengujian

Log, hasil probe, manifest, checksum, dan preview disalin ke `dist/qa/antislop-2026-11-03/`. Folder tersebut diabaikan Git.

| Pemeriksaan | Hasil |
|---|---|
| Flutter analyze | PASS, tidak ada issue |
| Flutter, flavor notifications | PASS, 58 tes; satu tes khusus basic dilewati sesuai flavor |
| Flutter, flavor basic | PASS, 17 tes UI/privasi/migrasi/layout yang dipilih dalam CI |
| Node gateway | PASS, 12 tes |
| Python CI | PASS, 4 tes, termasuk penolakan secret/cache yang terlacak Git |
| APK release | PASS, kedua flavor pada ARM64, ARM 32-bit, dan x86_64; signature keenam APK valid |
| Manifest flavor | PASS, basic tanpa listener/POST_NOTIFICATIONS; notifications memuat keduanya |
| Default dalam APK | PASS, keenam APK memuat backend HTTPS baru dan gateway LAN yang dipilih |
| Literal key dalam APK | Tidak ditemukan pada isi keenam APK yang didekompresi |
| Token komentar | PASS, 48 file saat tahap komentar saja |
| Router `/models` | HTTP 200, alias `iFintrack` tersedia |
| Router chat, batas 2.048 token | HTTP 200, jawaban final tersedia, finish reason `stop` |
| Gateway lengkap dengan backend sintetis dan router asli | HTTP 200, jawaban tersedia, 6 pembacaan fixture, 0 penulisan bisnis, 0 tindakan usulan |
| Gateway lokal tanpa token login | HTTP 401 pada target backend baru |
| Health backend baru tanpa autentikasi | HTTP 403; endpoint merespons, bukan bukti login/CRUD berhasil |
| Key provider di source yang masuk cakupan Git | Tidak ditemukan kecocokan literal |

Probe router memakai alias `iFintrack`. Router mengembalikan nama model dasar `gemini-3.5-flash-lite` pada probe yang berhasil; pemilihan model dasar berada di router. Probe singkat 32 token sebelumnya menerima HTTP 200 tanpa jawaban final; verifikasi kemudian memakai batas 2.048 token yang benar-benar dipakai gateway. Tidak ada data keuangan pengguna asli atau kredensial backend yang dikirim oleh probe audit.

Matriks utama: 320×568, 360×800, 412×915, 600×900, 800×360, dan 1024×768; dua tema; skala teks 1 dan 2. Login/pengaturan mendapat matriks tersendiri pada lebar 320/600/1024. Report, chatbot, dan form transaksi juga mempunyai tes interaksi dan render tersendiri. Angka, rekening, kategori, dan nama pada preview adalah fixture, bukan rekening pengguna.

| Interaksi yang dijalankan | Bukti |
|---|---|
| Login: Tab ke input, tampil/sembunyikan password, kirim isian kosong | `antislop_ui_test.dart` |
| Pengaturan: simpan URL gateway tidak valid/valid, buka/tutup pilihan tema, cabut izin diagnostik | `antislop_ui_test.dart` |
| Kartu: Tab dan Enter mengeksekusi aksi | `antislop_ui_test.dart` |
| Lima tab, kunjungan ulang, kategori/user/pengaturan dan kembali | `mobile_contract_test.dart` |
| Kategori transaksi: cari, pilih, ganti arah, reset pilihan, buat/edit | `ui_refinement_test.dart` |
| Report: kategori, detail transaksi, rincian/tren, rentang waktu | `report_readability_test.dart`, `report_bank_ui_test.dart` |
| Chat: proses NDJSON, batal, persetujuan konteks/tindakan dan penguncian aksi | `chat_test.dart` |
| Izin: raw JSON/ID/log tidak terbuka hanya dengan flag lokal | `diagnostics_privacy_test.dart`, tes presentasi gateway |
| Motion: animasi terbatas dan preferensi reduced motion | `depth_motion_test.dart` |

## Delivery Gate antislop

Status PASS di sini berlaku untuk perubahan dan cakupan yang diuji di atas, beserta pemeriksaan source terkait. Ini bukan sertifikasi semua operasi backend atau semua tampilan pada setiap perangkat.

| Aturan | Status dan bukti |
|---|---|
| R-01 | PASS: gradient dibatasi pada identitas login/kartu saldo; alasannya tertulis di `.21st/DESIGN.md`. |
| R-02 | PASS: pemindaian `flutter_app/lib` tidak menemukan em dash pada source akhir. |
| R-03 | PASS: matriks enam ukuran, dua tema, teks 200% selesai tanpa layout exception. |
| R-04 | PASS: ikon percakapan, jam tunggu, rekening, arah transaksi dan kategori bermakna; glyph dekoratif AI diganti. |
| R-05 | PASS: saldo menjadi fokus, metrik ringkas, daftar bertumbuh; tidak ada penambahan struktur landing page. |
| R-06 | PASS: Poppins lokal mengikuti referensi; ukuran nominal dipertahankan dan dapat membungkus. |
| R-07 | PASS: motif daun berasal dari referensi brand, tanpa grid dekoratif baru. |
| R-08 | PASS: chevron membuka pilihan/detail; panah menunjukkan arah transaksi. |
| R-09 | PASS: badge menunjukkan status, kantong terpilih, atau filter aktif. |
| R-10 | PASS: tidak ada BackdropFilter/glassmorphism pada source Flutter. |
| R-11 | PASS: radius kartu, input, ikon, dan tombol dibedakan oleh token desain. |
| R-12 | PASS: AppCard biasa tanpa shadow; elevasi dicadangkan untuk hero/dialog. |
| R-13 | PASS: tidak menambah glow ke kumpulan kontrol. |
| R-14 | PASS: keseragaman baris digunakan untuk pemindaian data; hero dan daftar mempunyai hierarki berbeda. |
| R-15 | PASS: aksi memakai label pekerjaan, seperti Masuk, Simpan perubahan, dan Pakai kantong. |
| R-16 | PASS: petunjuk tema yang memuat hex/referensi teknis diganti instruksi memilih tema. |
| R-17 | PASS: tidak menambah statistik pemasaran; data preview dinyatakan sebagai fixture. |
| R-18 | PASS: tidak menambah testimoni atau identitas pengguna rekaan pada produk. |
| R-19 | PASS: motion finite/reduced-motion tetap lulus tes; tidak ada animation repeat pada source. |
| R-20 | PASS: motif daun, krem/hijau, Poppins dan struktur kantong mengikuti identitas yang ada. |
| R-21 | PASS: tema terang tetap default; kedua tema diuji. |
| R-22 | PASS: tidak menambah ilustrasi generik atau aset jaringan dekoratif. |
| R-23 | PASS: tidak membuat logo, avatar, atau struktur navigasi baru. |
| R-24 | PASS: tab dan menu yang diperiksa mengarah ke layar yang tersedia. |
| R-25 | PASS: pasangan token foreground/background utama dan tinted text mencapai 4,5:1 pada tes; preview diperiksa pada kedua tema. |
| R-26 | PASS: pilihan versi login mati dihapus; simpan gateway, validasi login, dan aksi kartu dijalankan. |
| R-27 | PASS: loading/error/empty ditangani komponen bersama; validasi form dan kegagalan izin diuji. |
| R-28 | PASS: tidak ada FAQ generik yang ditambahkan. |
| R-29 | PASS: warna inti mengikuti brand; warna tambahan mempunyai fungsi semantik/seri kategori. |
| R-30 | PASS: mempertahankan referensi iFintract; tidak menyalin identitas produk lain. |
| R-31 | PASS: alasan keputusan visual dan batasan komentar ditulis pada desain dan laporan ini. |
| R-32 | PASS: Tab/Enter pada kartu serta fokus input dan Escape pada dropdown diuji. |
| R-33 | PASS: perubahan ditulis langsung pada source; script audit membaca/menguji, tidak memodifikasi source produksi. |
| R-34 | PASS: kedua tema dirender di seluruh matriks utama. |
| R-35 | PASS: aplikasi dibangun, widget dijalankan, click-through tercatat pada tabel interaksi; batas backend live dijelaskan di bawah. |
| R-36 | PASS: tidak menyatakan lolos Play Protect, bebas malware, atau kenaikan FPS/load tanpa pengukuran. |
| R-37 | PASS: Design Read tercatat; ENERGY 2 / RHYTHM 2 / MOTION 2 mengikuti arah yang sudah ada. |
| R-38 | PASS: tidak menambah fitur fiktif atau klaim pelanggan; fixture hanya untuk pengujian. |
| R-39 | PASS: kontrol perubahan menggunakan Material native, nama/tooltip, fokus, label input, dan dukungan reduced motion. |
| R-40 | PASS: font lokal/vektor tetap dipakai; tidak ada dekorasi Image.network atau klaim performa yang tidak diukur. |

Liveliness: PASS untuk dial eksplisit, konsistensi dial, fokus saldo/form, jarak sebagai pemisah isi, aksen status/aksi, motif daun/Poppins, dan Design Read. Bukti: `.21st/DESIGN.md` serta preview beranda, login, kantong, dan report.

Craftsmanship: C-1 PASS, keputusan mengikuti referensi dan tujuan yang ditulis; C-2 PASS, kontrol perubahan diuji; C-3 PASS, isi mengikuti pekerjaan keuangan; C-4 PASS, matriks dan state yang diuji tidak melempar exception; C-5 PASS, tidak ada klaim/testimoni buatan. Kunci konsistensi R-05/11/15/16/20/21/29/30/31 tercantum pada tabel.

Checklist mobile: PASS untuk reflow konten, rentang ponsel/tablet/landscape, skala jarak mobile, stacking metrik, nominal tanpa pengecilan paksa, target kontrol perubahan 48 px, Material tap/focus, bottom navigation, SafeArea, dan verifikasi enam ukuran. Tidak ada hover-only UI baru.

Checklist komentar: PASS untuk informasi yang berguna, tanpa separator dekoratif, tanpa pengulangan deklarasi yang dibuang, tanpa narasi langkah, tanpa TODO kosong, tanpa emoji/end-marker dekoratif, kepadatan per blok, komentar satu/dua baris di source Flutter, bahasa singkat, dan perubahan token executable nol pada tahap komentar. Catatan protokol, keamanan, concurrency, serta kontrak backend tetap ada. Library vendor tetap dipertahankan di luar perapian menyeluruh komentar Flutter.

## Batas hasil

- Login, profil izin, dan CRUD terhadap backend HTTPS baru belum diuji dengan akun nyata. Respons health 403 hanya membuktikan server merespons permintaan tersebut. Uji gateway lengkap memakai backend tiruan dan provider asli, dengan penulisan bisnis dinonaktifkan.
- Galaxy S24 Ultra/One UI 8.5 dan notifikasi OCTO/BCA asli belum diuji ulang pada sesi ini. Build serta tes ini tidak menjamin hasil instalasi/Play Protect. Android Studio dan emulator tidak dibuka dalam audit ini.
- Tidak dilakukan pengukuran FPS, startup dingin, atau jaringan buruk pada ponsel fisik. Pengurangan shadow, resource shrinking, font lokal dan vektor adalah perubahan implementasi, bukan angka kenaikan performa.
- APK berakhiran `local` mengizinkan HTTP untuk gateway LAN. Rilis Play memerlukan gateway HTTPS, konfigurasi signing, dan kelengkapan listing/kebijakan; ikuti [panduan Google Play](GOOGLE_PLAY.md). CI belum dijalankan di runner GitLab; yang diverifikasi adalah konfigurasi/script dan pengujian lokal.
- Toolchain masih dapat memberi warning SDK XML/kompatibilitas versi Android atau target Java milik dependency. Periksa log build yang disertakan; warning tersebut dibedakan dari error aplikasi.

## Menjalankan hasil

Gunakan APK `iFintract-basic-<abi>-v1.4.1-local.apk` atau `iFintract-notifikasi-<abi>-v1.4.1-local.apk` di `dist/`. ARM64 untuk ponsel ARM64; x86_64 untuk emulator yang sesuai. Kedua flavor mempunyai package berbeda dan dapat dipasang bersamaan.

Checksum ada di `dist/SHA256SUMS-v1.4.1.txt`; detail versi, package, signature, ukuran dan manifest ada di folder bukti QA. APK ARM64 basic berukuran 8.571.538 byte; ARM64 notifikasi 8.693.995 byte. Ini ukuran artefak, bukan ukuran terpasang atau pengukuran kecepatan aplikasi.

Gateway lokal berjalan melalui `node ai_gateway/server.cjs`; konfigurasi provider dibaca ketika proses dimulai. Saat clone ke mesin/server lain, isi key privat dari `ai_gateway/ai.env.example`, sesuaikan alamat gateway aplikasi, lalu build ulang. Secret tidak ikut repository atau APK.
