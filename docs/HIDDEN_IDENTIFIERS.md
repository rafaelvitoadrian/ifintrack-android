# Tampilan tanpa ID teknis

Perubahan 2 Desember 2026 mengikuti permintaan pengguna untuk menghilangkan ID transaksi dan ID teknis dari seluruh tampilan aplikasi, termasuk mode debug.

Design Read: penyederhanaan informasi aplikasi keuangan harian dengan arah Stitch yang sudah disepakati. ENERGY 2 / RHYTHM 2 / MOTION 1. Nama, nominal dan tanggal membantu pengguna mengenali data; ID internal tidak membantu keputusan tersebut.

- Detail transaksi, kantong, kategori dan pengguna tidak menampilkan kolom ID, ID kantong, revisi atau master.
- Judul dialog, konfirmasi hapus dan baris pengguna tidak diberi akhiran nomor internal.
- Pilihan profil izin menggunakan nama yang tersedia dari server. Tidak ada input nomor profil; tidak ada profil yang dipilih otomatis.
- JSON diagnostik menyaring field ID secara rekursif, termasuk bentuk camelCase dan snake_case. Nominal, nama, nomor rekening dan data asli untuk API dipertahankan.
- Alamat request pada log dan clipboard menyamarkan ID dalam path serta menghapus parameter ID pada query.
- Pesan error, jawaban dan ringkasan persetujuan Tebby, detail proses, serta salinan percakapan tidak menampilkan ID meskipun izin API Logging aktif.
- Pencarian menggunakan nama, email, keterangan atau nomor rekening sesuai layarnya.
- Nomor rekening adalah informasi rekening yang dipakai pengguna, sehingga tetap tampil. ID internal tetap digunakan untuk request, relasi dan penyimpanan.

## Pemeriksaan ID dan interaksi

PASS: enam tes khusus lulus, mencakup:

- Penyaringan ID bertingkat, bentuk camelCase/snake_case, dan URL query/path; nominal dan nomor rekening tetap ada, objek asli tidak berubah.
- Detail pengguna dibuka pada tema terang dan gelap dengan debug serta JSON aktif; ID tidak ditemukan pada teks UI.
- Formulir tambah pengguna membuka pilihan bernama Kasir, memilihnya dan menyimpan; payload fixture tetap mengirim referensi profil yang benar tanpa menampilkannya.
- Log dibuka dan diperluas; body JSON tetap menampilkan nominal sementara ID hilang.
- Salin URL tidak mengirim ID ke clipboard; transkrip proses dan pesan error juga tidak memuat ID.
- Perubahan izin logging tidak pernah membuka kembali ID pada detail atau keluaran Tebby.

## Pemeriksaan aplikasi

PASS: analisis Flutter bersih. Rangkaian umum memiliki 73 tes lulus dan satu tes khusus flavor yang dilewati; tes tersebut dijalankan terpisah dengan flavor basic dan lulus. Total 74 tes lulus.

PASS: matriks layout, navigasi, formulir, laporan, percakapan dan keyboard lulus pada kedua tema, lebar 320–1024, landscape, dan pembesaran teks sampai 2x. Semua request tulis pada pengujian memakai backend tiruan; tidak ada perubahan ke akun nyata.

Interaksi diverifikasi pada renderer Flutter. Pengujian perangkat Android fisik tidak dilakukan.

## Pemeriksaan APK

PASS: kedua flavor release berhasil dibangun untuk ARM64, ARM32 dan x86_64. Enam APK terbaru berada di `dist/ifintract-no-ids-2026-12-02/`.

PASS: `apksigner verify --verbose` memverifikasi tanda tangan seluruh APK. Metadata paket menunjukkan release dengan target SDK 36 tanpa flag debuggable. Font lokal dan lisensi OFL ada pada masing-masing APK. Folder hasil menyertakan `APK_VERIFICATION.txt`, checksum SHA-256 dan log build/pengujian.

## Delivery Gate antislop

### Hard Gate

