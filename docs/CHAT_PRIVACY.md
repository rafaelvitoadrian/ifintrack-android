# Privasi tampilan chatbot

Izin diagnostik adalah level View (atau lebih tinggi) fungsi `API Logging` dari profil aktif backend. Gateway membaca ulang profil setiap POST; `diagnostics` dari client tidak dipercaya. Izin memulai chat dan menulis rekening/kategori/transaksi tetap terpisah.

## Jalur yang dilindungi

- Gateway `presentation.cjs` memproyeksikan jawaban non-diagnostik: tidak mengirim traceId, usage, provider, ms, ID rekening pada daftar ringkasan, atau daftar unavailableAccounts yang berisi ID.
- Prompt model menyatakan ID hanya boleh dipakai dalam arguments tool, tanpa metadata/JSON pada answer. Output teknis berupa JSON/kode atau istilah ID internal ditahan dengan pesan ramah; UUID diganti penanda referensi tersembunyi.
- MCP preview memakai nama rekening dan kategori yang diperoleh prepare() dari data milik sesi. Raw JSON text content yang menduplikasi preview dihapus untuk non-diagnostik. recordId, scope dan previous internal dihapus. Nilai ID dalam arguments, fingerprint dan expiresAt tetap menjadi kontrak mesin untuk persetujuan dan eksekusi, tidak dirender.
- Flutter memproyeksikan teks lagi tepat saat dirender dan disalin, menyaring baris ID/referensi dari approval, menutup model/detail proses untuk pengguna non-diagnostik. Pencabutan izin membersihkan riwayat diagnostik di memori; detail lama tidak dipertahankan pada layar.
- Error backend/provider tidak pernah ditempel mentah ke bubble. Rahasia router tidak menjadi prompt maupun respons; token login hanya dipakai oleh gateway ke backend.
- Nama dan nominal transaksi adalah isi bisnis, bukan metadata. Filter teks ini menahan pola teknis eksplisit; bukan klasifikasi sempurna terhadap semua kemungkinan rahasia yang sengaja ditulis pengguna dalam teks bebas. Jangan menyimpan password/API key dalam nama atau keterangan transaksi.

## Performa

Daftar bubble memakai ListView.builder agar Markdown di luar viewport dibuat sesuai kebutuhan. Riwayat tetap memiliki batas 80 pesan dan 40 item konteks yang sudah ada. Timer detail proses berhenti setelah operasi selesai. Tidak menambahkan dependency.

## Pengaturan gateway

API_GATEWAY_HOST yang kosong membuat chatbot menampilkan instruksi mengisi alamat gateway di Pengaturan, tanpa mencoba request relatif. Production membutuhkan gateway HTTPS yang dikelola pemilik aplikasi. API key router hanya disimpan di konfigurasi server privat `ai_gateway/.secrets/ai.env`.

## Validasi

`node --test ai_gateway/test/*.test.cjs`: 8 tes lulus pada data sintetis (termasuk claim diagnostics palsu ditolak, akses log dari profil diterapkan, proyeksi preview tidak mengubah argumen persetujuan). Tes Flutter tambahan `test/chat_privacy_test.dart` memeriksa proyeksi teks/label. Parent menjalankan analyze dan tes Flutter terintegrasi.

## Persetujuan konteks keuangan

Sebelum pesan pertama per sesi dan gateway, bottom sheet Bahasa Indonesia mengungkap data rekening/kategori/transaksi, sampel, pesan/riwayat yang dibagikan melalui gateway ke penyedia AI. Nama penyedia dan hostname tujuan ditampilkan untuk keputusan pengguna. Batal tidak melakukan request chat. Persetujuan hanya di memori dan terikat host backend + token sesi + gateway; sesi/gateway berubah memerlukan persetujuan lagi.
