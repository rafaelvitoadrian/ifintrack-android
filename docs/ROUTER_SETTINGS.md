# Pengaturan URI dan model 9router

Dokumen historis untuk v1.4. Mulai v1.5, pengaturan router per perangkat dihapus dan Android memakai agent-service web langsung. Ikuti [CHATBOT_AGENT_SERVICE.md](CHATBOT_AGENT_SERVICE.md); model dan key dikelola oleh server tersebut.

Pembaruan v1.4.3: gateway default sudah berpindah ke [Cloudflare](CLOUDFLARE_DEPLOYMENT.md). Instruksi gateway PC dalam dokumen ini berlaku untuk APK lokal v1.4.2; field URI provider/model tetap sama.

Di iFintract v1.4.2, buka **Pengaturan → Router chatbot**. Menu mengikuti izin **API Logging**, seperti pengaturan gateway dan diagnostik lainnya.

1. Isi **URI 9router**, misalnya `https://router-v2.rafaelvito.online/v1`.
2. Tekan **Ambil model** untuk membaca `/models` melalui gateway aplikasi.
3. Tekan **Pilih model**, cari nama/model ID, lalu pilih hasilnya.
4. Tekan **Simpan URI dan model**. Pilihan disimpan pada perangkat ini dan dipakai untuk chat berikutnya.

**Alamat gateway aplikasi** tetap terpisah: APK lokal memakai `http://192.168.100.210:3001`. Mengganti URI provider tidak memindahkan gateway dari PC. PC/gateway harus aktif dan dapat dijangkau ponsel.

## Daftar model

Pengambilan pada 5 November 2026 menghasilkan **105 model**. Snapshot lengkap berada di `dist/9router-models-2026-11-05.json`. Contoh ID yang benar-benar dikembalikan:

- `iFintrack`
- `Astra`
- `DeepSeek-TipRouter`
- `ds/deepseek-v4.1-flash`
- `gemini/gemini-3.8-flash`
- `koding/claude-haiku-4-5-20251001`
- `koding/gpt-6.1-sol`
- `ollama/qwen3.5`

Daftar dibaca dari provider, bukan daftar statis dalam APK. Model dapat berubah atau mempunyai kuota/kemampuan berbeda. Pengambilan katalog tidak menguji inferensi setiap model.

## Key dan domain baru

API key tetap di `ai_gateway/.secrets/ai.env`. APK hanya menyimpan URI dan model. Gateway menerima pilihan per permintaan, tanpa mengubah konfigurasi bersama atau key server. Mengganti pilihan membatalkan konteks chat UI lama dan meminta persetujuan konteks lagi sebelum chat berikutnya.

Gateway hanya mengirim key ke origin yang sudah mempunyai kredensial di server. Mengganti path pada origin yang sama diperbolehkan. Domain lain ditolak dengan petunjuk konfigurasi agar key router lama tidak terkirim ke domain sembarang.

Untuk pindah deployment utama, pengelola mengubah `ai.ninerouter.base-url` dan `ai.ninerouter.api-key` pada file privat lalu memulai ulang gateway. Satu origin tambahan dapat disiapkan menggunakan `ai.custom.base-url`, `ai.custom.api-key`, `ai.custom.auth-header`, dan `ai.custom.auth-prefix`, sambil mempertahankan `ai.provider=ninerouter` serta `ai.auto-fallback-to-custom=false`. Provider tambahan harus mendukung kontrak OpenAI-compatible `/models` dan `/chat/completions`. Pengguna lalu memilih URI dan modelnya melalui aplikasi. Konfigurasi rahasia tidak dimasukkan ke Git.

## Kontrak source