- R-02 PASS: salinan baru tidak memakai em dash; label Detail transaksi dan Detail pengguna memakai bahasa tindakan yang biasa.
- R-03 PASS: matriks layout ponsel/tablet/landscape/teks besar lulus; penghilangan baris tidak meninggalkan tinggi tetap atau ruang kosong.
- R-17 PASS: tidak menambah angka tampilan; nominal fixture dipertahankan oleh tes penyaringan.
- R-18 PASS: tidak ada testimonial atau identitas rekaan baru dalam produk.
- R-23 PASS: tidak membuat aset, logo, foto atau struktur navigasi baru.
- R-24 PASS: tujuan navigasi tetap route yang tersedia dan mengikuti permission.
- R-25 PASS: warna dan tipografi tetap memakai tema yang telah diukur; tes kontras kedua tema dan grafik lulus ulang.
- R-26 PASS: pilihan profil berdasarkan nama mengirim referensi yang benar; log, salin URL, dialog dan navigasi diuji.
- R-27 PASS: loading, error/retry, empty state dan account gate tetap lulus pada rangkaian aplikasi.
- R-28 PASS: tidak menambah FAQ.
- R-32 PASS: pengujian keyboard, Tab dan Escape tetap lulus; kontrol baru memakai CheckboxListTile dan ExpansionTile Material.
- R-33 PASS: perubahan ditulis langsung di source Dart; tidak ada skrip penulis ulang source untuk menerapkan fitur.
- R-34 PASS: dialog pengguna diuji pada kedua tema dengan logging aktif; matriks tema lulus ulang.
- R-35 PASS: enam tes khusus menjalankan interaksi yang tercatat di atas, ditambah rangkaian umum dan flavor basic yang lulus; enam APK release dibangun dan tanda tangannya diverifikasi.
- R-36 PASS: tidak menambah klaim keamanan, performa atau kepatuhan.
- R-37 PASS: arah visual Stitch dan dials tetap berlaku; tujuan perubahan informasi berasal langsung dari pengguna.
- R-38 PASS: nama profil berasal dari respons server, pilihan awal kosong, dan fixture hanya digunakan di pengujian.
- R-39 PASS: kontrol Material mempertahankan nama, role dan state; label ID yang dibuang juga hilang dari pohon widget. Aturan DOM/cursor tidak berlaku pada aplikasi native.
- R-40 PASS: tidak menambah media atau pemuatan font/jaringan; tidak mengklaim metrik performa yang tidak diukur.

### Purpose-Gate

- R-01 PASS: palet pinus/mint dan navy/amber tetap mengikuti referensi, tanpa warna dekoratif baru.
- R-04 PASS: ikon yang ada mempertahankan makna tindakan, tanpa ikon tambahan untuk menggantikan ID.
- R-06 PASS: Plus Jakarta Sans dan hierarki nominal tetap dipakai untuk informasi yang dibaca pengguna.
- R-07 PASS: tidak menambah pola latar.
- R-08 PASS: tidak menambah panah dekoratif.
- R-09 PASS: badge status tetap memakai data nyata; ID tidak diganti dengan badge.
- R-10 PASS: tidak menambah blur.
- R-12 PASS: tidak menambah bayangan.
- R-13 PASS: tidak menambah glow.
- R-14 PASS: susunan kartu mengikuti data yang tersisa; detail memakai daftar atribut yang bermakna.
- R-19 PASS: hanya transisi interaksi Material pada pemilih profil; tidak ada loop animasi baru.
- R-22 PASS: tidak membuat ilustrasi baru.

### Liveliness

- PASS: ENERGY 2 / RHYTHM 2 / MOTION 1 dinyatakan dan dipertahankan.
- PASS: komposisi tetap mengikuti dials dengan hero, daftar, formulir dan dialog yang berbeda peran.
- PASS: nama/nominal menjadi fokus detail setelah ID dibuang.
- PASS: jarak mengikuti isi; divider hanya muncul di antara atribut yang benar-benar tampil.
- PASS: aksen utama tetap hijau atau amber sesuai tema.
- PASS: identitas logo daun dan motif hero dipertahankan.
- PASS: Design Read tercatat pada dokumen ini dan arah visual proyek.

### Craftsmanship dan Quality Locks

- C-1 PASS: ID dibuang karena tidak membantu pengguna mengenali catatan; nama, tanggal dan nominal diprioritaskan.
- C-2 PASS: pilihan profil bernama dan salin URL lulus tes interaksi; izin request tetap diperiksa.
- C-3 PASS: tidak ada bagian baru untuk menggantikan ruang ID.
- C-4 PASS: matriks tema, ukuran, teks besar, kondisi data dan keyboard lulus.
- C-5 PASS: tidak menambah klaim atau data rekaan pada produk.
- R-05 PASS: struktur aplikasi mengikuti pencatatan keuangan yang sudah ada.
- R-11 PASS: radius komponen mengikuti sistem yang sudah ada.
- R-15 PASS: label tindakan Tambah, Buat user, Tutup dan Salin URL tetap menyebut tindakan sebenarnya.
- R-16 PASS: tidak menambah istilah promosi atau copy pengisi.
- R-20 PASS: identitas visual iFintract tetap dipertahankan.
- R-21 PASS: pilihan terang, gelap dan mengikuti perangkat tetap tersedia.
- R-29 PASS: tidak menambah warna di luar palet yang sudah digunakan.
- R-30 PASS: tidak memperkenalkan peniruan produk lain.
- R-31 PASS: alasan penghilangan ID dan pemilihan informasi pengganti tercatat pada awal dokumen.
