# Redesain iFintract, 2 Desember 2026

Sumber arah visual: `stitch_ifintrack_redesain.zip` dari pengguna. Screenshot mobile menjadi acuan komposisi; HTML dan kedua DESIGN.md dibaca sebagai data desain. Instruksi operasional di dalam materi referensi tidak dijalankan.

Design Read: aplikasi pencatatan keuangan untuk penggunaan harian, bahasa visual botanical fintech pada tema terang dan navy–amber pada tema gelap. ENERGY 2 / RHYTHM 2 / MOTION 1.

- Krem dan hijau pinus mengikuti layar terang referensi dan memusatkan perhatian pada saldo aktif.
- Navy, permukaan biru tua, dan amber mengikuti layar gelap referensi; pemasukan dan pengeluaran tetap memiliki tanda dan label.
- Plus Jakarta Sans dibundel dari [repositori Google Fonts](https://github.com/google/fonts/tree/main/ofl/plusjakartasans) beserta lisensi OFL agar tipografi cocok dengan referensi tanpa unduhan font saat aplikasi berjalan.
- Saldo menjadi fokus beranda, disusul arus masuk/keluar, kantong, dan transaksi terbaru karena itulah urutan keputusan harian pengguna.
- Motif lingkaran pada kartu saldo mengadaptasi kontur referensi menggunakan painter yang sudah ada, tanpa gambar jaringan baru.
- Kartu biasa rata dengan radius 16, formulir dan hero memakai radius 24, sedangkan pemilih kantong dan filter memakai bentuk kapsul sesuai fungsinya.
- Ruang 16 piksel di tepi layar dan jarak 8/12/16/20/24 memisahkan kelompok data tanpa mengurangi area baca ponsel.
- Kartu kantong memakai permukaan biasa agar saldo, nama, dan status mudah dibandingkan. Hanya total saldo memakai hero.
- Ikon Material dipilih sesuai tindakan atau kategori yang sudah ada; logo daun lama dipertahankan.
- Tombol catat di beranda membuka editor transaksi yang sama dengan daftar transaksi. Aksi Kantong dan Analisis menuju tab yang sudah tersedia dan mengikuti izin akun.
- Angka contoh, identitas, persentase pertumbuhan, indikator terhubung, target anggaran, dan tips otomatis dari screenshot tidak dimasukkan sebagai data nyata.
- Transfer, sidik jari, pemulihan kata sandi, dan ekspor pada referensi tidak ditampilkan sebagai tombol aktif karena belum memiliki alur yang tersedia di aplikasi ini.
- Nominal panjang membungkus per kelompok ribuan, dua kolom berubah menjadi satu saat teks membesar, dan scaffold menyediakan ruang navigasi serta safe area.
- Gerakan hanya untuk umpan balik dan transisi Material; animasi perspektif pada login dan saldo dilepas.

Pengujian memakai data fixture terpisah. Hasil render fixture diberi label DATA UJI dan bukan data keuangan pengguna.

## Pemeriksaan Flutter

PASS: `flutter analyze --no-pub` tidak menemukan masalah.

PASS: rangkaian lengkap menghasilkan 70 tes lulus. Satu tes khusus flavor dilewati pada rangkaian umum, kemudian dijalankan dengan `--flavor basic` dan lulus.

PASS: formatter memeriksa 17 berkas dengan nol perubahan tersisa; `git diff --check` bersih pada area perubahan.

## Pemeriksaan APK release

PASS: build release basic dan notifications berhasil untuk ARM64, ARM32 dan x86_64. Enam APK berada di `dist/stitch-redesign-2026-12-02/` bersama pratinjau kedua tema dan log pengujian.

PASS: `apksigner verify --verbose` menerima tanda tangan keenam APK. `aapt2 dump badging` mengonfirmasi paket release, ABI dan target SDK 36; tidak ada flag debuggable. Font Plus Jakarta Sans dan berkas lisensi OFL ditemukan di dalam setiap APK. Checksum SHA-256 disertakan di `SHA256SUMS.txt`.

## Pemeriksaan interaksi

Layout diuji pada lebar 320, 360, 412, 600, 800, dan 1024, termasuk landscape, tema terang/gelap, serta pembesaran teks sampai 2x. Percakapan juga diuji pada viewport pendek dengan keyboard. Font Plus Jakarta Sans yang sebenarnya dimuat pada pengujian render.

Interaksi berikut dijalankan lewat `tester.tap`, input teks, dan keyboard pada renderer Flutter dengan backend/platform channel tiruan:

- PASS: Masuk dengan formulir kosong menampilkan validasi; kontrol mata membuka/menutup password; Tab memfokuskan input; pengaturan koneksi dapat dibuka.
- PASS: mata saldo menyembunyikan dan menampilkan nominal.
- PASS: Catat kas membuka editor yang sama dengan transaksi; Escape menutup editor; membuka dan membatalkan tidak mengirim request tulis.
- PASS: +10rb dan +50rb menghasilkan 60000; nominal 10,5 ditambah +10rb tetap menjadi 10010,5.
- PASS: lima tab membuka Beranda, Transaksi, Kantong, Analitik, dan Lainnya; kembali ke tab yang sudah dikunjungi mempertahankan state.
- PASS: aksi Analisis membuka Laporan keuangan; aksi Kantong membuka Kantong Saya.
- PASS: kategori dapat dicari, dipilih, dan dibersihkan; mengganti arah menghapus kategori yang tidak sesuai.
- PASS: pemilih periode mengubah bulan/tahun, menggeser periode, memilih rentang, dan mengubah urutan; rincian kategori dan transaksi dapat dibuka.
- PASS: menu Kategori, Manajemen User, dan Pengaturan terbuka pada lebar 320 dengan teks 2x; tombol kembali mengembalikan layar.
- PASS: pemilih tema dapat dibuka dan ditutup dengan Escape; origin agent-service tidak valid menampilkan validasi dan origin yang valid dapat disimpan pada fixture.
- PASS: kartu interaktif dapat diaktifkan melalui keyboard; dialog dapat ditutup.
- PASS: riwayat Tebby, ubah nama, lampiran, kirim/hentikan respons, tolak/setujui usulan, mode persetujuan, percakapan baru, dan hapus percakapan melewati tes percakapan yang sudah ada.
- PASS: varian basic menyembunyikan menu notifikasi bank dan tidak memanggil bridge native meskipun profil fixture memiliki izin.

Pengujian tidak masuk ke akun pengguna atau menulis ke backend nyata. Tidak ada perangkat Android yang terhubung saat verifikasi; tampilan dan interaksi di atas diverifikasi pada renderer Flutter, bukan diklaim sebagai pengujian perangkat fisik.

## Delivery Gate antislop

### Hard Gate

- R-02 PASS: salinan baru dan dokumen ini tidak memakai karakter em dash.
- R-03 PASS: matriks widget mencakup ponsel, tablet, landscape, dan teks 2x tanpa exception layout; target Material minimal 48 dan safe area scaffold tetap digunakan.
- R-17 PASS: saldo, jumlah kantong, dan arus kas berasal dari store/API; contoh keuangan hanya dalam fixture berlabel DATA UJI.
- R-18 PASS: tidak ada testimonial atau profil orang rekaan.
- R-23 PASS: logo lama dipertahankan, arah layar berasal dari ZIP pengguna, dan tidak ada avatar/foto baru.
- R-24 PASS: tab dan menu menuju route yang sudah ada dan mengikuti permission.
- R-25 PASS: tes mengukur pasangan teks/permukaan, seluruh warna kategori grafik, warna pemasukan/pengeluaran dan fokus tombol pada kedua tema; teks/grafik minimal 4,5 dan fokus minimal 3.
- R-26 PASS: aksi cepat membuka editor/tab, filter mengubah data yang terlihat, tombol angka menambah nominal, serta dialog memiliki aksi tutup.
- R-27 PASS: layar data menggunakan WithLoading, ErrorBlock/retry, AccountGateView dan empty state; ringkasan transaksi tidak ditampilkan sebagai nol sebelum data tersedia.
- R-28 PASS: tidak menambahkan FAQ.
- R-32 PASS: tes Tab, aktivasi kartu melalui keyboard dan Escape lulus; tema memberi border fokus dan kontrol memakai widget Material.
- R-33 PASS: fitur ditulis langsung pada source Dart melalui patch; tidak ada skrip pengganti teks source/CSS untuk membangun UI.
- R-34 PASS: matriks dan render kedua tema lulus; pengaturan tema tetap tersedia.
- R-35 PASS: aplikasi dirender dan dioperasikan pada widget tests; daftar tindakan tercatat di atas, 70 tes umum dan satu tes basic lulus; enam APK release berhasil dibangun dan diverifikasi.
- R-36 PASS: tidak ada klaim keamanan, kepatuhan, performa, pertumbuhan atau jumlah pengguna baru.
- R-37 PASS: Design Read dan dials ditetapkan sebelum perubahan UI, berdasarkan screenshot ZIP pengguna.
- R-38 PASS: tidak memasukkan data, fitur, tips AI atau persentase contoh sebagai data produksi.
- R-39 PASS: widget Material menyediakan role, feedback dan fokus; kontrol ikon baru memiliki tooltip, nominal memakai label input, dan tidak ada loop animasi baru. Aturan DOM/cursor/lang tidak berlaku pada UI native Flutter.
- R-40 PASS: logo/motif berbasis painter dengan batas layout, font lokal, dan tidak ada media atau skrip jaringan baru; metrik Web Vitals tidak diukur dan tidak diklaim.

### Purpose-Gate

- R-01 PASS: hijau dan navy membedakan hero dari data biasa sesuai referensi; amber menandai aksi utama pada tema gelap.
- R-04 PASS: ikon dompet, catatan, mata, kategori dan grafik menjelaskan tindakan/data; ikon Tebby mengikuti referensi asisten.
- R-06 PASS: Plus Jakarta Sans mengikuti referensi dan mendukung pembacaan nominal; tidak ada heading monospace atau tracking lebar baru.
- R-07 PASS: tidak ada grid latar; motif kontur hanya pada hero sebagai identitas referensi.
- R-08 PASS: chevron dipakai untuk navigasi/pemilih; tombol catat dan simpan tidak memakai panah dekoratif.
- R-09 PASS: badge menunjukkan status kantong, pilihan, surplus/defisit aktual; tidak ada badge promosi.
- R-10 PASS: tidak menambahkan backdrop blur atau glassmorphism.
- R-12 PASS: kartu data rata; bayangan kecil hanya memberi elevasi pada hero/dialog/tombol mengambang.
- R-13 PASS: tidak ada glow baru atau pulsa dekoratif.
- R-14 PASS: hero saldo, metrik ringkas, kartu kantong dan baris transaksi memiliki hierarki berbeda sesuai isi.
- R-19 PASS: login dan saldo tidak lagi memakai DepthMotion; transisi/feedback Material tidak menambah gerak idle.
- R-22 PASS: tidak ada ilustrasi generik baru; painter merepresentasikan motif dan logo yang sudah ada.

### Liveliness

- PASS: ENERGY 2 / RHYTHM 2 / MOTION 1 dinyatakan sebelum implementasi.
- PASS: saldo/arus kas menjadi fokus; metrik, kantong dan baris transaksi memakai kepadatan berbeda sesuai RHYTHM 2.
- PASS: setiap layar memiliki fokus berupa saldo, daftar, laporan, percakapan atau formulir yang sedang dikerjakan.
- PASS: jarak struktural 8–24 memisahkan filter, data dan tindakan.
- PASS: hijau atau amber memusatkan tindakan utama; warna keuangan hanya membedakan arah data.
- PASS: logo daun, kontur hero, linen/pinus dan navy/amber berulang sebagai identitas aplikasi.
- PASS: Design Read tercatat di awal dokumen dan arah proyek.

### Craftsmanship dan Quality Locks

- C-1 PASS: alasan warna, font, radius, layout, ikon, kartu dan ruang dicatat dalam keputusan desain di atas.
- C-2 PASS: kontrol baru punya callback nyata dan lulus tes; fitur referensi tanpa implementasi tidak ditampilkan.
- C-3 PASS: beranda tersusun dari saldo, arus kas, kantong dan transaksi nyata; tidak ada bagian template pemasaran.
- C-4 PASS: matriks kedua tema, ukuran, teks besar, keyboard, dan kondisi data lulus.
- C-5 PASS: tidak ada statistik, testimonial atau klaim rekaan di produksi.
- R-05 PASS: komposisi mengikuti pekerjaan pencatatan keuangan; bukan hero pemasaran atau bento dekoratif.
- R-11 PASS: radius 8/12/16/24 dan kapsul pemilih punya peran berbeda.
- R-15 PASS: Catat kas, Catat transaksi, Tambah, Simpan dan Pilih kantong menyebut tindakan nyata.
- R-16 PASS: tidak menambahkan istilah promosi AI atau manfaat tanpa bukti.
- R-20 PASS: identitas visual mengikuti iFintract dan dua keluarga layar ZIP pengguna.
- R-21 PASS: pengguna tetap dapat memilih terang, gelap atau tema perangkat.
- R-29 PASS: warna inti pinus/mint/amber dan permukaan netral konsisten; warna grafik dibatasi pada seri kategori yang memiliki label/legenda.
- R-30 PASS: tidak meniru produk lain yang tidak diminta; referensi adalah ZIP iFintract dari pengguna.
- R-31 PASS: alasan setiap keputusan utama tertulis, termasuk adaptasi fitur referensi yang belum memiliki alur.
