# Chatbot Tebby v1.5

Android mengikuti chatbot aktif pada `C:/Users/LENOVO/Documents/Code/vue/akunkeuangan-web-react`: `FinanceAgentChat.jsx`, `ChatChrome.jsx`, `ChatComposer.jsx`, `FinanceChangeApproval.jsx`, serta kontrak `agent-service/src/handler.ts`. Warna, font Poppins dan leaf mark tetap dari aplikasi Android.

## Endpoint dan deployment

Default `AGENT_HOST`: `https://akunkeuangan-finance-agent.bloksbgt.workers.dev`.
Prefix: `/__akun/agent`. Backend default: `https://dev-ifintrack.rafaelvito.online`.

Android langsung mengakses Worker agent-service yang sudah ada. Tidak diperlukan proses port3001, Worker `ifintract-ai-gateway`, atau `ai_gateway/` dari repo Android. Source dan deployment gateway lama dipertahankan sebagai riwayat; tidak ada penghapusan resource Cloudflare di pekerjaan ini.

Config publik `GET /config` diperiksa tanpa Authorization atau host backend. Endpoint lain menggunakan `Authorization: Bearer <token sesi backend>` dan `x-akun-target: <origin backend>`, setelah persetujuan konteks. Redirect tidak diikuti. Agent-service memverifikasi sesi, pemilik thread, izin dan allowlist backend.

- `GET /threads`: daftar20 percakapan terakhir.
- `POST /threads` dengan `{}`: thread baru; ID dipilih server.
- `GET /threads/{id}`: riwayat UIMessage maksimal80 pesan, judul dan mode.
- `PATCH /threads/{id}`: `title` atau `approvalMode` (`ask`, `auto`, `full`).
- `DELETE /threads/{id}`: hapus chat/pesan/lampiran sesuai kontrak server.
- `POST /chat`: `threadId`, satu UIMessage user terakhir, `trigger`, serta `attachmentId` atau `continuationProposalId` bila diperlukan. Riwayat tepercaya dimuat server, bukan dikirim sebagai system/tool messages dari perangkat.
- `GET /threads/{id}/actions/{proposalId}`: status usulan.
- `POST` pada path aksi yang sama: `decision: approve|decline`, `automatic:true` hanya untuk usulan baru yang cocok dengan mode saat turn dimulai dan mode saat ini.
- `POST /threads/{id}/attachments`: bytes PDF/JPEG/PNG, header Content-Type dan x-file-name yang di-URL-encode.
- `POST /threads/{id}/attachments/{attachmentId}/pages/{page}`: JPEG halaman PDF yang tercantum pada `ocrPages` respons server.
- `DELETE /threads/{id}/attachments/{attachmentId}`: melepas draf yang belum dikirim.

