# Draft kebijakan privasi iFintract

**Draft internal; belum boleh dipublikasikan sebelum pengelola melengkapi identitas, kontak, retensi dan proses penghapusan di bawah.**

Pengelola: [NAMA BADAN/PENGELOLA]. Kontak: [EMAIL DUKUNGAN]. Berlaku sejak: [TANGGAL]. Aplikasi: iFintract. URL kebijakan publik: [URL HTTPS].

iFintract membantu pengguna mencatat rekening, kategori, transaksi dan laporan keuangan. Backend memproses identitas login dan data keuangan yang pengguna kirim. Sesi disimpan di penyimpanan privat aplikasi; data login tidak menjadi prompt model AI. Penyimpanan lokal memiliki jalur fallback privat ketika Android Keystore tidak berfungsi, sehingga pengelola harus menilai pengamanan perangkat dan retensi yang sesuai.

Chatbot opsional mengirim pesan, lampiran PDF/foto yang dipilih, serta konteks rekening, kategori dan transaksi yang diperlukan melalui agent-service Cloudflare ke penyedia AI yang dikonfigurasi pengelola. Riwayat chat tersimpan di server dan dapat dihapus melalui menu chat. Provider/model, pemrosesan dokumen dan retensi harus diungkapkan sesuai deployment aktual. Password dan token autentikasi backend tidak menjadi prompt provider. Mode awal meminta persetujuan setiap perubahan. Pengguna dapat mengaktifkan mode penambahan atau tambah/edit otomatis per chat sesuai izin akun. Catat dengan AI mengirim catatan yang ditulis pengguna beserta nama kategori kantong melalui jalur yang sama; hasilnya baru disimpan setelah disetujui. Dikte menggunakan layanan suara sistem Android dan hasil teks diperiksa sebelum dikirim.

Varian dengan notifikasi dapat membaca notifikasi dari aplikasi bank yang didukung setelah pengguna mengaktifkan akses notifikasi. Aplikasi mengekstrak nominal dan keterangan transaksi, menyediakan peninjauan rekening/kategori, dan menyimpan draf lokal untuk dilanjutkan. Pengelola harus menjelaskan retensi draf, pengiriman yang telah disetujui dan cara mematikan akses. Varian basic tidak membawa listener bank.

Tujuan pemrosesan: menjalankan fitur akun/laporan/chat yang diminta, verifikasi akses, pemulihan draf dan diagnosis sesuai izin. Data tidak boleh dipakai untuk tujuan yang tidak diungkapkan. Pernyataan penjualan data, iklan dan analitik harus mengikuti praktik pengelola sebenarnya; jangan mengisi klaim hanya dari template.

Retensi backend: [JANGKA WAKTU DAN DASAR]. Retensi gateway/provider: [JANGKA WAKTU/KEBIJAKAN PROVIDER DAN LINK]. Penghapusan: [LANGKAH DI APLIKASI], [URL WEB], [EMAIL KONTAK], waktu penyelesaian [WAKTU], pengecualian retensi [JENIS DAN ALASAN]. Pengelola wajib menyediakan mekanisme yang benar-benar menghapus data terkait sebelum mengisi bagian ini.

Pengguna dapat mencabut akses notifikasi melalui pengaturan Android dan menghapus data lokal dengan kontrol aplikasi/perangkat. Penghapusan lokal tidak otomatis menghapus akun/data backend. Detail hak pengguna, keamanan transport TLS, pembaruan kebijakan dan mekanisme keluhan perlu ditulis sesuai wilayah layanan serta praktik operasi aktual.
