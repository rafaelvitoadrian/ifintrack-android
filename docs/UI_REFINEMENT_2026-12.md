# Penyempurnaan tampilan, Desember 2026

Tema (hijau pinus dan krem, navy dan amber), Plus Jakarta Sans, logo dan navigasi bawah dipertahankan. Yang diubah adalah kepadatan, hierarki dan konsistensi. Setiap layar diperiksa dengan `no-ai-design-slop` setelah selesai.

## Komponen bersama

Semua layar memakai bagian yang sama, jadi tidak ada ukuran, warna atau radius khusus per layar.

| Komponen | Dipakai untuk |
| --- | --- |
| `RowGroup`, `AppRow` | Daftar: satu kartu dengan garis pemisah |
| `CashFlowCard`, `CashFlowFigures` | Pemasukan, pengeluaran dan selisih |
| `HeroCard`, `HeroAmount` | Saldo dan arus kas utama |
| `AppChoice`, `FilterChips` | Semua pilihan berbentuk pil |
| `AppSheet`, `showFormSheet`, `showDetailSheet`, `showOptionSheet` | Formulir, rincian dan pilihan |
| `PeriodBar` | Pemilih periode di Transaksi dan Laporan |
| `LoadingRows`, `EmptyState` | Memuat dan keadaan kosong |

Gerak memakai `AppMotion`: kartu mengecil saat ditekan, kerangka daftar berdenyut saat memuat, dan logo tumbuh sekali di layar masuk serta keadaan kosong. Semuanya berhenti bila pengguna mematikan animasi di HP.

## Catatan per layar

| Layar | Ditandai | Diubah |
| --- | --- | --- |
| Masuk | Ikon isi dan garis bercampur; ukuran teks khusus | Ikon seragam, ukuran dari tema, logo tumbuh sekali |
| Beranda | Panel di dalam panel, nama kantong berulang, satu kartu per transaksi | Tombol langsung di kartu saldo, satu ringkasan arus kas, daftar menyatu |
| Transaksi | Saringan memenuhi setengah layar, kotak berwarna bertumpuk, tanggal berulang | Periode dan urutan sebaris, baris dikelompokkan per hari, nominal rata kanan |
| Catat transaksi | Nominal kecil dan merah | Nominal besar dan netral, tombol simpan selalu terlihat |
| Kantong | Label berulang dan kartu terlalu besar | Satu baris per kantong; status hanya muncul bila tidak aktif |
| Kategori | Kotak jumlah mengulang saringan; ikon pensil di tiap baris | Jumlah masuk ke saringan; baris diketuk untuk membuka |
| Laporan | Kartu periode besar, donat 100%, kotak mirip kolom isian, angka terpotong | Pemilih periode satu baris, batang porsi, angka mengecil agar tetap sebaris, grafik mulai dari transaksi terakhir |
| Pengguna | Jarak dan pesan salah tidak konsisten | Memakai lembar formulir bersama |
| Lainnya | Ikon warna-warni dan menu samping yang isinya sama | Satu daftar polos; menu samping dihapus |
| Pengaturan | Baris akun dan tindakan berbeda gaya | Baris seragam; tambah Ganti kata sandi |
| Pilih kantong | Kartu per kantong | Daftar menyatu dengan tanda kantong aktif |
| Notifikasi bank | Judul ganda; nominal tidak rata | Satu judul, nominal rata kanan |
| Tebby | Kepala layar sempit dengan tiga ikon di kiri | Judul mendapat ruang; riwayat dan chat baru pindah ke kanan |

## Keamanan akun

- Keluar kini juga mengakhiri sesi di server, untuk semua perangkat. Bila server tidak terjangkau, sesi di HP tetap dihapus.
- Ganti kata sandi memerlukan kata sandi saat ini dan minimal 12 karakter. Setelah berhasil, pengguna masuk ulang.

Tampilan diperiksa lewat rendering tes, bukan di HP.
