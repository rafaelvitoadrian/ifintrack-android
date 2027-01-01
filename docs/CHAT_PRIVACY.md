# Privasi chatbot v1.5

Android berkomunikasi langsung dengan agent-service Cloudflare proyek web. Default origin dan kontrak dijelaskan di [CHATBOT_AGENT_SERVICE.md](CHATBOT_AGENT_SERVICE.md). Gateway v1.4 tidak dipanggil lagi.

Config publik diperiksa tanpa token atau host backend. Sebelum memuat percakapan atau mengirim pesan/lampiran untuk pertama kali per sesi, layar persetujuan menjelaskan data yang diproses serta hostname agent-service. Batal tidak memanggil endpoint chat/threads. Persetujuan berada di memori dan terikat backend, token sesi, serta origin agent-service.

REST/SSE terautentikasi mengirim Bearer token backend dan header `x-akun-target` melalui HTTPS, tanpa mengikuti redirect. Agent-service memverifikasi pemilik sesi/thread dan mengambil konteks keuangan melalui tools yang dibatasi server. Token/key tidak berada di body pesan atau prompt. Key provider hanya dikelola deployment server web.

Mode awal `ask` meminta tinjauan setiap perubahan. `auto` mengizinkan penambahan otomatis; `full` juga mengizinkan edit sesuai izin. Memilih mode otomatis memerlukan konfirmasi, berlaku untuk chat ini dan usulan baru saja. Client memeriksa izin AI serta resource; server tetap menentukan akses dan status eksekusi. POST perubahan tidak dicoba ulang otomatis. Jika hasil belum pasti, pengguna memeriksa status proposal yang sama sebelum tindakan lain.

Teks, judul, ringkasan proposal, pesan error dan isi clipboard menyembunyikan JSON/kode, label ID/referensi serta pola teknis eksplisit untuk semua pengguna, termasuk yang memiliki izin API Logging. Izin logging tetap mengatur akses ke rincian proses yang sudah disaring. Metadata tool tidak dirender sebagai JSON. Bagian reasoning dibuang dari stream dan riwayat, termasuk bagi pengguna diagnostik. Filter bukan klasifikasi sempurna semua rahasia dalam teks bebas; jangan menaruh password/key dalam nama atau keterangan transaksi.

Riwayat pesan disimpan agent-service, bukan file lokal Flutter. Perangkat menyimpan ID thread terpilih per backend/identitas/origin, tanpa menyimpan token dalam key preferensi itu. Menu hapus chat memanggil penghapusan thread, pesan dan lampiran server sesuai kontrak web; tidak menghapus transaksi keuangan. Android hanya menampilkan maksimal80 pesan dan20 thread sekaligus.

Lampiran dipilih pengguna lewat Android Storage Access Framework, tanpa izin membaca seluruh penyimpanan. Ukuran maksimal5MB, PDF maksimal10 halaman. Foto diperiksa resolusi/jenisnya lalu diperkecil; halaman PDF scan dirender hanya bila diminta server. File PDF sementara berada di cache privat dan dibersihkan setelah proses. Server menentukan retensi lampiran; source web saat pemeriksaan menetapkan masa berlaku7 hari. Pengelola harus memastikan pembersihan server dan kebijakan retensi produksi sesuai praktik sebenarnya.

Dikte memakai dialog layanan suara Android. Teks masuk ke composer untuk diperiksa; tidak dikirim otomatis. Layanan pengenal suara sistem dapat memproses audio sesuai pengaturan perangkat. Aplikasi tidak menambah izin mikrofon atau notifikasi untuk fitur ini. Varian basic tetap tanpa listener dan izin notifikasi bank.

Jawaban Tebby tidak pernah memuat gambar dari alamat lain (`widgets/ai_markdown.dart`). Tanpa itu, teks titipan di nama transaksi atau struk dapat membuat model menulis alamat gambar berisi data keuangan, yang langsung dibuka aplikasi. Di Android 13 ke atas, pratinjau di daftar aplikasi terakhir juga tidak menampilkan isi layar.

Pengujian ada pada `ai_markdown_test.dart`, `agent_service_test.dart`, `chat_privacy_test.dart`, `chat_media_test.dart`, dan `chat_test.dart`. Kontrak dan interaksi menggunakan fixture sintetis; tidak membuktikan semua kebijakan retensi server atau hasil review Google Play.
