# Gateway iFintract di Cloudflare

Gateway dipublikasikan ke **https://ifintract-ai-gateway.bloksbgt.workers.dev**. Akses root menampilkan status layanan; `/__akun/ai/config` menampilkan kesiapan tanpa key. Worker menggantikan proses gateway port 3001 di laptop. Backend keuangan dan provider 9router tetap merupakan layanan terpisah yang harus online dan dapat dijangkau.

| Komponen | Nilai deployment |
|---|---|
| Worker | `ifintract-ai-gateway` |
| Gateway HTTPS | `https://ifintract-ai-gateway.bloksbgt.workers.dev` |
| Backend yang diizinkan | `https://dev-ifintrack.rafaelvito.online` |
| Provider | `https://router-v2.rafaelvito.online/v1` |
| Model default | `iFintrack` |
| Secret key provider | Binding `AI_ROUTER_KEY` |
| Ledger tindakan | SQLite Durable Object `ApprovalLedger` |

## Pemakaian aplikasi

APK cloud v1.4.3 memakai gateway HTTPS tersebut sebagai default. Pilihan lama `http://192.168.100.210:3001` dimigrasikan sekali; token login backend dipertahankan. Penanda migrasi mencegah pengaturan kustom yang dipilih setelahnya ditimpa pada restart. Preferensi gateway kosong tetap berarti dinonaktifkan.

APK v1.4.2 sebelumnya juga dapat dipakai: buka Pengaturan, isi **Alamat gateway aplikasi** dengan origin HTTPS di atas, lalu simpan. Jangan isi field gateway dengan path `/v1` atau `/__akun/ai/config`. Field **URI 9router** tetap berisi URL provider `/v1`, dan model tetap dipilih lewat Ambil model/Pilih model. Kontrol teknis mengikuti izin API Logging.

Source dan CI sekarang memakai gateway Cloudflare secara default. Rilis cloud tidak mengizinkan cleartext HTTP; build pengembangan LAN dapat memakai opt-in yang dijelaskan di panduan environment.

## Deployment ulang

Konfigurasi nonrahasia ada di `ai_gateway/wrangler.jsonc`. CLI Wrangler dipin dalam package-lock. Dari `ai_gateway/`:

```sh
npm ci --ignore-scripts
npm test
npm run test:cloudflare
npx wrangler deploy --dry-run
npm run cf:deploy
```

Untuk mengganti key, gunakan `npx wrangler secret put AI_ROUTER_KEY` dan masukkan nilai secara privat. Key tidak menjadi var publik, source, atau Dart define. Deploy kode mempertahankan Secret yang sudah terpasang. `AI_ROUTER_URL`, `AI_MODEL`, dan `AKUN_BACKEND_ALLOWLIST` diatur sebagai vars.

Origin provider tambahan dapat memakai var `AI_CUSTOM_URL`, `AI_CUSTOM_MODEL`, `AI_CUSTOM_AUTH_HEADER`, `AI_CUSTOM_AUTH_PREFIX`, serta Secret `AI_CUSTOM_KEY`. Tambahkan var yang dibutuhkan pada konfigurasi Wrangler sebelum deploy. Gateway hanya mengirim key ke origin yang sesuai; pilihan per perangkat tidak mengubah konfigurasi bersama. Hanya provider OpenAI-compatible yang sesuai kontrak `/models` dan `/chat/completions` yang didukung pemilih ini.

Backend LAN 9090/9091 tidak diizinkan dalam deployment publik. Backend lain perlu origin HTTPS yang dikelola dan perubahan allowlist di server.

## Penyimpanan dan keamanan eksekusi

Node HTTP adapter Workers memakai handler gateway yang sama dengan Node lokal. Redirect backend/provider diperiksa manual karena runtime edge tidak mendukung mode redirect `error`; redirect tidak diikuti.

Preview tidak menulis data bisnis. Untuk eksekusi yang disetujui, Worker memeriksa sesi, izin AI dan resource, kemudian mengarahkan request ke Durable Object berdasarkan hash target dan token. Token tidak disimpan dalam database. Ledger menyimpan request ID, hash parameter, status pending, dan hasil respons. Klaim pending dicatat sebelum operasi backend. Pengulangan dengan ID sama memakai hasil yang tersimpan; parameter berbeda ditolak. Pending yang belum pasti tidak menjalankan POST kedua.

Ledger bertahan ketika instance dibuat ulang. Catatan dibatasi 500 per scope dan dipangkas setelah 24 jam; persetujuan tindakan sendiri kedaluwarsa dalam 15 menit. Sistem tidak menjamin exactly-once untuk ID permintaan baru atau kegagalan backend yang tidak menyediakan idempotensi. Setelah hasil tidak pasti, periksa data sebelum membuat tindakan baru.

Respons yang diambil dari ledger difilter kembali menurut izin API Logging saat permintaan ulang. Pencabutan izin tidak dapat dilewati dengan membaca respons lama yang sebelumnya memuat detail diagnostik. Header internal ditetapkan Worker dari profil backend, menggantikan klaim klien.

Observability otomatis dinonaktifkan. Secret, `.dev.vars`, cache `.wrangler`, serta bundle `.worker-build` diabaikan Git dan ditolak pemeriksaan repository CI. Secret lokal hanya dipakai untuk upload melalui CLI, bukan disertakan dalam bundle.

## Hasil verifikasi

- Worker publik: config HTTP 200, provider siap, model `iFintrack`.
- Tanpa sesi: HTTP 401; backend tidak dikenal: HTTP 403; token uji yang tidak valid ditolak HTTP 401 oleh pemeriksaan backend.
- Workerd lokal dengan backend/provider sintetis: models, streaming NDJSON, preview, persetujuan, eksekusi, pengulangan request dan penolakan perubahan parameter lulus. Request yang sama hanya menghasilkan satu penulisan fixture.
- Ledger SQLite: status pending/hasil bertahan saat objek direkonstruksi; konflik, batas 500 dan pemangkasan diuji.
- 15 tes Node, 2 tes ledger, 4 tes CI lulus. Flutter analyze bersih; 60 tes varian notifikasi lulus dengan satu tes khusus basic dilewati; empat tes basic terkait migrasi, izin, panel model dan fitur flavor lulus.
- Migrasi gateway tidak menghapus token backend, mempertahankan penanda migrasi, dan tetap dapat menyimpan pilihan gateway kustom/kosong.

Bukti deployment, probe publik, log dan checksum artefak ada di `dist/qa/cloudflare-2026-11-06/`. Tidak ada transaksi atau konteks keuangan akun nyata yang dikirim dalam probe. Chat dengan login akun asli dan perangkat S24 fisik belum diuji pada deployment ini. Ketersediaan backend/provider dan batas paket Cloudflare tetap berlaku; tidak ada perubahan paket billing atau DNS domain khusus dilakukan.
# Status v1.5

Gateway dalam dokumen ini merupakan deployment historis v1.4. Android v1.5 memakai agent-service Cloudflare proyek web langsung, tanpa memanggil Worker gateway ini. Lihat [CHATBOT_AGENT_SERVICE.md](CHATBOT_AGENT_SERVICE.md). Worker lama tidak dihapus dari akun Cloudflare karena aplikasi lain mungkin masih memakainya.