- `POST /__akun/ai/models`: body `{target, token, router: {baseUrl}}`. Gateway memverifikasi izin API Logging terbaru sebelum menghubungi provider. Respons `{models, baseUrl}` tidak memuat key. Redirect ditolak; timeout 20 detik; body maksimum 1 MiB dan katalog maksimum 1.000 ID unik.
- Chat biasa/streaming mengirim `{router: {baseUrl, model}}`. Gateway memilih kredensial berdasarkan origin dan menyalin konfigurasi untuk permintaan tersebut. Konfigurasi global tidak dimutasi.
- `SessionStore` menyimpan preferensi perangkat. `RouterSettings` menangani validasi, loading/error/kosong, pencarian, pemilihan, dan simpan. `AccessStore` memeriksa izin endpoint model; server memeriksanya ulang.
- Pengubahan URI membatalkan daftar lama. Simpan baru aktif setelah daftar untuk URI itu berhasil dibaca dan model yang dipilih ada dalam hasilnya.
- Sheet memakai sliver list yang dibuat saat diperlukan. Header/pencarian ikut dapat digulir saat keyboard atau landscape menyisakan ruang sedikit.

## Verifikasi dan gate perubahan

Direction: pengaturan keuangan dengan tema iFintract yang ada, ENERGY 2 / RHYTHM 2 / MOTION 2. Field URI berlabel, pengambilan terpisah dari simpan, nama model membungkus, dan pencarian membantu katalog panjang. Tidak ada aset atau navigasi baru.

| Gate | Status dan bukti |
|---|---|
| Hard Gate, R-02/03/25/26/27/32/34/35/39 | PASS: Material berlabel dalam dua tema; fetch–search–pilih–simpan dijalankan pada 320×568, 768×1024, dan 800×360 dengan teks 200%; tidak ada layout exception; loading/error/kosong ditangani. |
| Purpose Gate | PASS: token, ikon refresh/search dan tombol yang ada dipakai untuk aksi; wrap mengikuti lebar, tanpa dekorasi/motion baru. |
| Liveliness | PASS: dial mengikuti desain; simpan menjadi fokus, jarak memisahkan input/aksi/status, warna primer dan Poppins mempertahankan identitas. |
| Craftsmanship C-1 sampai C-5 | PASS: pola pengaturan mengikuti data provider; state direset saat URI berubah; pencarian dan penyimpanan nyata; katalog tidak diberi klaim kemampuan yang belum diuji. |
| Komentar kode | PASS: komentar baru menjelaskan batas pengiriman key ke origin yang dikonfigurasi, tanpa separator atau narasi deklarasi. Perubahan fungsi merupakan implementasi fitur yang diminta, bukan perapian komentar. |
| Layout mobile | PASS: aksi membungkus, input mengikuti panel, picker lazy/dapat digulir, SafeArea dan keyboard inset dipakai, kontrol Material mengikuti target sentuh tema. |

Log dan preview berada di `dist/qa/router-settings-2026-11-05/`. Tes gateway meliputi isolasi pilihan, penolakan origin lain/downgrade/kredensial URL, format katalog/header auth, dan penolakan sesi/izin sebelum kontak provider. Probe endpoint lengkap dengan profil izin sintetis dan router asli mengembalikan HTTP 200, 105 model, dan `iFintrack`; tidak ada data keuangan dikirim.

Hasil: Flutter analyze bersih; 59 tes varian notifikasi lulus dengan satu tes khusus basic dilewati; dua tes tambahan basic untuk panel/izin lulus; 15 tes gateway lulus. Input URI tidak valid, simpan yang dinonaktifkan, dan tombol tutup picker ikut diuji. Enam APK release v1.4.2 dibangun untuk ARM64/ARM 32-bit/x86_64 dan signature diverifikasi. Manifest basic tidak memuat listener atau izin notifikasi. Pemindaian literal key provider tidak menemukan kecocokan pada source yang masuk cakupan Git maupun isi keenam APK. Checksum ada di `dist/SHA256SUMS-v1.4.2.txt`.

Tidak ada pengujian akun backend asli atau S24 fisik dalam pekerjaan ini. Pengaturan baru memerlukan APK v1.4.2 dan gateway source terbaru. APK v1.4.1 sebelumnya tetap merupakan versi lama.