Jawaban mengikuti [AI SDK UIMessage SSE](https://ai-sdk.dev/docs/ai-sdk-ui/stream-protocol): start, text-start/delta/end, tool-input/output, finish, error dan DONE. Reasoning tidak ditampilkan/disimpan pada model pesan client. Tool inputs tidak dirender. Hanya output `prepare_finance_change` yang valid menjadi kartu usulan.

## Layout dan fitur

Header menampilkan Tebby, judul percakapan, daftar chat, chat baru dan menu ubah nama/muat ulang/hapus. Native back menggantikan kontrol drawer desktop. Riwayat dapat dicari. Pertanyaan contoh mengisi kolom pesan, bukan langsung mengirim.

Percakapan memisahkan pesan Anda dan Tebby, mendukung Markdown yang dapat dipilih, salin jawaban, stream bertahap, stop, retry, serta lompat ke pesan terbaru. Pesan terakhir yang belum memiliki jawaban tetap menyediakan Coba lagi setelah riwayat dimuat ulang. Detail proses hanya berisi operasi teramati. Daftar pesan lazy dan dibatasi80; repaint stream dibatasi satu kali setiap50ms. Tidak ada dependency UI baru atau ticker animasi idle.

Composer mengelompokkan lampiran, mode persetujuan dan tombol kirim. Warna hijau/krem serta navy/amber memakai theme aplikasi. Saat landscape/keyboard menyisakan tinggi di bawah260 logical pixels, composer menjadi satu baris dan header sementara disembunyikan. Kontrol lengkap kembali setelah keyboard ditutup. Ukuran teks tidak diperkecil untuk memaksa muat.

`ask` meminta tinjauan setiap perubahan. `auto` menyetujui penambahan baru; edit tetap ditinjau. `full` menyetujui tambah/edit baru sesuai izin. Pemilihan mode otomatis memiliki dialog konfirmasi dan disimpan per thread. Membuka histori lama tidak mengeksekusi usulan lama otomatis. Lock mencegah ketukan ganda; setelah hasil tidak pasti, periksa status proposal yang sama. Tugas dapat dilanjutkan setelah server mengonfirmasi perubahan tersimpan.

Lampiran memakai Android Storage Access Framework, maksimal5MB dan10 halaman PDF. Foto dibatasi32MP sebelum decode, lalu diperkecil menjadi sisi maksimal1600px/1,8MP. PDF scan dirender per halaman di background, bukan seluruh dokumen sekaligus. Server tetap memvalidasi nama, jenis, kepemilikan, isi dan hasil OCR. Cache privat dibersihkan setelah proses dan saat bridge dibuat kembali.

Dikte memakai dialog pengenal suara Android bila tersedia, bahasa Indonesia/Inggris. Pengguna memeriksa teks di composer sebelum mengirim. Layanan sistem menentukan pemrosesan audio. Tidak ada izin mikrofon, akses penyimpanan luas atau notifikasi baru untuk fitur chat. Varian basic tetap tanpa listener/izin notifikasi bank.

## Konfigurasi yang perlu diubah

Build dapat mengganti `API_HOST` dan `AGENT_HOST`, keduanya origin HTTPS tanpa path, userinfo, query atau fragment. Agent harus mengizinkan origin backend melalui `AGENT_ALLOWED_BACKENDS`. APK tidak menerima endpoint provider `/v1`, model override atau key provider per perangkat. Atur model/key pada deployment `akunkeuangan-web-react/agent-service` yang juga dipakai web.

Pengaturan Android memperlihatkan origin agent-service hanya dengan izin API Logging. Nilai gateway/router v1.4 tidak disalin ke host baru dan dihapus saat load, sementara sesi backend tetap dipertahankan. Host agent baru menggunakan key preferensi `akun.agent.host`; kosong berarti chat nonaktif. Pengguna mengizinkan pemrosesan lagi bila backend, token atau origin agent berubah.

CI GitLab memakai `AGENT_HOST`; hapus variabel lama `AI_GATEWAY_HOST` jika pernah diatur. Job gateway lama dihapus dari pipeline aktif. Build Play menggunakan `scripts/build-play.ps1 -Flavor basic -ApiHost 'https://dev-ifintrack.rafaelvito.online'`; `-AgentHost` opsional bila berbeda dari default.

Lihat [ENVIRONMENT_WINDOWS.md](ENVIRONMENT_WINDOWS.md) untuk SDK dan [CHAT_PRIVACY.md](CHAT_PRIVACY.md) untuk data, izin diagnostik serta clipboard.

## Verifikasi dan batas

Tes kontrak dan widget memakai data sintetis; tidak membuat atau mengubah transaksi pada akun produksi. Config publik Cloudflare merespons200 dengan enabled=true dan readOnly=false saat pemeriksaan28 November2026. Endpoint threads tanpa autentikasi ditolak401. Pemeriksaan ini tidak memvalidasi kredensial/model provider produksi.

`chat_test.dart` menguji320x568,390x844,760x360 dan800x1000, tema terang/gelap, teks100%/200%, serta keyboard terbuka pada landscape. `agent_service_test.dart` memeriksa auth/header, SSE, reasoning, respons putus, izin dan pergantian sesi. `chat_media_test.dart` memeriksa kontrak method channel; `chat_theme_test.dart` menghitung kontras dari warna theme aktual.

Tidak ada perangkat pada `adb devices` saat pekerjaan ini. Pemilih file, layanan dikte dan PDF renderer Android diperiksa melalui kontrak channel, source native dan kompilasi APK; uji fisik S24/BlueStacks, hasil provider live dan retensi D1 produksi belum dilakukan. Android Studio tidak dibuka.

## Hasil pemeriksaan 28 November 2026

Analisis Flutter: tidak ada issue. Seluruh suite notifications:68 lulus,1 dilewati karena khusus basic. Verifikasi basic chatbot:12 lulus, termasuk navigasi keyboard Tab/Shift+Tab/Enter/Escape, validasi nama kosong dan pembatalan lampiran. Helper CI:4 lulus. YAML berhasil diparse dengan5 job dan AGENT_HOST yang baru. `git diff --check` berhasil.

Enam APK v1.5.0+13 selesai dibangun untuk basic/notifications pada ARM32, ARM64 dan x86_64. Semuanya lolos signature, ZIP, applicationId/nama, keberadaan channel media, endpoint agent baru dan ketiadaan gateway lama pada libapp. Basic tidak mengandung listener/kelas bank atau izin POST_NOTIFICATIONS. ARM64 memiliki versionCode2013, targetSDK36; release melarang cleartext dan backup.

Hasil mesin berada di `dist/qa/agent-service-2026-11-28/`, bersama render dan log pengujian. SHA256 masing-masing APK ada di `dist/iFintract-v1.5.0-agent-SHA256SUMS.txt`. Paket ARM64 untuk perangkat seperti S24 Ultra: `dist/iFintract-basic-arm64-v8a-v1.5.0-agent.apk` atau varian notifications dengan nama sepadan.

Cache PDF diberi ID lokal per lampiran. Pembatalan menutup request, menunggu pembersihan operasi tersebut, dan tidak menghapus PDF operasi lain. Foto mengikuti orientasi EXIF dan transparansi diratakan ke putih sebelum JPEG, dengan batas resolusi yang sama.

## Delivery gate antislop

Cakupan gate adalah implementasi chatbot dan kontrak client yang diubah. Pengujian eksternal/perangkat yang belum dilakukan disebutkan di atas; hasil ini bukan sertifikasi WCAG, Play Protect atau operasi server produksi.

- R-01 PASS: warna theme Android dipakai; tidak menambah gradient/glow pada chat.
- R-02 PASS: copy aksi langsung dan tidak memakai em dash pada teks baru.
- R-03 PASS:16 kombinasi ukuran/tema/skala, plus keyboard landscape dan riwayat, lolos renderer.
- R-04 PASS: glyph Material menunjukkan riwayat, pesan baru, dokumen, suara, salin dan kirim.
- R-05 PASS: urutan header, percakapan dan composer mengikuti data chat serta referensi web.
- R-06 PASS: Poppins lokal mempertahankan identitas aplikasi dan mendukung skala200%.
- R-07 PASS: permukaan theme polos; tidak menambah grid/pola dekoratif.
- R-08 PASS: panah hanya mengirim pesan, kembali atau menuju pesan terbaru.
- R-09 PASS: tidak menambah badge promosi atau label status rekaan.
- R-10 PASS: tidak menambah blur/glass pada lapisan chat.
- R-11 PASS: composer22px, bubble18px dan proposal16px dibedakan sesuai fungsi.
- R-12 PASS: konten percakapan tidak memakai shadow berulang; elevasi menu mengikuti Material.
- R-13 PASS: tidak ada glow tambahan.
- R-14 PASS: bubble, proposal dan pesan error berbeda sesuai isi/fungsinya.
- R-15 PASS: aksi bernama Chat baru, Simpan nama, Setujui & simpan, Tolak dan Periksa status.
- R-16 PASS: copy menjelaskan tindakan dan hasil tanpa klaim pemasaran.
- R-17 PASS: nominal hanya dari respons; data sintetis hanya pada tes dan render QA.
- R-18 PASS: tidak ada testimonial atau identitas pengguna rekaan dalam produk.
- R-19 PASS: transisi Material terbatas; stream memakai repaint terjadwal50ms tanpa animasi idle.
- R-20 PASS: leaf mark, Poppins dan palette Android dipertahankan.
- R-21 PASS: tema terang dan gelap diuji; pilihan tema aplikasi tetap berlaku.
- R-22 PASS: tidak menambah ilustrasi/bitmap dekoratif.
- R-23 PASS: struktur berasal dari referensi web yang diminta; logo lama dipakai kembali.
- R-24 PASS: daftar chat membuka thread server; native back kembali ke route aplikasi.
- R-25 PASS: tes theme menghitung teks14,92/16,40:1, muted5,60/6,65:1 dan tombol10,59/8,30:1; outline/fokus chat diuji minimal3:1.
- R-26 PASS: tes klik mencakup contoh, kirim, stop, salin, riwayat/cari/pilih, nama, hapus, mode, lampiran/lepas/batal, dikte dan approval; kontrak native juga dikompilasi.
- R-27 PASS: kosong, memulihkan riwayat, stream, error/retry, unggahan dan status proposal memiliki tampilan.
- R-28 PASS: tidak menambah FAQ.
- R-29 PASS: palette menggunakan core/semantic token yang sudah ada.
- R-30 PASS: acuan adalah chatbot milik pengguna; tidak menambah identitas produk pihak lain.
- R-31 PASS: alasan layout, warna, radius, font dan batas performa tercatat dalam dokumen ini serta DESIGN.md.
- R-32 PASS: traversal Tab/Shift+Tab, Enter membuka riwayat dan Escape menutup dialog diuji; focus style chat memiliki border berkontras.
- R-33 PASS: fitur ditulis langsung lewat patch source; tidak ada script yang menyuntikkan CSS/UI.
- R-34 PASS: seluruh matriks chat menjalankan kedua theme tanpa exception layout.
- R-35 PASS: Flutter renderer,68 tes regresi,12 tes basic chatbot dan build6 APK dijalankan; batas uji native fisik dijelaskan.
- R-36 PASS: tidak mengklaim skor performa, bebas malware atau lolos Play tanpa pengukuran.
- R-37 PASS: Design Read dan ENERGY2/RHYTHM2/MOTION2 ditetapkan sebelum implementasi.
- R-38 PASS: percakapan produksi berasal dari server; contoh hanya mengisi draft, QA memakai fixture berlabel.
- R-39 PASS: Material controls diberi tooltip/label, state disabled dan target48px; reduced motion diuji melalui konfigurasi renderer.
- R-40 PASS: tidak menambah media/skrip jaringan; leaf berukuran eksplisit, pesan lazy, riwayat dan bytes respons dibatasi.
- Liveliness PASS: pesan menjadi fokus, whitespace memisahkan giliran, accent mengikuti theme, motif leaf dan Poppins konsisten dengan dials.
- C-1 PASS: keputusan visual mengikuti referensi pengguna dan identitas Android.
- C-2 PASS: aksi Flutter terhubung ke service; interaksi diuji dengan fixture server/media.
- C-3 PASS: tidak menambah bagian pengisi atau navigasi di luar fitur chat yang diminta.
- C-4 PASS: state, theme, viewport, skala dan keyboard diuji; aktivitas sistem fisik tetap memerlukan uji perangkat.
- C-5 PASS: status dan angka verifikasi berasal dari log/artefak lokal, tanpa klaim eksternal yang belum diuji.

Catatan komentar: komentar baru menjelaskan protokol, persetujuan dan batas cache; tidak memakai separator dekoratif atau narasi setiap baris. Perubahan perilaku dilakukan untuk permintaan fitur pengguna, bukan sebagai pembersihan komentar.
