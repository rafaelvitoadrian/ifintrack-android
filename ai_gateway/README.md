# Gateway chatbot iFintract mobile

Deployment publik sudah tersedia di `https://ifintract-ai-gateway.bloksbgt.workers.dev`. Key berada dalam Cloudflare Secret dan tindakan yang disetujui dilindungi ledger SQLite Durable Object. [Panduan deployment](../docs/CLOUDFLARE_DEPLOYMENT.md) menjelaskan konfigurasi cloud; petunjuk port 3001 di bawah tetap berlaku untuk pengembangan lokal.

`POST /__akun/ai/models` menyediakan katalog model dengan pemeriksaan izin API Logging. Pilihan URI/model dikirim per permintaan chat, tanpa mengubah konfigurasi global. Key hanya dipakai untuk origin yang telah dikonfigurasi; lihat [panduan pengaturan router](../docs/ROUTER_SETTINGS.md).

Gateway Node.js terpisah, tanpa Mastra, untuk Flutter. Default port3001; backend default adalah `https://dev-ifintrack.rafaelvito.online`, dengan origin LAN9090/9091 untuk pengembangan. Aplikasi menampilkan persetujuan konteks keuangan sebelum chat pertama per sesi dan gateway.

## Jalankan

Gunakan Node.js 22+, jalankan `npm ci`, lalu `npm start` dari folder ini. Biarkan gateway berjalan selama chatbot dipakai ponsel. Gateway menggunakan `0.0.0.0:3001` dan dapat diubah melalui `AKUN_AI_BIND`/`AKUN_AI_PORT`. `AKUN_BACKEND_ALLOWLIST` membatasi host backend, dipisahkan koma. Ponsel memakai alamat LAN PC, bukan localhost ponsel.

Konfigurasi router privat berada di `.secrets/ai.env`; file ini diabaikan Git dan Graphify serta berada di luar folder Flutter yang dibangun menjadi APK. Token tidak boleh dipindahkan ke source Dart, `--dart-define`, asset, atau file laporan. Konfigurasi aktif menggunakan endpoint `https://router-v2.rafaelvito.online/v1` dan model alias `iFintrack`. Salin `ai.env.example` ke `.secrets/ai.env` di server Anda, lalu isi API key secara privat. Environment proses mengalahkan isi file, sehingga periksa override deployment saat mengganti router. Konfigurasi tidak mengaktifkan mode Mastra atau vision.

## Kesetaraan dengan web

Modul dalam `vendor/` disalin dari source lokal `akunkeuangan-web-react`: gateway AI, katalog dan validasi MCP, header backend, serta parser transaksi streaming. Perubahan mobile mencakup dukungan array mentah/data wrapper, normalisasi ID, batas 8 MiB/5.000 transaksi per rekening, sampel 30 transaksi, progress NDJSON, kontrak JSON DeepSeek, dan pembatalan request yang terisolasi. Ringkasan diberi tanda parsial bila pembacaan dibatasi; jangan memperlakukan subtotal sebagai total riwayat lengkap.

`POST /__akun/ai/chat-stream` memverifikasi profil izin lalu memuat konteks milik pemanggil dari backend. `POST /__akun/ai/mcp` menyediakan preview dan eksekusi tindakan. Preview tidak menulis. Eksekusi memerlukan fingerprint, masa berlaku, request ID, kesesuaian sesi, kepemilikan, dan izin Initiate untuk AI serta resource terkait. Tidak ada tool hapus, manajemen user, upload, atau settlement. Setiap tindakan disetujui eksplisit di UI; tidak ada auto-approval.

Hanya data proyeksi keuangan yang dikirim ke router. Password, salt/hash, dan token backend tidak menjadi prompt model. Detail proses berisi operasi aplikasi yang teramati, bukan penalaran internal model. Log hanya status/kode kegagalan dan panjang keluaran; tidak mencatat prompt, jawaban, token atau record keuangan.

`GET /__akun/ai/config` hanya menyediakan kesiapan, label/domain provider untuk persetujuan, alias model, dan status Mastra nonaktif. Path filesystem, lokasi file secret, dan konfigurasi provider lengkap tidak diteruskan. Respons `reasoning`/`reasoning_content` tidak dipakai sebagai jawaban saat konten final kosong.

## Tes

`npm test` menggunakan backend dan data sintetis, tanpa router eksternal atau perubahan bisnis nyata. Tes live terpisah ada di `flutter_app/tool/probe_chat.py`, memakai kredensial dari environment dan hanya menyiapkan preview MCP.

Jika router tidak tersedia, UI menampilkan pesan gagal dan tombol coba kembali. Jika hasil tindakan tulis belum terkonfirmasi, UI meminta pengguna memeriksa data terlebih dahulu dan tidak melakukan retry otomatis.


Backend HTTPS aplikasi yang diizinkan: https://dev-ifintrack.rafaelvito.online. Host lain tetap ditolak; gateway tetap memeriksa profil izin AI dan resource pada setiap permintaan. Jika AKUN_BACKEND_ALLOWLIST diatur, daftar environment menggantikan default dan harus menyertakan domain deployment ini.
