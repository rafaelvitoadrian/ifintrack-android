# Audit UI, performa dan gerakan — v1.4.0

Audit source seluruh screen/widget Flutter, 29 Oktober 2026. Tampilan mengikuti Poppins lokal, cream/green serta navy/amber.

## Temuan dan tindakan

| Area | Temuan | Tindakan |
|---|---|---|
| Kartu saldo dan logo login | Permintaan gerakan 3D tanpa biaya aset/model besar | DepthMotion memakai transform perspective singkat240ms, satu RepaintBoundary, tanpa timer/repeat/blur/model/network asset. Sentuh memberi kemiringan kecil dan kembali; tidak mengambil alih scroll/tombol |
| Aksesibilitas gerak | Gerakan dapat mengganggu sebagian pengguna | disableAnimations, accessibleNavigation, TickerMode serta lifecycle menghentikan animasi. Tidak ada animasi idle |
| Chat panjang | Seluruh bubble dibuat saat build | ListView.builder membangun bubble sesuai viewport |
| Kantong/kategori/inbox bank/laporan kategori | Banyak row dibangun bersamaan | 30row awal, tombol tambahan eksplisit. Pencarian tetap seluruh dataset |
| Transaksi/laporan transaksi | Sudah memiliki paging30 | Dipertahankan; agregasi memakai dataset/cache model |
| Beranda | Lihat semua memiliki area sentuh menyusut | Minimum48×48 dan padded touch target |
| Tombol outline/teks | Tinggi tidak sama | Minimum48 di tema dan aksi utama yang diaudit |
| Ikon kategori | Posisi dan batas perlu konsisten | Tile44, glyph22 tengah; ikon kategori48 pada baris kategori; spacing/padding mengikuti token |
| HTTP debug | Menyimpan respons bahkan pengguna tanpa izin | Tidak ada log emit tanpa API Logging+debug; tampilan diagnostic mengikuti izin backend terkini |
| JSON/detail teknis | force/raw preference dapat melewati batas role | Gate terpusat di JsonViewer, RawJsonSection, KvList, pesan error dan layar pengaturan/user/chat |

## Yang sudah ringan

Tidak ditemukan BackdropFilter, engine3D, model3D, video background, blur layar penuh, atau asset gambar jaringan di UI utama. Vektor Canvas dan dua berkas font lokal dipertahankan. Tab dimuat saat dibuka dan TickerMode membatasi tab tersembunyi. Request cache mendeduplikasi pembacaan per akun; dashboard/report menyimpan hasil model agar tidak mengagregasi ulang saat scroll.

## Bukti dan batas

21st search Tilt/Optimized Tilt Card dipakai sebagai inspirasi gerak; implementasi native Flutter dengan primitive proyek. CLI21st review memeriksa0 file Dart; angka0 finding bukan bukti bebas cacat. Validasi memakai Flutter analyze, tes widget matrix, tes idle/reduced motion/taps, regresi izin dan pemeriksaan artifact release.

Tidak mengklaim angka FPS, konsumsi baterai, atau semua ponsel lancar berdasarkan emulator/tes widget. Profil frame/raster di perangkat fisik kelas rendah tetap menjadi pemeriksaan sebelum rilis. Perubahan membatasi sumber beban yang terbukti dari source; biaya jaringan backend/AI terpisah dari render.
