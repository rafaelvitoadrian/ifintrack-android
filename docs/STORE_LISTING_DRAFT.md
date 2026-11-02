# Draft listing Google Play — iFintract

Draft ini untuk ditinjau pemilik sebelum dimasukkan ke Play Console. Deskripsi harus sesuai varian dan fitur yang benar-benar tersedia pada rilis final. Belum ada pengajuan atau publikasi dilakukan.

## Nama aplikasi

iFintract

Untuk listing varian notifikasi yang terpisah: **iFintract Notifikasi**. Jangan menggunakan nama atau logo bank seolah aplikasi diterbitkan bank tersebut.

## Deskripsi singkat

Catat transaksi, kelola kantong, dan pahami arus keuangan harian Anda.

Panjang: 70 karakter, termasuk spasi dan tanda baca; batas deskripsi singkat Google Play 80 karakter.

## Deskripsi lengkap — varian basic

iFintract membantu Anda mencatat pemasukan dan pengeluaran, mengelola kantong keuangan, serta melihat ringkasan transaksi sesuai periode yang dipilih.

**Kelola transaksi dan kategori**

Tambahkan dan perbarui transaksi, pilih kategori pemasukan atau pengeluaran, lalu cari catatan yang Anda perlukan.

**Pisahkan keuangan dalam kantong**

Pilih kantong aktif untuk melihat transaksi dan kategori yang terkait dengan kantong tersebut.

**Lihat laporan sesuai kebutuhan**

Gunakan periode harian, mingguan, bulanan, kuartalan, tahunan, seluruh riwayat, atau rentang tanggal. Buka rincian kategori dan tren untuk memahami pergerakan keuangan yang tercatat.

**Tanya asisten AI**

Ajukan pertanyaan tentang data keuangan milik akun Anda. Fitur ini memerlukan konfigurasi layanan AI, koneksi internet, serta izin akun yang sesuai. Konteks keuangan untuk chat dikirim melalui layanan AI yang dikonfigurasi pengelola. Usulan perubahan memerlukan persetujuan Anda sebelum disimpan.

**Tampilan terang dan gelap**

Pilih tema yang nyaman dan gunakan pengaturan ukuran teks perangkat. Informasi diagnostik teknis hanya tersedia bagi akun yang memiliki izin terkait.

Untuk menggunakan aplikasi, Anda memerlukan akun pada layanan iFintract yang disediakan pengelola. Fitur yang tersedia mengikuti profil izin akun. Koneksi internet diperlukan untuk memuat dan menyimpan data server. Ringkasan laporan dan AI mengikuti data yang berhasil dibaca; aplikasi menampilkan penanda ketika data belum lengkap.

## Tambahan khusus varian notifikasi

Tambahkan paragraf berikut hanya pada listing **iFintract Notifikasi** setelah fitur dan disclosure rilis final diperiksa:

Dengan persetujuan Anda, iFintract dapat membaca notifikasi transaksi dari aplikasi bank yang didukung untuk menyiapkan draf pencatatan. Periksa nominal dan keterangan, tentukan rekening serta kategori, lalu setujui penyimpanannya. Draf dapat disimpan di perangkat untuk dilanjutkan nanti. Akses notifikasi diaktifkan melalui pengaturan Android dan dapat dimatikan kembali.

Jangan menambahkan paragraf tersebut ke listing basic. Sebutkan bank yang didukung hanya setelah pengujian pada aplikasi bank dan perangkat yang sesuai selesai; jangan menjanjikan semua format notifikasi dapat dikenali atau semua duplikat pasti tersaring.

## Catatan rilis awal yang diusulkan

- Pencatatan pemasukan dan pengeluaran dengan kategori.
- Pengelolaan kantong dan laporan berdasarkan periode.
- Rincian transaksi yang lebih mudah dibaca serta tema terang dan gelap.
- Asisten AI sesuai konfigurasi layanan dan izin akun.
- Animasi ringan dan penataan ulang kontrol untuk layar kecil.

Hapus poin yang belum tersedia dalam bundle yang diajukan. Tambahkan fitur draf notifikasi hanya untuk varian notifikasi. Cocokkan nomor versi catatan rilis dengan `flutter_app/pubspec.yaml` dan AAB final; jangan menyalin nomor versi lama secara otomatis.

## Data dan aset yang harus diisi pemilik

| Isian | Tindakan sebelum submit |
| --- | --- |
| Identitas developer | Gunakan nama pengelola dan identitas developer yang sudah diverifikasi di Play Console. |
| Email dukungan | Isi alamat aktif yang akan menangani pertanyaan dan permintaan data pengguna. |
| Website dan privasi | Publikasikan URL HTTPS kebijakan privasi final dengan kontak, alur data AI, retensi, dan penghapusan yang sesuai operasi nyata. |
| Penghapusan akun/data | Sediakan URL web dan alur dalam aplikasi yang memenuhi kebijakan serta benar-benar menghapus data terkait di backend. |
| Paket listing | Tetapkan basic `com.vito.ifintract.basic` atau notifikasi `com.vito.ifintract` sebelum publikasi pertama. Keduanya merupakan aplikasi/listing berbeda. |
| Kategori | Tinjau kategori Keuangan dan deklarasi fitur finansial sesuai fungsi pencatatan/pengelolaan yang tersedia. |
| Akses peninjau | Berikan akun khusus review, instruksi login, server dan AI yang dapat diakses reviewer, serta contoh alur dengan data uji. |
| Data safety | Isi sesuai data backend, gateway dan penyedia AI; sertakan data notifikasi bank hanya untuk varian yang memakainya. |
| Audiens dan iklan | Jawab kuesioner Play Console sesuai implementasi final dan sasaran pengguna yang ditentukan pemilik. |
| Ikon dan gambar | Siapkan ikon 512 × 512 px dan feature graphic sesuai persyaratan Play Console. Gunakan screenshot rilis final dengan data sintetis; hindari email, saldo, rekening, ID dan rahasia milik pengguna nyata. |
| Distribusi | Tentukan negara, harga dan jadwal setelah persyaratan akun developer, pengujian serta review dipenuhi. |

Lihat `GOOGLE_PLAY.md` untuk blokir rilis, `PRIVACY_POLICY_DRAFT.md` untuk draft kebijakan, dan `ENVIRONMENT_WINDOWS.md` untuk environment build. Listing ini tidak menyatakan aplikasi telah lulus review, bebas malware, atau memiliki hubungan resmi dengan bank.
